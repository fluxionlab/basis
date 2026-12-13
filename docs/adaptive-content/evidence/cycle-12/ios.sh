#!/usr/bin/env bash
set -euo pipefail
bash scripts/build-button-root.sh editor replay
sed '/^for trial in /,$d' docs/adaptive-content/evidence/cycle-7/ios-faults.sh >_build/field-ios.sh
source _build/field-ios.sh
rc=0
xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
    -derivedDataPath "$out/DerivedData" "BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture" \
    "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_EDITOR_REPLAY=1" \
    -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
    -only-testing:BasisTests/EditorTests/testArticleFocus test > test.log 2>&1 || rc=$?
echo "xcodebuild exit $rc"
grep -E 'Test Case .*testArticleFocus|: error:|: warning:' test.log
exit "$rc"
