import Foundation

/// One battery sample from the phone.
public struct BatteryReading: Equatable, Sendable {
    public var level: Int          // 0...100
    public var charging: Bool      // plugged in and charging (or full while plugged)
    public var tempC: Double?      // battery temperature, if reported

    public init(level: Int, charging: Bool, tempC: Double? = nil) {
        self.level = level
        self.charging = charging
        self.tempC = tempC
    }

    /// Short human summary, e.g. "87% charging 34.5C".
    public var summary: String {
        var s = "\(level)% \(charging ? "charging" : "discharging")"
        if let t = tempC { s += String(format: " %.1fC", t) }
        return s
    }
}

public enum BatteryParser {
    /// The shell snippet run on the phone. Prints three sysfs lines, or the
    /// marker `DUMPSYS` followed by `dumpsys battery` output if sysfs is unreadable.
    public static let phoneCommand =
        "d=/sys/class/power_supply/battery; " +
        "if [ -r $d/capacity ]; then cat $d/capacity $d/status $d/temp 2>/dev/null; " +
        "else echo DUMPSYS; dumpsys battery; fi"

    /// Parse whatever `phoneCommand` printed.
    public static func parse(_ output: String) -> BatteryReading? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("DUMPSYS") { return parse(dumpsys: trimmed) }
        return parse(sysfs: trimmed)
    }

    /// Lines: capacity, status, temp (tenths of °C). Temp line optional.
    public static func parse(sysfs: String) -> BatteryReading? {
        let lines = sysfs.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.count >= 2, let level = Int(lines[0]), (0...100).contains(level) else { return nil }
        let status = lines[1].lowercased()
        let charging = status == "charging" || status == "full"
        let temp = lines.count >= 3 ? Double(lines[2]).map { $0 / 10 } : nil
        return BatteryReading(level: level, charging: charging, tempC: temp)
    }

    /// `dumpsys battery` output. Charging = any power source; status 2 = charging, 5 = full.
    public static func parse(dumpsys: String) -> BatteryReading? {
        var fields: [String: String] = [:]
        for line in dumpsys.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces)
            if fields[key] == nil { fields[key] = parts[1].trimmingCharacters(in: .whitespaces) }
        }
        guard let level = fields["level"].flatMap(Int.init), (0...100).contains(level) else { return nil }
        let powered = ["AC powered", "USB powered", "Wireless powered"].contains { fields[$0] == "true" }
        let status = fields["status"].flatMap(Int.init)
        let charging = powered || status == 2 || status == 5
        let temp = fields["temperature"].flatMap(Double.init).map { $0 / 10 }
        return BatteryReading(level: level, charging: charging, tempC: temp)
    }
}
