import Foundation
import NaturalLanguage


/// Capitalization of text that continues a sentence instead of starting one, shared by the paste
/// at the cursor and the join of segment transcripts.
nonisolated enum SentenceContinuation {
  /// Punctuation that ends a sentence, Latin and CJK.
  static let sentenceTerminators: Set<Character> = [".", "!", "?", "…", "。", "！", "？", "．"]
  /// Closing quotes and brackets, which stand after the punctuation they close: `He said "Done."`.
  private static let closingCharacters: Set<Character> = ["\"", "”", "’", "'", ")", "]", "}", "»", "」", "』"]
  private static let apostrophes: Set<Character> = ["'", "’"]

  /// Whether `text` ends with sentence punctuation, possibly followed by closing quotes or brackets.
  static func endsSentence<S: StringProtocol>(_ text: S) -> Bool {
    guard let last = text.last(where: { !$0.isWhitespace && !closingCharacters.contains($0) }) else { return false }
    return sentenceTerminators.contains(last)
  }

  /// `text` with its first letter lowercased.
  static func lowercasingFirstLetter<S: StringProtocol>(of text: S) -> String {
    guard let first = text.first else { return String(text) }
    return first.lowercased() + text.dropFirst()
  }

  /// `text` lowercased at its start, unless its first word keeps its capital anywhere in a sentence:
  /// an acronym ("OK", "USA"), "I" and its contractions, or a proper noun. `preceding` is the text
  /// it continues, if known: alone, a short text's first word is often mistaken for a name.
  static func continuingSentence(_ text: String, after preceding: String = "", properNouns: Set<String> = []) -> String {
    let word = firstWord(of: text)
    guard word.first?.isUppercase == true,
          !isAcronym(word),
          !isFirstPersonPronoun(word),
          !properNouns.contains(String(word)),
          !isTaggedAsName(firstWordOf: text, after: preceding) else { return text }
    return lowercasingFirstLetter(of: text)
  }

  /// The leading letters and apostrophes: "I'm" in "I'm here".
  static func firstWord(of text: String) -> Substring {
    text.prefix { $0.isLetter || apostrophes.contains($0) }
  }

  /// A word whose second letter is a capital too: "OK", "USA", "APIs".
  private static func isAcronym(_ word: Substring) -> Bool {
    word.dropFirst().first?.isUppercase == true
  }

  /// "I", "I'm", "I'll", "I’d"...
  private static func isFirstPersonPronoun(_ word: Substring) -> Bool {
    word == "I" || (word.hasPrefix("I") && word.dropFirst().first.map(apostrophes.contains) == true)
  }

  /// A person, place or organization name per the on-device tagger, read after `preceding`:
  /// "Mais", "Puis" or "Avec" alone are tagged as names, but not once the sentence leads to them.
  private static func isTaggedAsName(firstWordOf text: String, after preceding: String) -> Bool {
    let context = preceding.isEmpty ? "" : String(preceding.suffix(taggerContextLength)) + " "
    let tagged = context + text
    let tagger = NLTagger(tagSchemes: [.nameType])
    tagger.string = tagged
    let (tag, _) = tagger.tag(at: tagged.index(tagged.startIndex, offsetBy: context.count), unit: .word, scheme: .nameType)
    return tag == .personalName || tag == .placeName || tag == .organizationName
  }

  /// Enough of the preceding text for the tagger to read the sentence around the word.
  private static let taggerContextLength = 200
}
