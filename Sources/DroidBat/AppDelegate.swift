import AppKit
import DroidBatCore
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let notifier = Notifier()
    private let worker = DispatchQueue(label: "droidbat.adb", qos: .utility)
    private var policy = AlertPolicy()
    private var timer: Timer?
    private var watchdog: Timer?
    private var polling = false

    private var last: BatteryReading?
    private var lastError: String?
    private var checkedAt: Date?
    private var nextAt: Date?

    private let detailItem = NSMenuItem(title: "Checking…", action: nil, keyEquivalent: "")
    private let timeItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let notifItem = NSMenuItem(title: "⚠️ Notifications off: allow DroidBat in System Settings",
                                       action: #selector(openNotificationSettings), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        setTitle("📱 …")
        buildMenu()
        notifier.onAllowedChange = { [weak self] allowed in
            self?.notifItem.isHidden = allowed
        }
        notifier.requestPermission()

        // Timers drift while the Mac sleeps; check right after wake instead.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        if CommandLine.arguments.contains("--test-alert") { sendTestAlert() }
        poll()
    }

    // MARK: Polling

    private func poll() {
        guard !polling else { return }
        polling = true
        timer?.invalidate()
        detailItem.title = "Checking…"
        // Safety net: if a check never returns, unblock and try again later.
        let w = Timer(timeInterval: 60, repeats: false) { _ in
            MainActor.assumeIsolated { self.handle(.failure(AdbError.timedOut("check"))) }
        }
        RunLoop.main.add(w, forMode: .common)
        watchdog = w
        worker.async {
            let result: Result<BatteryReading, Error>
            if let adb = Adb.fromEnvironment() {
                result = Result { try adb.readBattery() }
            } else {
                result = .failure(AdbError.adbNotFound)
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.handle(result) } }
        }
    }

    private func handle(_ result: Result<BatteryReading, Error>) {
        guard polling else { return }   // late result after the watchdog already fired
        polling = false
        watchdog?.invalidate()
        let now = Date()
        checkedAt = now
        let alerts: [Alert]
        switch result {
        case .success(let r):
            last = r
            lastError = nil
            alerts = policy.observe(r, at: now)
        case .failure(let e):
            lastError = "\(e)"
            alerts = policy.observeFailure(at: now)
        }
        alerts.forEach(notifier.post)
        render()
        schedule(after: policy.nextPollInterval(after: lastError == nil ? last : nil))
    }

    private func schedule(after interval: TimeInterval) {
        nextAt = Date().addingTimeInterval(interval)
        let t = Timer(timeInterval: interval, repeats: false) { _ in
            MainActor.assumeIsolated { self.poll() }
        }
        t.tolerance = interval * 0.1   // let macOS coalesce wakeups
        RunLoop.main.add(t, forMode: .common)
        timer = t
        updateTimeItem()
    }

    /// Wait for Wi-Fi to come back before checking.
    @objc private func didWake() {
        timer?.invalidate()
        schedule(after: 10)
    }

    // MARK: UI

    private func render() {
        if let r = last {
            let stale = lastError != nil ? "?" : ""
            setTitle("📱 \(r.level)%\(r.charging ? "⚡" : "")\(stale)")
            var detail = "\(r.level)% · \(r.charging ? "charging" : "on battery")"
            if let t = r.tempC { detail += String(format: " · %.1f°C", t) }
            detailItem.title = detail
        } else {
            setTitle("📱 –")
            detailItem.title = "No reading yet"
        }
        if let e = lastError { detailItem.title += " — \(e)" }
    }

    private func updateTimeItem() {
        let f = DateFormatter()
        f.timeStyle = .short
        let checked = checkedAt.map { "Checked \(f.string(from: $0))" } ?? "Not checked yet"
        let next = nextAt.map { " · next \(f.string(from: $0))" } ?? ""
        timeItem.title = checked + next
    }

    private func setTitle(_ s: String) {
        statusItem.button?.title = s
        if ProcessInfo.processInfo.environment["DROIDBAT_DEBUG"] != nil { print("title: \(s)"); fflush(stdout) }
    }

    private func buildMenu() {
        let menu = NSMenu()
        detailItem.isEnabled = false
        timeItem.isEnabled = false
        menu.addItem(detailItem)
        menu.addItem(timeItem)
        notifItem.target = self
        notifItem.isHidden = true
        menu.addItem(notifItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Refresh Now", action: #selector(refreshNow), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Send Test Alert", action: #selector(sendTestAlert), keyEquivalent: "").target = self
        loginItem.target = self
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit DroidBat", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func refreshNow() { poll() }

    @objc private func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func sendTestAlert() {
        notifier.post(title: "DroidBat test alert", body: last.map { "Phone at \($0.summary)." } ?? "Alerts work.")
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            notifier.post(title: "Launch at Login failed", body: error.localizedDescription)
        }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
