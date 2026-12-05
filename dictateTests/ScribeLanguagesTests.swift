import Foundation
import Testing
@testable import L_Alfred


@MainActor
struct ScribeLanguagesTests {
  private func formBody(_ client: ScribeClient) -> String {
    String(decoding: client.makeForm(keyterms: []).head, as: UTF8.self)
  }

  private func fieldValues(_ name: String, in body: String) -> [String] {
    body.components(separatedBy: "name=\"\(name)\"\r\n\r\n").dropFirst().map {
      $0.components(separatedBy: "\r\n")[0]
    }
  }

  @Test func formAsksForNumbersAsDigits() {
    #expect(fieldValues("numbers_format", in: formBody(ScribeClient())) == ["digits"])
  }

  @Test func formRepeatsSecondaryLanguagesWithoutTheMainOne() {
    let body = formBody(ScribeClient(languageCode: "fr", secondaryLanguageCodes: ["en", "fr", "de"]))
    #expect(fieldValues("language_code", in: body) == ["fr"])
    #expect(fieldValues("secondary_language_codes", in: body) == ["en", "de"])
  }

  @Test func formSendsNoSecondaryLanguageWithoutAMainOne() {
    let body = formBody(ScribeClient(secondaryLanguageCodes: ["en"]))
    #expect(fieldValues("language_code", in: body).isEmpty)
    #expect(fieldValues("secondary_language_codes", in: body).isEmpty)
  }

  @Test func togglingAddsAfterTheOthersAndRemoves() {
    let selection = ScribeLanguageSelection(codes: []).toggling("fr").toggling("en").toggling("de")
    #expect(selection.mainCode == "fr")
    #expect(selection.secondaryCodes == ["en", "de"])
    #expect(selection.toggling("en").codes == ["fr", "de"])
  }

  @Test func removingTheMainLanguagePromotesTheNextOne() {
    let selection = ScribeLanguageSelection(codes: ["fr", "en", "de"]).toggling("fr")
    #expect(selection.mainCode == "en")
    #expect(selection.encodedSecondaryCodes == "de")
    #expect(selection.toggling("en").toggling("de").mainCode == nil)
  }

  @Test func storedSecondaryLanguagesNeedAMainOne() {
    #expect(ScribeLanguageSelection(mainCode: "", encodedSecondaryCodes: "en,de").codes.isEmpty)
    #expect(ScribeLanguageSelection(mainCode: "fr", encodedSecondaryCodes: "en,fr,,de").codes == ["fr", "en", "de"])
  }

  @Test func settingsCarrySecondaryLanguagesForScribeOnly() {
    let userDefaults = UserDefaults(suiteName: "ScribeLanguagesTests.\(UUID().uuidString)")!
    userDefaults.set("fr", forKey: AppDefaultsKey.languageCodeScribeV2)
    userDefaults.set("en,de", forKey: AppDefaultsKey.secondaryLanguageCodesScribe)
    #expect(TranscriptionSettings.load(from: userDefaults).secondaryLanguageCodes == ["en", "de"])

    userDefaults.set(TranscriptionProvider.voxtral.rawValue, forKey: AppDefaultsKey.transcriptionProvider)
    #expect(TranscriptionSettings.load(from: userDefaults).secondaryLanguageCodes.isEmpty)
  }

  @Test func realtimeSecondaryLanguagesMoveToScribe() {
    let userDefaults = UserDefaults(suiteName: "ScribeLanguagesTests.\(UUID().uuidString)")!
    userDefaults.set("en,de", forKey: "transcription.scribeV2Realtime.secondaryLanguages")
    RemovedRealtimeModels.migrate(in: userDefaults)
    #expect(userDefaults.string(forKey: AppDefaultsKey.secondaryLanguageCodesScribe) == "en,de")
    #expect(userDefaults.string(forKey: "transcription.scribeV2Realtime.secondaryLanguages") == nil)
  }
}
