#!/usr/bin/env bash
# Reintroduce each defect independently against the permanent ArticleTests.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
src="$PWD"
for bug in edge dock; do
    (
        run=$(mktemp -d "$src/_build/covered.XXXXXX")
        git archive HEAD scripts platforms/ios platforms/shared src/button_native src/app | tar -xf - -C "$run"
        cd "$run"
        python3 - "$bug" <<'PY'
from pathlib import Path
import sys
p = Path("platforms/ios/Counter.m")
s = p.read_text()
old, new = {
    "edge": ("if (covered) _active = 0;", ""),
    "dock": ("CGFloat keyboard = [_owner editorKeyboardOverlap];", "CGFloat keyboard = 0;"),
}[sys.argv[1]]
assert s.count(old) == 1
p.write_text(s.replace(old, new))
p = Path('scripts/test-ios.sh')
s = p.read_text().replace('tests+=(-only-testing:BasisUITests)',
                          'tests=(-only-testing:BasisTests/ArticleTests/testArticle)')
p.write_text(s[:s.index('        bundle=')]+'    fi\ndone\n')
PY
        code=0
        bash scripts/test-ios.sh "$src/_build/hosts/article/button_native.c" article >out.txt 2>&1 || code=$?
        echo "$bug runner exit=$code"
        test "$code" = 65
        xcrun xcresulttool get test-results summary --path _build/hosts/run.*/tests.xcresult >result.json
        python3 - "$bug" <<'PY'
import json, sys
result = json.load(open("result.json"))
expected = {"edge":"covered edge variant 2", "dock":"CGRectGetMaxY(sheet)"}[sys.argv[1]]
for failure in result["testFailures"]:
    print(failure["testIdentifierString"], failure["failureText"])
assert any("ArticleTests" in f["testIdentifierString"] and expected in f["failureText"]
           for f in result["testFailures"])
PY
    )
done
