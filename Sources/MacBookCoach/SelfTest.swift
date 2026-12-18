import AppKit
import Foundation

/// Controleert de logica die geen scherm nodig heeft: `MacBookCoach --selftest`.
enum SelfTest {
    private static var failures = 0

    @discardableResult
    static func run() -> Bool {
        failures = 0
        // De zelftest controleert de Nederlandse teksten; ook als de app in
        // een andere taal staat, blijft de uitslag hetzelfde.
        L.current = .dutch
        print("MacBook Coach — zelftest")

        clipboardCleaning()
        clipboardAlreadyClean()
        tidying()
        tidyCategories()
        sprites()
        coachArt()
        settingsRoundtrip()
        taal()
        statsDecoding()
        blocking()
        formatting()
        durations()
        daglijst()
        daglijstDagen()
        todoImport()
        magister()
        blokkade()
        coachLines()
        updating()
        planning()

        if failures == 0 {
            print("\nAlles goed.")
        } else {
            print("\n\(failures) test(s) mislukt.")
        }
        return failures == 0
    }

    private static func check(_ name: String, _ condition: Bool, _ detail: String = "") {
        if condition {
            print("  ok    \(name)")
        } else {
            failures += 1
            print("  FAIL  \(name) \(detail)")
        }
    }

    private static func clipboardCleaning() {
        let input = "  Hallo\u{00A0}\u{00A0}wereld \u{201C}quote\u{201D}\r\n\r\n\r\nTweede   regel\t\tmet   spaties  "
        let cleaned = ClipboardService.cleanText(input)
        check("klembord: geen dubbele spaties", !cleaned.contains("  "), cleaned)
        check("klembord: geen regeleinde-rommel", !cleaned.contains("\r"), cleaned)
        check("klembord: geen driedubbele newline", !cleaned.contains("\n\n\n"), cleaned)
        check("klembord: aanhalingstekens recht", cleaned.contains("\"quote\""), cleaned)
        check("klembord: geen nbsp", !cleaned.contains("\u{00A0}"), cleaned)
        check("klembord: tabs weg", !cleaned.contains("\t"), cleaned)
    }

    private static func clipboardAlreadyClean() {
        let clean = "Gewone tekst zonder rommel."
        check("klembord: schone tekst blijft gelijk", ClipboardService.cleanText(clean) == clean)
    }

    private static func tidying() {        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("coach-selftest-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            let samples = ["foto.png", "clip.mp4", "rapport.pdf", "liedje.mp3", "onbekend.xyz", ".verborgen.png"]
            for name in samples {
                try Data("test".utf8).write(to: root.appendingPathComponent(name))
            }
            try Data("x".utf8).write(to: root.appendingPathComponent("al-in-map.png"))
            backdate(root, samples + ["al-in-map.png"])

            let result = TidyService.tidy(folders: [root])
            // 4 voorbeeldbestanden + al-in-map.png; onbekend.xyz en het
            // verborgen bestand blijven staan.
            check("opruimen: 5 bestanden verplaatst", result.total == 5, "kreeg \(result.total)")
            check(
                "opruimen: afbeelding in Afbeeldingen",
                fm.fileExists(atPath: root.appendingPathComponent("Afbeeldingen/foto.png").path)
            )
            check(
                "opruimen: video in Video's",
                fm.fileExists(atPath: root.appendingPathComponent("Video's/clip.mp4").path)
            )
            check(
                "opruimen: pdf in Documenten",
                fm.fileExists(atPath: root.appendingPathComponent("Documenten/rapport.pdf").path)
            )
            check(
                "opruimen: audio in Audio",
                fm.fileExists(atPath: root.appendingPathComponent("Audio/liedje.mp3").path)
            )
            check(
                "opruimen: onbekend bestand blijft staan",
                fm.fileExists(atPath: root.appendingPathComponent("onbekend.xyz").path)
            )
            check(
                "opruimen: verborgen bestand blijft staan",
                fm.fileExists(atPath: root.appendingPathComponent(".verborgen.png").path)
            )

            // Botsing: nog een foto.png moet een eigen naam krijgen.
            try Data("test".utf8).write(to: root.appendingPathComponent("foto.png"))
            backdate(root, ["foto.png"])
            _ = TidyService.tidy(folders: [root])
            check(
                "opruimen: naamconflict opgelost",
                fm.fileExists(atPath: root.appendingPathComponent("Afbeeldingen/foto 2.png").path)
            )
        } catch {
            check("opruimen: testmap", false, error.localizedDescription)
        }
        try? fm.removeItem(at: root)
    }

    /// Bestanden ouder maken dan de 5-seconden-regel in TidyService, zodat de
    /// test niet struikelt over "wordt nog geschreven".
    private static func backdate(_ folder: URL, _ names: [String]) {
        let date = Date().addingTimeInterval(-120)
        for name in names {
            try? FileManager.default.setAttributes(
                [.modificationDate: date],
                ofItemAtPath: folder.appendingPathComponent(name).path
            )
        }
    }

    private static func tidyCategories() {
        func category(_ name: String) -> String? {
            TidyService.category(for: URL(fileURLWithPath: "/tmp/\(name)"))?.rawValue
        }
        check("categorie png", category("a.png") == "Afbeeldingen")
        check("categorie mov", category("a.mov") == "Video's")
        check("categorie docx", category("a.docx") == "Documenten")
        check("categorie wav", category("a.wav") == "Audio")
        check("categorie download-bestand overslaan", category("a.png.crdownload") == nil)
    }

    private static func sprites() {
        for state in CoachState.allCases {
            let grid = BuiltinSprites.grid(for: state)
            check("sprite \(state.rawValue): \(BuiltinSprites.height) rijen", grid.count == BuiltinSprites.height, "kreeg \(grid.count)")
            let widths = Set(grid.map(\.count))
            check("sprite \(state.rawValue): elke rij even breed", widths == [BuiltinSprites.width], "kreeg \(widths)")
            check("sprite \(state.rawValue): afbeelding", BuiltinSprites.image(grid) != nil)
            check("sprite \(state.rawValue): menubalk-icoon", SpriteLibrary.statusImage(for: state).size.width == 18)
        }
    }

    /// De coach uit de sprite-sheet: zit in de app-bundel (niet bij een losse
    /// binary), dus deze test slaat over als de bundel er niet is.
    private static func coachArt() {
        guard SpriteLibrary.bundledImage(named: "idle") != nil else {
            print("  --    coach-sheet: overgeslagen (geen app-bundel)")
            return
        }

        for state in CoachState.allCases {
            let art = SpriteLibrary.art(for: state, height: 104)
            check(
                "coach \(state.rawValue): plaatje op hoogte",
                art?.size.height == 104,
                "kreeg \(String(describing: art?.size))"
            )
            if let art {
                check(
                    "coach \(state.rawValue): staand (niet vierkant)",
                    art.size.width < art.size.height,
                    "kreeg \(art.size)"
                )
            }
            check(
                "coach \(state.rawValue): hoofd voor de menubalk",
                SpriteLibrary.bundledImage(named: "\(state.spriteName)-hoofd") != nil
            )
        }
        check("coach: hero-plaatje", SpriteLibrary.bundledImage(named: "hero") != nil)
        check("coach: fluitje voor de melding", SpriteLibrary.namedArt("tweet", height: 84) != nil)

        // Loopje: per stand het juiste been-deel; bij een pauze staat hij op.
        check(
            "coach loopt: benen van de stand",
            SpriteLibrary.walkingArt(for: .focus, height: 104)?.legs == CoachState.focus.legSplit
        )
        check(
            "coach loopt: kier in de benen van de stand",
            SpriteLibrary.walkingArt(for: .focus, height: 104)?.gap == CoachState.focus.legGap
        )
        for state in CoachState.allCases where state.legSplit > 0 {
            check(
                "coach \(state.rawValue): kier tussen de benen",
                state.legGap > 0.3 && state.legGap < 0.7,
                "kreeg \(state.legGap)"
            )
            check(
                "coach \(state.rawValue): kruis in de onderste helft",
                state.legSplit > 0.1 && state.legSplit < 0.35,
                "kreeg \(state.legSplit)"
            )
        }
        check(
            "coach loopt: pauze staat op",
            SpriteLibrary.walkingArt(for: .pause, height: 104)?.legs == CoachState.idle.legSplit
        )
        check(
            "coach loopt: niet-zittend plaatje is heel",
            SpriteLibrary.walkingArt(for: .alarm, height: 104)?.image.size.height == 104
        )
    }

    private static func settingsRoundtrip() {
        var settings = Settings()
        settings.focusMinutes = 42
        settings.goal = "Testdoel"
        settings.tidyDesktop = false
        settings.magisterAutoFetch = false
        guard let data = try? JSONEncoder().encode(settings),
              let decoded = try? JSONDecoder().decode(Settings.self, from: data)
        else {
            check("instellingen: roundtrip", false)
            return
        }
        check("instellingen: roundtrip", decoded.focusMinutes == 42 && decoded.goal == "Testdoel")
        check("instellingen: standaard pauze", decoded.breakMinutes == 5)
        check("instellingen: checkbox bewaard", decoded.tidyDesktop == false)

        let partial = Data(#"{"focusMinutes": 10}"#.utf8)
        let merged = try? JSONDecoder().decode(Settings.self, from: partial)
        check("instellingen: ontbrekende sleutels", merged?.focusMinutes == 10 && merged?.dailyGoalMinutes == 180)

        // Nieuwe schakelaars: standaard aan, en bewaard over een herstart.
        check("instellingen: blokkeren staat aan", decoded.blockDistractingApps)
        check("instellingen: coach loopt standaard", decoded.roamingCoach)
        check("instellingen: magister bewaard", decoded.magisterAutoFetch == false)
        check("instellingen: magister standaard aan", Settings().magisterAutoFetch)
        // Opruimen: Documenten standaard mee, de rest uit; oude settings krijgen ze ook.
        check("instellingen: documenten opruimen standaard", decoded.tidyDocuments)
        check("instellingen: afbeeldingen opruimen standaard uit", !decoded.tidyPictures)
        check("instellingen: oude settings krijgen documenten", merged?.tidyDocuments == true)
        check("instellingen: oude settings muziek uit", merged?.tidyMusic == false)

        // Thema: Liquid Glass is de standaard; een keuze blijft bewaard over
        // een herstart.
        check("thema: standaard liquid glass", Settings().theme == .glass)
        check("thema: oude settings krijgen liquid glass", merged?.theme == .glass)
        var pixelSettings = Settings()
        pixelSettings.theme = .pixel
        let pixelData = try? JSONEncoder().encode(pixelSettings)
        let pixelBack = pixelData.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }
        check("thema: pixel blijft bewaard", pixelBack?.theme == .pixel)
        check("thema: twee keuzes", AppTheme.allCases.count == 2)
        check("thema: namen", AppTheme.allCases.map(\.title) == ["Pixel", "Liquid Glass"])
    }

    /// De taal van de app: standaard Nederlands, een keuze blijft bewaard,
    /// en elke tekst is er in het Engels en Duits.
    private static func taal() {
        defer { L.current = .dutch }

        check("taal: standaard nederlands", Settings().language == .dutch)
        check(
            "taal: namen",
            AppLanguage.allCases.map(\.title) == ["Nederlands", "English", "Deutsch"]
        )
        check("taal: drie keuzes", AppLanguage.allCases.count == 3)

        var english = Settings()
        english.language = .english
        let data = try? JSONEncoder().encode(english)
        let back = data.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }
        check("taal: engels blijft bewaard", back?.language == .english)

        let old = Data(#"{"focusMinutes": 10}"#.utf8)
        let merged = try? JSONDecoder().decode(Settings.self, from: old)
        check("taal: oude settings krijgen nederlands", merged?.language == .dutch)

        let unknown = Data(#"{"language": "fr"}"#.utf8)
        let fallback = try? JSONDecoder().decode(Settings.self, from: unknown)
        check("taal: onbekende taal valt terug", fallback?.language == .dutch)

        check("taal: woordenlijst compleet", L.isComplete)
        check("taal: veel teksten vertaald", L.englishKeys.count > 300)

        L.current = .english
        check("taal: vandaag in het engels", L.t("VANDAAG") == "TODAY")
        check("taal: heute in het duits", L.t("VANDAAG", in: .german) == "HEUTE")
        check(
            "taal: format-string engels",
            L.f("Focus starten (%d min)", 25) == "Start focus (25 min)"
        )
        check(
            "taal: format-string duits",
            L.format("Batterij: %d%% (%@)", [80, "am Strom, lädt"], in: .german)
                == "Akku: 80% (am Strom, lädt)"
        )
        check("taal: coachregel engels", CoachLines.line(for: .idle).isEmpty == false)
        check(
            "taal: stand in het engels",
            CoachState.focus.subtitle == "Session running. Don't drop out."
        )
        check("taal: appje in het engels", L.t("TAAK KLAAR") == "TASK DONE")

        L.current = .dutch
        check("taal: vandaag in het nederlands", L.t("VANDAAG") == "VANDAAG")
        check("taal: morgen in het nederlands", L.t("MORGEN") == "MORGEN")
        check(
            "taal: coachregel nederlands",
            CoachLines.line(for: .idle).isEmpty == false
        )
        for language in AppLanguage.allCases {
            check("taal: coachteksten \(language.rawValue)", CoachLines.isComplete(in: language))
        }

        L.current = .english
        var todos = TodayTodos()
        todos.items = [TodoItem(title: "x"), TodoItem(title: "y"), TodoItem(title: "z")]
        todos.items[0].done = true
        check("taal: teller in het engels", todos.summary == "1/3 done")
        check("taal: duur in het engels", TodayStats.duration(3900) == "1h 05m")
        L.current = .dutch
        check("taal: teller in het nederlands", todos.summary == "1/3 klaar")
        check("taal: duur in het nederlands", TodayStats.duration(3900) == "1u 05m")
    }

    /// Wie houdt de coach tegen, en wanneer? (De OS-aanroep zelf is niet te
    /// testen zonder GUI-apps; de beslissing wel.)
    private static func blocking() {
        let blocker = FocusBlocker(engine: .shared)
        var settings = Settings()
        settings.blockDistractingApps = true

        check(
            "blokkade: Chrome tijdens een sessie",
            blocker.shouldBlock(bundleID: "com.google.Chrome", phase: .working, settings: settings)
        )
        check(
            "blokkade: niets buiten een sessie",
            !blocker.shouldBlock(bundleID: "com.google.Chrome", phase: .idle, settings: settings)
        )
        check(
            "blokkade: niets tijdens de pauze",
            !blocker.shouldBlock(bundleID: "com.google.Chrome", phase: .breaking, settings: settings)
        )
        check(
            "blokkade: onbekende app blijft",
            !blocker.shouldBlock(bundleID: "com.apple.finder", phase: .working, settings: settings)
        )
        check(
            "blokkade: zonder bundle-id niets",
            !blocker.shouldBlock(bundleID: nil, phase: .working, settings: settings)
        )

        var off = settings
        off.blockDistractingApps = false
        check(
            "blokkade: schakelaar uit",
            !blocker.shouldBlock(bundleID: "com.google.Chrome", phase: .working, settings: off)
        )

        let now = Date()
        blocker.noteBlocked(bundleID: "com.google.Chrome", now: now)
        check(
            "blokkade: acht seconden wachten",
            !blocker.shouldBlock(
                bundleID: "com.google.Chrome",
                phase: .working,
                settings: settings,
                now: now.addingTimeInterval(2)
            )
        )
        check(
            "blokkade: daarna weer blokkeren",
            blocker.shouldBlock(
                bundleID: "com.google.Chrome",
                phase: .working,
                settings: settings,
                now: now.addingTimeInterval(10)
            )
        )

        // Opruimen: de blokkade-teller van vandaag mag niet in de weg zitten.
        check("blokkade: standaardlijst gevuld", settings.distractionBundleIDs.count >= 5)

        // De coach sluit een app zelf: kijken of hij nog draait werkt, ook
        // voor het eigen proces en voor een proces dat niet bestaat.
        check("sluiten: eigen proces draait", AppCloser.stillRunning(pid: getpid()))
        check("sluiten: onbekend proces draait niet", !AppCloser.stillRunning(pid: 0))
    }

    /// Oude stats.json (zonder 'blocked') moet blijven werken.
    private static func statsDecoding() {
        let old = Data(#"{"day":"2026-12-15","focusSeconds":600,"completedTasks":2,"breaks":1}"#.utf8)
        let stats = try? JSONDecoder().decode(TodayStats.self, from: old)
        check("stats: oude versie leest", stats?.focusSeconds == 600)
        check("stats: tegengehouden begint op 0", stats?.blocked == 0)

        var fresh = TodayStats()
        fresh.blocked = 3
        guard let data = try? JSONEncoder().encode(fresh),
              let back = try? JSONDecoder().decode(TodayStats.self, from: data)
        else {
            check("stats: roundtrip", false)
            return
        }
        check("stats: roundtrip met tegengehouden", back.blocked == 3)
    }

    private static func updating() {
        let script = SelfUpdater.script()
        check("updater: shebang", script.hasPrefix("#!/bin/bash"))
        check("updater: bouwt release", script.contains("build -c release"))
        check("updater: ondertekent", script.contains("codesign"))
        check("updater: start opnieuw", script.contains("open \"$APP\""))
        check("updater: wacht op de app", script.contains("pgrep -x MacBookCoach"))

        // De bijwerk-knop: nieuwere bron of een nieuwere app op schijf dan
        // deze coach (hij is opnieuw gebouwd terwijl dit proces nog draait).
        let base = Date(timeIntervalSince1970: 1000)
        check(
            "updater: nieuwe bron betekent bijwerken",
            UpdateService.isAvailable(
                sourceDate: base.addingTimeInterval(5),
                binaryDate: base,
                runningDate: nil
            )
        )
        check(
            "updater: oude bron en oude app is niets te halen",
            !UpdateService.isAvailable(
                sourceDate: base,
                binaryDate: base.addingTimeInterval(5),
                runningDate: nil
            )
        )
        check(
            "updater: app op schijf nieuwer dan draaiende coach",
            UpdateService.isAvailable(
                sourceDate: base,
                binaryDate: base.addingTimeInterval(5),
                runningDate: base
            )
        )

        let json = #"{"sourcePath":"/tmp/bron","version":"2026.01.02","installedAt":"2026-01-02T10:00:00Z"}"#
        let info = InstallInfo.decode(Data(json.utf8))
        check("install.json: bron", info?.sourcePath == "/tmp/bron")
        check("install.json: versie", info?.version == "2026.01.02")
        check("install.json: rommel wordt geweigerd", InstallInfo.decode(Data("geen json".utf8)) == nil)

        // Nieuwste bronmoment: Package.swift oud, een Swift-bestand nieuw.
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("coach-update-\(UUID().uuidString)", isDirectory: true)
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        do {
            try fm.createDirectory(at: sources, withIntermediateDirectories: true)
            let manifest = root.appendingPathComponent("Package.swift")
            let file = sources.appendingPathComponent("Nieuw.swift")
            try Data("// x".utf8).write(to: manifest)
            try Data("// y".utf8).write(to: file)

            let old = Date().addingTimeInterval(-3600)
            let recent = Date().addingTimeInterval(-60)
            try fm.setAttributes([.modificationDate: old], ofItemAtPath: manifest.path)
            try fm.setAttributes([.modificationDate: recent], ofItemAtPath: file.path)

            if let newest = UpdateService.newestSourceDate(in: root.path) {
                check(
                    "updater: nieuwste bronmoment",
                    abs(newest.timeIntervalSince(recent)) < 2,
                    "kreeg \(newest)"
                )
            } else {
                check("updater: nieuwste bronmoment", false, "geen datum")
            }
        } catch {
            check("updater: testmap", false, error.localizedDescription)
        }
        try? fm.removeItem(at: root)
    }

    private static func formatting() {        check("tijd 25:00", TodayStats.clock(1500) == "25:00")
        check("tijd 00:07", TodayStats.clock(7) == "00:07")
        check("duur 65m", TodayStats.duration(3900) == "1u 05m")
        check("duur 42m", TodayStats.duration(2520) == "42m")
        check("lettertype: modern (SF)", !CoachFont.mono(12).isFixedPitch)
    }

    private static func durations() {
        check("duur: 45 min", CoachEngine.minutes(from: "45", in: 1...240) == 45)
        check("duur: spaties eromheen", CoachEngine.minutes(from: " 15 ", in: 1...240) == 15)
        check("duur: te groot wordt begrensd", CoachEngine.minutes(from: "999", in: 1...240) == 240)
        check("duur: nul wordt begrensd", CoachEngine.minutes(from: "0", in: 1...240) == 1)
        check("duur: geen getal", CoachEngine.minutes(from: "kwartier", in: 1...240) == nil)
        check("duur: leeg", CoachEngine.minutes(from: "   ", in: 1...240) == nil)
    }

    private static func daglijst() {
        check("tijd 9:30", TodayTodos.parse("9:30") == 570)
        check("tijd 09.30", TodayTodos.parse("09.30") == 570)
        check("tijd 930", TodayTodos.parse("930") == 570)
        check("tijd 9u30", TodayTodos.parse("9u30") == 570)
        check("tijd 7", TodayTodos.parse("7") == 420)
        check("tijd leeg", TodayTodos.parse("   ") == nil)
        check("tijd onzin", TodayTodos.parse("kwart over negen") == nil)
        check("tijd 25:00 bestaat niet", TodayTodos.parse("25:00") == nil)
        check("tijd 09:75 bestaat niet", TodayTodos.parse("09:75") == nil)
        check("tijd als klok", TodayTodos.clock(570) == "09:30")

        var todos = TodayTodos()
        todos.items = [
            TodoItem(title: "zonder tijd"),
            TodoItem(title: "om negen", minutes: 540),
            TodoItem(title: "om tien", minutes: 600)
        ]
        check("lijst: op tijd gesorteerd", todos.sortedItems.map(\.title) == ["om negen", "om tien", "zonder tijd"])
        check("lijst: teller", todos.summary == "0/3 klaar" && todos.openCount == 3)

        todos.items[0].done = true
        check("lijst: teller na afvinken", todos.summary == "1/3 klaar")
        todos.rollOver(day: "2999-01-01")
        check("lijst: afgevinkt weg bij nieuwe dag", todos.items.count == 2)
        check("lijst: nieuwe dag bewaard", todos.day == "2999-01-01")

        let rommel = Data(#"{"day":"2026-01-01","items":[{"title":"half"}]}"#.utf8)
        let half = try? JSONDecoder().decode(TodayTodos.self, from: rommel)
        check("lijst: half bestand gelezen", half?.items.first?.title == "half" && half?.items.first?.done == false)
    }

    /// Morgen staat ook op de checklist: een eigen groep, en de volgende dag
    /// schuift hij mee naar vandaag.
    private static func daglijstDagen() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam") ?? .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12)) ?? Date()

        var todos = TodayTodos()
        todos.day = "2026-12-15"
        todos.items = [
            TodoItem(title: "Wiskunde leren", minutes: 570, day: "2026-12-16"),
            TodoItem(title: "Engels leren", day: "2026-12-17"),
            TodoItem(title: "Boek halen", minutes: 600)
        ]
        let sections = todos.sections()
        check(
            "lijst: groepen vandaag, morgen en verder",
            sections.map(\.title) == ["VANDAAG", "MORGEN", "DO 17 DEC"],
            "\(sections.map(\.title))"
        )
        check("lijst: vandaag is wat vandaag is", sections.first?.items.map(\.title) == ["Boek halen"])
        check(
            "lijst: morgen houdt zijn tijd",
            sections.dropFirst().first?.items.first?.minutes == 570
        )
        check("lijst: nog open vandaag", todos.todayOpenCount == 1)

        todos.rollOver(day: "2026-12-16")
        let next = todos.sections()
        check(
            "lijst: morgen wordt vandaag",
            next.first?.items.map(\.title) == ["Wiskunde leren", "Boek halen"],
            "\(next.first?.items.map(\.title) ?? [])"
        )
        check(
            "lijst: overmorgen schuift op",
            next.count == 2 && next.last?.title == "MORGEN"
                && next.last?.items.first?.title == "Engels leren"
        )

        // Oude titels ("wo 16 dec: Wiskunde") gaan naar de dag erbij.
        var old = TodayTodos()
        old.day = "2026-12-15"
        old.items = [
            TodoItem(title: "wo 16 dec: Wiskunde leren"),
            TodoItem(title: "di 15 dec: Boek halen")
        ]
        let changed = old.migrateTitles(now: now, calendar: calendar)
        check(
            "lijst: oude datum uit de titel",
            changed
                && old.items.map(\.title) == ["Wiskunde leren", "Boek halen"]
                && old.items.first?.day == "2026-12-16"
                && old.items.last?.day == nil,
            "\(old.items)"
        )
    }

    /// Huiswerk uit Magister of een andere app plakken: één taak per regel,
    /// met vak, datum en tijd waar ze staan.
    private static func todoImport() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam") ?? .current
        // Maandag 15 december 2025, 14:00.
        let now = calendar.date(from: DateComponents(year: 2025, month: 12, day: 15, hour: 14)) ?? Date()

        let one = TodoImport.parse("09:30 Wiskunde § 4.2 opdracht 12", now: now, calendar: calendar)
        check(
            "import: tijd vooraan",
            one.count == 1 && one.first?.minutes == 570 && one.first?.title == "Wiskunde § 4.2 opdracht 12",
            "\(one)"
        )

        let magister = """
        Huiswerk
        maandag 15 december
        Wiskunde
        § 4.2 opdracht 12 t/m 15
        Engels
        Woordjes unit 4 leren
        """
        let block = TodoImport.parse(magister, now: now, calendar: calendar)
        check(
            "import: magisterblok",
            block.map(\.title) == [
                "Wiskunde: § 4.2 opdracht 12 t/m 15",
                "Engels: Woordjes unit 4 leren"
            ],
            "\(block)"
        )
        check(
            "import: datum vandaag geen voorvoegsel",
            block.allSatisfy { $0.minutes == nil && $0.day == nil }
        )

        let week = """
        woensdag 17 december
        - Wiskunde: § 3.1 opdracht 2
        - Engels: woordjes leren
        """
        let future = TodoImport.parse(week, now: now, calendar: calendar)
        check(
            "import: datum voor een taak",
            future.map(\.title) == [
                "Wiskunde: § 3.1 opdracht 2",
                "Engels: woordjes leren"
            ] && future.allSatisfy { $0.day == "2025-12-17" },
            "\(future)"
        )

        let due = """
        Wiskunde
        § 4.2 opdracht 12
        Inleveren op woensdag 17 december
        """
        let attached = TodoImport.parse(due, now: now, calendar: calendar)
        check(
            "import: inleverdatum bij taak",
            attached.first?.title == "Wiskunde: § 4.2 opdracht 12"
                && attached.first?.day == "2025-12-17",
            "\(attached)"
        )

        let dueTomorrow = TodoImport.parse(
            "Engels\nwoordjes leren\nInleveren: morgen",
            now: now,
            calendar: calendar
        )
        check(
            "import: inleveren morgen",
            dueTomorrow.first?.title == "Engels: woordjes leren"
                && dueTomorrow.first?.day == "2025-12-16",
            "\(dueTomorrow)"
        )

        let inbox = "Huiswerk:\n- § 4.2 opdracht 12\n- § 4.3 opdracht 1\n• Hoofdstuk 5 leren"
        let list = TodoImport.parse(inbox, now: now, calendar: calendar)
        check(
            "import: koppen en streepjes",
            list.map(\.title) == [
                "§ 4.2 opdracht 12", "§ 4.3 opdracht 1", "Hoofdstuk 5 leren"
            ],
            "\(list)"
        )

        let tomorrow = TodoImport.parse("morgen: Wiskunde leren", now: now, calendar: calendar)
        check(
            "import: morgen vooraan",
            tomorrow.first?.title == "Wiskunde leren"
                && tomorrow.first?.day == "2025-12-16",
            "\(tomorrow)"
        )

        let day = TodoImport.parse("vrijdag\nWiskunde leren", now: now, calendar: calendar)
        check(
            "import: alleen een weekdag",
            day.first?.title == "Wiskunde leren"
                && day.first?.day == "2025-12-19",
            "\(day)"
        )

        let numeric = TodoImport.parse("13-01-2026: Wiskunde leren", now: now, calendar: calendar)
        check(
            "import: datum met streepjes",
            numeric.first?.title == "Wiskunde leren"
                && numeric.first?.day == "2026-01-13",
            "\(numeric)"
        )

        let nextYear = TodoImport.parse("13 januari: Wiskunde leren", now: now, calendar: calendar)
        check(
            "import: datum zonder jaar wordt volgend jaar",
            nextYear.first?.title == "Wiskunde leren"
                && nextYear.first?.day == "2026-01-13",
            "\(nextYear)"
        )

        let futureTime = TodoImport.parse(
            "woensdag 17 december\n09:30\nWiskunde leren",
            now: now,
            calendar: calendar
        )
        check(
            "import: tijd op een andere dag blijft een tijd",
            futureTime.first?.title == "Wiskunde leren"
                && futureTime.first?.minutes == 570
                && futureTime.first?.day == "2025-12-17",
            "\(futureTime)"
        )

        let todayTime = TodoImport.parse("09:30\nWiskunde leren", now: now, calendar: calendar)
        check(
            "import: tijdregel voor de taak",
            todayTime.first?.title == "Wiskunde leren" && todayTime.first?.minutes == 570,
            "\(todayTime)"
        )

        let toets = TodoImport.parse("Toets: maandag 13 januari", now: now, calendar: calendar)
        check(
            "import: toets met datum erachter",
            toets.first?.title == "Toets" && toets.first?.day == "2026-01-13",
            "\(toets)"
        )

        let header = TodoImport.parse(
            "Huiswerk: morgen\nWiskunde leren",
            now: now,
            calendar: calendar
        )
        check(
            "import: huiswerkkop met datum",
            header.first?.title == "Wiskunde leren"
                && header.first?.day == "2025-12-16",
            "\(header)"
        )

        let dur = TodoImport.parse("morgen: Biologie hoofdstuk 3 leren", now: now, calendar: calendar)
        check(
            "import: morgen met dubbele punt",
            dur.first?.day == "2025-12-16" && dur.first?.title == "Biologie hoofdstuk 3 leren",
            "\(dur)"
        )

        let existing = [TodoItem(title: "§ 4.2 opdracht 12")]
        let drafts = TodoImport.parse("§ 4.2 opdracht 12\n§ 4.3 opdracht 1", now: now, calendar: calendar)
        let (merged, result) = TodoImport.merge(drafts, into: existing)
        check(
            "import: dubbel overgeslagen",
            result.added == 1 && result.duplicates == 1 && merged.count == 2,
            "\(result)"
        )

        if let url = URL(string: "macbookcoach://add?title=Wiskunde%20%C2%A74.2&time=09:30"),
           case .add(let title, let time)? = TodoImport.link(url) {
            check("link: taak", title == "Wiskunde §4.2" && time == "09:30", "\(title) \(time)")
        } else {
            check("link: taak", false)
        }

        if let url = URL(string: "macbookcoach://import?text=Huiswerk%0A-%20Wiskunde%20leren"),
           case .importText(let text)? = TodoImport.link(url) {
            let parsed = TodoImport.parse(text, now: now, calendar: calendar)
            check("link: tekst", parsed.map(\.title) == ["Wiskunde leren"], "\(parsed)")
        } else {
            check("link: tekst", false)
        }

        if let url = URL(string: "macbookcoach://import"),
           case .importClipboard? = TodoImport.link(url) {
            check("link: klembord", true)
        } else {
            check("link: klembord", false)
        }
        check("link: vreemd schema", TodoImport.link(URL(string: "https://example.com")!) == nil)
    }

    /// Magister: HTML van een afspraak leest als tekst en de agenda- en
    /// opdrachten-antwoorden worden taken voor vandaag en morgen.
    private static func magister() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam") ?? .current
        // Maandag 15 december 2025, 14:00.
        let now = calendar.date(from: DateComponents(year: 2025, month: 12, day: 15, hour: 14)) ?? Date()
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now

        let html = MagisterService.plainText(
            fromHTML: "<p>Hallo&nbsp;<strong>wereld</strong></p><ul><li>een</li><li>twee</li></ul>"
        )
        check("magister: html naar tekst", html == "Hallo wereld\n- een\n- twee", html)
        check(
            "magister: html leeg",
            MagisterService.plainText(fromHTML: "<p>&nbsp;</p>") == ""
        )
        check(
            "magister: entiteiten",
            MagisterService.plainText(fromHTML: "&lt;a&gt; &amp; &#39;b&#39;") == "<a> & 'b'"
        )

        let events: [[String: Any]] = [
            [
                "InfoType": 1, "Status": 1, "Start": "2025-12-15T11:00:00",
                "Omschrijving": "Aardrijkskunde",
                "Inhoud": "<p>Paragraaf 2 lezen</p>",
                "Afgerond": false
            ],
            [
                "InfoType": 1, "Status": 1, "Start": "2025-12-16T08:30:00",
                "Omschrijving": "Wiskunde",
                "Inhoud": "<p>§ 4.2 <strong>opdracht 12</strong></p>",
                "Afgerond": false,
                "Vakken": [["Naam": "Wiskunde"]]
            ],
            [
                "InfoType": 1, "Status": 1, "Start": "2025-12-16T11:00:00",
                "Omschrijving": "Geschiedenis",
                "Inhoud": "<p>&nbsp;</p>",
                "HeeftBijlagen": true
            ],
            [
                "InfoType": 2, "Status": 1, "Start": "2025-12-16T09:00:00",
                "Omschrijving": "Wiskunde", "Inhoud": "<p>Toets hfst 3</p>"
            ],
            [
                "InfoType": 1, "Status": 1, "Start": "2025-12-16T10:00:00",
                "Omschrijving": "Engels", "Inhoud": "<p>Woordjes unit 4</p>",
                "Afgerond": true
            ],
            [
                "InfoType": 1, "Status": 1, "Start": "2025-12-17T10:00:00",
                "Omschrijving": "Frans", "Inhoud": "<p>Leren</p>"
            ]
        ]
        let agenda = MagisterService.drafts(
            fromAgenda: events,
            today: today,
            tomorrow: tomorrow,
            now: now,
            calendar: calendar
        )
        check(
            "magister: agenda vandaag en morgen",
            agenda.map(\.title) == [
                "Aardrijkskunde: Paragraaf 2 lezen",
                "Wiskunde: § 4.2 opdracht 12",
                "Geschiedenis: Zie bijlagen"
            ] && agenda.map(\.day) == [nil, "2025-12-16", "2025-12-16"],
            "\(agenda)"
        )

        // Een hele-dag-afspraak staat in UTC soms nog op de vorige dag.
        let allDay: [[String: Any]] = [[
            "InfoType": 1, "Status": 1,
            "Start": "2025-12-15T23:00:00Z",
            "Omschrijving": "Biologie",
            "Inhoud": "<p>Hoofdstuk 3 leren</p>"
        ]]
        let allDayDrafts = MagisterService.drafts(
            fromAgenda: allDay,
            today: today,
            tomorrow: tomorrow,
            now: now,
            calendar: calendar
        )
        check(
            "magister: hele dag in UTC",
            allDayDrafts.map(\.title) == ["Biologie: Hoofdstuk 3 leren"]
                && allDayDrafts.first?.day == "2025-12-16",
            "\(allDayDrafts)"
        )

        let assignments: [[String: Any]] = [
            [
                "Titel": "Woordjes unit 4", "Vak": "Engels",
                "Omschrijving": "<p>Leren blz. 40</p>",
                "InleverenVoor": "2025-12-16T23:59:00", "Afgesloten": false
            ],
            [
                "Titel": "Werkstuk", "Vak": "Geschiedenis",
                "InleverenVoor": "2025-12-16T23:59:00",
                "IngeleverdOp": "2025-12-14T10:00:00"
            ],
            [
                "Titel": "Oud", "Vak": "Frans",
                "InleverenVoor": "2025-12-15T23:59:00"
            ],
            [
                "Titel": "Later", "Vak": "Frans",
                "InleverenVoor": "2025-12-17T23:59:00"
            ]
        ]
        let opdrachten = MagisterService.drafts(
            fromAssignments: assignments,
            today: today,
            tomorrow: tomorrow,
            now: now,
            calendar: calendar
        )
        check(
            "magister: opdrachten vandaag en morgen",
            opdrachten.map(\.title) == [
                "Engels: Woordjes unit 4 — Leren blz. 40",
                "Frans: Oud"
            ] && opdrachten.map(\.day) == ["2025-12-16", nil],
            "\(opdrachten)"
        )

        check(
            "magister: pkce",
            MagisterService.pkceChallenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
                == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        )
        check("magister: dag", MagisterService.dayKey(tomorrow, calendar: calendar) == "2025-12-16")
    }

    private static func blokkade() {
        check("blok: domein uit url", BlockRules.domain(from: "https://www.YouTube.com/watch?v=abc") == "youtube.com")
        check("blok: domein zonder www", BlockRules.domain(from: "youtube.com") == "youtube.com")
        check("blok: domein met punt erachter", BlockRules.domain(from: "youtube.com.") == "youtube.com")
        check("blok: domein met pad", BlockRules.domain(from: "reddit.com/r/swift") == "reddit.com")
        check("blok: domein met poort", BlockRules.domain(from: "www.example.com:8080/x") == "example.com")
        check("blok: domein geen site", BlockRules.domain(from: "geen site") == nil)
        check("blok: domein leeg", BlockRules.domain(from: "   ") == nil)
        check("blok: op naam", BlockRules.matches(address: "https://m.youtube.com/watch?v=1", domain: "youtube.com"))
        check(
            "blok: notyoutube.com is geen youtube",
            !BlockRules.matches(address: "https://notyoutube.com", domain: "youtube.com")
        )
        check(
            "blok: welk domein",
            BlockRules.blockingDomain(of: "https://www.twitch.tv/directory", in: ["youtube.com", "twitch.tv"]) == "twitch.tv"
        )
        check(
            "blok: niets van toepassing",
            BlockRules.blockingDomain(of: "https://example.com", in: ["youtube.com"]) == nil
        )
        check(
            "blok: lijst opgeschoond",
            BlockRules.clean(["WWW.YouTube.com", "youtube.com/", "netflix.com"]) == ["youtube.com", "netflix.com"]
        )

        let script = BrowserTabs.closeScript(app: "Safari", domains: ["www.youtube.com", "netflix.com"])
        check(
            "blok: script voor Safari",
            script?.contains("tell application \"Safari\"") == true
                && script?.contains("\"youtube.com\", \"netflix.com\"") == true
        )
        check(
            "blok: laatste tabblad blijft staan (geen venster dicht)",
            script?.contains("set URL of tab i of w to \"about:blank\"") == true
                && script?.contains("if aantal > 1 then") == true
        )
        check("blok: script voor Firefox niet", BrowserTabs.closeScript(app: "Firefox", domains: ["youtube.com"]) == nil)
        check("blok: script zonder sites", BrowserTabs.closeScript(app: "Safari", domains: []) == nil)

        check("blok: app \"Chrome\"", BlockListEditor.bundleID(from: "Chrome") == "com.google.Chrome")
        check("blok: app \"chrome\"", BlockListEditor.bundleID(from: "chrome") == "com.google.Chrome")
        check("blok: app-ID", BlockListEditor.bundleID(from: "com.example.App") == "com.example.App")
        check("blok: app onzin", BlockListEditor.bundleID(from: "geen app") == nil)

        // Aan- en uitvinken vanuit het menu.
        check("blok: app aanzetten", BlockRules.toggledApp("com.x.Y", in: [], on: true) == ["com.x.Y"])
        check("blok: app dubbel aanzetten", BlockRules.toggledApp("com.x.Y", in: ["com.x.Y"], on: true) == ["com.x.Y"])
        check(
            "blok: app uitzetten",
            BlockRules.toggledApp("com.x.Y", in: ["a.b", "com.x.Y"], on: false) == ["a.b"]
        )
        check(
            "blok: site aanzetten",
            BlockRules.toggledSite("www.Netflix.com/browse", in: ["youtube.com"], on: true)
                == ["youtube.com", "netflix.com"]
        )
        check(
            "blok: site uitzetten",
            BlockRules.toggledSite("netflix.com", in: ["youtube.com", "netflix.com"], on: false)
                == ["youtube.com"]
        )
        check(
            "blok: site onzin aanzetten",
            BlockRules.toggledSite("geen site", in: ["youtube.com"], on: true) == ["youtube.com"]
        )
        // Een app die niet in de vaste lijst staat, wordt in de Programmamap opgezocht.
        if let found = BlockListEditor.installedBundleID(named: "Calculator") {
            check("blok: app op naam gezocht", BlockListEditor.bundleID(from: "calculator") == found)
        }

        let old = Data(#"{"distractionBundleIDs": ["com.google.Chrome"]}"#.utf8)
        let merged = try? JSONDecoder().decode(Settings.self, from: old)
        check(
            "blok: oude settings krijgen de standaardwebsites",
            merged?.blockedURLs.contains("youtube.com") == true
        )
        check("blok: eigen apps blijven", merged?.distractionBundleIDs == ["com.google.Chrome"])

        // Edge hoeft niet standaard geblokkeerd te worden. Een oud bestand
        // (zonder blockListVersion) verliest hem eenmalig; vink je hem zelf
        // weer aan, dan blijft hij staan.
        check(
            "blok: Edge niet standaard",
            !Settings().distractionBundleIDs.contains("com.microsoft.edgemac")
        )
        let withEdge = Data(#"{"distractionBundleIDs": ["com.google.Chrome", "com.microsoft.edgemac"]}"#.utf8)
        let migrated = try? JSONDecoder().decode(Settings.self, from: withEdge)
        check(
            "blok: oude settings zonder Edge",
            migrated?.distractionBundleIDs == ["com.google.Chrome"]
                && migrated?.blockListVersion == Settings.currentBlockListVersion
        )
        let keptEdge = Data(
            #"{"blockListVersion": 2, "distractionBundleIDs": ["com.microsoft.edgemac"]}"#.utf8
        )
        let keptSettings = try? JSONDecoder().decode(Settings.self, from: keptEdge)
        check(
            "blok: Edge zelf aangevinkt blijft",
            keptSettings?.distractionBundleIDs == ["com.microsoft.edgemac"]
        )
    }

    private static func coachLines() {
        for state in CoachState.allCases {
            let line = CoachLines.line(for: state)
            check("coachtekst \(state.rawValue)", !line.isEmpty)
        }
        check("coachtekst gebeurtenis", !CoachLines.line(for: .distraction).isEmpty)
    }

    /// Geplande appjes (WhatsApp) en het openen en sluiten van dingen.
    private static func planning() {
        check("appje: nummer uit 06", WhatsApp.phone("06 1234 5678") == "+31612345678")
        check("appje: nummer met +31", WhatsApp.phone("+31 6 1234 5678") == "+31612345678")
        check("appje: nummer met 0031", WhatsApp.phone("0031612345678") == "+31612345678")
        check("appje: naam is geen nummer", WhatsApp.phone("Maaren") == nil)

        let app = WhatsApp.link(phone: "+31612345678", text: "Kom je naar school")
        check(
            "appje: WhatsApp-app-link",
            app?.absoluteString == "whatsapp://send?phone=31612345678&text=Kom%20je%20naar%20school"
        )
        let web = WhatsApp.link(phone: "+31612345678", text: "Kom je naar school", web: true)
        check(
            "appje: WhatsApp-web-link",
            web?.absoluteString == "https://wa.me/31612345678?text=Kom%20je%20naar%20school"
        )
        check(
            "appje: zonder nummer",
            WhatsApp.link(phone: nil, text: "Hoi")?.absoluteString == "whatsapp://send?text=Hoi"
        )
        check(
            "appje: verstuurt zelf op Enter",
            WhatsApp.autoSendSource.contains("key code 36")
                && WhatsApp.autoSendSource.contains("frontmost of target")
        )
        check(
            "contacten: naam",
            ContactsLookup.displayName(given: "Piet", family: "Jansen", organization: "") == "Piet Jansen"
        )
        check(
            "contacten: bedrijfsnaam",
            ContactsLookup.displayName(given: "", family: "", organization: "Sportclub") == "Sportclub"
        )
        let candidates = [
            ContactsLookup.Candidate(name: "Piet Jansen", phone: "+31611111111"),
            ContactsLookup.Candidate(name: "Jan de Vries", phone: "+31622222222"),
            ContactsLookup.Candidate(name: "Sportclub", phone: "+31633333333"),
            ContactsLookup.Candidate(name: "Peter Jansen", phone: "+31644444444", aliases: ["Pietje"]),
            ContactsLookup.Candidate(name: "José García", phone: "+31655555555")
        ]
        check(
            "contacten: Piet",
            ContactsLookup.bestPhone(for: "Piet", in: candidates) == "+31611111111"
        )
        check(
            "contacten: Jansen",
            ContactsLookup.bestPhone(for: "Jansen", in: candidates) != nil
        )
        check(
            "contacten: Piet J",
            ContactsLookup.bestPhone(for: "Piet J", in: candidates) == "+31611111111"
        )
        check(
            "contacten: club",
            ContactsLookup.bestPhone(for: "club", in: candidates) == "+31633333333"
        )
        check(
            "contacten: roepnaam",
            ContactsLookup.bestPhone(for: "pietje", in: candidates) == "+31644444444"
        )
        check(
            "contacten: accenten",
            ContactsLookup.bestPhone(for: "Jose", in: candidates) == "+31655555555"
        )
        check(
            "appje: zoekt getypte naam in WhatsApp",
            WhatsApp.pickSource(name: "Piet").contains("keystroke \"Piet\"")
                && WhatsApp.pickSource(name: "Piet").contains("Chat niet geopend.")
        )

        var plans = PlannedMessages()
        let day = TodayStats.todayKey()
        plans.add(recipient: "Maaren", text: "Kom je naar school", minutes: 12 * 60, day: day)
        plans.add(recipient: "Maaren", text: "Tot straks", minutes: 12 * 60 + 30, day: day)
        check("appje: gepland", plans.items.count == 2 && plans.openCount == 2)
        check("appje: regel", plans.items.first?.line == "12:00 Maaren: Kom je naar school")

        let calendar = Calendar.current
        func clock(_ hour: Int, _ minute: Int) -> Date {
            var parts = calendar.dateComponents([.year, .month, .day], from: Date())
            parts.hour = hour
            parts.minute = minute
            return calendar.date(from: parts) ?? Date()
        }
        check("appje: om 11:59 nog niets", plans.due(now: clock(11, 59)).isEmpty)
        let due = plans.due(now: clock(12, 0))
        check(
            "appje: om 12:00 gaat hij af",
            due.count == 1 && due.first?.text == "Kom je naar school"
        )
        if let first = due.first { plans.markSent(id: first.id) }
        check("appje: niet twee keer", plans.due(now: clock(12, 5)).isEmpty)
        check("appje: nog één open", plans.openCount == 1)
        let later = plans.due(now: clock(12, 30))
        check("appje: om 12:30 de tweede", later.count == 1 && later.first?.text == "Tot straks")

        // Nieuwe dag: de planning van vandaag vervalt.
        plans.rollOver(day: "2999-01-01")
        check("appje: nieuwe dag ruimt op", plans.items.isEmpty && plans.day == "2999-01-01")

        // Oud bestand (zonder sent) blijft leesbaar.
        let old = Data(#"{"items":[{"recipient":"Maaren","text":"Hoi","minutes":720}]}"#.utf8)
        let legacy = try? JSONDecoder().decode(PlannedMessages.self, from: old)
        check(
            "appje: oud bestand leest",
            legacy?.items.first?.recipient == "Maaren" && legacy?.items.first?.sent == false
        )

        // Openen: een app, een map of een website.
        check("openen: map Downloads", OpenThing.parse("Downloads") == .folder(Paths.downloads))
        check("openen: map met ~", OpenThing.parse("~/Downloads") == .folder(Paths.downloads))
        check(
            "openen: website met https",
            OpenThing.parse("https://magister.net") == .website(URL(string: "https://magister.net")!)
        )
        check(
            "openen: website zonder https",
            OpenThing.parse("magister.net") == .website(URL(string: "https://magister.net")!)
        )
        check(
            "openen: app Edge",
            OpenThing.parse("Edge") == .app(bundleID: "com.microsoft.edgemac", name: "Edge")
        )
        check("openen: leeg", OpenThing.parse("   ") == nil)
    }
}

/// Hulpmiddel voor ontwikkelaars: schrijft de ingebouwde sprites als één
/// controleblad naar een PNG (`MacBookCoach --dump-sprites <map>`), of naar
/// /tmp. Handig om te zien of je pixel-art klopt.
enum SpriteDump {
    static func run(directory: String?) {
        let folder = URL(fileURLWithPath: directory ?? NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let states = CoachState.allCases
        let cell: CGFloat = CGFloat(BuiltinSprites.width) * 6
        let padding: CGFloat = 14
        let width = padding + CGFloat(states.count) * (cell + padding)
        let size = NSSize(width: width, height: cell + padding * 2)

        let sheet = NSImage(size: size)
        sheet.lockFocus()
        CoachPalette.paper.setFill()
        NSRect(origin: .zero, size: size).fill()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = .none
        NSGraphicsContext.current?.shouldAntialias = false

        for (index, state) in states.enumerated() {
            guard let image = BuiltinSprites.image(BuiltinSprites.grid(for: state), scale: 6) else { continue }
            let x = padding + CGFloat(index) * (cell + padding)
            image.draw(in: NSRect(x: x, y: padding, width: cell, height: cell))
        }

        NSGraphicsContext.restoreGraphicsState()
        sheet.unlockFocus()

        guard let tiff = sheet.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:])
        else { return }

        let url = folder.appendingPathComponent("macbook-coach-sprites.png")
        try? png.write(to: url)
        print("Sprites geschreven naar \(url.path)")
    }
}

/// Schrijft het bijwerkscript naar een bestand (`--dump-updater [map]`), zodat
/// het los te testen is.
enum UpdateScriptDump {
    static func run(directory: String?) {
        let folder = URL(fileURLWithPath: directory ?? NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("macbook-coach-update.sh")
        do {
            try SelfUpdater.script().write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            print("Bijwerkscript geschreven naar \(url.path)")
        } catch {
            print("Kon het script niet schrijven: \(error.localizedDescription)")
        }
    }
}
