import Contacts
import Foundation

/// Zoekt het telefoonnummer van een contact op naam, voor een gepland appje.
/// De eerste keer vraagt macOS om toegang tot Contacten (Privacy en beveiliging
/// → Contacten). Zonder toegang of zonder nummer volgt `nil`.
enum ContactsLookup {
    /// Een naam met telefoonnummer uit Contacten (en eventueel de roepnaam).
    struct Candidate: Equatable {
        let name: String
        let phone: String
        var aliases: [String] = []
    }

    /// De naam zoals hij in Contacten staat (en dus ook in WhatsApp en
    /// Apple Berichten): voor- en achternaam, of de bedrijfsnaam.
    static func displayName(given: String, family: String, organization: String) -> String {
        let full = "\(given) \(family)".trimmingCharacters(in: .whitespacesAndNewlines)
        if !full.isEmpty { return full }
        return organization.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// De namen met een telefoonnummer uit Contacten, om uit te kiezen in het
    /// appje-venster. Alleen bij toegang; anders `nil`.
    static func namesIfAuthorized() -> [String]? {
        guard CNContactStore.authorizationStatus(for: .contacts) == .authorized else { return nil }
        return loadNames(from: CNContactStore())
    }

    /// Vraagt (zo nodig) toegang tot Contacten en geeft daarna de namen met
    /// een telefoonnummer. De completion komt altijd op de hoofdthread.
    static func choices(completion: @escaping ([String]) -> Void) {
        let store = CNContactStore()
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized:
            completion(loadNames(from: store))
        case .notDetermined:
            store.requestAccess(for: .contacts) { granted, _ in
                DispatchQueue.main.async {
                    completion(granted ? loadNames(from: store) : [])
                }
            }
        default:
            completion([])
        }
    }

    private static func loadNames(from store: CNContactStore) -> [String] {
        let names = Set(loadCandidates(from: store).map(\.name))
        return names.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    private static func loadCandidates(from store: CNContactStore) -> [Candidate] {
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactNicknameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var result: [Candidate] = []
        try? store.enumerateContacts(with: request) { contact, _ in
            guard let raw = contact.phoneNumbers.first?.value.stringValue else { return }
            let name = displayName(
                given: contact.givenName,
                family: contact.familyName,
                organization: contact.organizationName
            )
            guard !name.isEmpty else { return }
            let nickname = contact.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            result.append(
                Candidate(name: name, phone: raw, aliases: nickname.isEmpty ? [] : [nickname])
            )
        }
        return result
    }

    /// Zoekt het nummer bij wat je typt: "Piet", "Jansen", "Piet J" of een
    /// roepnaam past bij "Piet Jansen"; spaties en accenten maken niet uit.
    static func bestPhone(for wanted: String, in candidates: [Candidate]) -> String? {
        let query = normalize(wanted)
        guard !query.isEmpty else { return nil }
        let queryTokens = query.split(separator: " ").map(String.init)
        var best: (score: Int, name: String, phone: String)?

        for candidate in candidates {
            for raw in [candidate.name] + candidate.aliases {
                guard let score = matchScore(raw, query: query, tokens: queryTokens) else { continue }
                let key = normalize(candidate.name)
                if let current = best {
                    if score < current.score || (score == current.score && key < current.name) {
                        best = (score, key, candidate.phone)
                    }
                } else {
                    best = (score, key, candidate.phone)
                }
                break
            }
        }
        return best?.phone
    }

    private static func matchScore(_ raw: String, query: String, tokens queryTokens: [String]) -> Int? {
        let name = normalize(raw)
        guard !name.isEmpty else { return nil }
        if name == query { return 0 }
        let tokens = name.split(separator: " ").map(String.init)
        if tokens.contains(query) { return 1 }
        if name.hasPrefix(query) { return 2 }
        if name.contains(query) { return 3 }
        if queryTokens.allSatisfy({ tokens.contains($0) }) { return 4 }
        if queryTokens.allSatisfy({ token in
            tokens.contains(where: { $0.hasPrefix(token) })
        }) {
            return 5
        }
        return nil
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    static func phone(named name: String, completion: @escaping (String?) -> Void) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(nil)
            return
        }
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { granted, _ in
            guard granted else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let candidates = loadCandidates(from: store)
            let found = bestPhone(for: trimmed, in: candidates)
            DispatchQueue.main.async { completion(found) }
        }
    }
}
