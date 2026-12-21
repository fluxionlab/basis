#!/usr/bin/env bash
# Build a standalone Phase 2 BasisUI iOS Simulator .app bundle (without attaching
# BasisUIHostTests.xctest) with optional custom MoonBit root, external --assets-dir,
# custom Bundle ID / display name, and optional Simulator --smoke-test verification.
set -euo pipefail

caller_pwd="$PWD"
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

custom_root=""
assets_dir=""
bundle_id="lab.fluxion.basis.ui.host"
app_name="BasisUI"
out="$PWD/_build/hosts/ui_ios_standalone"
smoke_test=0
expect_assets=()

usage() {
  cat >&2 <<'EOF'
Usage: scripts/build-ios-ui.sh [options]
  --custom-root <c-file>   Path to generated MoonBit C file (default: build src/ui_native)
  --assets-dir <dir>       Directory of static assets packaged into <App>.app/assets/
  --bundle-id <id>         CFBundleIdentifier (default: lab.fluxion.basis.ui.host)
  --app-name <name>        CFBundleDisplayName / .app name (default: BasisUI)
  --expect-asset <uri>     Expected asset:// URI (verified in bundle and during --smoke-test; repeatable)
  --out <dir>              Output directory (default: _build/hosts/ui_ios_standalone)
  --smoke-test             Install and launch standalone .app on iOS Simulator, verify mount/assets/zero-crash
EOF
  exit 2
}

resolve_path() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s/%s\n' "$caller_pwd" "$1" ;;
  esac
}

validate_asset_uri() {
  local uri="$1"
  case "$uri" in
    asset://*) ;;
    *)
      echo "--expect-asset must start with asset://, got: '$uri'" >&2
      exit 1
      ;;
  esac
  local rel="${uri#asset://}"
  if [[ -z "$rel" || "$rel" == /* || "$rel" == */ || "$rel" == *\\* || "$rel" == *//* ]]; then
    echo "Invalid asset:// relative path: '$uri'" >&2
    exit 1
  fi
  local IFS='/'
  local parts=()
  read -r -a parts <<< "$rel"
  local part
  for part in "${parts[@]}"; do
    if [[ -z "$part" || "$part" == "." || "$part" == ".." ]]; then
      echo "Unsafe asset:// relative path: '$uri'" >&2
      exit 1
    fi
  done
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --custom-root)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      [[ -z "$custom_root" ]] || usage
      custom_root="$(resolve_path "$2")"
      shift 2
      ;;
    --assets-dir)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      [[ -z "$assets_dir" ]] || usage
      assets_dir="$(resolve_path "$2")"
      shift 2
      ;;
    --bundle-id)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      bundle_id="$2"
      shift 2
      ;;
    --app-name)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      app_name="$2"
      shift 2
      ;;
    --expect-asset)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      validate_asset_uri "$2"
      expect_assets+=("$2")
      shift 2
      ;;
    --out)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      out="$(resolve_path "$2")"
      shift 2
      ;;
    --smoke-test)
      smoke_test=1
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      usage
      ;;
  esac
done

if [[ $(uname -s) != Darwin ]]; then
  echo "scripts/build-ios-ui.sh requires macOS (Darwin)" >&2
  exit 1
fi

if [[ ! "$bundle_id" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9]$ ]]; then
  echo "Invalid --bundle-id: $bundle_id" >&2
  exit 2
fi

trimmed_app_name="$app_name"
trimmed_app_name="${trimmed_app_name#"${trimmed_app_name%%[![:space:]]*}"}"
trimmed_app_name="${trimmed_app_name%"${trimmed_app_name##*[![:space:]]}"}"
if [[ -z "$app_name" || "$trimmed_app_name" != "$app_name" || "$app_name" == */* || "$app_name" == *\\* || "$app_name" == *..* ]]; then
  echo "Invalid --app-name: '$app_name'" >&2
  exit 1
fi
if [[ "$app_name" =~ ^[A-Za-z0-9._-]+$ ]]; then
  bundle_dir_name="$app_name"
else
  bundle_dir_name="$(printf '%s' "$app_name" | sed -E 's/[^A-Za-z0-9._-]+/_/g; s/^[._-]+//; s/[._-]+$//')"
  [[ -n "$bundle_dir_name" ]] || bundle_dir_name="BasisUI"
fi

if [[ -n "$custom_root" ]]; then
  if [[ ! -f "$custom_root" || ! -s "$custom_root" ]]; then
    echo "Missing or empty --custom-root C source: $custom_root" >&2
    exit 1
  fi
fi

if [[ -n "$assets_dir" ]]; then
  if [[ ! -d "$assets_dir" ]]; then
    echo "Missing --assets-dir directory: $assets_dir" >&2
    exit 1
  fi
fi

if [[ ${#expect_assets[@]} -gt 0 ]]; then
  builtin_dir="$PWD/platforms/shared/assets"
  for uri in "${expect_assets[@]}"; do
    rel="${uri#asset://}"
    found_ok=0
    if [[ -n "$assets_dir" && -f "$assets_dir/$rel" && -s "$assets_dir/$rel" ]]; then
      found_ok=1
    elif [[ -f "$builtin_dir/$rel" && -s "$builtin_dir/$rel" ]]; then
      found_ok=1
    fi
    if [[ "$found_ok" -ne 1 ]]; then
      echo "Expected asset not found or empty: $uri (assets_dir=${assets_dir:-None}, builtin=$builtin_dir)" >&2
      exit 1
    fi
  done
fi

mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"

generated="$custom_root"
if [[ -z "$generated" ]]; then
  echo "==> [ios_standalone] Building src/ui_native release artifact..."
  moon build --target native --release --deny-warn ./src/ui_native
  generated="$PWD/_build/native/release/build/fluxionlab/basis/ui_native/ui_native.c"
  [[ -s "$generated" ]] || { echo "Missing generated MoonBit C: $generated" >&2; exit 1; }
else
  echo "==> [ios_standalone] Using custom root C source: $generated"
fi

runtime="$HOME/.moon/lib/runtime"
sdk="iphonesimulator"
arch="$(uname -m)"
target="${arch}-apple-ios16.0-simulator"
sdkpath="$(xcrun --sdk "$sdk" --show-sdk-path)"
lib_dir="$out/$sdk"
mkdir -p "$lib_dir"

echo "==> [ios_standalone] Compiling libbasis_ui.a for $target ($sdk)..."
ios_flags=(
  -O2 -target "$target" -isysroot "$sdkpath"
  -I"$HOME/.moon/include" -Isrc/ui_native -Iplatforms/shared
  -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules
)
clang "${ios_flags[@]}" -Wno-unused-value -c "$generated" -o "$lib_dir/ui_native.o"

for unit in runtime backtrace utf env; do
  unit_flags=("${ios_flags[@]}")
  if [[ "$unit" == env && ! -e "$sdkpath/usr/include/sys/random.h" ]]; then
    unit_flags+=(-Iplatforms/ios/compat)
  fi
  clang "${unit_flags[@]}" -c "$runtime/$unit.c" -o "$lib_dir/$unit.o"
done

for src in src/ui_native/stub.c platforms/shared/basis_text_pool.c platforms/shared/basis_ui_wire.c platforms/shared/basis_ui_canvas.c; do
  clang "${ios_flags[@]}" -std=c11 -Wall -Wextra -Werror -Wswitch-enum \
    -c "$src" -o "$lib_dir/$(basename "$src" .c).o"
done

xcrun libtool -static -o "$lib_dir/libbasis_ui.a" \
  "$lib_dir"/{ui_native,runtime,backtrace,utf,env,stub,basis_text_pool,basis_ui_wire,basis_ui_canvas}.o

device=""
xcode_dest="generic/platform=iOS Simulator"
if [[ $smoke_test -eq 1 ]]; then
  device=$(xcrun simctl list -j devices available | bash "$PWD/scripts/basis-tool.sh" select-sim)
  echo "==> [ios_standalone] Using iOS Simulator $device"
  xcrun simctl bootstatus "$device" -b
  xcode_dest="platform=iOS Simulator,id=$device"
fi

echo "==> [ios_standalone] Building standalone BasisUI.app (bundle_id=$bundle_id, app_name=$app_name)..."
xcodebuild \
  -project platforms/ios_ui/BasisUI.xcodeproj \
  -scheme BasisUI \
  -configuration Release \
  -sdk "$sdk" \
  -destination "$xcode_dest" \
  -derivedDataPath "$out/DerivedData" \
  -quiet \
  ARCHS="$arch" \
  ONLY_ACTIVE_ARCH=YES \
  PRODUCT_BUNDLE_IDENTIFIER="$bundle_id" \
  INFOPLIST_KEY_CFBundleDisplayName="$app_name" \
  "OTHER_LDFLAGS=$lib_dir/libbasis_ui.a -framework UIKit -framework CoreText -framework CoreGraphics -framework ImageIO -framework QuartzCore -framework Foundation" \
  build

built_app="$out/DerivedData/Build/Products/Release-$sdk/BasisUI.app"
[[ -d "$built_app" ]] || { echo "Missing built app bundle: $built_app" >&2; exit 1; }
if [[ -e "$built_app/PlugIns/BasisUIHostTests.xctest" ]]; then
  echo "Standalone app unexpectedly contains BasisUIHostTests.xctest" >&2
  exit 1
fi

app_bundle="$out/${bundle_dir_name}.app"
rm -rf "$app_bundle"
cp -R "$built_app" "$app_bundle"

copied_assets=0
if [[ -n "$assets_dir" ]]; then
  echo "==> [ios_standalone] Bundling external assets from $assets_dir into $app_bundle/assets/..."
  src_root="$(cd "$assets_dir" && pwd -P)"
  dst_root="$app_bundle/assets"
  plist_before="$(cksum "$app_bundle/Info.plist")"
  bin_before="$(wc -c < "$app_bundle/BasisUI" | tr -d '[:space:]')"
  mkdir -p "$dst_root"

  is_ignored_rel() {
    local rel="$1"
    local is_dir="$2"
    local IFS='/'
    local parts=()
    read -r -a parts <<< "$rel"
    local total="${#parts[@]}"
    if [[ "$total" -eq 0 ]]; then
      return 0
    fi
    local idx
    for ((idx = 0; idx < total; idx++)); do
      local seg="${parts[$idx]}"
      if [[ "$seg" == .* ]]; then
        return 0
      fi
      if [[ "$is_dir" -eq 1 || "$idx" -lt $((total - 1)) ]]; then
        if [[ "$seg" == _* ]]; then
          return 0
        fi
      fi
    done
    if [[ "$is_dir" -eq 0 ]]; then
      local base="${parts[$((total - 1))]}"
      local lower_base
      lower_base="$(printf '%s' "$base" | tr '[:upper:]' '[:lower:]')"
      if [[ "$lower_base" == "thumbs.db" || "$lower_base" == "picasa.ini" || "$base" == *~ ]]; then
        return 0
      fi
    fi
    return 1
  }

  while IFS= read -r -d '' item; do
    rel="${item#"$src_root"/}"
    target="$dst_root/$rel"
    if [[ -d "$item" ]]; then
      if is_ignored_rel "$rel" 1; then
        continue
      fi
      mkdir -p "$target"
    elif [[ -f "$item" ]]; then
      if is_ignored_rel "$rel" 0; then
        continue
      fi
      mkdir -p "$(dirname "$target")"
      cp -p "$item" "$target"
      src_sz="$(wc -c < "$item" | tr -d '[:space:]')"
      dst_sz="$(wc -c < "$target" | tr -d '[:space:]')"
      if [[ ! -f "$target" || "$dst_sz" != "$src_sz" ]]; then
        echo "Failed to copy asset $rel into $target" >&2
        exit 1
      fi
      copied_assets=$((copied_assets + 1))
    fi
  done < <(find "$src_root" -mindepth 1 -print0 | LC_ALL=C sort -z)

  plist_after="$(cksum "$app_bundle/Info.plist")"
  bin_after="$(wc -c < "$app_bundle/BasisUI" | tr -d '[:space:]')"
  if [[ "$plist_after" != "$plist_before" ]]; then
    echo "Asset bundling unexpectedly modified Info.plist" >&2
    exit 1
  fi
  if [[ "$bin_after" != "$bin_before" ]]; then
    echo "Asset bundling unexpectedly modified BasisUI executable" >&2
    exit 1
  fi
fi

echo "==> [ios_standalone] Applying ad-hoc codesign and verifying bundle invariants..."
codesign --force --sign - "$app_bundle"
codesign --verify --strict "$app_bundle"

product="$app_bundle/BasisUI"
[[ -s "$product" ]] || { echo "Missing executable in bundle: $product" >&2; exit 1; }
if [[ -e "$app_bundle/PlugIns/BasisUIHostTests.xctest" ]]; then
  echo "Standalone app must not contain BasisUIHostTests.xctest" >&2
  exit 1
fi

moonbit_init_count=$(nm -g "$product" | awk '$2=="T" && $3=="_moonbit_init" { n++ } END { print n+0 }')
if [[ "$moonbit_init_count" -ne 1 ]]; then
  echo "Expected _moonbit_init count == 1 in $product, got $moonbit_init_count" >&2
  exit 1
fi

actual_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app_bundle/Info.plist" 2>/dev/null || true)"
actual_name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$app_bundle/Info.plist" 2>/dev/null || true)"
if [[ "$actual_id" != "$bundle_id" ]]; then
  echo "CFBundleIdentifier mismatch: expected='$bundle_id' actual='$actual_id'" >&2
  exit 1
fi
if [[ "$actual_name" != "$app_name" ]]; then
  echo "CFBundleDisplayName mismatch: expected='$app_name' actual='$actual_name'" >&2
  exit 1
fi
for uri in ${expect_assets[@]+"${expect_assets[@]}"}; do
  rel="${uri#asset://}"
  in_assets="$app_bundle/assets/$rel"
  in_root="$app_bundle/$rel"
  if [[ -f "$in_assets" && -s "$in_assets" ]]; then
    continue
  elif [[ -f "$in_root" && -s "$in_root" ]]; then
    continue
  fi
  echo "Expected asset missing or empty in .app bundle: $uri (checked $in_assets and $in_root)" >&2
  exit 1
done

if [[ $smoke_test -eq 1 ]]; then
  echo "==> [ios_standalone] Running Simulator --smoke-test for $bundle_id..."
  smoke_stdout="$out/smoke.stdout"
  smoke_stderr="$out/smoke.stderr"
  : > "$smoke_stdout"
  : > "$smoke_stderr"

  simctl_pid=""
  cleanup_smoke() {
    xcrun simctl terminate "$device" "$bundle_id" >/dev/null 2>&1 || true
    if [[ -n "$simctl_pid" ]]; then
      kill "$simctl_pid" >/dev/null 2>&1 || true
      wait "$simctl_pid" >/dev/null 2>&1 || true
      simctl_pid=""
    fi
    xcrun simctl uninstall "$device" "$bundle_id" >/dev/null 2>&1 || true
  }
  trap cleanup_smoke EXIT

  cleanup_smoke
  xcrun simctl install "$device" "$app_bundle"

  # Use host-redirected `simctl launch --console` rather than `--stdout=<path>` because
  # CoreSimulator / launchd_sim isolates `/tmp` and `/private/tmp` inside the simulator
  # namespace, preventing `--stdout=/tmp/...` from writing back to host files.
  SIMCTL_CHILD_BASIS_SMOKE_TEST=1 xcrun simctl launch --console \
    "$device" "$bundle_id" > "$smoke_stdout" 2> "$smoke_stderr" &
  simctl_pid=$!

  is_pid_alive() {
    local p="$1"
    [[ -n "$p" ]] || return 1
    kill -0 "$p" 2>/dev/null || return 1
    local st=""
    st="$(ps -o state= -p "$p" 2>/dev/null | tr -d '[:space:]' || true)"
    [[ -n "$st" && "$st" != Z* ]]
  }

  has_expected_asset_failure() {
    local file="$1"
    local uri
    for uri in ${expect_assets[@]+"${expect_assets[@]}"}; do
      if grep -Fqx "BASIS_UI_IOS_ASSET_FAILED source=$uri" "$file" 2>/dev/null; then
        printf '%s\n' "$uri"
        return 0
      fi
    done
    return 1
  }

  loaded_asset_dims() {
    local file="$1"
    local uri="$2"
    awk -v target="source=$uri" '
      $1 == "BASIS_UI_IOS_ASSET_LOADED" && $2 == target && $3 ~ /^width=[0-9]+$/ && $4 ~ /^height=[0-9]+$/ {
        w = substr($3, 7) + 0
        h = substr($4, 8) + 0
        if (w > 0 && h > 0) {
          dims = w "x" h
        }
      }
      END {
        if (dims != "") print dims
      }
    ' "$file"
  }

  start_epoch="$(date +%s)"
  deadline_epoch=$((start_epoch + 30))
  app_pid=""
  smoke_views=""
  smoke_frames=""
  smoke_inst=""
  all_assets_loaded=0

  while [[ "$(date +%s)" -le "$deadline_epoch" ]]; do
    if [[ -f "$smoke_stdout" ]]; then
      if [[ -z "$app_pid" ]]; then
        app_pid="$(awk -v prefix="${bundle_id}:" '$1 == prefix && $2 ~ /^[0-9]+$/ { print $2; exit }' "$smoke_stdout" || true)"
      fi
      smoke_vals="$(awk '
        $1 == "BASIS_UI_IOS_SMOKE" && $2 == "mounted=1" && $3 ~ /^views=[0-9]+$/ && $4 ~ /^accepted_frames=[0-9]+$/ && $5 ~ /^instance=[0-9]+$/ && NF == 5 {
          v = substr($3, 7) + 0
          f = substr($4, 17) + 0
          i = substr($5, 10) + 0
          if (v > 0 && f >= 1 && i >= 1) {
            out = v " " f " " i
          }
        }
        END {
          if (out != "") print out
        }
      ' "$smoke_stdout" || true)"
      if [[ -n "$smoke_vals" ]]; then
        read -r smoke_views smoke_frames smoke_inst <<< "$smoke_vals"
      fi
      if failed_uri="$(has_expected_asset_failure "$smoke_stdout")"; then
        echo "Expected asset failed to decode during iOS smoke test: $failed_uri" >&2
        echo "--- stdout ---" >&2
        cat "$smoke_stdout" >&2
        exit 1
      fi
      all_assets_loaded=1
      for uri in ${expect_assets[@]+"${expect_assets[@]}"}; do
        if [[ -z "$(loaded_asset_dims "$smoke_stdout" "$uri")" ]]; then
          all_assets_loaded=0
          break
        fi
      done
      if [[ -n "$smoke_views" && "$all_assets_loaded" -eq 1 ]]; then
        break
      fi
    fi
    if ! is_pid_alive "$simctl_pid" || ([[ -n "$app_pid" ]] && ! is_pid_alive "$app_pid"); then
      if [[ -f "$smoke_stdout" ]]; then
        if failed_uri="$(has_expected_asset_failure "$smoke_stdout")"; then
          echo "Expected asset failed to decode during iOS smoke test: $failed_uri" >&2
          echo "--- stdout ---" >&2
          cat "$smoke_stdout" >&2
          exit 1
        fi
      fi
      echo "Standalone iOS app process (app_pid=${app_pid:-None}, simctl_pid=$simctl_pid) exited prematurely before smoke criteria passed." >&2
      echo "--- stdout ---" >&2
      cat "$smoke_stdout" >&2 || true
      echo "--- stderr ---" >&2
      cat "$smoke_stderr" >&2 || true
      exit 1
    fi
    sleep 0.25
  done

  if [[ -z "$smoke_views" || "$all_assets_loaded" -ne 1 ]]; then
    missing_assets=""
    for uri in ${expect_assets[@]+"${expect_assets[@]}"}; do
      if [[ ! -f "$smoke_stdout" || -z "$(loaded_asset_dims "$smoke_stdout" "$uri")" ]]; then
        missing_assets="${missing_assets:+$missing_assets,}$uri"
      fi
    done
    echo "Standalone iOS smoke test timed out (app_pid=${app_pid:-None}, views=${smoke_views:-none}, missing_assets=[$missing_assets])." >&2
    echo "--- stdout ---" >&2
    cat "$smoke_stdout" >&2 || true
    echo "--- stderr ---" >&2
    cat "$smoke_stderr" >&2 || true
    exit 1
  fi

  sleep 0.5
  if ! is_pid_alive "$simctl_pid" || ([[ -n "$app_pid" ]] && ! is_pid_alive "$app_pid"); then
    echo "Standalone iOS app process (app_pid=${app_pid:-None}, simctl_pid=$simctl_pid) crashed during post-mount stability window." >&2
    echo "--- stdout ---" >&2
    cat "$smoke_stdout" >&2 || true
    echo "--- stderr ---" >&2
    cat "$smoke_stderr" >&2 || true
    exit 1
  fi

  assets_summary=""
  for uri in ${expect_assets[@]+"${expect_assets[@]}"}; do
    dims="$(loaded_asset_dims "$smoke_stdout" "$uri")"
    assets_summary="${assets_summary:+$assets_summary,}$uri($dims)"
  done
  smoke_summary="BASIS_UI_IOS_SMOKE_OK views=$smoke_views accepted_frames=$smoke_frames instance=$smoke_inst assets=${assets_summary:-none} alive=1"
  echo "$smoke_summary"
  cleanup_smoke
  trap - EXIT
fi

echo "iOS UI standalone app verified: app=$app_bundle bundle_id=$bundle_id app_name=$app_name moonbit_init=1 assets=$copied_assets smoke=$smoke_test failed=0 unknown=0"
