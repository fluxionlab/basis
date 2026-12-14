#!/usr/bin/env bash
# The prelude only copies files and builds the library for a private test bundle.
set -euo pipefail
sed '/^for trial in /,$d' docs/adaptive-content/evidence/cycle-7/ios-faults.sh > _build/s6-ios-prelude.sh
source _build/s6-ios-prelude.sh
test "$PWD" = "$dir"
for variant in stale early kept original; do
    src="$root/platforms/ios/Counter.m"
    case $variant in
        stale) sed 's/EDITOR_DECODED, request, (int32_t)w, (int32_t)h)) return;/EDITOR_DECODED, request, (int32_t)w, (int32_t)h) \&\& request != 5) return;/' "$src" > platforms/ios/Counter.m ;;
        early) sed 's/if (!accepted) \[self schedule\];/if (!accepted) { [self discardCandidate]; [self schedule]; }/' "$src" > platforms/ios/Counter.m ;;
        kept) sed '/^- (BOOL)loadPicture:/,/^}/s/\[self discardCandidate\];/if (request != 6) [self discardCandidate];/' "$src" > platforms/ios/Counter.m ;;
        original) cp "$src" platforms/ios/ ;;
    esac
    rc=0
    xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
        -derivedDataPath "$out/DerivedData" "BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture" \
        "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_EDITOR_REPLAY=1" \
        -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
        -only-testing:BasisTests/EditorTests/testArticleRaces test > "$variant.log" 2>&1 || rc=$?
    echo "$variant exit $rc"
    grep -E 'Test Case .*testArticleRaces|error: .*testArticleRaces' "$variant.log"
    grep 'Adaptive A6 step=' "$variant.log" | tail -1
    if [[ $variant == original ]]; then
        test "$rc" == 0
        test "$(grep -c 'Adaptive A6 step=' "$variant.log")" == 75
    else
        test "$rc" == 65
        grep -q 'error: .*testArticleRaces' "$variant.log"
    fi
done
