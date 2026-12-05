import Foundation
import PostHog


/// Starts PostHog for crash reports, diagnostic logs, the dictation metric and product events, and nothing else.
nonisolated enum DiagnosticsReporting {
  static let exceptionEventName = "$exception"
  static let projectKeyInfoKey = "PostHogProjectKey"
  static let hostInfoKey = "PostHogHost"

  static var isDebugBuild: Bool {
#if DEBUG
    true
#else
    false
#endif
  }

  static func shouldStart(projectKey: String, isDebugBuild: Bool, isRunningTests: Bool, isEnabledByUser: Bool) -> Bool {
    guard !projectKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    guard !isDebugBuild, !isRunningTests else { return false }
    return isEnabledByUser
  }

  /// Crashes and the events the app captures itself; lifecycle, screen and identity events are dropped.
  static func isSendable(eventName: String) -> Bool {
    eventName == exceptionEventName
      || eventName == DictationMetric.eventName
      || ProductEventName(rawValue: eventName) != nil
  }

  /// Only log records whose body is one of the app's fixed messages.
  static func isSendable(logBody: String) -> Bool {
    DiagnosticMessage(rawValue: logBody) != nil
  }

  static func startIfAllowed(isEnabledByUser: Bool) {
    let projectKey = infoPlistString(projectKeyInfoKey)
    let canStart = shouldStart(
      projectKey: projectKey,
      isDebugBuild: isDebugBuild,
      isRunningTests: AppEnvironment.isRunningTests,
      isEnabledByUser: isEnabledByUser
    )
    guard canStart else { return }

    PostHogSDK.shared.setup(makeDiagnosticsConfig(projectKey: projectKey, host: infoPlistString(hostInfoKey)))
    PostHogSDK.shared.optIn()
  }

  static func applyUserPreference(isEnabled: Bool) {
    guard isEnabled else {
      PostHogSDK.shared.optOut()
      return
    }
    startIfAllowed(isEnabledByUser: true)
  }

  static func makeDiagnosticsConfig(projectKey: String, host: String) -> PostHogConfig {
    let config = PostHogConfig(projectToken: projectKey, host: host)
    config.errorTrackingConfig.autoCapture = true
    config.errorTrackingConfig.exceptionSteps.enabled = false
    config.captureApplicationLifecycleEvents = false
    config.captureScreenViews = false
    config.enableSwizzling = false
    config.capturePushNotificationSubscriptions = false
    config.capturePushNotificationOpened = false
    config.preloadFeatureFlags = false
    config.sendFeatureFlagEvent = false
    config.personProfiles = .never
    config.setDefaultPersonProperties = false
    config.disableGeoIp = true
    config.setBeforeSend { event in isSendable(eventName: event.event) ? event : nil }
    config.logs.setBeforeSend { record in isSendable(logBody: record.body) ? record : nil }
    return config
  }

  private static func infoPlistString(_ key: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
  }
}
