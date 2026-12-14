#!/usr/bin/env bash
# macOS offline examples. Run from repository root with the same API/JDK classpath as CI.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
mkdir -p _build
temp=$(mktemp -d "$PWD/_build/callers.XXXXXX")
trap 'rm -rf "$temp"' EXIT
export TMPDIR="$temp"
python3 -B - "$(dirname "$0")" "$temp" <<'PY'
from pathlib import Path
import sys
sys.path.insert(0, sys.argv[1])
from markdown_tree import parse
for i, block in enumerate(parse(Path('docs/credential-entry/run.md')).iter('code_block')):
    ext = {'objc': '.m', 'java': '.java'}.get(block.get('info'))
    if ext:
        Path(sys.argv[2], f'example-{i}{ext}').write_text(block.text)
PY
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
clang -target "$(uname -m)-apple-ios16.0-simulator" -isysroot "$sdk" -fobjc-arc -fblocks -fsyntax-only \
    -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/ios -Iplatforms/shared "$temp"/*.m
echo 'Objective-C samples compiled against Counter.h and simulator SDK'
libs=$(bash scripts/credential-classpath.sh)
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT=3; }' > "$temp/BuildConfig.java"
find platforms/android/app/src/main/java -name '*.java' > "$temp/main"
javac -Werror -Xlint:deprecation -cp "$deps/api35.jar:$libs" -d "$temp/classes" "$temp"/*.java @"$temp/main"
echo 'Java samples compiled with Android host and API 35'
