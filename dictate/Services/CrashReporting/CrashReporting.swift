import Foundation
import PostHog


nonisolated enum CrashReporting {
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

  static func isSendable(eventName: String) -> Bool {
    eventName == exceptionEventName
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

    PostHogSDK.shared.setup(makeCrashOnlyConfig(projectKey: projectKey, host: infoPlistString(hostInfoKey)))
    PostHogSDK.shared.optIn()
  }

  static func applyUserPreference(isEnabled: Bool) {
    guard isEnabled else {
      PostHogSDK.shared.optOut()
      return
    }
    startIfAllowed(isEnabledByUser: true)
  }

  static func makeCrashOnlyConfig(projectKey: String, host: String) -> PostHogConfig {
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
    return config
  }

  private static func infoPlistString(_ key: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
  }
}
