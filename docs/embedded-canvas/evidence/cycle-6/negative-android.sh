#!/bin/bash
set -euo pipefail
e=$(cd "$(dirname "$0")" && pwd)
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export BASIS_JAVA_DEPS="$deps" PATH="$deps/jdk/Contents/Home/bin:$PATH"
scratch=$(mktemp -d "$PWD/_build/mutant.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
mkdir -p "$scratch/_build" "$scratch/docs/embedded-canvas/evidence/cycle-4"
cp -R _build/chart-java "$scratch/_build/"
cp docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh "$scratch/docs/embedded-canvas/evidence/cycle-4/"
source=platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java
reject() {
    local code=0
    javac -Werror -Xlint:deprecation -cp "_build/chart-java/main:$deps/api35.jar" -d "$scratch/_build/chart-java/main" "$scratch/Chart.java"
    (cd "$scratch" && bash "$e/$1.sh") >"$scratch/log" 2>&1 || code=$?
    test "$code" == 1
    echo "$2 exit=$code"
    grep "AssertionError: $2" "$scratch/log"
}
sed 's/if (cancel \&\& handled)/if (false)/' "$source" >"$scratch/Chart.java"
reject multitouch 'terminal state'
sed '/node.addAction(new AccessibilityAction(DELETE/d' "$source" >"$scratch/Chart.java"
reject semantics 'actions'
sed 's/case RIGHT: x = 8/case RIGHT: x = -8/' "$source" >"$scratch/Chart.java"
reject semantics 'first increment'
echo 'restored'
bash "$e/multitouch.sh"
bash "$e/semantics.sh"
