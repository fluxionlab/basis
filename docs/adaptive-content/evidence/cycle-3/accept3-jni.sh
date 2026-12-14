#!/usr/bin/env bash
# Run from an adfb78d checkout, BASIS_JAVA_DEPS set to local JDK 17 + API 35.
# Isolate the existing JNI fault without running the other negative fixtures.
set -euo pipefail
: "${BASIS_JAVA_DEPS:?Use absolute path of android-source-check}"
mkdir -p _build
out=$(mktemp -d "$PWD/_build/accept3-abi.XXXXXX")
trap 'rm -rf "$out"' EXIT
for version in e7e3d0a 27556e6 adfb78d; do
  mkdir "$out/$version"
  git archive "$version" scripts src platforms moon.mod moon.work README.mbt.md | tar -x -C "$out/$version"
  (
    cd "$out/$version"
    file=platforms/android/app/src/main/java/lab/fluxion/basis/Native.java
    sed 's/native int open/native double open/' "$file" > wrong.java
    mv wrong.java "$file"
    grep 'native double open' "$file"
    for mode in inherited unset; do
      rc=0
      (if [[ $mode == unset ]]; then unset BASIS_JAVA_DEPS; fi
       bash scripts/test-native-hosts.sh) > log 2>&1 || rc=$?
      echo "$version $mode exit=$rc"
      [[ $rc != 0 ]]
      cat log
      if [[ "$version:$mode" == adfb78d:inherited ]]; then
        grep -q 'possible lossy conversion from double to int' log
        ! grep -q 'conflicting types for .*Native_open' log
      else
        grep -q 'conflicting types for .*Native_open' log
      fi
    done
  )
done
