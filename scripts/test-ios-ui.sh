#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

if [[ $(uname -s) != Darwin ]]; then
  echo "scripts/test-ios-ui.sh requires macOS (Darwin)" >&2
  exit 1
fi

out="$PWD/_build/hosts/ui_native/ios"
mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"

if [[ $# -eq 1 ]]; then
  generated="$1"
elif [[ $# -eq 0 ]]; then
  echo "==> [ios_ui] Building src/ui_native release artifact..."
  moon build --target native --release --deny-warn ./src/ui_native
  generated="$PWD/_build/native/release/build/fluxionlab/basis/ui_native/ui_native.c"
else
  echo "Usage: $0 [path/to/ui_native.c]" >&2
  exit 2
fi

[[ -s "$generated" ]] || { echo "Missing generated MoonBit C: $generated" >&2; exit 1; }

runtime="$HOME/.moon/lib/runtime"
project=(
  -project platforms/ios_ui/BasisUI.xcodeproj
  -scheme BasisUI
  -configuration Release
  -derivedDataPath "$out/DerivedData"
)

device=$(xcrun simctl list -j devices available | python3 -c '
import json, re, sys
runtimes = json.load(sys.stdin)["devices"]
versions = {
    tuple(map(int, k.split(".iOS-")[1].split("-"))): devices
    for k, devices in runtimes.items()
    if re.search(r"\.iOS-\d+(?:-\d+)*$", k)
}
phones = [
    d for key in sorted(versions, reverse=True)
    for d in versions[key]
    if d["name"].startswith("iPhone") and d["isAvailable"] and key[0] >= 17
]
if not phones:
    sys.exit("An available iPhone simulator (iOS 17+) is required")
print(next((d for d in phones if d["state"] == "Booted"), phones[0])["udid"])
')

echo "==> [ios_ui] Using iOS Simulator $device"
xcrun simctl bootstatus "$device" -b

passed_count=0

for sdk in iphoneos iphonesimulator; do
  target="arm64-apple-ios16.0"
  if [[ "$sdk" == iphonesimulator ]]; then
    target="$(uname -m)-apple-ios16.0-simulator"
  fi
  dir="$out/$sdk"
  mkdir -p "$dir"
  sdkpath=$(xcrun --sdk "$sdk" --show-sdk-path)
  echo "==> [ios_ui] Compiling libbasis_ui.a for $target ($sdk)..."

  ios_flags=(
    -O2 -target "$target" -isysroot "$sdkpath"
    -I"$HOME/.moon/include" -Isrc/ui_native -Iplatforms/shared
    -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules
  )
  clang "${ios_flags[@]}" -Wno-unused-value -c "$generated" -o "$dir/ui_native.o"

  for unit in runtime backtrace utf env; do
    unit_flags=("${ios_flags[@]}")
    if [[ "$unit" == env && ! -e "$sdkpath/usr/include/sys/random.h" ]]; then
      unit_flags+=(-Iplatforms/ios/compat)
    fi
    clang "${unit_flags[@]}" -c "$runtime/$unit.c" -o "$dir/$unit.o"
  done

  for src in src/ui_native/stub.c platforms/shared/basis_text_pool.c platforms/shared/basis_ui_wire.c platforms/shared/basis_ui_canvas.c; do
    clang "${ios_flags[@]}" -std=c11 -Wall -Wextra -Werror -Wswitch-enum \
      -c "$src" -o "$dir/$(basename "$src" .c).o"
  done

  xcrun libtool -static -o "$dir/libbasis_ui.a" \
    "$dir"/{ui_native,runtime,backtrace,utf,env,stub,basis_text_pool,basis_ui_wire,basis_ui_canvas}.o

  if [[ "$sdk" == iphoneos ]]; then
    echo "==> [ios_ui] Building BasisUI.app for iphoneos..."
    xcodebuild "${project[@]}" -quiet -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
  else
    echo "==> [ios_ui] Running BasisUIHostTests on iOS Simulator..."
    result="$(mktemp -d "$out/run.XXXXXX")/tests.xcresult"
    status=0
    xcodebuild "${project[@]}" -quiet \
      -destination "platform=iOS Simulator,id=$device" \
      ONLY_ACTIVE_ARCH=YES \
      -parallel-testing-enabled NO \
      -test-timeouts-enabled YES \
      -default-test-execution-time-allowance 180 \
      -only-testing:BasisUIHostTests \
      -resultBundlePath "$result" test || status=$?
    if [[ $status -ne 0 ]]; then
      if [[ -d "$result" ]]; then
        xcrun xcresulttool get test-results summary --path "$result" >&2 || true
      fi
      exit "$status"
    fi

    passed_count=$(xcrun xcresulttool get test-results summary --path "$result" | python3 -c '
import json, sys
r = json.load(sys.stdin)
print("BasisUI XCTest summary:", r["result"], r["passedTests"], "of", r["totalTestCount"], file=sys.stderr)
if (
    r["result"] != "Passed"
    or not r["passedTests"]
    or r["passedTests"] != r["totalTestCount"]
    or r.get("runtimeWarnings")
):
    sys.exit(f"BasisUI XCTest failed or emitted runtime warnings: {r}")
print(r["passedTests"])
')

    bundle="$out/DerivedData/Build/Products/Release-$sdk/BasisUI.app/PlugIns/BasisUIHostTests.xctest/BasisUIHostTests"
    xcrun xcresulttool get test-results tests --path "$result" | python3 -c '
import json, re, subprocess, sys

def walk(node):
    if node.get("nodeType") == "Test Case":
        yield node["nodeIdentifier"], node["result"]
    for child in node.get("children", []):
        yield from walk(child)

cases = [case for node in json.load(sys.stdin)["testNodes"] for case in walk(node)]
print("BasisUI XCTest discovered", cases)
symbols = subprocess.check_output(["nm", "-j", sys.argv[1]], text=True)
expected = re.findall(r"^-\[(\w+) (test\w+)\]$", symbols, re.M)
if len(expected) < 15 or sorted(cases) != sorted((cls + "/" + name, "Passed") for cls, name in expected):
    sys.exit(f"Missing, failed, or unknown BasisUIHostTests cases. Compiled={expected} Executed={cases}")
' "$bundle"

    echo "==> [ios_ui] Extracting iOS UIView-readback Q-01 (15-step), Q-02 (18-step) & Q-03 (19-step) golden JSONs and 200-round endurance summary..."
    xcrun xcresulttool get log --type action --path "$result" | python3 -c '
import base64, json, re, sys
from pathlib import Path

targets = [
    ("BASIS_UI_GOLDEN", Path(sys.argv[1])),
    ("BASIS_UI_LIST_EDITOR_GOLDEN", Path(sys.argv[2])),
    ("BASIS_UI_NAV_CANVAS_GOLDEN", Path(sys.argv[3])),
]
state = {
    prefix: {"chunks": [], "collecting": False, "done": False}
    for prefix, _ in targets
}
endurance_lines = []

def scan(value):
    if isinstance(value, dict):
        if "testName" in value:
            for line in value.get("emittedOutput", "").splitlines():
                if "BASIS_UI_IOS_ENDURANCE " in line:
                    idx = line.index("BASIS_UI_IOS_ENDURANCE ")
                    endurance_lines.append(line[idx:].strip())
                for prefix, _ in targets:
                    s = state[prefix]
                    if s["done"]:
                        continue
                    if f"{prefix}_BEGIN" in line:
                        s["chunks"].clear()
                        s["collecting"] = True
                    elif f"{prefix}_END" in line and s["collecting"]:
                        s["collecting"] = False
                        s["done"] = True
                    elif s["collecting"] and f"{prefix}_B64 " in line:
                        marker = f"{prefix}_B64 "
                        idx = line.index(marker) + len(marker)
                        s["chunks"].append(line[idx:].strip())
        else:
            for child in value.values():
                scan(child)
    elif isinstance(value, list):
        for child in value:
            scan(child)

scan(json.load(sys.stdin))
for prefix, out_path in targets:
    s = state[prefix]
    if not s["done"] or not s["chunks"]:
        sys.exit(f"Failed to extract {prefix}_B64 payload from BasisUIHostTests xcresult")
    decoded = base64.b64decode("".join(s["chunks"])).decode("utf-8")
    out_path.write_text(decoded, encoding="utf-8")
if not endurance_lines or not re.search(
    r"^BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 elapsed_ms=[0-9.]+ clean=1$",
    endurance_lines[-1],
):
    sys.exit(f"Missing or invalid BASIS_UI_IOS_ENDURANCE summary in xcresult: {endurance_lines}")
print(endurance_lines[-1])
' "$out/ios_golden.json" "$out/ios_list_editor_golden.json" "$out/ios_nav_canvas_golden.json"

    python3 scripts/check-ui-golden.py "$out/ios_golden.json" | tee "$out/ios_golden_check.txt"
    python3 scripts/check-ui-list-editor-golden.py "$out/ios_list_editor_golden.json" | tee "$out/ios_list_editor_golden_check.txt"
    python3 scripts/check-ui-nav-canvas-golden.py "$out/ios_nav_canvas_golden.json" | tee "$out/ios_nav_canvas_golden_check.txt"
  fi

  product="$out/DerivedData/Build/Products/Release-$sdk/BasisUI.app/BasisUI"
  test -s "$product"
  nm -g "$product" | awk '$2=="T" && $3=="_moonbit_init" { n++ } END { exit n!=1 }'
  file "$product"
  xcrun vtool -show-build "$product"
done

echo "iOS UI host verification passed: sdks=2 moonbit_init=1 tests=${passed_count} golden_reconciled=3 failed=0 unknown=0"
