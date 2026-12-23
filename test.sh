#!/bin/bash
# Runs the gesture engine tests. No trackpad needed: they feed it made-up frames.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -parse-as-library SlidePad/GestureEngine.swift Tests/GestureEngineTests.swift -o build/engine-tests
build/engine-tests
