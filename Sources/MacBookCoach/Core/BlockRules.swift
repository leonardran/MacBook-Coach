import Foundation

/// De regels voor wat de coach tegenhoudt: apps op bundle-ID en websites op
/// domein. Puur te testen, zonder AppKit.
enum BlockRules {
    /// "https://www.YouTube.com/watch?v=x" → "youtube.com". `nil` als het geen
    /// website is (leeg, geen punt, vreemde tekens).
    static func domain(from text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return nil }

        if let scheme = value.range(of: "://") {
            value = String(value[scheme.upperBound...])
        }
        let end = value.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) ?? value.endIndex
        value = String(value[..<end])
        if let at = value.lastIndex(of: "@") {
            value = String(value[value.index(after: at)...])
        }
        if let colon = value.firstIndex(of: ":") {
            value = String(value[..<colon])
        }
        if value.hasPrefix("www.") {
            value = String(value.dropFirst(4))
        }
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "."))

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")
        guard !value.isEmpty,
              value.contains("."),
              !value.hasPrefix("."),
              value.unicodeScalars.allSatisfy({ allowed.contains($0) })
        else { return nil }
        return value
    }

    /// `true` als het adres op dit domein (of een subdomein ervan) staat.
    static func matches(address: String, domain: String) -> Bool {
        guard let host = Self.domain(from: address), let target = Self.domain(from: domain) else { return false }
        return host == target || host.hasSuffix("." + target)
    }

    /// Welk domein uit de lijst dit adres tegenhoudt?
    static func blockingDomain(of address: String, in domains: [String]) -> String? {
        guard let host = Self.domain(from: address) else { return nil }
        return domains.first { domain in
            guard let target = Self.domain(from: domain) else { return false }
            return host == target || host.hasSuffix("." + target)
        }
    }

    /// Opgeschoonde lijst: kleine letters, geen www, geen dubbele, geen rommel.
    static func clean(_ domains: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for raw in domains {
            guard let domain = Self.domain(from: raw), !seen.contains(domain) else { continue }
            seen.insert(domain)
            result.append(domain)
        }
        return result
    }

    /// Zet een app in of uit de lijst van wat je tegenhoudt (voor het menu).
    static func toggledApp(_ bundleID: String, in list: [String], on: Bool) -> [String] {
        let key = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return list }
        if on { return list.contains(key) ? list : list + [key] }
        return list.filter { $0 != key }
    }

    /// Zet een website (domein of URL) in of uit de lijst (voor het menu).
    static func toggledSite(_ text: String, in list: [String], on: Bool) -> [String] {
        guard let target = domain(from: text) else { return clean(list) }
        var sites = clean(list).filter { $0 != target }
        if on { sites.append(target) }
        return sites
    }
}
