import Foundation

public final class Localization: ObservableObject {
    public static let shared = Localization()
    public static let supportedLanguages = ["fr", "en", "es", "it"]

    @Published public private(set) var currentLanguage: String
    private var tables: [String: [String: String]] = [:]

    private init() {
        self.currentLanguage = Self.resolveSystemLanguage()
        loadAllTables()
    }

    public static func resolveSystemLanguage() -> String {
        for pref in Locale.preferredLanguages {
            let code = String(pref.prefix(2)).lowercased()
            if supportedLanguages.contains(code) {
                return code
            }
        }
        return "en"
    }

    public func setLanguagePreference(_ pref: String) {
        if pref == "system" || !Self.supportedLanguages.contains(pref) {
            currentLanguage = Self.resolveSystemLanguage()
        } else {
            currentLanguage = pref
        }
    }

    private func loadAllTables() {
        for lang in Self.supportedLanguages {
            if let dict = Self.loadTable(for: lang) {
                tables[lang] = dict
            }
        }
    }

    public static func loadTable(for lang: String) -> [String: String]? {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: lang, withExtension: "json", subdirectory: "Locales"),
            Bundle.module.url(forResource: lang, withExtension: "json", subdirectory: "Locales"),
            Bundle.module.url(forResource: lang, withExtension: "json")
        ]
        for case let url? in candidates {
            if let data = try? Data(contentsOf: url),
               let dict = try? JSONDecoder().decode([String: String].self, from: data) {
                return dict
            }
        }
        return nil
    }

    public func string(_ key: String) -> String {
        if let value = tables[currentLanguage]?[key] {
            return value
        }
        if let fallback = tables["en"]?[key] {
            return fallback
        }
        if let fr = tables["fr"]?[key] {
            return fr
        }
        return key
    }

    public func format(_ key: String, _ args: CVarArg...) -> String {
        let template = string(key)
        guard !args.isEmpty else { return template }
        return String(format: template, locale: Locale(identifier: currentLanguage), arguments: args)
    }

    public func allKeys(for lang: String) -> Set<String> {
        Set(tables[lang]?.keys ?? Dictionary<String, String>().keys)
    }
}

public func L(_ key: String) -> String {
    Localization.shared.string(key)
}

public func L(_ key: String, _ args: CVarArg...) -> String {
    let template = Localization.shared.string(key)
    guard !args.isEmpty else { return template }
    return String(format: template, locale: Locale(identifier: Localization.shared.currentLanguage), arguments: args)
}

/// Les genres sont enregistrés en français (base Config Auto) : traduction à l'affichage.
public func genreLabel(_ genre: String) -> String {
    let keys = [
        "Aventure": "genre.adventure", "Combat": "genre.fighting", "Course": "genre.racing",
        "Gestion": "genre.management", "Plateforme": "genre.platform", "Réflexion": "genre.puzzle",
        "Simulation": "genre.simulation", "Stratégie": "genre.strategy", "Tactique": "genre.tactics",
    ]
    return keys[genre].map { L($0) } ?? genre
}
