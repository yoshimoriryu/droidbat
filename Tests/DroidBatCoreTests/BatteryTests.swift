import Testing
@testable import DroidBatCore

@Suite struct BatteryParserTests {
    @Test func sysfsDischarging() {
        #expect(BatteryParser.parse("99\nDischarging\n345\n")
                == BatteryReading(level: 99, charging: false, tempC: 34.5))
    }

    @Test func sysfsChargingAndFull() {
        #expect(BatteryParser.parse("50\nCharging\n300")?.charging == true)
        #expect(BatteryParser.parse("100\nFull\n300")?.charging == true)
        #expect(BatteryParser.parse("100\nNot charging\n300")?.charging == false)
    }

    @Test func sysfsWithoutTemp() {
        #expect(BatteryParser.parse("42\nDischarging") == BatteryReading(level: 42, charging: false, tempC: nil))
    }

    @Test func rejectsGarbage() {
        #expect(BatteryParser.parse("") == nil)
        #expect(BatteryParser.parse("cat: permission denied") == nil)
        #expect(BatteryParser.parse("150\nCharging") == nil)
    }

    @Test func dumpsysFallback() {
        let out = """
        DUMPSYS
        Current Battery Service state:
          AC powered: false
          USB powered: true
          Wireless powered: false
          status: 2
          level: 73
          temperature: 312
        """
        #expect(BatteryParser.parse(out) == BatteryReading(level: 73, charging: true, tempC: 31.2))
    }

    @Test func dumpsysUnplugged() {
        let out = "DUMPSYS\n  AC powered: false\n  USB powered: false\n  status: 3\n  level: 100\n  temperature: 345\n"
        #expect(BatteryParser.parse(out) == BatteryReading(level: 100, charging: false, tempC: 34.5))
    }

    @Test func summary() {
        #expect(BatteryReading(level: 87, charging: true, tempC: 34.5).summary == "87% charging 34.5C")
    }
}

@Suite struct DeviceChoiceTests {
    let out = "List of devices attached\n192.168.1.50:5555\tdevice\nABC123SERIAL\tdevice\n10.0.0.9:5555\toffline\n"

    @Test func prefersUsb() {
        #expect(Adb.choose(from: out, wifiTarget: "192.168.1.50:5555") == "ABC123SERIAL")
    }

    @Test func fallsBackToSavedWifi() {
        let wifiOnly = "List of devices attached\n192.168.1.50:5555\tdevice\n"
        #expect(Adb.choose(from: wifiOnly, wifiTarget: "192.168.1.50:5555") == "192.168.1.50:5555")
    }

    @Test func ignoresOtherNetworkDevices() {
        let other = "List of devices attached\n192.168.1.50:5555\tdevice\n"
        #expect(Adb.choose(from: other, wifiTarget: "10.9.9.9:5555") == nil)
        #expect(Adb.choose(from: "List of devices attached\n", wifiTarget: nil) == nil)
    }

    @Test func ignoresEmulatorsAndMdnsDevices() {
        let out = "List of devices attached\nemulator-5554\tdevice\nadb-XYZ._adb-tls-connect._tcp\tdevice\n"
        #expect(Adb.choose(from: out, wifiTarget: nil) == nil)
    }
}
