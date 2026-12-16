import Foundation

struct TinyASRModelInfo: Identifiable, Hashable, Sendable {
    /// Model filename without `.gz`, e.g. `"fa.tzf"`, `"en-ru-uk.tzf"`.
    let file: String
    /// Human-readable display name matching tinyasr's web catalog.
    let name: String
    /// Supported language codes inside this model file.
    let langs: [String]
    /// Approximate gzip download size in MiB.
    let sizeMB: Double

    var id: String { file }

    /// Raw GitHub download URL for the gzipped model file.
    var downloadURL: URL {
        URL(string: "https://raw.githubusercontent.com/dkaraush/tinyasr/main/models/\(file).gz")!
    }

    /// Formatted size string, e.g. `"35.8 MB"`.
    var sizeLabel: String {
        String(format: "%.1f MB", sizeMB)
    }

    /// Native display name for a language code inside this model.
    static func displayName(for code: String) -> String {
        let base = code.split(separator: "-").first.map { String($0).lowercased() } ?? code.lowercased()
        let baseKey = base.split(separator: "_").first.map(String.init) ?? base
        let native = nativeLanguageNames[code] ?? nativeLanguageNames[base] ?? nativeLanguageNames[baseKey]
            ?? Locale(identifier: "en").localizedString(forLanguageCode: baseKey)
            ?? code

        let parts = code.split(separator: "-").dropFirst()
        if parts.isEmpty {
            if code == "sr_latn" {
                return "Srpski (Latinica)"
            }
            return native
        }
        let suffix = parts.map { subtag -> String in
            let s = String(subtag)
            switch s {
            case "Hans": return "Simplified"
            case "Hant": return "Traditional"
            case "Latn": return "Latin"
            case "Cyrl": return "Cyrillic"
            case "Deva": return "Devanagari"
            case "Hira": return "Hiragana"
            case "Kana": return "Katakana"
            case "EG": return "Egypt"
            case "IQ": return "Iraq"
            case "MA": return "Morocco"
            case "DZ": return "Algeria"
            case "TN": return "Tunisia"
            case "LY": return "Libya"
            case "SD": return "Sudan"
            case "YE": return "Yemen"
            case "MR": return "Mauritania"
            default: return s
            }
        }.joined(separator: ", ")

        return "\(native) (\(suffix))"
    }

    /// True if the language is written right-to-left (Persian, Arabic, Hebrew, Urdu, Sorani Kurdish).
    static func isRTL(code: String) -> Bool {
        let base = code.split(separator: "-").first.map { String($0).lowercased() } ?? code.lowercased()
        if ["fa", "ar", "he", "ur"].contains(base) { return true }
        if code.lowercased().contains("sorani") { return true }
        return false
    }

    private static let nativeLanguageNames: [String: String] = [
        "en": "English",
        "ru": "Русский",
        "uk": "Українська",
        "es": "Español",
        "it": "Italiano",
        "pt": "Português",
        "uz": "Oʻzbekcha",
        "fa": "فارسی (Persian)",
        "km": "ខ្មែរ (Khmer)",
        "ar": "العربية (Arabic)",
        "id": "Bahasa Indonesia",
        "ms": "Bahasa Melayu",
        "fr": "Français",
        "de": "Deutsch",
        "zh": "中文 (Chinese)",
        "tr": "Türkçe",
        "az": "Azərbaycan dili",
        "hi": "हिन्दी (Hindi)",
        "mr": "मराठी (Marathi)",
        "ur": "اردو (Urdu)",
        "pl": "Polski",
        "cs": "Čeština",
        "sk": "Slovenčina",
        "bg": "Български",
        "sr": "Српски",
        "sr_latn": "Srpski (Latinica)",
        "hr": "Hrvatski",
        "bs": "Bosanski",
        "sl": "Slovenščina",
        "mk": "Македонски",
        "ko": "한국어 (Korean)",
        "vi": "Tiếng Việt",
        "nl": "Nederlands",
        "sv": "Svenska",
        "no": "Norsk",
        "da": "Dansk",
        "is": "Íslenska",
        "af": "Afrikaans",
        "ja": "日本語 (Japanese)",
        "he": "עברית (Hebrew)",
        "kk": "Қазақша",
        "ky": "Кыргызча",
        "th": "ไทย (Thai)",
        "lo": "ລາວ (Lao)",
        "my": "မြန်မာ (Burmese)",
        "gu": "ગુજરાતી (Gujarati)",
        "bn": "বাংলা (Bengali)",
        "pa": "ਪੰਜਾਬੀ (Punjabi)",
        "si": "සිංහල (Sinhala)",
        "or": "ଓଡ଼ିଆ (Odia)",
        "as": "অসমীয়া (Assamese)",
        "ta": "தமிழ் (Tamil)",
        "te": "తెలుగు (Telugu)",
        "kn": "ಕನ್ನಡ (Kannada)",
        "ml": "മലയാളം (Malayalam)",
        "hu": "Magyar",
        "fi": "Suomi",
        "et": "Eesti",
        "ro": "Română",
        "sq": "Shqip",
        "el": "Ελληνικά (Greek)",
        "ka": "ქართული (Georgian)",
        "hy": "Հայերեն (Armenian)",
        "yue": "廣東話 (Cantonese)",
        "lt": "Lietuvių",
        "lv": "Latviešu",
        "ku": "Kurdî (Kurdish)",
        "tt": "Татарча",
        "ba": "Башҡортса",
        "mn": "Монгол",
        "tg": "Тоҷикӣ",
        "tk": "Türkmençe",
        "am": "አማርኛ (Amharic)",
        "be": "Беларуская",
    ]
}

enum TinyASRModelCatalog {
    static let vadFileName = "silero_vad.onnx"
    static let vadDownloadURL = URL(string: "https://raw.githubusercontent.com/dkaraush/tinyasr/main/models/silero_vad.onnx.gz")!

    static let paraFileName = "tinypar.tpar"
    static let paraDownloadURL = URL(string: "https://raw.githubusercontent.com/dkaraush/tinyasr/main/models/tinypar.tpar.gz")!

    /// Exact model catalog from https://github.com/dkaraush/tinyasr (75 languages across 37 models).
    static let models: [TinyASRModelInfo] = [
        TinyASRModelInfo(file: "fa.tzf", name: "Persian (فارسی)", langs: ["fa"], sizeMB: 35.8),
        TinyASRModelInfo(file: "en-ru-uk.tzf", name: "English, Russian, Ukrainian", langs: ["en", "ru", "uk"], sizeMB: 33.4),
        TinyASRModelInfo(file: "en-es-it-pt.tzf", name: "English, Spanish, Italian, Portuguese", langs: ["en", "es", "it", "pt"], sizeMB: 32.2),
        TinyASRModelInfo(file: "ar.tzf", name: "Arabic (standard + 11 dialects)", langs: ["ar", "ar-EG", "ar-Levantine", "ar-Gulf", "ar-IQ", "ar-MA", "ar-DZ", "ar-TN", "ar-LY", "ar-SD", "ar-YE", "ar-MR"], sizeMB: 31.3),
        TinyASRModelInfo(file: "fr-de.tzf", name: "French, German", langs: ["fr", "de"], sizeMB: 32.3),
        TinyASRModelInfo(file: "tr-az.tzf", name: "Turkish, Azerbaijani", langs: ["tr", "az"], sizeMB: 31.3),
        TinyASRModelInfo(file: "zh.tzf", name: "Chinese (Simplified, Traditional)", langs: ["zh-Hans", "zh-Hant"], sizeMB: 37.2),
        TinyASRModelInfo(file: "ja.tzf", name: "Japanese (Standard, Hiragana, Katakana)", langs: ["ja", "ja-Hira", "ja-Kana"], sizeMB: 37.0),
        TinyASRModelInfo(file: "ko.tzf", name: "Korean", langs: ["ko"], sizeMB: 36.0),
        TinyASRModelInfo(file: "hi-mr-ur.tzf", name: "Hindi, Marathi, Urdu", langs: ["hi", "hi-Deva", "mr", "mr-Deva", "ur"], sizeMB: 31.8),
        TinyASRModelInfo(file: "nl-sv-no-da-is-af.tzf", name: "Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans", langs: ["nl", "sv", "no-Bokmål", "no-Nynorsk", "da", "is", "af"], sizeMB: 36.5),
        TinyASRModelInfo(file: "pl-cs-sk.tzf", name: "Polish, Czech, Slovak", langs: ["pl", "cs", "sk"], sizeMB: 31.8),
        TinyASRModelInfo(file: "id-ms.tzf", name: "Indonesian, Malay", langs: ["id", "ms"], sizeMB: 31.3),
        TinyASRModelInfo(file: "vi.tzf", name: "Vietnamese", langs: ["vi"], sizeMB: 35.1),
        TinyASRModelInfo(file: "he.tzf", name: "Hebrew", langs: ["he"], sizeMB: 36.1),
        TinyASRModelInfo(file: "ku.tzf", name: "Kurdish (Kurmanji, Sorani)", langs: ["ku-Kurmanji", "ku-Sorani"], sizeMB: 35.1),
        TinyASRModelInfo(file: "uz.tzf", name: "Uzbek", langs: ["uz-Latn", "uz-Latin-Russian", "uz-Cyrl"], sizeMB: 34.2),
        TinyASRModelInfo(file: "en-km.tzf", name: "English, Khmer", langs: ["en", "km"], sizeMB: 30.1),
        TinyASRModelInfo(file: "bg-sr-hr-bs-sl-mk.tzf", name: "Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian", langs: ["bg", "sr", "sr_latn", "hr", "bs", "sl", "mk"], sizeMB: 35.8),
        TinyASRModelInfo(file: "kk-ky.tzf", name: "Kazakh, Kyrgyz", langs: ["kk", "ky"], sizeMB: 36.0),
        TinyASRModelInfo(file: "th-lo.tzf", name: "Thai, Lao", langs: ["th", "lo"], sizeMB: 35.1),
        TinyASRModelInfo(file: "my.tzf", name: "Burmese", langs: ["my"], sizeMB: 34.2),
        TinyASRModelInfo(file: "gu-bn-pa-si-or-as.tzf", name: "Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese", langs: ["gu", "bn", "pa", "si", "or", "as"], sizeMB: 36.5),
        TinyASRModelInfo(file: "ta-te-kn-ml.tzf", name: "Tamil, Telugu, Kannada, Malayalam", langs: ["ta", "te", "kn", "ml"], sizeMB: 37.0),
        TinyASRModelInfo(file: "hu-fi-et.tzf", name: "Hungarian, Finnish, Estonian", langs: ["hu", "fi", "et"], sizeMB: 36.2),
        TinyASRModelInfo(file: "ro-sq.tzf", name: "Romanian, Albanian", langs: ["ro", "sq"], sizeMB: 35.1),
        TinyASRModelInfo(file: "el.tzf", name: "Greek", langs: ["el"], sizeMB: 34.2),
        TinyASRModelInfo(file: "ka-hy.tzf", name: "Georgian, Armenian", langs: ["ka", "hy"], sizeMB: 35.1),
        TinyASRModelInfo(file: "yue.tzf", name: "Cantonese", langs: ["yue"], sizeMB: 37.9),
        TinyASRModelInfo(file: "lt-lv.tzf", name: "Lithuanian, Latvian", langs: ["lt", "lv"], sizeMB: 35.1),
        TinyASRModelInfo(file: "tt-ba.tzf", name: "Tatar, Bashkir", langs: ["tt", "ba"], sizeMB: 36.0),
        TinyASRModelInfo(file: "mn.tzf", name: "Mongolian", langs: ["mn"], sizeMB: 35.0),
        TinyASRModelInfo(file: "tg.tzf", name: "Tajik", langs: ["tg"], sizeMB: 35.0),
        TinyASRModelInfo(file: "tk.tzf", name: "Turkmen", langs: ["tk"], sizeMB: 35.0),
        TinyASRModelInfo(file: "am.tzf", name: "Amharic", langs: ["am"], sizeMB: 35.0),
        TinyASRModelInfo(file: "be.tzf", name: "Belarusian", langs: ["be"], sizeMB: 35.1),
        TinyASRModelInfo(file: "bn.tzf", name: "Bengali", langs: ["bn"], sizeMB: 34.2),
    ]

    static func model(forFile file: String) -> TinyASRModelInfo? {
        models.first(where: { $0.file == file })
    }
}
