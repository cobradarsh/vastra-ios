import Foundation
import Security
import UIKit

enum Paths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Vastra", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let caches: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    static var stateFile: URL { support.appendingPathComponent("vastra.json") }
    /// Pictures for the demo data (drawn by the app, never mixed with the owner's own).
    static var demo: URL { caches.appendingPathComponent("vastra-demo", isDirectory: true) }
}

enum Pref {
    static let model = "vs.model"
    /// Set once a saved choice of model has moved on to its 5.6 version.
    static let renewed56 = "vs.model.renewed56"
    static let workspace = "vs.workspace"
    static let keyHeader = "vs.keyHeader"
    static let theme = "vs.theme"
    static let learn = "vs.learnFromChecks"
    static let seenWelcome = "vs.seenWelcome"

    static var d: UserDefaults { .standard }

    static func register() {
        d.register(defaults: [model: ClaudeModel.default, workspace: "", keyHeader: false, theme: Palette.defaultID, learn: true])
        ClaudeModel.renewChoice(in: d, key: model, done: renewed56)
    }
}

/// The Claude API key lives in the Keychain, on this device only.
enum Keychain {
    static let service = "com.cobradarsh.vastra"
    static let claudeKey = "claude-api-key"

    static func set(_ value: String?, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard let v = value, !v.isEmpty, let data = v.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

/// Where the API key is kept: the Keychain, or, when a re-signed copy of the app is refused the Keychain, a file in
/// the app's own folder that is readable only while the phone is unlocked and is left out of backups.
enum Secrets {
    private static func file(_ account: String) -> URL { Paths.support.appendingPathComponent("secret-\(account).bin") }

    @discardableResult
    static func set(_ value: String?, for account: String) -> Bool {
        Keychain.set(value, for: account)
        var url = file(account)
        try? FileManager.default.removeItem(at: url)
        guard let v = value, !v.isEmpty else { return true }
        if Keychain.get(account) == v { return true }
        do {
            try Data(v.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
            return true
        } catch {
            return false
        }
    }

    static func get(_ account: String) -> String? {
        if let v = Keychain.get(account), !v.isEmpty { return v }
        guard let d = try? Data(contentsOf: file(account)), let v = String(data: d, encoding: .utf8), !v.isEmpty else { return nil }
        return v
    }

    /// "keychain", "file" or "none": where the value for this account is right now.
    static func place(_ account: String) -> String {
        if let v = Keychain.get(account), !v.isEmpty { return "keychain" }
        return FileManager.default.fileExists(atPath: file(account).path) ? "file" : "none"
    }
}

enum Haptic {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

extension Bundle {
    var version: String { (object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "" }
    var build: String { (object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "" }
}
