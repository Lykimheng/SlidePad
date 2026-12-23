//
//  SystemControls.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import AppKit
import AudioToolbox
import CoreAudio

enum SystemVolume {
    static var level: Double? {
        guard let device = outputDevice else { return nil }
        var address = propertyAddress(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    // Sets the volume. Turning it up also unmutes, like the volume keys do.
    @discardableResult
    static func setLevel(_ level: Double, unmuting: Bool = true) -> Bool {
        guard let device = outputDevice else { return false }
        var address = propertyAddress(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(min(max(level, 0), 1))
        guard AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr else {
            return false
        }
        if unmuting && value > 0 && isMuted { isMuted = false }
        return true
    }

    static var isMuted: Bool {
        get {
            guard let device = outputDevice else { return false }
            var address = propertyAddress(kAudioDevicePropertyMute)
            var muted = UInt32(0)
            var size = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectHasProperty(device, &address),
                  AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr else { return false }
            return muted != 0
        }
        set {
            guard let device = outputDevice else { return }
            var address = propertyAddress(kAudioDevicePropertyMute)
            var muted = UInt32(newValue ? 1 : 0)
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &muted)
        }
    }

    private static var outputDevice: AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    private static func propertyAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }
}

// Brightness of the built-in display. There is no public API for it on Apple silicon Macs, so this
// uses the private DisplayServices framework, which is what the brightness keys use.
enum DisplayBrightness {
    private static let getBrightness = PrivateFramework.function(
        "DisplayServicesGetBrightness", in: PrivateFramework.displayServices,
        as: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
    private static let setBrightness = PrivateFramework.function(
        "DisplayServicesSetBrightness", in: PrivateFramework.displayServices,
        as: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)

    static var level: Double? {
        guard let getBrightness, let display = builtInDisplay else { return nil }
        var value: Float = 0
        return getBrightness(display, &value) == 0 ? Double(value) : nil
    }

    @discardableResult
    static func setLevel(_ level: Double) -> Bool {
        guard let setBrightness, let display = builtInDisplay else { return false }
        return setBrightness(display, Float(min(max(level, 0), 1))) == 0
    }

    // Nil while the lid is closed.
    private static var builtInDisplay: CGDirectDisplayID? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}

// The special keys on the top row of an Apple keyboard. Pressing them through here does exactly what
// the real keys do, including showing macOS's own volume and brightness indicator.
enum SystemKey: Int {
    // Key types from IOKit's ev_keymap.h. Apple keyboards send FAST and REWIND for next and previous.
    case soundUp = 0             // NX_KEYTYPE_SOUND_UP
    case soundDown = 1           // NX_KEYTYPE_SOUND_DOWN
    case brightnessUp = 2        // NX_KEYTYPE_BRIGHTNESS_UP
    case brightnessDown = 3      // NX_KEYTYPE_BRIGHTNESS_DOWN
    case mute = 7                // NX_KEYTYPE_MUTE
    case playPause = 16          // NX_KEYTYPE_PLAY
    case next = 19               // NX_KEYTYPE_FAST
    case previous = 20           // NX_KEYTYPE_REWIND

    // Presses and releases the key. With `fine`, it's pressed with ⇧⌥ held, which macOS turns into
    // a quarter step for volume and brightness.
    func press(fine: Bool = false) {
        let modifiers: NSEvent.ModifierFlags = fine ? [.shift, .option] : []
        for keyState in [0xA, 0xB] {  // down, then up
            let flags = keyState << 8
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                           modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(flags)).union(modifiers),
                                           timestamp: 0, windowNumber: 0, context: nil,
                                           subtype: 8, data1: rawValue << 16 | flags, data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
