import Foundation

public enum Alert: Equatable, Sendable {
    case low(Int)
    case critical(Int)
    case full
    case hot(Double)
    case unreachable(minutes: Int)
    case reachable

    public var title: String {
        switch self {
        case .low(let l): "Phone battery low: \(l)%"
        case .critical(let l): "Phone battery critical: \(l)%"
        case .full: "Phone fully charged"
        case .hot(let t): String(format: "Phone battery hot: %.1f°C", t)
        case .unreachable(let m): "Phone unreachable for \(m) min"
        case .reachable: "Phone reachable again"
        }
    }

    public var body: String {
        switch self {
        case .low: "Plug it in soon."
        case .critical: "Plug it in now."
        case .full: "Unplug to spare the battery."
        case .hot: "Unplug or let it cool down."
        case .unreachable: "Check Wi-Fi, or plug in USB and run `adb tcpip 5555`."
        case .reachable: "Battery monitoring resumed."
        }
    }
}

/// Decides which alerts to fire. Each alert fires once when its threshold is
/// crossed and re-arms only after the value recovers past a hysteresis margin.
public struct AlertPolicy: Sendable {
    public var lowAt = 20
    public var criticalAt = 10
    public var fullAt = 100
    public var hotAt = 45.0
    public var unreachableAfter: TimeInterval = 15 * 60
    public var levelMargin = 5
    public var tempMargin = 3.0

    public static let normalInterval: TimeInterval = 300
    public static let fastInterval: TimeInterval = 60
    public static let failingInterval: TimeInterval = 120

    private var lowFired = false
    private var criticalFired = false
    private var fullFired = false
    private var hotFired = false
    private var unreachableFired = false
    private var failingSince: Date?
    private var lastFailureAt: Date?

    public init() {}

    public mutating func observe(_ r: BatteryReading, at now: Date = Date()) -> [Alert] {
        var out: [Alert] = []
        failingSince = nil
        lastFailureAt = nil
        if unreachableFired { unreachableFired = false; out.append(.reachable) }

        // Re-arm first, then fire.
        if r.level >= lowAt + levelMargin { lowFired = false }
        if r.level >= criticalAt + levelMargin { criticalFired = false }
        if !r.charging || r.level < fullAt - levelMargin { fullFired = false }
        if let t = r.tempC, t <= hotAt - tempMargin { hotFired = false }

        if !r.charging && r.level <= criticalAt && !criticalFired {
            criticalFired = true
            lowFired = true          // critical supersedes low
            out.append(.critical(r.level))
        } else if !r.charging && r.level <= lowAt && !lowFired {
            lowFired = true
            out.append(.low(r.level))
        }
        if r.charging && r.level >= fullAt && !fullFired {
            fullFired = true
            out.append(.full)
        }
        if let t = r.tempC, t >= hotAt, !hotFired {
            hotFired = true
            out.append(.hot(t))
        }
        return out
    }

    public mutating func observeFailure(at now: Date = Date()) -> [Alert] {
        // A long gap between failures means we weren't watching (Mac asleep):
        // restart the outage clock instead of counting the gap as downtime.
        if let prev = lastFailureAt, now.timeIntervalSince(prev) > 3 * Self.failingInterval {
            failingSince = nil
        }
        lastFailureAt = now
        let since = failingSince ?? now
        failingSince = since
        let elapsed = now.timeIntervalSince(since)
        guard elapsed >= unreachableAfter, !unreachableFired else { return [] }
        unreachableFired = true
        return [.unreachable(minutes: Int(elapsed / 60))]
    }

    /// Poll faster only when something is about to need attention.
    public func nextPollInterval(after r: BatteryReading?) -> TimeInterval {
        guard let r else { return Self.failingInterval }
        if !r.charging && r.level <= lowAt { return Self.fastInterval }
        if r.charging && r.level >= fullAt - levelMargin { return Self.fastInterval }
        if let t = r.tempC, t >= hotAt - tempMargin { return Self.fastInterval }
        return Self.normalInterval
    }
}
