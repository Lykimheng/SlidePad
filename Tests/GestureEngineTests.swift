// Tests for GestureEngine, driven by made-up trackpad frames. Run them with ./test.sh.
import Foundation

/// Stands in for the real system: records what the engine asks for.
final class Recorder: GestureEngineDelegate {
    var modifiers: Modifiers = []
    var typing = false
    var clickTime = -TimeInterval.infinity
    var levels: [Level: Double] = [.brightness: 0.5, .volume: 0.5]
    var changes: [Level] = []
    var fineSteps = 0
    var mutes = 0
    var actions: [MediaAction] = []
    var ticks = 0
    var modes: [PointerMode] = []
    var swallowed = 0

    func currentModifiers() -> Modifiers { modifiers }
    func isTyping() -> Bool { typing }
    func lastClickTime() -> TimeInterval { clickTime }
    func value(of level: Level) -> Double? { levels[level] }
    func step(_ level: Level, by steps: Int, fine: Bool) {
        levels[level] = steppedLevel(levels[level]!, by: steps, fine: fine)
        changes.append(level)
        if fine { fineSteps += abs(steps) }
    }
    func toggleMute() { mutes += 1 }
    func perform(_ action: MediaAction) { actions.append(action) }
    func tick() { ticks += 1 }
    func setPointerMode(_ mode: PointerMode) { if modes.last != mode { modes.append(mode) } }
    func swallowTapClick() { swallowed += 1 }
}

/// One engine on a 156 × 96 mm trackpad, fed a frame every 8 ms like the real one.
final class Scenario {
    let engine = GestureEngine(aspect: 1.625)
    let recorder = Recorder()
    var config = GestureConfig()
    var time: TimeInterval = 100

    init(_ configure: (inout GestureConfig) -> Void = { _ in }) {
        configure(&config)
        engine.delegate = recorder
    }

    func frame(_ touches: [Touch]) {
        engine.process(touches, config: config, at: time)
        time += 0.008
    }

    /// Moves a finger in a straight line, then lifts it.
    func drag(from start: (Double, Double), to end: (Double, Double), frames: Int = 30, id: Int32 = 1, lift: Bool = true) {
        for step in 0...frames {
            let t = Double(step) / Double(frames)
            frame([Touch(id: id, x: start.0 + (end.0 - start.0) * t, y: start.1 + (end.1 - start.1) * t)])
        }
        if lift { frame([]) }
    }

    /// An 80 ms touch that doesn't move.
    func tap(at point: (Double, Double), id: Int32) {
        for _ in 0..<10 { frame([Touch(id: id, x: point.0, y: point.1)]) }
        frame([])
    }

    func wait(_ seconds: TimeInterval) { time += seconds }
}

@main
enum GestureEngineTests {
    static var failures = 0
    static var count = 0
    static var current = ""

    static func main() {
        test("Sliding up the right edge raises the volume") {
            let s = Scenario()
            s.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            expect(close(s.recorder.levels[.volume], 0.9375), "volume is \(s.recorder.levels[.volume]!) after 7 key steps")
            expect(s.recorder.levels[.brightness] == 0.5, "brightness changed")
            expect(s.recorder.modes == [.held, .captured, .normal], "pointer went \(s.recorder.modes)")
            expect(s.recorder.ticks == 7, "\(s.recorder.ticks) haptic ticks for 7 steps")
        }
        test("Sliding down the left edge lowers the brightness") {
            let s = Scenario()
            s.drag(from: (0.02, 0.7), to: (0.02, 0.5))
            expect(close(s.recorder.levels[.brightness], 0.25), "brightness is \(s.recorder.levels[.brightness]!)")
            expect(s.recorder.levels[.volume] == 0.5, "volume changed")
        }
        test("Swap Sides puts volume on the left") {
            let s = Scenario { $0.swapSides = true }
            s.drag(from: (0.02, 0.3), to: (0.02, 0.4))
            expect(close(s.recorder.levels[.volume], 0.625), "volume is \(s.recorder.levels[.volume]!)")
            expect(s.recorder.levels[.brightness] == 0.5, "brightness changed")
        }
        test("Levels stop at 100%") {
            let s = Scenario()
            s.drag(from: (0.98, 0.1), to: (0.98, 0.9))
            expect(s.recorder.levels[.volume] == 1, "volume is \(s.recorder.levels[.volume]!)")
        }
        test("Sliding all the way down reaches 0%") {
            let s = Scenario()
            s.drag(from: (0.02, 0.8), to: (0.02, 0.1))
            expect(s.recorder.levels[.brightness] == 0, "brightness is \(s.recorder.levels[.brightness]!)")
        }
        test("A level between steps snaps to the next step, like the keys") {
            let s = Scenario()
            s.recorder.levels[.volume] = 0.2036  // the real keys took this to 25% on this Mac
            s.drag(from: (0.98, 0.3), to: (0.98, 0.34))
            expect(close(s.recorder.levels[.volume], 0.25), "volume is \(s.recorder.levels[.volume]!)")
        }
        test("Touches in the middle are left alone") {
            let s = Scenario()
            s.drag(from: (0.5, 0.3), to: (0.5, 0.8))
            expect(s.recorder.changes.isEmpty, "levels changed")
            expect(s.recorder.modes.isEmpty, "pointer went \(s.recorder.modes)")
        }
        test("Moving sideways off an edge is ordinary pointer movement") {
            let s = Scenario()
            s.drag(from: (0.98, 0.5), to: (0.6, 0.5))
            expect(s.recorder.changes.isEmpty, "levels changed")
            expect(s.recorder.modes == [.held, .normal], "pointer went \(s.recorder.modes)")
        }
        test("A finger that wanders onto the edge does nothing") {
            let s = Scenario()
            s.drag(from: (0.5, 0.5), to: (0.98, 0.5), lift: false)
            s.drag(from: (0.98, 0.5), to: (0.98, 0.8))
            expect(s.recorder.changes.isEmpty, "levels changed")
        }
        test("Swiping right along the bottom skips to the next song") {
            let s = Scenario()
            s.drag(from: (0.3, 0.03), to: (0.6, 0.03))
            expect(s.recorder.actions == [.next], "actions \(s.recorder.actions)")
            expect(s.recorder.modes == [.held, .captured, .normal], "pointer went \(s.recorder.modes)")
            expect(s.recorder.ticks == 1, "\(s.recorder.ticks) ticks")
        }
        test("Swiping left along the bottom goes back") {
            let s = Scenario()
            s.drag(from: (0.7, 0.03), to: (0.4, 0.03))
            expect(s.recorder.actions == [.previous], "actions \(s.recorder.actions)")
        }
        test("A short nudge along the bottom does not skip") {
            let s = Scenario()
            s.drag(from: (0.5, 0.03), to: (0.55, 0.03))
            expect(s.recorder.actions.isEmpty, "actions \(s.recorder.actions)")
        }
        test("In a bottom corner, up slides and sideways swipes") {
            let s = Scenario()
            s.drag(from: (0.98, 0.03), to: (0.98, 0.3))
            expect(s.recorder.changes.contains(.volume), "volume did not change")
            s.drag(from: (0.97, 0.03), to: (0.6, 0.03), id: 2)
            expect(s.recorder.actions == [.previous], "actions \(s.recorder.actions)")
        }
        test("Media Strip off ignores the bottom edge") {
            let s = Scenario { $0.mediaStrip = false }
            s.drag(from: (0.3, 0.03), to: (0.6, 0.03))
            expect(s.recorder.actions.isEmpty, "actions \(s.recorder.actions)")
            expect(s.recorder.modes.isEmpty, "pointer went \(s.recorder.modes)")
        }
        test("Double-tapping the top-right corner mutes") {
            let s = Scenario()
            s.tap(at: (0.97, 0.95), id: 1)
            s.wait(0.1)
            s.tap(at: (0.97, 0.95), id: 2)
            expect(s.recorder.mutes == 1, "\(s.recorder.mutes) mutes")
            expect(s.recorder.swallowed == 2, "\(s.recorder.swallowed) tap clicks swallowed")
        }
        test("One corner tap, or two slow ones, do not mute") {
            let s = Scenario()
            s.tap(at: (0.97, 0.95), id: 1)
            s.wait(0.6)
            s.tap(at: (0.97, 0.95), id: 2)
            expect(s.recorder.mutes == 0, "\(s.recorder.mutes) mutes")
        }
        test("Quick Mute follows the volume to the left side") {
            let s = Scenario { $0.swapSides = true }
            s.tap(at: (0.03, 0.95), id: 1)
            s.tap(at: (0.03, 0.95), id: 2)
            expect(s.recorder.mutes == 1, "\(s.recorder.mutes) mutes")
        }
        test("Double-tapping the bottom plays or pauses only when that's on") {
            let off = Scenario()
            off.tap(at: (0.5, 0.03), id: 1)
            off.tap(at: (0.5, 0.03), id: 2)
            expect(off.recorder.actions.isEmpty, "actions \(off.recorder.actions)")
            let on = Scenario { $0.tapPlayPause = true }
            on.tap(at: (0.5, 0.03), id: 1)
            expect(on.recorder.actions.isEmpty, "one tap played or paused")
            on.tap(at: (0.5, 0.03), id: 2)
            expect(on.recorder.actions == [.playPause], "actions \(on.recorder.actions)")
        }
        test("Two slow taps on the bottom don't play or pause") {
            let s = Scenario { $0.tapPlayPause = true }
            s.tap(at: (0.5, 0.03), id: 1)
            s.wait(1)
            s.tap(at: (0.5, 0.03), id: 2)
            expect(s.recorder.actions.isEmpty, "actions \(s.recorder.actions)")
        }
        test("A physical click on the bottom is not a tap") {
            let s = Scenario { $0.tapPlayPause = true }
            s.frame([Touch(id: 1, x: 0.5, y: 0.03)])
            s.frame([Touch(id: 1, x: 0.5, y: 0.03)])
            s.recorder.clickTime = s.time
            for _ in 0..<8 { s.frame([Touch(id: 1, x: 0.5, y: 0.03)]) }
            s.frame([])
            expect(s.recorder.actions.isEmpty, "actions \(s.recorder.actions)")
        }
        test("Pressing while on the edge means a drag, not a slide") {
            let s = Scenario()
            s.frame([Touch(id: 1, x: 0.98, y: 0.3)])
            s.recorder.clickTime = s.time
            s.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            expect(s.recorder.changes.isEmpty, "levels changed")
            expect(s.recorder.modes.last == .normal, "pointer left \(s.recorder.modes)")
        }
        test("A second finger cancels (two-finger scrolling near the edge)") {
            let s = Scenario()
            s.frame([Touch(id: 1, x: 0.98, y: 0.3)])
            for step in 1...20 {
                let y = 0.3 + Double(step) * 0.01
                s.frame([Touch(id: 1, x: 0.98, y: y), Touch(id: 2, x: 0.85, y: y)])
            }
            s.frame([])
            expect(s.recorder.changes.isEmpty, "levels changed")
            expect(s.recorder.modes == [.held, .normal], "pointer went \(s.recorder.modes)")
        }
        test("Bottom Quarter Only ignores touches that start higher") {
            let s = Scenario { $0.bottomQuarterOnly = true }
            s.drag(from: (0.98, 0.5), to: (0.98, 0.8))
            expect(s.recorder.changes.isEmpty, "levels changed")
            s.drag(from: (0.98, 0.2), to: (0.98, 0.5), id: 2)
            expect(close(s.recorder.levels[.volume], 0.9375), "volume is \(s.recorder.levels[.volume]!)")
        }
        test("Require Fn or ⌥ needs one of them held") {
            let s = Scenario { $0.requireModifier = true }
            s.drag(from: (0.98, 0.3), to: (0.98, 0.4))
            expect(s.recorder.changes.isEmpty, "slid without a modifier")
            s.recorder.modifiers = [.option]
            s.drag(from: (0.98, 0.3), to: (0.98, 0.4), id: 2)
            expect(close(s.recorder.levels[.volume], 0.625), "volume is \(s.recorder.levels[.volume]!) with ⌥")
            s.recorder.modifiers = [.fn]
            s.drag(from: (0.98, 0.3), to: (0.98, 0.4), id: 3)
            expect(close(s.recorder.levels[.volume], 0.75), "volume is \(s.recorder.levels[.volume]!) with fn")
        }
        test("Holding ⇧⌥ presses the keys for quarter steps") {
            let s = Scenario()
            s.recorder.modifiers = [.shift, .option]
            s.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            expect(close(s.recorder.levels[.volume], 0.609375), "volume is \(s.recorder.levels[.volume]!)")
            expect(s.recorder.fineSteps == 7, "\(s.recorder.fineSteps) quarter steps")
            let off = Scenario { $0.fineControl = false }
            off.recorder.modifiers = [.shift, .option]
            off.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            expect(close(off.recorder.levels[.volume], 0.9375), "with Fine Control off, volume is \(off.recorder.levels[.volume]!)")
            expect(off.recorder.fineSteps == 0, "pressed quarter steps with Fine Control off")
        }
        test("Touches while typing are palms") {
            let s = Scenario()
            s.recorder.typing = true
            s.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            expect(s.recorder.changes.isEmpty, "levels changed")
            expect(s.recorder.modes.isEmpty, "pointer went \(s.recorder.modes)")
        }
        test("Paused does nothing") {
            let s = Scenario { $0.enabled = false }
            s.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            s.tap(at: (0.97, 0.95), id: 2)
            s.tap(at: (0.97, 0.95), id: 3)
            expect(s.recorder.changes.isEmpty && s.recorder.mutes == 0, "something happened")
        }
        test("Freeze Cursor off leaves the pointer alone") {
            let s = Scenario { $0.freezeCursor = false }
            s.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            expect(close(s.recorder.levels[.volume], 0.9375), "volume is \(s.recorder.levels[.volume]!)")
            expect(!s.recorder.modes.contains(.held) && !s.recorder.modes.contains(.captured), "pointer went \(s.recorder.modes)")
        }
        test("Resting on the edge for a while, then moving, is not a slide") {
            let s = Scenario()
            for _ in 0..<150 { s.frame([Touch(id: 1, x: 0.98, y: 0.3)]) }  // 1.2 s
            s.drag(from: (0.98, 0.3), to: (0.98, 0.6))
            expect(s.recorder.changes.isEmpty, "levels changed")
            expect(s.recorder.modes == [.held, .normal], "pointer went \(s.recorder.modes)")
        }
        test("If frames stop mid-slide, the pointer is let go") {
            let s = Scenario()
            s.drag(from: (0.98, 0.3), to: (0.98, 0.4), lift: false)
            s.wait(1)
            s.frame([])
            expect(s.recorder.modes == [.held, .captured, .normal], "pointer went \(s.recorder.modes)")
        }
        test("A wider Edge Width reaches further in") {
            let narrow = Scenario()
            narrow.drag(from: (0.88, 0.3), to: (0.88, 0.6))
            expect(narrow.recorder.changes.isEmpty, "slid at 5%")
            let wide = Scenario { $0.edgeWidth = 0.15 }
            wide.drag(from: (0.88, 0.3), to: (0.88, 0.6))
            expect(close(wide.recorder.levels[.volume], 0.9375), "volume is \(wide.recorder.levels[.volume]!) at 15%")
        }

        print(failures == 0 ? "All \(count) tests passed." : "\(failures) check(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }

    static func test(_ name: String, _ body: () -> Void) {
        current = name
        count += 1
        let before = failures
        body()
        if failures == before { print("✓ \(name)") }
    }

    static func expect(_ condition: Bool, _ message: @autoclosure () -> String, line: Int = #line) {
        guard !condition else { return }
        failures += 1
        print("✗ \(current) — \(message()) (line \(line))")
    }

    static func close(_ value: Double?, _ expected: Double) -> Bool {
        guard let value else { return false }
        return abs(value - expected) < 1e-9
    }
}
