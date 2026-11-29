import Foundation
import Testing
@testable import L_Alfred

struct DiagnosticsTests {
  /// One of each log, with every optional attribute filled in.
  private static let everyLog: [DiagnosticLog] = [
    .dictationStarted(micTransport: .bluetooth),
    .dictationStartFailed(.microphonePermissionMissing),
    .dictationCancelled(stage: .listening),
    .microphoneSwitched(.formatChanged, from: .bluetooth, to: .builtIn),
    .microphoneLost(.stalled, from: .usb),
    .recordingSilent(wasCaptureLost: true, micTransport: .builtIn),
    .transcriptionFailed(
      TranscriptionFailure(TranscriptionError.requestFailed(.elevenLabs, statusCode: 401, message: "secret")),
      provider: .scribeV2,
      willRetry: false
    ),
    .segmentationUnavailable,
    .pasteFailed(.insertionFailed(.pasteRestoringClipboard)),
  ]

  private static let fullMetric = DictationMetric(
    provider: .voxtral,
    micTransport: .usb,
    isRetry: false,
    outcome: .success,
    audioDuration: 12.345,
    latency: .milliseconds(1_234),
    segmentCount: 3
  )

  private static let allowedKeys = Set(DiagnosticKey.allCases.map(\.rawValue))

  /// Labels are short lowercase identifiers, never sentences or user text.
  private static func isLabel(_ text: String) -> Bool {
    text.wholeMatch(of: /[a-z0-9_.\-]{1,40}/) != nil
  }

  private static func isAllowedWireValue(_ value: any Sendable) -> Bool {
    switch value {
    case is Int, is Double, is Bool: true
    case let text as String: isLabel(text)
    default: false
    }
  }

  private static func wireValues(of attributes: DiagnosticAttributes) -> [String: any Sendable] {
    DiagnosticWire.attributes(attributes)
  }

  @Test func samplesCoverEveryMessage() {
    #expect(Set(Self.everyLog.map(\.message)) == Set(DiagnosticMessage.allCases))
  }

  @Test(arguments: everyLog)
  func logsCarryOnlyAllowListedKeysAndValues(log: DiagnosticLog) {
    let wire = Self.wireValues(of: log.attributes)
    #expect(Set(wire.keys).isSubset(of: Self.allowedKeys))
    #expect(wire.values.allSatisfy(Self.isAllowedWireValue))
  }

  @Test func metricCarriesOnlyAllowListedKeysAndValues() {
    let wire = Self.wireValues(of: Self.fullMetric.properties)
    #expect(Set(wire.keys).isSubset(of: Self.allowedKeys))
    #expect(wire.values.allSatisfy(Self.isAllowedWireValue))
  }

  @Test func keysAreSnakeCase() {
    #expect(DiagnosticKey.allCases.allSatisfy { $0.rawValue.wholeMatch(of: /[a-z][a-z0-9_]*/) != nil })
  }

  @Test func providerErrorMessageIsNeverSent() {
    let error = TranscriptionError.requestFailed(.mistral, statusCode: 400, message: "the dictated words")
    let log = DiagnosticLog.transcriptionFailed(TranscriptionFailure(error), provider: .voxtral, willRetry: true)
    let wire = Self.wireValues(of: log.attributes)

    #expect(!wire.values.contains { "\($0)".contains("dictated") })
    #expect(wire["http_status"] as? Int == 400)
    #expect(wire["error_category"] as? String == "http_error")
    #expect(wire["provider"] as? String == "mistral")
    #expect(wire["model"] as? String == "voxtral-small-transcribe-3-0")
    #expect(wire["will_retry"] as? Bool == true)
    #expect(log.level == .warn)
  }

  @Test func finalTranscriptionFailureIsAnError() {
    let log = DiagnosticLog.transcriptionFailed(TranscriptionFailure(URLError(.timedOut)), provider: .scribeV2, willRetry: false)
    #expect(log.level == .error)
  }

  @Test func classifiesTranscriptionFailures() {
    #expect(TranscriptionFailure(TranscriptionError.missingAPIKey(.elevenLabs)).category == .missingAPIKey)
    #expect(TranscriptionFailure(TranscriptionError.invalidResponse(.elevenLabs)).category == .invalidResponse)
    #expect(TranscriptionFailure(URLError(.notConnectedToInternet)) == TranscriptionFailure(
      category: .network, httpStatus: nil, networkErrorCode: URLError.notConnectedToInternet.rawValue
    ))
    #expect(TranscriptionFailure(AudioRecordingService.RecordingError.notRecording).category == .recording)
    #expect(TranscriptionFailure(CocoaError(.fileNoSuchFile)).category == .other)
  }

  @Test func classifiesStartFailures() {
    #expect(DictationStartFailure(AudioRecordingService.RecordingError.microphonePermissionMissing) == .microphonePermissionMissing)
    #expect(DictationStartFailure(AudioRecordingService.RecordingError.failedToCreateRecorder) == .noMicrophone)
    #expect(DictationStartFailure(AudioRecordingService.RecordingError.alreadyRecording) == .alreadyRecording)
    #expect(DictationStartFailure(URLError(.unknown)) == .other)
  }

  @Test func metricRoundsDurationAndLatency() {
    let wire = Self.wireValues(of: Self.fullMetric.properties)

    #expect(wire["outcome"] as? String == "success")
    #expect(wire["provider"] as? String == "mistral")
    #expect(wire["mic_transport"] as? String == "usb")
    #expect(wire["audio_duration_s"] as? Double == 12.3)
    #expect(wire["latency_ms"] as? Int == 1_234)
    #expect(wire["segment_count"] as? Int == 3)
    #expect(wire["is_retry"] as? Bool == false)
  }

  @Test func metricLeavesOutWhatWasNotMeasured() {
    let metric = DictationMetric(provider: .scribeV2, micTransport: nil, isRetry: true, outcome: .cancelled)
    let wire = Self.wireValues(of: metric.properties)

    #expect(Set(wire.keys) == ["outcome", "provider", "model", "is_retry"])
    #expect(wire["outcome"] as? String == "cancelled")
  }

  @Test func metricIsTheOnlyEventTheAppCaptures() {
    #expect(DictationMetric.eventName == "dictation_finished")
    #expect(DiagnosticsReporting.isSendable(eventName: DictationMetric.eventName))
  }

  @Test func recordedAudioDurationAssumesSixteenKilohertzMonoInt16() {
    #expect(RecordedAudio.duration(of: Data(count: 32_000)) == 1)
    #expect(RecordedAudio.duration(of: Data()) == 0)
  }
}
