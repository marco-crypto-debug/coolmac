import Foundation
import Observation

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case traditionalChinese = "zh-Hant"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .english:
            return "English"
        case .traditionalChinese:
            return "繁體中文"
        }
    }

    public var shortLabel: String {
        switch self {
        case .english:
            return "EN"
        case .traditionalChinese:
            return "繁中"
        }
    }

    public var locale: Locale {
        Locale(identifier: rawValue)
    }
}

@Observable
public final class AppLanguageManager: @unchecked Sendable {
    public static let shared = AppLanguageManager()
    public static let defaultsKey = "coolmac.appLanguage"

    private let userDefaults: UserDefaults

    public var current: AppLanguage {
        didSet {
            guard oldValue != current else { return }
            userDefaults.set(current.rawValue, forKey: Self.defaultsKey)
            onLanguageChanged?()
        }
    }

    public var onLanguageChanged: (() -> Void)?

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        if let raw = userDefaults.string(forKey: Self.defaultsKey),
           let saved = AppLanguage(rawValue: raw) {
            self.current = saved
        } else {
            self.current = .english
        }
    }

    public var isTraditionalChinese: Bool {
        current == .traditionalChinese
    }

    public func t(_ en: String, _ zhHant: String) -> String {
        current == .traditionalChinese ? zhHant : en
    }
}

@inline(__always)
public func L(_ en: String, _ zhHant: String) -> String {
    AppLanguageManager.shared.t(en, zhHant)
}
