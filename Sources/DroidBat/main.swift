import AppKit
import DroidBatCore
import Foundation

if CommandLine.arguments.contains("--print") {
    guard let adb = Adb.fromEnvironment() else {
        FileHandle.standardError.write(Data("droidbat: \(AdbError.adbNotFound)\n".utf8))
        exit(2)
    }
    do {
        print(try adb.readBattery().summary)
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("droidbat: \(error)\n".utf8))
        exit(1)
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
