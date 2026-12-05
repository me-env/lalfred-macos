import Foundation
import Testing
@testable import L_Alfred

struct ProductEventsTests {
  private static let everyEvent: [ProductEvent] = [
    .appFirstLaunched,
    .onboardingStepCompleted(.microphone),
    .onboardingStepCompleted(.accessibility),
    .onboardingCompleted,
  ]

  private static let allowedKeys = Set(DiagnosticKey.allCases.map(\.rawValue))

  private static func makeDefaults() -> UserDefaults {
    let suiteName = "ProductEventsTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
  }

  private static func sentIDs(in defaults: UserDefaults) -> [String] {
    defaults.stringArray(forKey: AppDefaultsKey.sentProductEvents) ?? []
  }

  @Test func samplesCoverEveryEventName() {
    #expect(Set(Self.everyEvent.map(\.name)) == Set(ProductEventName.allCases))
  }

  @Test func eventNamesAreSnakeCaseAndSendable() {
    for name in ProductEventName.allCases {
      #expect(name.rawValue.wholeMatch(of: /[a-z][a-z0-9_]*/) != nil)
      #expect(DiagnosticsReporting.isSendable(eventName: name.rawValue))
    }
    #expect(ProductEventName.allCases.map(\.rawValue) == ["app_first_launched", "onboarding_step_completed", "onboarding_completed"])
  }

  @Test(arguments: everyEvent)
  func eventsCarryOnlyAllowListedLabels(event: ProductEvent) {
    let wire = DiagnosticWire.attributes(event.properties)
    #expect(Set(wire.keys).isSubset(of: Self.allowedKeys))
    #expect(wire.values.allSatisfy { ($0 as? String)?.wholeMatch(of: /[a-z_]{1,40}/) != nil })
  }

  @Test func onboardingStepCarriesItsLabel() {
    let wire = DiagnosticWire.attributes(ProductEvent.onboardingStepCompleted(.accessibility).properties)
    #expect(wire.count == 1)
    #expect(wire["step"] as? String == "accessibility")
    #expect(DiagnosticWire.attributes(ProductEvent.appFirstLaunched.properties).isEmpty)
    #expect(DiagnosticWire.attributes(ProductEvent.onboardingCompleted.properties).isEmpty)
  }

  @Test func eachEventIsMarkedOnlyOnce() {
    let defaults = Self.makeDefaults()

    #expect(ProductEvents.markSent(.onboardingCompleted, in: defaults))
    #expect(!ProductEvents.markSent(.onboardingCompleted, in: defaults))
  }

  @Test func onboardingStepsAreMarkedSeparately() {
    let defaults = Self.makeDefaults()

    #expect(ProductEvents.markSent(.onboardingStepCompleted(.microphone), in: defaults))
    #expect(ProductEvents.markSent(.onboardingStepCompleted(.accessibility), in: defaults))
    #expect(!ProductEvents.markSent(.onboardingStepCompleted(.microphone), in: defaults))
  }

  @Test func recordOnceMarksTheEvent() {
    let defaults = Self.makeDefaults()

    #expect(ProductEvents.recordOnce(.onboardingStepCompleted(.microphone), in: defaults))
    #expect(!ProductEvents.recordOnce(.onboardingStepCompleted(.microphone), in: defaults))

    #expect(Self.sentIDs(in: defaults) == ["onboarding_step_completed.microphone"])
  }

  @Test func firstLaunchIsMarkedOnce() {
    let defaults = Self.makeDefaults()

    #expect(ProductEvents.recordLaunch(in: defaults))
    #expect(!ProductEvents.recordLaunch(in: defaults))

    #expect(Self.sentIDs(in: defaults) == ["app_first_launched"])
  }

  @Test func installThatAlreadyFinishedOnboardingIsNotAFirstLaunch() {
    let defaults = Self.makeDefaults()
    defaults.set(true, forKey: AppDefaultsKey.hasCompletedOnboarding)

    #expect(!ProductEvents.recordLaunch(in: defaults))
    #expect(Self.sentIDs(in: defaults) == ["app_first_launched"])
  }
}
