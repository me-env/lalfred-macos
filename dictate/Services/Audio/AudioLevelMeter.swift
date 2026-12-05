import Foundation

/// Turns captured samples into levels for the indicator. Devices deliver about 90 buffers a second;
/// the indicator needs 30 levels a second.
nonisolated struct AudioLevelMeter {
  private static let reportIntervalNanoseconds: UInt64 = 1_000_000_000 / 30

  /// Gates every band: when the speech band reads as silence or noise, all bars rest, whatever hum,
  /// rumble or hiss outside it does.
  private var speechNormalizer = SpeechLevelNormalizer()
  /// Each band against its own recent range, so the bars move apart.
  private var bandNormalizers = Array(repeating: SpeechLevelNormalizer(), count: ListeningLevels.bandCount)
  private let spectrum = VoiceSpectrumAnalyzer()
  private var lastReportUptime: UInt64 = 0

  /// The gate and the bands both read the latest frame, which spans about one report interval.
  /// Nil between reports.
  mutating func levelsToReport(
    for samples: UnsafeBufferPointer<Int16>,
    uptimeNanoseconds now: UInt64 = DispatchTime.now().uptimeNanoseconds
  ) -> ListeningLevels? {
    spectrum.append(samples)
    let elapsedNanoseconds = now &- lastReportUptime
    guard elapsedNanoseconds >= Self.reportIntervalNanoseconds else { return nil }
    lastReportUptime = now

    let elapsedSeconds = Float(elapsedNanoseconds) / 1_000_000_000
    let measured = spectrum.measure()
    let speechLevel = speechNormalizer.level(for: measured.speechDecibels, elapsedSeconds: elapsedSeconds)
    // Updated even in silence, so each band's noise floor stays current.
    let bandLevels = updatedBandLevels(for: measured.bandDecibels, elapsedSeconds: elapsedSeconds)
    guard speechLevel > 0 else { return .silent }
    return ListeningLevels(clamping: bandLevels)
  }

  private mutating func updatedBandLevels(for decibels: SIMD8<Float>, elapsedSeconds: Float) -> SIMD8<Float> {
    var levels = SIMD8<Float>.zero
    for band in 0..<ListeningLevels.bandCount {
      levels[band] = bandNormalizers[band].level(for: decibels[band], elapsedSeconds: elapsedSeconds)
    }
    return levels
  }
}
