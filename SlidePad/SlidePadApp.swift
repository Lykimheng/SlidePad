//
//  SlidePadApp.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import AppKit
import SwiftUI

@main
struct SlidePadApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            PanelView()
                .environmentObject(model)
        } label: {
            Image(nsImage: MenuBarIcon.image)
                .accessibilityLabel("SlidePad")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
            Snapshot.render(into: URL(fileURLWithPath: arguments[index + 1]))
            exit(0)
        }
        if arguments.contains("--self-test") {
            SelfTest.run()
            exit(0)
        }
        AppModel.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.stop()
    }
}

enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 19, height: 14), flipped: false) { rect in
            NSColor.black.set()
            let outline = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 3, yRadius: 3)
            outline.lineWidth = 1.5
            outline.stroke()
            for (x, knobY) in [(4.6, 8.6), (14.4, 5.4)] {
                NSBezierPath(roundedRect: NSRect(x: x - 0.6, y: 3.2, width: 1.2, height: 7.6), xRadius: 0.6, yRadius: 0.6).fill()
                NSBezierPath(ovalIn: NSRect(x: x - 1.9, y: knobY - 1.9, width: 3.8, height: 3.8)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }()
}

enum SelfTest {
    static func run() {
        let count = Trackpad.shared.start()
        let devices = Trackpad.shared.devices
        Trackpad.shared.stop()
        print("Trackpads: \(count)")
        for device in devices {
            let haptics = Haptics.shared.isAvailable(on: device.deviceID)
            print("  built in: \(device.isBuiltIn), width/height: \(String(format: "%.3f", device.aspect)), haptic actuator: \(haptics)")
        }
        if let level = DisplayBrightness.level {
            print("Brightness: \(percent(level)), can set: \(DisplayBrightness.setLevel(level))")
        } else {
            print("Brightness: not available")
        }
        if let level = SystemVolume.level {
            print("Volume: \(percent(level)), muted: \(SystemVolume.isMuted), can set: \(SystemVolume.setLevel(level, unmuting: false))")
        } else {
            print("Volume: not available")
        }
        print("Accessibility allowed: \(AXIsProcessTrusted())")
    }

    private static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
}

enum Snapshot {
    @MainActor
    static func render(into folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = AppModel(preview: true)
        for scheme in [ColorScheme.light, .dark] {
            for page in [PanelView.Page.main, .settings] {
                let view = PanelView(page: page)
                    .environmentObject(model)
                    .environment(\.colorScheme, scheme)
                    .background(scheme == .dark ? Color(white: 0.16) : Color(white: 0.95))
                write(view, to: folder.appendingPathComponent("\(page)-\(scheme == .dark ? "dark" : "light").png"))
            }
        }
    }

    @MainActor
    private static func write(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
        print("Wrote \(url.path)")
    }
}
