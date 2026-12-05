import Foundation
import os


/// The phases one transcription's requests report, from any thread, for the pill and the metric.
/// `phases` keeps only the newest phase until it is read, so a late reader starts from the current one.
nonisolated final class TranscriptionProgress: Sendable {
  private struct State {
    var latestPhase: TranscriptionPhase?
    var lastResponse: RequestTimeline?
  }

  let phases: AsyncStream<TranscriptionPhase>
  private let continuation: AsyncStream<TranscriptionPhase>.Continuation
  private let state = OSAllocatedUnfairLock(initialState: State())

  init() {
    (phases, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
  }

  var latestPhase: TranscriptionPhase? {
    state.withLock { $0.latestPhase }
  }

  /// The timeline of the request whose response came last: the one the user waited on.
  var lastResponse: RequestTimeline? {
    state.withLock { $0.lastResponse }
  }

  /// Yields under the lock so concurrent segment requests can't leave `latestPhase` and the stream disagreeing.
  func report(_ phase: TranscriptionPhase) {
    state.withLock { state in
      state.latestPhase = phase
      continuation.yield(phase)
    }
  }

  func reportResponse(_ timeline: RequestTimeline) {
    state.withLock { $0.lastResponse = timeline }
    report(.receiving)
  }

  func finish() {
    continuation.finish()
  }
}
