#!/usr/bin/env bash
# Recompile historical Java peers against this checkout's Native.java and
# editor replay + ordinary article archives. No Android SDK or simulated Views.
set -euo pipefail
jdk="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home"
out=$(mktemp -d "$PWD/_build/editor-jni.XXXXXX")
trap 'rm -rf -- "$out"' EXIT
export TMPDIR="$out" PATH="$jdk/bin:$PATH"
python3 scripts/navigation-journey.py "$out/NavigationJourney.java" > "$out/navigation_journey.h"
python3 scripts/editor-journey.py "$out/EditorJourney.java" > "$out/editor_journey.h"
python3 - "$out" <<'PY'
from pathlib import Path
import re, sys

out = Path(sys.argv[1])
def adapt(source, name):
    # Only extend legacy callback signatures and reject unrelated callbacks.
    # The older assertion bodies and input sequences stay intact.
    source = source.replace("double size) {", "double size, double[] runs) {")
    def signature(match):
        params = match[1]
        if params.count(",") == 2:
            params += ", int paragraph, int permille"
        if params.count(",") == 4:
            params += ", int maskArg, int pageArg, int drawerArg, int txArg, double progressArg, String excerptArg"
        if params.count(",") != 10:
            raise ValueError("unknown editor callback")
        return "boolean applyEditors(" + params + ")"
    source, calls = re.subn(r"boolean applyEditors\(([^)]*)\)", signature, source)
    if calls != 1:
        raise ValueError("missing editor callback")
    extra = """
    boolean applyCanvas(int a,int b,double[] c,int d,int e,double[] f,double[] g) { throw new AssertionError(); }
    void canvasHold(int id) { throw new AssertionError(); }
"""
    if "void feedback()" not in source:
        extra += "    void feedback() { throw new AssertionError(); }\n"
    source = source.replace("extends Native {", "extends Native {" + extra)
    (out / (name + ".java")).write_text(source)

for filename in ("keyed-editor/evidence/cycle-9/Portable.java", "windowed-list/evidence/cycle-12/WindowJNI.java"):
    file = Path("docs", filename)
    adapt(file.read_text(), file.stem)

def extract(folder, path, rename=None):
    shell = Path("docs", folder, "evidence", "cycle-" + path).read_text()
    match, = re.findall(r'''cat > "\$out/(\w+).java" <<'JAVA'\n(.*?)\nJAVA\n''', shell, re.S)
    name, source = match
    if rename:
        source = re.sub(r"\b" + name + r"\b", rename, source)
    adapt(source, rename or name)

for n in [1,2,5,6,7,8,9]:
    extract("adaptive-content", str(n) + "/jni.sh")
extract("adaptive-content", "11/accept11-jni.sh")
extract("interactive-navigation", "4/jni-smoke.sh", "Navigation")
extract("interactive-navigation", "7/jni-n3.sh", "Editing")
extract("interactive-navigation", "8/jni-n4.sh")
PY
javac -Werror -h "$out" -d "$out" platforms/android/app/src/main/java/lab/fluxion/basis/{Native,Bounds}.java "$out"/*.java
for sample in editor article; do
    if [[ $sample == editor ]]; then
        replay=1
        peers=(Portable WindowJNI InsetsProbe DocumentProbe ArticleProbe DrawProbe ImageProbe RecoveryProbe RaceProbe)
    else
        replay=0
        peers=(Focus Navigation Editing Recovery)
    fi
    clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY="$replay" -dynamiclib \
        -I"$jdk/include" -I"$jdk/include/darwin" -I"$out" -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" \
        platforms/android/bridge.c platforms/shared/{basis,editor,canvas}.c "_build/hosts/$sample/button_native.a" -o "$out/libbasis.dylib"
    python3 scripts/check-jni.py nm "$out/libbasis.dylib"
    for peer in "${peers[@]}"; do
        echo "Desktop JNI $sample $peer"
        java -ea -Xcheck:jni -XX:-UsePerfData -Djava.io.tmpdir="$out" -Djava.library.path="$out" \
            -cp "$out" "lab.fluxion.basis.$peer"
    done
done
