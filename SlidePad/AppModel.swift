//
//  AppModel.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import AppKit
import ApplicationServices
import ServiceManagement

enum AppearanceMode: String, Codable, CaseIterable {
    case system, light, dark
}
struct Preferences: Codable, Equatable {
    var enabled = true
    var haptics = HapticStrength.strong
    var quickMute = true
    var mediaStrip = true
    var showMediaOptions = true
    var tapPlayPause = false
    var sensitivity = 1.5
    var edgeWidth = 0.05
    var swapSides = false
    var bottomQuarterOnly = false
    var requireModifier = false
    var freezeCursor = true
    var fineControl = true
    var appearance = AppearanceMode.system

    var gestureConfig: GestureConfig {
        GestureConfig(enabled: enabled, edgeWidth: edgeWidth, sensitivity: sensitivity, swapSides: swapSides,
                      bottomQuarterOnly: bottomQuarterOnly, requireModifier: requireModifier,
                      freezeCursor: freezeCursor, fineControl: fineControl, quickMute: quickMute,
                      mediaStrip: mediaStrip, tapPlayPause: tapPlayPause)
    }

    private static let key = "preferences"

    static func load() -> Preferences {
        guard let data = UserDefaults.standard.data(forKey: key),
              let preferences = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        return preferences
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}

extension Preferences {
    // Settings saved by an older version keep their values; settings it didn't have get defaults.
    init(from decoder: Decoder) throws {
        self.init()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func decode<Value: Decodable>(_ key: CodingKeys, into value: inout Value) {
            if let decoded = try? container.decodeIfPresent(Value.self, forKey: key) { value = decoded }
        }
        decode(.enabled, into: &enabled)
        decode(.haptics, into: &haptics)
        decode(.quickMute, into: &quickMute)
        decode(.mediaStrip, into: &mediaStrip)
        decode(.showMediaOptions, into: &showMediaOptions)
        decode(.tapPlayPause, into: &tapPlayPause)
        decode(.sensitivity, into: &sensitivity)
        decode(.edgeWidth, into: &edgeWidth)
        decode(.swapSides, into: &swapSides)
        decode(.bottomQuarterOnly, into: &bottomQuarterOnly)
        decode(.requireModifier, into: &requireModifier)
        decode(.freezeCursor, into: &freezeCursor)
        decode(.fineControl, into: &fineControl)
        decode(.appearance, into: &appearance)
    }
}

final class AppModel: ObservableObject {
    static let shared = AppModel()

    enum Status {
        case ready, needsAccess, noTrackpad, paused
    }

    @Published var prefs: Preferences {
        didSet {
            guard prefs != oldValue, !isPreview else { return }
            prefs.save()
            applyPrefs()
        }
    }
    @Published private(set) var brightness: Double?
    @Published private(set) var volume: Double?
    @Published private(set) var isMuted = false
    @Published private(set) var hasAccessibility = false
    @Published private(set) var trackpadCount = 0
    @Published private(set) var opensAtLogin = false

    let isPreview: Bool
    private var accessTimer: Timer?
    private var levelTimer: Timer?
    private var wakeObserver: NSObjectProtocol?

    init(preview: Bool = false) {
        isPreview = preview
        prefs = preview ? Preferences() : Preferences.load()
        if preview {
            brightness = 0.56
            volume = 0.51
            hasAccessibility = true
            trackpadCount = 1
            opensAtLogin = true
        }
    }

    var status: Status {
        if !prefs.enabled { return .paused }
        if trackpadCount == 0 { return .noTrackpad }
        if !hasAccessibility { return .needsAccess }
        return .ready
    }

    func start() {
        applyPrefs()
        EdgeController.shared.onChange = { [weak self] in self?.refreshLevels() }
        Trackpad.shared.onFrame = { device, touches in EdgeController.shared.handle(touches, from: device) }
        startTrackpad()
        checkAccess(prompt: true)
        refreshLevels()
        refreshLoginItem()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.startTrackpad() }
        }
    }

    func stop() {
        Trackpad.shared.stop()
        PointerGuard.shared.setMode(.normal)
    }

    func startTrackpad() {
        EdgeController.shared.resetEngines()
        trackpadCount = Trackpad.shared.start()
    }

    func checkAccess(prompt: Bool = false) {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): prompt] as CFDictionary
        if AXIsProcessTrustedWithOptions(options), PointerGuard.shared.start() {
            hasAccessibility = true
            accessTimer?.invalidate()
            accessTimer = nil
            logger.info("Accessibility allowed; event tap running")
        } else if accessTimer == nil {
            accessTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                self?.checkAccess()
            }
        }
    }

    func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    func refreshLevels() {
        let brightness = DisplayBrightness.level
        let volume = SystemVolume.level
        let muted = SystemVolume.isMuted
        Task { @MainActor in
            if self.brightness != brightness { self.brightness = brightness }
            if self.volume != volume { self.volume = volume }
            if self.isMuted != muted { self.isMuted = muted }
        }
    }

    func panelVisibilityChanged(_ visible: Bool) {
        levelTimer?.invalidate()
        levelTimer = nil
        guard visible, !isPreview else { return }
        refreshLevels()
        refreshLoginItem()
        levelTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshLevels()
        }
    }

    func setOpensAtLogin(_ enabled: Bool) {
        guard !isPreview else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            logger.error("Open at Login failed: \(error.localizedDescription, privacy: .public)")
        }
        refreshLoginItem()
    }

    func showAbout() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: "Slide a finger along the trackpad edges to change brightness and volume.")
        ])
    }

    private func refreshLoginItem() {
        Task { @MainActor in
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func applyPrefs() {
        EdgeController.shared.apply(prefs.gestureConfig, haptics: prefs.haptics)
        NSApp.appearance = switch prefs.appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
