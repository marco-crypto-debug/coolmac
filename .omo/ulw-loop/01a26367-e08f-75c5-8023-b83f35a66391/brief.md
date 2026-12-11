Add a real-time, persisted Spatial Surround Intensity setting (0%-100%, default 100%) to CoolMac Cinema Mode.

1. Implement thread-safe spatial surround intensity (0.0...1.0, default 1.0) with zipper-free per-sample smoothing in CinemaAudioDSP.swift and persisted Observable intensity state + live DSP propagation in CinemaSoundManager.swift.
2. Add compact bilingual (EN / zh-Hant) spatial surround intensity sliders with percentage readout to MenuBarPopupView.swift and DashboardView.swift when Cinema Mode is enabled.
3. Add unit tests and offscreen NSHostingView light/dark verification in CinemaSoundTests.swift, verify swift test and swift build -c release pass, and update AGENT_MEMORY.md.
