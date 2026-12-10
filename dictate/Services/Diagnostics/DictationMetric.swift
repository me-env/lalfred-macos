import Foundation


/// One finished dictation, sent as a single `dictation_finished` event.
nonisolated struct DictationMetric: Sendable {
  static let eventName = "dictation_finished"

  enum Outcome: Sendable {
    case success
    case noSpeech
    case silentAudio
    case pasteFailed(PasteFailure)
    /// `nil` when the dictation ended before its transcription could fail, like a recording error.
    case failed(TranscriptionFailure?)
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
  var outcome: Outcome = .failed(nil)
  var audioDuration: TimeInterval?
  /// From the user stopping the recording to the final text, before pasting.
  var latency: Duration?
  var segmentCount: Int?
  /// From the user stopping (or the request starting, if later) to the audio fully sent, for the request answered last.
  var uploadDuration: Duration?
  /// From the audio fully sent to the first response byte, for the request answered last: queueing and inference.
  var serverDuration: Duration?

  /// Times of the request whose response came last, the one the user waited on.
  mutating func recordRequestTimes(_ timeline: RequestTimeline?, since waitStart: ContinuousClock.Instant) {
    guard let timeline else { return }
    uploadDuration = timeline.uploadDuration(since: waitStart)
    serverDuration = timeline.serverDuration
  }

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
    properties[.uploadMilliseconds] = uploadDuration.map { .int(Self.milliseconds($0)) }
    properties[.serverMilliseconds] = serverDuration.map { .int(Self.milliseconds($0)) }
    return properties.merging(failureProperties) { $1 }
  }

  /// Why the dictation failed, with the same attributes as its diagnostic log.
  private var failureProperties: DiagnosticAttributes {
    switch outcome {
    case let .failed(failure?): failure.diagnosticAttributes
    case let .pasteFailed(failure): failure.diagnosticAttributes
    case .success, .noSpeech, .silentAudio, .failed(nil), .cancelled: [:]
    }
  }

  private static func tenths(_ seconds: TimeInterval) -> Double {
    (seconds * 10).rounded() / 10
  }

  private static func milliseconds(_ duration: Duration) -> Int {
    Int(duration / .milliseconds(1))
  }
}
