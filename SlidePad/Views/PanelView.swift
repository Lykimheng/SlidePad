//
//  PanelView.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import AppKit
import SwiftUI

struct PanelView: View {
    enum Page {
        case main, settings
    }

    @EnvironmentObject private var model: AppModel
    @State private var page: Page

    init(page: Page = .main) {
        _page = State(initialValue: page)
    }

    var body: some View {
        Group {
            switch page {
            case .main: MainPage(openSettings: { page = .settings })
            case .settings: SettingsPage(goBack: { page = .main })
            }
        }
        .padding(16)
        .frame(width: 340)
        .background {
            if !model.isPreview {
                WindowVisibilityReader { visible in
                    model.panelVisibilityChanged(visible)
                    if !visible { page = .main }
                }
            }
        }
    }
}

private struct MainPage: View {
    @EnvironmentObject private var model: AppModel
    var openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PanelHeader(title: "SlidePad") {
                StatusBadge(status: model.status)
            }
            if !model.hasAccessibility {
                AccessBanner()
            }
            LevelsCard(brightness: model.brightness, volume: model.volume, isMuted: model.isMuted,
                       swapped: model.prefs.swapSides)
            VStack(spacing: 12) {
                FeatureRow(symbol: "hand.tap.fill", title: "Haptic Feedback", subtitle: "Clicks as you slide",
                           isOn: model.prefs.haptics != .off) {
                    PopupPicker(selection: $model.prefs.haptics,
                                options: HapticStrength.allCases.map { ($0, $0.title) },
                                label: "Haptic Feedback")
                }
                FeatureRow(symbol: "speaker.slash.fill", title: "Quick Mute",
                           subtitle: "Double-tap the \(model.prefs.swapSides ? "top-left" : "top-right") corner",
                           isOn: model.prefs.quickMute) {
                    Switch(isOn: $model.prefs.quickMute, label: "Quick Mute")
                }
                FeatureRow(symbol: "forward.fill", title: "Media Strip", subtitle: "Swipe the bottom edge to skip songs",
                           isOn: model.prefs.mediaStrip, expanded: $model.prefs.showMediaOptions) {
                    Switch(isOn: $model.prefs.mediaStrip, label: "Media Strip")
                }
                if model.prefs.showMediaOptions {
                    FeatureRow(symbol: nil, title: "Double-Tap to Play or Pause",
                               subtitle: "Double-Tap the bottom edge.",
                               isOn: model.prefs.tapPlayPause) {
                        Switch(isOn: $model.prefs.tapPlayPause, label: "Double-Tap to Play or Pause")
                    }
                    .disabled(!model.prefs.mediaStrip)
                }
            }
            Divider()
            SliderSetting(symbol: "gauge.with.dots.needle.33percent", title: "Sensitivity",
                          valueText: model.prefs.sensitivity.formatted(.number.precision(.fractionLength(0...2))) + "×") {
                StepSlider(value: $model.prefs.sensitivity, range: 0.5...4, step: 0.25, label: "Sensitivity",
                           valueText: model.prefs.sensitivity.formatted() + " times")
            }
            SliderSetting(symbol: "arrow.left.and.right", title: "Edge Width",
                          valueText: "\(Int((model.prefs.edgeWidth * 100).rounded()))%") {
                StepSlider(value: $model.prefs.edgeWidth, range: 0.03...0.15, step: 0.01, label: "Edge Width",
                           valueText: "\(Int((model.prefs.edgeWidth * 100).rounded())) percent")
            }
            Divider()
            HStack {
                Button(action: openSettings) {
                    Label("Settings", systemImage: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                FooterMenuButtons()
            }
        }
    }
}

private struct SettingsPage: View {
    @EnvironmentObject private var model: AppModel
    var goBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PanelHeader(title: "Settings") { EmptyView() }
            SettingsSection("Edge Gestures") {
                FeatureRow(symbol: "arrow.left.arrow.right", title: "Swap Sides",
                           subtitle: model.prefs.swapSides ? "Left: Volume · Right: Brightness" : "Left: Brightness · Right: Volume",
                           isOn: model.prefs.swapSides) {
                    Switch(isOn: $model.prefs.swapSides, label: "Swap Sides")
                }
                FeatureRow(symbol: "rectangle.bottomthird.inset.filled", title: "Bottom Quarter Only",
                           subtitle: "Ignore touches above the lower 25%", isOn: model.prefs.bottomQuarterOnly) {
                    Switch(isOn: $model.prefs.bottomQuarterOnly, label: "Bottom Quarter Only")
                }
                FeatureRow(symbol: "option", title: "Require Fn or ⌥",
                           subtitle: "Only slide while holding a modifier", isOn: model.prefs.requireModifier) {
                    Switch(isOn: $model.prefs.requireModifier, label: "Require Fn or Option")
                }
            }
            SettingsSection("While Sliding") {
                FeatureRow(symbol: "cursorarrow", title: "Freeze Cursor", subtitle: "Pointer stays put while sliding",
                           isOn: model.prefs.freezeCursor) {
                    Switch(isOn: $model.prefs.freezeCursor, label: "Freeze Cursor")
                }
                FeatureRow(symbol: "dial.low.fill", title: "Fine Control", subtitle: "Hold ⇧⌥ for quarter steps",
                           isOn: model.prefs.fineControl) {
                    Switch(isOn: $model.prefs.fineControl, label: "Fine Control")
                }
            }
            SettingsSection("General") {
                FeatureRow(symbol: "circle.lefthalf.filled", title: "Appearance") {
                    SegmentedPicker(selection: $model.prefs.appearance,
                                    options: [(.system, "Auto"), (.light, "Light"), (.dark, "Dark")])
                }
                FeatureRow(symbol: "power", title: "Open at Login", isOn: model.opensAtLogin) {
                    Switch(isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }),
                           label: "Open at Login")
                }
            }
            Divider()
            HStack(spacing: 12) {
                Button(action: goBack) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Back")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text("Version \(Bundle.main.shortVersion)")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                Spacer()
                FooterMenuButtons()
            }
        }
    }
}

private struct PanelHeader<Accessory: View>: View {
    var title: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 9) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 28, height: 28)
            Text(title)
                .font(.system(size: 17, weight: .bold))
            Spacer()
            accessory()
        }
    }
}

private struct StatusBadge: View {
    var status: AppModel.Status

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private var title: String {
        switch status {
        case .ready: "Ready"
        case .needsAccess: "Needs Access"
        case .noTrackpad: "No Trackpad"
        case .paused: "Paused"
        }
    }

    private var color: Color {
        switch status {
        case .ready: .green
        case .needsAccess: .orange
        case .noTrackpad: .red
        case .paused: .gray
        }
    }
}

private struct AccessBanner: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Allow Accessibility access", systemImage: "hand.raised.fill")
                .font(.system(size: 13, weight: .semibold))
            Text("SlidePad needs it to keep the pointer still, block stray clicks and skip songs. Turn on SlidePad in Privacy & Security → Accessibility.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Accessibility Settings") { model.openAccessibilitySettings() }
                .buttonStyle(AccentButtonStyle())
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.12)))
    }
}

private struct LevelsCard: View {
    var brightness: Double?
    var volume: Double?
    var isMuted: Bool
    var swapped: Bool

    private var left: Level { swapped ? .volume : .brightness }
    private var right: Level { swapped ? .brightness : .volume }

    var body: some View {
        HStack(alignment: .top) {
            readout(left, alignment: .leading)
            Spacer(minLength: 12)
            readout(right, alignment: .trailing)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.05)))
        .overlay(alignment: .leading) { meter(left).padding(.leading, 9) }
        .overlay(alignment: .trailing) { meter(right).padding(.trailing, 9) }
        .accessibilityElement(children: .combine)
    }

    private func readout(_ level: Level, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            HStack(spacing: 5) {
                if alignment == .leading { icon(level) }
                Text(level == .brightness ? "BRIGHTNESS" : (isMuted ? "MUTED" : "VOLUME"))
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                if alignment == .trailing { icon(level) }
            }
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value(level).map { "\(Int(($0 * 100).rounded()))" } ?? "–")
                    .font(.system(size: 40, weight: .light))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("%")
                    .font(.system(size: 17))
                    .foregroundStyle(.secondary)
            }
            .opacity(level == .volume && isMuted ? 0.4 : 1)
        }
    }

    private func icon(_ level: Level) -> some View {
        Image(systemName: level == .brightness ? "sun.max.fill" : (isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"))
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(level == .brightness ? Theme.brightness : Theme.volume)
    }

    private func meter(_ level: Level) -> some View {
        let fraction = level == .volume && isMuted ? 0 : value(level) ?? 0
        return Capsule()
            .fill(Color.primary.opacity(0.08))
            .frame(width: 4, height: 64)
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(level == .brightness ? Theme.brightness : Theme.volume)
                    .frame(height: 64 * fraction)
            }
            .animation(.easeOut(duration: 0.15), value: fraction)
    }

    private func value(_ level: Level) -> Double? {
        level == .brightness ? brightness : volume
    }
}

private struct SliderSetting<Slider: View>: View {
    var symbol: String
    var title: String
    var valueText: String
    @ViewBuilder var slider: () -> Slider

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                IconBadge(symbol: symbol, isOn: false)
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Text(valueText)
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            slider()
                .padding(.leading, 42)
        }
    }
}

private struct SettingsSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }
}

// MARK: more actions and a power button to quit.
private struct FooterMenuButtons: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 4) {
            FooterIconButton(symbol: "ellipsis.circle", label: "More") { showMenu() }
            FooterIconButton(symbol: "power", label: "Quit SlidePad") { NSApp.terminate(nil) }
        }
    }

    private func showMenu() {
        let model = model
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(title: model.prefs.enabled ? "Pause Edge Gestures" : "Resume Edge Gestures") {
            model.prefs.enabled.toggle()
        })
        menu.addItem(ActionMenuItem(title: "Accessibility Settings…") { model.openAccessibilitySettings() })
        menu.addItem(ActionMenuItem(title: "Restart Trackpad Listener") { model.startTrackpad() })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "About SlidePad") { model.showAbout() })
        menu.popUpAtClick()
    }
}
