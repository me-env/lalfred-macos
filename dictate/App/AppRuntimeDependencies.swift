import Foundation

/// Callbacks are delivered on a later main-queue turn, never from inside a call to the service.
protocol AudioRecordingServicing: AnyObject {
    var onAudioLevelsUpdate: ((ListeningLevels) -> Void)? { get set }
    /// Called when the microphone becomes ready, or stops being ready while the capture restarts.
    var onInputReadinessChange: ((Bool) -> Void)? { get set }
    /// Called once per recording, when audio starts flowing.
    var onInputLive: (() -> Void)? { get set }
    /// Called when no microphone could be recovered; the stream has ended with the audio captured so far.
    var onCaptureLost: (() -> Void)? { get set }
    /// False while the input device is still switching on, e.g. a Bluetooth headset changing profile.
    var isInputReady: Bool { get }
    /// How the microphone of the latest recording connects, for diagnostics; nil before any recording.
    var microphoneTransport: InputDevice.Transport? { get }
    func startRecording() throws -> AsyncThrowingStream<Data, Error>
    func stopRecording() async throws -> Data
    func cancelRecording()
}

extension AudioRecordingServicing {
    var microphoneTransport: InputDevice.Transport? { nil }
}

protocol PastingAtCursor {
    /// `nil` once the text is inserted.
    func paste(_ text: String) -> PasteFailure?
}

@MainActor
protocol IndicatorPresenting: AnyObject {
    func showPreparing()
    func showListening()
    func updateListeningLevels(_ levels: ListeningLevels)
    func showStatus(message: String, autoHideAfter delay: TimeInterval?)
    func showProcessingCaption(_ caption: String)
    func hideIndicator()
}

extension AudioRecordingService: AudioRecordingServicing {}
extension ScribeClient: STTProvider {}
extension VoxtralClient: STTProvider {}
extension PasteAtCursorService: PastingAtCursor {}
extension IndicatorPanelController: IndicatorPresenting {}
