//
//  EdgeController.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import AppKit

final class EdgeController: GestureEngineDelegate {
    static let shared = EdgeController()
    var onChange: (() -> Void)?
    private let settings = Protected((config: GestureConfig(), haptics: HapticStrength.medium))
    private let engines = Protected([Int: GestureEngine]())
    private let currentDevice = Protected(UInt64(0))
    private let refreshScheduled = Protected(false)
    private let receivedFrames = Protected(false)

    func apply(_ config: GestureConfig, haptics: HapticStrength) {
        settings.write { $0 = (config, haptics) }
    }

    func handle(_ touches: [Touch], from device: Trackpad.Device) {
        let now = Clock.now
        PointerGuard.shared.noteFrame(at: now)
        let received = receivedFrames.write { received -> Bool in
            defer { received = true }
            return received
        }
        if !received {
            logger.notice("Receiving trackpad frames")
        }
        let engine = engines.write { engines -> GestureEngine in
            let key = Int(bitPattern: device.ref)
            if let engine = engines[key] { return engine }
            let engine = GestureEngine(aspect: device.aspect)
            engine.delegate = self
            engines[key] = engine
            return engine
        }
        currentDevice.write { $0 = device.deviceID }
        engine.process(touches, config: settings.read { $0.config }, at: now)
    }

    func resetEngines() {
        engines.write { $0.removeAll() }
        PointerGuard.shared.setMode(.normal)
    }

    // MARK: GestureEngineDelegate

    func currentModifiers() -> Modifiers {
        let flags = CGEventSource.flagsState(.combinedSessionState)
        var modifiers: Modifiers = []
        if flags.contains(.maskSecondaryFn) { modifiers.insert(.fn) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        return modifiers
    }

    func isTyping() -> Bool {
        Clock.now - PointerGuard.shared.lastKeyTime < 0.5
    }

    func lastClickTime() -> TimeInterval {
        PointerGuard.shared.lastClickTime
    }

    func value(of level: Level) -> Double? {
        logger.notice("Slide started: \(level == .brightness ? "brightness" : "volume", privacy: .public)")
        return switch level {
        case .brightness: DisplayBrightness.level
        case .volume: SystemVolume.level
        }
    }

    func step(_ level: Level, by steps: Int, fine: Bool) {
        if PointerGuard.shared.isRunning {
            let key: SystemKey = switch level {
            case .brightness: steps > 0 ? .brightnessUp : .brightnessDown
            case .volume: steps > 0 ? .soundUp : .soundDown
            }
            DispatchQueue.main.async {
                for _ in 0..<abs(steps) { key.press(fine: fine) }
            }
        } else if level == .brightness, let current = DisplayBrightness.level {
            DisplayBrightness.setLevel(steppedLevel(current, by: steps, fine: fine))
        } else if level == .volume, let current = SystemVolume.level {
            SystemVolume.setLevel(steppedLevel(current, by: steps, fine: fine))
        }
        refreshPanelSoon()
    }

    func toggleMute() {
        logger.notice("Quick Mute")
        if PointerGuard.shared.isRunning {
            DispatchQueue.main.async { SystemKey.mute.press() }
        } else {
            SystemVolume.isMuted.toggle()
        }
        refreshPanelSoon()
    }

    func perform(_ action: MediaAction) {
        logger.notice("Media key: \(String(describing: action), privacy: .public)")
        let key: SystemKey = switch action {
        case .next: .next
        case .previous: .previous
        case .playPause: .playPause
        }
        DispatchQueue.main.async { key.press() }
    }

    func tick() {
        Haptics.shared.play(settings.read { $0.haptics }, on: currentDevice.current)
    }

    func setPointerMode(_ mode: PointerMode) {
        PointerGuard.shared.setMode(mode)
    }

    func swallowTapClick() {
        PointerGuard.shared.swallowTapClick()
    }

    private func refreshPanelSoon() {
        let scheduled = refreshScheduled.write { scheduled -> Bool in
            defer { scheduled = true }
            return scheduled
        }
        guard !scheduled else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
            refreshScheduled.write { $0 = false }
            onChange?()
        }
    }
}
