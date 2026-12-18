import Foundation

/// Alle paden die de app gebruikt. Sprites staan op een vaste, voor de
/// gebruiker bereikbare plek, zodat eigen pixel-art simpel toe te voegen is.
enum Paths {
    static var appSupport: URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("MacBookCoach", isDirectory: true)
    }

    /// `~/Library/Application Support/MacBookCoach/Sprites/`
    static var spritesDir: URL {
        appSupport.appendingPathComponent("Sprites", isDirectory: true)
    }

    static var settingsFile: URL {
        appSupport.appendingPathComponent("settings.json")
    }

    static var statsFile: URL {
        appSupport.appendingPathComponent("stats.json")
    }

    /// De daglijst met wat je vandaag nog wilt doen.
    static var todosFile: URL {
        appSupport.appendingPathComponent("todos.json")
    }

    /// Geplande appjes (WhatsApp): aan wie, hoe laat en de tekst.
    static var messagesFile: URL {
        appSupport.appendingPathComponent("messages.json")
    }

    /// Magister-koppeling (alleen het refresh-token, geen wachtwoord).
    static var magisterFile: URL {
        appSupport.appendingPathComponent("magister.json")
    }

    /// Waar de bron van deze installatie staat (geschreven door de installer
    /// of door Scripts/build.sh) — daarmee kan de app zichzelf bijwerken.
    static var installFile: URL {
        appSupport.appendingPathComponent("install.json")
    }

    static var downloads: URL { home("Downloads") }

    static var desktop: URL { home("Desktop") }

    static var documents: URL { home("Documents") }

    static var pictures: URL { home("Pictures") }

    static var music: URL { home("Music") }

    static var movies: URL { home("Movies") }

    private static func home(_ name: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(name, isDirectory: true)
    }

    /// Sprites die ook meegeleverd worden in de app-bundle.
    static var bundledSpritesDir: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("Sprites", isDirectory: true)
    }

    static func ensure() {
        let fm = FileManager.default
        try? fm.createDirectory(at: spritesDir, withIntermediateDirectories: true)
        let readme = spritesDir.appendingPathComponent("LEESMIJ.txt")
        if !fm.fileExists(atPath: readme.path) {
            let text = """
            Eigen pixel-art voor MacBook Coach
            =================================

            Zet hier PNG-bestanden neer (vierkant, 64x64 of groter, transparante
            achtergrond mag):

                idle.png    - niets aan de hand
                focus.png   - tijdens een focus-sessie
                alarm.png   - waarschuwing (afleiding, batterij, te lang werken)
                pause.png   - pauze
                good.png    - taak klaar / goed bezig
                hero.png    - optioneel: grote afbeelding bovenin het dashboard

            Een @2x-versie (idle@2x.png) mag ook. Ontbreekt een bestand, dan
            gebruikt de app de ingebouwde pixel-coach.

            Na het toevoegen: menu -> "Sprites herladen" (of de app herstarten).
            """
            try? text.write(to: readme, atomically: true, encoding: .utf8)
        }
    }
}
