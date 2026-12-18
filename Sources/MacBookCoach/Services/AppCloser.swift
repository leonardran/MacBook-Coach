import AppKit
import Darwin

/// Sluit een tegengehouden app zelf af in plaats van het aan de app over te
/// laten. `terminate()` is maar een verzoek: browsers zoals Edge en Chrome
/// negeren het tijdens het opstarten of blijven op de achtergrond hangen.
/// Daarom krijgt de app even de tijd om netjes te sluiten en beslist de coach
/// daarna zelf: `forceTerminate`.
enum AppCloser {
    /// Hoe lang een app krijgt om netjes af te sluiten voordat hij hard dichtgaat.
    static let grace: TimeInterval = 1.5
    /// Hoe lang na het forceren nog gekeken wordt of hij echt weg is.
    static let verify: TimeInterval = 1.0
    /// Hoe vaak gekeken wordt of hij al weg is.
    private static let poll: TimeInterval = 0.15

    /// Draait dit proces nog? De kernel antwoordt (`kill(pid, 0)`), niet de app
    /// zelf, dus dit klopt ook terwijl hij nog opstart of juist afsluit.
    static func stillRunning(pid: pid_t) -> Bool {
        guard pid > 0 else { return false }
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }

    /// Vraagt de app om dicht te gaan en zorgt dat hij ook echt dichtgaat.
    /// `finished` krijgt of de app weg is en draait op de hoofdwachtrij.
    static func close(
        _ app: NSRunningApplication,
        grace: TimeInterval = AppCloser.grace,
        finished: ((Bool) -> Void)? = nil
    ) {
        let pid = app.processIdentifier
        guard pid > 0, !app.isTerminated, stillRunning(pid: pid) else {
            finished?(true)
            return
        }

        if !app.terminate() {
            // De app weigert zelfs het verzoek; dan beslist de coach.
            force(pid: pid, finished: finished)
            return
        }
        waitForExit(pid: pid, deadline: Date().addingTimeInterval(grace), finished: finished)
    }

    private static func waitForExit(
        pid: pid_t,
        deadline: Date,
        finished: ((Bool) -> Void)?
    ) {
        if !stillRunning(pid: pid) {
            finished?(true)
            return
        }
        if Date() >= deadline {
            force(pid: pid, finished: finished)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + poll) {
            waitForExit(pid: pid, deadline: deadline, finished: finished)
        }
    }

    /// De app beslist niet meer zelf: de coach sluit hem hard af.
    private static func force(pid: pid_t, finished: ((Bool) -> Void)?) {
        if let current = NSRunningApplication(processIdentifier: pid) {
            _ = current.forceTerminate()
        } else {
            _ = kill(pid, SIGKILL)
        }
        confirmExit(pid: pid, deadline: Date().addingTimeInterval(verify), finished: finished)
    }

    private static func confirmExit(
        pid: pid_t,
        deadline: Date,
        finished: ((Bool) -> Void)?
    ) {
        if !stillRunning(pid: pid) {
            finished?(true)
            return
        }
        if Date() >= deadline {
            finished?(false)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + poll) {
            confirmExit(pid: pid, deadline: deadline, finished: finished)
        }
    }
}
