//
//  Support.swift
//  SlidePad
//
//  Created by Ly Kimheng on 2/11/26.
//

import Foundation
import os

let logger = Logger(subsystem: "app.slidepad.SlidePad", category: "app")

enum Clock {
    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

final class Protected<Value> {
    private var value: Value
    private let lock = NSLock()

    init(_ value: Value) {
        self.value = value
    }

    var current: Value { read { $0 } }

    func read<Result>(_ body: (Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body(value)
    }

    func write<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

// Apple's private frameworks can't be linked like public ones, so their functions are looked up at runtime.
enum PrivateFramework {
    static let multitouch = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    static let displayServices = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    static func function<Function>(_ name: String, in framework: UnsafeMutableRawPointer?, as type: Function.Type) -> Function? {
        guard let framework, let symbol = dlsym(framework, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }
}
