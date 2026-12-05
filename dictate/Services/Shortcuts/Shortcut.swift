import Foundation

struct Shortcut: Codable, Hashable, Sendable {
  static let modifierOnlyKeyCode = UInt16.max

  var keyCode: UInt16
  var modifiers: ShortcutModifiers

  var isModifierOnly: Bool {
    keyCode == Self.modifierOnlyKeyCode && !modifiers.isEmpty
  }
  
  var labels: [String] {
    var tokens: [String] = []
    
    if self.modifiers.contains(.function) {
      tokens.append("fn")
    }
    if self.modifiers.contains(.control) {
      tokens.append("⌃")
    }
    if self.modifiers.contains(.option) {
      tokens.append("⌥")
    }
    if self.modifiers.contains(.shift) {
      tokens.append("⇧")
    }
    if self.modifiers.contains(.command) {
      tokens.append("⌘")
    }
    
    if !isModifierOnly {
      tokens.append(KeyCode.displayLabel(for: self.keyCode))
    }
    return tokens
  }
}

struct ShortcutModifiers: OptionSet, Codable, Hashable {
  let rawValue: UInt8
  
  static let command = Self(rawValue: 1 << 0)
  static let option = Self(rawValue: 1 << 1)
  static let control = Self(rawValue: 1 << 2)
  static let shift = Self(rawValue: 1 << 3)
  static let function = Self(rawValue: 1 << 4)

  var count: Int {
    rawValue.nonzeroBitCount
  }

  /// A lone fn is accepted; any other single modifier would fire on every ordinary use of that key.
  var canBeModifierOnlyShortcut: Bool {
    count >= 2 || self == .function
  }
}
