import Foundation


extension TranscriptionPhase {
  /// The pill's caption while the user waits. `serviceName` is the provider's display name, e.g. "Mistral AI".
  nonisolated func caption(serviceName: String) -> String {
    switch self {
    case .uploading(let fractionSent?):
      return "Uploading audio… \(Self.percent(of: fractionSent))%"
    case .uploading(nil):
      return "Uploading audio…"
    case .waitingForServer:
      return "Waiting for \(serviceName)…"
    case .receiving:
      return "Receiving from \(serviceName)…"
    case .retrying(let cause):
      return cause.caption(serviceName: serviceName)
    }
  }

  /// Capped at 99: a fully sent body is no longer uploading.
  nonisolated private static func percent(of fraction: Double) -> Int {
    min(99, max(0, Int(fraction * 100)))
  }
}

extension RetryCause {
  nonisolated func caption(serviceName: String) -> String {
    switch self {
    case .noConnection: "No internet, retrying…"
    case .slowNetwork: "Network is slow, retrying…"
    case .serverTimedOut: "\(serviceName) timed out, retrying…"
    case .networkError: "Network error, retrying…"
    case .serverError: "\(serviceName) error, retrying…"
    }
  }
}

/// Shows a transcription's phase in the pill once it has taken longer than `delay`.
enum SlowTranscriptionCaption {
  static let delay: Duration = .milliseconds(2_500)

  typealias Sleep = @Sendable (Duration) async throws -> Void

  /// Displays the current phase after `delay`, then each new one, until `phases` ends or the task is cancelled.
  static func show(
    _ phases: AsyncStream<TranscriptionPhase>,
    sleep: Sleep = { try await Task.sleep(for: $0) },
    display: (TranscriptionPhase) -> Void
  ) async {
    do {
      try await sleep(delay)
    } catch {
      return
    }
    for await phase in phases {
      guard !Task.isCancelled else { return }
      display(phase)
    }
  }
}
