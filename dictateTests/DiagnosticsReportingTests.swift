import Foundation
import Testing
import PostHog
@testable import L_Alfred

struct DiagnosticsReportingTests {
  @Test func startsOnlyInReleaseWithKeyOutsideTestsWhenEnabled() {
    #expect(DiagnosticsReporting.shouldStart(projectKey: "phc_key", isDebugBuild: false, isRunningTests: false, isEnabledByUser: true))
  }

  @Test(arguments: ["", "  ", "\n"])
  func doesNotStartWithoutProjectKey(projectKey: String) {
    #expect(!DiagnosticsReporting.shouldStart(projectKey: projectKey, isDebugBuild: false, isRunningTests: false, isEnabledByUser: true))
  }

  @Test func doesNotStartInDebugBuilds() {
    #expect(!DiagnosticsReporting.shouldStart(projectKey: "phc_key", isDebugBuild: true, isRunningTests: false, isEnabledByUser: true))
  }

  @Test func doesNotStartUnderTests() {
    #expect(!DiagnosticsReporting.shouldStart(projectKey: "phc_key", isDebugBuild: false, isRunningTests: true, isEnabledByUser: true))
  }

  @Test func doesNotStartWhenUserOptedOut() {
    #expect(!DiagnosticsReporting.shouldStart(projectKey: "phc_key", isDebugBuild: false, isRunningTests: false, isEnabledByUser: false))
  }

  @Test func sendsOnlyExceptionAndDictationEvents() {
    #expect(DiagnosticsReporting.isSendable(eventName: "$exception"))
    #expect(DiagnosticsReporting.isSendable(eventName: "dictation_finished"))
    #expect(!DiagnosticsReporting.isSendable(eventName: "Application Installed"))
    #expect(!DiagnosticsReporting.isSendable(eventName: "Application Opened"))
    #expect(!DiagnosticsReporting.isSendable(eventName: "$screen"))
    #expect(!DiagnosticsReporting.isSendable(eventName: "$identify"))
    #expect(!DiagnosticsReporting.isSendable(eventName: "$feature_flag_called"))
  }

  @Test func sendsOnlyLogsWithTheAppsFixedMessages() {
    for message in DiagnosticMessage.allCases {
      #expect(DiagnosticsReporting.isSendable(logBody: message.rawValue))
    }
    #expect(!DiagnosticsReporting.isSendable(logBody: "Hello, this is what I dictated"))
    #expect(!DiagnosticsReporting.isSendable(logBody: ""))
  }

  @Test func configCapturesNoAutomaticEvents() {
    let config = DiagnosticsReporting.makeDiagnosticsConfig(projectKey: "phc_key", host: "https://eu.i.posthog.com")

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
