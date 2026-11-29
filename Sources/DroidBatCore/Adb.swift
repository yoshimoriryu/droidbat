import Foundation

public enum AdbError: Error, CustomStringConvertible {
    case adbNotFound
    case noDevice(String)
    case timedOut(String)
    case badOutput(String)

    public var description: String {
        switch self {
        case .adbNotFound: "adb not found (set DROIDBAT_ADB)"
        case .noDevice(let ip): "phone not connected (USB or \(ip))"
        case .timedOut(let what): "adb timed out: \(what)"
        case .badOutput(let s): "unreadable battery output: \(s.prefix(80))"
        }
    }
}

/// Talks to the phone through the adb CLI. Blocking; call off the main thread.
public struct Adb: Sendable {
    public let adbPath: String
    public let wifiTarget: String?   // "ip:5555", from DROIDBAT_IP or ~/.config/droidbat/ip
    public var timeout: TimeInterval = 12   // whole readBattery() call

    public init(adbPath: String, wifiTarget: String?) {
        self.adbPath = adbPath
        self.wifiTarget = wifiTarget
    }

    /// Locate adb and the saved Wi-Fi IP. GUI apps get a minimal PATH, so check known spots.
    public static func fromEnvironment(_ env: [String: String] = ProcessInfo.processInfo.environment) -> Adb? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var candidates = [env["DROIDBAT_ADB"]].compactMap { $0 }
        if let sdk = env["ANDROID_HOME"] { candidates.append("\(sdk)/platform-tools/adb") }
        candidates += [
            "\(home)/platform-tools/adb",
            "\(home)/Library/Android/sdk/platform-tools/adb",
            "/opt/homebrew/bin/adb",
            "/usr/local/bin/adb",
        ]
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return nil
        }
        // Own config first; the `torch` script's file is a fallback for the author's setup.
        let ipFiles = ["\(home)/.config/droidbat/ip", "\(home)/.config/torch/ip"]
        let ip = env["DROIDBAT_IP"]
            ?? ipFiles.lazy.compactMap { try? String(contentsOfFile: $0, encoding: .utf8) }.first
        let trimmed = ip?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let target = trimmed.isEmpty ? nil : (trimmed.contains(":") ? trimmed : "\(trimmed):5555")
        return Adb(adbPath: path, wifiTarget: target)
    }

    /// One battery sample. Reconnects over Wi-Fi if no device is attached.
    /// The whole call is bounded by `timeout`.
    public func readBattery() throws -> BatteryReading {
        let deadline = Date().addingTimeInterval(timeout)
        try run(["start-server"], deadline: deadline)
        let serial = try pickDevice(deadline: deadline)
        let out = try run(["-s", serial, "shell", BatteryParser.phoneCommand], deadline: deadline)
        guard let r = BatteryParser.parse(out) else { throw AdbError.badOutput(out) }
        return r
    }

    func pickDevice(deadline: Date) throws -> String {
        if let s = Self.choose(from: try run(["devices"], deadline: deadline), wifiTarget: wifiTarget) { return s }
        guard let target = wifiTarget else { throw AdbError.noDevice("no saved IP") }
        // Cap connect so a dead IP still leaves time to report cleanly.
        _ = try? run(["connect", target], deadline: min(deadline, Date().addingTimeInterval(5)))
        if let s = Self.choose(from: try run(["devices"], deadline: deadline), wifiTarget: wifiTarget) { return s }
        throw AdbError.noDevice(target)
    }

    /// Prefer a USB device, else the saved Wi-Fi target. Ignore emulators and other network devices.
    public static func choose(from devicesOutput: String, wifiTarget: String?) -> String? {
        let ready = devicesOutput.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let cols = line.split(whereSeparator: { $0 == "\t" || $0 == " " })
            return cols.count >= 2 && cols[1] == "device" ? String(cols[0]) : nil
        }
        let isUsb = { (s: String) in !s.contains(":") && !s.hasPrefix("emulator-") && !s.contains("._adb") }
        if let usb = ready.first(where: isUsb) { return usb }
        if let t = wifiTarget, ready.contains(t) { return t }
        return nil
    }

    /// Run adb with output captured to a temp file, not a pipe: if adb forks its
    /// server daemon, the daemon inherits stdout, and a pipe would never reach EOF.
    @discardableResult
    func run(_ args: [String], deadline: Date) throws -> String {
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else { throw AdbError.timedOut(args.first ?? "") }

        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("droidbat-\(UUID().uuidString).out")
        guard FileManager.default.createFile(atPath: outURL.path, contents: nil),
              let out = try? FileHandle(forWritingTo: outURL) else {
            throw AdbError.badOutput("cannot create temp file")
        }
        defer {
            try? out.close()
            try? FileManager.default.removeItem(at: outURL)
        }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: adbPath)
        p.arguments = args
        p.standardInput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.standardOutput = out

        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        try p.run()
        if done.wait(timeout: .now() + remaining) == .timedOut {
            p.terminate()
            throw AdbError.timedOut(args.first ?? "")
        }
        let data = (try? Data(contentsOf: outURL)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
