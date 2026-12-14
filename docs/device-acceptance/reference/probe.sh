#!/usr/bin/env bash
# Read-only eligibility probes. Output classifications only, never device records.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
git rev-parse HEAD
git status --short --branch --untracked-files=no
moon version --all
node --version
clang --version | head -1
xcodebuild -version
for dep in delta layout locus; do
    git -C ".deps/$dep" rev-parse HEAD
    test -z "$(git -C ".deps/$dep" status --porcelain)"
done
echo "remote tracking branches containing HEAD: $(git branch -r --contains HEAD | wc -l)"
xcrun xcdevice list 2>/dev/null | python3 -c '
from collections import Counter
import json,sys
print("iOS destinations by platform, simulator, available", Counter(
    (r["platform"],r["simulator"],r["available"])
    for r in json.load(sys.stdin) if "iphone" in r["platform"]))'
for tool in adb gradle sdkmanager; do
    if command -v "$tool" >/dev/null; then echo "$tool present"; else echo "$tool absent"; fi
done
if [[ -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}" ]]; then
    echo "SDK candidate present"
else
    echo "no local SDK"
fi
"${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home/bin/javac" -version
