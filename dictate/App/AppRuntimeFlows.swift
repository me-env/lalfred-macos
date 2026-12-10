import Foundation

/// A transcription started with the recording, and the progress its requests report.
nonisolated struct PendingTranscription: Sendable {
  let task: Task<PipelineTranscript, Error>
  let progress: TranscriptionProgress

  func cancel() {
    task.cancel()
  }
}

@MainActor
struct ListeningFlowHandler {
  let recordingService: AudioRecordingServicing
  let indicator: IndicatorPresenting
  let activateListeningHotKeys: () -> Void
  let deactivateListeningHotKeys: () -> Void
  
  /// Starts recording and the transcription request, which receives audio while the user speaks.
  /// Takes no session state: the recording service may call back into its owner while starting.
  func startListening(errorMessage: (Error) -> String) -> PendingTranscription? {
    do {
      let audio = try recordingService.startRecording()
      Diagnostics.log(.dictationStarted(micTransport: recordingService.microphoneTransport))
      let progress = TranscriptionProgress()
      return PendingTranscription(
        task: Task { try await runTransformationPipeline(audio: audio, progress: progress) },
        progress: progress
      )
    } catch {
      Diagnostics.log(.dictationStartFailed(DictationStartFailure(error)))
      indicator.showStatus(message: errorMessage(error), autoHideAfter: 2.2)
      return nil
    }
  }

  func showListening() {
    activateListeningHotKeys()
    if recordingService.isInputReady {
      indicator.showListening()
    } else {
      indicator.showPreparing()
    }
  }

  func cancelListening() {
    Diagnostics.log(.dictationCancelled(stage: .listening))
    Diagnostics.record(DictationMetric(
      provider: TranscriptionSettings.load().provider,
      micTransport: recordingService.microphoneTransport,
      isRetry: false,
      outcome: .cancelled
    ))
    recordingService.cancelRecording()
    deactivateListeningHotKeys()
    indicator.hideIndicator()
  }

}

@MainActor
struct ProcessingFlowHandler {
  let recordingService: AudioRecordingServicing
  let lastRecording: LastRecordingStore
  let pasteService: PastingAtCursor
  let indicator: IndicatorPresenting
  let deactivateListeningHotKeys: () -> Void
  
  /// `wasCaptureLost`: the microphone failed mid-recording and the recording ended on its own.
  func performProcessing(
    transcription: PendingTranscription,
    wasCaptureLost: Bool,
    errorMessage: (Error) -> String
  ) async {
    deactivateListeningHotKeys()

    SoundEffectPlayer.shared.playStop()

    indicator.showStatus(message: "Processing", autoHideAfter: nil)

    let stopInstant = ContinuousClock.now
    var metric = DictationMetric(
      provider: TranscriptionSettings.load().provider,
      micTransport: recordingService.microphoneTransport,
      isRetry: false
    )
    defer { Diagnostics.record(metric) }
    let progress = transcription.progress
    let captions = showCaptionsWhenSlow(progress, provider: metric.provider)
    defer { captions.cancel() }

    do {
      let recordedAudio = try await recordingService.stopRecording()
      metric.audioDuration = RecordedAudio.duration(of: recordedAudio)
      guard !RecordedAudio.isDigitallySilent(recordedAudio) else {
        transcription.cancel()
        metric.outcome = .silentAudio
        Diagnostics.log(.recordingSilent(wasCaptureLost: wasCaptureLost, micTransport: metric.micTransport))
        indicator.showStatus(message: wasCaptureLost ? "Microphone lost" : "No sound from the microphone", autoHideAfter: 2.2)
        return
      }
      lastRecording.save(recordedAudio)

      let transcript: PipelineTranscript
      do {
        // Awaiting a task's value doesn't forward cancellation to it, so cancel the request explicitly.
        transcript = try await withTaskCancellationHandler {
          try await transcription.task.value
        } onCancel: {
          transcription.cancel()
        }
      } catch where !Task.isCancelled && TranscriptionRetryPolicy.isTransient(error) {
        Diagnostics.log(.transcriptionFailed(TranscriptionFailure(error), provider: metric.provider, willRetry: true))
        progress.report(.retrying(RetryCause.of(error, during: progress.latestPhase)))
        try await Task.sleep(for: TranscriptionRetryPolicy.autoRetryDelay)
        transcript = try await runTransformationPipeline(recordedAudio: recordedAudio, progress: progress)
      }
      try Task.checkCancellation()
      metric.latency = stopInstant.duration(to: .now)
      metric.recordRequestTimes(progress.lastResponse, since: stopInstant)
      metric.segmentCount = transcript.segmentCount
      metric.outcome = onTranscriptionPipelineResult(transcript.text, wasCaptureLost: wasCaptureLost)
    } catch {
      transcription.cancel()
      // A cancelled processing already shows its own status.
      guard !Task.isCancelled else {
        metric.outcome = .cancelled
        Diagnostics.log(.dictationCancelled(stage: .processing))
        return
      }
      metric.outcome = .failed(TranscriptionFailure(error))
      Diagnostics.log(.transcriptionFailed(TranscriptionFailure(error), provider: metric.provider, willRetry: false))
      indicator.showStatus(message: errorMessage(error), autoHideAfter: 2.5)
    }
  }

  /// Transcribes the kept recording again and pastes the result at the current cursor.
  func performRetry(
    recordedAudio: Data,
    errorMessage: (Error) -> String
  ) async {
    indicator.showStatus(message: "Processing", autoHideAfter: nil)

    let startInstant = ContinuousClock.now
    var metric = DictationMetric(provider: TranscriptionSettings.load().provider, micTransport: nil, isRetry: true)
    metric.audioDuration = RecordedAudio.duration(of: recordedAudio)
    defer { Diagnostics.record(metric) }
    let progress = TranscriptionProgress()
    let captions = showCaptionsWhenSlow(progress, provider: metric.provider)
    defer { captions.cancel() }

    do {
      let transcript = try await runTransformationPipeline(recordedAudio: recordedAudio, progress: progress)
      try Task.checkCancellation()
      metric.latency = startInstant.duration(to: .now)
      metric.recordRequestTimes(progress.lastResponse, since: startInstant)
      metric.segmentCount = transcript.segmentCount
      metric.outcome = onTranscriptionPipelineResult(transcript.text)
    } catch {
      guard !Task.isCancelled else {
        metric.outcome = .cancelled
        Diagnostics.log(.dictationCancelled(stage: .processing))
        return
      }
      metric.outcome = .failed(TranscriptionFailure(error))
      Diagnostics.log(.transcriptionFailed(TranscriptionFailure(error), provider: metric.provider, willRetry: false))
      indicator.showStatus(message: errorMessage(error), autoHideAfter: 1.8)
    }
  }
  
  /// Captions the pill with the transcription's phase once it has taken `SlowTranscriptionCaption.delay`.
  private func showCaptionsWhenSlow(_ progress: TranscriptionProgress, provider: TranscriptionProvider) -> Task<Void, Never> {
    let serviceName = provider.apiKeyProvider.displayName
    return Task { [indicator] in
      await SlowTranscriptionCaption.show(progress.phases) { phase in
        indicator.showProcessingCaption(phase.caption(serviceName: serviceName))
      }
    }
  }

  private func onTranscriptionPipelineResult(_ transcript: String, wasCaptureLost: Bool = false) -> DictationMetric.Outcome {
    let cleanedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleanedTranscript.isEmpty else {
      indicator.showStatus(message: "NoSpeech", autoHideAfter: 1.4)
      return .noSpeech
    }
    
    if let pasteFailure = pasteService.paste(cleanedTranscript) {
      indicator.showStatus(message: "Paste failed (check Accessibility)", autoHideAfter: 1.8)
      return .pasteFailed(pasteFailure)
    }
    
    guard !wasCaptureLost else {
      indicator.showStatus(message: "Microphone lost, pasted what was recorded", autoHideAfter: 2.5)
      return .success
    }
    indicator.showStatus(message: "Pasted", autoHideAfter: 1.0)
    return .success
  }
}
