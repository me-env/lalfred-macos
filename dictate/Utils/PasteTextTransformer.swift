import Foundation
import os

private let logger = Logger(subsystem: "fr.lalfred.dictate", category: "PasteTextTransformer")

struct RawCursorTextContext: Equatable, Hashable {
  let text: String
  let cursorPosition: Int
  
  /// Text up to the cursor. The cursor offset is in UTF-16 units (as AX reports it)
  /// and is clamped, since some apps report offsets past the end of `AXValue`.
  var textBeforeCursor: Substring {
    let offset = min(max(cursorPosition, 0), text.utf16.count)
    let index = String.Index(utf16Offset: offset, in: text)
    return text[..<index]
  }

  /// Text after the cursor, see ``textBeforeCursor``.
  var textAfterCursor: Substring {
    let offset = min(max(cursorPosition, 0), text.utf16.count)
    let index = String.Index(utf16Offset: offset, in: text)
    return text[index...]
  }
}

struct CursorTextContext: Equatable, Hashable {
  let previousCharacter: Character?
  let previousNonWhitespaceCharacter: Character?
  let hasLineBreakBeforeCursor: Bool
  /// The end of the text before the cursor, so the name tagger reads the pasted text in its sentence.
  let precedingText: String

  init(
    previousCharacter: Character?,
    previousNonWhitespaceCharacter: Character?,
    hasLineBreakBeforeCursor: Bool = false,
    precedingText: String = ""
  ) {
    self.previousCharacter = previousCharacter
    self.previousNonWhitespaceCharacter = previousNonWhitespaceCharacter
    self.hasLineBreakBeforeCursor = hasLineBreakBeforeCursor
    self.precedingText = precedingText
  }

  /// How much of the text before the cursor is kept as `precedingText`.
  private static let precedingTextLength = 200

  /// Zero-width characters editors insert to hold the caret, like the U+FEFF Slate puts
  /// in an empty line (Discord). They are invisible, so they don't count as text.
  private static let zeroWidthCharacters: Set<Character> = ["\u{FEFF}", "\u{200B}", "\u{200C}", "\u{200D}", "\u{2060}"]

  /// Derives the context from whatever text sits before the cursor.
  init<S: StringProtocol>(textBeforeCursor rawPrefix: S) {
    let prefix = rawPrefix.filter { !Self.zeroWidthCharacters.contains($0) }
    var previousNonWhitespaceCharacter: Character? = nil
    var hasLineBreakBeforeCursor = false

    for ch in prefix.reversed() {
      if ch.isNewline {
        hasLineBreakBeforeCursor = true
      } else if !ch.isWhitespace {
        previousNonWhitespaceCharacter = ch
        break
      }
    }

    self.init(
      previousCharacter: prefix.last,
      previousNonWhitespaceCharacter: previousNonWhitespaceCharacter,
      hasLineBreakBeforeCursor: hasLineBreakBeforeCursor,
      precedingText: String(prefix.suffix(Self.precedingTextLength))
    )
  }

  static let empty = CursorTextContext(
    previousCharacter: nil,
    previousNonWhitespaceCharacter: nil,
    hasLineBreakBeforeCursor: false
  )

  var description: String {
    "CursorTextContext(prev: \(previousCharacter.map { "'\($0)'" } ?? "nil"), prevNonWS: \(previousNonWhitespaceCharacter.map { "'\($0)'" } ?? "nil"), lineBreak: \(hasLineBreakBeforeCursor))"
  }
}


enum PasteTextTransformer {
  /// A slash also starts the text anew, as in a path or a slash command.
  private static let sentenceTerminators = SentenceContinuation.sentenceTerminators.union(["/"])
  /// Characters that open a group and hug the text that follows, like "(hello".
  private static let openingCharacters: Set<Character> = ["(", "[", "{", "“", "‘"]

  /// `properNouns` are words that keep their capital when the text continues a sentence.
  static func transform(_ text: String, context: CursorTextContext?, properNouns: Set<String> = []) -> String {
    logger.info("transform \(String(describing: context), privacy: .public)")
    
    guard !text.isEmpty, let context else { return text }

    var output = text
    output = applyLowercaseIfContinuingSentence(output, context: context, properNouns: properNouns)
    output = applyLeadingSpaceIfTouchingPreviousWord(output, context: context)
    return output
  }

  private static func applyLowercaseIfContinuingSentence(
    _ text: String,
    context: CursorTextContext,
    properNouns: Set<String>
  ) -> String {
    guard let prevNonWS = context.previousNonWhitespaceCharacter,
          !context.hasLineBreakBeforeCursor,
          !sentenceTerminators.contains(prevNonWS) else {
      return text
    }
    return SentenceContinuation.continuingSentence(text, after: context.precedingText, properNouns: properNouns)
  }

  private static func applyLeadingSpaceIfTouchingPreviousWord(
    _ text: String,
    context: CursorTextContext
  ) -> String {
    guard let prev = context.previousCharacter,
          !prev.isWhitespace,
          !openingCharacters.contains(prev),
          let firstChar = text.first,
          !firstChar.isWhitespace else {
      return text
    }
    return " " + text
  }
}
