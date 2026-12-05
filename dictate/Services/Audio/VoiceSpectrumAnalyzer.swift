import Accelerate

/// The voice energy of one frame, in dBFS.
nonisolated struct VoiceSpectrumLevels: Equatable, Sendable {
  /// Power in the speech band only, so hum, rumble and hiss do not count.
  let speechDecibels: Float
  /// Power in each bar's band; lanes past the bands hold silence.
  let bandDecibels: SIMD8<Float>
}

/// Measures how much of the latest audio is voice. The bars' bands split the voice range
/// 100 Hz...4 kHz on a log scale; the speech band, 300 Hz...3.4 kHz, is where voices carry most of
/// their energy while fans, mains hum and hiss carry little. Samples are only copied as they arrive;
/// the FFT runs when a level is reported. Every buffer is allocated up front, so it is safe on the
/// capture callback queue.
nonisolated final class VoiceSpectrumAnalyzer {
  /// 32 ms at 16 kHz, about one report interval.
  static let frameLength = 512
  static let voiceRangeHertz: ClosedRange<Float> = 100...4_000
  static let speechRangeHertz: ClosedRange<Float> = 300...3_400
  static let bandEdgesHertz = logSpacedEdges(across: voiceRangeHertz, bandCount: ListeningLevels.bandCount)
  private static let log2FrameLength = vDSP_Length(9)
  private static let binCount = frameLength / 2

  private let fftSetup: FFTSetup
  /// Hann window, also scaling Int16 samples to -1...1.
  private let window: UnsafeMutableBufferPointer<Float>
  /// The latest `frameLength` samples, oldest at `nextWriteIndex`.
  private let recentSamples: UnsafeMutableBufferPointer<Float>
  private var nextWriteIndex = 0
  private let frame: UnsafeMutableBufferPointer<Float>
  private let real: UnsafeMutableBufferPointer<Float>
  private let imaginary: UnsafeMutableBufferPointer<Float>
  private let binPowers: UnsafeMutableBufferPointer<Float>
  private let bandBins: [Range<Int>]
  private let speechBins: Range<Int>
  /// Turns a sum of vDSP bin magnitudes into a mean square, so a sine reads like its RMS.
  private let powerScale: Float

  init(sampleRate: Float = Float(TranscriptionAudio.sampleRate)) {
    guard let fftSetup = vDSP_create_fftsetup(Self.log2FrameLength, FFTRadix(kFFTRadix2)) else {
      fatalError("vDSP could not create a \(Self.frameLength)-point FFT setup")
    }
    self.fftSetup = fftSetup
    window = Self.allocateZeroed(Self.frameLength)
    recentSamples = Self.allocateZeroed(Self.frameLength)
    frame = Self.allocateZeroed(Self.frameLength)
    real = Self.allocateZeroed(Self.binCount)
    imaginary = Self.allocateZeroed(Self.binCount)
    binPowers = Self.allocateZeroed(Self.binCount)
    bandBins = Self.bins(between: Self.bandEdgesHertz, sampleRate: sampleRate)
    speechBins = Self.bins(in: Self.speechRangeHertz, sampleRate: sampleRate)
    powerScale = Self.fillWindow(window)
  }

  deinit {
    vDSP_destroy_fftsetup(fftSetup)
    [window, recentSamples, frame, real, imaginary, binPowers].forEach { $0.deallocate() }
  }

  func append(_ samples: UnsafeBufferPointer<Int16>) {
    guard let base = samples.baseAddress else { return }
    let keptCount = min(samples.count, Self.frameLength)
    let kept = base + (samples.count - keptCount)
    let firstCount = min(keptCount, Self.frameLength - nextWriteIndex)
    vDSP_vflt16(kept, 1, recentSamples.baseAddress! + nextWriteIndex, 1, vDSP_Length(firstCount))
    vDSP_vflt16(kept + firstCount, 1, recentSamples.baseAddress!, 1, vDSP_Length(keptCount - firstCount))
    nextWriteIndex = (nextWriteIndex + keptCount) % Self.frameLength
  }

  /// Analyzes the latest frame with one FFT.
  func measure() -> VoiceSpectrumLevels {
    copyWindowedFrame()
    computeBinPowers()
    return VoiceSpectrumLevels(speechDecibels: decibels(of: speechBins), bandDecibels: bandDecibels())
  }

  private func bandDecibels() -> SIMD8<Float> {
    var decibels = SIMD8<Float>(repeating: SpeechLevelNormalizer.silenceDecibels)
    for (band, bins) in bandBins.enumerated() {
      decibels[band] = self.decibels(of: bins)
    }
    return decibels
  }

  /// Unrolls the ring buffer oldest first, then applies the window.
  private func copyWindowedFrame() {
    let olderCount = Self.frameLength - nextWriteIndex
    frame.baseAddress!.update(from: recentSamples.baseAddress! + nextWriteIndex, count: olderCount)
    (frame.baseAddress! + olderCount).update(from: recentSamples.baseAddress!, count: nextWriteIndex)
    vDSP_vmul(frame.baseAddress!, 1, window.baseAddress!, 1, frame.baseAddress!, 1, vDSP_Length(Self.frameLength))
  }

  private func computeBinPowers() {
    var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
    frame.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: Self.binCount) { pairs in
      vDSP_ctoz(pairs, 2, &split, 1, vDSP_Length(Self.binCount))
    }
    vDSP_fft_zrip(fftSetup, &split, 1, Self.log2FrameLength, FFTDirection(FFT_FORWARD))
    // Holds the packed Nyquist bin; no band uses bin 0.
    imaginary[0] = 0
    vDSP_zvmags(&split, 1, binPowers.baseAddress!, 1, vDSP_Length(Self.binCount))
  }

  private func decibels(of bins: Range<Int>) -> Float {
    var total: Float = 0
    vDSP_sve(binPowers.baseAddress! + bins.lowerBound, 1, &total, vDSP_Length(bins.count))
    return 10 * log10(max(total * powerScale, 1e-10))
  }

  /// `bandCount + 1` edges; every band spans the same pitch interval, so low voices and high
  /// formants spread evenly across the bars.
  static func logSpacedEdges(across range: ClosedRange<Float>, bandCount: Int) -> [Float] {
    let ratio = range.upperBound / range.lowerBound
    return (0...bandCount).map { index in
      range.lowerBound * pow(ratio, Float(index) / Float(bandCount))
    }
  }

  private static func bins(between edgesHertz: [Float], sampleRate: Float) -> [Range<Int>] {
    zip(edgesHertz, edgesHertz.dropFirst()).map { bins(in: $0...$1, sampleRate: sampleRate) }
  }

  /// A bin belongs to the range its center frequency falls in; never empty.
  static func bins(in hertz: ClosedRange<Float>, sampleRate: Float) -> Range<Int> {
    let binHertz = sampleRate / Float(frameLength)
    let lower = min(Int((hertz.lowerBound / binHertz).rounded(.up)), binCount - 1)
    let upper = min(Int((hertz.upperBound / binHertz).rounded(.up)), binCount)
    return lower..<max(upper, lower + 1)
  }

  /// Fills a Hann window scaled for Int16 input; returns the matching power scale.
  private static func fillWindow(_ window: UnsafeMutableBufferPointer<Float>) -> Float {
    vDSP_hann_window(window.baseAddress!, vDSP_Length(frameLength), Int32(vDSP_HANN_DENORM))
    var windowMeanSquare: Float = 0
    vDSP_measqv(window.baseAddress!, 1, &windowMeanSquare, vDSP_Length(frameLength))
    var sampleScale = 1 / Float(Int16.max)
    vDSP_vsmul(window.baseAddress!, 1, &sampleScale, window.baseAddress!, 1, vDSP_Length(frameLength))
    // vDSP's forward FFT doubles the DFT; one-sided bins count twice.
    let length = Float(frameLength)
    return 2 / (4 * length * length * windowMeanSquare)
  }

  private static func allocateZeroed(_ count: Int) -> UnsafeMutableBufferPointer<Float> {
    let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: count)
    buffer.initialize(repeating: 0)
    return buffer
  }
}
