import AppKit
import CryptoKit
import Foundation
import WebKit

/// Kijkt zelf in Magister naar het huiswerk voor morgen en zet het op de lijst.
/// Inloggen gaat via het echte Magister-inlogscherm (OAuth); er wordt alleen
/// een refresh-token bewaard, nooit je wachtwoord.
final class MagisterService: NSObject {
    static let shared = MagisterService()
    static let didChange = Notification.Name("MacBookCoach.MagisterDidChange")

    enum State: Equatable {
        case loggedOut
        case loggingIn
        case loggedIn(name: String)
        case failed(String)

        var isLoggedIn: Bool {
            if case .loggedIn = self { return true }
            return false
        }
    }

    enum MagisterError: Error {
        case tokenRejected(String)
        case network(String)
        case server(Int, String)
        case parse(String)
        case auth(String)

        var isTokenRejected: Bool {
            if case .tokenRejected = self { return true }
            return false
        }

        var message: String {
            switch self {
            case .tokenRejected(let text): return text
            case .network: return L.t("Magister is niet bereikbaar.")
            case .server(let code, _): return L.f("Magister geeft een fout (%d).", code)
            case .parse(let text): return text
            case .auth(let text): return text
            }
        }
    }

    struct Stored: Codable {
        var refreshToken: String
        var name: String?
        var personId: Int?
        var apiEndpoint: String?
    }

    struct TokenResponse: Decodable {
        let access_token: String
        let refresh_token: String?
    }

    private struct AuthFlow {
        let verifier: String
        let state: String
        let nonce: String
        let challenge: String
    }

    private(set) var state: State = .loggedOut
    private(set) var lastFetch: Date?
    private(set) var lastError: String?
    private(set) var lastFound = 0
    var isBusy: Bool { isFetching }

    private var store: Stored?
    private var timer: Timer?
    private var isFetching = false
    private var started = false
    private var pendingManual = false
    private var authFlow: AuthFlow?
    private var loginWindow: NSWindow?
    private var webView: WKWebView?

    // MARK: - Levensloop

    func start() {
        guard !started else { return }
        started = true
        store = Self.loadStore()
        if let store {
            state = .loggedIn(name: store.name ?? "")
        }
        let timer = Timer(timeInterval: 30 * 60, repeats: true) { [weak self] _ in
            self?.autoFetch()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Kort na het starten één keer kijken of er nieuw huiswerk is.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.autoFetch()
        }
    }

    private func autoFetch() {
        guard CoachEngine.shared.settings.magisterAutoFetch else { return }
        fetchTomorrow(manual: false)
    }

    /// Als de schakelaar in Instellingen net aangezet is: meteen ophalen.
    func autoFetchSettingChanged() {
        guard CoachEngine.shared.settings.magisterAutoFetch, store != nil else { return }
        fetchTomorrow(manual: false)
    }

    private func setState(_ new: State) {
        guard state != new else { return }
        state = new
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    private func notify() {
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    // MARK: - Inloggen

    /// Opent het Magister-inlogscherm. Na een geslaagde login wordt meteen
    /// huiswerk voor morgen opgehaald.
    func login(manualFetch: Bool = false) {
        guard state != .loggingIn else { return }
        pendingManual = manualFetch
        setState(.loggingIn)
        let verifier = Self.randomString(50)
        let complete = AuthFlow(
            verifier: verifier,
            state: Self.randomString(50),
            nonce: Self.randomHex(32),
            challenge: Self.pkceChallenge(verifier)
        )
        authFlow = complete
        guard let url = Self.authorizeURL(flow: complete) else {
            failLogin(L.t("Kon de Magister-login niet starten."), manual: manualFetch)
            return
        }

        let config = WKWebViewConfiguration()
        let web = WKWebView(frame: .zero, configuration: config)
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        web.navigationDelegate = self
        web.uiDelegate = self

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 700),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = L.t("Magister koppelen")
        window.contentView = web
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 380, height: 480)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        web.load(URLRequest(url: url))

        loginWindow = window
        webView = web
    }

    func logout() {
        closeLoginWindow()
        authFlow = nil
        try? FileManager.default.removeItem(at: Paths.magisterFile)
        store = nil
        lastFetch = nil
        lastFound = 0
        lastError = nil
        setState(.loggedOut)
        notify()
    }

    private func closeLoginWindow() {
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        if let window = loginWindow {
            window.delegate = nil
            window.orderOut(nil)
            window.close()
        }
        loginWindow = nil
        webView = nil
    }

    private func failLogin(_ message: String, manual: Bool) {
        closeLoginWindow()
        authFlow = nil
        pendingManual = false
        lastError = message
        setState(.loggedOut)
        if manual {
            CoachEngine.shared.say("Magister: \(message)", flash: .alarm, seconds: 10)
            CoachAlert.show(title: "MAGISTER", message: message, state: .alarm, sound: .alarm)
        }
    }

    private func completeLogin(with url: URL) {
        guard let flow = authFlow else { return }
        let fixed = url.absoluteString.replacingOccurrences(of: "#", with: "?")
        let items = URLComponents(string: fixed)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value
        }

        if let error = value("error") {
            let description = value("error_description") ?? error
            failLogin(L.f("Inloggen mislukt: %@", description), manual: pendingManual)
            return
        }
        guard let code = value("code") else {
            failLogin(L.t("Magister stuurde geen code terug."), manual: pendingManual)
            return
        }
        if let returned = value("state"), returned != flow.state {
            failLogin(L.t("Inloggen mislukt (state klopt niet)."), manual: pendingManual)
            return
        }

        closeLoginWindow()
        authFlow = nil
        let manual = pendingManual
        Self.requestToken(refreshToken: nil, code: code, verifier: flow.verifier) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.failLogin(error.message, manual: manual)
            case .success(let token):
                guard let refresh = token.refresh_token, !refresh.isEmpty else {
                    self.failLogin(L.t("Magister gaf geen refresh-token terug."), manual: manual)
                    return
                }
                let stored = Stored(refreshToken: refresh, name: nil, personId: nil, apiEndpoint: nil)
                self.store = stored
                Self.saveStore(stored)
                self.setState(.loggedIn(name: ""))
                self.handleFreshToken(token, current: stored, manual: manual)
            }
        }
    }

    // MARK: - Ophalen

    /// Haalt het huiswerk voor morgen op en zet nieuwe taken op de lijst.
    func fetchTomorrow(manual: Bool = false) {
        if isFetching {
            if manual {
                CoachAlert.show(
                    title: "MAGISTER",
                    message: L.t("Ik ben al aan het ophalen. Even geduld."),
                    state: .idle,
                    sound: .soft
                )
            }
            return
        }
        guard let current = store ?? Self.loadStore() else {
            if manual { login(manualFetch: true) }
            return
        }
        store = current
        isFetching = true
        pendingManual = manual
        if manual { lastError = nil }
        notify()

        Self.requestToken(
            refreshToken: current.refreshToken,
            code: nil,
            verifier: nil
        ) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.finishFetchWithError(error, manual: manual)
            case .success(let token):
                self.handleFreshToken(token, current: current, manual: manual)
            }
        }
    }

    private func handleFreshToken(_ token: TokenResponse, current: Stored, manual: Bool) {
        var updated = current
        if let refresh = token.refresh_token, !refresh.isEmpty {
            updated.refreshToken = refresh
        }
        if let api = updated.apiEndpoint, let person = updated.personId, person > 0, !api.isEmpty {
            store = updated
            Self.saveStore(updated)
            setState(.loggedIn(name: updated.name ?? ""))
            fetchContent(api: api, personId: person, accessToken: token.access_token, manual: manual)
            return
        }

        Self.discoverAPI(accessToken: token.access_token) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.finishFetchWithError(error, manual: manual)
            case .success(let api):
                Self.fetchAccount(api: api, accessToken: token.access_token) { [weak self] accountResult in
                    guard let self else { return }
                    switch accountResult {
                    case .failure(let error):
                        self.finishFetchWithError(error, manual: manual)
                    case .success(let account):
                        updated.apiEndpoint = api
                        updated.personId = account.id
                        if let name = account.name, !name.isEmpty { updated.name = name }
                        self.store = updated
                        Self.saveStore(updated)
                        self.setState(.loggedIn(name: updated.name ?? ""))
                        self.fetchContent(
                            api: api,
                            personId: account.id,
                            accessToken: token.access_token,
                            manual: manual
                        )
                    }
                }
            }
        }
    }

    private func fetchContent(api: String, personId: Int, accessToken: String, manual: Bool) {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let todayKey = Self.dayKey(today, calendar: calendar)
        let tomorrowKey = Self.dayKey(tomorrow, calendar: calendar)

        // Vandaag én morgen: de lijst is van vandaag, dus huiswerk dat nu
        // voor vandaag klaarstaat hoort er ook op.
        guard let agendaURL = Self.apiURL(
            api: api,
            path: "personen/\(personId)/afspraken",
            query: ["van": todayKey, "tot": tomorrowKey]
        ),
        let assignmentsURL = Self.apiURL(
            api: api,
            path: "personen/\(personId)/opdrachten",
            query: [
                "startdatum": todayKey,
                "einddatum": tomorrowKey,
                "top": "50",
                "skip": "0"
            ]
        ) else {
            finishFetchWithError(.parse(L.t("Geen Magister-adres gevonden.")), manual: manual)
            return
        }

        var agenda: [[String: Any]] = []
        var assignments: [[String: Any]] = []
        var agendaError: MagisterError?
        var assignmentError: MagisterError?
        let group = DispatchGroup()

        group.enter()
        Self.fetchItems(url: agendaURL, accessToken: accessToken, label: "afspraken", optional: false) { result in
            switch result {
            case .success(let items): agenda = items
            case .failure(let error): agendaError = error
            }
            group.leave()
        }
        group.enter()
        Self.fetchItems(url: assignmentsURL, accessToken: accessToken, label: "opdrachten", optional: true) { result in
            switch result {
            case .success(let items): assignments = items
            case .failure(let error): assignmentError = error
            }
            group.leave()
        }

        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            if agendaError?.isTokenRejected == true || assignmentError?.isTokenRejected == true {
                self.finishFetchWithError(
                    .tokenRejected(L.t("Magister-login is verlopen. Koppel opnieuw.")),
                    manual: manual
                )
                return
            }
            if let agendaError, let assignmentError {
                self.finishFetchWithError(agendaError, manual: manual)
                _ = assignmentError
                return
            }

            var drafts: [TodoImport.Draft] = []
            if agendaError == nil {
                drafts += Self.drafts(
                    fromAgenda: agenda,
                    today: today,
                    tomorrow: tomorrow,
                    now: now,
                    calendar: calendar
                )
            }
            if assignmentError == nil {
                drafts += Self.drafts(
                    fromAssignments: assignments,
                    today: today,
                    tomorrow: tomorrow,
                    now: now,
                    calendar: calendar
                )
            }
            if drafts.isEmpty, let error = agendaError ?? assignmentError {
                self.finishFetchWithError(error, manual: manual)
                return
            }

            let result = CoachEngine.shared.importDrafts(drafts)
            self.isFetching = false
            self.lastFetch = Date()
            self.lastFound = drafts.count
            self.lastError = agendaError?.message ?? assignmentError?.message
            self.notify()
            if manual {
                self.reportManual(result, found: drafts.count)
            } else {
                self.reportAuto(result)
            }
        }
    }

    private func finishFetchWithError(_ error: MagisterError, manual: Bool) {
        isFetching = false
        lastError = error.message
        if error.isTokenRejected {
            try? FileManager.default.removeItem(at: Paths.magisterFile)
            store = nil
            setState(.loggedOut)
            if manual {
                login(manualFetch: true)
            } else {
                CoachEngine.shared.say(L.t("Magister-login verlopen. Koppel Magister opnieuw."))
            }
            return
        }
        notify()
        if manual {
            CoachEngine.shared.say(L.f("Magister: %@", error.message), flash: .alarm, seconds: 10)
            CoachAlert.show(
                title: "MAGISTER",
                message: error.message,
                state: .alarm,
                sound: .alarm
            )
        }
    }

    private func reportManual(_ result: TodoImport.Result, found: Int) {
        let engine = CoachEngine.shared
        if result.added > 0 {
            let tasks = result.added == 1 ? L.t("1 taak") : L.f("%d taken", result.added)
            let message = L.f("%@ voor morgen op de lijst.", tasks)
            engine.say(message, flash: .good, seconds: 8)
            CoachAlert.show(title: "MAGISTER", message: message, state: .good, sound: .good)
        } else if found > 0 {
            let message = L.t("Huiswerk voor morgen stond er al op.")
            engine.say(message)
            CoachAlert.show(title: "MAGISTER", message: message, state: .good, sound: .soft)
        } else {
            let message = L.t("Geen huiswerk voor morgen gevonden.")
            engine.say(message)
            CoachAlert.show(title: "MAGISTER", message: message, state: .idle, sound: .soft)
        }
    }

    private func reportAuto(_ result: TodoImport.Result) {
        guard result.added > 0 else { return }
        let tasks = result.added == 1 ? L.t("1 taak") : L.f("%d taken", result.added)
        CoachEngine.shared.say(L.f("%@ voor morgen uit Magister op de lijst.", tasks))
    }

    // MARK: - Magister-antwoord lezen (zonder netwerk, ook te testen)

    static func plainText(fromHTML html: String) -> String {
        guard !html.isEmpty else { return "" }
        var text = html
        text = text.replacingOccurrences(
            of: #"(?i)<br\s*/?>"#,
            with: "\n",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: #"(?i)</(?:p|div|li|ul|ol|h[1-6]|tr|table)>"#,
            with: "\n",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: #"(?i)<li[^>]*>"#,
            with: "- ",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: #"(?s)<[^>]+>"#,
            with: "",
            options: .regularExpression
        )
        text = decodeHTMLEntities(text)
        return ClipboardService.cleanText(text)
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        var value = text
        let named: [String: String] = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
            "&quot;": "\"", "&apos;": "'", "&#39;": "'", "&rsquo;": "'",
            "&lsquo;": "'", "&ldquo;": "\"", "&rdquo;": "\"", "&hellip;": "...",
            "&ndash;": "-", "&mdash;": "-", "&euro;": "€"
        ]
        for (key, replacement) in named {
            value = value.replacingOccurrences(of: key, with: replacement, options: .caseInsensitive)
        }
        let ns = value as NSString
        guard let regex = try? NSRegularExpression(pattern: #"&#(x?[0-9A-Fa-f]+);"#) else {
            return value
        }
        let matches = regex.matches(in: value, range: NSRange(location: 0, length: ns.length))
        for match in matches.reversed() {
            guard match.numberOfRanges > 1 else { continue }
            let token = ns.substring(with: match.range(at: 1))
            let code: UInt32?
            if token.lowercased().hasPrefix("x") {
                code = UInt32(token.dropFirst(), radix: 16)
            } else {
                code = UInt32(token)
            }
            guard let code, let scalar = UnicodeScalar(code),
                  let range = Range(match.range, in: value) else { continue }
            value.replaceSubrange(range, with: String(Character(scalar)))
        }
        return value
    }

    /// Agenda-afspraken (InfoType 1 = huiswerk) voor vandaag en morgen → taken.
    static func drafts(
        fromAgenda events: [[String: Any]],
        today: Date,
        tomorrow: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [TodoImport.Draft] {
        let todayStart = calendar.startOfDay(for: today)
        let tomorrowStart = calendar.startOfDay(for: tomorrow)
        let todayKey = dayKey(todayStart, calendar: calendar)
        let tomorrowKey = dayKey(tomorrowStart, calendar: calendar)
        var result: [TodoImport.Draft] = []
        let sorted = events.sorted {
            (stringValue($0, "Start") ?? "") < (stringValue($1, "Start") ?? "")
        }
        for event in sorted {
            guard (intValue(event, "InfoType") ?? 0) == 1 else { continue }
            let status = intValue(event, "Status") ?? 0
            guard status != 4 && status != 5 else { continue }
            guard boolValue(event, "Afgerond") != true else { continue }

            let due: Date
            if let start = stringValue(event, "Start"), !start.isEmpty {
                let key = dayKey(forMagister: start, calendar: calendar)
                if key == todayKey {
                    due = todayStart
                } else if key == tomorrowKey {
                    due = tomorrowStart
                } else {
                    continue
                }
            } else {
                due = tomorrowStart
            }

            var html = stringValue(event, "Inhoud") ?? ""
            if plainText(fromHTML: html).isEmpty {
                html = stringValue(event, "Aantekening") ?? ""
            }
            if plainText(fromHTML: html).isEmpty {
                html = stringValue(event, "Opmerking") ?? ""
            }
            var text = plainText(fromHTML: html)
            if text.isEmpty, boolValue(event, "HeeftBijlagen") == true {
                text = "Zie bijlagen"
            }
            guard !text.isEmpty else { continue }

            var parsed = TodoImport.parse(text, now: now, calendar: calendar)
            if parsed.isEmpty {
                let single = text.replacingOccurrences(of: "\n", with: " ")
                if !single.isEmpty {
                    parsed = [TodoImport.Draft(title: single, minutes: nil)]
                }
            }
            guard !parsed.isEmpty else { continue }
            result += TodoImport.withContext(
                parsed,
                subject: agendaSubject(event),
                date: due,
                now: now,
                calendar: calendar
            )
        }
        return result
    }

    private static func agendaSubject(_ event: [String: Any]) -> String? {
        if let vakken = value(event, "Vakken") as? [[String: Any]] {
            for vak in vakken {
                if let name = stringValue(vak, "Naam"), !name.isEmpty { return name }
                if let name = stringValue(vak, "Omschrijving"), !name.isEmpty { return name }
            }
        }
        if let omschrijving = stringValue(event, "Omschrijving")?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !omschrijving.isEmpty {
            let generic: Set<String> = [
                "huiswerk", "proefwerk", "tentamen", "toets", "so", "mo",
                "informatie", "notitie", "afspraak", "les"
            ]
            if !generic.contains(omschrijving.lowercased()) { return omschrijving }
        }
        return nil
    }

    /// Openstaande Magister-opdrachten die vandaag of morgen ingeleverd moeten
    /// worden → taken.
    static func drafts(
        fromAssignments items: [[String: Any]],
        today: Date,
        tomorrow: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [TodoImport.Draft] {
        let todayStart = calendar.startOfDay(for: today)
        let tomorrowStart = calendar.startOfDay(for: tomorrow)
        let todayKey = dayKey(todayStart, calendar: calendar)
        let tomorrowKey = dayKey(tomorrowStart, calendar: calendar)
        var result: [TodoImport.Draft] = []
        for item in items {
            guard boolValue(item, "Afgesloten") != true else { continue }
            if let submitted = stringValue(item, "IngeleverdOp"),
               !submitted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            guard let deadline = stringValue(item, "InleverenVoor"),
                  !deadline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { continue }
            let key = dayKey(forMagister: deadline, calendar: calendar)
            let due: Date
            if key == todayKey {
                due = todayStart
            } else if key == tomorrowKey {
                due = tomorrowStart
            } else {
                continue
            }

            let title = (stringValue(item, "Titel") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let description = plainText(fromHTML: stringValue(item, "Omschrijving") ?? "")
            var raw = title.isEmpty ? description : title
            if raw.isEmpty, boolValue(item, "HeeftBijlagen") == true {
                raw = "Zie bijlagen"
            }
            guard !raw.isEmpty else { continue }

            var full = raw
            if let vak = stringValue(item, "Vak")?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !vak.isEmpty,
               !full.lowercased().hasPrefix(vak.lowercased()) {
                full = "\(vak): \(full)"
            }
            if !title.isEmpty, !description.isEmpty, description != title {
                let single = description
                    .replacingOccurrences(of: "\n", with: " · ")
                    .trimmingCharacters(in: .whitespaces)
                if !single.isEmpty { full += " — \(single)" }
            }
            result += TodoImport.withContext(
                [TodoImport.Draft(title: full, minutes: nil)],
                subject: nil,
                date: due,
                now: now,
                calendar: calendar
            )
        }
        return result
    }

    // MARK: - Netwerk

    private static let tokenURL = URL(string: "https://accounts.magister.net/connect/token")!

    private static func authorizeURL(flow: AuthFlow) -> URL? {
        var components = URLComponents(string: "https://accounts.magister.net/connect/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: "M6LOAPP"),
            URLQueryItem(name: "redirect_uri", value: "m6loapp://oauth2redirect/"),
            URLQueryItem(
                name: "scope",
                value: "openid profile offline_access magister.mobile magister.ecs"
            ),
            URLQueryItem(name: "response_type", value: "code id_token"),
            URLQueryItem(name: "state", value: flow.state),
            URLQueryItem(name: "nonce", value: flow.nonce),
            URLQueryItem(name: "code_challenge", value: flow.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        return components?.url
    }

    private static func requestToken(
        refreshToken: String?,
        code: String?,
        verifier: String?,
        completion: @escaping (Result<TokenResponse, MagisterError>) -> Void
    ) {
        let pairs: [(String, String)]
        if let code, let verifier {
            pairs = [
                ("code", code),
                ("redirect_uri", "m6loapp://oauth2redirect/"),
                ("client_id", "M6LOAPP"),
                ("grant_type", "authorization_code"),
                ("code_verifier", verifier)
            ]
        } else if let refreshToken {
            pairs = [
                ("refresh_token", refreshToken),
                ("client_id", "M6LOAPP"),
                ("grant_type", "refresh_token")
            ]
        } else {
            completion(.failure(.auth(L.t("Geen inloggegevens."))))
            return
        }

        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(formEncoded(pairs).utf8)

        send(request) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let (data, http)):
                guard http.statusCode == 200 else {
                    if http.statusCode == 400 || http.statusCode == 401 {
                        completion(.failure(.tokenRejected(
                            L.t("Magister-login is verlopen. Koppel opnieuw.")
                        )))
                    } else {
                        completion(.failure(.server(http.statusCode, "token")))
                    }
                    return
                }
                do {
                    let token = try JSONDecoder().decode(TokenResponse.self, from: data)
                    completion(.success(token))
                } catch {
                    completion(.failure(.parse(L.t("Antwoord van Magister niet te lezen."))))
                }
            }
        }
    }

    private static func discoverAPI(
        accessToken: String,
        completion: @escaping (Result<String, MagisterError>) -> Void
    ) {
        let url = URL(
            string: "https://magister.net/.well-known/host-meta.json?rel=magister-api"
        )!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        send(request) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let (data, http)):
                if http.statusCode == 401 {
                    completion(.failure(.tokenRejected(
                        L.t("Magister-login is verlopen. Koppel opnieuw.")
                    )))
                    return
                }
                guard http.statusCode == 200,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let links = value(json, "links") as? [[String: Any]],
                      let href = links.compactMap({ stringValue($0, "href") }).first
                else {
                    completion(.failure(.parse(L.t("Geen Magister-adres gevonden."))))
                    return
                }
                var endpoint = href
                while endpoint.hasSuffix("/") { endpoint.removeLast() }
                completion(.success(endpoint))
            }
        }
    }

    private static func fetchAccount(
        api: String,
        accessToken: String,
        completion: @escaping (Result<(id: Int, name: String?), MagisterError>) -> Void
    ) {
        guard let url = URL(string: "\(api)/account") else {
            completion(.failure(.parse(L.t("Geen Magister-adres gevonden."))))
            return
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        send(request) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let (data, http)):
                if http.statusCode == 401 {
                    completion(.failure(.tokenRejected(
                        L.t("Magister-login is verlopen. Koppel opnieuw.")
                    )))
                    return
                }
                guard http.statusCode == 200,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let person = value(json, "Persoon") as? [String: Any],
                      let id = intValue(person, "Id") ?? intValue(json, "PersonId")
                else {
                    completion(.failure(.parse(L.t("Geen leerling bij dit account gevonden."))))
                    return
                }
                let first = stringValue(person, "Roepnaam")
                    ?? stringValue(person, "Voornaam") ?? ""
                let last = stringValue(person, "Achternaam") ?? ""
                let combined = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
                let name = combined.isEmpty ? stringValue(person, "Naam") : combined
                completion(.success((id, name)))
            }
        }
    }

    private static func fetchItems(
        url: URL,
        accessToken: String,
        label: String,
        optional: Bool,
        completion: @escaping (Result<[[String: Any]], MagisterError>) -> Void
    ) {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        send(request) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let (data, http)):
                if http.statusCode == 401 {
                    completion(.failure(.tokenRejected(
                        L.t("Magister-login is verlopen. Koppel opnieuw.")
                    )))
                    return
                }
                if optional && http.statusCode != 200 {
                    completion(.success([]))
                    return
                }
                guard http.statusCode == 200 else {
                    completion(.failure(.server(http.statusCode, label)))
                    return
                }
                if let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    completion(.success(array))
                    return
                }
                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let items = (value(json, "Items") as? [[String: Any]])
                        ?? (value(json, "items") as? [[String: Any]])
                else {
                    completion(.failure(.parse(L.t("Antwoord van Magister niet te lezen."))))
                    return
                }
                completion(.success(items))
            }
        }
    }

    private static func send(
        _ request: URLRequest,
        completion: @escaping (Result<(Data, HTTPURLResponse), MagisterError>) -> Void
    ) {
        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                if error != nil {
                    completion(.failure(.network(L.t("Magister is niet bereikbaar."))))
                    return
                }
                guard let http = response as? HTTPURLResponse else {
                    completion(.failure(.network(L.t("Geen antwoord van Magister."))))
                    return
                }
                completion(.success((data ?? Data(), http)))
            }
        }.resume()
    }

    private static func apiURL(
        api: String,
        path: String,
        query: [String: String]
    ) -> URL? {
        guard var components = URLComponents(string: "\(api)/\(path)") else { return nil }
        components.queryItems = query
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.url
    }

    // MARK: - Hulpjes

    /// Magister schrijft datums als `2026-12-07T23:59:00.0000000` of met een
    /// `Z` erachter. Een `Z`-datum is een UTC-moment: die valt in Amsterdam
    /// soms op de volgende dag. Daarom vergelijken we in de eigen tijdzone.
    static func matchesDay(
        _ value: String?,
        day: String,
        calendar: Calendar
    ) -> Bool {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return true }
        return dayKey(forMagister: value, calendar: calendar) == day
    }

    /// De dag (in de eigen tijdzone) van een Magister-datum, met of zonder `Z`.
    private static func dayKey(forMagister value: String, calendar: Calendar) -> String {
        if let date = parseMagisterDate(value, calendar: calendar) {
            return dayKey(date, calendar: calendar)
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 10 ? String(trimmed.prefix(10)) : trimmed
    }

    private static func parseMagisterDate(_ value: String, calendar: Calendar) -> Date? {
        var text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let dot = text.firstIndex(of: "."), text.contains("T") {
            var end = text.index(after: dot)
            while end < text.endIndex, text[end].isNumber { end = text.index(after: end) }
            text.removeSubrange(dot..<end)
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: text) { return date }
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.calendar = calendar
        local.timeZone = calendar.timeZone
        local.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return local.date(from: text)
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func value(_ dict: [String: Any], _ key: String) -> Any? {
        if let direct = dict[key] { return direct }
        let lower = key.lowercased()
        return dict.first { $0.key.lowercased() == lower }?.value
    }

    private static func stringValue(_ dict: [String: Any], _ key: String) -> String? {
        guard let raw = value(dict, key) else { return nil }
        if let string = raw as? String { return string }
        if let number = raw as? NSNumber { return number.stringValue }
        return nil
    }

    private static func intValue(_ dict: [String: Any], _ key: String) -> Int? {
        guard let raw = value(dict, key) else { return nil }
        if let number = raw as? Int { return number }
        if let number = raw as? NSNumber { return number.intValue }
        if let string = raw as? String { return Int(string) }
        return nil
    }

    private static func boolValue(_ dict: [String: Any], _ key: String) -> Bool? {
        guard let raw = value(dict, key) else { return nil }
        if let bool = raw as? Bool { return bool }
        if let number = raw as? NSNumber { return number.boolValue }
        if let string = raw as? String {
            return ["true", "1", "ja"].contains(string.lowercased())
        }
        return nil
    }

    private static func formEncoded(_ pairs: [(String, String)]) -> String {
        pairs.map { "\(percentEncode($0.0))=\(percentEncode($0.1))" }.joined(separator: "&")
    }

    private static func percentEncode(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func randomString(_ count: Int) -> String {
        let characters = Array("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var generator = SystemRandomNumberGenerator()
        return String((0..<count).map { _ in characters.randomElement(using: &generator)! })
    }

    private static func randomHex(_ count: Int) -> String {
        let characters = Array("abcdef0123456789")
        var generator = SystemRandomNumberGenerator()
        return String((0..<count).map { _ in characters.randomElement(using: &generator)! })
    }

    static func pkceChallenge(_ verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    // MARK: - Bewaren (alleen refresh-token, 0600)

    private static func loadStore() -> Stored? {
        guard let data = try? Data(contentsOf: Paths.magisterFile),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              !stored.refreshToken.isEmpty
        else { return nil }
        return stored
    }

    private static func saveStore(_ stored: Stored) {
        Paths.ensure()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(stored) else { return }
        try? data.write(to: Paths.magisterFile, options: .atomic)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: Paths.magisterFile.path
        )
    }
}

extension MagisterService: NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if let url = navigationAction.request.url,
           url.scheme?.lowercased() == "m6loapp" {
            decisionHandler(.cancel)
            completeLogin(with: url)
            return
        }
        decisionHandler(.allow)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === loginWindow
        else { return }
        // Gebruiker heeft het venster gesloten zonder in te loggen.
        if authFlow != nil {
            authFlow = nil
            loginWindow = nil
            webView = nil
            pendingManual = false
            if state == .loggingIn { setState(.loggedOut) }
        }
    }
}
