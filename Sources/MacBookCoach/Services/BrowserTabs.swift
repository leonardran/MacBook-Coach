import AppKit
import Foundation

/// Telt en sluit openstaande browsertabbladen via AppleScript. Vereist
/// toestemming onder Systeeminstellingen > Privacy en beveiliging > Automatisering.
/// Firefox heeft geen AppleScript-woordenboek en kan dus niet meedoen.
enum BrowserTabs {
    struct Result {
        var count: Int = 0
        var browsers: [String] = []
        var denied = false
    }

    struct ClosedResult {
        var closed: Int = 0
        var browsers: [String] = []
        var denied = false
    }

    private static let scripts: [(app: String, source: String)] = [
        ("Safari", """
        tell application "Safari"
            set n to 0
            repeat with w in windows
                set n to n + (count of tabs of w)
            end repeat
            return n
        end tell
        """),
        ("Google Chrome", """
        tell application "Google Chrome"
            set n to 0
            repeat with w in windows
                set n to n + (count of tabs of w)
            end repeat
            return n
        end tell
        """),
        ("Microsoft Edge", """
        tell application "Microsoft Edge"
            set n to 0
            repeat with w in windows
                set n to n + (count of tabs of w)
            end repeat
            return n
        end tell
        """),
        ("Brave Browser", """
        tell application "Brave Browser"
            set n to 0
            repeat with w in windows
                set n to n + (count of tabs of w)
            end repeat
            return n
        end tell
        """)
    ]

    static func count() -> Result {
        var result = Result()
        let runningApps = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.localizedName)
        )

        for entry in scripts where runningApps.contains(entry.app) {
            guard let script = NSAppleScript(source: entry.source) else { continue }
            var error: NSDictionary?
            let output = script.executeAndReturnError(&error)
            if let error {
                let code = (error[NSAppleScript.errorNumber] as? Int) ?? 0
                if code == -1743 || code == -600 || code == -1728 { result.denied = true }
                continue
            }
            result.count += Int(output.int32Value)
            result.browsers.append(entry.app)
        }
        return result
    }

    /// Sluit tabbladen van open browsers die op een tegengehouden website staan.
    static func closeBlocked(domains: [String]) -> ClosedResult {
        var result = ClosedResult()
        let blocked = BlockRules.clean(domains)
        guard !blocked.isEmpty else { return result }

        let runningApps = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.localizedName)
        )

        for entry in scripts where runningApps.contains(entry.app) {
            guard let source = closeScript(app: entry.app, domains: blocked),
                  let script = NSAppleScript(source: source)
            else { continue }
            var error: NSDictionary?
            let output = script.executeAndReturnError(&error)
            if let error {
                let code = (error[NSAppleScript.errorNumber] as? Int) ?? 0
                if code == -1743 || code == -600 || code == -1728 { result.denied = true }
                continue
            }
            let closed = Int(output.int32Value)
            if closed > 0 {
                result.closed += closed
                result.browsers.append(entry.app)
            }
        }
        return result
    }

    /// Het AppleScript dat de tabbladen van deze browser dichtklapt. Geeft `nil`
    /// voor een browser zonder woordenboek en voor een lege lijst.
    static func closeScript(app: String, domains: [String]) -> String? {
        guard scripts.contains(where: { $0.app == app }) else { return nil }
        let blocked = BlockRules.clean(domains)
        guard !blocked.isEmpty else { return nil }

        let list = blocked.map { "\"\($0)\"" }.joined(separator: ", ")
        // Van achter naar voren, zodat het sluiten de nummers niet opschuift.
        // Een venster dat zijn laatste tabblad kwijtraakt sluit mee (en dan
        // lijkt het of de browser zelf dichtgaat en dus tegengehouden wordt);
        // daarom wordt het laatste tabblad leeg gemaakt in plaats van dicht.
        return """
        tell application "\(app)"
            set blok to {\(list)}
            set dicht to 0
            repeat with wi from (count of windows) to 1 by -1
                set w to window wi
                try
                    set aantal to count of tabs of w
                    repeat with i from aantal to 1 by -1
                        set adres to URL of tab i of w
                        repeat with d in blok
                            if adres contains d then
                                if aantal > 1 then
                                    close tab i of w
                                    set aantal to aantal - 1
                                else
                                    set URL of tab i of w to "about:blank"
                                end if
                                set dicht to dicht + 1
                                exit repeat
                            end if
                        end repeat
                    end repeat
                end try
            end repeat
            return dicht
        end tell
        """
    }
}
