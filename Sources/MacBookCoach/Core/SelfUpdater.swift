import AppKit

/// Werkt de app bij vanuit de bronmap: bouwt opnieuw, vervangt de bundel en
/// start de app weer. De app sluit zichzelf af; een los script doet de rest,
/// zodat het vervangen niet misgaat terwijl de app nog draait.
enum SelfUpdater {
    /// Het script dat na het afsluiten van de app de bundel vervangt.
    static func script() -> String {
        """
        #!/bin/bash
        # Geschreven door MacBook Coach. Bouwt opnieuw en vervangt de app.
        set -uo pipefail
        SRC="$1"; APP="$2"; LOG="$3"
        exec >>"$LOG" 2>&1
        echo "--- $(date) ---"

        cd "$SRC" || { echo "bronmap ontbreekt"; exit 1; }

        SWIFT="$(command -v swift || true)"
        [ -n "$SWIFT" ] || SWIFT=/usr/bin/swift
        [ -x "$SWIFT" ] || { echo "swift ontbreekt"; exit 1; }

        "$SWIFT" build -c release || { echo "bouwen mislukt"; exit 2; }
        BIN="$("$SWIFT" build -c release --show-bin-path)/MacBookCoach"
        [ -x "$BIN" ] || { echo "binair bestand ontbreekt"; exit 3; }

        # Wachten tot de oude app echt weg is.
        for _ in $(seq 1 60); do
            pgrep -x MacBookCoach >/dev/null || break
            sleep 0.25
        done
        if pgrep -x MacBookCoach >/dev/null; then echo "app draait nog"; exit 4; fi

        NEW="${APP}.new"
        OLD="${APP}.old"
        rm -rf "$NEW" "$OLD"
        mkdir -p "$NEW/Contents/MacOS" "$NEW/Contents/Resources"
        cp "$BIN" "$NEW/Contents/MacOS/MacBookCoach"
        cp "$SRC/Resources/Info.plist" "$NEW/Contents/Info.plist"
        if [ -d "$SRC/Resources/Sprites" ]; then
            cp -R "$SRC/Resources/Sprites" "$NEW/Contents/Resources/Sprites"
        fi
        printf 'APPL????' > "$NEW/Contents/PkgInfo"
        /usr/bin/codesign --force --sign - --timestamp=none "$NEW" >/dev/null 2>&1

        if ! mv "$APP" "$OLD"; then
            echo "kon de oude app niet verplaatsen"
            rm -rf "$NEW"
            exit 5
        fi
        if ! mv "$NEW" "$APP"; then
            echo "kon de nieuwe app niet plaatsen"
            mv "$OLD" "$APP"
            exit 6
        fi
        rm -rf "$OLD"

        echo "bijgewerkt"
        open "$APP"
        """
    }

    enum Failure: Error {
        case noSource
        case notInstalled
        case launchFailed(String)
    }

    /// Start het bijwerken. Geeft een melding terug voor de coach.
    static func start(engine: CoachEngine) -> Result<String, Failure> {
        let status = UpdateService.status(refresh: true)
        guard let source = status.sourcePath else { return .failure(.noSource) }

        let bundle = Bundle.main.bundleURL
        guard bundle.pathExtension == "app" else { return .failure(.notInstalled) }

        let folder = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let scriptURL = folder.appendingPathComponent("macbook-coach-update.sh")
        let logURL = folder.appendingPathComponent("macbook-coach-update.log")

        do {
            try script().write(to: scriptURL, atomically: true, encoding: .utf8)
        } catch {
            return .failure(.launchFailed(error.localizedDescription))
        }
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let command = "nohup /bin/bash \(quote(scriptURL.path)) \(quote(source)) \(quote(bundle.path)) \(quote(logURL.path))"
            + " >/dev/null 2>&1 &"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", command]
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return .failure(.launchFailed(error.localizedDescription))
        }

        engine.persistNow()

        // Even laten zien wat er gebeurt, dan afsluiten zodat het script kan bouwen.
        CoachAlert.show(
            title: L.t("BIJWERKEN"),
            message: L.t("Ik bouw de nieuwe versie en kom terug."),
            state: .focus,
            sound: .soft
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            NSApp.terminate(nil)
        }

        return .success(L.t("Bijwerken gestart. De coach herstart zo."))
    }

    private static func quote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
