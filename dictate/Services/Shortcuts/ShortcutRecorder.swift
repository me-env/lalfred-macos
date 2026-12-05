import AppKit
import Carbon.HIToolbox
import Foundation
import Observation

private final class LocalKeyDownMonitor {
  private var monitorToken: Any?

  func start(handler: @escaping (NSEvent) -> Bool) {
    guard monitorToken == nil else { return }

    monitorToken = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      handler(event) ? nil : event
    }
  }

  func stop() {
    guard let monitorToken else { return }
    NSEvent.removeMonitor(monitorToken)
    self.monitorToken = nil
  }

  deinit {
    stop()
  }
}

private final class LocalFlagsChangedMonitor {
  private var monitorToken: Any?

  func start(handler: @escaping (NSEvent) -> Bool) {
    guard monitorToken == nil else { return }

    monitorToken = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
      handler(event) ? nil : event
    }
  }

  func stop() {
    guard let monitorToken else { return }
    NSEvent.removeMonitor(monitorToken)
    self.monitorToken = nil
  }

  deinit {
    stop()
  }
}

@Observable
final class ShortcutRecorder {
  private(set) var shortcut: Shortcut?
  private(set) var isCapturing: Bool = false

  @ObservationIgnored let store: ShortcutStore
  @ObservationIgnored private var pendingModifiers: ShortcutModifiers = []
  @ObservationIgnored private let keyDownMonitor = LocalKeyDownMonitor()
  @ObservationIgnored private let flagsChangedMonitor = LocalFlagsChangedMonitor()

  init(store: ShortcutStore) {
    self.store = store
    self.shortcut = store.shortcut
  }

  deinit {
    keyDownMonitor.stop()
    flagsChangedMonitor.stop()
  }

  func begin() {
    guard !isCapturing else { return }
    pendingModifiers = []
    isCapturing = true
    keyDownMonitor.start { [weak self] event in
      self?.handleKeyDown(event) ?? false
    }
    flagsChangedMonitor.start { [weak self] event in
      self?.handleFlagsChanged(event) ?? false
    }
    publishCaptureState(true)
  }

  func cancel() {
    guard isCapturing else { return }
    pendingModifiers = []
    shortcut = store.shortcut
    stopCapture()
  }

  func clear() {
    pendingModifiers = []
    shortcut = nil
    store.remove()
    stopCapture()
  }

  private func finishCapture(saving newShortcut: Shortcut) {
    pendingModifiers = []
    shortcut = newShortcut
    store.save(newShortcut)
    stopCapture()
  }

  private func stopCapture() {
    keyDownMonitor.stop()
    flagsChangedMonitor.stop()
    guard isCapturing else { return }
    isCapturing = false
    publishCaptureState(false)
  }

  private func publishCaptureState(_ isCapturing: Bool) {
    NotificationCenter.default.post(
      name: .shortcutCaptureStateDidChange,
      object: nil,
      userInfo: [ShortcutNotificationUserInfoKey.isCapturing: isCapturing]
    )
  }

  private func handleKeyDown(_ event: NSEvent) -> Bool {
    guard isCapturing else { return false }

    if event.keyCode == UInt16(kVK_Escape) {
      cancel()
      return true
    }

    if Self.modifierKeyCodes.contains(event.keyCode) {
      return true
    }

    let newShortcut = Shortcut(
      keyCode: event.keyCode,
      modifiers: Self.keyShortcutModifiers(from: event.modifierFlags)
    )
    finishCapture(saving: newShortcut)
    return true
  }

  private func handleFlagsChanged(_ event: NSEvent) -> Bool {
    guard isCapturing else { return false }

    let modifiers = ShortcutModifiers(eventModifierFlags: event.modifierFlags)

    if Self.shouldUpdatePending(pendingModifiers, to: modifiers) {
      pendingModifiers = modifiers
      shortcut = Shortcut(keyCode: Shortcut.modifierOnlyKeyCode, modifiers: modifiers)
      return true
    }

    if !pendingModifiers.isEmpty && modifiers.isEmpty {
      finishCapture(
        saving: Shortcut(keyCode: Shortcut.modifierOnlyKeyCode, modifiers: pendingModifiers)
      )
      return true
    }

    return true
  }

  /// AppKit sets `.function` on arrow, F-key and navigation key presses, and Carbon hotkeys have
  /// no fn flag, so a key shortcut never keeps it.
  static func keyShortcutModifiers(from flags: NSEvent.ModifierFlags) -> ShortcutModifiers {
    ShortcutModifiers(eventModifierFlags: flags).subtracting(.function)
  }

  /// Releasing keys one by one must not shrink the pending combination (fn⌃ released as ⌃ then fn).
  static func shouldUpdatePending(
    _ pending: ShortcutModifiers,
    to modifiers: ShortcutModifiers
  ) -> Bool {
    guard modifiers.canBeModifierOnlyShortcut else { return false }
    return !modifiers.isStrictSubset(of: pending)
  }

  private static let modifierKeyCodes: Set<UInt16> = [
    UInt16(kVK_Command),
    UInt16(kVK_RightCommand),
    UInt16(kVK_Shift),
    UInt16(kVK_RightShift),
    UInt16(kVK_Option),
    UInt16(kVK_RightOption),
    UInt16(kVK_Control),
    UInt16(kVK_RightControl),
    UInt16(kVK_CapsLock),
    UInt16(kVK_Function)
  ]
}
