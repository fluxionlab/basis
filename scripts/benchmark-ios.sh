#!/usr/bin/env bash
# Dedicated Release test build. Leave the ordinary Xcode scheme and headers unchanged.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"
out="$PWD/_build/hosts"
mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"
bash scripts/ensure-deps.sh
sample=${1:-counter}
case "$sample" in
    counter) root=1 ;;
    article|canvas) root=$sample ;;
    *) exit 1 ;;
esac
bash scripts/build-button-root.sh "$sample"
bash scripts/test-ios.sh "$out/$sample/button_native.c" "$root"
args=(-project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release
    -derivedDataPath "$out/BenchDerived" GCC_PREPROCESSOR_DEFINITIONS=BASIS_BENCHMARK=1
    -only-testing:BasisUITests/BenchmarkTests/testButton -parallel-testing-enabled NO -quiet)
result="$(mktemp -d "$out/bench.XXXXXX")/button.xcresult"
if [[ ${BASIS_BENCH_DEVICE:-} ]]; then
    dest="platform=iOS,id=$BASIS_BENCH_DEVICE"
else
    dest="platform=iOS Simulator,id=$(xcrun simctl list -j devices available | python3 -c '
import json,sys
phones=[d for group in json.load(sys.stdin)["devices"].values() for d in group
        if d["state"]=="Booted" and d["name"].startswith("iPhone")]
if len(phones)!=1: sys.exit("Boot exactly one iPhone")
print(phones[0]["udid"])')"
    xcodebuild "${args[@]}" -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
fi
status=0
xcodebuild "${args[@]}" -destination "$dest" ONLY_ACTIVE_ARCH=YES -resultBundlePath "$result" test || status=$?
xcrun xcresulttool get log --type action --path "$result" | python3 -c '
import json,sys
def visit(node):
    if isinstance(node,dict):
        if "testName" in node:
            for line in node.get("emittedOutput","").splitlines():
                if line.startswith("BENCH "): print(line)
        else:
            for child in node.values(): visit(child)
    elif isinstance(node,list):
        for child in node: visit(child)
visit(json.load(sys.stdin))'
# Keep all preceding samples if an action or the suite failed.
if (( status )); then exit "$status"; fi
xcrun xcresulttool get test-results summary --path "$result" | python3 -c '
import json,sys
r=json.load(sys.stdin)
if (r["result"]!="Passed" or r["passedTests"]!=1 or r["totalTestCount"]!=1
    or r.get("runtimeWarnings")): sys.exit("Invalid UI test result")'
