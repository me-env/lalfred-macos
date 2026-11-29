import Foundation

nonisolated enum RecordedAudio {
  private static let bytesPerSecond = TranscriptionAudio.sampleRate * MemoryLayout<Int16>.size

  /// Length in seconds of mono 16-bit PCM `audio` at the transcription sample rate.
  static func duration(of audio: Data) -> TimeInterval {
    TimeInterval(audio.count) / TimeInterval(bytesPerSecond)
  }

  /// True when 16-bit PCM `audio` holds only exact zeros: the microphone delivered no sound at all,
  /// which transcription models turn into invented text.
  static func isDigitallySilent(_ audio: Data) -> Bool {
    audio.allSatisfy { $0 == 0 }
  }
}
