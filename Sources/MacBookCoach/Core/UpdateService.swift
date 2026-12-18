import AppKit

/// Kijkt of er iets te halen is: de bronmap is nieuwer dan de geïnstalleerde
/// app, of de app op schijf is opnieuw gebouwd nadat deze coach startte. Dan
/// heet de bijwerk-knop in het dashboard **↑ BIJWERKEN** en in het menu
/// "Bijwerken — nieuwe versie beschikbaar".
enum UpdateService {
    struct Status {
        var sourcePath: String?
        var sourceDate: Date?
        var binaryDate: Date?
        /// Wanneer deze coach gestart is: de app op schijf kan al nieuwer zijn
        /// (opnieuw gebouwd terwijl dit oude proces nog draaide).
        var runningDate: Date?
        var version: String?

        var canUpdate: Bool { sourcePath != nil }

        /// Er is iets te halen: de bron is nieuwer dan de app, of de app op
        /// schijf is nieuwer dan deze coach.
        var available: Bool {
            UpdateService.isAvailable(
                sourceDate: sourceDate,
                binaryDate: binaryDate,
                runningDate: runningDate
            )
        }

        /// Wat er op de knop staat: met iets te halen "↑ BIJWERKEN".
        var buttonTitle: String { available ? L.t("↑ BIJWERKEN") : L.t("BIJWERKEN") }

        /// De regel naast de knop in het dashboard (en in het glas-dashboard).
        var buttonLine: String {
            available
                ? L.t("Er staat een nieuwere versie klaar. Eén klik bouwt en herstart.")
                : L.t("Bijwerken bouwt de nieuwste bron en herstart de coach.")
        }

        /// De tekst in het menu-balkmenu.
        var menuTitle: String {
            available ? L.t("Bijwerken — nieuwe versie beschikbaar") : L.t("Bijwerken (opnieuw bouwen)")
        }
    }

    /// De regel achter de bijwerk-knop. Puur te testen, zonder schijf.
    static func isAvailable(sourceDate: Date?, binaryDate: Date?, runningDate: Date?) -> Bool {
        if let sourceDate, let binaryDate, sourceDate.timeIntervalSince(binaryDate) > 2 {
            return true
        }
        if let binaryDate, let runningDate, binaryDate.timeIntervalSince(runningDate) > 2 {
            return true
        }
        return false
    }

    /// Wanneer deze coach gestart is.
    static func runningDate() -> Date? {
        NSRunningApplication.current.launchDate
    }

    /// Het menu en het instellingenvenster luisteren hiernaar als een
    /// achtergrondcontrole een nieuwe stand heeft gevonden.
    static let didChange = Notification.Name("MacBookCoach.UpdateService.didChange")

    private static var cache: (status: Status, date: Date)?
    private static let queue = DispatchQueue(label: "macbookcoach.update", qos: .utility)
    private static var refreshing = false

    /// Laatst bekende stand zonder op de schijf te wachten: zo opent het menu
    /// meteen. Is de stand ouder dan 30 seconden, dan wordt hij op de
    /// achtergrond nagelopen en daarna pas het menu opnieuw opgebouwd.
    static func quickStatus() -> Status {
        if let cache {
            if Date().timeIntervalSince(cache.date) >= 30 { refreshInBackground() }
            return cache.status
        }

        // Eerste keer: de snelle velden meteen, het bronmoment op de achtergrond.
        let info = InstallInfo.load()
        let partial = Status(
            sourcePath: resolvedSourcePath(info),
            sourceDate: nil,
            binaryDate: installedBinaryDate(),
            runningDate: runningDate(),
            version: info?.version
        )
        cache = (partial, .distantPast)
        refreshInBackground()
        return partial
    }

    private static func refreshInBackground() {
        guard !refreshing else { return }
        refreshing = true
        queue.async {
            let status = computeStatus()
            DispatchQueue.main.async {
                refreshing = false
                let previous = cache?.status
                cache = (status, Date())
                guard previous?.available != status.available
                    || previous?.sourcePath != status.sourcePath
                    || previous?.version != status.version
                else { return }
                NotificationCenter.default.post(name: didChange, object: nil)
                CoachEngine.shared.notify()
            }
        }
    }

    /// De volledige controle. Alleen voor wie echt moet wachten, zoals het
    /// bijwerken zelf; de schermen gebruiken `quickStatus()`.
    static func status(refresh: Bool = false) -> Status {
        if !refresh, let cache, Date().timeIntervalSince(cache.date) < 30 {
            return cache.status
        }
        let status = computeStatus()
        cache = (status, Date())
        return status
    }

    private static func computeStatus() -> Status {
        let info = InstallInfo.load()
        let source = resolvedSourcePath(info)
        return Status(
            sourcePath: source,
            sourceDate: source.flatMap(newestSourceDate(in:)),
            binaryDate: installedBinaryDate(),
            runningDate: runningDate(),
            version: info?.version
        )
    }

    static func resolvedSourcePath(_ info: InstallInfo?) -> String? {
        let fm = FileManager.default
        if let path = info?.sourcePath, fm.fileExists(atPath: path + "/Package.swift") {
            return path
        }
        if let override = ProcessInfo.processInfo.environment["MBC_SOURCE"],
           fm.fileExists(atPath: override + "/Package.swift") {
            return override
        }
        return nil
    }

    /// Aanmaakdatum van het draaiende binair bestand (de geïnstalleerde app).
    static func installedBinaryDate() -> Date? {
        guard let url = Bundle.main.executableURL else { return nil }
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return values?.contentModificationDate
    }

    /// Nieuwste wijziging in Package.swift en Sources/ — de "versie" van de bron.
    static func newestSourceDate(in path: String) -> Date? {
        let fm = FileManager.default
        var newest: Date?
        func consider(_ url: URL) {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
            guard let date = values?.contentModificationDate else { return }
            if newest == nil || date > newest! { newest = date }
        }

        consider(URL(fileURLWithPath: path).appendingPathComponent("Package.swift"))

        let sources = URL(fileURLWithPath: path).appendingPathComponent("Sources", isDirectory: true)
        if let walker = fm.enumerator(at: sources, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for case let file as URL in walker where file.pathExtension == "swift" {
                consider(file)
            }
        }
        return newest
    }
}
