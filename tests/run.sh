#!/bin/bash
# Logic tests on the build machine (macOS): the Foundation-only core of the app (saved data, catalogue, dates,
# prompts, reading answers, venue pictures, weather, palettes, pictures) and the API client against a stand-in
# server on this machine (tests/mock_api.py). No key, no network, nothing real.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build-tests

xcrun swiftc -O -parse-as-library -module-name VastraCore App/Core/*.swift tests/CoreTests.swift -o build-tests/coretests

PORT=18765
python3 tests/mock_api.py "$PORT" > build-tests/mock.log 2>&1 &
MOCK=$!
trap 'kill $MOCK 2>/dev/null || true' EXIT
for _ in $(seq 1 50); do
    curl -s -o /dev/null "http://127.0.0.1:$PORT/health" && break
    sleep 0.1
done
# Indian time, as on the phone: the date checks are written for it.
TZ=Asia/Kolkata build-tests/coretests "http://127.0.0.1:$PORT"
