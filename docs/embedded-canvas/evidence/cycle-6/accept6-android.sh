#!/bin/bash
# Run in the clean clone after legacy.sh desktop-jni. JVM carriers only.
set -euo pipefail
export PATH="$BASIS_JAVA_DEPS/jdk/Contents/Home/bin:$PATH"
tmp=$(mktemp -d "$PWD/_build/tmp/tri.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
mkdir -p "$tmp/_build" "$tmp/docs/embedded-canvas/evidence/cycle-4"
cp -R _build/chart-java "$tmp/_build/"
cp docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh "$tmp/docs/embedded-canvas/evidence/cycle-4/"
python3 - "$(dirname "$0")/multitouch.sh" "$tmp/actions" <<'PY'
from pathlib import Path
import sys
probe=Path(sys.argv[1]).read_text().replace("ids[i]==7?64:192", "ids[i]==0?64:ids[i]==31?192:128")
probe=probe.replace("ids[i]==7?64:96","ids[i]==0?64:96")
probe=probe[:probe.index("        assert send(0,0,0,7)")] + """
        int first=mode%2==0?0:31, last=31-first, flags=mode<2?32:0;
        assert send(0,0,0,0) && send(5,0,0,31,0);
        assert send(5,0,1,31,17,0) && route.endsWith(" 17:1:4");
        assert send(2,0,0,0,31,17) && tick(generation);
        assert stat(generation,23)==64 && stat(generation,31)==96;
        assert send(6,flags,0,first,last,17);
        assert route.endsWith(" "+first+":"+(flags==32?4:3)+":5") : "wrong first "+route;
        assert stat(generation,19)==1 && View.disallow;
        assert send(2,0,0,17,last);
        assert route.endsWith(" 17:2:4 "+last+":2:7");
        assert send(3,0,0,17);
        assert route.endsWith(" 17:4:4 "+last+":4:1") : "missing peer "+route;
""" + probe[probe.index('        System.out.println("mode='):]
Path(sys.argv[2]).write_text(probe)
PY
source=platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java
sed 's/if (cancel \&\& handled)/if (cancel \&\& handled \&\& lastFlags != 4)/' "$source" >"$tmp/Chart.java"
javac -Werror -cp "_build/chart-java/main:$BASIS_JAVA_DEPS/api35.jar" -d "$tmp/_build/chart-java/main" "$tmp/Chart.java"
code=0
(cd "$tmp" && bash actions) >"$tmp/log" 2>&1 || code=$?
echo "mutant exit=$code"
test "$code" == 1
grep 'AssertionError: missing peer' "$tmp/log"
bash "$tmp/actions"
