#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
generated=${1:?expected generated MoonBit C or --install}
install=false
if [[ $generated == --install ]]; then
    sample=${2:?expected sample name}
    case "$sample" in
        counter) root=1 ;;
        pairs) root=2 ;;
        editor|windowed|article|canvas) root=$sample ;;
        *) echo "Unknown root: $sample" >&2; exit 1 ;;
    esac
    [[ $# == 2 ]] || { echo "Expected --install SAMPLE" >&2; exit 1; }
    install=true
    bash scripts/ensure-deps.sh
    bash scripts/build-button-root.sh "$sample"
    generated="$PWD/_build/hosts/$sample/button_native.c"
else
    root=${2:-1}
    case "$root" in 1|2|3|article|canvas|windowed) ;; *) echo "Unknown test root: $root" >&2; exit 1 ;; esac
fi
[[ -s $generated ]] || { echo "Missing generated C: $generated" >&2; exit 1; }
out="$PWD/_build/hosts"
runtime="$HOME/.moon/lib/runtime"
export TMPDIR="$out/tmp"
mkdir -p "$TMPDIR"
if ! $install; then python3 scripts/journey.py > "$out/journey.h"; fi
project=(-project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release -derivedDataPath "$out/DerivedData")
tests=(-only-testing:BasisTests)
if [[ "$root" == canvas ]]; then
    if ! $install; then python3 scripts/canvas-journey.py > "$out/canvas_journey.h"; fi
    tests+=(-only-testing:BasisUITests)
    defines=('BASIS_ROOT 5')
elif [[ "$root" == windowed || "$root" == editor ]]; then
    # Build the standalone application without the replay-only export.
    defines=('BASIS_ROOT 3')
elif [[ "$root" == article ]]; then
    if ! $install; then python3 scripts/navigation-journey.py > "$out/navigation_journey.h"; fi
    tests+=(-only-testing:BasisUITests)
    defines=('BASIS_ROOT 3' 'BASIS_ARTICLE 1')
elif [[ "$root" == 3 ]]; then
    python3 scripts/passkey-journey.py ios > "$out/passkey_journey.h"
    python3 scripts/editor-journey.py > "$out/editor_journey.h"
    project+=("BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture")
    defines=('BASIS_ROOT 3' 'BASIS_EDITOR_REPLAY 1')
    tests+=(-only-testing:BasisUITests)
else
    defines=("BASIS_ROOT $root")
fi
device=$(xcrun simctl list -j devices available | python3 -c '
import json,re,sys
runtimes=json.load(sys.stdin)["devices"]
versions={tuple(map(int, k.split(".iOS-")[1].split("-"))): devices
          for k,devices in runtimes.items() if re.search(r"\.iOS-\d+(?:-\d+)*$",k)}
phones=[d for key in sorted(versions,reverse=True) for d in versions[key]
        if d["name"].startswith("iPhone") and d["isAvailable"] and key[0]>=17]
if not phones: sys.exit("An available iPhone simulator (iOS 17+) is required")
print(next((d for d in phones if d["state"]=="Booted"),phones[0])["udid"])')
if $install; then
    echo "Installing ordinary $sample on iOS Simulator $device"
elif [[ "$root" == windowed ]]; then
    echo "Standalone windowed build for iOS Simulator $device"
else
    echo "XCTest on iOS Simulator $device"
fi
xcrun simctl bootstatus "$device" -b
for sdk in iphoneos iphonesimulator; do
    target=arm64-apple-ios16.0
    if [[ "$sdk" == iphonesimulator ]]; then
        target="$(uname -m)-apple-ios16.0-simulator"
    fi
    dir="$out/$sdk"
    mkdir -p "$dir"
    sdkpath=$(xcrun --sdk "$sdk" --show-sdk-path)
    echo "Building $target with $sdkpath"
    ios=(-O2 -target "$target" -isysroot "$sdkpath" -I "$HOME/.moon/include" -I src/button_native
         -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules)
    clang "${ios[@]}" -Wno-unused-value -c "$generated" -o "$dir/app.o"
    for unit in runtime backtrace utf env; do
        unit_flags=("${ios[@]}")
        if [[ $unit == env && ! -e "$sdkpath/usr/include/sys/random.h" ]]; then
            unit_flags+=(-I platforms/ios/compat)
        fi
        clang "${unit_flags[@]}" -c "$runtime/$unit.c" -o "$dir/$unit.o"
    done
    for source in src/button_native/stub.c platforms/shared/basis.c platforms/shared/editor.c platforms/shared/canvas.c; do
        clang "${ios[@]}" -std=c11 -Wall -Wextra -Werror -c "$source" -o "$dir/$(basename "$source" .c).o"
    done
    # Both Xcode and the runner consume the prefix header next to the SDK library.
    # A failed update must not leave an old selector next to a new library.
    rm -f "$dir/BasisRoot.h"
    xcrun libtool -static -o "$dir/libbasis.a" "$dir"/{app,runtime,backtrace,utf,env,stub,basis,editor,canvas}.o
    printf '#define %s\n' "${defines[@]}" > "$dir/BasisRoot.h.tmp"
    mv "$dir/BasisRoot.h.tmp" "$dir/BasisRoot.h"
    if [[ "$sdk" == iphoneos ]]; then
        xcodebuild "${project[@]}" -quiet -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
    elif $install || [[ "$root" == windowed ]]; then
        xcodebuild "${project[@]}" -quiet -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES build
    else
        result=$(mktemp -d "$out/run.XXXXXX")/tests.xcresult
        status=0
        xcodebuild "${project[@]}" -quiet -destination "platform=iOS Simulator,id=$device" \
            ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
            -test-timeouts-enabled YES -default-test-execution-time-allowance 180 \
            "${tests[@]}" -resultBundlePath "$result" test || status=$?
        if [[ $status -ne 0 ]]; then
            if [[ -d "$result" ]]; then
                xcrun xcresulttool get test-results summary --path "$result" >&2 || true
            fi
            exit "$status"
        fi
        xcrun xcresulttool get test-results summary --path "$result" | python3 -c '
import json,sys
r=json.load(sys.stdin)
print(r["result"],"XCTest passed",r["passedTests"],"of",r["totalTestCount"])
if (r["result"]!="Passed" or not r["passedTests"] or r["passedTests"]!=r["totalTestCount"]
    or r.get("runtimeWarnings")): sys.exit(1)'
        bundle="$out/DerivedData/Build/Products/Release-$sdk/Basis.app/PlugIns/BasisTests.xctest/BasisTests"
        xcrun xcresulttool get test-results tests --path "$result" | python3 -c '
import json,re,subprocess,sys
def tests(node):
    if node["nodeType"] == "Test Case":
        yield node["nodeIdentifier"],node["result"]
    for child in node.get("children",[]):
        yield from tests(child)
cases=[case for node in json.load(sys.stdin)["testNodes"] for case in tests(node)]
print("XCTest discovered",cases)
bundles = [sys.argv[1]]
if sys.argv[2] in ("3", "article", "canvas"):
    bundles.append(sys.argv[1].split("/Basis.app/")[0] + "/BasisUITests-Runner.app/PlugIns/BasisUITests.xctest/BasisUITests")
symbols = "\n".join(subprocess.check_output(["nm", "-j", path], text=True) for path in bundles)
expected = re.findall(r"^-\[(\w+) (test\w+)\]$", symbols, re.M)
if sys.argv[2] == "3" and ("PasskeyTests", "testLogin") not in expected:
    sys.exit("Missing Passkey test")
if sys.argv[2] == "3" and not {("EditorTests", "testOneTimeCode"), ("EditorTests", "testWindow")} <= set(expected):
    sys.exit("Missing one-time code test")
if sys.argv[2] == "article" and sorted(expected) != [
    ("ArticleTests", "testArticle"), ("NavigationTests", "testNavigation"),
    ("WindowGestureTests", "testArticleEdge")]:
    sys.exit("Missing ordinary article test")
if sys.argv[2] == "canvas" and sorted(expected) != [
    ("ChartTests", "testBoardJourney"), ("ChartTests", "testChartJourney"), ("ChartTests", "testInteraction"), ("ChartTests", "testSharedParagraph"), ("WindowGestureTests", "testChartGestures")]:
    sys.exit("Missing ordinary chart test")
minimum = {"3":8, "article":3, "canvas":5}.get(sys.argv[2], 9)
if len(expected) < minimum or sorted(cases) != sorted((cls + "/" + name, "Passed") for cls, name in expected):
    sys.exit(f"Missing or unknown XCTest cases. Compiled methods {expected}")' "$bundle" "$root"
        xcrun xcresulttool get log --type action --path "$result" | python3 -c '
import json,re,sys
# Suite summaries repeat their descendants. Only consume leaf case logs.
def traces(value):
    if isinstance(value, dict):
        if "testName" in value:
            for line in value.get("emittedOutput","").splitlines():
                if "Code F " in line or "Code W " in line:
                    print(line[line.index("Code "):])
                elif "Passkey path=" in line:
                    print(line[line.index("Passkey path="):])
                elif "ChartE4 " in line:
                    print(line[line.index("ChartE4 "):])
                elif "ChartPool " in line:
                    print(line[line.index("ChartPool "):])
                elif "ChartE3 " in line:
                    print(line[line.index("ChartE3 "):])
                elif "ChartE2 " in line:
                    print(line[line.index("ChartE2 "):])
                elif "ChartE1 " in line:
                    print(line[line.index("ChartE1 "):])
                elif "Article back " in line:
                    print(line[line.index("Article back "):])
                elif (match := re.search(r"\bN[0-9]+ ", line)):
                    print(line[match.start():])
                elif "Basis trace " in line:
                    print(line[line.index("Basis trace "):])
                elif "Handover path=" in line:
                    print(line[line.index("Handover path="):])
                elif "Publication scale=" in line:
                    print(line[line.index("Publication scale="):])
                elif "PixelEdge " in line:
                    print(line[line.index("PixelEdge "):])
                elif "Docked keyboard " in line:
                    print(line[line.index("Docked keyboard "):])
                elif "A3 fonts " in line or "A3 system " in line:
                    print(line[line.index("A3 "):])
                elif "Adaptive A" in line:
                    print(line[line.index("Adaptive A"):])
                elif "BasisWindow " in line:
                    print(line[line.index("BasisWindow "):])
                elif "BasisEditor " in line:
                    print(line[line.index("BasisEditor "):])
                elif "FR03 root=" in line:
                    print(line[line.index("FR03 root="):])
        else:
            for child in value.values():
                traces(child)
    elif isinstance(value, list):
        for child in value:
            traces(child)
traces(json.load(sys.stdin))'
    fi
    product="$out/DerivedData/Build/Products/Release-$sdk/Basis.app/Basis"
    test -s "$product"
    nm -g "$product" | awk '$2=="T" && $3=="_moonbit_init" { n++ } END { exit n!=1 }'
    if [[ "$root" == canvas ]]; then
        nm -g "$product" | awk '$2=="T" && $3=="_basis_canvas_input" { n++ } END { exit n!=1 }'
        nm -j "$product" | python3 -c '
import re,sys
symbols=sys.stdin.read().splitlines()
entry=[s for s in symbols if re.match(r"^[-+]\[Chart(?:Element)? (?:touches|accessibility)",s)]
expected=["-[Chart touches"+kind+":withEvent:]" for kind in ("Began","Moved","Ended","Cancelled")]
expected+=["-[ChartElement accessibility"+kind+"]" for kind in ("Activate","Increment","Decrement")]
if sorted(entry)!=sorted(expected): sys.exit("Unknown or missing chart entry: "+repr(entry))
print("Canvas callbacks",entry)'
    fi
    if [[ "$root" == 3 || "$root" == editor || "$root" == windowed ]]; then
        nm -u "$product" > "$dir/passkey-imports"
        for symbol in _UITextContentTypeOneTimeCode '_OBJC_CLASS_$_ASAuthorizationController' '_OBJC_CLASS_$_ASAuthorizationPlatformPublicKeyCredentialProvider'; do
            grep -Fxq "$symbol" "$dir/passkey-imports"
        done
        xcrun otool -v -s __TEXT __objc_methname "$product" > "$dir/passkey-selectors"
        for method in setOneTimeCodeKey: setTextContentType: performRequests cancel createCredentialAssertionRequestWithChallenge: \
                      signInWithDomain:application:service:completion: cancelPasskey; do
            grep -Eq "[[:space:]]$method$" "$dir/passkey-selectors"
        done
    fi
    if [[ "$root" == article ]]; then
        test -s "$(dirname "$product")/Article.png"
        # Replay counts calls into the hardware adapter. Verify the ordinary
        # executable still links the corresponding platform API as well.
        nm -u "$product" > "$dir/article-imports"
        for symbol in '_OBJC_CLASS_$_CHHapticEngine' '_OBJC_CLASS_$_UIImpactFeedbackGenerator' \
                      _UIAccessibilityPostNotification _UIAccessibilityScreenChangedNotification; do
            grep -Fxq "$symbol" "$dir/article-imports" || { echo "Missing article API $symbol" >&2; exit 1; }
        done
        xcrun otool -v -s __TEXT __objc_methname "$product" > "$dir/article-selectors"
        for method in capabilitiesForHardware supportsHaptics impactOccurred; do
            grep -Eq "[[:space:]]$method$" "$dir/article-selectors" || { echo "Missing article selector $method" >&2; exit 1; }
        done
    fi
    if [[ "$root" != 3 ]]; then
        nm -g "$product" | awk '$NF=="_basis_editor_fixture" { exit 1 }'
    fi
    file "$product"
    xcrun vtool -show-build "$product"
done
if $install; then
    app=$(dirname "$product")
    bundle_id=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")
    xcrun simctl install "$device" "$app"
    xcrun simctl launch --terminate-running-process "$device" "$bundle_id"
fi
