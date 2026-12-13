#!/usr/bin/env bash
# Capture the script launch and Xcode's independent rebuild for every registered root.
set -euo pipefail
ref="$(cd "$(dirname "$0")" && pwd)"
for target in native js wasm-gc; do
    echo "moon test --target $target ./src -v"
    moon test --target "$target" ./src -v
done
roots=$(sed -n 's/^for name in \(.*\); do$/\1/p' scripts/test-native-hosts.sh)
[[ -n $roots ]]
for root in $roots; do
    echo "bash scripts/test-ios.sh --install $root"
    bash scripts/test-ios.sh --install "$root" | tee "_build/install-$root.txt"
    device=$(awk '/^Installing ordinary /{print $NF}' "_build/install-$root.txt")
    [[ -n $device ]]
    python3 -B "$ref/rebuild.py" "$root" "$device"
    sleep 4
    xcrun simctl io "$device" screenshot "_build/$root.png"
    xcrun simctl terminate "$device" lab.fluxion.basis
done
echo exit=0
