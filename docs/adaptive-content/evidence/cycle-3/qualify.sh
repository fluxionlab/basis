#!/usr/bin/env bash
# Supplemental macOS compilation and ownership challenges. Run at the repository root.
set -euo pipefail
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
d="$BASIS_JAVA_DEPS"
out=$(mktemp -d "$PWD/_build/owners-variants.XXXXXX")
trap 'rm -rf "$out"' EXIT
export TMPDIR="$out"
jdk="$d/jdk/Contents/Home"
"$jdk/bin/javac" -version
cp="$d/api35.jar:$d/core-1.6.1.jar:$d/annotation.jar:$d/junit.jar:$d/hamcrest.jar:$d/junit-1.2.1.jar:$d/runner-1.6.2.jar"
python3 scripts/journey.py "$out/Journey.java" > "$out/journey.h"
for root in 1 2; do
    echo "package lab.fluxion.basis; final class BuildConfig { static final int ROOT=$root; }" > "$out/BuildConfig.java"
    "$jdk/bin/javac" -Werror -Xlint:deprecation -cp "$cp" -d "$out/classes-$root" \
        "$out/Journey.java" "$out/BuildConfig.java" platforms/android/app/src/{main,androidTest}/java/lab/fluxion/basis/*.java
    echo "ROOT=$root main + androidTest compiled"
done
mkdir -p "$out/scripts" "$out/platforms/android/app/src"
cp scripts/{check-android-owners.sh,AndroidOwners.java} "$out/scripts"
cp -R platforms/android/app/src/main "$out/platforms/android/app/src/"
cd "$out"
main=platforms/android/app/src/main/java/lab/fluxion/basis
toolbar=$main/DocumentToolbar.java
activity=$main/CounterActivity.java
cp "$toolbar" original
cp "$activity" screen
reject() {
    local rc=0
    bash scripts/check-android-owners.sh > output 2>&1 || rc=$?
    [[ $rc == 1 ]] && grep -E "Android ownership violation: $1" output || { cat output; exit 1; }
    cp original "$toolbar"
    cp screen "$activity"
}
sed -e 's/Title(Context context)/Object sibling; Title(Context context)/' \
    -e 's/preview = new Preview(context);/& title.sibling = preview;/' original > "$toolbar"
reject '.*Title.sibling java.lang.Object'
sed -e 's/Input(Host host) {/Object alias; Input(Host host) { alias = host;/' original > "$toolbar"
reject '.*Input.alias java.lang.Object'
sed 's/preview.setOnTouchListener(input)/preview.setOnTouchListener((v,m) -> input.onTouch(v,m))/' original > "$toolbar"
reject '.*captures .*DocumentToolbar;'
sed 's/preview.setOnClickListener(null)/title.setOnClickListener(null)/' original > "$toolbar"
reject 'DocumentToolbar.setOnClickListener null'
sed 's/current.screen == view/screen == view/' screen > "$activity"
reject '.*observeInsets captures .*Host;'
sed 's/indicator = new View(context);/& indicator.setOnClickListener(input);/' original > "$toolbar"
reject 'DocumentToolbar.setOnClickListener input'
bash scripts/check-android-owners.sh | tail -1
