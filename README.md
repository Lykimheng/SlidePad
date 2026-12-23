# SlidePad

A menu bar app that turns the edges of your MacBook's trackpad into sliders.

| Gesture | What it does |
| --- | --- |
| One finger up/down the **left edge** | Brightness |
| One finger up/down the **right edge** | Volume |
| Swipe sideways along the **bottom edge** | Next / previous song |
| Tap the bottom edge (off by default) | Play / pause |
| Double-tap the **top-right corner** | Mute / unmute |

The finger has to *start* on the edge, and no other finger can be down, so normal pointing and
two-finger scrolling are not affected.

## Build and run

```bash
./build.sh
open build/SlidePad.app
```

Or open `SlidePad.xcodeproj` in Xcode and press Run.

The first time it runs, macOS asks for **Accessibility** access. Turn on SlidePad in
System Settings → Privacy & Security → Accessibility. The app needs it to press the volume,
brightness and media keys, to keep the pointer still while you slide, and to block stray clicks.
Without it, slides still change the levels, but macOS shows no indicator.

To keep it, move `build/SlidePad.app` to your Applications folder and turn on **Open at Login** in
its Settings.

## Tests

```bash
./test.sh
```

The gesture logic is tested with made-up trackpad frames, so the tests need no trackpad.
`SlidePad --self-test` (run the binary inside the app) checks the trackpad, brightness and
volume access on your Mac without changing anything.

## How it works

| File | Job |
| --- | --- |
| `Trackpad.swift` | Reads every finger's position from Apple's private MultitouchSupport framework |
| `GestureEngine.swift` | Turns finger positions into slides, swipes and taps |
| `EdgeController.swift` | Connects the gestures to the system |
| `SystemControls.swift` | Reads volume (Core Audio) and brightness (private DisplayServices), and presses the system keys |
| `PointerGuard.swift` | Event tap that holds the pointer still and swallows clicks during a gesture |
| `Haptics.swift` | Trackpad clicks as you pass each step |
| `AppModel.swift`, `Views/` | Settings and the menu bar panel |

Each step of a slide presses the real brightness or volume key (1/16 of the range, or a quarter step
with ⇧⌥ held). macOS then changes the level and shows its own indicator, so it always looks right
for the version of macOS the Mac is running.

It uses private Apple frameworks, so it can't go on the Mac App Store, and a future macOS update
could break it. For your own Mac that's fine.
