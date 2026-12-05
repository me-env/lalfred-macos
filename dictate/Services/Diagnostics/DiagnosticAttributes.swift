import Foundation


/// The only attribute names a diagnostic log, the dictation metric or a product event can carry.
nonisolated enum DiagnosticKey: String, CaseIterable, Sendable {
  case micTransport = "mic_transport"
  case nextMicTransport = "next_mic_transport"
  case disruption
  case reason
  case stage
  case provider
  case model
  case errorCategory = "error_category"
  case httpStatus = "http_status"
  case networkErrorCode = "network_error_code"
  case willRetry = "will_retry"
  case wasCaptureLost = "was_capture_lost"
  case insertionMethod = "insertion_method"
  case outcome
  case isRetry = "is_retry"
  case audioDurationSeconds = "audio_duration_s"
  case latencyMilliseconds = "latency_ms"
  case segmentCount = "segment_count"
  case uploadMilliseconds = "upload_ms"
  case serverMilliseconds = "server_ms"
  case step
}

/// A value safe to send: a number, a boolean, or a label written in the app's code. A `StaticString`
/// can only be a literal, so no dictated, pasted or system text can become an attribute.
nonisolated enum DiagnosticValue: Sendable {
  case int(Int)
  case double(Double)
  case bool(Bool)
  case label(StaticString)

  var wireValue: any Sendable {
    switch self {
    case let .int(value): value
    case let .double(value): value
    case let .bool(value): value
    case let .label(value): value.description
    }
  }
}

typealias DiagnosticAttributes = [DiagnosticKey: DiagnosticValue]

nonisolated enum DiagnosticWire {
  static func attributes(_ attributes: DiagnosticAttributes) -> [String: any Sendable] {
    Dictionary(uniqueKeysWithValues: attributes.map { ($0.key.rawValue, $0.value.wireValue) })
  }
}
