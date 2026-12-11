import XCTest
@testable import DeskWebCore

final class EnergyTests: XCTestCase {
    private let defaults = EnergySettings()
    private let laptop = EnergyConditions(hasBattery: true, onBattery: false, percent: 80)

    func testDefaults() {
        XCTAssertTrue(defaults.pauseWhenCovered)
        XCTAssertEqual(defaults.battery, .low)
        XCTAssertTrue(defaults.pauseOnLowPower)
        XCTAssertTrue(defaults.pauseWhenHot)
        XCTAssertEqual(defaults.motion, .full)
        XCTAssertEqual(defaults.batteryMotion, .reduced)
    }

    func testPluggedInNeverPausesForBattery() {
        var always = defaults
        always.battery = .always
        XCTAssertNil(EnergyPolicy.automaticReason(always, laptop))
    }

    func testBatteryRules() {
        var now = laptop
        now.onBattery = true
        now.percent = 21
        XCTAssertNil(EnergyPolicy.automaticReason(defaults, now))
        now.percent = 20
        XCTAssertEqual(EnergyPolicy.automaticReason(defaults, now), .battery(percent: 20))
        now.percent = nil // sem leitura: "abaixo de 20%" não decide
        XCTAssertNil(EnergyPolicy.automaticReason(defaults, now))

        var settings = defaults
        settings.battery = .always
        now.percent = 90
        XCTAssertEqual(EnergyPolicy.automaticReason(settings, now), .battery(percent: 90))
        settings.battery = .never
        now.percent = 5
        XCTAssertNil(EnergyPolicy.automaticReason(settings, now))
    }

    func testDesktopWithoutBatteryIgnoresBatteryRule() {
        var settings = defaults
        settings.battery = .always
        XCTAssertNil(EnergyPolicy.automaticReason(settings, EnergyConditions(hasBattery: false, onBattery: true)))
    }

    func testPriorityAndSwitches() {
        let all = EnergyConditions(hasBattery: true, onBattery: true, percent: 5, lowPowerMode: true, thermal: .critical, away: true)
        XCTAssertEqual(EnergyPolicy.automaticReason(defaults, all), .away)
        var now = all
        now.away = false
        XCTAssertEqual(EnergyPolicy.automaticReason(defaults, now), .lowPower)

        var settings = defaults
        settings.pauseOnLowPower = false
        XCTAssertEqual(EnergyPolicy.automaticReason(settings, now), .hot)
        settings.pauseWhenHot = false
        XCTAssertEqual(EnergyPolicy.automaticReason(settings, now), .battery(percent: 5))
    }

    func testThermal() {
        var now = EnergyConditions(thermal: .fair)
        XCTAssertNil(EnergyPolicy.automaticReason(defaults, now))
        now.thermal = .serious
        XCTAssertEqual(EnergyPolicy.automaticReason(defaults, now), .hot)
    }

    func testReducedMotion() {
        XCTAssertFalse(EnergyPolicy.reducedMotion(defaults, laptop))
        var now = laptop
        now.onBattery = true
        XCTAssertTrue(EnergyPolicy.reducedMotion(defaults, now))
        var settings = defaults
        settings.batteryMotion = .full
        XCTAssertFalse(EnergyPolicy.reducedMotion(settings, now))
        settings.motion = .reduced
        XCTAssertTrue(EnergyPolicy.reducedMotion(settings, laptop))
    }

    func testManualPauseAndResume() {
        var gate = EnergyGate()
        XCTAssertNil(gate.reason(defaults, laptop))
        gate.pause()
        XCTAssertEqual(gate.reason(defaults, laptop), .manual)
        gate.resume(defaults, laptop)
        XCTAssertNil(gate.reason(defaults, laptop))
    }

    func testResumeIgnoresReasonUntilItChanges() {
        var gate = EnergyGate()
        var now = EnergyConditions(hasBattery: true, onBattery: true, percent: 15)
        XCTAssertEqual(gate.reason(defaults, now), .battery(percent: 15))
        gate.resume(defaults, now)
        now.percent = 12 // mesmo motivo, outro percentual: segue animando
        XCTAssertNil(gate.reason(defaults, now))
        now.lowPowerMode = true // motivo novo: pausa de novo
        XCTAssertEqual(gate.reason(defaults, now), .lowPower)
        now.lowPowerMode = false // voltou a bateria: o "Retomar" já foi gasto
        XCTAssertEqual(gate.reason(defaults, now), .battery(percent: 12))
    }

    func testResumeIsForgottenWhenReasonEnds() {
        var gate = EnergyGate()
        var now = EnergyConditions(hasBattery: true, onBattery: true, percent: 15)
        _ = gate.reason(defaults, now)
        gate.resume(defaults, now)
        now.onBattery = false
        XCTAssertNil(gate.reason(defaults, now))
        now.onBattery = true
        XCTAssertEqual(gate.reason(defaults, now), .battery(percent: 15))
    }

    func testAwayAlwaysPauses() {
        var gate = EnergyGate()
        let away = EnergyConditions(away: true)
        gate.resume(defaults, away)
        XCTAssertEqual(gate.reason(defaults, away), .away)
        gate.pause()
        XCTAssertEqual(gate.reason(defaults, away), .away)
    }

    func testDecodingIsTolerant() throws {
        let partial = try JSONDecoder().decode(EnergySettings.self, from: Data(#"{"battery":"always","motion":"weird"}"#.utf8))
        XCTAssertEqual(partial.battery, .always)
        XCTAssertEqual(partial.motion, .full)
        XCTAssertTrue(partial.pauseWhenCovered)

        let old = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"opacity":1}"#.utf8))
        XCTAssertEqual(old.energy, EnergySettings())

        var settings = PageSettings()
        settings.energy.battery = .never
        let back = try JSONDecoder().decode(PageSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(back.energy.battery, .never)
    }

    func testContextCarriesReducedMotion() {
        let context = DeskContext(screen: .init(id: "a", name: "A", index: 1), space: nil, interactive: false, reducedMotion: true)
        XCTAssertTrue(context.queryItems.contains(URLQueryItem(name: "deskweb_reduced_motion", value: "1")))
        XCTAssertTrue(context.json().contains(#""reducedMotion":true"#))
    }
}
