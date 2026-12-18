import AppKit
import Foundation

/// App-gebruik op basis van RSS uit `ps`, zodat de check-up kan zeggen welke
/// apps geheugen vreten.
struct AppUsage {
    let name: String
    let pid: pid_t
    let rssMB: Int
    let bundleID: String?
    let isRegular: Bool
}

enum ProcessMemory {
    static func heaviestApps(minMB: Int, limit: Int) -> [AppUsage] {
        let result = Shell.run("/bin/ps", ["-axo", "pid=,rss=,comm="])
        guard result.status == 0 else { return [] }

        let running = Dictionary(
            uniqueKeysWithValues: NSWorkspace.shared.runningApplications.compactMap { app in
                app.bundleIdentifier.map { ($0, app) }
            }
        )
        let ownPID = ProcessInfo.processInfo.processIdentifier

        var usages: [AppUsage] = []
        for line in result.output.split(separator: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 3,
                  let pid = pid_t(parts[0]),
                  let rssKB = Int(parts[1]),
                  pid != ownPID
            else { continue }

            let command = parts.dropFirst(2).joined(separator: " ")
            // Alleen echte apps (.app-bundles), geen daemons.
            guard let appRange = command.range(of: ".app/") else { continue }
            let path = String(command[command.startIndex..<appRange.lowerBound]) + ".app"
            let name = (path as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")

            let bundleID = running.first { $0.value.processIdentifier == pid }?.key
            let isRegular = running[bundleID ?? ""]?.activationPolicy == .regular
            let rssMB = rssKB / 1024
            guard rssMB >= minMB else { continue }
            usages.append(AppUsage(name: name, pid: pid, rssMB: rssMB, bundleID: bundleID, isRegular: isRegular))
        }

        // Per app optellen (Chrome heeft veel processen).
        var totals: [String: (mb: Int, pid: pid_t, bundleID: String?, regular: Bool)] = [:]
        for usage in usages {
            let key = usage.bundleID ?? usage.name
            var entry = totals[key] ?? (0, usage.pid, usage.bundleID, usage.isRegular)
            entry.mb += usage.rssMB
            if usage.rssMB > (totals[key]?.mb ?? 0) { entry.pid = usage.pid }
            entry.regular = entry.regular || usage.isRegular
            totals[key] = entry
        }

        return totals
            .map { key, value in
                AppUsage(
                    name: running[key]?.localizedName ?? key.components(separatedBy: ".").last ?? key,
                    pid: value.pid,
                    rssMB: value.mb,
                    bundleID: value.bundleID,
                    isRegular: value.regular
                )
            }
            .sorted { $0.rssMB > $1.rssMB }
            .prefix(limit)
            .map { $0 }
    }
}
