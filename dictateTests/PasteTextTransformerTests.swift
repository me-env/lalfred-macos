import Foundation
import Testing
@testable import L_Alfred


struct PasteTextTransformerTests {
  @Test func returnsTextUnchangedWhenNoContext() {
    let result = PasteTextTransformer.transform("Hello world", context: nil)
    #expect(result == "Hello world")
  }

  @Test func lowercasesAShortTextTheTaggerReadsAsANameAlone() {
    let result = PasteTextTransformer.transform("Mais", context: CursorTextContext(textBeforeCursor: "Je pense que c'est bien "))
    #expect(result == "mais")
    let withName = PasteTextTransformer.transform("Avec Claude.", context: CursorTextContext(textBeforeCursor: "on a fait le test "))
    #expect(withName == "avec Claude.")
  }

  @Test func keepsANameReadInItsSentence() {
    let result = PasteTextTransformer.transform("Google.", context: CursorTextContext(textBeforeCursor: "it was built by "))
    #expect(result == "Google.")
  }

  @Test func returnsEmptyTextUnchanged() {
    let result = PasteTextTransformer.transform(
      "",
      context: CursorTextContext(previousCharacter: "o", previousNonWhitespaceCharacter: "o")
    )
    #expect(result == "")
  }

  @Test func ignoresZeroWidthCharacterInEmptySlateLine() {
    let result = PasteTextTransformer.transform(
      "Hello world",
      context: CursorTextContext(textBeforeCursor: "\u{FEFF}")
    )
    #expect(result == "Hello world")
  }

  @Test func lowercasesWithoutSpaceAfterOpeningParenthesis() {
    let result = PasteTextTransformer.transform(
      "Hello world",
      context: CursorTextContext(textBeforeCursor: "(")
    )
    #expect(result == "hello world")
  }

  @Test func lowercasesWithoutSpaceAfterOpeningBracketMidSentence() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(textBeforeCursor: "See [")
    )
    #expect(result == "hello")
  }

  @Test func keepsCapitalizationAfterSentenceTerminatorWithSpace() {
    let result = PasteTextTransformer.transform(
      "Hello world",
      context: CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: ".")
    )
    #expect(result == "Hello world")
  }

  @Test func keepsCapitalizationAfterQuestionMark() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: "?")
    )
    #expect(result == "Hello")
  }

  @Test func keepsCapitalizationAfterSlash() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: "/", previousNonWhitespaceCharacter: "/")
    )
    #expect(result == " Hello")
  }

  @Test func keepsCapitalizationAfterExclamation() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: "!")
    )
    #expect(result == "Hello")
  }

  @Test(arguments: [
    "OK, let's go",
    "OKLAHOMA",
    "USA today",
    "API calls",
    "I left",
    "I'm here",
    "I’ll go",
    "Paris is nice",
  ])
  func keepsTheCapitalOfWordsCapitalizedMidSentence(text: String) {
    let result = PasteTextTransformer.transform(
      text,
      context: CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: ",")
    )
    #expect(result == text)
  }

  @Test func keepsTheCapitalOfProperNouns() {
    let context = CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: "k")
    #expect(PasteTextTransformer.transform("Lalfred knows", context: context, properNouns: ["Lalfred"]) == "Lalfred knows")
    #expect(PasteTextTransformer.transform("Lalfred knows", context: context) == "lalfred knows")
  }

  @Test func lowercasesWordsWithALowercaseSecondLetter() {
    let context = CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: ",")
    #expect(PasteTextTransformer.transform("Ok, let's go", context: context) == "ok, let's go")
    #expect(PasteTextTransformer.transform("It works", context: context) == "it works")
  }

  @Test func lowercasesWhenPreviousNonWhitespaceIsLetter() {
    let result = PasteTextTransformer.transform(
      "Hello world",
      context: CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: "o")
    )
    #expect(result == "hello world")
  }

  @Test func lowercasesWhenPreviousNonWhitespaceIsComma() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: " ", previousNonWhitespaceCharacter: ",")
    )
    #expect(result == "hello")
  }

  @Test func prependsSpaceAndLowercasesWhenStuckToPreviousLetter() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: "o", previousNonWhitespaceCharacter: "o")
    )
    #expect(result == " hello")
  }

  @Test func prependsSpaceWhenStuckToDigit() {
    let result = PasteTextTransformer.transform(
      "items",
      context: CursorTextContext(previousCharacter: "5", previousNonWhitespaceCharacter: "5")
    )
    #expect(result == " items")
  }

  @Test func doesNotPrependSpaceWhenAlreadyStartsWithSpace() {
    let result = PasteTextTransformer.transform(
      " hello",
      context: CursorTextContext(previousCharacter: "o", previousNonWhitespaceCharacter: "o")
    )
    #expect(result == " hello")
  }

  @Test func prependsSpaceWhenStuckToCommaAndLowercases() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: ",", previousNonWhitespaceCharacter: ",")
    )
    #expect(result == " hello")
  }

  @Test func prependsSpaceWhenStuckToDotAndKeepsCapitalization() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: ".", previousNonWhitespaceCharacter: ".")
    )
    #expect(result == " Hello")
  }

  @Test func prependsSpaceWhenStuckToColon() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(previousCharacter: ":", previousNonWhitespaceCharacter: ":")
    )
    #expect(result == " hello")
  }

  @Test func doesNotPrependSpaceWhenAtStartOfField() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: .empty
    )
    #expect(result == "Hello")
  }

  @Test func doesNotLowercaseWhenFirstCharIsAlreadyLowercase() {
    let result = PasteTextTransformer.transform(
      "hello",
      context: CursorTextContext(previousCharacter: "o", previousNonWhitespaceCharacter: "o")
    )
    #expect(result == " hello")
  }

  @Test func keepsCapitalizationWhenLineBreakBeforeCursor() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(
        previousCharacter: "\n",
        previousNonWhitespaceCharacter: "o",
        hasLineBreakBeforeCursor: true
      )
    )
    #expect(result == "Hello")
  }

  @Test func keepsCapitalizationAfterCarriageReturn() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(
        previousCharacter: "\r",
        previousNonWhitespaceCharacter: "o",
        hasLineBreakBeforeCursor: true
      )
    )
    #expect(result == "Hello")
  }

  @Test func keepsCapitalizationAfterUnicodeLineSeparator() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(
        previousCharacter: "\u{2028}",
        previousNonWhitespaceCharacter: "o",
        hasLineBreakBeforeCursor: true
      )
    )
    #expect(result == "Hello")
  }

  @Test func doesNotPrependSpaceAfterLineBreak() {
    let result = PasteTextTransformer.transform(
      "Hello",
      context: CursorTextContext(
        previousCharacter: "\n",
        previousNonWhitespaceCharacter: "o",
        hasLineBreakBeforeCursor: true
      )
    )
    #expect(result == "Hello")
  }
}
