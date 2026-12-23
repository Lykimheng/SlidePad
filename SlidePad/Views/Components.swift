//
//  Components.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import AppKit
import SwiftUI

enum Theme {
    static let accent = Color(red: 0.40, green: 0.34, blue: 0.93)
    static let brightness = Color(red: 0.97, green: 0.62, blue: 0.15)
    static let volume = Color(red: 0.23, green: 0.55, blue: 0.98)
}

// A round icon that turns purple while its feature is on.
struct IconBadge: View {
    var symbol: String
    var isOn: Bool

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isOn ? Color.white : Color.secondary)
            .frame(width: 30, height: 30)
            .background(Circle().fill(isOn ? Theme.accent : Color.primary.opacity(0.07)))
            .animation(.easeOut(duration: 0.15), value: isOn)
    }
}

// Icon, title and subtitle on the left, a control on the right.
struct FeatureRow<Control: View>: View {
    var symbol: String?
    var title: String
    var subtitle: String? = nil
    var isOn = false
    var expanded: Binding<Bool>? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                IconBadge(symbol: symbol, isOn: isOn)
            } else {
                Color.clear.frame(width: 30, height: 1)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                    if let expanded {
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { expanded.wrappedValue.toggle() }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(expanded.wrappedValue ? 0 : -90))
                                .frame(width: 16, height: 16)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(expanded.wrappedValue ? "Hide \(title) options" : "Show \(title) options")
                    }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            control()
                .fixedSize()
        }
    }
}

// An on/off switch in the app's purple.
struct Switch: View {
    @Binding var isOn: Bool
    var label: String
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.18)) { isOn.toggle() }
        } label: {
            Capsule()
                .fill(isOn ? Theme.accent : Color.primary.opacity(0.13))
                .frame(width: 36, height: 21)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
                        .padding(2)
                }
                .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

// A slider with a dot for every step.
struct StepSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var label: String
    var valueText: String

    private let height: CGFloat = 22

    var body: some View {
        GeometryReader { geometry in
            let travel = max(geometry.size.width - height, 1)
            let span = range.upperBound - range.lowerBound
            let knobX = height / 2 + travel * (value - range.lowerBound) / span
            let steps = Int((span / step).rounded())

            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.07))
                ForEach(0...steps, id: \.self) { index in
                    Circle()
                        .fill(Color.primary.opacity(0.22))
                        .frame(width: 3, height: 3)
                        .position(x: height / 2 + travel * Double(index) / Double(steps), y: height / 2)
                }
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: knobX + height / 2)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1.5, y: 0.5)
                    .frame(width: height - 5, height: height - 5)
                    .position(x: knobX, y: height / 2)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let fraction = min(max((drag.location.x - height / 2) / travel, 0), 1)
                set(range.lowerBound + fraction * span)
            })
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(value + step)
            case .decrement: set(value - step)
            @unknown default: break
            }
        }
    }

    private func set(_ newValue: Double) {
        let snapped = range.lowerBound + ((newValue - range.lowerBound) / step).rounded() * step
        let clamped = min(max(snapped, range.lowerBound), range.upperBound)
        if abs(clamped - value) > step / 1000 { value = clamped }
    }
}

// A pop-up button that opens a native menu of choices.
struct PopupPicker<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [(value: Value, title: String)]
    var label: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: showMenu) {
            HStack(spacing: 7) {
                Text(title(of: selection))
                    .font(.system(size: 12.5, weight: .medium))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.accent))
            }
            .padding(.leading, 9)
            .padding(.trailing, 3)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.white)
                    .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(title(of: selection))
    }

    private func title(of value: Value) -> String {
        options.first { $0.value == value }?.title ?? ""
    }

    private func showMenu() {
        let menu = NSMenu()
        for option in options {
            let item = ActionMenuItem(title: option.title) { selection = option.value }
            item.state = option.value == selection ? .on : .off
            menu.addItem(item)
        }
        menu.popUpAtClick(positioning: menu.items.first { $0.state == .on })
    }
}

// Text segments in a rounded track.
struct SegmentedPicker<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [(value: Value, title: String)]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.18)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.system(size: 12, weight: selected ? .semibold : .regular))
                        .lineLimit(1)
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.18) : Color.white)
                                    .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
    }
}

// A plain icon button for the panel's footer.
struct FooterIconButton: View {
    var symbol: String
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.accent.opacity(configuration.isPressed ? 0.75 : 1)))
    }
}

// A menu item that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) {
        fatalError("ActionMenuItem is not loaded from files")
    }

    @objc private func run() {
        handler()
    }
}

extension NSMenu {
    func popUpAtClick(positioning item: NSMenuItem? = nil) {
        guard let event = NSApp.currentEvent, let view = event.window?.contentView else { return }
        popUp(positioning: item, at: view.convert(event.locationInWindow, from: nil), in: view)
    }
}

// Reports when the window it sits in opens or closes, by watching it become and stop being key.
struct WindowVisibilityReader: NSViewRepresentable {
    var onChange: (Bool) -> Void

    func makeNSView(context: Context) -> ObserverView {
        ObserverView(onChange: onChange)
    }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.onChange = onChange
    }

    final class ObserverView: NSView {
        var onChange: (Bool) -> Void
        private var observers: [NSObjectProtocol] = []

        init(onChange: @escaping (Bool) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) {
            fatalError("ObserverView is not loaded from files")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            for (name, visible) in [(NSWindow.didBecomeKeyNotification, true), (NSWindow.didResignKeyNotification, false)] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    self?.onChange(visible)
                })
            }
            if window.isKeyWindow { onChange(true) }
        }
    }
}
