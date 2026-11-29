import Foundation


/// One finished dictation, sent as a single `dictation_finished` event.
nonisolated struct DictationMetric: Sendable {
  static let eventName = "dictation_finished"

  enum Outcome: Sendable {
    case success
    case noSpeech
    case silentAudio
    case pasteFailed
    case failed
    case cancelled

    var diagnosticLabel: StaticString {
      switch self {
      case .success: "success"
      case .noSpeech: "no_speech"
      case .silentAudio: "silent_audio"
      case .pasteFailed: "paste_failed"
      case .failed: "failed"
      case .cancelled: "cancelled"
      }
    }
  }

  let provider: TranscriptionProvider
  let micTransport: InputDevice.Transport?
  let isRetry: Bool
  var outcome: Outcome = .failed
  var audioDuration: TimeInterval?
  /// From the user stopping the recording to the final text, before pasting.
  var latency: Duration?
  var segmentCount: Int?

  var properties: DiagnosticAttributes {
    var properties: DiagnosticAttributes = [
      .outcome: .label(outcome.diagnosticLabel),
      .provider: .label(provider.diagnosticProviderLabel),
      .model: .label(provider.diagnosticModelLabel),
      .isRetry: .bool(isRetry),
    ]
    properties[.micTransport] = micTransport.map { .label($0.diagnosticLabel) }
    properties[.audioDurationSeconds] = audioDuration.map { .double(Self.tenths($0)) }
    properties[.latencyMilliseconds] = latency.map { .int(Self.milliseconds($0)) }
    properties[.segmentCount] = segmentCount.map(DiagnosticValue.int)
    return properties
  }

  private static func tenths(_ seconds: TimeInterval) -> Double {
    (seconds * 10).rounded() / 10
  }

  private static func milliseconds(_ duration: Duration) -> Int {
    Int(duration / .milliseconds(1))
  }
}
