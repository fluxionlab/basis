#!/usr/bin/env bash
# Run after the ordinary article build. The iOS mutation needs the simulator
# exclusively. Work only on local copies inside the current checkout.
set -euo pipefail
src="$PWD"
run=$(mktemp -d "$src/_build/drawer-mutant.XXXXXX")
export TMPDIR="$run"
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$src/_build/android-source-check}"
cp -R platforms src scripts "$run"
mkdir -p "$run/_build/hosts/article"
cp _build/hosts/article/button_native.{a,c} "$run/_build/hosts/article/"
cd "$run"
case ${1:?jni or focus} in
    jni)
        sed -i '' 's/nav->drawer, nav->transaction,/0, nav->transaction,/' platforms/android/bridge.c
        result=0
        bash "$src/docs/interactive-navigation/evidence/cycle-4/jni-smoke.sh" >out.txt 2>&1 || result=$?
        tail -6 out.txt
        test "$result" != 0
        grep -q 'AssertionError' out.txt
        grep -q 'step=2 mask=128 page=1 drawer=0' out.txt
        ;;
    focus)
        sed -i '' 's/focus = _detail.openDrawer;/focus = _detail.back;/' platforms/ios/Counter.m
        result=0
        bash scripts/test-ios.sh "$PWD/_build/hosts/article/button_native.c" article >out.txt 2>&1 || result=$?
        tail -6 out.txt
        test "$result" != 0
        xcrun xcresulttool get test-results summary --path _build/hosts/run.*/tests.xcresult >result.json
        python3 - <<'PY'
import json
result = json.load(open("result.json"))
for failure in result["testFailures"]:
    print(failure['testIdentifierString'], failure['failureText'])
assert any("focusTarget" in failure['failureText'] and "NavigationTests" in failure['testIdentifierString']
           for failure in result["testFailures"])
PY
        ;;
    *) exit 2 ;;
esac
echo "$1 mutation rejected, original command exit=$result"
