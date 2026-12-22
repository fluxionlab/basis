#!/usr/bin/env bash
# Zero-Python / zero-npm iOS Simulator in-process hot-reload preview runner.
# Builds and installs the development-mode BasisUI host once, then watches
# MoonBit source files and external assets/ to incrementally compile, sign,
# and hot-swap app_v<N>.dylib / assets_v<M>/ directly inside the running
# simulator process (constant PID, zero xcodebuild/simctl install on reload).
set -euo pipefail

caller_pwd="$PWD"
BASIS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASIS_ROOT"
export PATH="$HOME/.moon/bin:$PATH"

custom_file=""
custom_fn=""
external_mod=""
entry_pkg=""
entry_fn=""
assets_dir=""
assets_dir_explicit=0
bundle_id="lab.fluxion.basis.ui.host"
app_name="BasisUI"
out=""
device=""
watch_mode=0
no_open=0
debounce_ms=150
ack_timeout_sec=30
expect_assets=()

usage() {
  cat >&2 <<'EOF'
Usage: scripts/preview-ios-ui.sh [options]
  --custom <mbt-file> <fn-name>                Single-file custom @ui ViewCtx root (never modifies caller file)
  --external-mod <dir>                         Read-only external multi-package MoonBit module directory
  --entry-pkg <pkg>                            Entry package inside --external-mod
  --entry-fn <fn>                              Public entry function inside --entry-pkg
  --assets-dir <dir>                           Static assets directory (auto-mounts <external-mod>/assets if present)
  --expect-asset <uri>                         Validate expected asset:// URI safety (repeatable)
  --bundle-id <id>                             CFBundleIdentifier (default: lab.fluxion.basis.ui.host)
  --app-name <name>                            CFBundleDisplayName / .app name (default: BasisUI)
  --out <dir>                                  Session work directory (default: _build/preview/<key>)
  --device <udid>                              Target iOS Simulator UDID (default: auto-select)
  --watch                                      Watch sources and assets for live in-process hot reload
  --no-open                                    Do not open/focus Simulator.app window
  --debounce-ms <ms>                           Debounce window after change detection (default: 150)
  --wait-ack-timeout <sec>                     Timeout waiting for simulator ack.json (default: 30)
EOF
  exit 2
}

resolve_path() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s/%s\n' "$caller_pwd" "$1" ;;
  esac
}

basis_tool() {
  bash "$BASIS_ROOT/scripts/basis-tool.sh" "$@"
}

validate_positive_int() {
  local val="$1"
  local label="$2"
  if [[ ! "$val" =~ ^[0-9]+$ ]]; then
    echo "Invalid $label (expected non-negative integer): '$val'" >&2
    exit 2
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --custom)
      [[ $# -ge 3 && -n "$2" && -n "$3" ]] || usage
      [[ -z "$custom_file" ]] || usage
      custom_file="$(resolve_path "$2")"
      custom_fn="$3"
      shift 3
      ;;
    --external-mod)
      [[ $# -ge 2 && -n "$2" ]] || usage
      [[ -z "$external_mod" ]] || usage
      external_mod="$(resolve_path "$2")"
      shift 2
      ;;
    --entry-pkg)
      [[ $# -ge 2 && -n "$2" ]] || usage
      entry_pkg="$2"
      shift 2
      ;;
    --entry-fn)
      [[ $# -ge 2 && -n "$2" ]] || usage
      entry_fn="$2"
      shift 2
      ;;
    --assets-dir)
      [[ $# -ge 2 && -n "$2" ]] || usage
      assets_dir="$(resolve_path "$2")"
      assets_dir_explicit=1
      shift 2
      ;;
    --expect-asset)
      [[ $# -ge 2 && -n "$2" ]] || usage
      expect_assets+=("$2")
      shift 2
      ;;
    --bundle-id)
      [[ $# -ge 2 && -n "$2" ]] || usage
      bundle_id="$2"
      shift 2
      ;;
    --app-name)
      [[ $# -ge 2 && -n "$2" ]] || usage
      app_name="$2"
      shift 2
      ;;
    --out)
      [[ $# -ge 2 && -n "$2" ]] || usage
      out="$(resolve_path "$2")"
      shift 2
      ;;
    --device)
      [[ $# -ge 2 && -n "$2" ]] || usage
      device="$2"
      shift 2
      ;;
    --watch)
      watch_mode=1
      shift
      ;;
    --no-open)
      no_open=1
      shift
      ;;
    --debounce-ms)
      [[ $# -ge 2 && -n "$2" ]] || usage
      validate_positive_int "$2" "--debounce-ms"
      debounce_ms="$2"
      shift 2
      ;;
    --wait-ack-timeout)
      [[ $# -ge 2 && -n "$2" ]] || usage
      validate_positive_int "$2" "--wait-ack-timeout"
      ack_timeout_sec="$2"
      shift 2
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
  echo "scripts/preview-ios-ui.sh requires macOS (Darwin)" >&2
  exit 1
fi

if [[ -n "$custom_file" && ( -n "$external_mod" || -n "$entry_pkg" || -n "$entry_fn" ) ]]; then
  echo "Cannot combine --custom with --external-mod/--entry-pkg/--entry-fn" >&2
  usage
fi

if [[ -n "$external_mod" ]]; then
  if [[ -z "$entry_pkg" || -z "$entry_fn" ]]; then
    echo "--external-mod requires both --entry-pkg <pkg> and --entry-fn <fn>" >&2
    usage
  fi
  if [[ ! -d "$external_mod" || ! -f "$external_mod/moon.mod" ]]; then
    echo "External module directory must exist and contain moon.mod: $external_mod" >&2
    exit 1
  fi
  if [[ ! "$entry_fn" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo "Invalid MoonBit entry function identifier: $entry_fn" >&2
    exit 1
  fi
  if [[ $assets_dir_explicit -eq 0 && -d "$external_mod/assets" ]]; then
    assets_dir="$external_mod/assets"
  fi
elif [[ -n "$entry_pkg" || -n "$entry_fn" ]]; then
  echo "--entry-pkg and --entry-fn require --external-mod <dir>" >&2
  usage
fi

if [[ -n "$custom_file" ]]; then
  [[ -s "$custom_file" ]] || { echo "Missing custom root source: $custom_file" >&2; exit 1; }
  if [[ ! "$custom_fn" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo "Invalid MoonBit function identifier: $custom_fn" >&2
    exit 1
  fi
fi

if [[ -n "$assets_dir" && ! -d "$assets_dir" ]]; then
  echo "Missing --assets-dir directory: $assets_dir" >&2
  exit 1
fi

for uri in ${expect_assets[@]+"${expect_assets[@]}"}; do
  basis_tool validate-asset-uri "$uri"
done

if [[ ! "$bundle_id" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9]$ ]]; then
  echo "Invalid --bundle-id: $bundle_id" >&2
  exit 2
fi

if [[ -z "$out" ]]; then
  session_key="$(printf '%s' "$bundle_id" | tr -c 'A-Za-z0-9._-' '_')"
  out="$BASIS_ROOT/_build/preview/$session_key"
fi

mkdir -p "$out/tmp" "$out/ccbin" "$out/objcache" "$out/dylib" "$out/target"
session_target="$out/target"
objcache="$out/objcache"
dylib_dir="$out/dylib"
ccbin_dir="$out/ccbin"
diag_file="$out/last_build.log"
sim_stdout="$out/sim.stdout"
sim_stderr="$out/sim.stderr"

# Build zero-cost MOON_CC / MOON_AR shims scoped strictly to moon codegen subshells (N-01).
cat > "$ccbin_dir/cc" <<'SHIM_EOF'
#!/usr/bin/env bash
for arg in "$@"; do
  case "$arg" in
    -dumpmachine|-dumpversion|--version|-v)
      exec /usr/bin/clang "$@"
      ;;
  esac
done
out=""
prev=""
for arg in "$@"; do
  if [[ "$prev" == "-o" ]]; then
    out="$arg"
  fi
  prev="$arg"
done
if [[ -n "$out" ]]; then
  mkdir -p "$(dirname "$out")"
  : > "$out"
fi
exit 0
SHIM_EOF
chmod +x "$ccbin_dir/cc"

cat > "$ccbin_dir/ar" <<'SHIM_EOF'
#!/usr/bin/env bash
archive=""
skip_key=0
after_dd=0
for arg in "$@"; do
  if [[ $after_dd -eq 0 && "$arg" == "--" ]]; then
    after_dd=1
    continue
  fi
  if [[ "$arg" == -* ]]; then
    continue
  fi
  case "$arg" in
    *.a)
      archive="$arg"
      break
      ;;
  esac
  if [[ $after_dd -eq 0 && $skip_key -eq 0 ]]; then
    case "$arg" in
      */*|*[!a-zA-Z]*)
        archive="$arg"
        break
        ;;
      *)
        skip_key=1
        continue
        ;;
    esac
  fi
  if [[ -z "$archive" ]]; then
    archive="$arg"
    break
  fi
done
if [[ -n "$archive" && "$archive" != -* ]]; then
  mkdir -p -- "$(dirname -- "$archive")"
  : > "$archive"
fi
exit 0
SHIM_EOF
chmod +x "$ccbin_dir/ar"

arch="$(uname -m)"
target_triple="${arch}-apple-ios16.0-simulator"
sdkpath="$(xcrun --sdk iphonesimulator --show-sdk-path)"
runtime="$HOME/.moon/lib/runtime"

# Precompile invariant iphonesimulator runtime/stub object files once per session.
cache_stamp="$objcache/.stamp"
current_cache_key="$(printf '%s\n' "$target_triple" "$sdkpath" "$(cksum "$BASIS_ROOT/src/ui_native/stub.c" "$runtime"/{runtime,backtrace,utf,env}.c 2>/dev/null || true)")"
need_cache=0
if [[ ! -f "$cache_stamp" || "$(cat "$cache_stamp" 2>/dev/null || true)" != "$current_cache_key" ]]; then
  need_cache=1
fi
for unit in runtime backtrace utf env stub; do
  [[ -f "$objcache/$unit.o" ]] || need_cache=1
done

if [[ $need_cache -eq 1 ]]; then
  echo "==> [preview] Precompiling cached iphonesimulator runtime & stub objects ($target_triple)..."
  t0_cache="$(basis_tool now-ms)"
  common_flags=(
    -O0 -target "$target_triple" -isysroot "$sdkpath"
    -I"$HOME/.moon/include" -I"$BASIS_ROOT/src/ui_native" -I"$BASIS_ROOT/platforms/shared"
    -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules
  )
  for unit in runtime backtrace utf env; do
    uflags=("${common_flags[@]}")
    if [[ "$unit" == env && ! -e "$sdkpath/usr/include/sys/random.h" ]]; then
      uflags+=(-I"$BASIS_ROOT/platforms/ios/compat")
    fi
    clang "${uflags[@]}" -c "$runtime/$unit.c" -o "$objcache/$unit.o"
  done
  clang "${common_flags[@]}" -std=c11 -Wall -Wextra -Werror -Wswitch-enum \
    -c "$BASIS_ROOT/src/ui_native/stub.c" -o "$objcache/stub.o"
  printf '%s\n' "$current_cache_key" > "$cache_stamp"
  t1_cache="$(basis_tool now-ms)"
  echo "==> [preview] Cached objects ready in $((t1_cache - t0_cache))ms"
fi

# Validate and stage initial assets (strictly rejecting traversal & symlinks).
initial_staged_assets=""
if [[ -n "$assets_dir" ]]; then
  initial_staged_assets="$out/staged_assets_init"
  rm -rf "$initial_staged_assets"
  staged_count="$(basis_tool stage-assets "$assets_dir" "$initial_staged_assets")"
  echo "==> [preview] Validated and staged $staged_count asset(s) from $assets_dir"
fi

# Prepare build workspace for the chosen mode (default / --custom / --external-mod).
mode="default"
build_ws="$BASIS_ROOT"
build_pkg="./src/ui_native"
generated_c="$session_target/native/release/build/fluxionlab/basis/ui_native/ui_native.c"
watch_src_paths=("$BASIS_ROOT/src")
ext_meta_stamp=""

prepare_custom_ws() {
  local ws="$out/custom_ws"
  rm -rf "$ws"
  mkdir -p "$ws"
  cp -R "$BASIS_ROOT/src" "$BASIS_ROOT/moon.mod" "$BASIS_ROOT/moon.work" "$BASIS_ROOT/README.mbt.md" "$ws/"
  ln -s "$BASIS_ROOT/.deps" "$ws/.deps"
  mkdir -p "$ws/src/custom_root"
  cp "$custom_file" "$ws/src/custom_root/root.mbt"
  basis_tool gen-custom-root-pkg "$ws/src/custom_root/root.mbt" "$ws/src/custom_root/moon.pkg"
  basis_tool patch-custom-root-host "$ws/src/ui_native/moon.pkg" "$ws/src/ui_native/entry.mbt" "$custom_fn"
}

sync_custom_root_source() {
  local ws="$out/custom_ws"
  basis_tool validate-custom-root "$custom_file" "$custom_fn" || return 1
  cp "$custom_file" "$ws/src/custom_root/root.mbt" || return 1
  basis_tool gen-custom-root-pkg "$ws/src/custom_root/root.mbt" "$ws/src/custom_root/moon.pkg" || return 1
}

prepare_external_ws() {
  local ws="$out/ext_wrapper"
  mkdir -p "$ws" || return 1
  basis_tool gen-external-wrapper "$BASIS_ROOT" "$external_mod" "$entry_pkg" "$entry_fn" "$ws" || return 1
  ext_meta_stamp="$(cksum "$external_mod/moon.mod" "$external_mod/moon.work" 2>/dev/null || true)"
}

if [[ -n "$custom_file" ]]; then
  mode="custom"
  build_ws="$out/custom_ws"
  build_pkg="./src/ui_native"
  generated_c="$session_target/native/release/build/fluxionlab/basis/ui_native/ui_native.c"
  watch_src_paths=("$custom_file")
  basis_tool validate-custom-root "$custom_file" "$custom_fn"
  prepare_custom_ws
elif [[ -n "$external_mod" ]]; then
  mode="external"
  build_ws="$out/ext_wrapper"
  build_pkg="./src/entry"
  generated_c="$session_target/native/release/build/basis_bridge/app_entry/entry/entry.c"
  watch_src_paths=("$external_mod")
  prepare_external_ws
fi

run_moon_codegen() {
  local log_out="$1"
  : > "$log_out"
  if [[ "$mode" == "custom" ]]; then
    if ! sync_custom_root_source >"$log_out" 2>&1; then
      return 1
    fi
  elif [[ "$mode" == "external" ]]; then
    local now_meta
    now_meta="$(cksum "$external_mod/moon.mod" "$external_mod/moon.work" 2>/dev/null || true)"
    if [[ "$now_meta" != "$ext_meta_stamp" ]]; then
      if ! prepare_external_ws >"$log_out" 2>&1; then
        return 1
      fi
    fi
  fi
  # MOON_CC and MOON_AR are scoped strictly to this subshell (N-01).
  # Explicitly check exit code because `if run_moon_codegen` disables errexit inside functions.
  if ! (
    cd "$build_ws"
    MOON_CC="$ccbin_dir/cc" \
    MOON_AR="$ccbin_dir/ar" \
    TMPDIR="$out/tmp" \
    moon build --target native --release --deny-warn --target-dir "$session_target" "$build_pkg"
  ) >>"$log_out" 2>&1; then
    return 1
  fi
  if [[ ! -s "$generated_c" ]]; then
    echo "Missing generated MoonBit C after codegen: $generated_c" >>"$log_out"
    return 1
  fi
  return 0
}

compile_and_sign_dylib() {
  local seq_num="$1"
  local dylib_path="$2"
  local log_out="$3"
  local obj_path="$dylib_dir/app_v${seq_num}.o"
  rm -f "$obj_path" "$dylib_path"
  if ! clang -O0 -target "$target_triple" -isysroot "$sdkpath" \
    -I"$HOME/.moon/include" -I"$BASIS_ROOT/src/ui_native" -I"$BASIS_ROOT/platforms/shared" \
    -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules \
    -Wno-unused-value -c "$generated_c" -o "$obj_path" >>"$log_out" 2>&1; then
    return 1
  fi
  if ! clang -target "$target_triple" -isysroot "$sdkpath" \
    -dynamiclib -install_name "@rpath/app_v${seq_num}.dylib" \
    "$obj_path" \
    "$objcache/runtime.o" "$objcache/backtrace.o" "$objcache/utf.o" "$objcache/env.o" "$objcache/stub.o" \
    -o "$dylib_path" >>"$log_out" 2>&1; then
    return 1
  fi
  rm -f "$obj_path"
  if ! codesign --force --sign - "$dylib_path" >>"$log_out" 2>&1; then
    return 1
  fi
  return 0
}

# Select and boot target iOS Simulator.
if [[ -z "$device" ]]; then
  device="$(xcrun simctl list -j devices available | basis_tool select-sim)"
fi
echo "==> [preview] Target iOS Simulator: $device (mode=$mode, bundle_id=$bundle_id)"
xcrun simctl bootstatus "$device" -b
if [[ $no_open -eq 0 ]]; then
  open -a Simulator >/dev/null 2>&1 || true
fi

# Initial cold codegen (if it fails, fall back to built-in root so the host launches and shows error banner).
initial_build_ok=0
initial_error_b64=""
echo "==> [preview] Performing initial MoonBit codegen..."
t0_init="$(basis_tool now-ms)"
if run_moon_codegen "$diag_file"; then
  initial_build_ok=1
  t1_init="$(basis_tool now-ms)"
  echo "==> [preview] Initial codegen succeeded in $((t1_init - t0_init))ms"
else
  echo "==> [preview] Initial codegen failed; launching host with compile error banner:" >&2
  cat "$diag_file" >&2
  initial_error_b64="$(basis_tool b64-encode "$diag_file")"
fi

# Build standalone host .app once (never invoked again during --watch reloads).
build_ios_args=(
  --bundle-id "$bundle_id"
  --app-name "$app_name"
  --out "$out/host_app"
)
if [[ $initial_build_ok -eq 1 ]]; then
  build_ios_args+=(--custom-root "$generated_c")
fi
if [[ -n "$initial_staged_assets" ]]; then
  build_ios_args+=(--assets-dir "$initial_staged_assets")
fi
for uri in ${expect_assets[@]+"${expect_assets[@]}"}; do
  build_ios_args+=(--expect-asset "$uri")
done

echo "==> [preview] Building standalone dev-mode BasisUI host .app (cold start only)..."
bash "$BASIS_ROOT/scripts/build-ios-ui.sh" "${build_ios_args[@]}"

if [[ "$app_name" =~ ^[A-Za-z0-9._-]+$ ]]; then
  bundle_dir_name="$app_name"
else
  bundle_dir_name="$(printf '%s' "$app_name" | sed -E 's/[^A-Za-z0-9._-]+/_/g; s/^[._-]+//; s/[._-]+$//')"
  [[ -n "$bundle_dir_name" ]] || bundle_dir_name="BasisUI"
fi
app_bundle="$out/host_app/${bundle_dir_name}.app"
[[ -d "$app_bundle" ]] || { echo "Missing built app bundle: $app_bundle" >&2; exit 1; }

# Terminate existing process, install once, and prepare clean container mailbox.
xcrun simctl terminate "$device" "$bundle_id" >/dev/null 2>&1 || true
xcrun simctl install "$device" "$app_bundle"

data_container="$(xcrun simctl get_app_container "$device" "$bundle_id" data)"
[[ -n "$data_container" && -d "$data_container" ]] || {
  echo "Failed to resolve simulator app data container for $bundle_id on $device" >&2
  exit 1
}
preview_dir="$data_container/Library/Caches/BasisPreview"
rm -rf "$preview_dir"
mkdir -p "$preview_dir"
ack_path="$preview_dir/ack.json"
manifest_path="$preview_dir/manifest.txt"

simctl_pid=""
cleanup_preview() {
  if [[ -n "$simctl_pid" ]]; then
    kill "$simctl_pid" >/dev/null 2>&1 || true
    wait "$simctl_pid" >/dev/null 2>&1 || true
    simctl_pid=""
  fi
}

: > "$sim_stdout"
: > "$sim_stderr"

if [[ $watch_mode -eq 1 ]]; then
  trap 'cleanup_preview; exit 0' INT TERM
  trap cleanup_preview EXIT
  SIMCTL_CHILD_BASIS_DEV_MODE=1 xcrun simctl launch --console \
    "$device" "$bundle_id" > "$sim_stdout" 2> "$sim_stderr" &
  simctl_pid=$!
else
  SIMCTL_CHILD_BASIS_DEV_MODE=1 xcrun simctl launch "$device" "$bundle_id" > "$sim_stdout" 2> "$sim_stderr"
fi

wait_for_ack() {
  local expect_seq="$1"
  local expect_assets_seq="$2"
  local deadline=$(( $(date +%s) + ack_timeout_sec ))
  while [[ "$(date +%s)" -le "$deadline" ]]; do
    if [[ -f "$ack_path" ]]; then
      local got_seq=""
      local got_aseq=""
      if got_seq="$(basis_tool ack-get "$ack_path" seq 2>/dev/null)" && \
         got_aseq="$(basis_tool ack-get "$ack_path" assets_seq 2>/dev/null)"; then
        if [[ "$got_seq" -ge "$expect_seq" && "$got_aseq" -ge "$expect_assets_seq" ]]; then
          return 0
        fi
      fi
    fi
    if [[ -n "$simctl_pid" ]] && ! kill -0 "$simctl_pid" 2>/dev/null; then
      echo "Simulator launch process exited while waiting for ack.json (seq=$expect_seq, assets_seq=$expect_assets_seq)" >&2
      cat "$sim_stderr" >&2 || true
      return 1
    fi
    sleep 0.05
  done
  echo "Timed out waiting for ack.json (expect seq>=$expect_seq assets_seq>=$expect_assets_seq) at $ack_path" >&2
  return 1
}

write_manifest_atomic() {
  local seq_val="$1"
  local dylib_rel="$2"
  local assets_seq_val="$3"
  local assets_rel="$4"
  local err_b64="$5"
  local tmp_manifest="$preview_dir/.manifest.tmp.$$"
  {
    printf 'seq=%s\n' "$seq_val"
    printf 'dylib=%s\n' "$dylib_rel"
    printf 'assets_seq=%s\n' "$assets_seq_val"
    printf 'assets_dir=%s\n' "$assets_rel"
    printf 'build_error_b64=%s\n' "$err_b64"
  } > "$tmp_manifest"
  mv -f "$tmp_manifest" "$manifest_path"
}

if ! wait_for_ack 0 0; then
  exit 1
fi

app_pid="$(basis_tool ack-get "$ack_path" pid)"
cur_seq=0
cur_assets_seq=0
cur_dylib_rel=""
cur_assets_rel=""
prev_assets_rel=""

if [[ $initial_build_ok -eq 0 ]]; then
  cur_seq=1
  write_manifest_atomic "$cur_seq" "" "$cur_assets_seq" "" "$initial_error_b64"
  wait_for_ack "$cur_seq" "$cur_assets_seq" || true
fi

echo "PREVIEW_READY pid=$app_pid device=$device bundle_id=$bundle_id preview_dir=$preview_dir ack=$ack_path sim_stdout=$sim_stdout seq=$cur_seq assets_seq=$cur_assets_seq"

if [[ $watch_mode -eq 0 ]]; then
  exit 0
fi

# Watch loop (pure bash + zero-Python basis_tool watch-snapshot).
prev_src_snap="$(basis_tool watch-snapshot src "${watch_src_paths[@]}")"
prev_assets_snap=""
if [[ -n "$assets_dir" ]]; then
  prev_assets_snap="$(basis_tool watch-snapshot assets "$assets_dir")"
fi

debounce_sleep() {
  local ms="$1"
  local sec=$((ms / 1000))
  local rem=$((ms % 1000))
  printf -v sleep_arg '%d.%03d' "$sec" "$rem"
  sleep "$sleep_arg"
}

echo "==> [preview] Watching for changes (debounce=${debounce_ms}ms)..."
while true; do
  if [[ -n "$simctl_pid" ]] && ! kill -0 "$simctl_pid" 2>/dev/null; then
    echo "Simulator app process terminated; stopping watch loop." >&2
    exit 1
  fi

  cur_src_snap="$(basis_tool watch-snapshot src "${watch_src_paths[@]}")"
  cur_assets_snap=""
  if [[ -n "$assets_dir" ]]; then
    cur_assets_snap="$(basis_tool watch-snapshot assets "$assets_dir")"
  fi

  src_changed=0
  assets_changed=0
  if [[ "$cur_src_snap" != "$prev_src_snap" ]]; then
    src_changed=1
  fi
  if [[ -n "$assets_dir" && "$cur_assets_snap" != "$prev_assets_snap" ]]; then
    assets_changed=1
  fi

  if [[ $src_changed -eq 0 && $assets_changed -eq 0 ]]; then
    sleep 0.1
    continue
  fi

  # Coalesce rapid successive writes.
  if [[ "$debounce_ms" -gt 0 ]]; then
    debounce_sleep "$debounce_ms"
    cur_src_snap="$(basis_tool watch-snapshot src "${watch_src_paths[@]}")"
    if [[ -n "$assets_dir" ]]; then
      cur_assets_snap="$(basis_tool watch-snapshot assets "$assets_dir")"
    fi
    [[ "$cur_src_snap" != "$prev_src_snap" ]] && src_changed=1 || src_changed=0
    if [[ -n "$assets_dir" && "$cur_assets_snap" != "$prev_assets_snap" ]]; then
      assets_changed=1
    else
      assets_changed=0
    fi
  fi

  if [[ $assets_changed -eq 1 ]]; then
    prev_assets_snap="$cur_assets_snap"
    t0_a="$(basis_tool now-ms)"
    next_aseq=$((cur_assets_seq + 1))
    next_assets_rel="assets_v${next_aseq}"
    tmp_assets_dir="$preview_dir/.${next_assets_rel}.tmp.$$"
    final_assets_dir="$preview_dir/${next_assets_rel}"
    rm -rf "$tmp_assets_dir" "$final_assets_dir"
    if staged_n="$(basis_tool stage-assets "$assets_dir" "$tmp_assets_dir" 2>"$diag_file")"; then
      mv "$tmp_assets_dir" "$final_assets_dir"
      prev_assets_rel="$cur_assets_rel"
      cur_assets_seq="$next_aseq"
      cur_assets_rel="$next_assets_rel"
      write_manifest_atomic "$cur_seq" "$cur_dylib_rel" "$cur_assets_seq" "$cur_assets_rel" ""
      if wait_for_ack "$cur_seq" "$cur_assets_seq"; then
        t1_a="$(basis_tool now-ms)"
        ack_pid="$(basis_tool ack-get "$ack_path" pid)"
        ack_ok="$(basis_tool ack-get "$ack_path" ok)"
        ack_reloaded="$(basis_tool ack-get "$ack_path" reloaded_assets)"
        # Clean up previous assets_v<k>/ strictly inside preview_dir after ack confirms (N-02).
        if [[ -n "$prev_assets_rel" && "$prev_assets_rel" != "$cur_assets_rel" ]]; then
          case "$prev_assets_rel" in
            assets_v[0-9]*) rm -rf "$preview_dir/$prev_assets_rel" ;;
          esac
        fi
        echo "PREVIEW_ASSETS_OK assets_seq=$cur_assets_seq pid=$ack_pid ok=$ack_ok staged=$staged_n reloaded=$ack_reloaded dir=$cur_assets_rel total_ms=$((t1_a - t0_a))"
      else
        echo "PREVIEW_ASSETS_ERROR assets_seq=$cur_assets_seq reason=ack_timeout" >&2
      fi
    else
      rm -rf "$tmp_assets_dir"
      err_b64="$(basis_tool b64-encode "$diag_file")"
      cur_seq=$((cur_seq + 1))
      write_manifest_atomic "$cur_seq" "$cur_dylib_rel" "$cur_assets_seq" "$cur_assets_rel" "$err_b64"
      wait_for_ack "$cur_seq" "$cur_assets_seq" || true
      echo "PREVIEW_ASSETS_ERROR assets_seq=$cur_assets_seq reason=stage_failed" >&2
      cat "$diag_file" >&2
    fi
  fi

  if [[ $src_changed -eq 1 ]]; then
    prev_src_snap="$cur_src_snap"
    next_seq=$((cur_seq + 1))
    dylib_name="app_v${next_seq}.dylib"
    local_dylib="$dylib_dir/$dylib_name"
    container_dylib="$preview_dir/$dylib_name"

    t0_s="$(basis_tool now-ms)"
    if run_moon_codegen "$diag_file"; then
      t1_moon="$(basis_tool now-ms)"
      if compile_and_sign_dylib "$next_seq" "$local_dylib" "$diag_file"; then
        t2_clang="$(basis_tool now-ms)"
        cp "$local_dylib" "$preview_dir/.${dylib_name}.tmp.$$"
        mv -f "$preview_dir/.${dylib_name}.tmp.$$" "$container_dylib"
        rm -f "$local_dylib"
        cur_seq="$next_seq"
        cur_dylib_rel="$dylib_name"
        write_manifest_atomic "$cur_seq" "$cur_dylib_rel" "$cur_assets_seq" "$cur_assets_rel" ""
        if wait_for_ack "$cur_seq" "$cur_assets_seq"; then
          t3_ack="$(basis_tool now-ms)"
          ack_pid="$(basis_tool ack-get "$ack_path" pid)"
          ack_ok="$(basis_tool ack-get "$ack_path" ok)"
          ack_cd="$(basis_tool ack-get "$ack_path" clean_dispose)"
          ack_pc="$(basis_tool ack-get "$ack_path" pool_clean)"
          ack_dc="$(basis_tool ack-get "$ack_path" dlclose_ok)"
          ack_dyn="$(basis_tool ack-get "$ack_path" is_dynamic)"
          echo "PREVIEW_RELOAD_OK seq=$cur_seq pid=$ack_pid ok=$ack_ok is_dynamic=$ack_dyn clean_dispose=$ack_cd pool_clean=$ack_pc dlclose_ok=$ack_dc moon_ms=$((t1_moon - t0_s)) clang_ms=$((t2_clang - t1_moon)) swap_ms=$((t3_ack - t2_clang)) total_ms=$((t3_ack - t0_s)) dylib=$dylib_name"
        else
          echo "PREVIEW_RELOAD_ERROR seq=$cur_seq pid=$app_pid reason=ack_timeout" >&2
        fi
      else
        cur_seq="$next_seq"
        err_b64="$(basis_tool b64-encode "$diag_file")"
        write_manifest_atomic "$cur_seq" "" "$cur_assets_seq" "$cur_assets_rel" "$err_b64"
        wait_for_ack "$cur_seq" "$cur_assets_seq" || true
        first_err="$(grep -m1 -E 'error|Error' "$diag_file" || head -n 1 "$diag_file" || echo 'clang/codesign failed')"
        echo "PREVIEW_RELOAD_ERROR seq=$cur_seq pid=$app_pid stage=clang error=$first_err" >&2
        cat "$diag_file" >&2
      fi
    else
      cur_seq="$next_seq"
      err_b64="$(basis_tool b64-encode "$diag_file")"
      write_manifest_atomic "$cur_seq" "" "$cur_assets_seq" "$cur_assets_rel" "$err_b64"
      wait_for_ack "$cur_seq" "$cur_assets_seq" || true
      first_err="$(grep -m1 -E 'Error|error' "$diag_file" || head -n 1 "$diag_file" || echo 'moon build failed')"
      echo "PREVIEW_RELOAD_ERROR seq=$cur_seq pid=$app_pid stage=moon error=$first_err" >&2
      cat "$diag_file" >&2
    fi
  fi
done
