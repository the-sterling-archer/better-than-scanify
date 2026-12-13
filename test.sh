#!/bin/bash
# Runs the naming tests (no UI needed).
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc Sources/App/Naming.swift Tests/main.swift -o build/naming-tests
./build/naming-tests
