import Foundation
import IOKit.ps

struct BatteryStatus {
    let percent: Int
    let charging: Bool
    let onAC: Bool
    let minutesRemaining: Int?
}

enum BatteryReader {
    static func read() -> BatteryStatus? {
        if let status = readFromIOKit() { return status }
        return readFromPMSet()
    }

    private static func readFromIOKit() -> BatteryStatus? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?
                .takeUnretainedValue() as? [String: Any]
            else { continue }

            guard let capacity = description[kIOPSCurrentCapacityKey] as? Int,
                  let maxCapacity = description[kIOPSMaxCapacityKey] as? Int,
                  maxCapacity > 0
            else { continue }

            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            let powerState = description[kIOPSPowerSourceStateKey] as? String
            let onAC = powerState == (kIOPSACPowerValue as String)
            let minutes = description[kIOPSTimeToEmptyKey] as? Int

            return BatteryStatus(
                percent: Int((Double(capacity) / Double(maxCapacity) * 100).rounded()),
                charging: charging,
                onAC: onAC,
                minutesRemaining: (minutes ?? 0) > 0 ? minutes : nil
            )
        }
        return nil
    }

    /// Fallback voor als IOKit niets teruggeeft: `pmset -g batt`.
    private static func readFromPMSet() -> BatteryStatus? {
        let result = Shell.run("/usr/bin/pmset", ["-g", "batt"])
        guard result.status == 0 else { return nil }

        let output = result.output
        guard let percentRange = output.range(of: #"(\d+)%"#, options: .regularExpression),
              let percent = Int(output[percentRange].dropLast())
        else { return nil }

        let onAC = output.contains("AC Power")
        let charging = output.contains("charging") || output.contains("finishing charge")
        return BatteryStatus(percent: percent, charging: charging, onAC: onAC, minutesRemaining: nil)
    }
}
