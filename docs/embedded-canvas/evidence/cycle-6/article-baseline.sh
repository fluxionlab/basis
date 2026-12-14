#!/bin/bash
# Use the same machine, simulator, toolchain, pass/fail criteria and article root.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
export DELTA_DIR=$(cd .deps/delta && pwd -P)
export LOCUS_DIR=$(cd .deps/locus && pwd -P)
export LAYOUT_DIR=$(cd .deps/layout && pwd -P)
fixture=$(mktemp -d "$PWD/_build/article-base.XXXXXX")
echo "$fixture"
git rev-parse b883f56
git archive b883f56 scripts src platforms moon.mod moon.work README.mbt.md .gitignore |tar -xf - -C "$fixture"
cd "$fixture"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/build-button-root.sh article
for id in $(seq 1 "${1:-2}"); do
    date
    code=0
    bash scripts/test-ios.sh "$PWD/_build/hosts/article/button_native.c" article >"_build/article-$id.log" 2>&1 || code=$?
    echo "attempt=$id exit=$code"
    grep -E '^XCTest on|^Passed XCTest|^XCTest discovered|^-?\s*\-\[WindowGestureTests testArticleEdge\]' "_build/article-$id.log" || true
    result=$(awk '/tests.xcresult$/ {print $1}' "_build/article-$id.log" |tail -1)
    xcrun xcresulttool get test-results summary --path "$result" >"_build/summary-$id"
    if [[ $code != 0 ]]; then
        cat "_build/summary-$id"
        test "$code" == 65
        grep -q 'testArticleEdge' "_build/summary-$id"
        xcrun xcresulttool get test-results activities --path "$result" --test-id WindowGestureTests/testArticleEdge |
            python3 -c 'import json,sys
for a in json.load(sys.stdin)["testRuns"][0]["activities"][-12:]:
    print(a["title"].rstrip())'
        exit 0
    fi
done
