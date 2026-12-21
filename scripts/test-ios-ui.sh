#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

if [[ $(uname -s) != Darwin ]]; then
  echo "scripts/test-ios-ui.sh requires macOS (Darwin)" >&2
  exit 1
fi

out="$PWD/_build/hosts/ui_native/ios"
mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"

custom_root=0
generated=""
expect_button="${BASIS_CUSTOM_EXPECT_BUTTON:-}"
expect_label="${BASIS_CUSTOM_EXPECT_LABEL:-}"
expect_before="${BASIS_CUSTOM_EXPECT_BEFORE:-}"
expect_after="${BASIS_CUSTOM_EXPECT_AFTER:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --custom-root)
      [[ $# -ge 2 ]] || { echo "Missing path after --custom-root" >&2; exit 2; }
      custom_root=1
      generated="$2"
      shift 2
      ;;
    --expect-button)
      [[ $# -ge 2 ]] || { echo "Missing value after --expect-button" >&2; exit 2; }
      expect_button="$2"
      shift 2
      ;;
    --expect-label)
      [[ $# -ge 2 ]] || { echo "Missing value after --expect-label" >&2; exit 2; }
      expect_label="$2"
      shift 2
      ;;
    --expect-before)
      [[ $# -ge 2 ]] || { echo "Missing value after --expect-before" >&2; exit 2; }
      expect_before="$2"
      shift 2
      ;;
    --expect-after)
      [[ $# -ge 2 ]] || { echo "Missing value after --expect-after" >&2; exit 2; }
      expect_after="$2"
      shift 2
      ;;
    -*)
      echo "Usage: $0 [path/to/ui_native.c] | --custom-root <path/to/ui_native.c> [--expect-button <a11y>] [--expect-label <a11y>] [--expect-before <utf8>] [--expect-after <utf8>]" >&2
      exit 2
      ;;
    *)
      if [[ -n "$generated" ]]; then
        echo "Unexpected extra argument: $1" >&2
        exit 2
      fi
      generated="$1"
      shift
      ;;
  esac
done

if [[ -z "$generated" ]]; then
  echo "==> [ios_ui] Building src/ui_native release artifact..."
  moon build --target native --release --deny-warn ./src/ui_native
  generated="$PWD/_build/native/release/build/fluxionlab/basis/ui_native/ui_native.c"
fi

[[ -s "$generated" ]] || { echo "Missing generated MoonBit C: $generated" >&2; exit 1; }

runtime="$HOME/.moon/lib/runtime"
project=(
  -project platforms/ios_ui/BasisUI.xcodeproj
  -scheme BasisUI
  -configuration Release
  -derivedDataPath "$out/DerivedData"
)

device=$(xcrun simctl list -j devices available | bash "$PWD/scripts/basis-tool.sh" select-sim)

echo "==> [ios_ui] Using iOS Simulator $device"
xcrun simctl bootstatus "$device" -b

passed_count=0

for sdk in iphoneos iphonesimulator; do
  target="arm64-apple-ios16.0"
  if [[ "$sdk" == iphonesimulator ]]; then
    target="$(uname -m)-apple-ios16.0-simulator"
  fi
  dir="$out/$sdk"
  mkdir -p "$dir"
  sdkpath=$(xcrun --sdk "$sdk" --show-sdk-path)
  echo "==> [ios_ui] Compiling libbasis_ui.a for $target ($sdk)..."

  ios_flags=(
    -O2 -target "$target" -isysroot "$sdkpath"
    -I"$HOME/.moon/include" -Isrc/ui_native -Iplatforms/shared
    -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules
  )
  clang "${ios_flags[@]}" -Wno-unused-value -c "$generated" -o "$dir/ui_native.o"

  for unit in runtime backtrace utf env; do
    unit_flags=("${ios_flags[@]}")
    if [[ "$unit" == env && ! -e "$sdkpath/usr/include/sys/random.h" ]]; then
      unit_flags+=(-Iplatforms/ios/compat)
    fi
    clang "${unit_flags[@]}" -c "$runtime/$unit.c" -o "$dir/$unit.o"
  done

  for src in src/ui_native/stub.c platforms/shared/basis_text_pool.c platforms/shared/basis_ui_wire.c platforms/shared/basis_ui_canvas.c; do
    clang "${ios_flags[@]}" -std=c11 -Wall -Wextra -Werror -Wswitch-enum \
      -c "$src" -o "$dir/$(basename "$src" .c).o"
  done

  xcrun libtool -static -o "$dir/libbasis_ui.a" \
    "$dir"/{ui_native,runtime,backtrace,utf,env,stub,basis_text_pool,basis_ui_wire,basis_ui_canvas}.o

  if [[ "$sdk" == iphoneos ]]; then
    echo "==> [ios_ui] Building BasisUI.app for iphoneos..."
    xcodebuild "${project[@]}" -quiet -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
  else
    only_testing="BasisUIHostTests"
    if [[ $custom_root -eq 1 ]]; then
      only_testing="BasisUIHostTests/BasisUICustomRootTests"
      echo "==> [ios_ui] Running BasisUICustomRootTests on iOS Simulator..."
    else
      echo "==> [ios_ui] Running BasisUIHostTests on iOS Simulator..."
    fi
    result="$(mktemp -d "$out/run.XXXXXX")/tests.xcresult"
    status=0
    runner_env=()
    if [[ -n "$expect_button" ]]; then
      runner_env+=("TEST_RUNNER_BASIS_CUSTOM_EXPECT_BUTTON=$expect_button")
    fi
    if [[ -n "$expect_label" ]]; then
      runner_env+=("TEST_RUNNER_BASIS_CUSTOM_EXPECT_LABEL=$expect_label")
    fi
    if [[ -n "$expect_before" ]]; then
      runner_env+=("TEST_RUNNER_BASIS_CUSTOM_EXPECT_BEFORE=$expect_before")
    fi
    if [[ -n "$expect_after" ]]; then
      runner_env+=("TEST_RUNNER_BASIS_CUSTOM_EXPECT_AFTER=$expect_after")
    fi
    if [[ ${#runner_env[@]} -gt 0 ]]; then
      env "${runner_env[@]}" xcodebuild "${project[@]}" -quiet \
        -destination "platform=iOS Simulator,id=$device" \
        ONLY_ACTIVE_ARCH=YES \
        -parallel-testing-enabled NO \
        -test-timeouts-enabled YES \
        -default-test-execution-time-allowance 180 \
        "-only-testing:${only_testing}" \
        -resultBundlePath "$result" test || status=$?
    else
      xcodebuild "${project[@]}" -quiet \
        -destination "platform=iOS Simulator,id=$device" \
        ONLY_ACTIVE_ARCH=YES \
        -parallel-testing-enabled NO \
        -test-timeouts-enabled YES \
        -default-test-execution-time-allowance 180 \
        "-only-testing:${only_testing}" \
        -resultBundlePath "$result" test || status=$?
    fi
    if [[ $status -ne 0 ]]; then
      if [[ -d "$result" ]]; then
        xcrun xcresulttool get test-results summary --path "$result" >&2 || true
      fi
      exit "$status"
    fi

    passed_count=$(xcrun xcresulttool get test-results summary --path "$result" | bash "$PWD/scripts/basis-tool.sh" check-xcresult-summary)

    bundle="$out/DerivedData/Build/Products/Release-$sdk/BasisUI.app/PlugIns/BasisUIHostTests.xctest/BasisUIHostTests"
    nm -j "$bundle" > "$out/tmp/xctest_symbols.txt"
    xcrun xcresulttool get test-results tests --path "$result" | bash "$PWD/scripts/basis-tool.sh" check-xcresult-tests "$custom_root" "$out/tmp/xctest_symbols.txt"

    if [[ $custom_root -eq 1 ]]; then
      echo "==> [ios_ui] Extracting BasisUICustomRootTests summary..."
      require_label_match=0
      if [[ -n "$expect_label" && -n "$expect_after" ]]; then
        require_label_match=1
      fi
      xcrun xcresulttool get log --type action --path "$result" | bash "$PWD/scripts/basis-tool.sh" extract-xcresult-custom-root "$require_label_match"
    else
      echo "==> [ios_ui] Extracting iOS UIView-readback Q-01 (15-step), Q-02 (18-step) & Q-03 (19-step) golden JSONs and 200-round endurance summary..."
      xcrun xcresulttool get log --type action --path "$result" | bash "$PWD/scripts/basis-tool.sh" extract-xcresult-goldens "$out/ios_golden.json" "$out/ios_list_editor_golden.json" "$out/ios_nav_canvas_golden.json"

      python3 scripts/check-ui-golden.py "$out/ios_golden.json" | tee "$out/ios_golden_check.txt"
      python3 scripts/check-ui-list-editor-golden.py "$out/ios_list_editor_golden.json" | tee "$out/ios_list_editor_golden_check.txt"
      python3 scripts/check-ui-nav-canvas-golden.py "$out/ios_nav_canvas_golden.json" | tee "$out/ios_nav_canvas_golden_check.txt"
    fi
  fi

  product="$out/DerivedData/Build/Products/Release-$sdk/BasisUI.app/BasisUI"
  test -s "$product"
  test -s "$out/DerivedData/Build/Products/Release-$sdk/BasisUI.app/Article.png"
  nm -g "$product" | awk '$2=="T" && $3=="_moonbit_init" { n++ } END { exit n!=1 }'
  file "$product"
  xcrun vtool -show-build "$product"
done

if [[ $custom_root -eq 1 ]]; then
  echo "iOS UI custom root verification passed: sdks=2 moonbit_init=1 tests=${passed_count} failed=0 unknown=0"
else
  echo "iOS UI host verification passed: sdks=2 moonbit_init=1 tests=${passed_count} golden_reconciled=3 failed=0 unknown=0"
fi
