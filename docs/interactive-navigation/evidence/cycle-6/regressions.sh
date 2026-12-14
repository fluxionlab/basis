#!/usr/bin/env bash
set -euo pipefail
src="$PWD"
run=$(mktemp -d "$src/_build/back-routes.XXXXXX")
git archive HEAD scripts platforms/ios platforms/shared src/button_native src/app | tar -xf - -C "$run"
cd "$run"
cp platforms/ios/Counter.m original.m
cp scripts/test-ios.sh original.sh
for mutation in haptic source threshold direction; do
    python3 - "$mutation" <<'PY'
from pathlib import Path
import sys
mutation=sys.argv[1]
s=Path("original.m").read_text()
before, after = {
    "haptic": ("[[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];", ""),
    "source": ("if (source != _source) return NO;", ""),
    "threshold": ("endBack:x > 0.5", "endBack:x >= 0.5"),
    "direction": ("v.x > fabs(v.y)", "YES"),
}[mutation]
assert s.count(before)==1
Path("platforms/ios/Counter.m").write_text(s.replace(before,after))
test = "BasisUITests/WindowGestureTests/testArticleEdge" if mutation=="direction" else "BasisTests/ArticleTests/testArticle"
script = Path("original.sh").read_text().replace('tests+=(-only-testing:BasisUITests)',f'tests=(-only-testing:{test})')
script = script[:script.index('        bundle=')] + script[script.index('    fi\n    product='):]
Path("scripts/test-ios.sh").write_text(script)
PY
    code=0
    bash scripts/test-ios.sh "$src/_build/hosts/article/button_native.c" article > "$mutation.log" 2>&1 || code=$?
    echo "$mutation exit=$code"
    if [[ "$mutation" == haptic ]]; then
        test "$code" = 1
        grep 'Missing article API .*UIImpactFeedbackGenerator' "$mutation.log"
        continue
    fi
    test "$code" = 65 || { tail -12 "$mutation.log"; exit 1; }
    result=$(awk '/Writing result bundle/{getline;print $1}' "$mutation.log")
    xcrun xcresulttool get test-results summary --path "$result" > result.json
    python3 - "$mutation" <<'PY'
import json,sys
failure, = json.load(open('result.json'))['testFailures']
print(failure['testIdentifierString'],failure['failureText'])
needle = {'source':'routeEdge:UIGestureRecognizerStateChanged','threshold':'EDITOR_CLOSES','direction':'back.isHittable'}[sys.argv[1]]
assert needle in failure['failureText']
PY
done
