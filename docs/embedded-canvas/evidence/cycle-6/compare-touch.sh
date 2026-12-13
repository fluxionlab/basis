#!/bin/bash
# Same JVM, JNI, real two-marker root and test inputs in both runs. Swap
# only the Java dispatcher. The old code gets one read-only observation.
set -euo pipefail
e=$(cd "$(dirname "$0")" && pwd)
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export BASIS_JAVA_DEPS="$deps" PATH="$deps/jdk/Contents/Home/bin:$PATH"
tmp=$(mktemp -d "$PWD/_build/compare.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
mkdir -p "$tmp/_build" "$tmp/docs/embedded-canvas/evidence"
cp -R _build/chart-java "$tmp/_build/"
cp -R docs/embedded-canvas/evidence/cycle-{4,5} "$tmp/docs/embedded-canvas/evidence/"
target=platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java
git show 9a9b3d5:"$target" | sed '/if ((lastFlags \& 1) != 0) host.schedule();/a\
        host.didRoute(this,pointer,kind);
' >"$tmp/Chart.java"
javac -Werror -cp "_build/chart-java/main:$deps/api35.jar" -d "$tmp/_build/chart-java/main" "$tmp/Chart.java"
(
  cd "$tmp"
  bash "$e/legacy.sh" loss contact >legacy.log
  echo "9a9b3d5 Chart + E3 archive, old single-contact regressions"
  test "$(grep -c 'disallow=false nextDown=7' legacy.log)" == 12
  test "$(grep -c ' clean=1' legacy.log)" == 60
  echo "12/12 + 60/60 passed"
)
for mode in 1 3; do
    sed -e "s/for(int i=0;i<4;i++)/for(int i=$mode;i<=$mode;i++)/" \
        -e 's/assert route.endsWith(" 11:4:5 7:3:1");/assert route.endsWith(" 11:4:5 7:3:1") : "cancel flag " + route;/' \
        "$e/multitouch.sh" >"$tmp/one.sh"
    code=0
    (cd "$tmp" && bash one.sh) >"$tmp/result" 2>&1 || code=$?
    echo "9a9b3d5 Chart mode=$mode exit=$code"
    test "$code" == 1
    if [[ $mode == 1 ]]; then grep 'AssertionError: cancel flag .*11:3:5 7:3:1' "$tmp/result"
    else grep 'mode=3 contacts=1 pointers=1 captures=1 disallow=true' "$tmp/result"; grep 'AssertionError: terminal state' "$tmp/result"; fi
    echo "current Chart mode=$mode"
    bash "$tmp/one.sh"
done
