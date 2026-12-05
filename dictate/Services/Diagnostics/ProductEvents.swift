import Foundation


/// Sends each ``ProductEvent`` once per install. What was already sent is kept in `UserDefaults`,
/// and is marked even while diagnostics are off, so turning them on later never sends old milestones.
nonisolated enum ProductEvents {
  /// Installs that finished onboarding before these events existed are not new: they are only marked.
  /// Returns whether `app_first_launched` was handed to ``Diagnostics``.
  @discardableResult
  static func recordLaunch(in defaults: UserDefaults = .standard) -> Bool {
    guard !defaults.bool(forKey: AppDefaultsKey.hasCompletedOnboarding) else {
      markSent(.appFirstLaunched, in: defaults)
      return false
    }
    return recordOnce(.appFirstLaunched, in: defaults)
  }

  /// Returns whether the event was handed to ``Diagnostics``, which drops it when they are off.
  @discardableResult
  static func recordOnce(_ event: ProductEvent, in defaults: UserDefaults = .standard) -> Bool {
    guard markSent(event, in: defaults) else { return false }
    Diagnostics.record(event)
    return true
  }

  /// Returns false when the event was already marked as sent.
  @discardableResult
  static func markSent(_ event: ProductEvent, in defaults: UserDefaults) -> Bool {
    let sent = defaults.stringArray(forKey: AppDefaultsKey.sentProductEvents) ?? []
    guard !sent.contains(event.onceID) else { return false }
    defaults.set(sent + [event.onceID], forKey: AppDefaultsKey.sentProductEvents)
    return true
  }
}
