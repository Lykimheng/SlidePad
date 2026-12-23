//
//  PointerGuard.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import CoreGraphics
import Foundation

final class PointerGuard {
    static let shared = PointerGuard()

    private struct State {
        var mode = PointerMode.normal
        var anchor = CGPoint.zero
        var lastClick = -TimeInterval.infinity
        var lastKey = -TimeInterval.infinity
        var lastFrame = -TimeInterval.infinity
        var swallowClickUntil = -TimeInterval.infinity
        var swallowedButtons: Set<Int64> = []
        var warping = false
        var running = false
    }

    private let state = Protected(State())
    private var tap: CFMachPort?
    private let warpQueue = DispatchQueue(label: "SlidePad.warp", qos: .userInteractive)
    var isRunning: Bool { state.read { $0.running } }
    var lastClickTime: TimeInterval { state.read { $0.lastClick } }
    var lastKeyTime: TimeInterval { state.read { $0.lastKey } }
    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel,
                                    .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .keyDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | CGEventMask(1) << $1.rawValue }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask,
                                          callback: { _, type, event, _ in PointerGuard.shared.handle(type, event) },
                                          userInfo: nil) else { return false }
        self.tap = tap
        let thread = Thread {
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "SlidePad event tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        state.write { $0.running = true }
        return true
    }

    func setMode(_ mode: PointerMode) {
        let location = mode == .normal ? nil : CGEvent(source: nil)?.location
        let previous = state.write { state -> PointerMode in
            let previous = state.mode
            if previous == .normal, let location { state.anchor = location }
            state.mode = mode
            return previous
        }
        guard previous != mode else { return }
        if previous == .normal { CGAssociateMouseAndMouseCursorPosition(0) }
        if mode == .normal { CGAssociateMouseAndMouseCursorPosition(1) }
    }

    func noteFrame(at time: TimeInterval) {
        state.write { $0.lastFrame = time }
    }
    
    func swallowTapClick() {
        let now = Clock.now
        state.write { $0.swallowClickUntil = now + 0.25 }
    }

    fileprivate func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let now = Clock.now
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .keyDown:
            state.write { $0.lastKey = now }
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if let anchor = anchor(at: now) {
                if event.location != anchor { warp(to: anchor) }
                return nil
            }
        case .scrollWheel:
            if state.read({ $0.mode == .captured }) { return nil }
        case .leftMouseDown, .rightMouseDown:
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            let swallow = state.write { state -> Bool in
                guard state.mode == .captured || now <= state.swallowClickUntil else {
                    state.lastClick = now
                    return false
                }
                state.swallowClickUntil = -.infinity
                state.swallowedButtons.insert(button)
                return true
            }
            if swallow { return nil }
        case .leftMouseUp, .rightMouseUp:
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            if state.write({ $0.swallowedButtons.remove(button) != nil }) { return nil }
        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }
    
    private func anchor(at now: TimeInterval) -> CGPoint? {
        let (mode, anchor, lastFrame) = state.read { ($0.mode, $0.anchor, $0.lastFrame) }
        guard mode != .normal else { return nil }
        guard now - lastFrame < 0.5 else {
            setMode(.normal)
            return nil
        }
        return anchor
    }

    private func warp(to point: CGPoint) {
        let busy = state.write { state -> Bool in
            defer { state.warping = true }
            return state.warping
        }
        guard !busy else { return }
        warpQueue.async { [state] in
            CGWarpMouseCursorPosition(point)
            state.write { $0.warping = false }
        }
    }
}
