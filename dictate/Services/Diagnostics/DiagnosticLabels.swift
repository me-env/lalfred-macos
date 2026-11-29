import Foundation


/// Diagnostic labels of the app's own types. Microphones are described by how they connect, never by
/// their name, which can hold the owner's name ("Jane's AirPods").
extension InputDevice.Transport {
  nonisolated var diagnosticLabel: StaticString {
    switch self {
    case .builtIn: "built_in"
    case .bluetooth: "bluetooth"
    case .usb: "usb"
    case .virtual: "virtual"
    case .other: "other"
    }
  }
}

extension CaptureDisruption {
  nonisolated var diagnosticLabel: StaticString {
    switch self {
    case .deviceLost: "device_lost"
    case .formatChanged: "format_changed"
    case .startTimedOut: "start_timed_out"
    case .stalled: "stalled"
    case .silent: "silent"
    }
  }
}

extension TranscriptionProvider {
  /// The company serving the model.
  nonisolated var diagnosticProviderLabel: StaticString {
    switch self {
    case .scribeV2: "elevenlabs"
    case .voxtral: "mistral"
    }
  }

  nonisolated var diagnosticModelLabel: StaticString {
    switch self {
    case .scribeV2: "scribe_v2"
    case .voxtral: "voxtral-small-transcribe-3-0"
    }
  }
}

extension TextInsertionMethod {
  nonisolated var diagnosticLabel: StaticString {
    switch self {
    case .paste: "paste"
    case .pasteRestoringClipboard: "paste_restoring_clipboard"
    case .typeKeystrokes: "type_keystrokes"
    case .accessibilityInsert: "accessibility_insert"
    }
  }
}
