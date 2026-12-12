#!/usr/bin/env bash
# Run only the iOS window XCTest on the selected source tree, in isolation.
set -euo pipefail
scratch=$(mktemp -d "$PWD/_build/check-edge.XXXXXX")
cp -R src platforms scripts moon.mod moon.work README.mbt.md "$scratch"
ln -s "$PWD/.deps" "$scratch/.deps"
if [[ ${1:-} == before ]]; then
    git show e38024a:platforms/ios/Editor.m > "$scratch/platforms/ios/Editor.m"
fi
cd "$scratch"
bash scripts/build-button-root.sh editor replay
# The normal discovery cross-check requires the whole suite. For the single test
# report only the Xcode result, retaining its exit code and emitted assertions.
sed -e 's/tests=(-only-testing:BasisTests)/tests=(-only-testing:BasisTests\/EditorTests\/testWindow)/' \
    -e '/tests+=(-only-testing:BasisUITests)/d' -e '/^        bundle=/,$d' scripts/test-ios.sh > scripts/window-only.sh
printf '    fi\ndone\n' >> scripts/window-only.sh
result=0
bash scripts/window-only.sh "$PWD/_build/hosts/editor/button_native.c" 3 || result=$?
if [[ $result -ne 0 ]]; then
    xcrun xcresulttool get test-results summary --path _build/hosts/run.*/tests.xcresult
fi
exit "$result"
