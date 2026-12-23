import Foundation


enum TranscriptionProvider: String, CaseIterable, Identifiable {
  /// The stored value predates Scribe v3, so saved settings keep it.
  case scribe = "scribe_v2"
  case voxtral = "voxtral_mini"

  static let defaultProvider: TranscriptionProvider = .scribe

  var id: String { rawValue }

  nonisolated var displayName: String {
    switch self {
    case .scribe:
      return "Scribe v3"
    case .voxtral:
      return "Voxtral 3.1"
    }
  }

  /// The service whose API key this model needs.
  var apiKeyProvider: APIKeyProvider {
    switch self {
    case .scribe:
      return .elevenLabs
    case .voxtral:
      return .mistral
    }
  }

  var languageCodeKey: String {
    switch self {
    case .scribe:
      return AppDefaultsKey.languageCodeScribeV2
    case .voxtral:
      return AppDefaultsKey.languageCodeVoxtral
    }
  }

  /// Nil when the provider has no transcript edit.
  var transcriptEditKey: String? {
    switch self {
    case .scribe:
      return AppDefaultsKey.transcriptEditScribeV2
    case .voxtral:
      return nil
    }
  }

  /// How many dictionary words a request carries at most; the most recently added ones are kept.
  var maxKeyterms: Int {
    switch self {
    case .scribe:
      return KeyTermsStore.maxRequestTerms
    case .voxtral:
      return 100
    }
  }

  /// Why this provider doesn't receive a dictionary term; nil when the term is sent.
  nonisolated func ignoredKeytermReason(_ term: String) -> String? {
    switch self {
    case .scribe:
      return nil
    case .voxtral:
      let hasSeparator = term.contains { $0.isWhitespace || $0 == "," }
      return hasSeparator ? "Ignored by \(displayName): only single words without commas are supported." : nil
    }
  }

  /// Codes offered in the language settings.
  var languageCodes: [String] {
    switch self {
    case .scribe:
      return TranscriptionLanguages.codes
    case .voxtral:
      return TranscriptionLanguages.voxtralCodes
    }
  }
}

/// The transcription options saved in settings, read when a transcription starts.
struct TranscriptionSettings {
  static let transcriptEditMaxLength = 2000

  let provider: TranscriptionProvider
  /// Natural-language instruction applied to the transcript; nil when unset.
  let transcriptEdit: String?
  /// Main language of the selected provider; nil lets the model detect it.
  let languageCode: String?
  /// Other languages Scribe recognizes besides the main one; empty without a main language.
  let secondaryLanguageCodes: [String]

  static func load(from userDefaults: UserDefaults = .standard) -> TranscriptionSettings {
    let provider = userDefaults.string(forKey: AppDefaultsKey.transcriptionProvider)
      .flatMap(TranscriptionProvider.init(rawValue:)) ?? .defaultProvider

    let transcriptEdit = (provider.transcriptEditKey.flatMap(userDefaults.string(forKey:)) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .prefix(transcriptEditMaxLength)

    let languageCode = userDefaults.string(forKey: provider.languageCodeKey) ?? ""

    return TranscriptionSettings(
      provider: provider,
      transcriptEdit: transcriptEdit.isEmpty ? nil : String(transcriptEdit),
      languageCode: languageCode.isEmpty ? nil : languageCode,
      secondaryLanguageCodes: secondaryLanguageCodes(for: provider, mainCode: languageCode, in: userDefaults)
    )
  }

  private static func secondaryLanguageCodes(
    for provider: TranscriptionProvider,
    mainCode: String,
    in userDefaults: UserDefaults
  ) -> [String] {
    guard provider == .scribe else { return [] }
    let encoded = userDefaults.string(forKey: AppDefaultsKey.secondaryLanguageCodesScribe) ?? ""
    return ScribeLanguageSelection(mainCode: mainCode, encodedSecondaryCodes: encoded).secondaryCodes
  }
}

/// ISO 639-1 codes offered in settings; Scribe accepts more, these are the common ones.
nonisolated enum TranscriptionLanguages {
  static let codes: [String] = [
    "af", "ar", "bg", "bn", "ca", "cs", "cy", "da", "de", "el", "en", "es", "et", "eu", "fa",
    "fi", "fr", "ga", "gl", "gu", "he", "hi", "hr", "hu", "id", "is", "it", "ja", "kn", "ko",
    "lt", "lv", "ml", "mr", "ms", "nl", "no", "pa", "pl", "pt", "ro", "ru", "sk", "sl", "sr",
    "sv", "sw", "ta", "te", "th", "tl", "tr", "uk", "ur", "vi", "zh",
  ].sorted { displayName(for: $0).localizedCompare(displayName(for: $1)) == .orderedAscending }

  /// Voxtral 3.1 covers about 50 languages, but Mistral hasn't published the list yet; these are the ones
  /// Voxtral Mini Transcribe 2 was documented for.
  static let voxtralCodes: [String] = [
    "ar", "de", "en", "es", "fr", "hi", "it", "ja", "ko", "nl", "pt", "ru", "zh",
  ].sorted { displayName(for: $0).localizedCompare(displayName(for: $1)) == .orderedAscending }

  static func displayName(for code: String) -> String {
    Locale.current.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
  }
}
