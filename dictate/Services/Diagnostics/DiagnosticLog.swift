import Foundation


nonisolated enum DiagnosticLevel: Sendable {
  case info
  case warn
  case error
}

/// Every log body the app sends. Logs with any other body are dropped before sending.
nonisolated enum DiagnosticMessage: String, CaseIterable, Sendable {
  case dictationStarted = "Dictation started"
  case dictationStartFailed = "Dictation could not start"
  case dictationCancelled = "Dictation cancelled"
  case microphoneSwitched = "Microphone switched after a disruption"
  case microphoneLost = "Microphone lost, recording ended early"
  case recordingSilent = "Recording was silent"
  case transcriptionFailed = "Transcription failed"
  case segmentationUnavailable = "Voice activity detector unavailable, recording not segmented"
  case pasteFailed = "Paste failed"
}

nonisolated enum DictationStage: Sendable {
  case listening
  case processing

  var diagnosticLabel: StaticString {
    switch self {
    case .listening: "listening"
    case .processing: "processing"
    }
  }
}

/// A moment worth knowing about when debugging a dictation in the field.
nonisolated enum DiagnosticLog: Sendable {
  case dictationStarted(micTransport: InputDevice.Transport?)
  case dictationStartFailed(DictationStartFailure)
  case dictationCancelled(stage: DictationStage)
  case microphoneSwitched(CaptureDisruption, from: InputDevice.Transport, to: InputDevice.Transport)
  case microphoneLost(CaptureDisruption, from: InputDevice.Transport)
  case recordingSilent(wasCaptureLost: Bool, micTransport: InputDevice.Transport?)
  case transcriptionFailed(TranscriptionFailure, provider: TranscriptionProvider, willRetry: Bool)
  case segmentationUnavailable
  case pasteFailed(PasteFailure)

  var message: DiagnosticMessage {
    switch self {
    case .dictationStarted: .dictationStarted
    case .dictationStartFailed: .dictationStartFailed
    case .dictationCancelled: .dictationCancelled
    case .microphoneSwitched: .microphoneSwitched
    case .microphoneLost: .microphoneLost
    case .recordingSilent: .recordingSilent
    case .transcriptionFailed: .transcriptionFailed
    case .segmentationUnavailable: .segmentationUnavailable
    case .pasteFailed: .pasteFailed
    }
  }

  var level: DiagnosticLevel {
    switch self {
    case .dictationStarted, .dictationCancelled:
      .info
    case .microphoneSwitched, .recordingSilent, .segmentationUnavailable:
      .warn
    case let .transcriptionFailed(_, _, willRetry):
      willRetry ? .warn : .error
    case .dictationStartFailed, .microphoneLost, .pasteFailed:
      .error
    }
  }

  var attributes: DiagnosticAttributes {
    switch self {
    case let .dictationStarted(micTransport):
      Self.micAttributes(micTransport)
    case let .dictationStartFailed(failure):
      [.reason: .label(failure.diagnosticLabel)]
    case let .dictationCancelled(stage):
      [.stage: .label(stage.diagnosticLabel)]
    case let .microphoneSwitched(disruption, from, to):
      [.disruption: .label(disruption.diagnosticLabel), .micTransport: .label(from.diagnosticLabel), .nextMicTransport: .label(to.diagnosticLabel)]
    case let .microphoneLost(disruption, from):
      [.disruption: .label(disruption.diagnosticLabel), .micTransport: .label(from.diagnosticLabel)]
    case let .recordingSilent(wasCaptureLost, micTransport):
      Self.micAttributes(micTransport).merging([.wasCaptureLost: .bool(wasCaptureLost)]) { $1 }
    case let .transcriptionFailed(failure, provider, willRetry):
      Self.failureAttributes(failure, provider: provider).merging([.willRetry: .bool(willRetry)]) { $1 }
    case .segmentationUnavailable:
      [:]
    case let .pasteFailed(failure):
      Self.pasteAttributes(failure)
    }
  }

  private static func micAttributes(_ transport: InputDevice.Transport?) -> DiagnosticAttributes {
    guard let transport else { return [:] }
    return [.micTransport: .label(transport.diagnosticLabel)]
  }

  private static func failureAttributes(_ failure: TranscriptionFailure, provider: TranscriptionProvider) -> DiagnosticAttributes {
    var attributes: DiagnosticAttributes = [
      .errorCategory: .label(failure.categoryLabel),
      .provider: .label(provider.diagnosticProviderLabel),
      .model: .label(provider.diagnosticModelLabel),
    ]
    attributes[.httpStatus] = failure.httpStatus.map(DiagnosticValue.int)
    attributes[.networkErrorCode] = failure.networkErrorCode.map(DiagnosticValue.int)
    return attributes
  }

  private static func pasteAttributes(_ failure: PasteFailure) -> DiagnosticAttributes {
    switch failure {
    case .accessibilityMissing:
      [.reason: .label("accessibility_missing")]
    case let .insertionFailed(method):
      [.reason: .label("insertion_failed"), .insertionMethod: .label(method.diagnosticLabel)]
    }
  }
}
