import Foundation
import PostHog


/// Sends diagnostic logs, the dictation metric and product events to PostHog. Does nothing unless PostHog was
/// started (release build, project key set, not under tests) and the user left diagnostics on.
/// Sending writes to disk, so it happens on a background queue, in call order.
nonisolated enum Diagnostics {
  private static let queue = DispatchQueue(label: "lalfred.diagnostics", qos: .utility)

  static func log(_ log: DiagnosticLog) {
    guard isSending else { return }
    let body = log.message.rawValue
    let level = log.level
    let attributes = DiagnosticWire.attributes(log.attributes)
    queue.async {
      PostHogSDK.shared.captureLog(body, level: level.severity, attributes: attributes)
    }
  }

  static func record(_ metric: DictationMetric) {
    guard isSending else { return }
    let properties = DiagnosticWire.attributes(metric.properties)
    queue.async {
      PostHogSDK.shared.capture(DictationMetric.eventName, properties: properties)
    }
  }

  static func record(_ event: ProductEvent) {
    guard isSending else { return }
    let name = event.name.rawValue
    let properties = DiagnosticWire.attributes(event.properties)
    queue.async {
      PostHogSDK.shared.capture(name, properties: properties)
    }
  }

  /// False when PostHog never started, since an SDK that isn't set up reports itself opted out.
  private static var isSending: Bool {
    !PostHogSDK.shared.isOptOut()
  }
}

extension DiagnosticLevel {
  nonisolated var severity: PostHogLogSeverity {
    switch self {
    case .info: .info
    case .warn: .warn
    case .error: .error
    }
  }
}
