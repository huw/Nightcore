import Foundation
import ManagedSettings

/// Stable strings for tokens, which key `Facts.visits`. The prefix keeps the token kind,
/// because the encoded form doesn't.
enum TokenKey {
    static let application = "app:"
    static let category = "category:"
    static let webDomain = "web:"

    static func key<T>(_ token: Token<T>, prefix: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(token)) ?? Data()
        return prefix + data.base64EncodedString()
    }

    static func token<T>(from key: String, prefix: String) -> Token<T>? {
        guard key.hasPrefix(prefix), let data = Data(base64Encoded: String(key.dropFirst(prefix.count))) else {
            return nil
        }
        return try? JSONDecoder().decode(Token<T>.self, from: data)
    }
}

/// Whatever a shield is covering. A shield button is given only one of the three.
struct ShieldTarget {
    var application: ApplicationToken?
    var category: ActivityCategoryToken?
    var webDomain: WebDomainToken?

    var applicationKey: String? { application.map { TokenKey.key($0, prefix: TokenKey.application) } }
    var categoryKey: String? { category.map { TokenKey.key($0, prefix: TokenKey.category) } }
    var webDomainKey: String? { webDomain.map { TokenKey.key($0, prefix: TokenKey.webDomain) } }

    /// Most specific first.
    var keys: [String] { [applicationKey, webDomainKey, categoryKey].compactMap { $0 } }

    var kind: String {
        var parts: [String] = []
        if application != nil { parts.append("application") }
        if webDomain != nil { parts.append("website") }
        if category != nil { parts.append("category") }
        return parts.joined(separator: " in ")
    }
}
