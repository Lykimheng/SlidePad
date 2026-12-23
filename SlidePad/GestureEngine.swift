//
//  GuesterEngine.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import Foundation

struct Touch: Equatable {
    var id: Int32
    var x: Double
    var y: Double
}

enum Level: Hashable {
    case brightness, volume
}

enum MediaAction: Equatable {
    case next, previous, playPause
}

struct Modifiers: OptionSet {
    let rawValue: Int
    static let fn = Modifiers(rawValue: 1 << 0)
    static let option = Modifiers(rawValue: 1 << 1)
    static let shift = Modifiers(rawValue: 1 << 2)
}

func steppedLevel(_ value: Double, by steps: Int, fine: Bool) -> Double {
    let lines = fine ? 64.0 : 16.0
    let position = value * lines
    let snapped = steps > 0 ? (position + 1e-6).rounded(.down) : (position - 1e-6).rounded(.up)
    return min(max((snapped + Double(steps)) / lines, 0), 1)
}

struct Zones: OptionSet {
    let rawValue: Int
    static let left = Zones(rawValue: 1 << 0)
    static let right = Zones(rawValue: 1 << 1)
    static let bottom = Zones(rawValue: 1 << 2)
    /// The top corner on the volume side, for Quick Mute.
    static let corner = Zones(rawValue: 1 << 3)
    static let sides: Zones = [.left, .right]
}

struct GestureConfig: Equatable {
    var enabled = true
    var edgeWidth = 0.05
    var sensitivity = 1.5
    var swapSides = false
    var bottomQuarterOnly = false
    var requireModifier = false
    var freezeCursor = true
    var fineControl = true
    var quickMute = true
    var mediaStrip = true
    var tapPlayPause = false

    func level(onLeft: Bool) -> Level {
        onLeft == swapSides ? .volume : .brightness
    }
}

enum PointerMode: Equatable {
    case normal
    case held
    case captured
}

protocol GestureEngineDelegate: AnyObject {
    func currentModifiers() -> Modifiers
    func isTyping() -> Bool
    func lastClickTime() -> TimeInterval
    func value(of level: Level) -> Double?
    func step(_ level: Level, by steps: Int, fine: Bool)
    func toggleMute()
    func perform(_ action: MediaAction)
    func tick()
    func setPointerMode(_ mode: PointerMode)
    func swallowTapClick()
}

final class GestureEngine {
    static let decideDistance = 0.02
    static let axisRatio = 1.5
    static let swipeDistance = 0.16
    static let tapDistance = 0.02
    static let tapDuration: TimeInterval = 0.3
    static let doubleTapGap: TimeInterval = 0.45
    static let decideTimeout: TimeInterval = 1
    static let frameGap: TimeInterval = 0.5

    weak var delegate: GestureEngineDelegate?
    let aspect: Double

    private struct Track {
        let id: Int32
        let startX: Double
        let startY: Double
        let startTime: TimeInterval
        let zones: Zones
        var lastY: Double
        var travel = 0.0
    }

    private enum Phase {
        case idle
        case deciding(Track)
        case sliding(Track, Level, value: Double)
        case swiping(Track)
        case done(Int32)
    }

    private var phase = Phase.idle
    private var fingersDown: Set<Int32> = []
    private var lastFrame = -TimeInterval.infinity
    private var lastCornerTap = -TimeInterval.infinity
    private var lastBottomTap = -TimeInterval.infinity

    init(aspect: Double) {
        self.aspect = aspect
    }

    func process(_ touches: [Touch], config: GestureConfig, at now: TimeInterval) {
        if now - lastFrame > Self.frameGap {
            reset()
            fingersDown = []
        }
        lastFrame = now
        let previous = fingersDown
        fingersDown = Set(touches.map(\.id))
        guard config.enabled, let delegate else { return reset() }

        switch phase {
        case .idle:
            if touches.count == 1, let touch = touches.first, !previous.contains(touch.id) {
                begin(touch, config: config, delegate: delegate, at: now)
            }
        case .deciding(let track):
            guard let touch = touches.first(where: { $0.id == track.id }) else {
                return lifted(track, config: config, delegate: delegate, at: now)
            }
            guard touches.count == 1 else { return reset() }
            decide(track, touch: touch, config: config, delegate: delegate, at: now)
        case .sliding(let track, let level, let value):
            guard let touch = touches.first(where: { $0.id == track.id }) else { return reset() }
            slide(track, level: level, from: value, to: touch, config: config, delegate: delegate)
        case .swiping(let track):
            guard let touch = touches.first(where: { $0.id == track.id }) else { return reset() }
            swipe(track, to: touch, delegate: delegate)
        case .done(let id):
            if !fingersDown.contains(id) { reset() }
        }
    }

    func reset() {
        if case .idle = phase { return }
        phase = .idle
        delegate?.setPointerMode(.normal)
    }

    func zones(at touch: Touch, config: GestureConfig, modifiers: Modifiers) -> Zones {
        var zones: Zones = []
        let width = config.edgeWidth
        let sidesAllowed = (!config.bottomQuarterOnly || touch.y <= 0.25)
            && (!config.requireModifier || !modifiers.isDisjoint(with: [.fn, .option]))
        if sidesAllowed {
            if touch.x <= width { zones.insert(.left) }
            if touch.x >= 1 - width { zones.insert(.right) }
        }
        if config.mediaStrip && touch.y <= min(width * aspect, 0.25) { zones.insert(.bottom) }
        if config.quickMute {
            let cornerWidth = max(width * 1.5, 0.08)
            let inColumn = config.swapSides ? touch.x <= cornerWidth : touch.x >= 1 - cornerWidth
            if inColumn && touch.y >= 1 - cornerWidth * aspect { zones.insert(.corner) }
        }
        return zones
    }

    private func begin(_ touch: Touch, config: GestureConfig, delegate: GestureEngineDelegate, at now: TimeInterval) {
        guard !delegate.isTyping() else { return }
        let modifiers = config.requireModifier ? delegate.currentModifiers() : []
        let zones = zones(at: touch, config: config, modifiers: modifiers)
        guard !zones.isEmpty else { return }
        phase = .deciding(Track(id: touch.id, startX: touch.x, startY: touch.y, startTime: now, zones: zones, lastY: touch.y))
        if config.freezeCursor && !zones.isDisjoint(with: [.left, .right, .bottom]) {
            delegate.setPointerMode(.held)
        }
    }

    private func decide(_ track: Track, touch: Touch, config: GestureConfig, delegate: GestureEngineDelegate, at now: TimeInterval) {
        var track = track
        let dx = (touch.x - track.startX) * aspect
        let dy = touch.y - track.startY
        let distance = (dx * dx + dy * dy).squareRoot()
        track.travel = max(track.travel, distance)

        guard distance >= Self.decideDistance else {
            if now - track.startTime > Self.decideTimeout { reset() } else { phase = .deciding(track) }
            return
        }
        guard delegate.lastClickTime() < track.startTime else { return reset() }

        if abs(dy) >= abs(dx) * Self.axisRatio && !track.zones.isDisjoint(with: .sides) {
            let level = config.level(onLeft: track.zones.contains(.left))
            guard let value = delegate.value(of: level) else { return reset() }
            if config.freezeCursor { delegate.setPointerMode(.captured) }
            track.lastY = track.startY  // count the distance it took to decide
            slide(track, level: level, from: value, to: touch, config: config, delegate: delegate)
        } else if abs(dx) >= abs(dy) * Self.axisRatio && track.zones.contains(.bottom) {
            if config.freezeCursor { delegate.setPointerMode(.captured) }
            swipe(track, to: touch, delegate: delegate)
        } else {
            reset()
        }
    }

    private func slide(_ track: Track, level: Level, from value: Double, to touch: Touch,
                       config: GestureConfig, delegate: GestureEngineDelegate) {
        var track = track
        let fine = config.fineControl && delegate.currentModifiers().isSuperset(of: [.shift, .option])
        let change = (touch.y - track.lastY) * config.sensitivity * (fine ? 0.25 : 1)
        track.lastY = touch.y
        let newValue = min(max(value + change, 0), 1)
        phase = .sliding(track, level, value: newValue)
        let lines = fine ? 64.0 : 16.0
        let steps = newValue > value
            ? Int((newValue * lines).rounded(.down) - (value * lines).rounded(.down))
            : -Int((value * lines).rounded(.up) - (newValue * lines).rounded(.up))
        guard steps != 0 else { return }
        delegate.tick()
        delegate.step(level, by: steps, fine: fine)
    }

    private func swipe(_ track: Track, to touch: Touch, delegate: GestureEngineDelegate) {
        let dx = (touch.x - track.startX) * aspect
        guard abs(dx) >= Self.swipeDistance else {
            phase = .swiping(track)
            return
        }
        phase = .done(track.id)
        delegate.perform(dx > 0 ? .next : .previous)
        delegate.tick()
    }

    private func lifted(_ track: Track, config: GestureConfig, delegate: GestureEngineDelegate, at now: TimeInterval) {
        reset()
        let click = delegate.lastClickTime()
        let pressed = click >= track.startTime && click <= now - 0.03
        guard now - track.startTime <= Self.tapDuration, track.travel <= Self.tapDistance, !pressed else { return }

        if track.zones.contains(.corner) {
            delegate.swallowTapClick()
            if now - lastCornerTap <= Self.doubleTapGap {
                lastCornerTap = -.infinity
                delegate.toggleMute()
                delegate.tick()
            } else {
                lastCornerTap = now
            }
        } else if track.zones.contains(.bottom) && config.tapPlayPause {
            delegate.swallowTapClick()
            if now - lastBottomTap <= Self.doubleTapGap {
                lastBottomTap = -.infinity
                delegate.perform(.playPause)
                delegate.tick()
            } else {
                lastBottomTap = now
            }
        }
    }
}
