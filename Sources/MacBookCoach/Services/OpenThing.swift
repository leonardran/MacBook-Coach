import AppKit

/// Wat de coach kan openen: een map, een website of een app. Puur te lezen en
/// te testen; het openen zelf doet AppKit.
enum OpenThing: Equatable {
    case folder(URL)
    case website(URL)
    case app(bundleID: String, name: String)

    /// "Downloads", "~/Desktop" of "https://magister.net" → wat er open moet.
    /// `nil` als het geen map, website of app lijkt.
    static func parse(_ text: String) -> OpenThing? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()

        // Een website: met http(s):// of iets met een punt en geen spaties.
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            guard let url = URL(string: trimmed) else { return nil }
            return .website(url)
        }
        if lower.contains("."), !lower.contains(" "), !lower.hasPrefix("/"), !lower.hasPrefix("~"),
           BlockRules.domain(from: trimmed) != nil,
           let url = URL(string: "https://" + trimmed) {
            return .website(url)
        }

        // Een map: een pad (met / of ~) of een van de vaste mappen.
        if lower.hasPrefix("/") || lower.hasPrefix("~") {
            let url = URL(
                fileURLWithPath: (trimmed as NSString).expandingTildeInPath,
                isDirectory: true
            )
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return .folder(url)
        }
        if let folder = knownFolder(named: trimmed) { return .folder(folder) }

        // Een app: naam of bundle-ID, in de Programmamappen.
        if let bundle = BlockListEditor.bundleID(from: trimmed) {
            return .app(bundleID: bundle, name: BlockListEditor.appName(for: bundle))
        }
        return nil
    }

    /// De vaste mappen, met hun namen in de gekozen taal.
    static func knownFolder(named name: String) -> URL? {
        let lower = name.lowercased()
        func matches(_ dutch: String) -> Bool {
            lower == dutch.lowercased() || lower == L.t(dutch).lowercased()
        }
        if lower == "downloads" || lower == "download" || matches("Downloads") { return Paths.downloads }
        if lower == "desktop" || matches("Bureaublad") { return Paths.desktop }
        if lower == "documents" || matches("Documenten") { return Paths.documents }
        if lower == "pictures" || lower == "foto's" || matches("Afbeeldingen") { return Paths.pictures }
        if lower == "music" || matches("Muziek") { return Paths.music }
        if lower == "movies" || lower == "video's" || matches("Films") { return Paths.movies }
        return nil
    }

    /// Opent het ding en geeft de coach-melding terug.
    func open() -> ActionOutcome {
        switch self {
        case .folder(let url):
            NSWorkspace.shared.open(url)
            let name = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
            return ActionOutcome(
                title: L.t("OPEN"),
                message: L.f("Map open: %@.", name),
                state: .good,
                sound: .soft
            )
        case .website(let url):
            NSWorkspace.shared.open(url)
            return ActionOutcome(
                title: L.t("OPEN"),
                message: L.f("Website open: %@.", url.host ?? url.absoluteString),
                state: .good,
                sound: .soft
            )
        case .app(let bundleID, let name):
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
                return ActionOutcome(
                    title: L.t("OPENEN"),
                    message: L.f("%@ staat niet in je Programmamappen.", name),
                    state: .idle,
                    sound: .soft
                )
            }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return ActionOutcome(
                title: L.t("OPEN"),
                message: L.f("%@ open.", name),
                state: .good,
                sound: .soft
            )
        }
    }
}
