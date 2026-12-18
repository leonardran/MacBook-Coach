import Foundation

/// Niet Storen aanzetten. macOS geeft hier geen publieke API voor, dus:
/// 1. een eigen Shortcut als de gebruiker er een heeft ingesteld (betrouwbaar), anders
/// 2. de klassieke defaults-methode (werkt op oudere versies; op nieuwere
///    macOS-versies doet die soms niets — vandaar de aparte `legacy`-melding).
enum DoNotDisturb {
    enum Outcome {
        case on
        case legacy
        case failed(String)
        case unsupported
    }

    static func enable(shortcutName: String) -> Outcome {
        if !shortcutName.isEmpty {
            let result = Shell.run("/usr/bin/shortcuts", ["run", shortcutName])
            if result.status == 0 { return .on }
            let reason = result.output.isEmpty ? L.f("shortcut '%@' mislukte", shortcutName) : result.output
            return .failed(reason)
        }

        let write = Shell.run("/usr/bin/defaults", [
            "-currentHost", "write", "com.apple.notificationcenterui", "doNotDisturb", "-bool", "true"
        ])
        Shell.run("/usr/bin/killall", ["NotificationCenter"])
        return write.status == 0 ? .legacy : .unsupported
    }

    static func disable(shortcutName: String) -> Outcome {
        if !shortcutName.isEmpty {
            let off = shortcutName.replacingOccurrences(of: "aan", with: "uit")
            let result = Shell.run("/usr/bin/shortcuts", ["run", off])
            if result.status == 0 { return .on }
        }
        let write = Shell.run("/usr/bin/defaults", [
            "-currentHost", "write", "com.apple.notificationcenterui", "doNotDisturb", "-bool", "false"
        ])
        Shell.run("/usr/bin/killall", ["NotificationCenter"])
        return write.status == 0 ? .legacy : .unsupported
    }
}
