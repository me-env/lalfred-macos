import Foundation


/// Every product event the app sends, one per step from install to an active user.
nonisolated enum ProductEventName: String, CaseIterable, Sendable {
  case appFirstLaunched = "app_first_launched"
  case onboardingStepCompleted = "onboarding_step_completed"
  case onboardingCompleted = "onboarding_completed"
}

/// A milestone of the install-to-first-dictation funnel, sent at most once per install.
nonisolated enum ProductEvent: Sendable {
  case appFirstLaunched
  case onboardingStepCompleted(OnboardingStep)
  case onboardingCompleted

  var name: ProductEventName {
    switch self {
    case .appFirstLaunched: .appFirstLaunched
    case .onboardingStepCompleted: .onboardingStepCompleted
    case .onboardingCompleted: .onboardingCompleted
    }
  }

  var properties: DiagnosticAttributes {
    switch self {
    case .appFirstLaunched, .onboardingCompleted:
      [:]
    case let .onboardingStepCompleted(step):
      [.step: .label(step.diagnosticLabel)]
    }
  }

  /// Tells apart the occurrences that each fire once, such as two different onboarding steps.
  var onceID: String {
    switch self {
    case .appFirstLaunched, .onboardingCompleted:
      name.rawValue
    case let .onboardingStepCompleted(step):
      "\(name.rawValue).\(step.diagnosticLabel)"
    }
  }
}
