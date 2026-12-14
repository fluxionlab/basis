#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
here="$PWD"
export TMPDIR="$here" PATH="$HOME/.moon/bin:$PATH"
out="$here/_build/native/release/build/review/probes"
echo '--- iOS cross-link, no simulator launch ---'
rt="$HOME/.moon/lib/runtime"
for sdk in iphonesimulator iphoneos; do
  target=arm64-apple-ios16.0
  if [[ "$sdk" == iphonesimulator ]]; then target="$target-simulator"; fi
  sdkpath="$(xcrun --no-cache --sdk "$sdk" --show-sdk-path)"
  echo "$target with $sdkpath"
  dest="$here/_build/$sdk"
  mkdir -p "$dest"
  ios=(-O2 -target "$target" -isysroot "$sdkpath" -I "$HOME/.moon/include" -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules -ffunction-sections -fdata-sections)
  clang "${ios[@]}" -std=c11 -Wall -Wextra -Werror -c witness.c -o "$dest/host.o"
  clang "${ios[@]}" -Wno-unused-value -c "$out/app_native/app_native.c" -o "$dest/app.o"
  clang "${ios[@]}" -c "$rt/runtime.c" -o "$dest/runtime.o"
  core=("$dest/host.o" "$dest/app.o" "$dest/runtime.o")
  if clang "${ios[@]}" -Wl,-dead_strip "${core[@]}" -o "$dest/minimal" 2>"$dest/minimal.log"; then
    echo 'Generated C and runtime.c linked directly on this toolchain.'
  else
    grep 'moonbit_runtime_init' "$dest/minimal.log"
  fi
  if ! clang "${ios[@]}" -c "$rt/env.c" -o "$dest/env.o" 2>"$dest/env.log"; then
    grep 'sys/random.h' "$dest/env.log"
    clang "${ios[@]}" -I ../abi/include -c "$rt/env.c" -o "$dest/env.o"
  fi
  for unit in backtrace utf; do
    clang "${ios[@]}" -c "$rt/$unit.c" -o "$dest/$unit.o"
  done
  clang "${ios[@]}" -Wl,-dead_strip "${core[@]}" "$dest/env.o" "$dest/utf.o" "$dest/backtrace.o" -o "$dest/host"
  file "$dest/host"
  otool -l "$dest/host" | grep -A5 LC_BUILD_VERSION
done

