import Foundation


/// Where a transcription stands while the user waits for its text.
nonisolated enum TranscriptionPhase: Equatable, Sendable {
  /// Body bytes are still being sent. `fractionSent` is nil while the body's length is unknown.
  case uploading(fractionSent: Double?)
  /// The body is fully sent and no response has arrived: the server is queueing or transcribing.
  case waitingForServer
  case receiving
  /// A request failed for a transient reason and the transcription is about to be sent again.
  case retrying(RetryCause)

  /// The phase of a request whose body is `expectedBytes` long, nil while unknown, once `sentBytes` went out.
  static func afterSending(_ sentBytes: Int64, of expectedBytes: Int64?) -> TranscriptionPhase {
    guard let expectedBytes, expectedBytes > 0 else { return .uploading(fractionSent: nil) }
    guard sentBytes < expectedBytes else { return .waitingForServer }
    return .uploading(fractionSent: Double(max(sentBytes, 0)) / Double(expectedBytes))
  }
}

/// Why a transcription is being sent again.
nonisolated enum RetryCause: Equatable, Sendable {
  case noConnection
  /// Timed out before the audio was fully sent.
  case slowNetwork
  /// Timed out while the server held the complete audio.
  case serverTimedOut
  case networkError
  case serverError

  static func of(_ error: Error, during phase: TranscriptionPhase?) -> RetryCause {
    guard let urlError = error as? URLError else { return .serverError }
    switch urlError.code {
    case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
      return .noConnection
    case .timedOut:
      return isAwaitingServer(phase) ? .serverTimedOut : .slowNetwork
    default:
      return .networkError
    }
  }

  private static func isAwaitingServer(_ phase: TranscriptionPhase?) -> Bool {
    phase == .waitingForServer || phase == .receiving
  }
}

/// When one request started, finished sending its body and started receiving its response.
nonisolated struct RequestTimeline: Equatable, Sendable {
  let started: ContinuousClock.Instant
  /// Nil when the response came before URLSession reported the whole body sent.
  let bodySent: ContinuousClock.Instant?
  let responseStarted: ContinuousClock.Instant

  private var uploadEnd: ContinuousClock.Instant { bodySent ?? responseStarted }

  /// From `waitStart`, or the request's start if later, to the body fully sent.
  func uploadDuration(since waitStart: ContinuousClock.Instant) -> Duration {
    max(.zero, max(started, waitStart).duration(to: uploadEnd))
  }

  /// From the body fully sent to the first response byte: queueing and inference.
  var serverDuration: Duration {
    max(.zero, uploadEnd.duration(to: responseStarted))
  }
}
