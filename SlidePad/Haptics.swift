//
//  Haptics.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import AppKit

enum HapticStrength: String, Codable, CaseIterable {
    case off, light, medium, strong

    var title: String { rawValue.capitalized }
}

final class Haptics {
    static let shared = Haptics()

    private let queue = DispatchQueue(label: "SlidePad.haptics", qos: .userInteractive)
    // Only touched on `queue`.
    private var actuators: [UInt64: AnyObject] = [:]
    private var unavailable: Set<UInt64> = []

    private static let create = function("MTActuatorCreateFromDeviceID", as: (@convention(c) (UInt64) -> Unmanaged<AnyObject>?).self)
    private static let open = function("MTActuatorOpen", as: (@convention(c) (AnyObject) -> Int32).self)
    private static let actuate = function("MTActuatorActuate",
                                          as: (@convention(c) (AnyObject, Int32, UInt32, Float32, Float32) -> Int32).self)

    func play(_ strength: HapticStrength, on deviceID: UInt64) {
        guard strength != .off else { return }
        queue.async {
            if let actuator = self.actuator(for: deviceID), let actuate = Self.actuate,
               actuate(actuator, strength.actuationID, 0, 0, 2) == 0 {
                return
            }
            DispatchQueue.main.async {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        }
    }

    func isAvailable(on deviceID: UInt64) -> Bool {
        queue.sync { actuator(for: deviceID) != nil }
    }

    private func actuator(for deviceID: UInt64) -> AnyObject? {
        if let actuator = actuators[deviceID] { return actuator }
        guard !unavailable.contains(deviceID), deviceID != 0, let create = Self.create, let open = Self.open,
              let actuator = create(deviceID)?.takeRetainedValue(), open(actuator) == 0 else {
            unavailable.insert(deviceID)
            return nil
        }
        actuators[deviceID] = actuator
        return actuator
    }

    private static func function<Function>(_ name: String, as type: Function.Type) -> Function? {
        PrivateFramework.function(name, in: PrivateFramework.multitouch, as: type)
    }
}

private extension HapticStrength {
    var actuationID: Int32 {
        switch self {
        case .off: 0
        case .light: 3
        case .medium: 4
        case .strong: 6
        }
    }
}
