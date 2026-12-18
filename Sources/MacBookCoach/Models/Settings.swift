import Foundation

struct Settings: Codable {
    // Timer
    var focusMinutes: Int = 25
    var breakMinutes: Int = 5
    var dailyGoalMinutes: Int = 180

    // Focus-modus
    /// Apps die de focus-modus wegzet of afsluit. Edge staat er bewust niet
    /// standaard in (het is bij veel mensen de browser voor schoolwerk).
    var distractionBundleIDs: [String] = [
        "com.google.Chrome",
        "com.apple.Safari",
        "com.brave.Browser",
        "org.mozilla.firefox",
        "com.valvesoftware.steam",
        "com.epicgames.EpicGamesLauncher",
        "com.hnc.Discord",
        "tv.twitch.Twitch",
        "com.tencent.xinWeChat",
        "com.netflix.Netflix"
    ]
    /// Versie van de standaardlijst. Oude bestanden (zonder dit getal) hadden
    /// Edge nog standaard aangevinkt; dat hoeft niet meer, zie `init(from:)`.
    var blockListVersion: Int = Settings.currentBlockListVersion
    static let currentBlockListVersion = 2
    /// Websites die de coach tijdens focus dichtklapt (domeinen, zonder www).
    var blockedURLs: [String] = [
        "youtube.com",
        "netflix.com",
        "twitch.tv",
        "instagram.com",
        "tiktok.com"
    ]
    /// `false` = verbergen, `true` = echt afsluiten.
    var focusQuitsApps: Bool = false
    /// Afleidende apps die je tijdens een sessie opstart meteen weer dicht.
    var blockDistractingApps: Bool = true
    /// De coach die over je scherm loopt.
    var roamingCoach: Bool = true
    /// Naam van een Shortcut die Niet Storen aanzet (leeg = klassieke methode).
    var doNotDisturbShortcutName: String = ""

    // Opruimen
    var tidyDownloads: Bool = true
    var tidyDesktop: Bool = true
    var tidyDocuments: Bool = true
    var tidyPictures: Bool = false
    var tidyMusic: Bool = false
    var tidyMovies: Bool = false

    // Check-up
    var countBrowserTabs: Bool = false
    var heavyAppThresholdMB: Int = 700

    // Waarschuwingen
    var distractionWarnSeconds: Int = 90
    var batteryWarnPercent: Int = 20
    var streakWarnMinutes: Int = 45
    var soundEnabled: Bool = true

    // Doel
    var goal: String = ""
    var goalSetAt: Date?

    // Paneel
    /// Het dashboard staat als vast paneel op je scherm.
    var showPanel: Bool = true
    /// Pixel-art of Liquid Glass.
    var theme: AppTheme = .glass
    /// De taal van de app: Nederlands, Engels of Duits.
    var language: AppLanguage = .dutch

    // Magister
    /// Kijkt zelf in Magister naar het huiswerk voor morgen.
    var magisterAutoFetch: Bool = true

    init() {}

    private enum CodingKeys: String, CodingKey {
        case focusMinutes, breakMinutes, dailyGoalMinutes
        case distractionBundleIDs, focusQuitsApps, doNotDisturbShortcutName
        case blockListVersion
        case blockedURLs
        case blockDistractingApps, roamingCoach
        case tidyDownloads, tidyDesktop, tidyDocuments, tidyPictures, tidyMusic, tidyMovies
        case countBrowserTabs, heavyAppThresholdMB
        case distractionWarnSeconds, batteryWarnPercent, streakWarnMinutes, soundEnabled
        case goal, goalSetAt
        case showPanel
        case theme
        case language
        case magisterAutoFetch
    }

    /// Ontbrekende of onbekende sleutels vallen terug op de standaardwaarde,
    /// zodat een oude settings.json de app nooit stukmaakt.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        focusMinutes = (try? c.decode(Int.self, forKey: .focusMinutes)) ?? d.focusMinutes
        breakMinutes = (try? c.decode(Int.self, forKey: .breakMinutes)) ?? d.breakMinutes
        dailyGoalMinutes = (try? c.decode(Int.self, forKey: .dailyGoalMinutes)) ?? d.dailyGoalMinutes
        distractionBundleIDs = (try? c.decode([String].self, forKey: .distractionBundleIDs)) ?? d.distractionBundleIDs
        blockListVersion = (try? c.decode(Int.self, forKey: .blockListVersion)) ?? 1
        blockedURLs = (try? c.decode([String].self, forKey: .blockedURLs)) ?? d.blockedURLs
        focusQuitsApps = (try? c.decode(Bool.self, forKey: .focusQuitsApps)) ?? d.focusQuitsApps
        blockDistractingApps = (try? c.decode(Bool.self, forKey: .blockDistractingApps)) ?? d.blockDistractingApps
        roamingCoach = (try? c.decode(Bool.self, forKey: .roamingCoach)) ?? d.roamingCoach
        doNotDisturbShortcutName = (try? c.decode(String.self, forKey: .doNotDisturbShortcutName)) ?? d.doNotDisturbShortcutName
        tidyDownloads = (try? c.decode(Bool.self, forKey: .tidyDownloads)) ?? d.tidyDownloads
        tidyDesktop = (try? c.decode(Bool.self, forKey: .tidyDesktop)) ?? d.tidyDesktop
        tidyDocuments = (try? c.decode(Bool.self, forKey: .tidyDocuments)) ?? d.tidyDocuments
        tidyPictures = (try? c.decode(Bool.self, forKey: .tidyPictures)) ?? d.tidyPictures
        tidyMusic = (try? c.decode(Bool.self, forKey: .tidyMusic)) ?? d.tidyMusic
        tidyMovies = (try? c.decode(Bool.self, forKey: .tidyMovies)) ?? d.tidyMovies
        countBrowserTabs = (try? c.decode(Bool.self, forKey: .countBrowserTabs)) ?? d.countBrowserTabs
        heavyAppThresholdMB = (try? c.decode(Int.self, forKey: .heavyAppThresholdMB)) ?? d.heavyAppThresholdMB
        distractionWarnSeconds = (try? c.decode(Int.self, forKey: .distractionWarnSeconds)) ?? d.distractionWarnSeconds
        batteryWarnPercent = (try? c.decode(Int.self, forKey: .batteryWarnPercent)) ?? d.batteryWarnPercent
        streakWarnMinutes = (try? c.decode(Int.self, forKey: .streakWarnMinutes)) ?? d.streakWarnMinutes
        soundEnabled = (try? c.decode(Bool.self, forKey: .soundEnabled)) ?? d.soundEnabled
        goal = (try? c.decode(String.self, forKey: .goal)) ?? d.goal
        goalSetAt = try? c.decode(Date.self, forKey: .goalSetAt)
        showPanel = (try? c.decode(Bool.self, forKey: .showPanel)) ?? d.showPanel
        theme = (try? c.decode(AppTheme.self, forKey: .theme)) ?? d.theme
        language = (try? c.decode(AppLanguage.self, forKey: .language)) ?? d.language
        magisterAutoFetch = (try? c.decode(Bool.self, forKey: .magisterAutoFetch)) ?? d.magisterAutoFetch

        // Oude settings hadden Edge standaard in de lijst staan; dat hoeft niet
        // meer. Eenmalig eruit; vink je hem later zelf aan, dan blijft hij.
        if blockListVersion < Settings.currentBlockListVersion {
            distractionBundleIDs.removeAll { $0 == "com.microsoft.edgemac" }
            blockListVersion = Settings.currentBlockListVersion
        }
    }

    static func load() -> Settings {
        guard let data = try? Data(contentsOf: Paths.settingsFile),
              let settings = try? JSONDecoder().decode(Settings.self, from: data)
        else { return Settings() }
        return settings
    }

    func save() {
        Paths.ensure()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self) else { return }
        try? data.write(to: Paths.settingsFile, options: .atomic)
    }
}
