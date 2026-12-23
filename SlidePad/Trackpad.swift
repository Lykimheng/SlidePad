//
//  Trackpad.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import Foundation

final class Trackpad {
    static let shared = Trackpad()

    struct Device {
        let ref: UnsafeMutableRawPointer
        let isBuiltIn: Bool
        let deviceID: UInt64
        let aspect: Double
    }

    var onFrame: ((Device, [Touch]) -> Void)?

    private let state = Protected<(list: CFMutableArray?, devices: [Int: Device])>((nil, [:]))

    var devices: [Device] { state.read { Array($0.devices.values) } }

    @discardableResult
    func start() -> Int {
        stop()
        guard let createList = MT.createList, let register = MT.register, let startDevice = MT.start,
              let list = createList()?.takeRetainedValue() else {
            logger.error("MultitouchSupport is not available")
            return 0
        }
        var devices: [Int: Device] = [:]
        for index in 0..<CFArrayGetCount(list) {
            guard let pointer = CFArrayGetValueAtIndex(list, index) else { continue }
            let ref = UnsafeMutableRawPointer(mutating: pointer)
            var width: Int32 = 0
            var height: Int32 = 0
            _ = MT.surfaceSize?(ref, &width, &height)
            let isBuiltIn = MT.isBuiltIn?(ref) ?? false
            guard isBuiltIn || width > height else { continue }
            var deviceID: UInt64 = 0
            _ = MT.deviceID?(ref, &deviceID)
            let aspect = width > 0 && height > 0 ? Double(width) / Double(height) : 1.6
            devices[Int(bitPattern: ref)] = Device(ref: ref, isBuiltIn: isBuiltIn, deviceID: deviceID, aspect: aspect)
        }
        state.write { $0 = (list, devices) }
        for device in devices.values {
            register(device.ref, frameCallback)
            _ = startDevice(device.ref, 0)
        }
        logger.info("Listening to \(devices.count, privacy: .public) trackpad(s)")
        return devices.count
    }

    func stop() {
        let (list, devices) = state.write { state in
            defer { state = (nil, [:]) }
            return state
        }
        // The list owns the devices, so keep it until they have stopped.
        withExtendedLifetime(list) {
            for device in devices.values {
                MT.unregister?(device.ref, frameCallback)
                _ = MT.stop?(device.ref)
            }
        }
    }

    fileprivate func deliver(_ ref: UnsafeMutableRawPointer, _ touches: [Touch]) {
        guard let device = state.read({ $0.devices[Int(bitPattern: ref)] }) else { return }
        onFrame?(device, touches)
    }
}

private enum MT {
    typealias Device = UnsafeMutableRawPointer
    typealias FrameCallback = @convention(c) (Device?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

    static let createList = function("MTDeviceCreateList", as: (@convention(c) () -> Unmanaged<CFMutableArray>?).self)
    static let register = function("MTRegisterContactFrameCallback", as: (@convention(c) (Device, FrameCallback) -> Void).self)
    static let unregister = function("MTUnregisterContactFrameCallback", as: (@convention(c) (Device, FrameCallback) -> Void).self)
    static let start = function("MTDeviceStart", as: (@convention(c) (Device, Int32) -> Int32).self)
    static let stop = function("MTDeviceStop", as: (@convention(c) (Device) -> Int32).self)
    static let isBuiltIn = function("MTDeviceIsBuiltIn", as: (@convention(c) (Device) -> Bool).self)
    static let surfaceSize = function("MTDeviceGetSensorSurfaceDimensions",
                                      as: (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self)
    static let deviceID = function("MTDeviceGetDeviceID", as: (@convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32).self)

    // Each finger in a frame is a 96-byte record.
    static let touchSize = 96
    static let idOffset = 16
    static let stateOffset = 20
    static let positionOffset = 32  // normalized x then y, as Float32
    static let touching: ClosedRange<Int32> = 3...4  // "making touch" and "touching"

    private static func function<Function>(_ name: String, as type: Function.Type) -> Function? {
        PrivateFramework.function(name, in: PrivateFramework.multitouch, as: type)
    }
}

private let frameCallback: MT.FrameCallback = { device, records, count, _, _ in
    guard let device else { return 0 }
    var touches: [Touch] = []
    if let records {
        for index in 0..<Int(min(max(count, 0), 16)) {
            let record = records + index * MT.touchSize
            guard MT.touching.contains(record.load(fromByteOffset: MT.stateOffset, as: Int32.self)) else { continue }
            let x = Double(record.load(fromByteOffset: MT.positionOffset, as: Float32.self))
            let y = Double(record.load(fromByteOffset: MT.positionOffset + 4, as: Float32.self))
            guard (-0.1...1.1).contains(x), (-0.1...1.1).contains(y) else { continue }
            touches.append(Touch(id: record.load(fromByteOffset: MT.idOffset, as: Int32.self), x: x, y: y))
        }
    }
    Trackpad.shared.deliver(device, touches)
    return 0
}
