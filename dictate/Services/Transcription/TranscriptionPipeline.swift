import Foundation


/// The final text of a dictation and how many segment requests produced it.
struct PipelineTranscript: Equatable, Sendable {
  let text: String
  let segmentCount: Int
}

func runTransformationPipeline(audio: AsyncThrowingStream<Data, Error>) async throws -> PipelineTranscript {
  let settings = TranscriptionSettings.load()
  let audioTranscriber: STTProvider = makeAudioTranscriber(settings: settings)
  let snippetProcessor: SnippetTranscriptProcessor = SnippetTranscriptProcessor()
  let keyTermsStore = KeyTermsStore()
  let segmentCounter = SegmentCounter()

  let keyterms = Array(keyTermsStore.keyTermsForRequest()
    .filter { settings.provider.ignoredKeytermReason($0) == nil }
    .suffix(settings.provider.maxKeyterms))

  let segmentedTranscriber = SegmentedTranscriber(
    transcribeSegment: { @MainActor segment in
      segmentCounter.count += 1
      return try await audioTranscriber.transcribeAudio(segment, keyterms: keyterms)
    },
    makeDetector: makeVoiceActivityDetector,
    properNouns: keyTermsStore.capitalizedWords()
  )
  let transcript = try await segmentedTranscriber.transcribe(audio)

  let text = snippetProcessor.process(transcript: transcript.trimmingCharacters(in: .whitespacesAndNewlines))
  return PipelineTranscript(text: text, segmentCount: segmentCounter.count)
}

func runTransformationPipeline(recordedAudio: Data) async throws -> PipelineTranscript {
  let audio = AsyncThrowingStream<Data, Error> { continuation in
    continuation.yield(recordedAudio)
    continuation.finish()
  }
  return try await runTransformationPipeline(audio: audio)
}

private final class SegmentCounter {
  var count = 0
}

private nonisolated func makeVoiceActivityDetector() -> VoiceActivityDetecting? {
  guard let detector = try? SoundAnalysisVoiceActivityDetector() else {
    Diagnostics.log(.segmentationUnavailable)
    return nil
  }
  return detector
}

private func makeAudioTranscriber(settings: TranscriptionSettings) -> STTProvider {
  switch settings.provider {
  case .scribe:
    return ScribeClient(
      languageCode: settings.languageCode,
      secondaryLanguageCodes: settings.secondaryLanguageCodes,
      transcriptEdit: settings.transcriptEdit
    )
  case .voxtral:
    return VoxtralClient(languageCode: settings.languageCode)
  }
}
