# CoolMac (macOS 14.0+ Sonoma & Sequoia)

[![Release](https://img.shields.io/badge/release-v1.3.3-blue.svg)](https://coolmac.pages.dev)
[![Download](https://img.shields.io/badge/download-CoolMac.dmg-success.svg)](https://coolmac.pages.dev/CoolMac.dmg)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org)
[![Platform](https://img.shields.io/badge/platform-macOS-lightgrey.svg)](https://apple.com/macos)

A production-grade, Apple HIG-compliant macOS Fan Controller & Battery Power Telemetry application built with Swift 6 and SwiftUI.

🌐 **Website**: [coolmac.pages.dev](https://coolmac.pages.dev)  
📦 **Download**: [CoolMac.dmg](https://coolmac.pages.dev/CoolMac.dmg)  
🐙 **GitHub**: [github.com/marco-crypto-debug/coolmac](https://github.com/marco-crypto-debug/coolmac)

---

## ⚡ Available Editions

| Feature / Metric | 🍃 Low Power Edition (`CoolMac`) |
| :--- | :--- |
| **Background Polling Rate** | **5.0 seconds** (adaptive closed-UI eco loop) |
| **Active UI Polling Rate** | 2.0 seconds |
| **Background Energy Draw** | **< 0.02 W** (near-zero, battery friendly) |
| **Default Startup Preset** | Auto (System) / Balanced |
| **Thermal Spike Reaction** | Standard polling |
| **Best For** | MacBook battery daily travel, meetings, silent rooms |
| **DMG Installer** | [CoolMac.dmg](https://coolmac.pages.dev/CoolMac.dmg) |
| **Source Code** | [marco-crypto-debug/coolmac](https://github.com/marco-crypto-debug/coolmac) |

---

## Highlights

- **Dynamic Menu Bar Trio Icon**: Real-time vector-rendered menu bar indicator displaying fan RPM, CPU/SoC temperatures, and battery level in adaptive light/dark appearance.
- **Power & Battery Telemetry**: Native AppleSMC power rail monitoring, Sankey battery power flow, 2×2 Quad Telemetry Graphs (Battery Level, Battery Temperature, Power Consumption, and Maximum Capacity).
- **Silent & Precision Damping Fan Control**: 2,000 RPM → 0 RPM magnetic damping slider with zero-stop capability while preserving the 95°C hardware safety watchdog.
- **Power-Source Auto-Switch**: Automatically switch presets when plugging in or running on battery.
- **Zero Background Daemons**: Hardened on-demand helper tool adhering strictly to least privilege (zero LaunchDaemons, zero background battery drain).

## Architecture

- **App Lifecycle & Status Item** (`MacFanControllerApp.swift`, `StatusBarController.swift`):
  - Menu-bar-only `LSUIElement` `.accessory` app with custom AppKit `NSStatusItem` + dynamic `NSPopover`.
  - On-demand `DashboardWindowController` for the full-featured multi-tab Dashboard.


- **Low-Level SMC & HID Engine** (`SMCService.swift`):
  - Byte-for-byte C-struct bindings (`SMCKeyData_t`, `SMCVersion`, `SMCPLimitData`, `SMCKeyInfoData`, `SMCBytes`) matching the AppleSMC kernel 80-byte memory layout.
  - Native `IOConnectCallStructMethod` (selector 2, keyinfo 9, read 5, write 6).
  - Multi-format data decoder supporting `flt ` (IEEE-754 32-bit float for Apple Silicon), `fpe2`, `sp78`, `ui8 `, `ui16`, and `ui32`.
  - Dynamic `IOHIDEventSystemClient` thermal sensor fallback enumerating SoC die, cluster, GPU, Neural Engine (ANE), storage, and battery temperatures on Apple Silicon (M1/M2/M3/M4).

- **Privileged SMC Writing & XPC Daemon** (`PrivilegedSMCWriter.swift` & `MacFanHelper`):
  - Modern `SMAppService.daemon` architecture using `SMCHelperProtocol` over `NSXPCConnection` for root-level SMC register modification.
  - Local helper / `sudo` fallback execution mode for immediate local testing without requiring paid Enterprise Developer ID provisioning.

- **Presets & Interactive Curve Engine** (`FanPreset.swift` & `CurveEditorView.swift`):
  - Built-in presets: `Auto (System)`, `Silent`, `Balanced`, `Turbo`, `Max (Full Blast)`.
  - 4-point interactive curve editor using draggable control points with piecewise linear interpolation.
  - Sensor binding to CPU Average, GPU Peak, or Neural Engine (ANE).
  - Persisted via `Codable` and `UserDefaults`.

- **Safety & Watchdog**:
  - Automatically trips when CPU temperature hits 95°C and restores Apple native Auto cooling.
  - Restores Auto mode on `NSApplication.willTerminateNotification`.

- **Virtual Hardware Simulation Mode**:
  - Automatically activates on fanless Macs (when `FNum == 0`) with realistic thermal inertia and RPM acceleration/deceleration physics.

## Building and Running

### Build the Application
```bash
swift build
```

### Run Hardware Telemetry & Verification CLI
```bash
swift run MacFanController --verify
```

### Run Unit and Integration Tests
```bash
swift test
```

### Launch the Application
```bash
swift run MacFanController
```
