import AppKit
import ApplicationServices
import Foundation

/// De WhatsApp-kant van een gepland appje: het nummer opschonen, de link maken,
/// het bericht openen in de WhatsApp-app (of anders de webversie) en daarna zelf
/// op Enter drukken, zodat je het niet alleen in concepten laat staan.
enum WhatsApp {
    /// Welke weg het appje ging, voor de coach-zin.
    enum Route: String {
        /// Het was gewoon een telefoonnummer.
        case number = "nummer"
        /// Het nummer kwam uit Contacten.
        case contact = "contact"
        /// Geen nummer gevonden: je kiest zelf de chat in WhatsApp.
        case pick = "kies"
    }

    struct SendResult {
        let route: Route
        /// `true` = de coach heeft zelf op Enter gedrukt in WhatsApp.
        let autoSent: Bool
        /// Korte uitleg als hij het niet zelf verstuurd heeft.
        let hint: String?
    }

    private static let bundleID = "net.whatsapp.WhatsApp"

    /// Het AppleScript dat wacht tot WhatsApp en de chat er staan en dan op
    /// Enter drukt (alleen als WhatsApp echt op de voorgrond staat).
    static let autoSendSource = """
    tell application "System Events"
        set target to missing value
        repeat 40 times
            try
                set target to first application process whose bundle identifier is "net.whatsapp.WhatsApp"
                exit repeat
            on error
                delay 0.25
            end try
        end repeat
        if target is missing value then error "WhatsApp niet gevonden."
        set frontmost of target to true
        delay 1
        set ready to false
        repeat 30 times
            if frontmost of target then
                set ready to true
                exit repeat
            end if
            delay 0.1
        end repeat
        if not ready then error "WhatsApp is niet op de voorgrond."
        delay 1
        key code 36
    end tell
    """

    /// AppleScript voor een getypte naam die niet in Contacten staat: typ de
    /// naam in de kiezer van WhatsApp, open de eerste chat en verstuur. Alleen
    /// als het zoekveld leeg en actief is (anders geen tekst in een chat typen).
    static func pickSource(name: String) -> String {
        let escaped = appleScriptString(name)
        return """
        tell application "System Events"
            set target to missing value
            repeat 40 times
                try
                    set target to first application process whose bundle identifier is "net.whatsapp.WhatsApp"
                    exit repeat
                on error
                    delay 0.25
                end try
            end repeat
            if target is missing value then error "WhatsApp niet gevonden."
            set frontmost of target to true
            delay 1
            set ready to false
            repeat 30 times
                if frontmost of target then
                    set ready to true
                    exit repeat
                end if
                delay 0.1
            end repeat
            if not ready then error "WhatsApp is niet op de voorgrond."
            delay 1.2
            tell target
                set focusedElement to value of attribute "AXFocusedUIElement"
                set roleName to ""
                try
                    set roleName to role of focusedElement
                end try
                if roleName does not contain "TextField" and roleName does not contain "SearchField" then error "Geen zoekveld."
                set fieldValue to ""
                try
                    set fieldValue to value of focusedElement
                end try
                if fieldValue is not missing value and fieldValue is not "" then error "Zoekveld is niet leeg."
            end tell
            keystroke "\(escaped)"
            delay 1
            key code 36
            delay 1.6
            tell target
                set composerValue to ""
                try
                    set composerValue to value of attribute "AXFocusedUIElement"
                end try
                if composerValue is missing value or composerValue is "" then error "Chat niet geopend."
                if composerValue is "\(escaped)" then error "Chat niet geopend."
            end tell
            key code 36
        end tell
        """
    }

    private static func appleScriptString(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    /// "06 1234 5678" → "+31612345678". Een nummer heeft minstens 9 cijfers;
    /// anders is het een naam en geeft dit `nil`.
    static func phone(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = trimmed.filter(\.isNumber)
        guard digits.count >= 9 else { return nil }
        if trimmed.hasPrefix("+") { return "+" + digits }
        if digits.hasPrefix("00") { return "+" + digits.dropFirst(2) }
        if digits.hasPrefix("0") { return "+31" + digits.dropFirst() }
        if digits.hasPrefix("31") { return "+" + digits }
        return "+" + digits
    }

    /// Percent-codering voor een query: spaties, &, ?, #, + en % zelf niet.
    static func escaped(_ text: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#%")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }

    /// Het adres om WhatsApp met voorgetypte tekst te openen:
    /// `whatsapp://send?phone=…&text=…` of de webversie `https://wa.me/…`.
    static func link(phone: String?, text: String, web: Bool = false) -> URL? {
        let digits = phone?.filter(\.isNumber) ?? ""
        if web {
            return URL(string: "https://wa.me/\(digits)?text=\(escaped(text))")
        }
        var parts: [String] = []
        if !digits.isEmpty { parts.append("phone=" + digits) }
        parts.append("text=" + escaped(text))
        return URL(string: "whatsapp://send?" + parts.joined(separator: "&"))
    }

    /// Opent WhatsApp met de tekst voor deze ontvanger en verstuurt hem daarna
    /// zelf (op Enter). Een telefoonnummer gaat direct; bij een naam zoekt de
    /// coach het nummer op in Contacten. Lukt zelf versturen niet (geen
    /// Toegankelijkheid, of de webversie), dan staat de tekst klaar om te
    /// versturen en vertelt `hint` waarom.
    static func send(
        to recipient: String,
        text: String,
        completion: @escaping (SendResult) -> Void
    ) {
        if let phone = phone(recipient) {
            open(phone: phone, text: text, recipient: recipient) { autoSent, hint in
                completion(SendResult(route: .number, autoSent: autoSent, hint: hint))
            }
            return
        }
        ContactsLookup.phone(named: recipient) { raw in
            DispatchQueue.main.async {
                if let raw, let found = phone(raw) {
                    open(phone: found, text: text, recipient: recipient) { autoSent, hint in
                        completion(SendResult(route: .contact, autoSent: autoSent, hint: hint))
                    }
                } else {
                    open(phone: nil, text: text, recipient: recipient) { autoSent, hint in
                        completion(
                            SendResult(
                                route: .pick,
                                autoSent: autoSent,
                                hint: hint ?? L.t("Kies de chat; de tekst staat klaar.")
                            )
                        )
                    }
                }
            }
        }
    }

    private static func open(
        phone: String?,
        text: String,
        recipient: String,
        completion: @escaping (Bool, String?) -> Void
    ) {
        let hasApp = NSWorkspace.shared
            .urlForApplication(withBundleIdentifier: bundleID) != nil
        let url = link(phone: phone, text: text, web: !hasApp)
            ?? link(phone: nil, text: text, web: true)
        guard let url, NSWorkspace.shared.open(url) else {
            completion(false, L.t("Open WhatsApp en druk op Enter."))
            return
        }
        guard hasApp, phone != nil else {
            if hasApp {
                // Een getypte naam die niet in Contacten staat: zoek hem in
                // de WhatsApp-lijst en verstuur.
                let name = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty, WhatsApp.phone(name) == nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        autoPick(name: name, completion: completion)
                    }
                    return
                }
                completion(false, L.t("Kies de chat; de tekst staat klaar."))
            } else if phone == nil {
                completion(false, L.t("Kies de chat en druk op verzenden."))
            } else {
                completion(false, L.t("Druk op verzenden in WhatsApp Web."))
            }
            return
        }
        // Even tijd om te openen en de chat te laden; daarna op Enter.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            autoSend(completion: completion)
        }
    }

    private static func autoSend(completion: @escaping (Bool, String?) -> Void) {
        run(scriptSource: autoSendSource, completion: completion)
    }

    private static func autoPick(name: String, completion: @escaping (Bool, String?) -> Void) {
        run(scriptSource: pickSource(name: name), completion: completion)
    }

    private static func run(
        scriptSource: String,
        completion: @escaping (Bool, String?) -> Void
    ) {
        guard AXIsProcessTrusted() else {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            completion(false, L.t("Sta Toegankelijkheid toe; dan verstuurt hij zelf."))
            return
        }
        guard let script = NSAppleScript(source: scriptSource) else {
            completion(false, L.t("Druk op Enter in WhatsApp."))
            return
        }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        if let error {
            let message = (error[NSAppleScript.errorMessage] as? String)?.lowercased() ?? ""
            if message.contains("zoekveld") || message.contains("niet leeg")
                || message.contains("chat niet geopend") {
                completion(false, L.t("Kies de chat; de tekst staat klaar."))
            } else if message.contains("assistive") || message.contains("not allowed")
                || message.contains("toegang") {
                completion(false, L.t("Sta Toegankelijkheid en Automatisering toe."))
            } else {
                completion(false, L.t("Druk op Enter in WhatsApp."))
            }
            return
        }
        completion(true, nil)
    }
}
