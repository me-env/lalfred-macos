import Foundation
import os


/// Follows one transcription request and reports its phases to `progress`. URLSession calls the
/// delegate method on its own queue, so the state is behind a lock.
nonisolated final class RequestPhaseTracker: NSObject, URLSessionTaskDelegate, Sendable {
  private struct State {
    var sentBytes: Int64 = 0
    var expectedBytes: Int64?
    var bodySent: ContinuousClock.Instant?
    var hasResponse = false
  }

  private let progress: TranscriptionProgress?
  private let started = ContinuousClock.now
  private let state: OSAllocatedUnfairLock<State>

  /// `bodyLength` is nil for a streamed body; give it later with `bodyLengthIsKnown(_:)`.
  init(progress: TranscriptionProgress?, bodyLength: Int64?) {
    self.progress = progress
    self.state = OSAllocatedUnfairLock(initialState: State(expectedBytes: bodyLength))
    super.init()
    progress?.report(.afterSending(0, of: bodyLength))
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didSendBodyData bytesSent: Int64,
    totalBytesSent: Int64,
    totalBytesExpectedToSend: Int64
  ) {
    update { state in
      state.sentBytes = totalBytesSent
      guard state.expectedBytes == nil, totalBytesExpectedToSend > 0 else { return }
      state.expectedBytes = totalBytesExpectedToSend
    }
  }

  /// A streamed body's length, known once its last byte is written.
  func bodyLengthIsKnown(_ length: Int64) {
    update { $0.expectedBytes = length }
  }

  func responseStarted() {
    let bodySent = state.withLock { state in
      state.hasResponse = true
      return state.bodySent
    }
    progress?.reportResponse(RequestTimeline(started: started, bodySent: bodySent, responseStarted: .now))
  }

  private func update(_ change: (inout State) -> Void) {
    let phase = state.withLock { state -> TranscriptionPhase? in
      change(&state)
      guard !state.hasResponse else { return nil }
      let phase = TranscriptionPhase.afterSending(state.sentBytes, of: state.expectedBytes)
      if phase == .waitingForServer, state.bodySent == nil {
        state.bodySent = .now
      }
      return phase
    }
    guard let phase else { return }
    progress?.report(phase)
  }
}

extension URLSession {
  /// Like `data(for:)`, with `tracker` hearing the body go out and the response start.
  nonisolated func data(for request: URLRequest, trackedBy tracker: RequestPhaseTracker) async throws -> (Data, URLResponse) {
    let (bytes, response) = try await bytes(for: request, delegate: tracker)
    tracker.responseStarted()
    var data = Data()
    for try await byte in bytes {
      data.append(byte)
    }
    return (data, response)
  }
}
