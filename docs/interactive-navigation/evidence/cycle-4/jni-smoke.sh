#!/usr/bin/env bash
# Supplemental macOS check of the Java/C boundary. No Android Views or SDK.
set -euo pipefail
root="$PWD"
deps="${BASIS_JAVA_DEPS:-$root/_build/android-source-check}"
jdk="$deps/jdk/Contents/Home"
out=$(mktemp -d "$root/_build/n2-jni.XXXXXX")
export TMPDIR="$out"
export PATH="$jdk/bin:$PATH"
python3 scripts/navigation-journey.py "$out/NavigationJourney.java" > "$out/navigation_journey.h"
cat > "$out/Probe.java" <<'JAVA'
package lab.fluxion.basis;
final class Probe extends Native {
    int generation, page, drawer, tx, calls, pulses, measured, retired, mask;
    double progress;
    @Override boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph,
            int permille, int commands, int id, int modal, int transaction, double amount, String excerpt) {
        assert ++calls == 1;
        mask = commands;
        if (id > 0 && page == 0) assert "行1·5".equals(excerpt);
        if (commands == 128) assert values.length == 0 && changes.length == 14;
        if (id != -1) {
            page = id;
            drawer = modal;
            tx = id == 0 ? 0 : transaction;
            progress = amount;
        }
        return true;
    }
    @Override double[] measure(String text, double size, double[] runs) {
        assert "A中文🙂".equals(text) && runs.length == 12;
        return new double[]{++measured,64,24,16};
    }
    @Override void retire(int token) { assert token > 0 && token <= measured; retired++; }
    @Override boolean apply(int changed, int paragraph, int ink, double[] boxes, int tag, int flags) {
        throw new AssertionError();
    }
    @Override void feedback() { assert drawer == 0; pulses++; }
    void run(int[][] trace) {
        boolean modal = trace == NavigationJourney.N2;
        assert sessions() == 0;
        generation = open(390, 844, 2);
        assert generation > 0 && sessions() == 1;
        for (int i=0; i<trace.length; i++) {
            int[] input = trace[i];
            int op = input[0], id = input[1];
            calls = mask = 0;
            if (op == -2) {
                assert close(generation) && sessions() == 0 && retired == measured && measured == 2;
                assert !back(generation, 1, 16, 3, 0);
                System.out.println("JNI article released sessions=0 retired=" + retired + " feedback=" + pulses);
                return;
            }
            if (op == 0) assert editorViewport(generation,390,844,2,0,47,0,34,0);
            else if (op == 3) assert scroll(generation, input[2]);
            else if (op == -3) {
                int top = drawer != 0 ? drawer : page;
                assert back(generation,top,16,id,0);
                assert back(generation,top,19,id,0);
            } else if (op >= 16) {
                int top = drawer != 0 ? drawer : page;
                assert !back(generation+1,top,op,id,0);
                assert !back(generation,top+1,op,id,0);
                assert !back(generation,top,op,id == 0 ? 1 : 0,0);
                assert !back(generation,top,op,id,Double.NaN);
                assert back(generation,top,op,id,input[2]/100.0);
            } else if (op > 0) assert documentEvent(generation,op);
            assert tick(generation) && calls == (op == -1 ? 0 : 1);
            if (modal) {
                assert page == (i >= 2 && i <= 14 ? 1 : 0);
                assert drawer == (i >= 3 && i <= 8 ? 2 : i >= 10 && i <= 13 ? 3 : 0);
                assert tx == (op == 16 || op == 17 ? id : 0);
                assert progress == (op == 17 ? input[2]/100.0 : 0);
                assert pulses == (i < 9 ? 0 : i < 14 ? 1 : i < 15 ? 2 : 3);
            } else {
                assert page == (i >= 4 && i <= 10 ? 1 : 0) && drawer == 0;
                assert tx == (i == 5 || i == 6 ? 1 : i == 9 || i == 10 ? 2 : 0);
                assert progress == (i == 6 || i == 10 ? 0.5 : 0);
                assert pulses == (i >= 11 ? 1 : 0);
            }
            System.out.println("JNI article step=" + i + " mask=" + mask + " page=" + page +
                    " drawer=" + drawer + " tx=" + tx + " progress=" + progress + " feedback=" + pulses);
        }
        throw new AssertionError("missing exit");
    }
    public static void main(String[] args) { new Probe().run(NavigationJourney.N1); new Probe().run(NavigationJourney.N2); }
}
JAVA
javac -Werror -h "$out" -d "$out" platforms/android/app/src/main/java/lab/fluxion/basis/Native.java "$out"/*.java
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_EDITOR=1 -dynamiclib \
    -I"$jdk/include" -I"$jdk/include/darwin" -I"$out" -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" \
    platforms/android/bridge.c platforms/shared/{basis,editor}.c _build/hosts/article/button_native.a -o "$out/libbasis.dylib"
python3 scripts/check-jni.py nm "$out/libbasis.dylib"
java -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.Probe
