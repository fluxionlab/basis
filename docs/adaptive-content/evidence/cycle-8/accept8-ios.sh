#!/usr/bin/env bash
# Reuse the isolated build; only mutate the copy of Counter.m.
set -euo pipefail
sed '/^for trial in /,$d' docs/adaptive-content/evidence/cycle-7/ios-faults.sh >_build/c8-prelude.sh
source _build/c8-prelude.sh
test "$PWD" = "$dir"
for trial in early late original; do
    case $trial in
        early) sed 's/if (!accepted) \[self schedule\];/if (!accepted) { [self discardCandidate]; [self schedule]; }/' "$root/platforms/ios/Counter.m" > platforms/ios/Counter.m ;;
        late) sed 's/(!_preview || !\[_editors viewWithTag:_stagedTag\])/!_preview/' "$root/platforms/ios/Counter.m" > platforms/ios/Counter.m ;;
        original) cp "$root/platforms/ios/Counter.m" platforms/ios/ ;;
    esac
    rc=0
    xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
        -derivedDataPath "$out/DerivedData" "BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture" \
        "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_EDITOR_REPLAY=1" \
        -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
        -only-testing:BasisTests/EditorTests/testArticleSourceRecovery \
        -only-testing:BasisTests/EditorTests/testArticleStagedRelease test > "$trial.log" 2>&1 || rc=$?
    echo "$trial exit $rc"
    grep -E 'Test Case .*testArticle|error: .*testArticle.*stagedImage' "$trial.log"
    case $trial in
        early) test "$rc" = 65 && grep -q 'error: .*testArticleStagedRelease.*stagedImage' "$trial.log" && grep -q 'testArticleSourceRecovery.*failed' "$trial.log" || exit 1 ;;
        late) test "$rc" = 65 && grep -q 'error: .*testArticleStagedRelease.*stagedImage' "$trial.log" && grep -q 'testArticleSourceRecovery.*passed' "$trial.log" || exit 1 ;;
        original) test "$rc" = 0 && grep -q 'testArticleStagedRelease.*passed' "$trial.log" && grep -q 'testArticleSourceRecovery.*passed' "$trial.log" || exit 1 ;;
    esac
done
