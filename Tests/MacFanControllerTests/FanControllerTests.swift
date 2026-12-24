import XCTest
import SwiftUI
import AppKit
import ServiceManagement
@testable import MacFanController

final class FanControllerTests: XCTestCase {
    private var savedSharedSelection: ActivePresetSelection = .builtin(.auto)
    private var savedSharedManualRPM: [Int: Float] = [:]
    private var savedSharedMenuBar: MenuBarDisplaySettings = MenuBarDisplaySettings()
    private var savedSharedPowerAutomation: PowerSourceAutomationSettings = PowerSourceAutomationSettings()

    override func setUp() {
        super.setUp()
        savedSharedSelection = FanPresetManager.shared.activeSelection
        savedSharedManualRPM = FanPresetManager.shared.savedManualRPM
        savedSharedMenuBar = FanPresetManager.shared.menuBarSettings
        savedSharedPowerAutomation = FanPresetManager.shared.powerAutomation
    }

    override func tearDown() {
        FanPresetManager.shared.setActiveSelection(savedSharedSelection)
        FanPresetManager.shared.saveManualRPM(savedSharedManualRPM)
        FanPresetManager.shared.saveMenuBarSettings(savedSharedMenuBar)
        FanPresetManager.shared.savePowerAutomation(savedSharedPowerAutomation)
        FanSimulationService.shared.resetAllToAuto()
        super.tearDown()
    }

    func testSMCKeyDataStructSize() {
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.size, 80)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.stride, 80)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.key), 0)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.vers), 4)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.pLimitData), 12)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.keyInfo), 28)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.result), 40)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.status), 41)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.data8), 42)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.data32), 44)
        XCTAssertEqual(MemoryLayout<SMCKeyData_t>.offset(of: \.bytes), 48)
    }

    func testFourCharCodeConversion() {
        let smc = SMCService.shared
        let fnum = smc.fourCharCode("FNum")
        XCTAssertEqual(fnum, 0x464E756D)
        XCTAssertEqual(smc.stringFromFourCharCode(fnum), "FNum")

        let tp09 = smc.fourCharCode("Tp09")
        XCTAssertEqual(smc.stringFromFourCharCode(tp09), "Tp09")
    }

    func testSMCReopenAfterCloseDoesNotDeadlock() {
        let smc = SMCService.shared
        smc.close()
        // Previously deadlocked on non-recursive NSLock when callSMC() invoked open()
        let count = smc.readFanCount()
        XCTAssertGreaterThanOrEqual(count, 0)
        let snapshot = smc.readSnapshot()
        XCTAssertEqual(snapshot.fans.count, count)
    }

    func testRepeatedThermalSensorReadsMemoryStability() {
        let smc = SMCService.shared
        for _ in 0..<50 {
            autoreleasepool {
                let sensors = smc.readThermalSensors()
                XCTAssertGreaterThanOrEqual(sensors.count, 0)
            }
        }
    }

    func testCustomCurveInterpolation() {
        let points = [
            CurveControlPoint(temperature: 40.0, rpmPercentage: 10.0),
            CurveControlPoint(temperature: 60.0, rpmPercentage: 40.0),
            CurveControlPoint(temperature: 80.0, rpmPercentage: 70.0),
            CurveControlPoint(temperature: 100.0, rpmPercentage: 100.0)
        ]
        let curve = CustomCurvePreset(name: "Test Curve", sensorBinding: .cpuAverage, controlPoints: points)

        let below = curve.targetPercentage(for: 25.0)
        XCTAssertEqual(below, 10.0, accuracy: 0.001)

        let mid = curve.targetPercentage(for: 50.0)
        XCTAssertEqual(mid, 25.0, accuracy: 0.001)

        let exact = curve.targetPercentage(for: 80.0)
        XCTAssertEqual(exact, 70.0, accuracy: 0.001)

        let above = curve.targetPercentage(for: 110.0)
        XCTAssertEqual(above, 100.0, accuracy: 0.001)

        let nanVal = curve.targetPercentage(for: .nan)
        XCTAssertEqual(nanVal, 0.0, accuracy: 0.001)
    }

    func testBuiltinPresetsEvaluation() {
        let fan = FanInfo(
            id: 0,
            name: "Test Fan",
            currentRPM: 2000.0,
            minRPM: 1200.0,
            maxRPM: 6000.0,
            targetRPM: 2000.0,
            mode: .auto
        )

        let sensor = ThermalSensor(id: "cpu", name: "CPU", temperature: 50.0, category: .cpu)
        let snapshot = TelemetrySnapshot(fans: [fan], sensors: [sensor])
        let manager = FanPresetManager.shared

        let autoRes = manager.evaluateTargetRPM(for: fan, snapshot: snapshot, selection: .builtin(.auto))
        XCTAssertEqual(autoRes.mode, .auto)

        let maxRes = manager.evaluateTargetRPM(for: fan, snapshot: snapshot, selection: .builtin(.max))
        XCTAssertEqual(maxRes.mode, .manual)
        XCTAssertEqual(maxRes.targetRPM, 6000.0)
    }

    func testSimulationPhysicsRamp() {
        let sim = FanSimulationService.shared
        sim.resetAllToAuto()
        sim.setTargetRPM(fanIndex: 0, rpm: 5000.0)
        let initialRPM = sim.readFans()[0].currentRPM

        sim.updatePhysics(deltaTime: 1.0)
        let steppedRPM = sim.readFans()[0].currentRPM

        XCTAssertGreaterThan(steppedRPM, initialRPM)
        XCTAssertLessThanOrEqual(steppedRPM, 5000.0)
    }

    func testSafetyWatchdogCriticalTemp() {
        let suiteName = "com.coolmac.tests.watchdog.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        vm.isAuthorized = true
        vm.pollTelemetry()

        // 1. Already in Auto mode at critical temp: should NOT spuriously trip
        vm.selectPreset(.builtin(.auto))
        vm.cpuTemperature = 96.5
        vm.checkSafetyWatchdog()
        XCTAssertFalse(vm.isSafetyTripped)
        XCTAssertEqual(vm.activeSelection, .builtin(.auto))

        // 2. Max mode (100% cooling) at critical temp: should NOT downgrade cooling
        vm.selectPreset(.builtin(.max))
        vm.cpuTemperature = 96.5
        vm.checkSafetyWatchdog()
        XCTAssertFalse(vm.isSafetyTripped)
        XCTAssertEqual(vm.activeSelection, .builtin(.max))

        // 3. Silent mode at critical temp with fans below 85%: MUST trip and restore Auto
        vm.selectPreset(.builtin(.silent))
        XCTAssertEqual(vm.activeSelection, .builtin(.silent))

        vm.cpuTemperature = 96.5
        vm.checkSafetyWatchdog()

        XCTAssertTrue(vm.isSafetyTripped)
        XCTAssertEqual(vm.activeSelection, .builtin(.auto))

        // 4. Cool down below 88°C clears watchdog
        vm.cpuTemperature = 85.0
        vm.checkSafetyWatchdog()
        XCTAssertFalse(vm.isSafetyTripped)
        XCTAssertNil(vm.safetyMessage)
    }

    func testCodablePresetPersistence() throws {
        let preset = CustomCurvePreset(
            name: "Extreme Render",
            sensorBinding: .gpuPeak,
            controlPoints: [
                CurveControlPoint(temperature: 35.0, rpmPercentage: 20.0),
                CurveControlPoint(temperature: 55.0, rpmPercentage: 50.0),
                CurveControlPoint(temperature: 70.0, rpmPercentage: 80.0),
                CurveControlPoint(temperature: 85.0, rpmPercentage: 100.0)
            ],
            isLinked: true
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(preset)
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(CustomCurvePreset.self, from: data)

        XCTAssertEqual(decoded.name, "Extreme Render")
        XCTAssertEqual(decoded.sensorBinding, .gpuPeak)
        XCTAssertEqual(decoded.controlPoints.count, 4)
        XCTAssertEqual(decoded.controlPoints[0].temperature, 35.0)
        XCTAssertEqual(decoded.controlPoints[3].rpmPercentage, 100.0)

        // Verify out-of-range JSON values are clamped on decode
        let outOfRangeJSON = #"{"id":"00000000-0000-0000-0000-000000000001","temperature":-50.0,"rpmPercentage":250.0}"#.data(using: .utf8)!
        let clampedPoint = try decoder.decode(CurveControlPoint.self, from: outOfRangeJSON)
        XCTAssertEqual(clampedPoint.temperature, 20.0)
        XCTAssertEqual(clampedPoint.rpmPercentage, 100.0)
    }

    func testIsolatedPresetManagerManualRPMPersistence() {
        let suiteName = "com.coolmac.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let mgr = FanPresetManager(userDefaults: defaults)
        mgr.saveManualRPM([0: 3800.0, 1: 4100.0])
        mgr.setActiveSelection(.manualFixed)

        let reloaded = FanPresetManager(userDefaults: defaults)
        XCTAssertEqual(reloaded.activeSelection, .manualFixed)
        XCTAssertEqual(reloaded.savedManualRPM[0], 3800.0)
        XCTAssertEqual(reloaded.savedManualRPM[1], 4100.0)
    }

    func testTelemetrySnapshotSensorCategorization() {
        let sensors = [
            ThermalSensor(id: "cpu_0", name: "CPU Core 0", temperature: 60.0, category: .cpu),
            ThermalSensor(id: "cpu_1", name: "CPU Core 1", temperature: 70.0, category: .cpu),
            ThermalSensor(id: "gpu_0", name: "GPU Matrix", temperature: 65.0, category: .gpu),
            ThermalSensor(id: "gpu_outlier", name: "GPU Sentinel", temperature: 132.0, category: .gpu),
            ThermalSensor(id: "ane_0", name: "Neural Engine", temperature: 52.0, category: .ane),
            ThermalSensor(id: "ane_outlier", name: "ANE Sentinel", temperature: 130.0, category: .ane)
        ]
        let snapshot = TelemetrySnapshot(fans: [], sensors: sensors)

        XCTAssertEqual(snapshot.cpuTemperature, 65.0, accuracy: 0.01)
        XCTAssertEqual(snapshot.gpuTemperature, 65.0, accuracy: 0.01)
        XCTAssertEqual(snapshot.aneTemperature, 52.0, accuracy: 0.01)
    }

    func testAsymmetricLinkedManualRPMAndZeroRPMClamping() {
        let suiteName = "com.coolmac.tests.legacy.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true

        // Inject asymmetric dual fans at 0 RPM idle (typical Apple Silicon MacBook Pro)
        vm.fans = [
            FanInfo(id: 0, name: "Left Fan", currentRPM: 0.0, minRPM: 2000.0, maxRPM: 6000.0, targetRPM: 0.0, mode: .auto),
            FanInfo(id: 1, name: "Right Fan", currentRPM: 0.0, minRPM: 2500.0, maxRPM: 7500.0, targetRPM: 0.0, mode: .auto)
        ]
        vm.isLinkedManualControl = true

        // Setting Fan 0 to 50% (4000 RPM) should proportionally map Fan 1 to 50% (5000 RPM)
        vm.setManualRPM(fanIndex: 0, rpm: 4000.0)
        XCTAssertEqual(vm.manualRPM[0] ?? 0, 4000.0, accuracy: 1.0)
        XCTAssertEqual(vm.manualRPM[1] ?? 0, 5000.0, accuracy: 1.0)
    }

    func testBalancedAndTurboCurveInterpolation() {
        let fan = FanInfo(
            id: 0,
            name: "Main Fan",
            currentRPM: 2000.0,
            minRPM: 1000.0,
            maxRPM: 5000.0,
            targetRPM: 2000.0,
            mode: .auto
        )

        let manager = FanPresetManager.shared

        let coldSnap = TelemetrySnapshot(fans: [fan], sensors: [ThermalSensor(id: "c", name: "C", temperature: 35.0, category: .cpu)])
        let coldRes = manager.evaluateTargetRPM(for: fan, snapshot: coldSnap, selection: .builtin(.balanced))
        XCTAssertEqual(coldRes.targetRPM, 1800.0, accuracy: 1.0)

        let midSnap = TelemetrySnapshot(fans: [fan], sensors: [ThermalSensor(id: "c", name: "C", temperature: 52.5, category: .cpu)])
        let midRes = manager.evaluateTargetRPM(for: fan, snapshot: midSnap, selection: .builtin(.balanced))
        XCTAssertEqual(midRes.targetRPM, 3400.0, accuracy: 1.0)

        let hotSnap = TelemetrySnapshot(fans: [fan], sensors: [ThermalSensor(id: "c", name: "C", temperature: 70.0, category: .cpu)])
        let hotRes = manager.evaluateTargetRPM(for: fan, snapshot: hotSnap, selection: .builtin(.balanced))
        XCTAssertEqual(hotRes.targetRPM, 5000.0, accuracy: 1.0)

        let gpuHotSnap = TelemetrySnapshot(fans: [fan], sensors: [
            ThermalSensor(id: "c", name: "C", temperature: 40.0, category: .cpu),
            ThermalSensor(id: "g", name: "G", temperature: 70.0, category: .gpu)
        ])
        let gpuHotRes = manager.evaluateTargetRPM(for: fan, snapshot: gpuHotSnap, selection: .builtin(.balanced))
        XCTAssertEqual(gpuHotRes.targetRPM, 5000.0, accuracy: 1.0)

        let turboSnap = TelemetrySnapshot(fans: [fan], sensors: [ThermalSensor(id: "c", name: "C", temperature: 60.0, category: .cpu)])
        let turboRes = manager.evaluateTargetRPM(for: fan, snapshot: turboSnap, selection: .builtin(.turbo))
        XCTAssertEqual(turboRes.targetRPM, 5000.0, accuracy: 1.0)
    }

    func testPrivilegedWriterHelperResolution() {
        let writer = PrivilegedSMCWriter.shared
        let path = writer.resolveHelperBinaryPath()
        XCTAssertNotNil(path, "MacFanHelper binary should be discoverable")
        if let p = path {
            XCTAssertTrue(FileManager.default.isExecutableFile(atPath: p))
        }
    }

    func testPrivilegeStatusLogic() {
        let writer = PrivilegedSMCWriter.shared
        let status = writer.checkPrivilegeStatus()
        if geteuid() == 0 {
            XCTAssertEqual(status, .directRoot)
            XCTAssertTrue(writer.canControlHardware)
        } else {
            if writer.canControlHardware {
                XCTAssertEqual(status, .privilegedHelper)
            } else {
                XCTAssertEqual(status, .unauthorized)
            }
        }
    }

    func testViewModelPrivilegeAndSimulationToggle() {
        let suiteName = "com.coolmac.tests.legacy.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }

        let initialSimulated = vm.isSimulatedMode
        if !initialSimulated && !vm.isAuthorized {
            XCTAssertEqual(vm.privilegeStatus, .unauthorized)
        }

        vm.toggleSimulationMode()
        XCTAssertEqual(vm.isSimulatedMode, !initialSimulated)
        if vm.isSimulatedMode {
            XCTAssertEqual(vm.privilegeStatus, .simulationOnly)
            XCTAssertTrue(vm.isAuthorized)
        }

        vm.toggleSimulationMode()
        XCTAssertEqual(vm.isSimulatedMode, initialSimulated)
    }

    func testSliderSyncAcrossPresetsAndMenuBarDisplayFormatting() {
        let suiteName = "com.coolmac.tests.menubar.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        vm.pollTelemetry()

        // Selecting Max (Full Blast) must immediately sync both fan slider values to maxRPM
        vm.selectPreset(.builtin(.max))
        for fan in vm.fans {
            XCTAssertEqual(vm.sliderRPM(for: fan), Double(fan.maxRPM), accuracy: 0.5)
        }

        // Selecting Silent at <50°C must keep fan slider at or below minRPM (never minRPM + 300)
        vm.selectPreset(.builtin(.silent))
        for fan in vm.fans {
            XCTAssertLessThanOrEqual(vm.sliderRPM(for: fan), Double(fan.minRPM) + 0.5)
        }

        // Menu bar display customization: percentage only, percentage + CPU, and empty-guard fallback
        vm.fans = [
            FanInfo(id: 0, name: "Left", currentRPM: 6800.0, minRPM: 2300.0, maxRPM: 6800.0, targetRPM: 6800.0, mode: .manual),
            FanInfo(id: 1, name: "Right", currentRPM: 6800.0, minRPM: 2300.0, maxRPM: 6800.0, targetRPM: 6800.0, mode: .manual)
        ]
        vm.cpuTemperature = 59.0
        vm.gpuTemperature = 56.0

        vm.updateMenuBarSettings(MenuBarDisplaySettings(
            showIcon: true,
            showPercentage: true,
            showRPM: false,
            showCPUTemp: false,
            showGPUTemp: false
        ))
        XCTAssertEqual(vm.menuBarLabelText, "100%")

        vm.updateMenuBarSettings(MenuBarDisplaySettings(
            showIcon: true,
            showPercentage: true,
            showRPM: false,
            showCPUTemp: true,
            showGPUTemp: false
        ))
        XCTAssertEqual(vm.menuBarLabelText, "100% • 59°C")

        // Turning everything off automatically keeps showIcon = true so menu bar item stays clickable
        vm.updateMenuBarSettings(MenuBarDisplaySettings(
            showIcon: false,
            showPercentage: false,
            showRPM: false,
            showCPUTemp: false,
            showGPUTemp: false
        ))
        XCTAssertTrue(vm.menuBarSettings.showIcon)
        XCTAssertEqual(vm.menuBarLabelText, "")
    }

    func testBatteryTelemetryParserAndSystemProfilerJSON() throws {
        let sampleRegistry: [String: Any] = [
            "DesignCapacity": 6075,
            "AppleRawMaxCapacity": 5770,
            "BatteryHealth": "Good",
            "PermanentFailureStatus": 0
        ]
        let cap = BatteryTelemetryParser.parseCapacity(registry: sampleRegistry)
        XCTAssertEqual(cap.designMAh, 6075)
        XCTAssertEqual(cap.maximumMAh, 5770)
        XCTAssertEqual(cap.healthPercent ?? 0, 5770.0 / 6075.0 * 100.0, accuracy: 0.05)
        XCTAssertEqual(BatteryTelemetryParser.parseCondition(registry: sampleRegistry), .normal)

        let spJSON = """
        {
          "SPPowerDataType": [
            {
              "sppower_battery_health_info": {
                "sppower_battery_health": "Normal",
                "sppower_battery_health_maximum_capacity": "96%",
                "sppower_battery_cycle_count": 112
              }
            }
          ]
        }
        """.data(using: .utf8)!
        let parsedSP = BatteryTelemetryParser.parseSystemProfiler(jsonData: spJSON)
        XCTAssertEqual(parsedSP.condition, .normal)
        XCTAssertEqual(parsedSP.maximumCapacityPercent, 96.0)
        XCTAssertEqual(parsedSP.cycleCount, 112)

        // Verify USB topology excludes Hub (0x09), Billboard (0x11), and charging sink port
        let port1 = USBPortTopologySnapshot.PortNode(portDescription: "Port-USB-C@1", portNumber: 1, typeDescription: "USB-C")
        let port2 = USBPortTopologySnapshot.PortNode(portDescription: "Port-USB-C@2", portNumber: 2, typeDescription: "Thunderbolt / USB 4")
        let devices = [
            USBPortTopologySnapshot.DeviceNode(portDescription: "Port-USB-C@2", name: "USB3.2 Hub", deviceClass: 0x09, locationID: 100),
            USBPortTopologySnapshot.DeviceNode(portDescription: "Port-USB-C@2", name: "Billboard", deviceClass: 0x11, locationID: 101),
            USBPortTopologySnapshot.DeviceNode(portDescription: "Port-USB-C@2", name: "Portable SSD", deviceClass: 0x00, locationID: 102)
        ]
        let topo = USBPortTopologySnapshot.make(usbCPorts: [port1, port2], devices: devices, inputPort: port1)
        XCTAssertEqual(topo.inputChannel, 1)
        XCTAssertEqual(topo.name(forChannel: 2), "Portable SSD")

        let rails = SMCPortOutputRails.measured(
            rails: [
                SMCPortRail(channel: 1, watts: 40.0), // Sink port: must be excluded
                SMCPortRail(channel: 2, watts: 4.0)   // 4.0 W accessory output
            ],
            readAt: Date()
        )
        let resolvedUSB = BatteryTelemetryParser.resolveUSBPorts(portRails: rails, registry: [:], topology: topo)
        XCTAssertNotNil(resolvedUSB)
        XCTAssertEqual(resolvedUSB?.ports.count, 1)
        XCTAssertEqual(resolvedUSB?.ports.first?.displayLabel, "Portable SSD")
        XCTAssertEqual(resolvedUSB?.totalWatts ?? 0, 4.0, accuracy: 0.01)
    }

    func testPowerFlowDiagramResidualAndBranches() {
        let chargingBattery = BatteryStateSnapshot(
            isPresent: true,
            percentage: 78,
            isCharging: true,
            isCharged: false,
            isConnectedToPower: true
        )
        let acPower = PowerTelemetrySnapshot(
            systemWatts: 22.0,
            adapterInputWatts: 45.0,
            batteryVolts: 12.0,
            batteryAmps: 1.5, // +18.0 W charging
            displayWatts: 4.5,
            socPackageWatts: 11.2,
            usbOutputWatts: 2.5,
            usbPorts: [USBPortPower(channel: 2, watts: 2.5, deviceName: "YubiKey")],
            adapterRatedWatts: 67,
            chargingPortType: "MagSafe 3"
        )

        let acFlow = PowerFlowDiagramState.resolve(battery: chargingBattery, power: acPower)
        XCTAssertNotNil(acFlow)
        XCTAssertEqual(acFlow?.input?.kind, .input)
        XCTAssertEqual(acFlow?.destinations.count, 4) // Charging, Display, USB, System
        let fractionSum = acFlow?.destinations.reduce(0.0) { $0 + $1.fraction } ?? 0.0
        XCTAssertEqual(fractionSum, 1.0, accuracy: 0.001)
        let sysMetric = acFlow?.destinations.first(where: { $0.kind == .system })
        XCTAssertEqual(sysMetric?.watts ?? 0, 20.0, accuracy: 0.01)

        // Discharging on battery pack
        let onBattery = BatteryStateSnapshot(
            isPresent: true,
            percentage: 62,
            isCharging: false,
            isCharged: false,
            isConnectedToPower: false,
            timeToEmptyMinutes: 245
        )
        let packPower = PowerTelemetrySnapshot(
            systemWatts: 15.0,
            adapterInputWatts: 0.0,
            batteryVolts: 11.4,
            batteryAmps: -1.5, // -17.1 W discharging
            displayWatts: 3.1
        )
        let batFlow = PowerFlowDiagramState.resolve(battery: onBattery, power: packPower)
        XCTAssertNotNil(batFlow)
        XCTAssertEqual(batFlow?.input?.kind, .batterySource)
        XCTAssertEqual(batFlow?.destinations.count, 2) // Display + System
    }

    func testMenuBarDisplaySettingsBackwardCompatibleDecoding() throws {
        let legacyJSON = #"{"showIcon":true,"showPercentage":true,"showRPM":false,"showCPUTemp":true,"showGPUTemp":false}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(MenuBarDisplaySettings.self, from: legacyJSON)
        XCTAssertEqual(decoded.iconStyle, .trioRing)
        XCTAssertEqual(decoded.trioTopStyle, .percentage)
        XCTAssertEqual(decoded.trioCenterSlot, .powerWatts)
        XCTAssertEqual(decoded.trioBottomStyle, .arc)
        XCTAssertEqual(decoded.trioIconPointSize, 26.0, accuracy: 0.01)
        XCTAssertEqual(decoded.trioTopNumberFontSize, 38.0, accuracy: 0.01)
        XCTAssertFalse(decoded.showPowerWatts)
        XCTAssertFalse(decoded.showBatteryPercent)

        let suiteName = "com.coolmac.tests.legacy.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        vm.pollTelemetry()
        vm.powerTelemetry.systemWatts = 18.4
        vm.batteryState.percentage = 88
        vm.updateMenuBarSettings(MenuBarDisplaySettings(
            showIcon: true,
            showPercentage: false,
            showRPM: false,
            showCPUTemp: false,
            showGPUTemp: false,
            showPowerWatts: true,
            showBatteryPercent: true
        ))
        XCTAssertEqual(vm.menuBarLabelText, "18W • 88%")
    }

    func testTrioMenuBarIconRendererProducesImages() {
        let battery = BatteryStateSnapshot(isPresent: true, percentage: 76, isCharging: true, isConnectedToPower: true)
        let power = PowerTelemetrySnapshot(systemWatts: 24.3, adapterInputWatts: 42.0)

        for dark in [true, false] {
            for top in TrioTopBatteryStyle.allCases {
                for center in TrioCenterSlot.allCases {
                    for bottom in TrioBottomStyle.allCases {
                        var settings = MenuBarDisplaySettings()
                        settings.trioTopStyle = top
                        settings.trioCenterSlot = center
                        settings.trioBottomStyle = bottom

                        let key = TrioMenuBarIconRenderer.makeKey(
                            pointSize: 22.0,
                            isDarkAppearance: dark,
                            settings: settings,
                            battery: battery,
                            power: power,
                            fanPercentage: 65,
                            isManualOverride: true
                        )
                        let img1 = TrioMenuBarIconRenderer.render(key: key, scaleFactor: 2.0)
                        let img2 = TrioMenuBarIconRenderer.render(key: key, scaleFactor: 2.0)
                        XCTAssertNotNil(img1)
                        XCTAssertTrue(img1 === img2, "Expected LRU cache hit for identical TrioIconRenderKey")
                        XCTAssertEqual(img1?.size.width ?? 0, 22.0, accuracy: 0.1)
                    }
                }
            }
        }
    }

    func testTrioAdvancedSettingsCodableClampingAndCustomColorsRender() throws {
        var settings = MenuBarDisplaySettings()
        settings.trioTopStyle = .percentage
        settings.trioBottomStyle = .arc
        settings.trioIconPointSize = 99.0
        settings.trioTopNumberFontSize = 5.0
        settings.trioTopNumberColor = TrioRGBAColor(red: 1.0, green: 0.5, blue: 0.1)
        settings.trioOuterRingColor = TrioRGBAColor(red: 0.2, green: 0.9, blue: 0.4)
        settings.trioBottomArcColor = TrioRGBAColor(red: 0.1, green: 0.6, blue: 1.0)

        let sanitized = settings.sanitized()
        XCTAssertEqual(sanitized.trioIconPointSize, MenuBarDisplaySettings.maxTrioIconPointSize, accuracy: 0.01)
        XCTAssertEqual(sanitized.trioTopNumberFontSize, MenuBarDisplaySettings.minTrioTopNumberFontSize, accuracy: 0.01)

        let encoded = try JSONEncoder().encode(sanitized)
        let decoded = try JSONDecoder().decode(MenuBarDisplaySettings.self, from: encoded)
        XCTAssertEqual(decoded, sanitized)

        let battery = BatteryStateSnapshot(isPresent: true, percentage: 93, isCharging: false, isConnectedToPower: true)
        let power = PowerTelemetrySnapshot(systemWatts: 45.0, adapterInputWatts: 65.0)
        let key = TrioMenuBarIconRenderer.makeKey(
            pointSize: CGFloat(decoded.trioIconPointSize),
            isDarkAppearance: true,
            settings: decoded,
            battery: battery,
            power: power,
            fanPercentage: 70,
            isManualOverride: false
        )
        let img = TrioMenuBarIconRenderer.render(key: key, scaleFactor: 2.0)
        XCTAssertNotNil(img)
        XCTAssertEqual(img?.size.width ?? 0, CGFloat(MenuBarDisplaySettings.maxTrioIconPointSize), accuracy: 0.1)
    }

    func testLiveSMCPowerAndBatteryReadOnlyTelemetry() {
        let smcPower = SMCService.shared.readPowerAndBatterySensors()
        if let sysW = smcPower.systemWatts {
            XCTAssertGreaterThanOrEqual(sysW, 0.0)
            XCTAssertLessThan(sysW, 500.0)
        }

        let liveBundle = PowerBatteryService.shared.readAll(includeSystemProfilerSync: false, onAsyncUpdate: nil)
        XCTAssertGreaterThanOrEqual(liveBundle.battery.percentage, 0)
        XCTAssertLessThanOrEqual(liveBundle.battery.percentage, 100)
        let infoBar = PowerInfoBarState.make(battery: liveBundle.battery, power: liveBundle.power)
        XCTAssertGreaterThanOrEqual(infoBar.items.count, 2)

        let lightweight = PowerBatteryService.shared.readLightweightMenuBarState(needsSystemWatts: true)
        XCTAssertGreaterThanOrEqual(lightweight.battery.percentage, 0)
        XCTAssertLessThanOrEqual(lightweight.battery.percentage, 100)
        if let watts = lightweight.systemWatts {
            XCTAssertGreaterThanOrEqual(watts, 0.0)
        }
    }

    @MainActor
    func testPopoverDynamicIntrinsicSizingAndAccessoryPolicy() throws {
        let suiteName = "com.coolmac.tests.popover.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        FanSimulationService.shared.setSimulatedBatteryPercentage(84.0)
        FanSimulationService.shared.setSimulatedBatteryTemperature(33.2)
        vm.pollTelemetry(forceFull: true)

        let summaryController = NSHostingController(
            rootView: MenuBarPopupView(viewModel: vm, initialRoute: .summary, onOpenDashboard: {})
        )
        summaryController.sizingOptions = [.preferredContentSize]
        summaryController.safeAreaRegions = []
        summaryController.view.layoutSubtreeIfNeeded()
        let summarySize = summaryController.view.fittingSize

        let detailsController = NSHostingController(
            rootView: MenuBarPopupView(viewModel: vm, initialRoute: .batteryDetails, onOpenDashboard: {})
        )
        detailsController.sizingOptions = [.preferredContentSize]
        detailsController.safeAreaRegions = []
        detailsController.view.layoutSubtreeIfNeeded()
        let detailsSize = detailsController.view.fittingSize

        XCTAssertEqual(summarySize.width, 332, accuracy: 1.0)
        XCTAssertEqual(detailsSize.width, 332, accuracy: 1.0)
        XCTAssertGreaterThan(summarySize.height, 320, "Summary popover should fit all preset and slider controls")
        XCTAssertGreaterThan(detailsSize.height, 450, "Battery details popover must expand to fit all telemetry rows without clipping")

        // Verify StatusBarController lifecycle & visibility tracking
        let statusController = StatusBarController(viewModel: vm, onOpenDashboard: { _ in })
        defer { statusController.invalidate() }
        XCTAssertFalse(vm.isPopoverVisible)
        vm.setPopoverVisible(true)
        XCTAssertTrue(vm.isPopoverVisible)
        vm.setPopoverBatteryDetailsVisible(true)
        XCTAssertTrue(vm.isPopoverShowingBatteryDetails)
        vm.setPopoverVisible(false)
        XCTAssertFalse(vm.isPopoverVisible)
        XCTAssertFalse(vm.isPopoverShowingBatteryDetails)

        // Verify Low Power Mode toggle in simulated mode
        XCTAssertFalse(vm.batteryState.isLowPowerMode)
        vm.toggleLowPowerMode()
        XCTAssertTrue(vm.batteryState.isLowPowerMode)
        XCTAssertEqual(vm.batteryState.tintRole, .caution)
        vm.toggleLowPowerMode()
        XCTAssertFalse(vm.batteryState.isLowPowerMode)

        // Verify Classic Fan spin speed physics scales proportionally with real fan RPM
        let stoppedDeg = FanSpinPhysics.degreesPerSecond(rpm: 0, minRPM: 2317, maxRPM: 6800)
        let lowDeg = FanSpinPhysics.degreesPerSecond(rpm: 2317, minRPM: 2317, maxRPM: 6800)
        let midDeg = FanSpinPhysics.degreesPerSecond(rpm: 4558, minRPM: 2317, maxRPM: 6800)
        let maxDeg = FanSpinPhysics.degreesPerSecond(rpm: 6800, minRPM: 2317, maxRPM: 6800)
        XCTAssertEqual(stoppedDeg, 0.0, accuracy: 0.01)
        XCTAssertEqual(lowDeg, 55.0, accuracy: 0.5)
        XCTAssertGreaterThan(midDeg, lowDeg * 4.0)
        XCTAssertGreaterThan(maxDeg, midDeg * 1.8)
        XCTAssertEqual(maxDeg, 680.0, accuracy: 0.5)
    }

    @MainActor
    func testOffscreenUIViewsRenderInLightAndDarkModes() throws {
        let suiteName = "com.coolmac.tests.legacy.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        FanSimulationService.shared.setSimulatedBatteryPercentage(84.0)
        FanSimulationService.shared.setSimulatedBatteryTemperature(33.2)
        vm.pollTelemetry(forceFull: true)
        vm.powerHistory.removeAll()
        // Populate realistic 30-sample power history for chart verification
        for idx in 0..<30 {
            let wave = sin(Double(idx) * 0.25) * 4.5
            vm.powerHistory.append(PowerHistoryPoint(
                inputWatts: 46.0 + wave,
                systemWatts: 28.5 + wave * 0.8,
                batteryWatts: 14.8,
                displayWatts: 4.2
            ))
        }

        let renderDir = ProcessInfo.processInfo.environment["COOLMAC_RENDER_DIR"]
        if let dir = renderDir {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        }

        func capture<V: View>(_ view: V, size: NSSize? = nil, dark: Bool, filename: String) throws {
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
            let themed = view.environment(\.colorScheme, dark ? .dark : .light)
            let hosting: NSHostingView<AnyView>
            let targetSize: NSSize
            if let explicitSize = size {
                hosting = NSHostingView(
                    rootView: AnyView(themed.frame(width: explicitSize.width, height: explicitSize.height))
                )
                hosting.appearance = appearance
                hosting.frame = NSRect(origin: .zero, size: explicitSize)
                hosting.layoutSubtreeIfNeeded()
                targetSize = explicitSize
            } else {
                hosting = NSHostingView(rootView: AnyView(themed))
                hosting.appearance = appearance
                hosting.layoutSubtreeIfNeeded()
                let fitted = hosting.fittingSize
                targetSize = NSSize(width: max(1, ceil(fitted.width)), height: max(1, ceil(fitted.height)))
                hosting.frame = NSRect(origin: .zero, size: targetSize)
                hosting.layoutSubtreeIfNeeded()
            }

            guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
                XCTFail("Failed to allocate bitmapImageRep for \(filename)")
                return
            }
            appearance.performAsCurrentDrawingAppearance {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
            }
            XCTAssertGreaterThan(rep.pixelsWide, 0)
            XCTAssertGreaterThan(targetSize.height, 200)
            if let dir = renderDir, let png = rep.representation(using: .png, properties: [:]) {
                let outURL = URL(fileURLWithPath: dir).appendingPathComponent(filename)
                try png.write(to: outURL)
            }
        }

        vm.selectedDashboardSection = .cooling
        try capture(DashboardView(viewModel: vm), size: NSSize(width: 960, height: 760), dark: false, filename: "dashboard_cooling_light.png")

        vm.selectedDashboardSection = .batteryPower
        let quadSnap = vm.batteryQuadTelemetry
        XCTAssertEqual(quadSnap.points.count, 30)
        XCTAssertEqual(quadSnap.currentPercentage, vm.batteryState.percentage)
        XCTAssertGreaterThan(quadSnap.averagePowerWatts, 5.0)
        XCTAssertFalse(quadSnap.timeRemainingText.isEmpty)
        XCTAssertFalse(quadSnap.chargeHeaderValue.isEmpty)
        try capture(DashboardView(viewModel: vm), size: NSSize(width: 960, height: 1120), dark: false, filename: "dashboard_power_light.png")
        try capture(DashboardView(viewModel: vm), size: NSSize(width: 960, height: 1120), dark: true, filename: "dashboard_power_dark.png")

        vm.selectedDashboardSection = .menuBar
        try capture(DashboardView(viewModel: vm), size: NSSize(width: 960, height: 760), dark: false, filename: "dashboard_menubar_light.png")

        try capture(
            MenuBarPopupView(viewModel: vm, initialRoute: .summary, showsStandaloneBackground: true, onOpenDashboard: {}),
            size: nil,
            dark: true,
            filename: "popover_summary_dark.png"
        )

        vm.topEnergyApps = []
        try capture(
            MenuBarPopupView(viewModel: vm, initialRoute: .batteryDetails, showsStandaloneBackground: true, onOpenDashboard: {}),
            size: nil,
            dark: false,
            filename: "popover_battery_details_light.png"
        )

        vm.topEnergyApps = [
            AppEnergyEntry(id: "com.apple.Safari", name: "Safari", bundlePath: "/Applications/Safari.app", valueText: "3.4 W", rawScore: 3.4, basis: .cpuEnergy),
            AppEnergyEntry(id: "com.apple.dt.Xcode", name: "Xcode", bundlePath: "/Applications/Xcode.app", valueText: "2.1 W", rawScore: 2.1, basis: .cpuEnergy),
            AppEnergyEntry(id: "com.spotify.client", name: "Spotify", bundlePath: "/Applications/Spotify.app", valueText: "0.9 W", rawScore: 0.9, basis: .cpuEnergy)
        ]
        try capture(
            MenuBarPopupView(viewModel: vm, initialRoute: .batteryDetails, showsStandaloneBackground: true, onOpenDashboard: {}),
            size: nil,
            dark: true,
            filename: "popover_battery_details_apps_dark.png"
        )
    }

    func testAutoUpdateSemanticVersionAndSHA256Verification() throws {
        let v122 = SemanticVersion("1.2.2")
        let v123 = SemanticVersion("v1.2.3")
        let v130 = SemanticVersion("1.3.0")
        XCTAssertLessThan(v122, v123)
        XCTAssertLessThan(v123, v130)
        XCTAssertEqual(SemanticVersion("1.2"), SemanticVersion("1.2.0"))

        XCTAssertTrue(AutoUpdateService.isRemoteVersionNewer(remoteVersion: "1.2.3", remoteBuild: 7, localVersion: "1.2.2", localBuild: 6))
        XCTAssertTrue(AutoUpdateService.isRemoteVersionNewer(remoteVersion: "1.2.3", remoteBuild: 8, localVersion: "1.2.3", localBuild: 7))
        XCTAssertFalse(AutoUpdateService.isRemoteVersionNewer(remoteVersion: "1.2.3", remoteBuild: 7, localVersion: "1.2.3", localBuild: 7))
        XCTAssertFalse(AutoUpdateService.isRemoteVersionNewer(remoteVersion: "1.2.2", remoteBuild: 9, localVersion: "1.2.3", localBuild: 7))

        let json = """
        {
          "version": "1.3.3",
          "build": 12,
          "downloadURL": "https://coolmac.pages.dev/CoolMac.dmg",
          "sha256": "f22bcd24632e2b128bbe5b97f1daba50842540f4587da15ff5f1b855212cc781",
          "publishedAt": "2026-11-18T00:56:56Z",
          "editions": {
            "lowPower": {
              "name": "CoolMac (Low Power)",
              "downloadURL": "https://coolmac.pages.dev/CoolMac.dmg",
              "sha256": "f22bcd24632e2b128bbe5b97f1daba50842540f4587da15ff5f1b855212cc781"
            },
            "highPower": {
              "name": "CoolMac Boost (High Power)",
              "downloadURL": "https://coolmac.pages.dev/CoolMac-Boost.dmg",
              "sha256": "54a40d56b97c562965902adbea948199f86c2fd5458e287ac3c45266ad87a4df"
            }
          },
          "releaseNotes": "Dual edition release."
        }
        """.data(using: .utf8)!
        let rawManifest = try JSONDecoder().decode(AppUpdateManifest.self, from: json)
        XCTAssertEqual(rawManifest.version, "1.3.3")
        XCTAssertEqual(rawManifest.build, 12)
        XCTAssertNotNil(rawManifest.editions)

        let editionManifest = rawManifest.manifestForCurrentEdition()
        XCTAssertEqual(editionManifest.downloadURL, "https://coolmac.pages.dev/CoolMac.dmg")
        XCTAssertEqual(editionManifest.sha256, "f22bcd24632e2b128bbe5b97f1daba50842540f4587da15ff5f1b855212cc781")

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("coolmac-sha256-test-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        try Data("abc".utf8).write(to: tempURL)

        let verified = try AutoUpdateService.verifySHA256(
            fileURL: tempURL,
            expectedHex: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        XCTAssertTrue(verified)

        let wrongVerified = try AutoUpdateService.verifySHA256(
            fileURL: tempURL,
            expectedHex: "0000000000000000000000000000000000000000000000000000000000000000"
        )
        XCTAssertFalse(wrongVerified)
    }

    func testAutoUpdateTargetResolutionForDMGAndAppTranslocation() {
        let installed = AutoUpdateService.resolveUpdateTarget(
            currentBundleURL: URL(fileURLWithPath: "/Applications/CoolMac.app", isDirectory: true)
        )
        XCTAssertEqual(installed.targetAppURL.path, "/Applications/CoolMac.app")
        XCTAssertNil(installed.legacyBundleToRemove)

        let legacy = AutoUpdateService.resolveUpdateTarget(
            currentBundleURL: URL(fileURLWithPath: "/Applications/MacFanController.app", isDirectory: true)
        )
        XCTAssertEqual(legacy.targetAppURL.path, "/Applications/CoolMac.app")
        XCTAssertEqual(legacy.legacyBundleToRemove, "/Applications/MacFanController.app")

        let mountedDMG = AutoUpdateService.resolveUpdateTarget(
            currentBundleURL: URL(fileURLWithPath: "/Volumes/CoolMac/CoolMac.app", isDirectory: true)
        )
        XCTAssertEqual(mountedDMG.targetAppURL.path, "/Applications/CoolMac.app")
        XCTAssertNil(mountedDMG.legacyBundleToRemove)

        let translocated = AutoUpdateService.resolveUpdateTarget(
            currentBundleURL: URL(fileURLWithPath: "/private/var/folders/xx/yy/T/AppTranslocation/1234/d/CoolMac.app", isDirectory: true)
        )
        XCTAssertEqual(translocated.targetAppURL.path, "/Applications/CoolMac.app")
        XCTAssertNil(translocated.legacyBundleToRemove)
    }

    func testFanSpeedDamping2000ToZeroAndCompleteFanStop() {
        let detent = FanSpeedDamping.detentRPM(minRPM: 2000.0, maxRPM: 6500.0)
        XCTAssertEqual(detent, 2000.0, accuracy: 0.1)

        // Dragging down from 3,000 RPM into the [760...2000] damping zone resists and holds at 2,000 RPM
        let heldInDeadband = FanSpeedDamping.resolveTargetRPM(
            rawRPM: 1350.0,
            minRPM: 2000.0,
            maxRPM: 6500.0,
            previousRPM: 2400.0
        )
        XCTAssertEqual(heldInDeadband, 2000.0, accuracy: 0.1)

        // Pulling past the damping threshold (< 760 RPM) snaps cleanly to 0 RPM (completely off)
        let snappedToZero = FanSpeedDamping.resolveTargetRPM(
            rawRPM: 500.0,
            minRPM: 2000.0,
            maxRPM: 6500.0,
            previousRPM: 2000.0
        )
        XCTAssertEqual(snappedToZero, 0.0, accuracy: 0.01)

        // Dragging up from 0 RPM stays at 0 RPM until crossing the 62%wake threshold (1,240 RPM)
        let staysOff = FanSpeedDamping.resolveTargetRPM(
            rawRPM: 900.0,
            minRPM: 2000.0,
            maxRPM: 6500.0,
            previousRPM: 0.0
        )
        XCTAssertEqual(staysOff, 0.0, accuracy: 0.01)

        let wakesToDetent = FanSpeedDamping.resolveTargetRPM(
            rawRPM: 1500.0,
            minRPM: 2000.0,
            maxRPM: 6500.0,
            previousRPM: 0.0
        )
        XCTAssertEqual(wakesToDetent, 2000.0, accuracy: 0.1)

        // Verify ViewModel manual RPM and preset evaluation support 0 RPM (completely off)
        let suiteName = "com.coolmac.tests.damping.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let mgr = FanPresetManager(userDefaults: isolatedDefaults)
        let vm = FanViewModel(autoStartTelemetry: false, presetManager: mgr)
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        vm.isAuthorized = true
        vm.pollTelemetry()

        // Dragging into the damping zone holds at detentRPM
        let fan0 = vm.fans[0]
        let fan0Detent = Float(vm.detentRPM(for: fan0))
        vm.setManualRPM(fanIndex: 0, rpm: 1400.0)
        XCTAssertEqual(vm.manualRPM[0] ?? -1, fan0Detent, accuracy: 1.0)

        // Dragging past the damping barrier snaps to 0 RPM (Off)
        vm.setManualRPM(fanIndex: 0, rpm: 200.0)
        XCTAssertEqual(vm.manualRPM[0] ?? -1, 0.0, accuracy: 0.01)
        XCTAssertEqual(vm.sliderRPM(for: vm.fans[0]), 0.0, accuracy: 0.01)
        XCTAssertEqual(vm.fans[0].targetRPM, 0.0, accuracy: 0.01)
        XCTAssertEqual(vm.fans[0].targetPercentage, 0.0, accuracy: 0.01)
    }

    func testPowerSourceAutomationSwitchesPresetsOnPlugAndUnplug() {
        let suiteName = "com.coolmac.tests.powerauto.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let mgr = FanPresetManager(userDefaults: isolatedDefaults)
        let vm = FanViewModel(autoStartTelemetry: false, presetManager: mgr)
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        vm.isAuthorized = true

        // Start on AC power with Balanced mode
        FanSimulationService.shared.setConnectedToPower(true)
        vm.selectPreset(.builtin(.balanced))
        vm.pollTelemetry(forceFull: true)
        XCTAssertEqual(vm.activeSelection, .builtin(.balanced))

        // Enable Power Source Automation: Plugged In -> Max, Battery -> Silent
        vm.updatePowerAutomation(PowerSourceAutomationSettings(
            isEnabled: true,
            pluggedInSelection: .builtin(.max),
            batterySelection: .builtin(.silent)
        ))

        // Since currently plugged in, enabling automation immediately applies Max
        XCTAssertEqual(vm.activeSelection, .builtin(.max))

        // Unplugging AC (switching to battery) automatically switches to Silent
        vm.toggleSimulatedPowerSource()
        XCTAssertFalse(vm.batteryState.isConnectedToPower)
        XCTAssertEqual(vm.activeSelection, .builtin(.silent))

        // Plugging back into AC automatically switches to Max
        vm.toggleSimulatedPowerSource()
        XCTAssertTrue(vm.batteryState.isConnectedToPower)
        XCTAssertEqual(vm.activeSelection, .builtin(.max))

        // Explicitly selecting another preset while plugged in updates the pluggedInSelection rule (no conflict)
        vm.selectPreset(.builtin(.turbo))
        XCTAssertTrue(vm.powerAutomation.isEnabled)
        XCTAssertEqual(vm.powerAutomation.pluggedInSelection, .builtin(.turbo))

        // Dragging manual slider to 0 RPM (Off) automatically pauses Plug-In Auto Mode so there is no UI conflict
        vm.setManualRPM(fanIndex: 0, rpm: 0.0)
        XCTAssertEqual(vm.activeSelection, .manualFixed)
        XCTAssertFalse(vm.powerAutomation.isEnabled)
        XCTAssertTrue(vm.isManualZeroStopActive)
        XCTAssertEqual(vm.averageFanPercentage, 0)
    }

    func testReconcileBatteryStatePreventsChargingOnHoldMismatch() {
        // 1. IOPowerSources lags (`isCharging: false, chargeTime: .paused`) while live SMC reads +21.9 W charging
        let laggingPaused = BatteryStateSnapshot(
            isPresent: true,
            percentage: 92,
            isCharging: false,
            isCharged: false,
            isConnectedToPower: true,
            chargeTime: .paused
        )
        let reconciledCharging = BatteryTelemetryParser.reconcileBatteryState(
            snapshot: laggingPaused,
            signedBatteryWatts: 21.9
        )
        XCTAssertTrue(reconciledCharging.isCharging)
        XCTAssertEqual(reconciledCharging.chargeTime, .calculating)
        XCTAssertEqual(reconciledCharging.summarySubtitle, "Charging · Calculating time until full…")

        // 2. Genuine macOS Optimized Battery Charging hold (0.0 W flowing into battery) stays on hold
        let genuineHold = BatteryTelemetryParser.reconcileBatteryState(
            snapshot: laggingPaused,
            signedBatteryWatts: 0.05
        )
        XCTAssertFalse(genuineHold.isCharging)
        XCTAssertEqual(genuineHold.chargeTime, .paused)
        XCTAssertEqual(genuineHold.summarySubtitle, "Connected to power · Charging on hold")

        // 3. Stale `isCharging: true` while battery is actually discharging (-14.2 W) clears `isCharging`
        let staleCharging = BatteryStateSnapshot(
            isPresent: true,
            percentage: 88,
            isCharging: true,
            isCharged: false,
            isConnectedToPower: false,
            timeToEmptyMinutes: 240,
            chargeTime: .estimated(minutes: 25)
        )
        let reconciledDischarging = BatteryTelemetryParser.reconcileBatteryState(
            snapshot: staleCharging,
            signedBatteryWatts: -14.2
        )
        XCTAssertFalse(reconciledDischarging.isCharging)
        XCTAssertEqual(reconciledDischarging.chargeTime, .unavailable)
    }

    @MainActor
    func testTelemetryPollingIntervalAndScreenSleepSuspension() {
        let suiteName = "com.coolmac.tests.telemetry.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }

        // 1. When UI is closed in Auto mode, desired polling interval is 5.0s for low background power draw
        vm.activeSelection = .builtin(.auto)
        vm.setPopoverVisible(false)
        vm.setDashboardVisible(false)
        XCTAssertFalse(vm.isAnyUIVisible)
        XCTAssertEqual(vm.desiredPollInterval, 5.0, accuracy: 0.001)

        // 1b. When UI is closed with an active non-Auto preset, polling interval is 3.0s
        vm.activeSelection = .builtin(.silent)
        XCTAssertEqual(vm.desiredPollInterval, 3.0, accuracy: 0.001)
        vm.activeSelection = .builtin(.auto)

        // 2. When Popover is visible, polling interval is 1.5s for smooth live telemetry
        vm.setPopoverVisible(true)
        XCTAssertTrue(vm.isAnyUIVisible)
        XCTAssertEqual(vm.desiredPollInterval, 1.5, accuracy: 0.001)
        vm.setPopoverVisible(false)

        // 3. When Dashboard is visible, polling interval is 1.5s
        vm.setDashboardVisible(true)
        XCTAssertTrue(vm.isAnyUIVisible)
        XCTAssertEqual(vm.desiredPollInterval, 1.5, accuracy: 0.001)
        vm.setDashboardVisible(false)

        // 4. Test Display Sleep suspension
        vm.startTelemetry()
        XCTAssertFalse(vm.isScreenSleeping)

        // Post screensDidSleepNotification
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        XCTAssertTrue(vm.isScreenSleeping)

        // Post screensDidWakeNotification
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        XCTAssertFalse(vm.isScreenSleeping)

        // Post system willSleepNotification & didWakeNotification
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        XCTAssertTrue(vm.isScreenSleeping)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        XCTAssertFalse(vm.isScreenSleeping)
    }

    func testBatteryQuadTelemetrySnapshotUsesStrictlyRealHistoryWithoutSyntheticCurves() {
        let now = Date()
        let battery = BatteryStateSnapshot(percentage: 18, isCharging: false, isConnectedToPower: false, timeToEmptyMinutes: 95)
        let power = PowerTelemetrySnapshot(systemWatts: 22.5, adapterInputWatts: 0, readAt: now)
        let health = BatteryHealthSnapshot(maximumCapacityPercent: 89.0, healthPercent: 89.0, temperatureCelsius: 31.4)

        // With empty history, only the single real live point is returned (never 72 synthetic points)
        let emptySnap = BatteryQuadTelemetrySnapshot.resolve(
            history: [],
            battery: battery,
            power: power,
            health: health,
            batteryTemperature: 31.4,
            range: .fifteenMinutes,
            now: now
        )
        XCTAssertEqual(emptySnap.points.count, 1)
        XCTAssertFalse(emptySnap.hasSufficientHistory)
        XCTAssertEqual(emptySnap.points[0].batteryPercentage, 18.0, accuracy: 0.01)
        XCTAssertEqual(emptySnap.points[0].temperatureCelsius, 31.4, accuracy: 0.01)
        XCTAssertEqual(emptySnap.points[0].powerWatts, 22.5, accuracy: 0.01)
        XCTAssertEqual(emptySnap.points[0].maximumCapacityPercent, 89.0, accuracy: 0.01)
        XCTAssertEqual(emptySnap.averagePowerWatts, 22.5, accuracy: 0.01)

        // With real recorded samples, exact timestamps and values are preserved with zero fake plateaus
        let h1 = PowerHistoryPoint(timestamp: now.addingTimeInterval(-300), inputWatts: 0, systemWatts: 18.0, batteryWatts: -18.0, displayWatts: 3.0, batteryPercentage: 21.0, batteryTemperatureCelsius: 30.8, maximumCapacityPercent: 89.0, isCharging: false)
        let h2 = PowerHistoryPoint(timestamp: now.addingTimeInterval(-120), inputWatts: 0, systemWatts: 24.0, batteryWatts: -24.0, displayWatts: 3.5, batteryPercentage: 19.0, batteryTemperatureCelsius: 31.1, maximumCapacityPercent: 89.0, isCharging: false)
        let liveSnap = BatteryQuadTelemetrySnapshot.resolve(
            history: [h1, h2],
            battery: battery,
            power: power,
            health: health,
            batteryTemperature: 31.4,
            range: .fifteenMinutes,
            now: now
        )
        XCTAssertEqual(liveSnap.points.count, 3)
        XCTAssertTrue(liveSnap.hasSufficientHistory)
        XCTAssertEqual(liveSnap.points[0].batteryPercentage, 21.0, accuracy: 0.01)
        XCTAssertEqual(liveSnap.points[1].batteryPercentage, 19.0, accuracy: 0.01)
        XCTAssertEqual(liveSnap.points[2].batteryPercentage, 18.0, accuracy: 0.01)
        XCTAssertEqual(liveSnap.averagePowerWatts, (18.0 + 24.0 + 22.5) / 3.0, accuracy: 0.05)
    }

    @MainActor
    func testDashboardOcclusionHandlingAndNonRestorableWindow() {
        let suiteName = "com.coolmac.tests.dashboard.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }

        let controller = DashboardWindowController(viewModel: vm)
        controller.show(section: .menuBar)
        XCTAssertEqual(vm.selectedDashboardSection, .menuBar)
        XCTAssertTrue(vm.isDashboardVisible)

        // Verify window is non-restorable to prevent ghost launch on reboot
        let openWindows = NSApplication.shared.windows.filter { $0.title == "CoolMac" || $0.title == "CoolMac Settings" }
        for win in openWindows {
            XCTAssertFalse(win.isRestorable, "Dashboard window must have isRestorable == false")
        }

        // Test window occlusion notification updates visibility
        // Miniaturize sets dashboard visible to false
        controller.windowDidMiniaturize(Notification(name: NSWindow.didMiniaturizeNotification))
        XCTAssertFalse(vm.isDashboardVisible)

        // Deminiaturize restores
        controller.windowDidDeminiaturize(Notification(name: NSWindow.didDeminiaturizeNotification))
        XCTAssertTrue(vm.isDashboardVisible)

        // Close window sets visible to false
        controller.windowWillClose(Notification(name: NSWindow.willCloseNotification))
        XCTAssertFalse(vm.isDashboardVisible)
    }

    @MainActor
    func testBackgroundWatchdogRecoveryWhenTrippedAndClosedUI() {
        let suiteName = "com.coolmac.tests.watchdog.recovery.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }

        vm.isSimulatedMode = true
        vm.setPopoverVisible(false)
        vm.setDashboardVisible(false)
        XCTAssertFalse(vm.isAnyUIVisible)

        // Configure menu bar to not request temps so background thermals depend on override/tripped state
        vm.updateMenuBarSettings(MenuBarDisplaySettings(
            showIcon: true,
            showPercentage: false,
            showRPM: false,
            showCPUTemp: false,
            showGPUTemp: false,
            showPowerWatts: false,
            showBatteryPercent: false
        ))

        // Trip the watchdog with manual override at critical temp
        vm.selectPreset(.manualFixed)
        vm.cpuTemperature = 96.5
        vm.checkSafetyWatchdog()

        XCTAssertTrue(vm.isSafetyTripped)
        XCTAssertEqual(vm.activeSelection, .builtin(.auto))
        XCTAssertNotNil(vm.safetyMessage)

        // In the background with UI closed and activeSelection now Auto,
        // isSafetyTripped MUST keep background thermals active until cooled!
        vm.cpuTemperature = 78.0
        vm.checkSafetyWatchdog()

        XCTAssertFalse(vm.isSafetyTripped, "Watchdog must clear tripped state once temperature cools below 88°C")
        XCTAssertNil(vm.safetyMessage)
    }

    @MainActor
    func testStatusBarItemButtonClickAndPopoverToggle() throws {
        let suiteName = "com.coolmac.tests.statusbar.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true

        var openedDashboardSection: DashboardSection?
        let statusController = StatusBarController(viewModel: vm) { section in
            openedDashboardSection = section
        }
        defer {
            _ = openedDashboardSection
            statusController.invalidate()
        }

        // 1. Verify status button configuration
        guard let button = statusController.statusItemButton else {
            XCTFail("Status bar button should be available")
            return
        }
        XCTAssertTrue(button.target === statusController, "Button target must be StatusBarController")
        XCTAssertNotNil(button.action, "Button action must be configured")

        // 2. Verify button window is present and visible (not ordered out or closed)
        guard let buttonWindow = button.window else {
            XCTFail("Status button must be embedded in an NSStatusBarWindow")
            return
        }
        XCTAssertTrue(buttonWindow.isVisible, "Status item window must remain visible")

        // 3. Verify ghost window cleanup does not close status bar window
        let typeName = String(describing: type(of: buttonWindow))
        XCTAssertTrue(typeName.contains("StatusBar"), "Window must be an NSStatusBarWindow")

        // Run the window filter logic used in AppDelegate
        let allowedWindows: [NSWindow?] = [nil, statusController.statusItemButton?.window]
        for win in NSApplication.shared.windows {
            let winTypeName = String(describing: type(of: win))
            guard !winTypeName.contains("StatusBar"),
                  !winTypeName.contains("Popover"),
                  !allowedWindows.contains(where: { $0 === win }) else {
                continue
            }
            if win.title == "CoolMac Settings" || (winTypeName.contains("SwiftUI") && win.frame.size.width <= 1.0) {
                win.isRestorable = false
                win.orderOut(nil)
                win.close()
            }
        }
        XCTAssertTrue(buttonWindow.isVisible, "Status button window must not be closed by ghost window cleanup")

        // 4. Test popover toggle show & close
        XCTAssertFalse(statusController.isPopoverShown)
        XCTAssertFalse(vm.isPopoverVisible)

        statusController.togglePopover()
        XCTAssertTrue(statusController.isPopoverShown, "Calling togglePopover() when closed should show popover")
        XCTAssertTrue(vm.isPopoverVisible)

        statusController.togglePopover()
        XCTAssertFalse(statusController.isPopoverShown, "Calling togglePopover() when shown should close popover")

        // 5. Direct show & close
        statusController.showPopover()
        XCTAssertTrue(statusController.isPopoverShown)
        statusController.closePopover()
        XCTAssertFalse(statusController.isPopoverShown)

        // 6. Test target-action performClick dispatch
        button.performClick(nil)
        XCTAssertTrue(statusController.isPopoverShown, "performClick on button should present popover")
        XCTAssertTrue(vm.isPopoverVisible)
        button.performClick(nil)
        XCTAssertFalse(statusController.isPopoverShown, "performClick again should dismiss popover")
        XCTAssertFalse(vm.isPopoverVisible)

        // 7. Verify rapid consecutive toggles (zero dropped clicks)
        button.performClick(nil)
        XCTAssertTrue(statusController.isPopoverShown)
        button.performClick(nil)
        XCTAssertFalse(statusController.isPopoverShown)
        button.performClick(nil)
        XCTAssertTrue(statusController.isPopoverShown)
        button.performClick(nil)
        XCTAssertFalse(statusController.isPopoverShown)
    }

    @MainActor
    func testStatusBarItemMouseEventToggleAndTransientDismissal() throws {
        let suiteName = "com.coolmac.tests.statusbar.mouse.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true

        let statusController = StatusBarController(viewModel: vm) { _ in }
        defer { statusController.invalidate() }

        guard let button = statusController.statusItemButton else {
            XCTFail("Status button must exist")
            return
        }

        func postClickOnStatusButton() {
            button.performClick(nil)
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        // Test 1: Popover is initially closed. Click 1 opens and stays open.
        XCTAssertFalse(statusController.isPopoverShown)
        postClickOnStatusButton()
        XCTAssertTrue(statusController.isPopoverShown, "Click 1 on closed status item must open the popover")
        XCTAssertTrue(vm.isPopoverVisible)

        // Test 2: Popover is open. Click 2 on status item closes it stably (does not bounce back open).
        postClickOnStatusButton()
        XCTAssertFalse(statusController.isPopoverShown, "Click 2 on open status item must cleanly close the popover")
        XCTAssertFalse(vm.isPopoverVisible)

        // Test 3: Click 3 on closed status item reopens the popover.
        postClickOnStatusButton()
        XCTAssertTrue(statusController.isPopoverShown, "Click 3 on closed status item must reopen the popover")
        XCTAssertTrue(vm.isPopoverVisible)

        // Test 4: Transient dismissal by clicking outside
        statusController.closePopover()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))

        XCTAssertFalse(statusController.isPopoverShown, "Clicking outside must dismiss transient popover")
        XCTAssertFalse(vm.isPopoverVisible)

        // Test 5: Clicking status item after outside dismissal opens it cleanly
        postClickOnStatusButton()
        XCTAssertTrue(statusController.isPopoverShown, "Clicking status item after outside dismissal must open cleanly")
        XCTAssertTrue(vm.isPopoverVisible)

        // Test 6: Verify delegate popoverShouldClose integration
        statusController.showPopover()
        XCTAssertTrue(statusController.isPopoverShown)
        XCTAssertTrue(statusController.popoverShouldClose(NSPopover()), "popoverShouldClose must return true")
        statusController.closePopover()
        XCTAssertFalse(statusController.isPopoverShown)

        // Test 7: Verify rapid consecutive toggles (zero dropped clicks)
        postClickOnStatusButton()
        XCTAssertTrue(statusController.isPopoverShown)
        postClickOnStatusButton()
        XCTAssertFalse(statusController.isPopoverShown)
        postClickOnStatusButton()
        XCTAssertTrue(statusController.isPopoverShown)
        postClickOnStatusButton()
        XCTAssertFalse(statusController.isPopoverShown)

        // Test 8: Simulate real macOS transient dismissal on status button click
        // When popover is shown and user clicks status button:
        // AppKit invokes popoverShouldClose while mouse is down on button.
        statusController.showPopover()
        XCTAssertTrue(statusController.isPopoverShown)

        // Synthesize an event targeting button window (simulating mouse down on status item)
        let buttonCenterInWindow = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        let clickEvent = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: buttonCenterInWindow,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: button.window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1.0
        )
        // Verify hit test on button
        XCTAssertTrue(statusController.isClickOnStatusButton(event: clickEvent))

        // Notify delegate that outside click occurred on status item
        let shouldClose = statusController.notifyPopoverShouldClose(event: clickEvent)
        XCTAssertTrue(shouldClose)

        // In real macOS, AppKit closes the popover on mouse down
        statusController.closePopover()
        XCTAssertFalse(statusController.isPopoverShown)

        // Now mouse-up arrives at button. It should consume the close and NOT reopen.
        button.performClick(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertFalse(statusController.isPopoverShown, "Status button mouse-up following status button close must not reopen popover")

        // Next user click cleanly re-opens
        button.performClick(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(statusController.isPopoverShown, "Subsequent user click must cleanly open the popover")

        // Test 9: Verify secondary click gesture recognizer is attached for right-click context menu
        let hasSecondaryGR = button.gestureRecognizers.contains { gr in
            if let clickGR = gr as? NSClickGestureRecognizer {
                return clickGR.buttonMask == 0x2
            }
            return false
        }
        XCTAssertTrue(hasSecondaryGR, "Status button must have NSClickGestureRecognizer configured with buttonMask == 0x2 for right clicks")

        // Test 10: Outside click on desktop does NOT mark status button close
        let desktopClickEvent = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: NSPoint(x: 9999, y: 9999),
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 99999,
            context: nil,
            eventNumber: 5,
            clickCount: 1,
            pressure: 1.0
        )
        XCTAssertFalse(statusController.isClickOnStatusButton(event: desktopClickEvent), "Click on distant desktop must not hit-test as status button")
        statusController.closePopover()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertFalse(statusController.isPopoverShown)

        // Immediate click on button opens cleanly after outside click
        button.performClick(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(statusController.isPopoverShown, "Click on status item following desktop dismissal must open popover immediately")
    }

    @MainActor
    func testStatusBarItemConsistentTypographyAndNoScaleDistortion() throws {
        let suiteName = "com.coolmac.tests.statusbar.typography.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true

        let statusController = StatusBarController(viewModel: vm) { _ in }
        defer { statusController.invalidate() }

        guard let button = statusController.statusItemButton else {
            XCTFail("Status button must exist")
            return
        }

        // 1. Verify compression resistance and hugging priorities prevent menu bar squeezing
        XCTAssertEqual(
            button.contentCompressionResistancePriority(for: .horizontal),
            .required,
            "Status bar button must have .required horizontal compression resistance to prevent text truncation/tightening"
        )
        XCTAssertEqual(
            button.contentCompressionResistancePriority(for: .vertical),
            .required,
            "Status bar button must have .required vertical compression resistance"
        )
        XCTAssertEqual(
            button.contentHuggingPriority(for: .horizontal),
            .defaultLow,
            "Status bar button must allow menu bar container width/padding without shifting the highlight pill"
        )
        XCTAssertEqual(
            button.contentHuggingPriority(for: .vertical),
            .defaultLow,
            "Status bar button must allow menu bar container vertical centering"
        )
        XCTAssertEqual(button.lineBreakMode, .byClipping, "Status bar button must use .byClipping to prevent word wrapping")
        XCTAssertFalse(button.wantsLayer, "Status bar button must not force layer backing")

        // 2. Verify button layer transform is identity (never scaled down to 0.9)
        let initialTransform = button.layer?.transform ?? CATransform3DIdentity
        XCTAssertTrue(CATransform3DIsIdentity(initialTransform), "Initial layer transform must be identity")

        // 3. Test clicking does not scale down the button layer
        button.performClick(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        let afterClickTransform = button.layer?.transform ?? CATransform3DIdentity
        XCTAssertTrue(CATransform3DIsIdentity(afterClickTransform), "Layer transform must remain identity after click (no 0.9x shrinking)")
        statusController.closePopover()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))

        // 4. Verify typography across distinct label and icon configurations
        struct TypographyTestCase {
            var name: String
            var configure: (inout MenuBarDisplaySettings) -> Void
            var expectsText: Bool
        }

        let testCases: [TypographyTestCase] = [
            TypographyTestCase(name: "Fan% only", configure: { s in
                s.showIcon = true
                s.showPercentage = true
                s.showRPM = false
                s.showCPUTemp = false
                s.showGPUTemp = false
                s.showPowerWatts = false
                s.showBatteryPercent = false
            }, expectsText: true),
            TypographyTestCase(name: "Fan% and Power Watts", configure: { s in
                s.showIcon = true
                s.showPercentage = true
                s.showRPM = false
                s.showCPUTemp = false
                s.showGPUTemp = false
                s.showPowerWatts = true
                s.showBatteryPercent = false
            }, expectsText: true),
            TypographyTestCase(name: "Fan% + Power + Battery", configure: { s in
                s.showIcon = true
                s.showPercentage = true
                s.showRPM = false
                s.showCPUTemp = false
                s.showGPUTemp = false
                s.showPowerWatts = true
                s.showBatteryPercent = true
            }, expectsText: true),
            TypographyTestCase(name: "Full long label metrics", configure: { s in
                s.showIcon = true
                s.showPercentage = true
                s.showRPM = true
                s.showCPUTemp = true
                s.showGPUTemp = true
                s.showPowerWatts = true
                s.showBatteryPercent = true
            }, expectsText: true),
            TypographyTestCase(name: "No icon, text only", configure: { s in
                s.showIcon = false
                s.showPercentage = true
                s.showRPM = false
                s.showCPUTemp = false
                s.showGPUTemp = false
                s.showPowerWatts = true
                s.showBatteryPercent = false
            }, expectsText: true),
            TypographyTestCase(name: "No icon, empty metrics (sanitized to icon-only)", configure: { s in
                s.showIcon = false
                s.showPercentage = false
                s.showRPM = false
                s.showCPUTemp = false
                s.showGPUTemp = false
                s.showPowerWatts = false
                s.showBatteryPercent = false
            }, expectsText: false),
            TypographyTestCase(name: "Icon only, empty metrics", configure: { s in
                s.showIcon = true
                s.showPercentage = false
                s.showRPM = false
                s.showCPUTemp = false
                s.showGPUTemp = false
                s.showPowerWatts = false
                s.showBatteryPercent = false
            }, expectsText: false)
        ]

        for tc in testCases {
            var s = vm.menuBarSettings
            tc.configure(&s)
            vm.updateMenuBarSettings(s)
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))

            if tc.expectsText {
                let attrTitle = button.attributedTitle
                XCTAssertGreaterThan(attrTitle.length, 0, "Attributed title should not be empty for \(tc.name)")

                var effectiveRange = NSRange(location: 0, length: 0)
                let font = attrTitle.attribute(.font, at: 0, effectiveRange: &effectiveRange) as? NSFont
                XCTAssertNotNil(font, "Font must be present in attributed title for \(tc.name)")
                XCTAssertEqual(font?.pointSize ?? 0, 12.5, accuracy: 0.01, "Font size must remain consistently 12.5pt for \(tc.name)")

                let paragraphStyle = attrTitle.attribute(.paragraphStyle, at: 0, effectiveRange: &effectiveRange) as? NSParagraphStyle
                XCTAssertNotNil(paragraphStyle, "Paragraph style must be present in attributed title for \(tc.name)")
                XCTAssertFalse(
                    paragraphStyle?.allowsDefaultTighteningForTruncation ?? true,
                    "Tightening for truncation must be disabled to prevent glyph squishing for \(tc.name)"
                )
                XCTAssertEqual(
                    paragraphStyle?.lineBreakMode,
                    .byClipping,
                    "Line break mode in paragraph style must be .byClipping for \(tc.name)"
                )

                XCTAssertEqual(button.font?.pointSize ?? 0, 12.5, accuracy: 0.01)
                XCTAssertEqual(button.lineBreakMode, .byClipping)

                if let cell = button.cell as? NSButtonCell {
                    XCTAssertFalse(cell.wraps, "Cell must not wrap for \(tc.name)")
                    XCTAssertTrue(cell.isScrollable, "Cell must be single-line scrollable for \(tc.name)")
                    XCTAssertEqual(cell.lineBreakMode, .byClipping, "Cell lineBreakMode must be .byClipping for \(tc.name)")
                    XCTAssertEqual(cell.font?.pointSize ?? 0, 12.5, accuracy: 0.01, "Cell font size must be 12.5 for \(tc.name)")
                }

                let baselineOffset = attrTitle.attribute(.baselineOffset, at: 0, effectiveRange: &effectiveRange) as? CGFloat ?? 0
                XCTAssertEqual(baselineOffset, 0, accuracy: 0.01, "Baseline offset must remain zero for \(tc.name)")
                XCTAssertEqual(paragraphStyle?.minimumLineHeight ?? 0, 12.5, accuracy: 0.01, "Minimum line height must be 12.5 for \(tc.name)")
                XCTAssertEqual(paragraphStyle?.maximumLineHeight ?? 0, 12.5, accuracy: 0.01, "Maximum line height must be 12.5 for \(tc.name)")
            } else {
                XCTAssertEqual(button.attributedTitle.length, 0, "Attributed title must be empty for \(tc.name)")
                XCTAssertEqual(button.title, "", "Plain title must be empty for \(tc.name)")
                XCTAssertEqual(button.imagePosition, .imageOnly, "Button image position must be imageOnly for \(tc.name)")
            }

            let transform = button.layer?.transform ?? CATransform3DIdentity
            XCTAssertTrue(CATransform3DIsIdentity(transform), "Layer transform must remain identity for \(tc.name)")
        }

        // 5. Test display parameter change notification does not distort layout
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        let afterScreenParamTransform = button.layer?.transform ?? CATransform3DIdentity
        XCTAssertTrue(CATransform3DIsIdentity(afterScreenParamTransform), "Layer transform must remain identity after screen parameter change")

        // 6. Test popover presentation and dismissal maintains transform identity and font locking
        statusController.showPopover()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(CATransform3DIsIdentity(button.layer?.transform ?? CATransform3DIdentity), "Transform must remain identity while popover is shown")

        statusController.closePopover()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(CATransform3DIsIdentity(button.layer?.transform ?? CATransform3DIdentity), "Transform must remain identity after popover is closed")

        // 7. Test rapid alternating telemetry values (e.g. 34W vs 30W) maintains rock-solid font metrics
        var alternatingSettings = vm.menuBarSettings
        alternatingSettings.showPercentage = true
        alternatingSettings.showPowerWatts = true
        alternatingSettings.showBatteryPercent = true
        vm.updateMenuBarSettings(alternatingSettings)

        for watts in [34.0, 30.0, 34.0, 30.0] {
            vm.powerTelemetry.systemWatts = watts
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))

            let currentAttr = button.attributedTitle
            XCTAssertGreaterThan(currentAttr.length, 0)
            let f = currentAttr.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            XCTAssertEqual(f?.pointSize ?? 0, 12.5, accuracy: 0.01)
            XCTAssertTrue(CATransform3DIsIdentity(button.layer?.transform ?? CATransform3DIdentity))
        }
    }

    @MainActor
    func testPopoverPrewarmingAndInstantTelemetrySynchronization() throws {
        let suiteName = "com.coolmac.tests.prewarm.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let vm = FanViewModel(autoStartTelemetry: false, presetManager: FanPresetManager(userDefaults: isolatedDefaults))
        defer { vm.stopTelemetry() }
        vm.isSimulatedMode = true
        FanSimulationService.shared.setSimulatedBatteryPercentage(77.0)
        FanSimulationService.shared.setSimulatedBatteryTemperature(31.5)

        // 1. Initial pre-warming synchronizes telemetry and slider values
        vm.prewarmTelemetryForPopover()
        XCTAssertFalse(vm.fans.isEmpty, "Fans must be populated after pre-warming")

        if let firstFan = vm.fans.first {
            let sliderVal = vm.sliderRPM(for: firstFan)
            XCTAssertGreaterThanOrEqual(sliderVal, Double(firstFan.minRPM))
            XCTAssertLessThanOrEqual(sliderVal, Double(firstFan.maxRPM))
        }

        // 2. StatusBarController integration and mouseEntered hover pre-warming
        var openedDashboardSection: DashboardSection?
        let statusController = StatusBarController(viewModel: vm) { section in
            openedDashboardSection = section
        }
        defer {
            _ = openedDashboardSection
            statusController.invalidate()
        }

        guard let hoverEvent = NSEvent.enterExitEvent(
            with: .mouseEntered,
            location: .zero,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0,
            context: nil,
            eventNumber: 1,
            trackingNumber: 1,
            userData: nil
        ) else {
            XCTFail("Failed to create hover NSEvent")
            return
        }
        statusController.mouseEntered(with: hoverEvent)
        XCTAssertFalse(vm.fans.isEmpty)

        // 3. showPopover() pre-warms before creating MenuBarPopupView
        statusController.showPopover()
        XCTAssertTrue(statusController.isPopoverShown)
        XCTAssertTrue(vm.isPopoverVisible)

        // Verify values are already synchronized
        if let firstFan = vm.fans.first {
            let sliderVal = vm.sliderRPM(for: firstFan)
            XCTAssertGreaterThanOrEqual(sliderVal, Double(firstFan.minRPM))
        }

        // 4. PanelCapsuleSlider instantiation with animateExternalChanges: false
        var testValue: Double = 2500.0
        let binding = Binding<Double>(
            get: { testValue },
            set: { testValue = $0 }
        )
        let slider = PanelCapsuleSlider(
            value: binding,
            in: 0.0...6800.0,
            detentValue: 2000.0,
            leadingSymbol: "fanblades.fill",
            tint: .teal,
            animateExternalChanges: false
        )
        let hosting = NSHostingController(rootView: slider)
        hosting.view.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(hosting.view.fittingSize.height, 0)

        statusController.closePopover()
        XCTAssertFalse(statusController.isPopoverShown)
        XCTAssertFalse(vm.isPopoverVisible)
    }

    @MainActor
    func testLaunchAtLoginServiceSMAppServiceAndLaunchAgentFallback() throws {
        final class MockLaunchAtLoginBackend: LaunchAtLoginBackend, @unchecked Sendable {
            var isBundledApp: Bool = true
            var bundlePath: String = "/Applications/CoolMac.app"
            var bundleIdentifier: String = "com.coolmac.MacFanController"
            let launchAgentPlistURL: URL
            var currentSMStatus: SMAppService.Status = .notRegistered
            var shouldThrowOnRegister: Bool = false
            var shouldThrowOnUnregister: Bool = false
            var registerCalls: Int = 0
            var unregisterCalls: Int = 0
            var openSettingsCalls: Int = 0

            init(plistURL: URL) {
                self.launchAgentPlistURL = plistURL
            }

            func smAppServiceStatus() -> SMAppService.Status {
                currentSMStatus
            }

            func registerSMAppService() throws {
                registerCalls += 1
                if shouldThrowOnRegister {
                    throw NSError(domain: "SMAppServiceErrorDomain", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ad-hoc signature rejected"])
                }
                currentSMStatus = .enabled
            }

            func unregisterSMAppService() throws {
                unregisterCalls += 1
                if shouldThrowOnUnregister {
                    throw NSError(domain: "SMAppServiceErrorDomain", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unregister failed"])
                }
                currentSMStatus = .notRegistered
            }

            @MainActor
            func openSystemLoginItemsSettings() {
                openSettingsCalls += 1
            }
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coolmac-login-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let plistURL = tempDir.appendingPathComponent("LaunchAgents/com.coolmac.MacFanController.plist")

        let backend = MockLaunchAtLoginBackend(plistURL: plistURL)
        let service = LaunchAtLoginService(backend: backend, observeAppActivation: false)

        // 1. Initial state is disabled
        XCTAssertEqual(service.status, .disabled)
        XCTAssertFalse(service.isEnabled)

        // 2. Enabling with working SMAppService succeeds without creating a fallback LaunchAgent
        XCTAssertTrue(service.setEnabled(true))
        XCTAssertEqual(backend.registerCalls, 1)
        XCTAssertEqual(service.status, .enabled)
        XCTAssertTrue(service.isEnabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: plistURL.path))

        // 3. Disabling unregisters SMAppService
        XCTAssertTrue(service.setEnabled(false))
        XCTAssertEqual(backend.unregisterCalls, 1)
        XCTAssertEqual(service.status, .disabled)
        XCTAssertFalse(service.isEnabled)

        // 4. Requires approval state is reflected and opens system settings
        backend.currentSMStatus = .requiresApproval
        service.refreshStatus()
        XCTAssertEqual(service.status, .requiresApproval)
        XCTAssertTrue(service.requiresApproval)
        XCTAssertTrue(service.isEnabled)
        service.openSystemLoginItemsSettings()
        XCTAssertEqual(backend.openSettingsCalls, 1)

        // 5. Fallback to user LaunchAgent plist when SMAppService rejects registration
        backend.currentSMStatus = .notRegistered
        backend.shouldThrowOnRegister = true
        service.refreshStatus()
        XCTAssertTrue(service.setEnabled(true))
        XCTAssertEqual(service.status, .enabledViaLaunchAgent)
        XCTAssertTrue(service.isEnabled)
        XCTAssertTrue(FileManager.default.fileExists(atPath: plistURL.path))

        let data = try Data(contentsOf: plistURL)
        let dict = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(dict["Label"] as? String, "com.coolmac.MacFanController")
        XCTAssertEqual(dict["RunAtLoad"] as? Bool, true)
        XCTAssertEqual(dict["ProgramArguments"] as? [String], ["/usr/bin/open", "-a", "/Applications/CoolMac.app"])

        // 6. Relocation updates LaunchAgent bundle path on launch refresh
        backend.bundlePath = "/Users/marco/Applications/CoolMac.app"
        service.refreshOnLaunch()
        let updatedData = try Data(contentsOf: plistURL)
        let updatedDict = try XCTUnwrap(PropertyListSerialization.propertyList(from: updatedData, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(updatedDict["ProgramArguments"] as? [String], ["/usr/bin/open", "-a", "/Users/marco/Applications/CoolMac.app"])

        // 7. Disabling deletes fallback LaunchAgent plist
        XCTAssertTrue(service.setEnabled(false))
        XCTAssertEqual(service.status, .disabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: plistURL.path))

        // 8. Unbundled execution refuses gracefully without writing plist
        backend.isBundledApp = false
        XCTAssertFalse(service.setEnabled(true))
        XCTAssertNotNil(service.lastErrorMessage)
        XCTAssertEqual(service.status, .disabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: plistURL.path))
    }

    func testEDIDParserAndDDCPacketCodec() {
        // Construct a valid 128-byte EDID with Vendor 0x2163, Model 0x2724, Serial 0x12345678, Name "G27M2Pro"
        var edid = [UInt8](repeating: 0, count: 128)
        let header: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        for (i, b) in header.enumerated() { edid[i] = b }
        edid[8] = 0x21
        edid[9] = 0x63
        edid[10] = 0x24
        edid[11] = 0x27
        edid[12] = 0x78
        edid[13] = 0x56
        edid[14] = 0x34
        edid[15] = 0x12
        // Descriptor block 0 at offset 54: tag 0xFC (Monitor Name)
        edid[54] = 0x00; edid[55] = 0x00; edid[56] = 0x00; edid[57] = 0xFC; edid[58] = 0x00
        let nameBytes = Array("G27M2Pro\n    ".utf8)
        for (i, b) in nameBytes.prefix(13).enumerated() { edid[59 + i] = b }
        let sum = edid[0..<127].reduce(0) { $0 + Int($1) }
        edid[127] = UInt8((256 - (sum & 0xFF)) & 0xFF)

        let parsed = EDIDParser.parse(edid)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.vendorID, 0x2163)
        XCTAssertEqual(parsed?.modelID, 0x2724)
        XCTAssertEqual(parsed?.serialNumber, 0x12345678)
        XCTAssertEqual(parsed?.monitorName, "G27M2Pro")

        // Corrupted checksum & short/bad header must fail
        var badChecksum = edid
        badChecksum[127] &+= 1
        XCTAssertNil(EDIDParser.parse(badChecksum))
        XCTAssertNil(EDIDParser.parse(Array(edid.prefix(64))))
        var badHeader = edid
        badHeader[0] = 0x01
        XCTAssertNil(EDIDParser.parse(badHeader))

        // DDC Get/Set VCP packets
        let getBrightness = DDCPacketCodec.buildGetVCPPacket(vcp: DDCVCPCode.brightness.rawValue)
        XCTAssertEqual(getBrightness, [0x82, 0x01, 0x10, 0x6E ^ 0x51 ^ 0x82 ^ 0x01 ^ 0x10])

        let setBrightness = DDCPacketCodec.buildSetVCPPacket(vcp: DDCVCPCode.brightness.rawValue, value: 75)
        XCTAssertEqual(setBrightness.count, 6)
        XCTAssertEqual(setBrightness[2], 0x10)
        XCTAssertEqual(setBrightness[3], 0x00)
        XCTAssertEqual(setBrightness[4], 75)

        // Real hardware reply for VCP 0x10 (brightness = 20 / 100)
        let reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x14, 0xD4]
        let decoded = DDCPacketCodec.parseGetVCPReply(reply, expectedVCP: 0x10)
        XCTAssertEqual(decoded?.currentValue, 20)
        XCTAssertEqual(decoded?.maxValue, 100)

        // Reject wrong VCP, error flag, or bad checksum
        XCTAssertNil(DDCPacketCodec.parseGetVCPReply(reply, expectedVCP: 0x12))
        var errReply = reply
        errReply[3] = 0x01
        XCTAssertNil(DDCPacketCodec.parseGetVCPReply(errReply, expectedVCP: 0x10))
        var badReplyChk = reply
        badReplyChk[10] ^= 0xFF
        XCTAssertNil(DDCPacketCodec.parseGetVCPReply(badReplyChk, expectedVCP: 0x10))
        XCTAssertNil(DDCPacketCodec.parseGetVCPReply([0x6E, 0x88], expectedVCP: 0x10))
    }

    func testDisplayGammaMathAndResolutionGrouping() {
        let neutral = DisplayGammaMath.makeTables(softwareBrightness: 1.0, colorWarmth: 0.0)
        XCTAssertEqual(neutral.red.count, 256)
        XCTAssertEqual(neutral.red.first ?? -1, 0.0, accuracy: 0.0001)
        XCTAssertEqual(neutral.red.last ?? -1, 1.0, accuracy: 0.0001)
        XCTAssertEqual(neutral.blue.last ?? -1, 1.0, accuracy: 0.0001)

        let dimmedWarm = DisplayGammaMath.makeTables(softwareBrightness: 0.5, colorWarmth: 1.0)
        XCTAssertEqual(dimmedWarm.red.last ?? -1, 0.5, accuracy: 0.001)
        XCTAssertLessThan(dimmedWarm.green.last ?? 1.0, dimmedWarm.red.last ?? 0.0)
        XCTAssertLessThan(dimmedWarm.blue.last ?? 1.0, dimmedWarm.green.last ?? 0.0)

        // Clamping NaN/negative inputs
        let clamped = DisplayGammaMath.makeTables(softwareBrightness: .nan, colorWarmth: -5.0)
        XCTAssertEqual(clamped.red.last ?? -1, 1.0, accuracy: 0.001)

        // Resolution grouping & sorting
        let modes = [
            DisplayModeDescriptor(
                modeNumber: 1, logicalWidth: 1920, logicalHeight: 1080,
                pixelWidth: 3840, pixelHeight: 2160, refreshRate: 60.0, isHiDPI: true
            ),
            DisplayModeDescriptor(
                modeNumber: 2, logicalWidth: 1920, logicalHeight: 1080,
                pixelWidth: 3840, pixelHeight: 2160, refreshRate: 144.0, isHiDPI: true
            ),
            DisplayModeDescriptor(
                modeNumber: 3, logicalWidth: 1920, logicalHeight: 1080,
                pixelWidth: 1920, pixelHeight: 1080, refreshRate: 144.0, isHiDPI: false
            ),
            DisplayModeDescriptor(
                modeNumber: 4, logicalWidth: 2560, logicalHeight: 1440,
                pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: false
            )
        ]
        let grouped = DisplayModeService.groupResolutionOptions(from: modes)
        XCTAssertEqual(grouped.count, 3)
        XCTAssertEqual(grouped[0].logicalWidth, 2560)
        XCTAssertEqual(grouped[1].logicalWidth, 1920)
        XCTAssertTrue(grouped[1].isHiDPI)
        XCTAssertEqual(grouped[1].modes.map { Int($0.refreshRate) }, [144, 60])
        XCTAssertFalse(grouped[2].isHiDPI)
        XCTAssertEqual(modes[0].aspectRatioLabel, "16:9")

        // Virtual display mode pair generation
        let pairs = VirtualDisplayService.candidateModePairs(maxWidth: 3840, maxHeight: 2160, hiDPI: true)
        XCTAssertTrue(pairs.contains(where: { $0.width == 3840 && $0.height == 2160 }))
        XCTAssertTrue(pairs.contains(where: { $0.width == 1920 && $0.height == 1080 }))
        XCTAssertTrue(pairs.contains(where: { $0.width == 2560 && $0.height == 1440 }))
    }

    @MainActor
    func testDisplayControlManagerBrightnessDDCXDRVirtualAndMirroring() {
        final class MockDisplayBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var nativeBrightnessCalls: [(CGDirectDisplayID, Double)] = []
            var ddcWrites: [(CGDirectDisplayID, DDCVCPCode, UInt16)] = []
            var appliedModes: [(CGDirectDisplayID, DisplayModeDescriptor)] = []
            var mirrorCalls: [(CGDirectDisplayID, CGDirectDisplayID?)] = []
            var mainDisplayCalls: [CGDirectDisplayID] = []
            var gammaCalls: [(CGDirectDisplayID, DisplayPerScreenSettings)] = []
            var restoreColorCalls: Int = 0
            var xdrCalls: [(CGDirectDisplayID, Bool, Double)] = []
            var disableAllXDRCalls: Int = 0
            var sleepPausedCalls: [Bool] = []
            var activeVirtuals: [UUID: CGDirectDisplayID] = [:]
            var disableAllVirtualCalls: Int = 0
            private var nextVirtualID: CGDirectDisplayID = 900

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                var list: [ManagedDisplayInfo] = [
                    ManagedDisplayInfo(
                        id: 1,
                        name: "Built-in Retina XDR",
                        vendorID: 0x0610,
                        modelID: 0xA04E,
                        serialNumber: 1,
                        isBuiltIn: true,
                        isMain: true,
                        logicalWidth: 1800,
                        logicalHeight: 1169,
                        pixelWidth: 3600,
                        pixelHeight: 2338,
                        refreshRate: 120.0,
                        isHiDPI: true,
                        backingScaleFactor: 2.0,
                        supportsNativeBrightness: true,
                        supportsDDC: false,
                        supportsXDRBoost: true,
                        currentEDRHeadroom: 2.5,
                        maxPotentialEDRHeadroom: 16.0,
                        nativeBrightness: 0.72,
                        resolutionOptions: [
                            DisplayResolutionOption(
                                logicalWidth: 1800,
                                logicalHeight: 1169,
                                pixelWidth: 3600,
                                pixelHeight: 2338,
                                isHiDPI: true,
                                modes: [
                                    DisplayModeDescriptor(
                                        modeNumber: 10, logicalWidth: 1800, logicalHeight: 1169,
                                        pixelWidth: 3600, pixelHeight: 2338, refreshRate: 120.0, isHiDPI: true
                                    ),
                                    DisplayModeDescriptor(
                                        modeNumber: 11, logicalWidth: 1800, logicalHeight: 1169,
                                        pixelWidth: 3600, pixelHeight: 2338, refreshRate: 60.0, isHiDPI: true
                                    )
                                ]
                            )
                        ]
                    ),
                    ManagedDisplayInfo(
                        id: 2,
                        name: "G27M2Pro",
                        vendorID: 0x2163,
                        modelID: 0x2724,
                        serialNumber: 0,
                        isBuiltIn: false,
                        isMain: false,
                        logicalWidth: 2560,
                        logicalHeight: 1440,
                        pixelWidth: 2560,
                        pixelHeight: 1440,
                        refreshRate: 144.0,
                        isHiDPI: false,
                        backingScaleFactor: 1.0,
                        supportsNativeBrightness: false,
                        supportsDDC: true,
                        supportsXDRBoost: false,
                        resolutionOptions: [
                            DisplayResolutionOption(
                                logicalWidth: 2560,
                                logicalHeight: 1440,
                                pixelWidth: 2560,
                                pixelHeight: 1440,
                                isHiDPI: false,
                                modes: [
                                    DisplayModeDescriptor(
                                        modeNumber: 20, logicalWidth: 2560, logicalHeight: 1440,
                                        pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: false
                                    )
                                ]
                            )
                        ]
                    )
                ]
                for (_, vid) in activeVirtuals {
                    list.append(ManagedDisplayInfo(
                        id: vid,
                        name: "Virtual HiDPI",
                        isBuiltIn: false,
                        isMain: false,
                        isVirtual: true,
                        logicalWidth: 1920,
                        logicalHeight: 1080,
                        pixelWidth: 3840,
                        pixelHeight: 2160,
                        refreshRate: 60.0,
                        isHiDPI: true,
                        backingScaleFactor: 2.0
                    ))
                }
                if queryDDC {
                    onDDCUpdate(2, 45, 70, 35, false, DisplayInputSource.displayPort1.rawValue)
                }
                return list
            }

            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool {
                nativeBrightnessCalls.append((displayID, brightness))
                return true
            }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {
                ddcWrites.append((displayID, vcp, value))
            }
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool {
                appliedModes.append((displayID, mode))
                return true
            }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
                mirrorCalls.append((displayID, masterID))
                return true
            }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool {
                mainDisplayCalls.append(displayID)
                return true
            }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
                gammaCalls.append((displayID, settings))
                return true
            }
            func restoreAllColorTables() {
                restoreColorCalls += 1
            }
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {
                xdrCalls.append((displayID, enabled, intensity))
            }
            func disableAllXDRBoosts() {
                disableAllXDRCalls += 1
            }
            func setXDRSleepPaused(_ paused: Bool) {
                sleepPausedCalls.append(paused)
            }
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? {
                nextVirtualID += 1
                activeVirtuals[preset.id] = nextVirtualID
                return nextVirtualID
            }
            func disableVirtualDisplay(presetID: UUID) {
                activeVirtuals.removeValue(forKey: presetID)
            }
            func disableAllVirtualDisplays() {
                disableAllVirtualCalls += 1
                activeVirtuals.removeAll()
            }
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? {
                activeVirtuals[presetID]
            }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> {
                Set(activeVirtuals.values)
            }
        }

        let suiteName = "com.coolmac.tests.displays.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = MockDisplayBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )

        XCTAssertEqual(manager.displays.count, 2)
        XCTAssertEqual(manager.selectedDisplay?.id, 1)

        // 1. Refresh with DDC populates DDC metrics
        manager.refreshDisplays(queryDDC: true)
        XCTAssertEqual(manager.displays[1].ddcBrightness, 45)
        XCTAssertEqual(manager.displays[1].ddcContrast, 70)
        XCTAssertEqual(manager.displays[1].ddcVolume, 35)
        XCTAssertEqual(manager.displays[1].ddcInputSource, DisplayInputSource.displayPort1.rawValue)

        // 2. Native & DDC clamping
        manager.setNativeBrightness(1.5, for: 1)
        XCTAssertEqual(manager.displays[0].nativeBrightness ?? -1, 1.0, accuracy: 0.001)
        XCTAssertEqual(backend.nativeBrightnessCalls.last?.1 ?? -1, 1.0, accuracy: 0.001)

        manager.setDDCBrightness(120, for: 2)
        manager.setDDCContrast(-10, for: 2)
        manager.setDDCVolume(65, for: 2)
        manager.toggleDDCMute(for: 2)
        manager.setDDCInputSource(.usbC, for: 2)
        XCTAssertEqual(manager.displays[1].ddcBrightness, 100)
        XCTAssertEqual(manager.displays[1].ddcContrast, 0)
        XCTAssertEqual(manager.displays[1].ddcVolume, 65)
        XCTAssertTrue(manager.displays[1].ddcMuted)
        XCTAssertEqual(manager.displays[1].ddcInputSource, DisplayInputSource.usbC.rawValue)
        XCTAssertEqual(backend.ddcWrites.count, 5)

        // 3. Software dimmer, warmth & XDR boost
        manager.setSoftwareBrightness(0.10, for: 1) // Clamped to 0.25
        XCTAssertEqual(manager.displays[0].softwareBrightness, 0.25, accuracy: 0.001)
        manager.setColorWarmth(0.8, for: 1)
        XCTAssertEqual(manager.displays[0].colorWarmth, 0.8, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(backend.gammaCalls.count, 2)

        // XDR boost succeeds on display 1 (XDR) and is ignored on display 2 (non-XDR)
        manager.setXDRBoost(enabled: true, intensity: 0.9, for: 1)
        XCTAssertTrue(manager.displays[0].xdrBoostEnabled)
        manager.setXDRBoost(enabled: true, intensity: 0.9, for: 2)
        XCTAssertFalse(manager.displays[1].xdrBoostEnabled)

        manager.resetColorAdjustments(for: 1)
        XCTAssertEqual(manager.displays[0].softwareBrightness, 1.0, accuracy: 0.001)
        XCTAssertEqual(manager.displays[0].colorWarmth, 0.0, accuracy: 0.001)
        XCTAssertFalse(manager.displays[0].xdrBoostEnabled)
        XCTAssertGreaterThanOrEqual(backend.restoreColorCalls, 1)

        // 4. Virtual displays + HiDPI physical mirror + custom preset CRUD
        let firstVirtual = manager.virtualPresets[0]
        XCTAssertTrue(manager.toggleVirtualDisplay(firstVirtual.id))
        XCTAssertEqual(manager.displays.count, 3)
        XCTAssertTrue(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: firstVirtual.id))
        XCTAssertEqual(backend.mirrorCalls.last?.0, 2)
        XCTAssertNotNil(backend.mirrorCalls.last?.1)

        let beforeCount = manager.virtualPresets.count
        manager.addCustomVirtualDisplay(name: "Test Custom", width: 2880, height: 1800, hiDPI: true)
        XCTAssertEqual(manager.virtualPresets.count, beforeCount + 1)
        let customID = manager.virtualPresets.last!.id
        // Built-in preset cannot be deleted
        manager.deleteCustomVirtualDisplay(firstVirtual.id)
        XCTAssertEqual(manager.virtualPresets.count, beforeCount + 1)
        // Custom preset can be deleted
        manager.deleteCustomVirtualDisplay(customID)
        XCTAssertEqual(manager.virtualPresets.count, beforeCount)

        // 5. Sleep & termination cleanup (idempotent)
        manager.handleScreenSleep(true)
        manager.handleScreenSleep(false)
        XCTAssertEqual(backend.sleepPausedCalls, [true, false])

        manager.cleanupOnTermination()
        manager.cleanupOnTermination()
        XCTAssertEqual(backend.disableAllXDRCalls, 1)
        XCTAssertEqual(backend.disableAllVirtualCalls, 1)
    }

    @MainActor
    func testDisplayViewsRenderInLightAndDarkModes() throws {
        final class StaticRenderBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var mockDDCVolume: Int? = 40

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                [
                    ManagedDisplayInfo(
                        id: 1,
                        name: "Built-in Liquid Retina XDR",
                        isBuiltIn: true,
                        isMain: true,
                        logicalWidth: 1800,
                        logicalHeight: 1169,
                        pixelWidth: 3600,
                        pixelHeight: 2338,
                        refreshRate: 120.0,
                        isHiDPI: true,
                        backingScaleFactor: 2.0,
                        supportsNativeBrightness: true,
                        supportsXDRBoost: true,
                        currentEDRHeadroom: 4.0,
                        maxPotentialEDRHeadroom: 16.0,
                        nativeBrightness: 0.80,
                        xdrBoostEnabled: true,
                        resolutionOptions: [
                            DisplayResolutionOption(
                                logicalWidth: 1800,
                                logicalHeight: 1169,
                                pixelWidth: 3600,
                                pixelHeight: 2338,
                                isHiDPI: true,
                                modes: [
                                    DisplayModeDescriptor(
                                        modeNumber: 1, logicalWidth: 1800, logicalHeight: 1169,
                                        pixelWidth: 3600, pixelHeight: 2338, refreshRate: 120.0, isHiDPI: true
                                    )
                                ]
                            )
                        ]
                    ),
                    ManagedDisplayInfo(
                        id: 2,
                        name: "External 4K Studio",
                        isBuiltIn: false,
                        isMain: false,
                        logicalWidth: 2560,
                        logicalHeight: 1440,
                        pixelWidth: 2560,
                        pixelHeight: 1440,
                        refreshRate: 144.0,
                        isHiDPI: false,
                        backingScaleFactor: 1.0,
                        supportsDDC: true,
                        ddcBrightness: 65,
                        ddcContrast: 50,
                        ddcVolume: mockDDCVolume,
                        ddcInputSource: DisplayInputSource.usbC.rawValue
                    )
                ]
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool { true }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool { true }
            func restoreAllColorTables() {}
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? { nil }
            func disableVirtualDisplay(presetID: UUID) {}
            func disableAllVirtualDisplays() {}
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { nil }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { [] }
        }

        let suiteName = "com.coolmac.tests.displayui.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let renderBackend = StaticRenderBackend()
        let vm = FanViewModel(
            autoStartTelemetry: false,
            presetManager: FanPresetManager(userDefaults: defaults),
            displayManager: DisplayControlManager(
                backend: renderBackend,
                userDefaults: defaults,
                observeSystemNotifications: false,
                autoLoadDisplays: true
            )
        )
        defer { vm.stopTelemetry() }

        vm.displayManager.selectedDisplayID = 1

        // 1. Popover .displays route maintains exact 332pt width
        let popController = NSHostingController(
            rootView: MenuBarPopupView(viewModel: vm, initialRoute: .displays, showsStandaloneBackground: true, onOpenDashboard: {})
        )
        popController.sizingOptions = [.preferredContentSize]
        popController.safeAreaRegions = []
        popController.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(popController.view.fittingSize.width, 332, accuracy: 1.0)
        XCTAssertGreaterThan(popController.view.fittingSize.height, 200)

        // 2. Dashboard .displays section renders cleanly in light and dark modes (including DDC with & without audio)
        vm.selectedDashboardSection = .displays
        for selectedID: CGDirectDisplayID in [1, 2] {
            vm.displayManager.selectedDisplayID = selectedID
            for dark in [false, true] {
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
                let themed = DashboardView(viewModel: vm)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .frame(width: 960, height: 860)
                let hosting = NSHostingView(rootView: themed)
                hosting.appearance = appearance
                hosting.frame = NSRect(origin: .zero, size: NSSize(width: 960, height: 860))
                hosting.layoutSubtreeIfNeeded()
                let rep = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
                appearance.performAsCurrentDrawingAppearance {
                    hosting.cacheDisplay(in: hosting.bounds, to: rep)
                }
                XCTAssertGreaterThan(rep.pixelsWide, 0)
            }
        }

        // 3. DDC audio control state & rendering when brightness is supported but audio is unsupported
        let pendingDDC = ManagedDisplayInfo(id: 2, name: "Pending DDC", supportsDDC: true)
        let pendingAudioState = DisplaysDetailView.ddcAudioControlState(for: pendingDDC)
        XCTAssertFalse(pendingAudioState.isAudioUnsupported)
        XCTAssertFalse(pendingAudioState.isMuteDisabled)
        XCTAssertEqual(pendingAudioState.muteTitle, "Mute")
        XCTAssertTrue(pendingAudioState.showsVolumeSlider)
        XCTAssertEqual(pendingAudioState.volumeValueText, "—")
        XCTAssertTrue(pendingAudioState.isInputSourceEnabled)

        let supportedAudioState = DisplaysDetailView.ddcAudioControlState(for: vm.displayManager.displays[1])
        XCTAssertFalse(supportedAudioState.isAudioUnsupported)
        XCTAssertFalse(supportedAudioState.isMuteDisabled)
        XCTAssertEqual(supportedAudioState.muteTitle, "Mute")
        XCTAssertTrue(supportedAudioState.showsVolumeSlider)
        XCTAssertEqual(supportedAudioState.volumeValueText, "40%")
        XCTAssertTrue(supportedAudioState.isInputSourceEnabled)

        renderBackend.mockDDCVolume = nil
        vm.displayManager.displays[1].ddcVolume = nil
        XCTAssertEqual(vm.displayManager.displays.count, 2)
        XCTAssertEqual(vm.displayManager.displays[1].ddcBrightness, 65)
        XCTAssertNil(vm.displayManager.displays[1].ddcVolume)

        let unsupportedAudioState = DisplaysDetailView.ddcAudioControlState(for: vm.displayManager.displays[1])
        XCTAssertTrue(unsupportedAudioState.isAudioUnsupported)
        XCTAssertTrue(unsupportedAudioState.isMuteDisabled)
        XCTAssertEqual(unsupportedAudioState.muteTitle, "Mute N/A")
        XCTAssertFalse(unsupportedAudioState.showsVolumeSlider)
        XCTAssertEqual(unsupportedAudioState.volumeValueText, "N/A")
        XCTAssertTrue(unsupportedAudioState.isInputSourceEnabled)

        vm.displayManager.selectedDisplayID = 2
        for dark in [false, true] {
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
            let themed = DashboardView(viewModel: vm)
                .environment(\.colorScheme, dark ? .dark : .light)
                .frame(width: 960, height: 860)
            let hosting = NSHostingView(rootView: themed)
            hosting.appearance = appearance
            hosting.frame = NSRect(origin: .zero, size: NSSize(width: 960, height: 860))
            hosting.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
            appearance.performAsCurrentDrawingAppearance {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
            }
            XCTAssertGreaterThan(rep.pixelsWide, 0)
        }
    }

    @MainActor
    func testDisplayFixesGammaXDRVirtualHiDPIAndAsyncDDCRaceProtection() throws {
        // 1. XDR Boost gain produces > 1.0 RGB gamma tables instead of dimming
        let xdrSettings = DisplayPerScreenSettings(
            softwareBrightness: 1.0,
            colorWarmth: 0.0,
            xdrBoostEnabled: true,
            xdrBoostIntensity: 0.85
        )
        XCTAssertFalse(xdrSettings.isColorTableNeutral)
        XCTAssertEqual(xdrSettings.xdrBoostGain, 1.85, accuracy: 0.001)
        let boostedTables = DisplayGammaMath.makeTables(
            softwareBrightness: xdrSettings.softwareBrightness,
            colorWarmth: xdrSettings.colorWarmth,
            xdrCompensation: xdrSettings.xdrBoostGain
        )
        XCTAssertEqual(boostedTables.red.last ?? 0, 1.85, accuracy: 0.001)
        XCTAssertEqual(boostedTables.green.last ?? 0, 1.85, accuracy: 0.001)
        XCTAssertEqual(boostedTables.blue.last ?? 0, 1.85, accuracy: 0.001)

        // 2. DisplayInputSource raw title formatting
        XCTAssertEqual(DisplayInputSource.displayTitle(for: DisplayInputSource.usbC.rawValue), "USB-C")
        XCTAssertEqual(DisplayInputSource.displayTitle(for: 0x06), "Input (0x06)")

        // 3. VirtualDisplayService 2x pixel dimensions for HiDPI presets & deterministic serial
        let qhdPreset = VirtualDisplayPresetConfig(name: "QHD Retina", width: 2560, height: 1440, hiDPI: true)
        let qhdDims = VirtualDisplayService.maxPixelDimensions(for: qhdPreset)
        XCTAssertEqual(qhdDims.width, 5120)
        XCTAssertEqual(qhdDims.height, 2880)

        let lowResPreset = VirtualDisplayPresetConfig(name: "1080p Non-HiDPI", width: 1920, height: 1080, hiDPI: false)
        let lowDims = VirtualDisplayService.maxPixelDimensions(for: lowResPreset)
        XCTAssertEqual(lowDims.width, 1920)
        XCTAssertEqual(lowDims.height, 1080)

        XCTAssertEqual(
            VirtualDisplayService.deterministicSerial(for: qhdPreset.id),
            VirtualDisplayService.deterministicSerial(for: qhdPreset.id)
        )

        // 4. Async DDC snapshot must NOT overwrite concurrent user edits, and persisted XDR/gamma must apply on discovery
        final class AsyncMockDisplayBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var pendingCallback: (@MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void)?
            var gammaApplied: [(CGDirectDisplayID, DisplayPerScreenSettings)] = []
            var xdrApplied: [(CGDirectDisplayID, Bool, Double)] = []
            var virtualActive: [UUID: CGDirectDisplayID] = [:]
            var mirrorMasterByDisplay: [CGDirectDisplayID: CGDirectDisplayID] = [:]

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                let sig1 = "1552-41038-1-Built-in XDR"
                let s1 = savedSettings[sig1] ?? DisplayPerScreenSettings()
                if queryDDC {
                    pendingCallback = onDDCUpdate
                }
                var list = [
                    ManagedDisplayInfo(
                        id: 1,
                        name: "Built-in XDR",
                        vendorID: 1552,
                        modelID: 41038,
                        serialNumber: 1,
                        isBuiltIn: true,
                        isMain: true,
                        supportsNativeBrightness: true,
                        supportsXDRBoost: true,
                        maxPotentialEDRHeadroom: 16.0,
                        softwareBrightness: s1.softwareBrightness,
                        colorWarmth: s1.colorWarmth,
                        xdrBoostEnabled: s1.xdrBoostEnabled,
                        xdrBoostIntensity: s1.xdrBoostIntensity
                    ),
                    ManagedDisplayInfo(
                        id: 2,
                        name: "G27M2Pro",
                        vendorID: 0x2163,
                        modelID: 0x2724,
                        serialNumber: 0,
                        mirrorMasterID: mirrorMasterByDisplay[2],
                        supportsDDC: true
                    )
                ]
                for (_, vid) in virtualActive {
                    list.append(ManagedDisplayInfo(id: vid, name: "Virt", isVirtual: true))
                }
                return list
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
                if let masterID {
                    mirrorMasterByDisplay[displayID] = masterID
                } else {
                    mirrorMasterByDisplay.removeValue(forKey: displayID)
                }
                return true
            }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
                gammaApplied.append((displayID, settings))
                return true
            }
            func restoreAllColorTables() {}
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {
                xdrApplied.append((displayID, enabled, intensity))
            }
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? {
                virtualActive[preset.id] = 777
                return 777
            }
            func disableVirtualDisplay(presetID: UUID) { virtualActive.removeValue(forKey: presetID) }
            func disableAllVirtualDisplays() { virtualActive.removeAll() }
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { virtualActive[presetID] }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { Set(virtualActive.values) }
        }

        let suiteName = "com.coolmac.tests.displayfixes.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Pre-populate persisted settings to verify cold-start reapplication
        let savedMap = [
            "1552-41038-1-Built-in XDR": DisplayPerScreenSettings(
                softwareBrightness: 0.70,
                colorWarmth: 0.35,
                xdrBoostEnabled: true,
                xdrBoostIntensity: 0.80
            )
        ]
        defaults.set(try JSONEncoder().encode(savedMap), forKey: "com.coolmac.displaySettings.v1")

        let backend = AsyncMockDisplayBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )

        // Saved non-neutral gamma & XDR boost must be applied on discovery
        XCTAssertEqual(backend.gammaApplied.count, 1)
        XCTAssertEqual(backend.gammaApplied.first?.0, 1)
        XCTAssertEqual(backend.gammaApplied.first?.1.softwareBrightness ?? 0, 0.70, accuracy: 0.001)
        XCTAssertEqual(backend.xdrApplied.count, 1)
        XCTAssertEqual(backend.xdrApplied.first?.1, true)

        // Start async DDC read, then user drags brightness to 82 before read completes
        manager.refreshDisplays(queryDDC: true)
        manager.setDDCBrightness(82, for: 2)
        // Stale read arrives with brightness=20, contrast=50, volume=nil (unsupported), input=0x06
        backend.pendingCallback?(2, 20, 50, nil, nil, 0x06)
        XCTAssertEqual(manager.displays[1].ddcBrightness, 82, "Concurrent user brightness edit must not be overwritten by stale DDC snapshot")
        XCTAssertEqual(manager.displays[1].ddcContrast, 50)
        XCTAssertNil(manager.displays[1].ddcVolume)
        XCTAssertEqual(manager.displays[1].ddcInputSource, 0x06)

        // Unmirror clears virtualPreset mirrorSourceDisplayID
        let presetID = manager.virtualPresets[0].id
        XCTAssertTrue(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: presetID))
        XCTAssertEqual(manager.virtualPresets[0].mirrorSourceDisplayID, 2)
        XCTAssertTrue(manager.setMirroring(displayID: 2, masterID: nil))
        XCTAssertNil(manager.virtualPresets[0].mirrorSourceDisplayID)
    }

    @MainActor
    func testMirrorPhysicalDisplayToVirtualFallbackWhenMirroringFails() throws {
        final class FailingMirrorBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var shouldEnableVirtualSucceed: Bool = true
            var shouldMirrorSucceed: Bool = false
            var virtualActive: [UUID: CGDirectDisplayID] = [:]

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                var list = [
                    ManagedDisplayInfo(id: 2, name: "External 4K", supportsDDC: true)
                ]
                for vid in activeVirtualIDs.sorted() {
                    list.append(ManagedDisplayInfo(id: vid, name: "Virtual HiDPI", isVirtual: true))
                }
                return list
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
                shouldMirrorSucceed
            }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool { true }
            func restoreAllColorTables() {}
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? {
                guard shouldEnableVirtualSucceed else { return nil }
                virtualActive[preset.id] = 888
                return 888
            }
            func disableVirtualDisplay(presetID: UUID) { virtualActive.removeValue(forKey: presetID) }
            func disableAllVirtualDisplays() { virtualActive.removeAll() }
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { virtualActive[presetID] }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { Set(virtualActive.values) }
        }

        let suiteName = "com.coolmac.tests.mirrorfallback.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = FailingMirrorBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )

        XCTAssertEqual(manager.displays.map(\.id), [2])
        let firstPreset = manager.virtualPresets[0]
        XCTAssertFalse(firstPreset.isEnabled)

        // 1. Virtual display creation succeeds, but mirroring fails: must persist isEnabled, refresh displays, and set status message
        XCTAssertFalse(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: firstPreset.id))
        XCTAssertTrue(manager.virtualPresets[0].isEnabled)
        XCTAssertNil(manager.virtualPresets[0].mirrorSourceDisplayID)
        XCTAssertEqual(manager.displays.map(\.id), [2, 888])
        XCTAssertTrue(manager.lastStatusMessage?.contains("mirroring failed") == true)

        let persistedData = try XCTUnwrap(defaults.data(forKey: "com.coolmac.virtualDisplayPresets.v1"))
        let decodedPresets = try JSONDecoder().decode([VirtualDisplayPresetConfig].self, from: persistedData)
        XCTAssertEqual(decodedPresets.first?.isEnabled, true)

        // 2. Retrying when virtual display already exists and mirroring still fails updates status message cleanly
        manager.lastStatusMessage = nil
        XCTAssertFalse(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: firstPreset.id))
        XCTAssertEqual(manager.lastStatusMessage, "Could not update display mirroring configuration")

        // 3. When enableVirtualDisplay fails for another preset, returns false and reports unavailability
        let secondPreset = manager.virtualPresets[1]
        backend.shouldEnableVirtualSucceed = false
        XCTAssertFalse(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: secondPreset.id))
        XCTAssertFalse(manager.virtualPresets[1].isEnabled)
        XCTAssertEqual(manager.lastStatusMessage, "Virtual display creation is unavailable on this system")
    }

    @MainActor
    func testXDRInvisibleTriggerPlacementAndHighRefreshVirtualHiDPI() throws {
        // 1. Virtual display 4K Studio Dummy must NOT double to 8K (7680x4320), while QHD doubles to 5K (5120x2880)
        let fourKPreset = VirtualDisplayPresetConfig(name: "4K Studio Dummy", width: 3840, height: 2160, hiDPI: true)
        let fourKDims = VirtualDisplayService.maxPixelDimensions(for: fourKPreset)
        XCTAssertEqual(fourKDims.width, 3840)
        XCTAssertEqual(fourKDims.height, 2160)

        let qhdPairs = VirtualDisplayService.candidateModePairs(maxWidth: 5120, maxHeight: 2880, hiDPI: true)
        XCTAssertTrue(qhdPairs.contains(where: { $0.width == 5120 && $0.height == 2880 }))
        XCTAssertTrue(qhdPairs.contains(where: { $0.width == 3840 && $0.height == 2160 })) // 1920x1080 HiDPI
        XCTAssertTrue(qhdPairs.contains(where: { $0.width == 3200 && $0.height == 1800 })) // 1600x900 HiDPI
        XCTAssertTrue(qhdPairs.contains(where: { $0.width == 2560 && $0.height == 1440 })) // 1280x720 HiDPI

        // 2. Virtual display refresh rate candidates preserve preferred first and include 144 / 120 / 60 Hz
        let hz60 = VirtualDisplayService.candidateRefreshRates(preferred: 60.0)
        XCTAssertEqual(hz60.first, 60.0)
        XCTAssertTrue(hz60.contains(144.0))
        XCTAssertTrue(hz60.contains(120.0))

        let hz144 = VirtualDisplayService.candidateRefreshRates(preferred: 144.0)
        XCTAssertEqual(hz144, [144.0, 120.0, 60.0])

        // 3. XDR trigger placement never places an opaque pixel at top-left (minX, maxY - 1)
        for screen in NSScreen.screens {
            let placement = XDRBrightnessBoostService.triggerPlacement(for: screen)
            let topLeft = NSPoint(x: screen.frame.minX, y: screen.frame.maxY - 1.0)
            XCTAssertNotEqual(placement.origin, topLeft, "EDR trigger must never sit at top-left corner")
            if let auxL = screen.auxiliaryTopLeftArea,
               let auxR = screen.auxiliaryTopRightArea,
               auxR.minX - auxL.maxX >= 4.0 {
                XCTAssertTrue(placement.isNotchHidden)
                XCTAssertGreaterThanOrEqual(placement.origin.x, auxL.maxX)
                XCTAssertLessThanOrEqual(placement.origin.x, auxR.minX)
                XCTAssertEqual(placement.origin.y, screen.frame.maxY - 1.0, accuracy: 0.01)
                XCTAssertEqual(placement.alphaValue, 1.0, accuracy: 0.0001)
            } else {
                XCTAssertFalse(placement.isNotchHidden)
                XCTAssertEqual(placement.origin.x, screen.frame.maxX - 1.0, accuracy: 0.01)
                XCTAssertEqual(placement.origin.y, screen.frame.minY, accuracy: 0.01)
                XCTAssertLessThanOrEqual(placement.alphaValue, 0.005)
                XCTAssertGreaterThan(placement.alphaValue, 0.0)
            }
        }

        // 4. Mirroring a 144Hz external monitor onto a virtual display matches 144Hz instead of locking to 60Hz
        final class HighRefreshMockBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var enabledPresets: [VirtualDisplayPresetConfig] = []
            var mirrorCalls: [(CGDirectDisplayID, CGDirectDisplayID?)] = []
            var activeVirtuals: [UUID: (id: CGDirectDisplayID, hz: Double)] = [:]

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                var list: [ManagedDisplayInfo] = [
                    ManagedDisplayInfo(
                        id: 2,
                        name: "G27M2Pro",
                        isBuiltIn: false,
                        logicalWidth: 2560,
                        logicalHeight: 1440,
                        pixelWidth: 2560,
                        pixelHeight: 1440,
                        refreshRate: 144.0,
                        supportsDDC: true,
                        resolutionOptions: [
                            DisplayResolutionOption(
                                logicalWidth: 2560,
                                logicalHeight: 1440,
                                pixelWidth: 2560,
                                pixelHeight: 1440,
                                isHiDPI: false,
                                modes: [
                                    DisplayModeDescriptor(modeNumber: 1, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: false),
                                    DisplayModeDescriptor(modeNumber: 2, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60.0, isHiDPI: false)
                                ]
                            )
                        ]
                    )
                ]
                for (_, info) in activeVirtuals {
                    list.append(ManagedDisplayInfo(
                        id: info.id,
                        name: "QHD Retina Virtual",
                        isVirtual: true,
                        logicalWidth: 2560,
                        logicalHeight: 1440,
                        pixelWidth: 5120,
                        pixelHeight: 2880,
                        refreshRate: info.hz,
                        isHiDPI: true,
                        backingScaleFactor: 2.0
                    ))
                }
                return list
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
                mirrorCalls.append((displayID, masterID))
                return true
            }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool { true }
            func restoreAllColorTables() {}
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? {
                enabledPresets.append(preset)
                activeVirtuals[preset.id] = (901, preset.refreshRate)
                return 901
            }
            func disableVirtualDisplay(presetID: UUID) { activeVirtuals.removeValue(forKey: presetID) }
            func disableAllVirtualDisplays() { activeVirtuals.removeAll() }
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { activeVirtuals[presetID]?.id }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { Set(activeVirtuals.values.map(\.id)) }
        }

        let suiteName = "com.coolmac.tests.highhz.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = HighRefreshMockBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )

        let qhdPreset = try XCTUnwrap(manager.virtualPresets.first(where: { $0.width == 2560 && $0.height == 1440 }))
        XCTAssertEqual(qhdPreset.refreshRate, 60.0)

        XCTAssertTrue(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: qhdPreset.id))
        XCTAssertEqual(backend.enabledPresets.last?.refreshRate ?? 0, 144.0, accuracy: 0.1)
        let updatedQHD = try XCTUnwrap(manager.virtualPresets.first(where: { $0.id == qhdPreset.id }))
        XCTAssertEqual(updatedQHD.refreshRate, 144.0, accuracy: 0.1)
        XCTAssertEqual(backend.mirrorCalls.last?.0, 2)
        XCTAssertEqual(backend.mirrorCalls.last?.1, 901)
        XCTAssertTrue(manager.lastStatusMessage?.contains("144 Hz") == true)

        // Switching virtual preset refresh rate while active recreates and re-mirrors
        manager.setVirtualDisplayRefreshRate(120.0, for: qhdPreset.id)
        XCTAssertEqual(backend.enabledPresets.last?.refreshRate ?? 0, 120.0, accuracy: 0.1)
        XCTAssertEqual(backend.mirrorCalls.last?.0, 2)
        XCTAssertEqual(backend.mirrorCalls.last?.1, 901)
    }

    @MainActor
    func testMirrorPreservesActiveRefreshRateAndFourKHiDPIFallbackAndName() throws {
        final class EdgeCaseMirrorBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var physicalHz: Double = 60.0
            var physicalMirrorMaster: CGDirectDisplayID? = nil
            var virtualHz: Double = 60.0
            var appliedModes: [(CGDirectDisplayID, DisplayModeDescriptor)] = []
            var activeVirtuals: [UUID: CGDirectDisplayID] = [:]

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                var list: [ManagedDisplayInfo] = [
                    ManagedDisplayInfo(
                        id: 2,
                        name: physicalMirrorMaster == nil ? "G27M2Pro" : "External Display 2",
                        isBuiltIn: false,
                        mirrorMasterID: physicalMirrorMaster,
                        logicalWidth: 2560,
                        logicalHeight: 1440,
                        pixelWidth: 2560,
                        pixelHeight: 1440,
                        refreshRate: physicalHz,
                        supportsDDC: true,
                        resolutionOptions: [
                            DisplayResolutionOption(
                                logicalWidth: 2560,
                                logicalHeight: 1440,
                                pixelWidth: 2560,
                                pixelHeight: 1440,
                                isHiDPI: false,
                                modes: [
                                    DisplayModeDescriptor(modeNumber: 1, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: false),
                                    DisplayModeDescriptor(modeNumber: 2, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60.0, isHiDPI: false)
                                ]
                            )
                        ]
                    )
                ]
                for (_, vid) in activeVirtuals {
                    list.append(ManagedDisplayInfo(
                        id: vid,
                        name: "4K Studio Dummy",
                        isVirtual: true,
                        logicalWidth: 3840,
                        logicalHeight: 2160,
                        pixelWidth: 3840,
                        pixelHeight: 2160,
                        refreshRate: virtualHz,
                        isHiDPI: false,
                        backingScaleFactor: 1.0,
                        resolutionOptions: [
                            DisplayResolutionOption(
                                logicalWidth: 3840,
                                logicalHeight: 2160,
                                pixelWidth: 3840,
                                pixelHeight: 2160,
                                isHiDPI: false,
                                modes: [
                                    DisplayModeDescriptor(modeNumber: 10, logicalWidth: 3840, logicalHeight: 2160, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 144.0, isHiDPI: false),
                                    DisplayModeDescriptor(modeNumber: 11, logicalWidth: 3840, logicalHeight: 2160, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 60.0, isHiDPI: false)
                                ]
                            ),
                            DisplayResolutionOption(
                                logicalWidth: 1920,
                                logicalHeight: 1080,
                                pixelWidth: 3840,
                                pixelHeight: 2160,
                                isHiDPI: true,
                                modes: [
                                    DisplayModeDescriptor(modeNumber: 20, logicalWidth: 1920, logicalHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 144.0, isHiDPI: true),
                                    DisplayModeDescriptor(modeNumber: 21, logicalWidth: 1920, logicalHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 60.0, isHiDPI: true)
                                ]
                            )
                        ]
                    ))
                }
                return list
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool {
                appliedModes.append((displayID, mode))
                virtualHz = mode.refreshRate
                return true
            }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
                physicalMirrorMaster = masterID
                return true
            }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool { true }
            func restoreAllColorTables() {}
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? {
                activeVirtuals[preset.id] = 902
                return 902
            }
            func disableVirtualDisplay(presetID: UUID) { activeVirtuals.removeValue(forKey: presetID) }
            func disableAllVirtualDisplays() { activeVirtuals.removeAll() }
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { activeVirtuals[presetID] }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { Set(activeVirtuals.values) }
        }

        let suiteName = "com.coolmac.tests.edgemirror.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = EdgeCaseMirrorBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )

        let fourKPreset = try XCTUnwrap(manager.virtualPresets.first(where: { $0.width == 3840 && $0.height == 2160 }))

        // 1. When physical monitor is intentionally set to 60 Hz (unmirrored), mirroring preserves 60 Hz
        //    and preserves physical display name ("G27M2Pro") even while mirror slave has no NSScreen
        XCTAssertTrue(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: fourKPreset.id))
        XCTAssertEqual(manager.virtualPresets.first(where: { $0.id == fourKPreset.id })?.refreshRate ?? 0, 60.0, accuracy: 0.1)
        XCTAssertEqual(manager.displays.first(where: { $0.id == 2 })?.name, "G27M2Pro")

        // 2. When physical monitor is currently throttled by a 60 Hz mirror, re-mirroring recovers max 144 Hz
        //    and prefers HiDPI fallback mode (1920x1080 HiDPI) instead of 3840x2160 1x
        backend.virtualHz = 60.0
        XCTAssertTrue(manager.mirrorPhysicalDisplayToVirtual(physicalID: 2, virtualPresetID: fourKPreset.id))
        XCTAssertEqual(manager.virtualPresets.first(where: { $0.id == fourKPreset.id })?.refreshRate ?? 0, 144.0, accuracy: 0.1)
        let applied = try XCTUnwrap(backend.appliedModes.last?.1)
        XCTAssertTrue(applied.isHiDPI)
        XCTAssertEqual(applied.logicalWidth, 1920)
        XCTAssertEqual(applied.refreshRate, 144.0, accuracy: 0.1)
    }

    @MainActor
    func testSimpleResolutionAndRefreshRatePickersPreservePairedSetting() throws {
        final class SimplePickerBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var currentW: Int = 2560
            var currentH: Int = 1440
            var currentHiDPI: Bool = false
            var currentHz: Double = 144.0

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                let opts = [
                    DisplayResolutionOption(
                        logicalWidth: 2560,
                        logicalHeight: 1440,
                        pixelWidth: 2560,
                        pixelHeight: 1440,
                        isHiDPI: false,
                        modes: [
                            DisplayModeDescriptor(modeNumber: 1, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: false),
                            DisplayModeDescriptor(modeNumber: 2, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 120.0, isHiDPI: false),
                            DisplayModeDescriptor(modeNumber: 3, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60.0, isHiDPI: false)
                        ]
                    ),
                    DisplayResolutionOption(
                        logicalWidth: 1920,
                        logicalHeight: 1080,
                        pixelWidth: 1920,
                        pixelHeight: 1080,
                        isHiDPI: false,
                        modes: [
                            DisplayModeDescriptor(modeNumber: 4, logicalWidth: 1920, logicalHeight: 1080, pixelWidth: 1920, pixelHeight: 1080, refreshRate: 144.0, isHiDPI: false),
                            DisplayModeDescriptor(modeNumber: 5, logicalWidth: 1920, logicalHeight: 1080, pixelWidth: 1920, pixelHeight: 1080, refreshRate: 60.0, isHiDPI: false)
                        ]
                    )
                ]
                return [
                    ManagedDisplayInfo(
                        id: 2,
                        name: "G27M2Pro",
                        logicalWidth: currentW,
                        logicalHeight: currentH,
                        pixelWidth: currentW,
                        pixelHeight: currentH,
                        refreshRate: currentHz,
                        isHiDPI: currentHiDPI,
                        resolutionOptions: opts
                    )
                ]
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool {
                currentW = mode.logicalWidth
                currentH = mode.logicalHeight
                currentHiDPI = mode.isHiDPI
                currentHz = mode.refreshRate
                return true
            }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool { true }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool { true }
            func restoreAllColorTables() {}
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? { nil }
            func disableVirtualDisplay(presetID: UUID) {}
            func disableAllVirtualDisplays() {}
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { nil }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { [] }
        }

        let suiteName = "com.coolmac.tests.simplepicker.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = DisplayControlManager(
            backend: SimplePickerBackend(),
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )

        let fhdOption = try XCTUnwrap(manager.displays[0].resolutionOptions.first(where: { $0.logicalWidth == 1920 }))
        XCTAssertTrue(manager.setResolutionOption(fhdOption, for: 2))
        XCTAssertEqual(manager.displays[0].logicalWidth, 1920)
        XCTAssertEqual(manager.displays[0].logicalHeight, 1080)
        XCTAssertEqual(manager.displays[0].refreshRate, 144.0, accuracy: 0.1)

        XCTAssertTrue(manager.setRefreshRate(60.0, for: 2))
        XCTAssertEqual(manager.displays[0].logicalWidth, 1920)
        XCTAssertEqual(manager.displays[0].logicalHeight, 1080)
        XCTAssertEqual(manager.displays[0].refreshRate, 60.0, accuracy: 0.1)

        let rates = manager.availableRefreshModes(for: manager.displays[0]).map { Int(round($0.refreshRate)) }
        XCTAssertEqual(rates, [144, 60])
    }

    @MainActor
    func testSeamlessHighResHiDPIBridgeResolutionAndRefreshRateSwitching() throws {
        final class HiDPIBridgeMockBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var activeBridges: [CGDirectDisplayID: (id: CGDirectDisplayID, w: Int, h: Int, hz: Double)] = [:]
            var mirrorMaster: [CGDirectDisplayID: CGDirectDisplayID] = [:]
            var nativeW: Int = 2560
            var nativeH: Int = 1440
            var nativeHz: Double = 144.0

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                let opts = [
                    DisplayResolutionOption(
                        logicalWidth: 2560,
                        logicalHeight: 1440,
                        pixelWidth: 2560,
                        pixelHeight: 1440,
                        isHiDPI: false,
                        modes: [
                            DisplayModeDescriptor(modeNumber: 1, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: false),
                            DisplayModeDescriptor(modeNumber: 2, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 120.0, isHiDPI: false),
                            DisplayModeDescriptor(modeNumber: 3, logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60.0, isHiDPI: false)
                        ]
                    ),
                    DisplayResolutionOption(
                        logicalWidth: 1280,
                        logicalHeight: 720,
                        pixelWidth: 2560,
                        pixelHeight: 1440,
                        isHiDPI: true,
                        modes: [
                            DisplayModeDescriptor(modeNumber: 4, logicalWidth: 1280, logicalHeight: 720, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: true)
                        ]
                    )
                ]
                let bridge = activeBridges[2]
                let isMirroredToBridge = (bridge != nil && mirrorMaster[2] == bridge?.id)
                return [
                    ManagedDisplayInfo(
                        id: 2,
                        name: "G27M2Pro",
                        mirrorMasterID: mirrorMaster[2],
                        logicalWidth: nativeW,
                        logicalHeight: nativeH,
                        pixelWidth: nativeW,
                        pixelHeight: nativeH,
                        refreshRate: nativeHz,
                        isHiDPI: false,
                        bridgedHiDPIWidth: isMirroredToBridge ? bridge?.w : nil,
                        bridgedHiDPIHeight: isMirroredToBridge ? bridge?.h : nil,
                        bridgedHiDPIRefreshRate: isMirroredToBridge ? bridge?.hz : nil,
                        supportsDDC: true,
                        resolutionOptions: opts
                    )
                ]
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool {
                nativeW = mode.logicalWidth
                nativeH = mode.logicalHeight
                nativeHz = mode.refreshRate
                return true
            }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool {
                if let masterID {
                    mirrorMaster[displayID] = masterID
                } else {
                    mirrorMaster.removeValue(forKey: displayID)
                }
                return true
            }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool { true }
            func restoreAllColorTables() {}
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? { nil }
            func disableVirtualDisplay(presetID: UUID) {}
            func disableAllVirtualDisplays() { activeBridges.removeAll() }
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { nil }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { [] }
            func enableHiDPIBridge(
                for physicalID: CGDirectDisplayID,
                width: Int,
                height: Int,
                maxBackingWidth: Int,
                maxBackingHeight: Int,
                refreshRate: Double,
                name: String
            ) -> CGDirectDisplayID? {
                let bridgeID: CGDirectDisplayID = activeBridges[physicalID]?.id ?? 950
                activeBridges[physicalID] = (bridgeID, width, height, refreshRate)
                return bridgeID
            }
            func disableHiDPIBridge(for physicalID: CGDirectDisplayID) {
                activeBridges.removeValue(forKey: physicalID)
            }
            func activeHiDPIBridgeID(for physicalID: CGDirectDisplayID) -> CGDirectDisplayID? {
                activeBridges[physicalID]?.id
            }
        }

        let suiteName = "com.coolmac.tests.hidpibridge.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = HiDPIBridgeMockBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )

        // 1. Recommended HiDPI bridge presets for 16:9 2560x1440 monitor exclude 1280x720 (native HiDPI)
        let recommended = manager.displays[0].recommendedHiDPIBridgeOptions.map(\.id)
        XCTAssertEqual(recommended, ["2560x1440", "2048x1152", "1920x1080", "1600x900"])

        // 2. Selecting 1920x1080 HiDPI automatically activates bridge + mirror at 144Hz
        XCTAssertTrue(manager.setHiDPIBridgeResolution(width: 1920, height: 1080, for: 2))
        XCTAssertTrue(manager.displays[0].isUsingHiDPIBridge)
        XCTAssertTrue(manager.displays[0].effectiveIsHiDPI)
        XCTAssertEqual(manager.displays[0].effectiveLogicalWidth, 1920)
        XCTAssertEqual(manager.displays[0].effectiveLogicalHeight, 1080)
        XCTAssertEqual(manager.displays[0].effectiveRefreshRate, 144.0, accuracy: 0.1)

        // 3. Changing refresh rate while bridged preserves 1920x1080 HiDPI and updates bridge to 120Hz
        XCTAssertTrue(manager.setRefreshRate(120.0, for: 2))
        XCTAssertEqual(manager.displays[0].effectiveLogicalWidth, 1920)
        XCTAssertEqual(manager.displays[0].effectiveLogicalHeight, 1080)
        XCTAssertEqual(manager.displays[0].effectiveRefreshRate, 120.0, accuracy: 0.1)

        // 4. Switching back to a native display mode cleanly unmirrors and tears down the bridge
        let nativeQHD = try XCTUnwrap(manager.displays[0].resolutionOptions.first(where: { $0.logicalWidth == 2560 }))
        XCTAssertTrue(manager.setResolutionOption(nativeQHD, for: 2))
        XCTAssertFalse(manager.displays[0].isUsingHiDPIBridge)
        XCTAssertNil(backend.activeBridges[2])
        XCTAssertNil(backend.mirrorMaster[2])
        XCTAssertEqual(manager.displays[0].logicalWidth, 2560)
        XCTAssertEqual(manager.displays[0].refreshRate, 120.0, accuracy: 0.1)

        // 5. restoreNativeResolution also cleans up active HiDPI bridge
        XCTAssertTrue(manager.setHiDPIBridgeResolution(width: 2560, height: 1440, for: 2))
        XCTAssertTrue(manager.displays[0].isUsingHiDPIBridge)
        XCTAssertTrue(manager.restoreNativeResolution(for: 2))
        XCTAssertFalse(manager.displays[0].isUsingHiDPIBridge)
        XCTAssertNil(backend.activeBridges[2])
        XCTAssertNil(backend.mirrorMaster[2])
    }

    @MainActor
    func testXDRAndGammaReapplyOnRefreshWakeAndLutDrift() throws {
        final class XDRPersistenceBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var xdrApplyCount: Int = 0
            var gammaApplyCount: Int = 0
            var simulatedTopRed: Float = 1.0

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                let sig = "1552-41038-1-Built-in Retina Display"
                let s = savedSettings[sig] ?? DisplayPerScreenSettings()
                return [
                    ManagedDisplayInfo(
                        id: 1,
                        name: "Built-in Retina Display",
                        vendorID: 1552,
                        modelID: 41038,
                        serialNumber: 1,
                        isBuiltIn: true,
                        isMain: true,
                        supportsNativeBrightness: true,
                        supportsXDRBoost: true,
                        maxPotentialEDRHeadroom: 16.0,
                        softwareBrightness: s.softwareBrightness,
                        colorWarmth: s.colorWarmth,
                        xdrBoostEnabled: s.xdrBoostEnabled,
                        xdrBoostIntensity: s.xdrBoostIntensity
                    )
                ]
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool { true }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
                gammaApplyCount += 1
                simulatedTopRed = Float(settings.softwareBrightness * settings.xdrBoostGain)
                return true
            }
            func restoreAllColorTables() { simulatedTopRed = 1.0 }
            func gammaTableTopRed(for displayID: CGDirectDisplayID) -> Float? { simulatedTopRed }
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {
                if enabled { xdrApplyCount += 1 }
            }
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? { nil }
            func disableVirtualDisplay(presetID: UUID) {}
            func disableAllVirtualDisplays() {}
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { nil }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { [] }
        }

        let suiteName = "com.coolmac.tests.xdrreapply.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = XDRPersistenceBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )
        defer { manager.cleanupOnTermination() }

        manager.setXDRBoost(enabled: true, intensity: 1.0, for: 1)
        let afterEnableXDR = backend.xdrApplyCount
        let afterEnableGamma = backend.gammaApplyCount
        XCTAssertEqual(backend.simulatedTopRed, 2.0, accuracy: 0.01)

        // Screen reconfiguration (didChangeScreenParametersNotification) must re-assert XDR & gamma
        manager.refreshDisplays(queryDDC: false)
        XCTAssertGreaterThan(backend.xdrApplyCount, afterEnableXDR)
        XCTAssertGreaterThan(backend.gammaApplyCount, afterEnableGamma)

        // Wake from sleep must re-assert XDR & gamma
        let beforeWakeGamma = backend.gammaApplyCount
        manager.handleScreenSleep(true)
        backend.simulatedTopRed = 1.0
        manager.handleScreenSleep(false)
        XCTAssertGreaterThan(backend.gammaApplyCount, beforeWakeGamma)
        XCTAssertEqual(backend.simulatedTopRed, 2.0, accuracy: 0.01)
    }

    func testDefaultCustomPresetsRemovedAndSilentBalancedOrdering() throws {
        let suiteName = "com.coolmac.tests.presetcleanup.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 1. Seed legacy Gaming Performance & Studio Recording and verify they are removed
        let legacy = [
            CustomCurvePreset(name: "Gaming Performance", sensorBinding: .gpuPeak),
            CustomCurvePreset(name: "Studio Recording", sensorBinding: .cpuAverage),
            CustomCurvePreset(name: "My Custom Curve", sensorBinding: .cpuAverage)
        ]
        defaults.set(try JSONEncoder().encode(legacy), forKey: "com.coolmac.customPresets.v1")

        let manager = FanPresetManager(userDefaults: defaults)
        XCTAssertEqual(manager.customPresets.map(\.name), ["My Custom Curve"])

        // 2. Verify Silent <= Balanced <= Turbo ordering at idle (36°C) and moderate load (60°C)
        let fan = FanInfo(id: 0, name: "Fan", currentRPM: 2317, minRPM: 2317, maxRPM: 6800, targetRPM: 2317, mode: .auto)
        for temp in [36.0, 60.0] {
            let snap = TelemetrySnapshot(fans: [fan], sensors: [ThermalSensor(id: "cpu", name: "CPU", temperature: temp, category: .cpu)])
            let silent = manager.evaluateTargetRPM(for: fan, snapshot: snap, selection: .builtin(.silent))
            let balanced = manager.evaluateTargetRPM(for: fan, snapshot: snap, selection: .builtin(.balanced))
            let turbo = manager.evaluateTargetRPM(for: fan, snapshot: snap, selection: .builtin(.turbo))
            XCTAssertLessThanOrEqual(silent.targetRPM, balanced.targetRPM)
            XCTAssertLessThanOrEqual(balanced.targetRPM, turbo.targetRPM)
        }
    }

    @MainActor
    func testXDRSleepLockScreenSuspensionAndEDRHeadroomClamping() throws {
        // 1. LiveDisplayControlBackend.resolvedGammaSettings headroom & lock-screen clamping
        let fullBoost = DisplayPerScreenSettings(
            softwareBrightness: 1.0,
            colorWarmth: 0.0,
            xdrBoostEnabled: true,
            xdrBoostIntensity: 1.0
        )

        // Built-in baseline 1.20x before EDR engages must hold LUT gain at 1.0 (prevent clipping)
        let baselineBuiltIn = LiveDisplayControlBackend.resolvedGammaSettings(
            fullBoost,
            isBuiltIn: true,
            currentEDRHeadroom: 1.20,
            maxPotentialEDRHeadroom: 16.0,
            isScreenLocked: false,
            isScreenSleeping: false,
            isXDRTriggerActive: true
        )
        XCTAssertFalse(baselineBuiltIn.xdrBoostEnabled)
        XCTAssertEqual(baselineBuiltIn.xdrBoostGain, 1.0, accuracy: 0.001)

        // External SDR/HDR at 1.0x headroom must hold LUT gain at 1.0
        let externalSDR = LiveDisplayControlBackend.resolvedGammaSettings(
            fullBoost,
            isBuiltIn: false,
            currentEDRHeadroom: 1.0,
            maxPotentialEDRHeadroom: 1.6,
            isScreenLocked: false,
            isScreenSleeping: false,
            isXDRTriggerActive: true
        )
        XCTAssertFalse(externalSDR.xdrBoostEnabled)
        XCTAssertEqual(externalSDR.xdrBoostGain, 1.0, accuracy: 0.001)

        // Active 1.65x linear EDR headroom converts to gamma-encoded LUT ceiling:
        // pow(1.0 + 0.65 * 0.90, 1 / 2.2) ≈ 1.233x so light greys & thin lines never clip to white
        let partialHeadroom = LiveDisplayControlBackend.resolvedGammaSettings(
            fullBoost,
            isBuiltIn: true,
            currentEDRHeadroom: 1.65,
            maxPotentialEDRHeadroom: 16.0,
            isScreenLocked: false,
            isScreenSleeping: false,
            isXDRTriggerActive: true
        )
        XCTAssertTrue(partialHeadroom.xdrBoostEnabled)
        XCTAssertEqual(partialHeadroom.xdrBoostGain, 1.233, accuracy: 0.005)

        // Full 10.8x headroom allows full gamma-encoded 2.0x boost (2.0^(1/2.2) ≈ 1.370)
        let expectedFullGammaGain = pow(2.0, 1.0 / 2.2)
        let ampleHeadroom = LiveDisplayControlBackend.resolvedGammaSettings(
            fullBoost,
            isBuiltIn: true,
            currentEDRHeadroom: 10.8,
            maxPotentialEDRHeadroom: 16.0,
            isScreenLocked: false,
            isScreenSleeping: false,
            isXDRTriggerActive: true
        )
        XCTAssertTrue(ampleHeadroom.xdrBoostEnabled)
        XCTAssertEqual(ampleHeadroom.xdrBoostGain, expectedFullGammaGain, accuracy: 0.001)

        // Locked or sleeping preserves software dimming & warmth while stripping > 1.0 XDR gain
        let dimmedBoost = DisplayPerScreenSettings(
            softwareBrightness: 0.7,
            colorWarmth: 0.4,
            xdrBoostEnabled: true,
            xdrBoostIntensity: 1.0
        )
        let lockedDimmed = LiveDisplayControlBackend.resolvedGammaSettings(
            dimmedBoost,
            isBuiltIn: true,
            currentEDRHeadroom: 10.8,
            maxPotentialEDRHeadroom: 16.0,
            isScreenLocked: true,
            isScreenSleeping: false,
            isXDRTriggerActive: true
        )
        XCTAssertFalse(lockedDimmed.xdrBoostEnabled)
        XCTAssertEqual(lockedDimmed.softwareBrightness, 0.7, accuracy: 0.001)
        XCTAssertEqual(lockedDimmed.colorWarmth, 0.4, accuracy: 0.001)
        XCTAssertEqual(lockedDimmed.xdrBoostGain, 1.0, accuracy: 0.001)

        // 2. DisplayControlManager sleep -> wake-to-lockscreen -> unlock flow
        final class LockAwareXDRBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var isScreenLocked: Bool = false
            var xdrPaused: Bool = false
            var simulatedCurEDR: Double = 8.0
            var simulatedTopRed: Float = 1.0
            var xdrEnableCount: Int = 0

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                let sig = "1552-41038-1-Built-in Retina Display"
                let s = savedSettings[sig] ?? DisplayPerScreenSettings()
                return [
                    ManagedDisplayInfo(
                        id: 1,
                        name: "Built-in Retina Display",
                        vendorID: 1552,
                        modelID: 41038,
                        serialNumber: 1,
                        isBuiltIn: true,
                        isMain: true,
                        supportsNativeBrightness: true,
                        supportsXDRBoost: true,
                        currentEDRHeadroom: simulatedCurEDR,
                        maxPotentialEDRHeadroom: 16.0,
                        softwareBrightness: s.softwareBrightness,
                        colorWarmth: s.colorWarmth,
                        xdrBoostEnabled: s.xdrBoostEnabled,
                        xdrBoostIntensity: s.xdrBoostIntensity
                    )
                ]
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool { true }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func effectiveGammaSettings(_ settings: DisplayPerScreenSettings, for display: ManagedDisplayInfo) -> DisplayPerScreenSettings {
                LiveDisplayControlBackend.resolvedGammaSettings(
                    settings,
                    isBuiltIn: true,
                    currentEDRHeadroom: simulatedCurEDR,
                    maxPotentialEDRHeadroom: 16.0,
                    isScreenLocked: isScreenLocked,
                    isScreenSleeping: xdrPaused,
                    isXDRTriggerActive: !xdrPaused
                )
            }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
                let safe: DisplayPerScreenSettings
                if settings.xdrBoostEnabled {
                    if isScreenLocked || xdrPaused || simulatedCurEDR <= 1.22 {
                        var stripped = settings
                        stripped.xdrBoostEnabled = false
                        safe = stripped
                    } else {
                        let safeCeiling = LiveDisplayControlBackend.highlightSafeEDRHeadroom(min(simulatedCurEDR, 16.0))
                        var clamped = settings
                        let safeGain = max(1.0, min(settings.xdrBoostGain, safeCeiling))
                        clamped.xdrBoostIntensity = max(0.0, min(1.0, safeGain - 1.0))
                        safe = clamped
                    }
                } else {
                    safe = settings
                }
                simulatedTopRed = Float(safe.softwareBrightness * safe.xdrBoostGain)
                return true
            }
            func restoreAllColorTables() { simulatedTopRed = 1.0 }
            func gammaTableTopRed(for displayID: CGDirectDisplayID) -> Float? { simulatedTopRed }
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {
                if enabled { xdrEnableCount += 1 }
            }
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) { xdrPaused = paused }
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? { nil }
            func disableVirtualDisplay(presetID: UUID) {}
            func disableAllVirtualDisplays() {}
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { nil }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { [] }
        }

        let suiteName = "com.coolmac.tests.xdrlock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = LockAwareXDRBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )
        defer { manager.cleanupOnTermination() }

        // Enable XDR boost while unlocked
        manager.setXDRBoost(enabled: true, intensity: 1.0, for: 1)
        XCTAssertEqual(backend.simulatedTopRed, Float(expectedFullGammaGain), accuracy: 0.01)

        // Closing lid / sleeping must immediately clear >1.0 LUT boost and pause XDR
        manager.handleScreenSleep(true)
        XCTAssertTrue(backend.xdrPaused)
        XCTAssertEqual(backend.simulatedTopRed, 1.0, accuracy: 0.01)

        // Opening lid onto Lock Screen must keep XDR paused and LUT at 1.0 even across display reconfiguration
        backend.isScreenLocked = true
        backend.simulatedCurEDR = 1.20
        manager.handleScreenSleep(false)
        manager.refreshDisplays(queryDDC: false)
        XCTAssertTrue(manager.isScreenLocked)
        XCTAssertTrue(backend.xdrPaused)
        XCTAssertEqual(backend.simulatedTopRed, 1.0, accuracy: 0.01)
        XCTAssertTrue(manager.displays[0].xdrBoostEnabled)

        // Unlocking when EDR is still ramping at 1.20 keeps LUT at 1.0 (no highlight clipping)
        backend.isScreenLocked = false
        manager.handleScreenLock(false)
        XCTAssertFalse(manager.isScreenLocked)
        XCTAssertFalse(backend.xdrPaused)
        XCTAssertEqual(backend.simulatedTopRed, 1.0, accuracy: 0.01)

        // Once EDR headroom ramps up and screen refreshes / watchdog runs, full gamma-encoded boost engages cleanly
        backend.simulatedCurEDR = 8.0
        manager.refreshDisplays(queryDDC: false)
        XCTAssertEqual(backend.simulatedTopRed, Float(expectedFullGammaGain), accuracy: 0.01)

        // Locking with dimmer + warmth active preserves dimmer (0.7) while stripping >1.0 XDR boost
        manager.setSoftwareBrightness(0.7, for: 1)
        XCTAssertEqual(backend.simulatedTopRed, Float(0.7 * expectedFullGammaGain), accuracy: 0.01)
        backend.isScreenLocked = true
        manager.handleScreenLock(true)
        XCTAssertTrue(backend.xdrPaused)
        XCTAssertEqual(backend.simulatedTopRed, 0.7, accuracy: 0.01)
    }

    @MainActor
    func testXDRWakeResidualLUTCleanupAndLockRaceProtection() throws {
        final class ResidualWakeBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var isScreenLocked: Bool = false
            var xdrPaused: Bool = false
            var simulatedCurEDR: Double = 8.0
            var topRedByDisplay: [CGDirectDisplayID: Float] = [1: 1.0, 2: 1.0]
            var sleepPauseCalls: [Bool] = []

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                let s1 = savedSettings["1552-41038-1-Built-in Retina Display"] ?? DisplayPerScreenSettings()
                let s2 = savedSettings["8547-10020-0-G27M2Pro"] ?? DisplayPerScreenSettings()
                return [
                    ManagedDisplayInfo(
                        id: 1,
                        name: "Built-in Retina Display",
                        vendorID: 1552,
                        modelID: 41038,
                        serialNumber: 1,
                        isBuiltIn: true,
                        isMain: true,
                        supportsNativeBrightness: true,
                        supportsXDRBoost: true,
                        currentEDRHeadroom: simulatedCurEDR,
                        maxPotentialEDRHeadroom: 16.0,
                        softwareBrightness: s1.softwareBrightness,
                        colorWarmth: s1.colorWarmth,
                        xdrBoostEnabled: s1.xdrBoostEnabled,
                        xdrBoostIntensity: s1.xdrBoostIntensity
                    ),
                    ManagedDisplayInfo(
                        id: 2,
                        name: "G27M2Pro",
                        vendorID: 8547,
                        modelID: 10020,
                        serialNumber: 0,
                        isBuiltIn: false,
                        supportsDDC: true,
                        supportsXDRBoost: false,
                        softwareBrightness: s2.softwareBrightness,
                        colorWarmth: s2.colorWarmth,
                        xdrBoostEnabled: false,
                        xdrBoostIntensity: s2.xdrBoostIntensity
                    )
                ]
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool { true }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func effectiveGammaSettings(_ settings: DisplayPerScreenSettings, for display: ManagedDisplayInfo) -> DisplayPerScreenSettings {
                LiveDisplayControlBackend.resolvedGammaSettings(
                    settings,
                    isBuiltIn: display.isBuiltIn,
                    currentEDRHeadroom: display.isBuiltIn ? simulatedCurEDR : 1.0,
                    maxPotentialEDRHeadroom: display.isBuiltIn ? 16.0 : 1.0,
                    isScreenLocked: isScreenLocked,
                    isScreenSleeping: xdrPaused,
                    isXDRTriggerActive: !xdrPaused
                )
            }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
                let safe: DisplayPerScreenSettings
                if settings.xdrBoostEnabled {
                    if displayID != 1 || isScreenLocked || xdrPaused || simulatedCurEDR <= 1.22 {
                        var stripped = settings
                        stripped.xdrBoostEnabled = false
                        safe = stripped
                    } else {
                        let safeCeiling = LiveDisplayControlBackend.highlightSafeEDRHeadroom(min(simulatedCurEDR, 16.0))
                        var clamped = settings
                        let safeGain = max(1.0, min(settings.xdrBoostGain, safeCeiling))
                        clamped.xdrBoostIntensity = max(0.0, min(1.0, safeGain - 1.0))
                        safe = clamped
                    }
                } else {
                    safe = settings
                }
                topRedByDisplay[displayID] = Float(safe.softwareBrightness * safe.xdrBoostGain)
                return true
            }
            func restoreAllColorTables() {
                topRedByDisplay[1] = 1.0
                topRedByDisplay[2] = 1.0
            }
            func gammaTableTopRed(for displayID: CGDirectDisplayID) -> Float? {
                topRedByDisplay[displayID]
            }
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {
                xdrPaused = paused
                sleepPauseCalls.append(paused)
            }
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? { nil }
            func disableVirtualDisplay(presetID: UUID) {}
            func disableAllVirtualDisplays() {}
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { nil }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { [] }
        }

        let suiteName = "com.coolmac.tests.xdrwakerace.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = ResidualWakeBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )
        defer { manager.cleanupOnTermination() }
        let expectedFullGammaGain = Float(pow(2.0, 1.0 / 2.2))

        // 1. Enable XDR boost on built-in display (softwareBrightness = 1.0, so non-XDR is neutral)
        manager.setXDRBoost(enabled: true, intensity: 1.0, for: 1)
        XCTAssertEqual(backend.topRedByDisplay[1] ?? 0, expectedFullGammaGain, accuracy: 0.01)

        // 2. Redundant sleep signals (willSleep + screensDidSleep) only pause XDR once
        manager.handleScreenSleep(true)
        manager.handleScreenSleep(true)
        XCTAssertEqual(backend.sleepPauseCalls, [true])
        XCTAssertEqual(backend.topRedByDisplay[1] ?? 0, 1.0, accuracy: 0.01)

        // 3. Simulate WindowServer restoring stale 2.0x LUT while waking onto Lock Screen
        backend.isScreenLocked = true
        backend.simulatedCurEDR = 1.20
        manager.handleScreenSleep(false)
        backend.topRedByDisplay[1] = 2.0
        manager.refreshDisplays(queryDDC: false)
        XCTAssertEqual(backend.topRedByDisplay[1] ?? 0, 1.0, accuracy: 0.01, "Residual >1.0 LUT on neutral display must be cleared on Lock Screen")
        XCTAssertTrue(backend.xdrPaused)

        // 4. Race condition: didWake fires before loginwindow locks (isScreenLocked momentarily false at 1.20x EDR),
        //    then screensDidWake arrives once Lock Screen is engaged
        manager.handleScreenSleep(true)
        backend.isScreenLocked = false
        backend.simulatedCurEDR = 1.20
        manager.handleScreenSleep(false)
        XCTAssertEqual(backend.topRedByDisplay[1] ?? 0, 1.0, accuracy: 0.01)
        backend.isScreenLocked = true
        backend.topRedByDisplay[1] = 1.8
        manager.handleScreenSleep(false)
        XCTAssertTrue(manager.isScreenLocked)
        XCTAssertTrue(backend.xdrPaused)
        XCTAssertEqual(backend.topRedByDisplay[1] ?? 0, 1.0, accuracy: 0.01)

        // 5. Mixed displays while locked: display 2 has 0.7 dimming, display 1 has neutral non-XDR + residual 2.0x LUT
        backend.isScreenLocked = false
        backend.simulatedCurEDR = 8.0
        manager.handleScreenLock(false)
        manager.setSoftwareBrightness(0.7, for: 2)
        XCTAssertEqual(backend.topRedByDisplay[1] ?? 0, expectedFullGammaGain, accuracy: 0.01)
        XCTAssertEqual(backend.topRedByDisplay[2] ?? 0, 0.7, accuracy: 0.01)

        backend.isScreenLocked = true
        manager.handleScreenLock(true)
        backend.topRedByDisplay[1] = 2.0 // simulate stale/restored LUT while another display has dimming
        manager.refreshDisplays(queryDDC: false)
        XCTAssertEqual(backend.topRedByDisplay[1] ?? 0, 1.0, accuracy: 0.01, "Display 1 must still be reset to 1.0 even when Display 2 has non-neutral dimming")
        XCTAssertEqual(backend.topRedByDisplay[2] ?? 0, 0.7, accuracy: 0.01)
    }

    @MainActor
    func testXDRContinuousBrightnessKeyBurstDoesNotFlashOrResetColorSync() throws {
        // 1. targetEDRValue is constant for a given intensity and does not vary with maxPotentialEDR
        XCTAssertEqual(XDRBrightnessBoostService.targetEDRValue(intensity: 0.85, isNotchHidden: true), 3.55, accuracy: 0.001)
        XCTAssertEqual(XDRBrightnessBoostService.targetEDRValue(intensity: 0.85, isNotchHidden: false), 1.425, accuracy: 0.001)

        // 2. hasEDRDropped avoids false positives when maxPotentialEDR shrinks at high SDR brightness
        XCTAssertTrue(XDRBrightnessBoostService.hasEDRDropped(currentEDR: 1.15, maxPotentialEDR: 8.0))
        XCTAssertFalse(XDRBrightnessBoostService.hasEDRDropped(currentEDR: 1.85, maxPotentialEDR: 8.0))
        XCTAssertFalse(XDRBrightnessBoostService.hasEDRDropped(currentEDR: 1.32, maxPotentialEDR: 1.40))
        XCTAssertFalse(XDRBrightnessBoostService.hasEDRDropped(currentEDR: 1.16, maxPotentialEDR: 1.20))

        // 3. Rapid didChangeScreenParametersNotification bursts (holding brightness up key) coalesce
        //    and never trigger mid-ramp applyGamma or global restoreAllColorTables() flashes.
        final class BrightnessBurstBackend: DisplayControlBackend {
            var isVirtualDisplaySupported: Bool = true
            var simulatedCurEDR: Double = 4.0
            var simulatedMaxEDR: Double = 8.0
            var simulatedTopRed: Float = 1.0
            var fetchCount: Int = 0
            var applyGammaCount: Int = 0
            var restoreColorTablesCount: Int = 0

            func fetchDisplays(
                savedSettings: [String: DisplayPerScreenSettings],
                activeVirtualIDs: Set<CGDirectDisplayID>,
                queryDDC: Bool,
                onDDCUpdate: @escaping @MainActor (CGDirectDisplayID, Int?, Int?, Int?, Bool?, UInt16?) -> Void
            ) -> [ManagedDisplayInfo] {
                fetchCount += 1
                let sig = "1552-41038-1-Built-in Retina Display"
                let s = savedSettings[sig] ?? DisplayPerScreenSettings()
                return [
                    ManagedDisplayInfo(
                        id: 1,
                        name: "Built-in Retina Display",
                        vendorID: 1552,
                        modelID: 41038,
                        serialNumber: 1,
                        isBuiltIn: true,
                        isMain: true,
                        supportsNativeBrightness: true,
                        supportsXDRBoost: true,
                        currentEDRHeadroom: simulatedCurEDR,
                        maxPotentialEDRHeadroom: simulatedMaxEDR,
                        softwareBrightness: s.softwareBrightness,
                        colorWarmth: s.colorWarmth,
                        xdrBoostEnabled: s.xdrBoostEnabled,
                        xdrBoostIntensity: s.xdrBoostIntensity
                    )
                ]
            }
            func setNativeBrightness(_ brightness: Double, for displayID: CGDirectDisplayID) -> Bool { true }
            func writeDDC(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) {}
            func applyMode(_ mode: DisplayModeDescriptor, to displayID: CGDirectDisplayID) -> Bool { true }
            func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID?) -> Bool { true }
            func setMainDisplay(_ displayID: CGDirectDisplayID) -> Bool { true }
            func effectiveGammaSettings(_ settings: DisplayPerScreenSettings, for display: ManagedDisplayInfo) -> DisplayPerScreenSettings {
                LiveDisplayControlBackend.resolvedGammaSettings(
                    settings,
                    isBuiltIn: true,
                    currentEDRHeadroom: simulatedCurEDR,
                    maxPotentialEDRHeadroom: simulatedMaxEDR,
                    isScreenLocked: false,
                    isScreenSleeping: false,
                    isXDRTriggerActive: true
                )
            }
            func applyGamma(_ settings: DisplayPerScreenSettings, to displayID: CGDirectDisplayID) -> Bool {
                applyGammaCount += 1
                let safe: DisplayPerScreenSettings
                if settings.xdrBoostEnabled {
                    if simulatedMaxEDR <= 1.05 || simulatedCurEDR <= 1.22 {
                        var stripped = settings
                        stripped.xdrBoostEnabled = false
                        safe = stripped
                    } else {
                        let safeCeiling = LiveDisplayControlBackend.highlightSafeEDRHeadroom(min(simulatedCurEDR, simulatedMaxEDR))
                        var clamped = settings
                        let safeGain = max(1.0, min(settings.xdrBoostGain, safeCeiling))
                        clamped.xdrBoostIntensity = max(0.0, min(1.0, safeGain - 1.0))
                        safe = clamped
                    }
                } else {
                    safe = settings
                }
                simulatedTopRed = Float(safe.softwareBrightness * safe.xdrBoostGain)
                return true
            }
            func restoreAllColorTables() {
                restoreColorTablesCount += 1
                simulatedTopRed = 1.0
            }
            func gammaTableTopRed(for displayID: CGDirectDisplayID) -> Float? { simulatedTopRed }
            func setXDRBoost(enabled: Bool, intensity: Double, for displayID: CGDirectDisplayID) {}
            func disableAllXDRBoosts() {}
            func setXDRSleepPaused(_ paused: Bool) {}
            func enableVirtualDisplay(_ preset: VirtualDisplayPresetConfig) -> CGDirectDisplayID? { nil }
            func disableVirtualDisplay(presetID: UUID) {}
            func disableAllVirtualDisplays() {}
            func activeVirtualDisplayID(for presetID: UUID) -> CGDirectDisplayID? { nil }
            func allActiveVirtualDisplayIDs() -> Set<CGDirectDisplayID> { [] }
        }

        let suiteName = "com.coolmac.tests.xdrbrightnessburst.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = BrightnessBurstBackend()
        let manager = DisplayControlManager(
            backend: backend,
            userDefaults: defaults,
            observeSystemNotifications: false,
            autoLoadDisplays: true
        )
        defer { manager.cleanupOnTermination() }
        manager.screenParametersDebounceInterval = 0.08

        // Enable XDR boost at 85% (gamma-encoded LUT gain = 1.85^(1/2.2) ≈ 1.323)
        let expected85GammaGain = Float(pow(1.85, 1.0 / 2.2))
        manager.setXDRBoost(enabled: true, intensity: 0.85, for: 1)
        XCTAssertEqual(backend.simulatedTopRed, expected85GammaGain, accuracy: 0.01)
        let baselineFetches = backend.fetchCount
        let baselineGammaApplies = backend.applyGammaCount
        let baselineRestores = backend.restoreColorTablesCount

        // Simulate 12 rapid brightness-up key steps (decreasing maxEDR & momentarily dipping curEDR)
        let simulatedMaxSteps = [7.2, 6.4, 5.6, 4.9, 4.2, 3.6, 3.1, 2.7, 2.3, 2.1, 2.0, 1.95]
        for stepMax in simulatedMaxSteps {
            backend.simulatedMaxEDR = stepMax
            backend.simulatedCurEDR = max(1.18, stepMax * 0.65)
            manager.handleScreenParametersChanged()
        }

        // Immediately during the burst, zero refreshes, zero gamma writes, and zero ColorSync resets occurred
        XCTAssertEqual(backend.fetchCount, baselineFetches)
        XCTAssertEqual(backend.applyGammaCount, baselineGammaApplies)
        XCTAssertEqual(backend.restoreColorTablesCount, baselineRestores)

        // After the user releases the brightness key and EDR settles at 1.95, the fast path skips heavy
        // fetchDisplays enumeration and issues zero redundant gamma writes when LUT has not drifted.
        backend.simulatedCurEDR = 1.95
        RunLoop.current.run(until: Date().addingTimeInterval(0.16))
        XCTAssertEqual(backend.fetchCount, baselineFetches, "Brightness key burst should use fast path without re-enumerating displays")
        XCTAssertEqual(backend.applyGammaCount, baselineGammaApplies, "No redundant CGSetDisplayTransferByTable when LUT has not drifted")
        XCTAssertEqual(backend.restoreColorTablesCount, baselineRestores, "Never call global restoreAllColorTables while XDR Boost is enabled")

        // If live EDR headroom genuinely collapses to SDR baseline (<= 1.22) outside a brightness burst,
        // the hard safety barrier drops the LUT to 1.0 without triggering a global ColorSync reset.
        backend.simulatedCurEDR = 1.15
        manager.handleScreenParametersChanged()
        RunLoop.current.run(until: Date().addingTimeInterval(0.16))
        XCTAssertEqual(backend.restoreColorTablesCount, baselineRestores, "Must not trigger global ColorSync reset while XDR Boost is enabled")
        XCTAssertEqual(backend.simulatedTopRed, 1.0, accuracy: 0.01)

        // Stepping DOWN from max hardware brightness (where curEDR is clamped at ~1.60x) must NOT
        // raise the gamma LUT back up as curEDR rises, preventing jump-back-to-brightest flashes
        let expectedClamped160Gain = Float(LiveDisplayControlBackend.highlightSafeEDRHeadroom(1.60))
        backend.simulatedCurEDR = 1.60
        backend.simulatedMaxEDR = 1.60
        manager.setXDRBoost(enabled: true, intensity: 0.85, for: 1)
        XCTAssertEqual(backend.simulatedTopRed, expectedClamped160Gain, accuracy: 0.01)
        let beforeDimDownGamma = backend.applyGammaCount
        for risingEDR in [1.75, 1.95, 2.30, 3.20] {
            backend.simulatedCurEDR = risingEDR
            backend.simulatedMaxEDR = risingEDR
            manager.handleScreenParametersChanged()
            RunLoop.current.run(until: Date().addingTimeInterval(0.12))
            XCTAssertEqual(backend.simulatedTopRed, expectedClamped160Gain, accuracy: 0.01, "Dimming from max brightness must keep LUT steady instead of jumping back up")
        }
        XCTAssertEqual(backend.applyGammaCount, beforeDimDownGamma, "Zero gamma rewrites when stepping down from max brightness")

        // Turning XDR Boost off cleanly calls restoreAllColorTables()
        manager.setXDRBoost(enabled: false, for: 1)
        XCTAssertGreaterThan(backend.restoreColorTablesCount, baselineRestores)
    }
}
