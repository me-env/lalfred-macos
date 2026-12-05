import AppKit
import Foundation
import Testing
@testable import L_Alfred

@MainActor
struct FunctionKeyShortcutTests {
  @Test func functionFlagMapsToFunctionModifier() {
    #expect(ShortcutModifiers(eventModifierFlags: .function) == .function)
    #expect(ShortcutModifiers(eventModifierFlags: [.function, .control]) == [.function, .control])
  }

  @Test func keyShortcutDropsFunctionFlagAddedByArrowKeys() {
    let modifiers = ShortcutRecorder.keyShortcutModifiers(from: [.command, .function, .numericPad])
    #expect(modifiers == .command)
  }

  @Test func functionAloneIsAModifierOnlyShortcut() {
    #expect(ShortcutModifiers.function.canBeModifierOnlyShortcut)
    #expect(ShortcutModifiers([.control, .option]).canBeModifierOnlyShortcut)
  }

  @Test(arguments: [ShortcutModifiers.command, .option, .control, .shift, []])
  func otherSingleModifiersAreRejected(_ modifiers: ShortcutModifiers) {
    #expect(!modifiers.canBeModifierOnlyShortcut)
  }

  @Test func releasingKeysOneByOneKeepsTheFullCombination() {
    let pending: ShortcutModifiers = [.function, .control]
    #expect(!ShortcutRecorder.shouldUpdatePending(pending, to: .function))
    #expect(ShortcutRecorder.shouldUpdatePending([], to: .function))
    #expect(ShortcutRecorder.shouldUpdatePending(.function, to: pending))
  }

  @Test func labelsShowFnFirst() {
    let fnAlone = Shortcut(keyCode: Shortcut.modifierOnlyKeyCode, modifiers: .function)
    let fnControl = Shortcut(keyCode: Shortcut.modifierOnlyKeyCode, modifiers: [.control, .function])
    #expect(fnAlone.labels == ["fn"])
    #expect(fnControl.labels == ["fn", "⌃"])
  }

  @Test func storedShortcutsWithoutFunctionStillDecode() throws {
    let legacy = Shortcut(keyCode: Shortcut.modifierOnlyKeyCode, modifiers: [.control, .option])
    let decoded = try JSONDecoder().decode(Shortcut.self, from: JSONEncoder().encode(legacy))
    #expect(decoded == legacy)
    #expect(!decoded.modifiers.contains(.function))
  }
}
