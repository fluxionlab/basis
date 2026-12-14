#!/usr/bin/env bash
# Exercise the actual CI -> dispatcher -> runner chain in a disposable checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p _build
fixture=$(mktemp -d "$PWD/_build/negative.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
cp -R scripts src platforms moon.mod moon.work README.mbt.md .gitignore "$fixture/"
# Nested CI rechecks these pinned inputs before use. Share no compiled
# classes or build results, and avoid another download during a fault test.
for input in View-api35.source credentials-1.5.0.aar annotation-1.3.0.jar; do
    if [[ -s "_build/credential-libs/$input" ]]; then
        mkdir -p "$fixture/_build/credential-libs"
        cp "_build/credential-libs/$input" "$fixture/_build/credential-libs/"
    fi
done
java_deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
cd "$fixture"
# A missed failure must not recurse into another set of negative tests.
echo 'exit 93' > scripts/test-host-failures.sh
git init -q
git add src
expect_failure() {
    local label=$1 code=$2 pattern=$3 actual=0
    shift 3
    "$@" > output.txt 2>&1 || actual=$?
    if [[ $actual == 0 || $actual == 93 || ($code != any && $actual != "$code") ]] ||
        ! grep -Eq "$pattern" output.txt; then
        echo "Unexpected result for $label ($actual)" >&2
        cat output.txt >&2
        exit 1
    fi
    echo "Rejected $label (exit $actual): $(grep -E "$pattern" output.txt | tail -n 1)"
}
mv scripts/test-native-hosts.sh runner
expect_failure 'missing runner' 1 'require a non-empty' bash scripts/ci.sh
echo 'echo sentinel >&2; exit 42' > scripts/test-native-hosts.sh
expect_failure 'runner status' 42 '^sentinel$' bash scripts/ci.sh
mv runner scripts/test-native-hosts.sh

# Check the real SDK replay and the public outcome population separately.
if [[ $(uname -s) == Darwin || ${BASIS_ANDROID:-} == required ]]; then
    mode=ios
    if [[ ${BASIS_ANDROID:-} == required ]]; then mode=android; fi
    trace=../hosts/editor/$mode.txt
    sed 's/Code F step=2 action=81 tag=2/Code F step=2 action=81 tag=0/' "$trace" > missing-hint.txt
    expect_failure 'missing code hint' 1 'Code mismatch at F step 2' \
        python3 scripts/check-code-entry.py "$mode" missing-hint.txt
    sed 's/Code W step=4 action=965 tag=0/Code W step=4 action=965 tag=6/' "$trace" > stale-hint.txt
    expect_failure 'recycled code hint' 1 'Code mismatch at W reuse' \
        python3 scripts/check-code-entry.py "$mode" stale-hint.txt
    sed 's/step=7 op=oldAccept counts=222101C/step=7 op=oldAccept counts=222100CS/' "$trace" > old.txt
    expect_failure 'stale Passkey success' 1 'Passkey mismatch at .*step=7 op=oldAccept' \
        python3 scripts/passkey-journey.py check old.txt
    sed '/path=0 step=0 op=noDomain/d' "$trace" > absent.txt
    expect_failure 'missing Passkey failure' 1 'Passkey mismatch at .*op=noDomain' \
        python3 scripts/passkey-journey.py check absent.txt
fi
cp platforms/ios/Passkey.h passkey.original
sed 's/BasisPasskeySuccess,/BasisPasskeyExtra, BasisPasskeySuccess,/' passkey.original > platforms/ios/Passkey.h
expect_failure 'unknown Passkey outcome' 1 'Unknown Passkey results' python3 scripts/passkey-journey.py ios
mv passkey.original platforms/ios/Passkey.h

# Restore each real implicit owner separately and exercise listener capture
# and removal. Each mutant must compile and fail in the ownership check.
if [[ ${BASIS_ANDROID:-} == required || -s $java_deps/api35.jar ]]; then
    toolbar=platforms/android/app/src/main/java/lab/fluxion/basis/DocumentToolbar.java
    cp "$toolbar" toolbar.original
    for control in Title Preview; do
        sed "s/static final class $control/final class $control/" toolbar.original > "$toolbar"
        expect_failure "document retained by $control" 1 "Android ownership violation: .*$control.*this" \
            env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    done
    sed 's/setOnClickListener(input)/setOnClickListener(v -> host.documentInput(ACTIVATE))/' \
        toolbar.original > "$toolbar"
    expect_failure 'document listener retained host' 1 'Android ownership violation: .*captures .*Host' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed '/preview.setOnTouchListener(null)/d' toolbar.original > "$toolbar"
    expect_failure 'document touch listener not cleared' 1 'missing listeners .*setOnTouchListener null' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    # A valid ABI must still reach the Java compiler through the native runner.
    sed 's/final class DocumentToolbar {/final class DocumentToolbar { UnknownToolbarType invalid;/' \
        toolbar.original > "$toolbar"
    expect_failure 'Android app compilation' 1 'symbol:.*class UnknownToolbarType' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/test-native-hosts.sh
    mv toolbar.original "$toolbar"
    activity=platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java
    cp "$activity" activity.original
    for layer in detail drawer; do
        sed "/void resize()/,/private void attach(/ { /$layer.place(this);/d; }" activity.original > "$activity"
        expect_failure "article stale overlay $layer" 1 "missing listeners .*resize place $layer" \
            env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    done
    sed '/void observeInsets()/,/void resize()/ { /current.resize();/d; }' activity.original > "$activity"
    expect_failure 'article ignored window insets' 1 'window listeners .* resize callers' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed 's/new StyleSpan(runs\[i+3\] == 0 ? Typeface.NORMAL : Typeface.BOLD)/this/' activity.original > "$activity"
    expect_failure 'document retained by style span' 1 'Android ownership violation: .*Host.measure setSpan' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed 's/host.top().systemClose()/host.top().closePage()/' activity.original > "$activity"
    expect_failure 'article legacy back bypassed arbitration' 1 'missing listeners .*onBackPressed systemClose' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed 's/ACTION_ACCESSIBILITY_FOCUS/ACTION_FOCUS/' activity.original > "$activity"
    expect_failure 'article stole edit focus' 1 'expected ACTION_ACCESSIBILITY_FOCUS' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed 's/HapticFeedbackConstants.CONFIRM/HapticFeedbackConstants.LONG_PRESS/' activity.original > "$activity"
    expect_failure 'article used wrong feedback' 1 'expected CONFIRM feedback' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    mv activity.original "$activity"
    detail=platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java
    cp "$detail" detail.original
    sed '/void cover(/,$! { /system.register();/d; }' detail.original > "$detail"
    expect_failure 'article system back not installed' 1 'missing listeners .*ArticleDetail.<init> register' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    for op in register unregister; do
        sed "/void cover(/,/private static void background/ { /system.$op();/d; }" detail.original > "$detail"
        expect_failure "article covered system back missing $op" 1 "missing listeners .*ArticleDetail.cover $op" \
            env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
        sed "/void interrupt(/,/boolean dispatchTouchEvent(/ { /system.$op();/d; }" detail.original > "$detail"
        expect_failure "article cancelled system back missing $op" 1 "missing listeners .*ArticleDetail.interrupt $op" \
            env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    done
    sed 's/d\.interrupt()/d.end(false)/' detail.original > "$detail"
    expect_failure 'article reused cancelled receiver' 1 'missing listeners .*onBackCancelled interrupt' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed 's/d.move(event.getProgress())/d.move(0)/' detail.original > "$detail"
    expect_failure 'article ignored system progress' 1 'missing listeners .*onBackProgressed getProgress' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed '/openDrawer.setOnClickListener(null)/d' detail.original > "$detail"
    expect_failure 'article opener retained' 1 'missing listeners .*ArticleDetail.setOnClickListener null openDrawer' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed '/source.unregisterOnBackInvokedCallback(this)/d' detail.original > "$detail"
    expect_failure 'article retained system back' 1 'missing listeners .*unregisterOnBackInvokedCallback' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed '/back.setOnClickListener(null)/d' detail.original > "$detail"
    expect_failure 'article click listener not cleared' 1 'missing listeners .*ArticleDetail.setOnClickListener null' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    sed 's/PRIORITY_DEFAULT, this/PRIORITY_DEFAULT, null/' detail.original > "$detail"
    expect_failure 'article system back registered wrong receiver' 1 'registered foreign callback' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    mv detail.original "$detail"
    manifest=platforms/android/app/src/main/AndroidManifest.xml
    cp "$manifest" manifest.original
    sed 's/enableOnBackInvokedCallback="true"/enableOnBackInvokedCallback="false"/' manifest.original > "$manifest"
    expect_failure 'article predictive back disabled' 1 'Predictive back disabled' \
        env BASIS_JAVA_DEPS="$java_deps" bash scripts/check-android-owners.sh
    mv manifest.original "$manifest"
fi

# The ordinary article must be qualified independently of the replay root.
expect_failure 'article missing standalone run' 1 'Missing or incorrect standalone' \
    python3 scripts/check-article.py ../hosts/windowed/roundtrip.txt
sed 's/actions=1/actions=0/' ../hosts/article/roundtrip.txt > incomplete.txt
expect_failure 'article action missing' 1 'Missing or incorrect standalone' \
    python3 scripts/check-article.py incomplete.txt
if [[ $(uname -s) == Darwin ]]; then
    expect_failure 'article ordinary XCTest missing' 1 'Missing or duplicate ordinary' \
        python3 scripts/check-article.py ../hosts/article/roundtrip.txt
fi
mkdir -p _build/hosts/article
cp ../hosts/article/{generated.o,basis.o,roundtrip.o} _build/hosts/article/
cp ../hosts/editor/button_native.a _build/hosts/article/
expect_failure 'article replay archive' 1 'unexpected replay fixture' \
    python3 scripts/check-button-abi.py _build/hosts/article
sed 's/int32_t basis_editor_resize/double basis_editor_resize/' src/button_native/abi.h > incompatible.h
expect_failure 'article editor signature' 1 'conflicting types for .*basis_editor_resize' \
    clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Wno-unused-value \
    -include incompatible.h -fsyntax-only ../hosts/article/button_native.c

native=platforms/android/app/src/main/java/lab/fluxion/basis/Native.java
cp "$native" native.original
sed 's/native boolean back(/native boolean extraBack(/' native.original > "$native"
expect_failure 'article JNI method uncovered' 1 'unknown or missing JNI coverage' python3 scripts/check-jni.py
mv native.original "$native"

# Exercise the classifier on actual replay output and each structural source.
moon test --target native ./src/app > observed.txt
moon test --target native ./src/app/canvas_wbtest.mbt -v > canvas.txt
moon test --target native ./src/app/canvas_boundary_wbtest.mbt -v >> canvas.txt
sed 's/^ChartBounds hit 2 3 64 2 7/ChartBounds hit 2 3 64 2 0/' ../hosts/canvas/bounds.txt > incomplete.txt
expect_failure 'canvas hit against rejected scene' 1 'wrong boundary.*hit 2 3 64' \
    python3 scripts/check-canvas.py bounds incomplete.txt
sed 's/^ChartBounds size 2 3 1 1/ChartBounds size 2 3 1 0/' ../hosts/canvas/bounds.txt > incomplete.txt
expect_failure 'canvas stuck on replacement' 1 'wrong boundary.*size 2 3' \
    python3 scripts/check-canvas.py bounds incomplete.txt
sed 's/^ChartBounds caption 1 2 3/ChartBounds caption 1 2 2/' ../hosts/canvas/bounds.txt > incomplete.txt
expect_failure 'canvas stale graph-only frame' 1 'wrong boundary.*caption 1 2' \
    python3 scripts/check-canvas.py bounds incomplete.txt
sed 's/^ChartBounds scroll 560 160 1 80/ChartBounds scroll 560 160 1 160/' canvas.txt > incomplete.txt
expect_failure 'canvas invalid offset on recovery' 1 'wrong boundary.*scroll 560 160 1' \
    python3 scripts/check-canvas.py moon-bounds incomplete.txt
for trace in canvas.txt ../hosts/canvas/roundtrip.txt; do
    sed '/^CanvasE2 packet 10 /d' "$trace" > incomplete.txt
    expect_failure 'canvas missing transparent presentation' 1 'missing or extra board records' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE2 packet 5 /s/1396982604,1,2,9/1396982604,1,1,9/' "$trace" > incomplete.txt
    expect_failure 'canvas missing disjoint damage' 1 'unexpected CanvasE2 packet 5' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE1 packet 5 /s/1396982604,1,1,13/1396982604,1,0,13/' "$trace" > incomplete.txt
    expect_failure 'canvas missing recovery damage' 1 'unexpected CanvasE1 packet 5' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed 's/^CanvasE1 input 6 7 3 64 48 1 0 0/CanvasE1 input 6 7 3 64 48 1 1 0/' "$trace" > incomplete.txt
    expect_failure 'canvas retained pointer' 1 'unexpected CanvasE1 input 6' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE3 input 2 3 4 11 /s/ 5 1 1 / 1 1 1 /' "$trace" > incomplete.txt
    expect_failure 'canvas released remaining pointer' 1 'unexpected E3 input 2 3' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE4 packet 1 /s/16,136,1,/16,136,2,/' "$trace" > incomplete.txt
    expect_failure 'canvas wrong text identity' 1 'unexpected CanvasE4 packet 1' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE4 frame 3 /s/ 2 2 1 / 2 2 2 /' "$trace" > incomplete.txt
    expect_failure 'canvas early release' 1 'unexpected CanvasE4 frame 3' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE4 batch 0 2 /s/1396982604,1,1,16/1396982604,1,0,16/' "$trace" > incomplete.txt
    expect_failure 'canvas shared recovery lost damage' 1 'unexpected CanvasE4 batch 0' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed 's/^CanvasE4 input 0 8 -6 7 -1 /CanvasE4 input 0 8 -6 7 7 /' "$trace" > incomplete.txt
    expect_failure 'canvas stale down after replacement' 1 'unexpected CanvasE4 input 0' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE4 closed 3 /d' "$trace" > incomplete.txt
    expect_failure 'canvas missing repeated close' 1 'missing or extra E4 records' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasPool 1 /d' "$trace" > incomplete.txt
    expect_failure 'canvas missing replacement' 1 'missing or extra E4 records' \
        python3 scripts/check-canvas.py moon incomplete.txt
    sed '/^CanvasE3 frame 4 4 /d' "$trace" > incomplete.txt
    expect_failure 'canvas missing removal' 1 'missing or extra E3 records' \
        python3 scripts/check-canvas.py moon incomplete.txt
done
expect_failure 'canvas missing native gate' 1 'missing or duplicate K1 native gate' \
    python3 scripts/check-canvas.py report canvas.txt
cp platforms/shared/canvas.h canvas.original
sed 's/CANVAS_SWITCH }/CANVAS_SWITCH, CANVAS_EXTRA }/' canvas.original > platforms/shared/canvas.h
expect_failure 'canvas unknown input' 1 'unexpected native inputs' \
    python3 scripts/check-canvas.py moon canvas.txt
mv canvas.original platforms/shared/canvas.h
for target in ios android; do
    trace=../hosts/canvas/ios.txt
    test_name=testChartGestures
    if [[ $target == android ]]; then
        if [[ ${BASIS_ANDROID:-} != required ]]; then continue; fi
        trace=../hosts/canvas/android-run.txt
        test_name=gestures
    elif [[ $(uname -s) != Darwin ]]; then
        continue
    fi
    judge=(python3 scripts/check-canvas.py "$target" incomplete.txt ../hosts/canvas/roundtrip.txt)
    if [[ $target == android ]]; then
        sed '/^ChartLoss 1 3 56 /d' "$trace" > incomplete.txt
        expect_failure 'canvas android missing loss terminal' 1 'wrong loss callbacks' "${judge[@]}"
    fi
    sed "s/$test_name/otherTest/g" "$trace" > incomplete.txt
    expect_failure "canvas $target missing gesture test" 1 "unknown $target chart tests" "${judge[@]}"
    sed '/^ChartE1 input 8 7 4 /s/ 0$/ 1/' "$trace" > incomplete.txt
    expect_failure "canvas $target blocked parent" 1 'wrong platform callback' "${judge[@]}"
    sed '/^ChartE1 frame 3 /s/52,52,24,40/0,0,256,160/' "$trace" > incomplete.txt
    expect_failure "canvas $target full drag" 1 'wrong platform damage' "${judge[@]}"
    sed '/^ChartE1 frame 9 /s/frame 9 0/frame 9 1/' "$trace" > incomplete.txt
    expect_failure "canvas $target extra submit" 1 'wrong platform frame' "${judge[@]}"
    sed '/^ChartE2 frame 10 /s/0,8,16,240,128/-/' "$trace" > incomplete.txt
    expect_failure "canvas $target missing clear" 1 'wrong board damage' "${judge[@]}"
    sed '/^ChartE2 frame 7 /d' "$trace" > incomplete.txt
    expect_failure "canvas $target missing surface recovery" 1 'missing or extra board platform records' "${judge[@]}"
    sed '/^ChartE3 input 1 3 3 7 /s/ 1$/ 0/' "$trace" > incomplete.txt
    expect_failure "canvas $target blocked peer" 1 'wrong E3 interception' "${judge[@]}"
    sed '/^ChartE3 frame 6 2 /s/PQBR$/PQB/' "$trace" > incomplete.txt
    expect_failure "canvas $target missing semantic child" 1 'wrong E3 focus order' "${judge[@]}"
    sed '/^ChartE3 frame 6 3 /s/PQBR$/QPBR/' "$trace" > incomplete.txt
    expect_failure "canvas $target wrong traversal" 1 'wrong E3 focus order' "${judge[@]}"
    sed '/^ChartE3 input 6 4 111 /d' "$trace" > incomplete.txt
    expect_failure "canvas $target missing semantic delete" 1 'missing or extra E3 records' "${judge[@]}"
    sed '/^ChartE4 frame 4 /s/ 2 2 2 2 2 / 2 2 2 2 1 /' "$trace" > incomplete.txt
    expect_failure "canvas $target missing final release" 1 'unexpected CanvasE4 frame 4' "${judge[@]}"
    sed '/^ChartE4 state 0 2 /s/1 2 2 1 2 1 0 /1 2 2 1 2 1 1 /' "$trace" > incomplete.txt
    expect_failure "canvas $target early recovery release" 1 'unexpected CanvasE4 state 0' "${judge[@]}"
    sed '/^ChartE4 input 2 1 /s/7 1 1$/7 1 0/' "$trace" > incomplete.txt
    expect_failure "canvas $target missing capture before close" 1 'unexpected CanvasE4 input 2' "${judge[@]}"
    sed '/^ChartPool 0 /d' "$trace" > incomplete.txt
    expect_failure "canvas $target missing close after refusal" 1 'missing or extra E4 records' "${judge[@]}"
    sed '/^ChartE1 exit /d' "$trace" > incomplete.txt
    expect_failure "canvas $target missing exit" 1 'missing or extra platform records' "${judge[@]}"
done
moon test --target native ./src/app/navigation_wbtest.mbt -v > navigation.txt
check_navigation_failures() {
    local source=$1 trace=$2
    sed '/^N4 frame .*op=-13 /s/50,422,4/50,375,4/' "$trace" > incomplete.txt
    expect_failure "N4 $source clipped detail" 1 'wrong recovery presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 detach .*step=13 /s/retired=3/retired=2/' "$trace" > incomplete.txt
    expect_failure "N4 $source detached pool" 1 'wrong detached generation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 frame .*op=-15 /s/,2,1,3,-1,-1,1,4,/,2,0,0,-1,-1,1,4,/' "$trace" > incomplete.txt
    expect_failure "N4 $source wrong recovered selection" 1 'wrong recovered editing identity' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 frame .*step=10 op=-15 /s/drawer=2,0/drawer=0,0/' "$trace" > incomplete.txt
    expect_failure "N4 $source lost accepted drawer" 1 'wrong recovery presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 frame .*op=-16 /s/calls=0/calls=1/' "$trace" > incomplete.txt
    expect_failure "N4 $source stale commit" 1 'wrong recovery presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 frame .*op=8 /s/page=1,0,0,0,4/page=1,1,50,195,4/' "$trace" > incomplete.txt
    expect_failure "N4 $source resumed gesture" 1 'wrong recovery presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 frame .*op=-8 /s/,47,3088,7,70,/,47,3088,7,69,/' "$trace" > incomplete.txt
    expect_failure "N4 $source rejected disposal" 1 'wrong recovery lifecycle' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 exit cap=1 .*feedback=4/s/clean=1/clean=0/' "$trace" > incomplete.txt
    expect_failure "N4 $source leaked mount" 1 'wrong recovery exit' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N4 exit cap=0/d' "$trace" > incomplete.txt
    expect_failure "N4 $source missing exit" 1 'missing or extra recovery record' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N3 frame .*step=4 /s/anchor=2,0/anchor=3,0/' "$trace" > incomplete.txt
    expect_failure "N3 $source wrong anchor" 1 'wrong edit presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N3 frame .*step=16 /s/,2,1,3,-1,-1,1,4,/,2,1,1,-1,-1,1,4,/' "$trace" > incomplete.txt
    expect_failure "N3 $source selection lost on cancel" 1 'wrong edit snapshot' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N3 frame .*step=19 /s/page=1,2,/page=1,0,/' "$trace" > incomplete.txt
    expect_failure "N3 $source stale cancel" 1 'wrong edit presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N3 frame .*step=22 /s/,3280,10,70,/,3280,11,70,/' "$trace" > incomplete.txt
    expect_failure "N3 $source advanced rejected base" 1 'wrong edit lifecycle' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N3 frame .*step=22 /s/,24,0,1,19,/,24,0,0,19,/' "$trace" > incomplete.txt
    expect_failure "N3 $source missing callback" 1 'wrong edit lifecycle' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N3 frame cap=1 step=23 /s/feedback=1/feedback=2/' "$trace" > incomplete.txt
    expect_failure "N3 $source repeated feedback" 1 'wrong edit presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N3 exit cap=0/d' "$trace" > incomplete.txt
    expect_failure "N3 $source missing cleanup" 1 'missing or extra edit record' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N2 frame .*step=5 /s/drawer=2,160/drawer=2,0/' "$trace" > incomplete.txt
    expect_failure "N2 $source stationary drawer" 1 'wrong presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N2 frame .*step=9 /s/,2,1,1,\([0-9]*,[0-9]*,1,0,\)/,2,2,2,\1/' "$trace" > incomplete.txt
    expect_failure "N2 $source double disposal" 1 'wrong lifecycle' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N2 frame cap=1 step=14 /s/feedback=2/feedback=1/' "$trace" > incomplete.txt
    expect_failure "N2 $source missing accessible feedback" 1 'wrong presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N2 frame .*step=13 /d' "$trace" > incomplete.txt
    expect_failure "N2 $source missing system cancellation" 1 'missing or extra navigation record' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
}
for source in moon c11; do
    trace=navigation.txt
    if [[ $source == c11 ]]; then trace=../hosts/article/roundtrip.txt; fi
    check_navigation_failures "$source" "$trace"
    sed '/^N1 handover case=10 /s/tx=1/tx=0/' "$trace" > incomplete.txt
    expect_failure "N1 $source stale transaction" 1 'wrong handover' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 handover case=9 /s/disposals=0/disposals=1/' "$trace" > incomplete.txt
    expect_failure "N1 $source lost confirmed page" 1 'wrong handover' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 handover case=14 /d' "$trace" > incomplete.txt
    expect_failure "N1 $source missing handover" 1 'missing or extra handover' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed 's/,50,195,4/,50,0,4/g' "$trace" > incomplete.txt
    expect_failure "N1 $source stationary detail" 1 'wrong presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 frame .*step=7 /s/,66,20,21,23,/,65,20,21,23,/' "$trace" > incomplete.txt
    expect_failure "N1 $source cancelled scope lost" 1 'wrong lifecycle' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 exit cap=1/d' "$trace" > incomplete.txt
    expect_failure "N1 $source missing teardown" 1 'missing or extra navigation record' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
done
for source in ios android; do
    if [[ $source == ios && $(uname -s) != Darwin ]]; then continue; fi
    if [[ $source == android && ${BASIS_ANDROID:-} != required ]]; then continue; fi
    trace=../hosts/article/$source.txt
    check_navigation_failures "$source" "$trace"
    sed '/^Article back route=1 /d' "$trace" > incomplete.txt
    expect_failure "N2 $source missing competing gesture" 1 'incorrect ordinary back routes' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 frame .*step=6 /s/,50,195,4/,50,0,4/' "$trace" > incomplete.txt
    expect_failure "N1 $source stationary detail" 1 'wrong presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 frame .*step=7 /s/calls=1/calls=2/' "$trace" > incomplete.txt
    expect_failure "N1 $source extra submit" 1 'wrong presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 frame .*step=10 /s/,[0-9]*$/,99999/' "$trace" > incomplete.txt
    expect_failure "N1 $source extra layout" 1 'unexpected native traversal' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 frame cap=1 step=11 /s/feedback=1/feedback=0/' "$trace" > incomplete.txt
    expect_failure "N1 $source lost feedback" 1 'wrong presentation' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    sed '/^N1 exit cap=1/d' "$trace" > incomplete.txt
    expect_failure "N1 $source missing teardown" 1 'missing or extra navigation record' \
        python3 scripts/check-navigation.py "$source" incomplete.txt
    if [[ $source == ios ]]; then
        sed 's/testArticleEdge/otherTest/' "$trace" > incomplete.txt
        expect_failure 'N1 iOS missing gesture test' 1 'unknown iOS article test' \
            python3 scripts/check-navigation.py ios incomplete.txt
    fi
done
moon test --target native ./src/app/adaptive_wbtest.mbt -v > adaptive.txt
sed '/A5 focused field fits/d' adaptive.txt > incomplete.txt
expect_failure 'article focus case missing' 1 'MoonBit observations' \
    python3 scripts/check-adaptive.py moon incomplete.txt
# The field top excludes the picture, and delivery alone can move a field
# beyond the keyboard. Restore the two faults independently.
cp src/app/editor_window.mbt focus.original
sed 's/let image = window.index\[i\].picture_height/let image = 0.0/' focus.original > src/app/editor_window.mbt
expect_failure 'article focus includes illustration' 2 'A5 focused field fits.*failed:.*FAILED:' \
    moon test --target native ./src/app/adaptive_wbtest.mbt -f 'A5 focused field fits*'
cp focus.original src/app/editor_window.mbt
cp src/app/editor.mbt focus-input.original
sed 's/^        window.picture.changed$/        false/' focus-input.original > src/app/editor.mbt
expect_failure 'article focus skipped on delivery' 2 'A5 focused field fits.*failed:.*FAILED:' \
    moon test --target native ./src/app/adaptive_wbtest.mbt -f 'A5 focused field fits*'
mv focus-input.original src/app/editor.mbt
sed 's/!window.pending_scroll && resized/resized/' focus.original > src/app/editor_window.mbt
expect_failure 'article focus overwrote native drag' 2 'A5 focus reveal respects.*failed:.*FAILED:' \
    moon test --target native ./src/app/adaptive_wbtest.mbt -f 'A5 focus reveal respects*'
sed 's/self.frames.get/self.shown.get/g;s/editor_pixels(window.offset, scale)/editor_pixels(window.reported, scale)/' \
    focus.original > src/app/editor_window.mbt
expect_failure 'article focus forgot refused correction' 2 'A5 focus correction survives.*failed:.*FAILED:' \
    moon test --target native ./src/app/adaptive_wbtest.mbt -f 'A5 focus correction survives*'
mv focus.original src/app/editor_window.mbt
sed '/Rejected removal gates picture/d' adaptive.txt > incomplete.txt
expect_failure 'image removal missing moon case' 1 'MoonBit observations' \
    python3 scripts/check-adaptive.py moon incomplete.txt
# The host can still display a deleted row. Restore the old admission rule,
# then independently allow the old slot to survive an intermediate batch.
cp src/app/editor.mbt editor.original
sed '/window.positions.contains(1) \&\&/,/window.picture.accept(event)/{ /window.picture.accept(event)/!d; }' \
    editor.original > src/app/editor.mbt
expect_failure 'image removal confirmed tag alone' 2 'Rejected removal gates picture.*failed:.*FAILED:' \
    moon test --target native ./src/app/adaptive_wbtest.mbt -f 'Rejected removal gates*'
sed 's/if !window.positions.contains(1) {/if self.patches.length() == 1 \&\& !window.positions.contains(1) {/' \
    editor.original > src/app/editor.mbt
expect_failure 'image removal skipped intermediate batch' 2 'Rejected removal distinguishes batch.*failed:.*FAILED:' \
    moon test --target native ./src/app/adaptive_wbtest.mbt -f 'Rejected removal distinguishes*'
mv editor.original src/app/editor.mbt
sed '/A6 out of order/d' adaptive.txt > incomplete.txt
expect_failure 'image race missing moon test' 1 'MoonBit observations' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A6 step=4 /s/image=0,6,6,88/image=0,5,5,64/' adaptive.txt > incomplete.txt
expect_failure 'image race late success changed B' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A6 step=12 /s/delivery=0,0/delivery=1,0/' adaptive.txt > incomplete.txt
expect_failure 'image race late error accepted' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A6 step=28 /s/image=6,0,0/image=0,0,0/' adaptive.txt > incomplete.txt
expect_failure 'image race lost remount request' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A6 step=69 /d' adaptive.txt > incomplete.txt
expect_failure 'image race missing unmounted completion' 1 'incomplete A6' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/A5 refused source cannot swallow/d' adaptive.txt > incomplete.txt
expect_failure 'picture missing moon source recovery' 1 'MoonBit observations' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A5 step=8 /d' adaptive.txt > incomplete.txt
expect_failure 'picture missing retry' 1 'incomplete A5' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A5 step=2 /s/,40,1,1 /,64,1,1 /' adaptive.txt > incomplete.txt
expect_failure 'picture wrong placeholder' 1 'wrong A5 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A5 step=11 /s/image=0,8,8/image=0,8,6/' adaptive.txt > incomplete.txt
expect_failure 'picture accepted older request' 1 'wrong A5 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A5 clean=/s/invalid=[0-9]*/invalid=0/' adaptive.txt > incomplete.txt
expect_failure 'picture wrong invalid input coverage' 1 'wrong A5 exit' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^A3 baseline step=1 /s/gap=-4/gap=4/' adaptive.txt > incomplete.txt
expect_failure 'article stale aligned sibling' 1 'wrong A3 validation or baseline' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A3 step=2 /d' adaptive.txt > incomplete.txt
expect_failure 'article missing retry' 1 'incomplete A3' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A3 step=1 /s/scale=1000/scale=1250/' adaptive.txt > incomplete.txt
expect_failure 'article refused font published' 1 'unexpected A3 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A4 step=4 /d' adaptive.txt > incomplete.txt
expect_failure 'article draw missing retry' 1 'incomplete A4' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A4 step=3 /s/shown=2/shown=4/' adaptive.txt > incomplete.txt
expect_failure 'article draw refused candidate displayed' 1 'wrong A4 candidate or adoption' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A4 step=1 /s/pool=2,0,2/pool=3,0,3/' adaptive.txt > incomplete.txt
expect_failure 'article draw repeated measurement' 1 'wrong A4 candidate or adoption' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A4 step=5 /s/epoch=2/epoch=1/' adaptive.txt > incomplete.txt
expect_failure 'article draw reused old pool' 1 'wrong A4 presentation' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A4 step=2 /s/work=1,18,2,1,1,1,/work=1,18,2,1,1,2,/' adaptive.txt > incomplete.txt
expect_failure 'article draw recomputed on tint' 1 'wrong A4 work' \
    python3 scripts/check-adaptive.py moon incomplete.txt
# The C11 classifier verifies symbols in the object that produced this log.
# Keep its symbol check enabled inside the isolated source fixture too.
mkdir -p _build/hosts/editor
cp ../hosts/editor/generated.o _build/hosts/editor/
sed '/^Adaptive A6 step=19 /s/rows=17/rows=1/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'image race reused binding changed' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A6 step=35 /s/delivery=0,1/delivery=1,1/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'image race foreign instance' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A6 step=44 /s/delivery=0,1/delivery=1,1/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'image race old generation' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A6 step=53 /s/base=2/base=3/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'image race refusal advanced' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A6 step=61 /s/image=6,0,0,40/image=6,5,5,64/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'image race superseded retry' 1 'wrong A6 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A6 step=74 /s/clean=1/clean=0/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'image race unreleased root' 1 'wrong A6 exit' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^A6 refused removal:/d' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'image removal missing c11 path' 1 'missing C11 rejected removal' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^A5 refused producer recovery:/d' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'picture missing c11 source recovery' 1 'missing C11 picture source recovery' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A5 step=7 /s/image=0,7,0/image=0,7,7/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'picture early publication' 1 'wrong A5 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A5 step=8 /s/anchor=146/anchor=98/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'picture lost anchor' 1 'wrong A5 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A5 clean=/s/rejected=[0-9]*/rejected=0/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'picture wrong command rejection' 1 'wrong A5 exit' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A3 step=1 /s/pool=4,2,3/pool=4,2,2/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'article old presentation released' 1 'unexpected A3 frame' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^A3 validation /s/invalid=[0-9]*/invalid=0/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'article invalid scale not exercised' 1 'wrong A3 validation or baseline' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A4 step=5 /s/pool=2,0,2,0,0,1/pool=2,0,2,0,0,0/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'article draw premature old release' 1 'wrong A4 ownership' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
sed '/^Adaptive A4 step=6 /s/pool=2,0,2,0,0,0/pool=2,0,2,0,0,1/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'article draw leaked old pool' 1 'wrong A4 ownership' \
    python3 scripts/check-adaptive.py c11 incomplete.txt
rm _build/hosts/editor/generated.o
sed '/^Adaptive A2 step=10 /s/flags=1 /flags=5 /' adaptive.txt > incomplete.txt
expect_failure 'document refused tint published' 1 'unexpected A2 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A2 step=8 /s/actions=1 /actions=2 /' adaptive.txt > incomplete.txt
expect_failure 'document background triggered action' 1 'unexpected A2 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A2 step=14 /s/visible=18,/visible=17,18,/' adaptive.txt > incomplete.txt
expect_failure 'document exposed prefetched editor' 1 'unexpected A2 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A2 step=12 /s/native=0,43,0/native=0,44,0/' adaptive.txt > incomplete.txt
expect_failure 'document pure theme relayout' 1 'unexpected A2 host work' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A2 clean=/s/invalid=[0-9]*/invalid=0/' adaptive.txt > incomplete.txt
expect_failure 'document missing invalid event coverage' 1 'incomplete A2' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A2 step=5 /d' adaptive.txt > incomplete.txt
expect_failure 'document missing press' 1 'incomplete A2' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A1 step=3 /s/offset=0/offset=175/' adaptive.txt > incomplete.txt
expect_failure 'adaptive refused offset published' 1 'unexpected A1 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A1 step=5 /s/750,210/750,189/' adaptive.txt > incomplete.txt
expect_failure 'adaptive keyboard deducted twice' 1 'unexpected A1 frame' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A1 step=9 /d' adaptive.txt > incomplete.txt
expect_failure 'adaptive missing idle' 1 'missing or extra adaptive' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed '/^Adaptive A1 clean=/d' adaptive.txt > incomplete.txt
expect_failure 'adaptive missing close' 1 'missing or extra adaptive' \
    python3 scripts/check-adaptive.py moon incomplete.txt
sed 's/ commands=[0-9]* / commands=0 /' observed.txt > incomplete.txt
expect_failure 'missing command coverage' 1 'unknown or missing K2 coverage: Command' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^S1 root=2 retry=0 row=4 /d' observed.txt > incomplete.txt
expect_failure 'missing retry row' 1 'unknown or missing S1 rows' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^S2 root=2 row=2 /d' observed.txt > incomplete.txt
expect_failure 'missing interrupted retry' 1 'missing or duplicate S2' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^S3 root=1 row=4 /s/freed=0/freed=1/' observed.txt > incomplete.txt
expect_failure 'new pool premature release' 1 'unexpected S3' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^S4 root=1 row=5 /s/tag=7/tag=11/' observed.txt > incomplete.txt
expect_failure 'unconfirmed slot migration' 1 'unexpected S4' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^S5 root=2 row=6 /s/freed=2/freed=3/' observed.txt > incomplete.txt
expect_failure 'release during final draw' 1 'unexpected S5' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^FR02 root=2 row=3 abort=1 /s/accepted=[0-9]*/accepted=0/' observed.txt > incomplete.txt
expect_failure 'wrong attachment source mask' 1 'wrong or incomplete FR02' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^FR03 root=2 row=1 /d' observed.txt > incomplete.txt
expect_failure 'missing narrow caption' 1 'wrong or incomplete FR03' \
    python3 scripts/check-frame-coverage.py incomplete.txt
sed '/^E1 path=0 step=3 /s/shown=65,66,67/shown=66,65,67/' observed.txt > incomplete.txt
expect_failure 'editor premature reorder' 1 'unexpected E1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E1 path=1 step=2 /s/edit=2,2,2,0,2/edit=2,2,2,-1,-1/' observed.txt > incomplete.txt
expect_failure 'editor lost composition' 1 'unexpected E1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E1 path=0 step=6 /s/ stats=.*$//' observed.txt > incomplete.txt
expect_failure 'editor missing stats' 1 'unexpected E1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E1Close path=2 /s/commands=14/commands=6/' observed.txt > incomplete.txt
expect_failure 'editor missing command' 1 'unexpected E1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E1Close path=2 /d' observed.txt > incomplete.txt
expect_failure 'editor missing teardown' 1 'incomplete or extra E1' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E2 path=0 step=13 /s/keys=66,71/keys=71,66/' observed.txt > incomplete.txt
expect_failure 'editor mixed order' 1 'unexpected batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E2 path=0 step=14 /s/71:8:71:/71:8:38169:/' observed.txt > incomplete.txt
expect_failure 'editor partial duplicate update' 1 'unexpected batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E2 path=0 step=15 /s/,3,6,2,0,1,5,0,5,5$/,3,6,1,0,1,5,0,5,5/' observed.txt > incomplete.txt
expect_failure 'editor missing ReplaceAll' 1 'unexpected batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E2 path=0 step=18 /s/66:10:/66:2:/' observed.txt > incomplete.txt
expect_failure 'editor revived old instance' 1 'unexpected batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E4 path=1 step=5 /s/,3,1,1,1$/,2,0,1,1/' observed.txt > incomplete.txt
expect_failure 'editor pending row cleanup' 1 'unexpected batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E4Close path=3 /d' observed.txt > incomplete.txt
expect_failure 'editor missing pre-flush close' 1 'incomplete or extra batch records' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^KE2 path=8 step=6 /s/90:4:20320:/90:4:110,105:/' observed.txt > incomplete.txt
expect_failure 'editor stale branch value' 1 'unexpected KE2 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^KE2 path=9 step=8 /d' observed.txt > incomplete.txt
expect_failure 'editor missing mixed refresh' 1 'incomplete or extra KE2' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^KE3 path=24 step=5 /s/90:4:20320:/90:4:110,105:/' observed.txt > incomplete.txt
expect_failure 'editor stale branch after two refusals' 1 'unexpected KE3 records' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^KE3 path=13 step=4 /s/66:2:26032:/66:2:20320:/' observed.txt > incomplete.txt
expect_failure 'editor lost fresh repair value' 1 'unexpected KE3 records' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^KE3 path=30 step=7 /d' observed.txt > incomplete.txt
expect_failure 'editor missing pop repair' 1 'incomplete or extra KE3' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E3 path=0 step=4 /s/work=1,0,4,4,0,1/work=1,0,4,4,1,1/' observed.txt > incomplete.txt
expect_failure 'editor selection replaced text' 1 'unexpected E3 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E3 path=1 step=3 /s/,1$/,0/' observed.txt > incomplete.txt
expect_failure 'editor dropped deferred program write' 1 'unexpected E3 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E3 path=3 step=4 /s/edit=3/edit=2/' observed.txt > incomplete.txt
expect_failure 'editor stale revision after composition' 1 'unexpected E3 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^E3 path=4 step=7 /d' observed.txt > incomplete.txt
expect_failure 'editor missing stale host event' 1 'incomplete or extra E3 records' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W1 n=32 step=2 /s/2:2:96:97/2:2:97:97/' observed.txt > incomplete.txt
expect_failure 'window edge gap' 1 'unexpected W1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W1 n=1000 step=3 /s/1:1:0:96:640:-122\///' observed.txt > incomplete.txt
expect_failure 'window missing prefetch' 1 'unexpected W1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W1 n=10000 step=4 /s/ rows=/ rows=1:1:0:96:640:-965\//' observed.txt > incomplete.txt
expect_failure 'window extra editor' 1 'unexpected W1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W1 n=10000 step=6 /s/1:11:0/1:1:0/' observed.txt > incomplete.txt
expect_failure 'window stale incarnation' 1 'unexpected W1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W1 n=1000 step=5 /s/ stats=1,3,/ stats=1,4,/' observed.txt > incomplete.txt
expect_failure 'window stale callback accepted' 1 'unexpected W1 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W1 n=32 step=7 /s/W1 /W9 /' observed.txt > incomplete.txt
expect_failure 'window unknown frame' 1 'unknown window record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2 n=32 step=2 /s/offset=222 /offset=122 /' observed.txt > incomplete.txt
expect_failure 'window lost insertion anchor' 1 'unexpected W2 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2 n=10000 step=4 /s/work=0,0,/work=0,1,/' observed.txt > incomplete.txt
expect_failure 'window unrelated tail measure' 1 'unexpected W2 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2 n=1000 step=9 /s/:596:/:598:/' observed.txt > incomplete.txt
expect_failure 'window stale width' 1 'unexpected W2 record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2Width n=32 step=4 /s/content=598,/content=640,/' observed.txt > incomplete.txt
expect_failure 'window offscreen maximum ignored' 1 'unexpected W2Width record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2Width n=10000 step=7 /s/content=700,/content=598,/' observed.txt > incomplete.txt
expect_failure 'window lost tied maximum' 1 'unexpected W2Width record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2Width n=1000 step=1 /s/,[0-9]*,[0-9]*$/,10000,1001/' observed.txt > incomplete.txt
expect_failure 'window scanned widths on scroll' 1 'width lookup outside logarithmic bound' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2Pixel n=32 step=7 /s/220:1:1:/220:0:1:/' observed.txt > incomplete.txt
expect_failure 'window collapsed pixel height' 1 'unexpected W2Pixel record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2Pixel n=1000 step=10 /s@/999:[^ ]* work=@ work=@' observed.txt > incomplete.txt
expect_failure 'window missing subpixel tail' 1 'unexpected W2Pixel record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W2Pixel n=10000 step=6 /d' observed.txt > incomplete.txt
expect_failure 'window missing retry' 1 'missing or extra window records' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Commit n=32 step=3 /s/:2:2:2:0:2:1:110,105/:2:2:2:-1:-1:1:110,105/' observed.txt > incomplete.txt
expect_failure 'window lost offscreen composition' 1 'unexpected W3Commit record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Cancel n=1000 step=4 /s@rows=2:[^/]*/@rows=@' observed.txt > incomplete.txt
expect_failure 'window dropped focused control' 1 'unexpected W3Cancel record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Commit n=10000 step=10 /s/:4:1:1:-1:-1:0:20320/:4:0:0:-1:-1:0:20320/' observed.txt > incomplete.txt
expect_failure 'window lost restored selection' 1 'unexpected W3Commit record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Cancel n=10000 step=16 /s/:0:0:0:-1:-1:0:/:99:1:1:-1:-1:0:26087/' observed.txt > incomplete.txt
expect_failure 'window restored deleted input' 1 'unexpected W3Cancel record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Commit n=32 step=10 /s/2:18:0:/2:2:0:/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'C11 stale editor tag on reentry' 1 'unexpected W3Commit record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Refusal n=32 step=8 /s@rows=@rows=2:2:96:97:640:-869:4:1:1:-1:-1:0:20320/@' observed.txt > incomplete.txt
expect_failure 'window retained blurred editor after source refusal' 1 'unexpected W3Refusal record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Refusal n=10000 step=13 /s/:965:96:640:0:/:0:96:640:-965:/' observed.txt > incomplete.txt
expect_failure 'window stale position after refused scroll' 1 'unexpected W3Refusal record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W3Refusal n=1000 step=11 /s/2:11:96:97:640:96:4:1:1/2:2:96:97:640:96:99:0:0/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'C11 stale re-entry after source refusal' 1 'unexpected W3Refusal record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Batch n=32 step=3 /s/:30002/:20057/' observed.txt > incomplete.txt
expect_failure 'window duplicate leaked text' 1 'unexpected W4Batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Batch n=10000 step=5 /s/2:2:/2:9:/' observed.txt > incomplete.txt
expect_failure 'window replace lost identity' 1 'unexpected W4Batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Head n=32 step=2 /d' observed.txt > incomplete.txt
expect_failure 'window missing head frame' 1 'missing or extra window records' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Head n=32 step=3 /s/,1304,2,/,1304,3,/' observed.txt > incomplete.txt
expect_failure 'window advanced unconfirmed base' 1 'unexpected W4Head record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Head n=1000 step=4 /s/offset=122 /offset=340 /' observed.txt > incomplete.txt
expect_failure 'window stale anchor over newer scroll' 1 'unexpected W4Head record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Head n=10000 step=5 /s/work=0,/work=1,/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'C11 idle retry submitted twice' 1 'unexpected W4Head record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Batch n=1000 step=7 /s/:30002/:26087/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'C11 old generation write' 1 'unexpected W4Batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4Batch n=32 step=9 /s/stats=1,1,/stats=1,2,/' observed.txt > incomplete.txt
expect_failure 'window event after clear' 1 'unexpected W4Batch record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^W4BatchClose n=10000 /s/clean=1/clean=0/' observed.txt > incomplete.txt
expect_failure 'window pending teardown leak' 1 'missing W4Batch teardown' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^PixelEdge .*px=74 /s/keys=1,2,3,4$/keys=1,2,3,4,5/' observed.txt > incomplete.txt
expect_failure 'window bottom equals row top' 1 'wrong or missing physical edge rows' \
    python3 scripts/check-editor-coverage.py incomplete.txt
cp src/app/windowed.mbt original-sample.mbt
sed 's/48\.5/49.0/' original-sample.mbt > src/app/windowed.mbt
expect_failure 'standalone windowed root reaches wrong row' 2 'standalone windowed root.*failed:.*Row 10000' \
    moon test --target native ./src/app/windowed_test.mbt -v
mv original-sample.mbt src/app/windowed.mbt

cp src/app/editor_window.mbt original-window.mbt
sed 's/boundary(end) < bottom/self.edge(end) < self.offset + viewport/' original-window.mbt > src/app/editor_window.mbt
expect_failure 'raw window edge bypass' 1 'Unknown window edge use' python3 scripts/check-editor-writer.py
sed 's/self.index\[i\].width/self.index[i].supplied.0/' original-window.mbt > src/app/editor_window.mbt
expect_failure 'raw window width bypass' 1 'Unknown editor size use' python3 scripts/check-editor-writer.py
sed 's/supplied.1.max(pixel)/supplied.1/' original-window.mbt > src/app/editor_window.mbt
expect_failure 'raw window height bypass' 1 'Unknown editor size use' python3 scripts/check-editor-writer.py
sed 's/item.height - item.picture_height/item.height - self.picture.extra(key, self.scale)/' \
    original-window.mbt > src/app/editor_window.mbt
expect_failure 'article field recomputed picture height' 1 'Unknown editor size use' python3 scripts/check-editor-writer.py
sed 's/window.width = app.width/window.width = app.width; let current = window; current.offset = 0/' \
    original-window.mbt > src/app/editor_window.mbt
expect_failure 'article focus offset via alias' 1 'Unknown editor offset use' python3 scripts/check-editor-writer.py
sed 's/let focused = \[\]/let bypass = self.departing; bypass.clear(); let focused = []/' original-window.mbt > src/app/editor_window.mbt
expect_failure 'early release of pending window removals via alias' 1 'Unknown departing editor use' python3 scripts/check-editor-writer.py
mv original-window.mbt src/app/editor_window.mbt
sed '/^Publication scale=2 stage=2 source=128 input=1 /d' observed.txt > incomplete.txt
expect_failure 'missing publication callback' 1 'incomplete or extra publication records' \
    python3 scripts/check-editor-coverage.py incomplete.txt
sed '/^Publication scale=3 stage=2 source=128 input=1 /s/version=3/version=0/' ../hosts/editor/roundtrip.txt > incomplete.txt
expect_failure 'C11 lost departing snapshot' 1 'unexpected publication record' \
    python3 scripts/check-editor-coverage.py incomplete.txt
# Reintroduce both publication races independently, through the real replay.
cp src/app/editor.mbt original-editor-route.mbt
sed 's/let rescale = self.shown_scale != app.scale/let alias = self; alias.shown_scale = app.scale; let rescale = self.shown_scale != app.scale/' original-editor-route.mbt > src/app/editor.mbt
expect_failure 'density advanced before confirmation' 1 'Unknown editor density use' python3 scripts/check-editor-writer.py
sed 's/if rescale || self.shown.get/if self.shown.get/' original-editor-route.mbt > src/app/editor.mbt
expect_failure 'density switch missing physical boxes' 2 'editor density change republishes.*failed:' \
    moon test --target native ./src/app/editor_window_wbtest.mbt -v --filter 'editor density change*'
sed 's/|| rescale || window.reported/|| window.reported/' original-editor-route.mbt > src/app/editor.mbt
expect_failure 'density switch stale physical offset' 2 'editor density change republishes.*failed:' \
    moon test --target native ./src/app/editor_window_wbtest.mbt -v --filter 'editor density change*'
sed 's/self.events.is_empty() && app.copied == 0/app.copied == 0/' original-editor-route.mbt > src/app/editor.mbt
expect_failure 'lost input on acknowledged removal' 2 'window callbacks across publication.*failed:' \
    moon test --target native ./src/app/editor_retry_wbtest.mbt -v --filter 'window callbacks across publication*'
mv original-editor-route.mbt src/app/editor.mbt
cp src/app/editor_memory.mbt original-editor-offset.mbt
sed 's/self.last_scroll <= sequence/self.app.sequence == sequence/' original-editor-offset.mbt > src/app/editor_memory.mbt
expect_failure 'text input suppresses anchor correction' 2 'window callbacks across publication.*failed:' \
    moon test --target native ./src/app/editor_retry_wbtest.mbt -v --filter 'window callbacks across publication*'
mv original-editor-offset.mbt src/app/editor_memory.mbt
if [[ ${BASIS_ANDROID:-} == required ]]; then
    android=../hosts/editor/android.txt
    sed '/^BasisWindow scale=2 W1 n=32 step=0 /s/,[0-9]*$/,0/' "$android" > incomplete.txt
    expect_failure 'Android missing layout traversal' 1 'unexpected Android work' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^BasisWindow scale=2 W2 n=32 step=9 /s/,[0-9]*,\([0-9]*,[0-9]*\)$/,0,\1/' "$android" > incomplete.txt
    expect_failure 'Android missing requestLayout' 1 'unexpected Android work' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^BasisWindow scale=3 W1 n=32 step=1 /s/ android=\([0-9]*\),[0-9]*,/ android=\1,999,/' "$android" > incomplete.txt
    expect_failure 'Android unrelated measurement' 1 'unexpected Android work' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^BasisWindow scale=2 W2Pixel n=32 step=5 /s/220:97:1:/220:97:0:/' "$android" > incomplete.txt
    expect_failure 'Android collapsed pixel width' 1 'unexpected W2Pixel record' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^BasisWindow scale=2 W3Commit n=1000 step=10 /s/2:18:0:/2:2:0:/' "$android" > incomplete.txt
    expect_failure 'Android stale incarnation' 1 'unexpected W3Commit record' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^BasisWindow scale=2 W4Head n=32 step=4 /s/offset=122 /offset=340 /' "$android" > incomplete.txt
    expect_failure 'Android stale anchor after rejection' 1 'unexpected W4Head record' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^Publication scale=2 stage=2 source=101 input=1 /s/offset=170/offset=120/' "$android" > incomplete.txt
    expect_failure 'Android suppressed anchor during edit' 1 'unexpected publication record' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^BasisWindow scale=3 W4BatchClose n=10000 /d' "$android" > incomplete.txt
    expect_failure 'Android missing exit' 1 'missing or extra window records' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
    sed '/^BasisWindow coast /d' "$android" > incomplete.txt
    expect_failure 'Android missing fling' 1 'missing or invalid Android deceleration' \
        python3 scripts/check-editor-coverage.py --android incomplete.txt
fi
if [[ $(uname -s) == Darwin ]]; then
    # Qualify both the controlled density and the simulator's native scale.
    ios=../hosts/editor/ios.txt
    sed '/^Publication scale=2 stage=2 source=101 input=1 /s/offset=170/offset=120/' "$ios" > incomplete.txt
    expect_failure 'UIKit ignored correction during edit' 1 'unexpected publication record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=2 .*W1 n=32 step=2 /s/2:2:96:97/2:2:97:97/' "$ios" > incomplete.txt
    expect_failure 'UIKit wrong edge' 1 'unexpected W1 record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=0 .*W1 n=10000 step=6 /s/1:11:0/1:1:0/' "$ios" > incomplete.txt
    expect_failure 'UIKit stale incarnation' 1 'unexpected W1 record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=0 .*W1 n=1000 step=3 /d' "$ios" > incomplete.txt
    expect_failure 'UIKit missing frame' 1 'missing or extra window records' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=2 .*W1 n=32 step=7 /s/W1 /W9 /' "$ios" > incomplete.txt
    expect_failure 'UIKit unknown frame' 1 'unknown UIKit frame' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=2 .*W2 n=32 step=5 /s/offset=343 /offset=246 /' "$ios" > incomplete.txt
    expect_failure 'UIKit lost move anchor' 1 'unexpected W2 record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=0 .*W4Batch n=32 step=3 /s/:30002/:20057/' "$ios" > incomplete.txt
    expect_failure 'UIKit changed refused row' 1 'unexpected W4Batch record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=2 .*W2Width n=10000 step=4 /s/content=598,/content=640,/' "$ios" > incomplete.txt
    expect_failure 'UIKit stale content width' 1 'unexpected W2Width record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=2 .*W2Pixel n=32 step=5 /s/220:97:1:/220:97:0:/' "$ios" > incomplete.txt
    expect_failure 'UIKit collapsed pixel width' 1 'unexpected W2Pixel record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=0 .*W3Cancel n=32 step=6 /s/:3:0:0:-1:-1:1:/:3:2:2:0:2:1:110,105/' "$ios" > incomplete.txt
    expect_failure 'UIKit cancellation retained preedit' 1 'unexpected W3Cancel record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=2 .*W3Commit n=1000 step=4 /s/:2:2:2:0:2:1:110,105/:2:2:2:0:2:0:110,105/' "$ios" > incomplete.txt
    expect_failure 'UIKit focus lost on move' 1 'unexpected W3Commit record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=0 .*W3Refusal n=10000 step=18 /s@rows=2:[^/]*/@rows=@' "$ios" > incomplete.txt
    expect_failure 'UIKit focus dropped on rejected source retry' 1 'unexpected W3Refusal record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=0 .*W4Head n=1000 step=4 /s/:2:1:1:-1:-1:1:26032/:1:0:0:-1:-1:0:/' "$ios" > incomplete.txt
    expect_failure 'UIKit dropped input after rejected insertion' 1 'unexpected W4Head record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed '/^BasisWindow mode=2 .*W4Batch n=32 step=6 /s/offset=122 /offset=0 /' "$ios" > incomplete.txt
    expect_failure 'UIKit lost restored offset' 1 'unexpected W4Batch record' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
    sed 's/testArticleFocus/testMissingFocus/g' "$ios" > incomplete.txt
    expect_failure 'article focus missing XCTest' 1 'missing XCTest' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed 's/testArticleRaces/testMissingRaces/g' "$ios" > incomplete.txt
    expect_failure 'image race missing XCTest' 1 'missing XCTest' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A6 step=54 /s/calls=1/calls=2/' "$ios" > incomplete.txt
    expect_failure 'image race duplicate retry' 1 'wrong A6 frame' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A6 step=69 /s/delivery=0,0/delivery=0,1/' "$ios" > incomplete.txt
    expect_failure 'image race held after unmount' 1 'wrong A6 frame' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A6 step=70 /s/native=[0-9,]*/native=0,999,0/' "$ios" > incomplete.txt
    expect_failure 'image race extra idle layout' 1 'wrong A6 native work' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed 's/testArticleRejectedRemoval/testMissingRemoval/g' "$ios" > incomplete.txt
    expect_failure 'image removal missing XCTest' 1 'missing XCTest' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed 's/testArticleSourceRecovery/testMissingRecovery/g' "$ios" > incomplete.txt
    expect_failure 'picture missing ios source recovery' 1 'missing XCTest' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A5 clean=/s/worker=4/worker=0/' "$ios" > incomplete.txt
    expect_failure 'picture decode on UI thread' 1 'wrong A5 exit' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A5 step=12 /s/,88,0,0 /,88,0,1 /' "$ios" > incomplete.txt
    expect_failure 'picture stale accessibility' 1 'wrong A5 frame' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A5 step=14 /s/native=[0-9,]*/native=0,9999,0/' "$ios" > incomplete.txt
    expect_failure 'picture extra idle layout' 1 'wrong A5 native work' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A4 step=4 /s/paint=2,4/paint=2,3/' "$ios" > incomplete.txt
    expect_failure 'article draw did not render accepted scale' 1 'wrong A4 paint' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A4 step=9 /s/pool=2,2,1,1,1,0/pool=2,2,0,2,0,0/' "$ios" > incomplete.txt
    expect_failure 'article draw premature release on unmount' 1 'wrong A4 ownership' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^Adaptive A4 step=2 /s/,[0-9]*$/,1000/' "$ios" > incomplete.txt
    expect_failure 'article draw editor relayout on tint' 1 'wrong A4 native work' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^A3 fonts /s/actual=.*/actual=Latin,Latin,Emoji/' "$ios" > incomplete.txt
    expect_failure 'article lost glyph fallback' 1 'wrong A3 fallback' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^A3 fonts /s/base=20[.]000/base=16.000/' "$ios" > incomplete.txt
    expect_failure 'article stale style size' 1 'wrong A3 style' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^A3 system /d' "$ios" > incomplete.txt
    expect_failure 'article missing system font callback' 1 'missing A3 native metrics' \
        python3 scripts/check-adaptive.py ios incomplete.txt
    sed '/^BasisWindow coast /d' "$ios" > incomplete.txt
    expect_failure 'UIKit missing deceleration' 1 'missing or invalid UIKit deceleration' \
        python3 scripts/check-editor-coverage.py --ios incomplete.txt
fi
cp src/app/editor.mbt original.mbt
sed 's/self.value.set(next)/let second = self.value; second.set(next); self.value.set(next)/' \
    original.mbt > src/app/editor.mbt
expect_failure 'editor extra writer via alias' 1 'Unknown editor writer or atom escape' \
    python3 scripts/check-editor-writer.py
mv original.mbt src/app/editor.mbt
cp platforms/shared/editor.h original.h
sed 's/EDITOR_NAVIGATION }/EDITOR_NAVIGATION, EDITOR_UNKNOWN }/' original.h > platforms/shared/editor.h
expect_failure 'editor unknown wire command' 1 'mismatched editor types' \
    python3 scripts/check-editor-coverage.py observed.txt
mv original.h platforms/shared/editor.h

cp platforms/shared/basis.h original.h
sed 's/BASIS_STRUCTURE }/BASIS_STRUCTURE, BASIS_UNKNOWN }/' original.h > platforms/shared/basis.h
expect_failure 'unmatched wire command' 1 'unknown or mismatched protocol' \
    python3 scripts/check-frame-coverage.py observed.txt
sed 's/BASIS_BUTTON = 3 }/BASIS_BUTTON = 3, BASIS_NEW_CONTROL }/' original.h > platforms/shared/basis.h
expect_failure 'unvisited control' 1 'unknown or missing K2 coverage: Slot' \
    python3 scripts/check-frame-coverage.py observed.txt
mv original.h platforms/shared/basis.h

cp platforms/shared/roundtrip.c original.c
sed 's/int main(void) {/extern void missing_link(void); int main(void) { missing_link();/' \
    original.c > platforms/shared/roundtrip.c
expect_failure 'broken C11 link' any 'undefined (symbol|reference).*missing_link|_missing_link.*referenced from' bash scripts/ci.sh
mv original.c platforms/shared/roundtrip.c

cp scripts/build-button-root.sh original.sh
sed '/for file in /i\
    rm "$artifact.a"
' original.sh > scripts/build-button-root.sh
expect_failure 'missing archive' 1 'Missing release artifact: .*button_native.a' bash scripts/ci.sh
mv original.sh scripts/build-button-root.sh

cp scripts/test-moon.sh original.sh
sed '/^moon test .*--outline/i\
set -- "$@" --filter "no-such-test-fault"
' original.sh > scripts/test-moon.sh
expect_failure 'zero MoonBit tests' 1 'empty or unrecognized MoonBit suite' bash scripts/ci.sh
mv original.sh scripts/test-moon.sh

sed 's/native int open/native double open/' platforms/android/app/src/main/java/lab/fluxion/basis/Native.java > wrong.java
mv platforms/android/app/src/main/java/lab/fluxion/basis/Native.java original.java
mv wrong.java platforms/android/app/src/main/java/lab/fluxion/basis/Native.java
expect_failure 'JNI return mismatch' any "conflicting types for .*Native_open" bash scripts/ci.sh
# The isolated checkout omits the outer _build. Exercise the same fault
# with both Java dependency paths and the mandatory Android entry point.
expect_failure 'JNI return mismatch without Java dependencies' any "conflicting types for .*Native_open" \
    env BASIS_ANDROID= BASIS_JAVA_DEPS= bash scripts/test-native-hosts.sh
if [[ -s $java_deps/api35.jar ]]; then
    expect_failure 'JNI return mismatch with Java dependencies' any "conflicting types for .*Native_open" \
        env BASIS_ANDROID= BASIS_JAVA_DEPS="$java_deps" bash scripts/test-native-hosts.sh
fi
expect_failure 'JNI return mismatch on required Android entry' any "conflicting types for .*Native_open" \
    env BASIS_ANDROID=required bash scripts/test-native-hosts.sh
mv original.java platforms/android/app/src/main/java/lab/fluxion/basis/Native.java

mkdir reports
echo '<testsuite tests="0"/>' > reports/TEST-empty.xml
for suite in test androidTest editorTest articleTest canvasTest; do
    expect_failure "zero Android $suite" 1 'missing, duplicate or unknown' \
        python3 scripts/check-android-results.py "$suite" reports
done
expect_failure 'missing Android SDK' 1 'Missing Android tool' \
    env ANDROID_HOME="$PWD/absent" bash scripts/build-android.sh counter test
if [[ $(uname -s) == Darwin ]]; then
    mv platforms/ios/CounterTests.m original.m
    sed 's/- (void)test/- (void)removed/' original.m > platforms/ios/CounterTests.m
    expect_failure 'zero XCTest cases' any 'XCTest passed 0 of 0|No test cases|No tests' bash scripts/ci.sh
fi
