import Foundation

/// The languages Scribe listens for, in order: the first is the main one, the others are also recognized
/// when the speaker switches mid-sentence. Empty means Auto.
nonisolated struct ScribeLanguageSelection: Equatable {
  let codes: [String]

  init(codes: [String]) {
    var seen = Set<String>()
    self.codes = codes.filter { !$0.isEmpty && seen.insert($0).inserted }
  }

  /// Secondary languages only count alongside a main one, so they are dropped when there is none.
  init(mainCode: String, encodedSecondaryCodes: String) {
    guard !mainCode.isEmpty else {
      self.init(codes: [])
      return
    }
    self.init(codes: [mainCode] + Self.decode(encodedSecondaryCodes))
  }

  var mainCode: String? { codes.first }

  var secondaryCodes: [String] { Array(codes.dropFirst()) }

  var encodedSecondaryCodes: String { secondaryCodes.joined(separator: ",") }

  func contains(_ code: String) -> Bool {
    codes.contains(code)
  }

  /// Removing the main language promotes the next one; adding one appends it after the others.
  func toggling(_ code: String) -> ScribeLanguageSelection {
    guard contains(code) else { return ScribeLanguageSelection(codes: codes + [code]) }
    return ScribeLanguageSelection(codes: codes.filter { $0 != code })
  }

  static func decode(_ encoded: String) -> [String] {
    encoded.split(separator: ",").map(String.init)
  }
}
