import Foundation
import Testing
import PostHog
@testable import L_Alfred

struct CrashReportingTests {
  @Test func startsOnlyInReleaseWithKeyOutsideTestsWhenEnabled() {
    #expect(CrashReporting.shouldStart(projectKey: "phc_key", isDebugBuild: false, isRunningTests: false, isEnabledByUser: true))
  }

  @Test(arguments: ["", "  ", "\n"])
  func doesNotStartWithoutProjectKey(projectKey: String) {
    #expect(!CrashReporting.shouldStart(projectKey: projectKey, isDebugBuild: false, isRunningTests: false, isEnabledByUser: true))
  }

  @Test func doesNotStartInDebugBuilds() {
    #expect(!CrashReporting.shouldStart(projectKey: "phc_key", isDebugBuild: true, isRunningTests: false, isEnabledByUser: true))
  }

  @Test func doesNotStartUnderTests() {
    #expect(!CrashReporting.shouldStart(projectKey: "phc_key", isDebugBuild: false, isRunningTests: true, isEnabledByUser: true))
  }

  @Test func doesNotStartWhenUserOptedOut() {
    #expect(!CrashReporting.shouldStart(projectKey: "phc_key", isDebugBuild: false, isRunningTests: false, isEnabledByUser: false))
  }

  @Test func sendsOnlyExceptionEvents() {
    #expect(CrashReporting.isSendable(eventName: "$exception"))
    #expect(!CrashReporting.isSendable(eventName: "Application Opened"))
    #expect(!CrashReporting.isSendable(eventName: "$screen"))
    #expect(!CrashReporting.isSendable(eventName: "$identify"))
    #expect(!CrashReporting.isSendable(eventName: "$feature_flag_called"))
  }

  @Test func configCapturesCrashesAndNothingElse() {
    let config = CrashReporting.makeCrashOnlyConfig(projectKey: "phc_key", host: "https://eu.i.posthog.com")

    #expect(config.errorTrackingConfig.autoCapture)
    #expect(!config.errorTrackingConfig.exceptionSteps.enabled)
    #expect(!config.captureApplicationLifecycleEvents)
    #expect(!config.captureScreenViews)
    #expect(!config.enableSwizzling)
    #expect(!config.preloadFeatureFlags)
    #expect(config.personProfiles == .never)
    #expect(!config.setDefaultPersonProperties)
    #expect(config.host.absoluteString == "https://eu.i.posthog.com")
  }

  @Test func appIsNeverReportingWhileTestsRun() {
    #expect(PostHogSDK.shared.isOptOut())
  }
}
