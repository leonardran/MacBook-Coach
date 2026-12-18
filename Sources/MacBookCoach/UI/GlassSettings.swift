import AppKit
import SwiftUI

/// De instellingen van het Liquid Glass-thema: dezelfde keuzes als het
/// pixelvenster, in de ontwerptaal van Apple (materiaal, ronde vormen, SF).
final class GlassSettingsModel: ObservableObject {
    let engine: CoachEngine
    var onClose: (() -> Void)?
    var onLiveChange: (() -> Void)?

    struct BlockItem: Identifiable, Hashable {
        let id: String
        let label: String
    }

    @Published var focusMinutes = 25
    @Published var breakMinutes = 5
    @Published var dailyGoalMinutes = 180
    @Published var distractionWarnSeconds = 90
    @Published var batteryWarnPercent = 20
    @Published var streakWarnMinutes = 45
    @Published var shortcutName = ""
    @Published var tidyDownloads = true
    @Published var tidyDesktop = true
    @Published var tidyDocuments = true
    @Published var tidyPictures = false
    @Published var tidyMusic = false
    @Published var tidyMovies = false
    @Published var countBrowserTabs = false
    @Published var quitApps = false
    @Published var blockDistractingApps = true
    @Published var roamingCoach = true
    @Published var soundEnabled = true
    @Published var magisterAutoFetch = true
    @Published var theme: AppTheme = .glass
    @Published var language: AppLanguage = .dutch
    @Published var apps: [BlockItem] = []
    @Published var sites: [BlockItem] = []
    @Published var selectedApps: Set<String> = []
    @Published var selectedSites: Set<String> = []
    @Published var newApp = ""
    @Published var newSite = ""

    private var observers: [NSObjectProtocol] = []

    init(engine: CoachEngine) {
        self.engine = engine
        load(from: engine.settings)
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            MagisterService.didChange,
            UpdateService.didChange,
            NSApplication.didBecomeActiveNotification
        ]
        for name in names {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    self?.objectWillChange.send()
                }
            )
        }
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func load(from settings: Settings) {
        focusMinutes = settings.focusMinutes
        breakMinutes = settings.breakMinutes
        dailyGoalMinutes = settings.dailyGoalMinutes
        distractionWarnSeconds = settings.distractionWarnSeconds
        batteryWarnPercent = settings.batteryWarnPercent
        streakWarnMinutes = settings.streakWarnMinutes
        shortcutName = settings.doNotDisturbShortcutName
        tidyDownloads = settings.tidyDownloads
        tidyDesktop = settings.tidyDesktop
        tidyDocuments = settings.tidyDocuments
        tidyPictures = settings.tidyPictures
        tidyMusic = settings.tidyMusic
        tidyMovies = settings.tidyMovies
        countBrowserTabs = settings.countBrowserTabs
        quitApps = settings.focusQuitsApps
        blockDistractingApps = settings.blockDistractingApps
        roamingCoach = settings.roamingCoach
        soundEnabled = settings.soundEnabled
        magisterAutoFetch = settings.magisterAutoFetch
        theme = settings.theme
        language = settings.language

        var appItems = BlockListEditor.knownApps.map {
            BlockItem(id: $0.bundleID, label: $0.name)
        }
        for id in settings.distractionBundleIDs where !appItems.contains(where: { $0.id == id }) {
            appItems.append(BlockItem(id: id, label: BlockListEditor.appName(for: id)))
        }
        apps = appItems
        selectedApps = Set(settings.distractionBundleIDs)

        let cleaned = BlockRules.clean(settings.blockedURLs)
        var siteItems = BlockListEditor.knownSites.map { BlockItem(id: $0, label: $0) }
        for site in cleaned where !siteItems.contains(where: { $0.id == site }) {
            siteItems.append(BlockItem(id: site, label: site))
        }
        sites = siteItems
        selectedSites = Set(cleaned)
    }

    // MARK: - Blokkeerlijst

    func setApp(_ id: String, on: Bool) {
        if on { selectedApps.insert(id) } else { selectedApps.remove(id) }
        applyBlockList()
    }

    func setSite(_ id: String, on: Bool) {
        if on { selectedSites.insert(id) } else { selectedSites.remove(id) }
        applyBlockList()
    }

    @discardableResult
    func addApp(named text: String) -> Bool {
        guard let bundle = BlockListEditor.bundleID(from: text) else { return false }
        if !apps.contains(where: { $0.id == bundle }) {
            apps.append(BlockItem(id: bundle, label: BlockListEditor.appName(for: bundle)))
        }
        selectedApps.insert(bundle)
        applyBlockList()
        return true
    }

    @discardableResult
    func addSite(_ text: String) -> Bool {
        guard let domain = BlockRules.domain(from: text) else { return false }
        if !sites.contains(where: { $0.id == domain }) {
            sites.append(BlockItem(id: domain, label: domain))
        }
        selectedSites.insert(domain)
        applyBlockList()
        return true
    }

    func addTypedApp() {
        if addApp(named: newApp) { newApp = "" } else { NSSound.beep() }
    }

    func addTypedSite() {
        if addSite(newSite) { newSite = "" } else { NSSound.beep() }
    }

    /// Vinken geldt meteen (net als in het pixelvenster): je hoeft niet op
    /// Opslaan te wachten en een dichtgeklikt venster gooit het niet weg.
    private func applyBlockList() {
        let bundleIDs = apps.filter { selectedApps.contains($0.id) }.map(\.id)
        let urls = sites.filter { selectedSites.contains($0.id) }.map(\.id)
        engine.updateSettings { settings in
            settings.distractionBundleIDs = bundleIDs
            settings.blockedURLs = urls
        }
        onLiveChange?()
    }

    // MARK: - Acties

    func save() {
        let magisterWasOn = engine.settings.magisterAutoFetch
        let bundleIDs = apps.filter { selectedApps.contains($0.id) }.map(\.id)
        let urls = sites.filter { selectedSites.contains($0.id) }.map(\.id)
        engine.updateSettings { settings in
            settings.focusMinutes = focusMinutes
            settings.breakMinutes = breakMinutes
            settings.dailyGoalMinutes = dailyGoalMinutes
            settings.distractionWarnSeconds = distractionWarnSeconds
            settings.batteryWarnPercent = batteryWarnPercent
            settings.streakWarnMinutes = streakWarnMinutes
            settings.doNotDisturbShortcutName = shortcutName.trimmingCharacters(in: .whitespaces)
            settings.distractionBundleIDs = bundleIDs
            settings.blockedURLs = urls
            settings.tidyDownloads = tidyDownloads
            settings.tidyDesktop = tidyDesktop
            settings.tidyDocuments = tidyDocuments
            settings.tidyPictures = tidyPictures
            settings.tidyMusic = tidyMusic
            settings.tidyMovies = tidyMovies
            settings.countBrowserTabs = countBrowserTabs
            settings.focusQuitsApps = quitApps
            settings.blockDistractingApps = blockDistractingApps
            settings.roamingCoach = roamingCoach
            settings.soundEnabled = soundEnabled
            settings.magisterAutoFetch = magisterAutoFetch
            settings.theme = theme
            settings.language = language
        }
        if magisterWasOn != engine.settings.magisterAutoFetch {
            MagisterService.shared.autoFetchSettingChanged()
        }
        engine.say(L.t("Instellingen opgeslagen. Nu uitvoeren."), flash: .good, seconds: 6)
        onClose?()
    }

    func cancel() {
        onClose?()
    }

    func openSprites() {
        Paths.ensure()
        NSWorkspace.shared.open(Paths.spritesDir)
    }

    func setTheme(_ value: AppTheme) {
        guard theme != value else { return }
        theme = value
        guard engine.settings.theme != value else { return }
        engine.updateSettings { $0.theme = value }
        onLiveChange?()
    }

    /// Wisselen van taal geldt meteen (ook zonder Opslaan): de teksten in
    /// dit venster en het dashboard volgen de nieuwe taal.
    func setLanguage(_ value: AppLanguage) {
        guard language != value else { return }
        language = value
        guard engine.settings.language != value else { return }
        engine.updateSettings { $0.language = value }
        onLiveChange?()
    }

    // MARK: - Magister

    var magisterLoggedIn: Bool { MagisterService.shared.state.isLoggedIn }
    var magisterBusy: Bool { MagisterService.shared.isBusy }
    var magisterHasError: Bool { MagisterService.shared.lastError != nil }

    var magisterStatusText: String {
        let service = MagisterService.shared
        switch service.state {
        case .loggedOut:
            if let error = service.lastError { return L.f("Niet gekoppeld — %@", error) }
            return L.t("Niet gekoppeld")
        case .loggingIn:
            return L.t("Bezig met inloggen in Magister…")
        case .loggedIn(let name):
            var line = name.isEmpty ? L.t("Gekoppeld") : L.f("Gekoppeld als %@", name)
            if let date = service.lastFetch {
                line += L.f(" · opgehaald %@", Self.clock(date))
            }
            if let error = service.lastError {
                line += L.f(" · %@", error)
            }
            return line
        case .failed(let message):
            return L.f("Niet gekoppeld — %@", message)
        }
    }

    func magisterLogin() {
        let service = MagisterService.shared
        if service.state.isLoggedIn {
            service.logout()
        } else {
            service.login(manualFetch: false)
        }
    }

    func magisterFetch() {
        MagisterService.shared.fetchTomorrow(manual: true)
    }

    private static func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - Sprites en versie

    var spritesText: String {
        let found = SpriteLibrary.availableCustomSprites()
        return found.isEmpty
            ? L.t("Eigen sprites: geen — de ingebouwde coach is in gebruik.")
            : L.f("Eigen sprites: %@", found.joined(separator: ", "))
    }

    var versionText: String {
        let info = InstallInfo.load()
        let update = UpdateService.quickStatus()
        let version = info?.version ?? update.version ?? L.t("onbekend")
        if let source = update.sourcePath {
            return update.available
                ? L.f("Versie %@ · nieuwere bron gevonden — bijwerken kan", version)
                : L.f("Versie %@ · bron: %@", version, source)
        }
        return L.f("Versie %@ · bijwerken via het installer-bestand", version)
    }
}

// MARK: - Het venster

final class GlassSettingsController: NSWindowController, SettingsPresenting {
    let theme: AppTheme = .glass
    private let engine: CoachEngine
    private let model: GlassSettingsModel
    private var hosting: NSHostingView<GlassSettings>?
    private var loadedRevision = -1

    var isVisible: Bool { window?.isVisible == true }

    init(engine: CoachEngine) {
        self.engine = engine
        self.model = GlassSettingsModel(engine: engine)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L.t("MacBook Coach — Instellingen")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 580, height: 480)
        ThemeLibrary.apply(.glass, to: window)
        super.init(window: window)

        model.onClose = { [weak self] in self?.window?.close() }
        model.onLiveChange = { [weak self] in
            guard let self else { return }
            self.loadedRevision = self.engine.settingsRevision
        }

        let host = NSHostingView(rootView: GlassSettings(model: model))
        host.translatesAutoresizingMaskIntoConstraints = false
        host.sizingOptions = []
        window.contentView = host
        hosting = host
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame
        let width = min(680, max(580, (visible?.width ?? 900) - 120))
        let height = min(760, max(480, (visible?.height ?? 800) - 80))
        window.setContentSize(NSSize(width: width, height: height))
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    func present() {
        if window?.isVisible != true {
            model.load(from: engine.settings)
            loadedRevision = engine.settingsRevision
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Als er via het menu iets aan de instellingen veranderde terwijl dit
    /// venster openstaat maar niet actief is: de velden weer bijwerken.
    func syncIfNeeded() {
        guard window?.isVisible == true,
              window?.isKeyWindow == false,
              loadedRevision != engine.settingsRevision
        else { return }
        model.load(from: engine.settings)
        loadedRevision = engine.settingsRevision
    }

    func closeWindow() {
        window?.close()
    }
}

// MARK: - De SwiftUI-weergave

struct GlassSettings: View {
    @ObservedObject var model: GlassSettingsModel
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private var accent: Color {
        colorScheme == .dark
            ? Color(red: 0.49, green: 0.76, blue: 1)
            : Color(red: 0.12, green: 0.34, blue: 0.72)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    timerCard
                    tidyCard
                    focusCard
                    warningsCard
                    magisterCard
                    languageCard
                    appearanceCard
                    spritesCard
                    footer
                }
                .padding(20)
            }
        }
        .font(.system(.body))
        .tint(accent)
        .foregroundStyle(.primary)
        .frame(minWidth: 560, minHeight: 460)
        .background {
            ZStack {
                if reduceTransparency {
                    Color(nsColor: .windowBackgroundColor)
                } else {
                    Rectangle().fill(.regularMaterial)
                    LinearGradient(
                        colors: [accent.opacity(0.16), .clear],
                        startPoint: .topTrailing,
                        endPoint: .center
                    )
                }
            }
            .ignoresSafeArea()
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(accent.opacity(0.12))
                if let sprite = SpriteLibrary.namedArt("hero", height: 78)
                    ?? SpriteLibrary.art(for: model.engine.state, height: 78) {
                    Image(nsImage: sprite).resizable().scaledToFit().padding(5)
                } else {
                    Image(systemName: "figure.run").foregroundStyle(accent)
                }
            }
            .frame(width: 86, height: 86)
            VStack(alignment: .leading, spacing: 4) {
                Text("MacBook Coach").font(.title2.weight(.semibold))
                Text(L.t("Instellingen · Hij kijkt mee. Jij doet het werk."))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 36)
        .padding(.bottom, 14)
    }

    private var timerCard: some View {
        card(L.t("TIMER")) {
            numberRow(L.t("Focusduur (minuten)"), $model.focusMinutes)
            numberRow(L.t("Pauzeduur (minuten)"), $model.breakMinutes)
            numberRow(L.t("Dagdoel (focusminuten)"), $model.dailyGoalMinutes)
        }
    }

    private var tidyCard: some View {
        card(L.t("OPRUIMEN & CHECK-UP")) {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .leading),
                    GridItem(.flexible(), alignment: .leading)
                ],
                alignment: .leading,
                spacing: 8
            ) {
                Toggle(L.t("Downloads opruimen"), isOn: $model.tidyDownloads).toggleStyle(.checkbox)
                Toggle(L.t("Bureaublad opruimen"), isOn: $model.tidyDesktop).toggleStyle(.checkbox)
                Toggle(L.t("Documenten opruimen"), isOn: $model.tidyDocuments).toggleStyle(.checkbox)
                Toggle(L.t("Afbeeldingen opruimen"), isOn: $model.tidyPictures).toggleStyle(.checkbox)
                Toggle(L.t("Muziek opruimen"), isOn: $model.tidyMusic).toggleStyle(.checkbox)
                Toggle(L.t("Films opruimen"), isOn: $model.tidyMovies).toggleStyle(.checkbox)
            }
            Toggle(L.t("Tabbladen tellen bij check-up (vraagt toestemming)"), isOn: $model.countBrowserTabs)
                .toggleStyle(.checkbox)
        }
    }

    private var focusCard: some View {
        card(L.t("FOCUS-MODUS")) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(L.t("Focus-modus sluit apps echt af (anders verbergen)"), isOn: $model.quitApps)
                    .toggleStyle(.checkbox)
                Toggle(L.t("Tijdens focus afleidende apps meteen weer sluiten"), isOn: $model.blockDistractingApps)
                    .toggleStyle(.checkbox)
                Toggle(L.t("Coach loopt over je scherm"), isOn: $model.roamingCoach)
                    .toggleStyle(.checkbox)
            }
            HStack(spacing: 10) {
                Text(L.t("Niet Storen-shortcut")).font(.callout)
                    .frame(width: 170, alignment: .trailing)
                TextField(L.t("bijv. Focus aan"), text: $model.shortcutName)
                    .textFieldStyle(.roundedBorder)
            }
            Text(L.t("Tegenhouden tijdens focus")).font(.callout)
            HStack(alignment: .top, spacing: 12) {
                blockColumn(
                    title: L.t("APPS"),
                    placeholder: L.t("App-ID"),
                    items: model.apps,
                    ticked: model.selectedApps,
                    onToggle: { id, on in model.setApp(id, on: on) },
                    text: $model.newApp,
                    onAdd: { model.addTypedApp() }
                )
                blockColumn(
                    title: L.t("WEBSITES (URL)"),
                    placeholder: L.t("Website-URL"),
                    items: model.sites,
                    ticked: model.selectedSites,
                    onToggle: { id, on in model.setSite(id, on: on) },
                    text: $model.newSite,
                    onAdd: { model.addTypedSite() }
                )
            }
        }
    }

    private var warningsCard: some View {
        card(L.t("WAARSCHUWINGEN")) {
            numberRow(L.t("Afleiding na (sec)"), $model.distractionWarnSeconds)
            numberRow(L.t("Batterij onder (%)"), $model.batteryWarnPercent)
            numberRow(L.t("Pauze na (min)"), $model.streakWarnMinutes)
            Toggle(L.t("Geluid bij waarschuwingen"), isOn: $model.soundEnabled)
                .toggleStyle(.checkbox)
        }
    }

    private var magisterCard: some View {
        card(L.t("MAGISTER")) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: model.magisterLoggedIn ? "checkmark.circle.fill" : "person.crop.circle")
                    .foregroundStyle(model.magisterLoggedIn ? accent : Color.secondary)
                Text(model.magisterStatusText)
                    .font(.callout)
                    .foregroundStyle(model.magisterLoggedIn && !model.magisterHasError ? Color.primary : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button(model.magisterLoggedIn ? L.t("Loskoppelen") : L.t("Inloggen")) {
                    model.magisterLogin()
                }
                .modifier(SettingsGlassButton(prominent: false, nativeGlass: !reduceTransparency))
                Button(L.t("Nu ophalen")) {
                    model.magisterFetch()
                }
                .modifier(SettingsGlassButton(prominent: false, nativeGlass: !reduceTransparency))
                .disabled(!model.magisterLoggedIn || model.magisterBusy)
            }
            Toggle(L.t("Huiswerk voor morgen automatisch ophalen"), isOn: $model.magisterAutoFetch)
                .toggleStyle(.checkbox)
        }
    }

    private var languageCard: some View {
        card(L.t("TAAL")) {
            Text(L.t("Taal")).font(.callout)
            Picker(
                L.t("Taal"),
                selection: Binding(
                    get: { model.language },
                    set: { model.setLanguage($0) }
                )
            ) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.title).tag(language)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(L.t("De app wisselt meteen van taal: dashboard, menu, meldingen en dit venster. Je hoeft niet opnieuw op te starten."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var appearanceCard: some View {
        card(L.t("WEERGAVE")) {
            Text(L.t("Thema")).font(.callout)
            Picker(
                L.t("Thema"),
                selection: Binding(
                    get: { model.theme },
                    set: { model.setTheme($0) }
                )
            ) {
                ForEach(AppTheme.allCases, id: \.self) { theme in
                    Text(theme.title).tag(theme)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(L.t("Liquid Glass is de standaard: materiaal, ronde vormen en SF — zoals macOS zelf. Pixel is het oude harde paneel; het dashboard wisselt meteen. Dit venster volgt het nieuwe thema als je het opnieuw opent."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var spritesCard: some View {
        card(L.t("SPRITES")) {
            Text(model.spritesText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(model.versionText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(L.t("Sprites-map")) {
                model.openSprites()
            }
            .modifier(SettingsGlassButton(prominent: false, nativeGlass: !reduceTransparency))
            Spacer()
            Button(L.t("Annuleren")) {
                model.cancel()
            }
            .modifier(SettingsGlassButton(prominent: false, nativeGlass: !reduceTransparency))
            .keyboardShortcut(.cancelAction)
            Button(L.t("Opslaan")) {
                model.save()
            }
            .modifier(SettingsGlassButton(prominent: true, nativeGlass: !reduceTransparency))
            .keyboardShortcut(.defaultAction)
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    // MARK: - Bouwstenen

    private func card<Content: View>(
        _ title: String,
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 17)
        return VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background {
            shape.fill(Color(nsColor: .controlBackgroundColor).opacity(reduceTransparency ? 1 : 0.73))
                .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
        }
    }

    private func numberRow(_ title: String, _ value: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            TextField("", value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
        }
    }

    private func blockColumn(
        title: String,
        placeholder: String,
        items: [GlassSettingsModel.BlockItem],
        ticked: Set<String>,
        onToggle: @escaping (String, Bool) -> Void,
        text: Binding<String>,
        onAdd: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items) { item in
                        Toggle(
                            item.label,
                            isOn: Binding(
                                get: { ticked.contains(item.id) },
                                set: { onToggle(item.id, $0) }
                            )
                        )
                        .toggleStyle(.checkbox)
                        .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            .frame(height: 132)
            .background {
                shape.fill(Color(nsColor: .textBackgroundColor).opacity(0.55))
                    .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
            }
            HStack(spacing: 6) {
                TextField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(onAdd)
                Button(action: onAdd) {
                    Image(systemName: "plus").font(.body.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .help(L.t("Toevoegen en meteen aanzetten"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SettingsGlassButton: ViewModifier {
    var prominent: Bool
    var nativeGlass: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26, *), nativeGlass {
            if prominent { content.buttonStyle(.glassProminent) }
            else { content.buttonStyle(.glass) }
        } else {
            if prominent { content.buttonStyle(.borderedProminent) }
            else { content.buttonStyle(.bordered) }
        }
    }
}
