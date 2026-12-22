#!/usr/bin/env bash
# End-to-end automated verifier for iOS Simulator hot reload preview (zero Python / zero npm).
# Supports --phase m01|m02|all (default: all).
set -euo pipefail

BASIS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASIS_ROOT"
export PATH="$HOME/.moon/bin:$PATH"

phase="all"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase)
      [[ $# -ge 2 && -n "$2" ]] || { echo "Usage: $0 [--phase m01|m02|all]" >&2; exit 2; }
      phase="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: $0 [--phase m01|m02|all]" >&2
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [[ "$phase" != "m01" && "$phase" != "m02" && "$phase" != "all" ]]; then
  echo "Unsupported --phase '$phase' (expected m01, m02, or all)" >&2
  exit 2
fi

if [[ $(uname -s) != Darwin ]]; then
  echo "scripts/test-ios-preview.sh requires macOS (Darwin)" >&2
  exit 1
fi

basis_tool() {
  bash "$BASIS_ROOT/scripts/basis-tool.sh" "$@"
}

# Pure base64 PNG fixtures (zero Python): 12x8 solid red PNG and 32x24 solid blue PNG.
PNG_12X8_B64="iVBORw0KGgoAAAANSUhEUgAAAAwAAAAICAIAAABChommAAAAFElEQVR4nGP4z8BAEmIY1TCqeAAAPmQBIY6r9aUAAAAASUVORK5CYII="
PNG_32X24_B64="iVBORw0KGgoAAAANSUhEUgAAACAAAAAYCAYAAACbU/80AAAAK0lEQVR4nO3OIQEAAAgDMMqQjPiEgBg3E/Ornr2kEhAQEBAQEBAQEBBIBx4MXlZqYWgdwAAAAABJRU5ErkJggg=="

verify_reload_invariants() {
  local expected_pid="$1"
  local got_pid="$2"
  local got_ok="$3"
  local got_cd="$4"
  local got_pc="$5"
  local got_dc="$6"
  local got_dyn="$7"
  local xcodebuild_cnt="$8"
  local install_cnt="$9"

  if [[ "$got_pid" != "$expected_pid" ]]; then
    echo "INVARIANT FAIL: PID changed (expected=$expected_pid got=$got_pid)" >&2
    return 1
  fi
  if [[ "$got_ok" != "true" && "$got_ok" != "1" ]]; then
    echo "INVARIANT FAIL: reload ok!=true (got=$got_ok)" >&2
    return 1
  fi
  if [[ "$got_cd" != "1" || "$got_pc" != "1" || "$got_dc" != "1" || "$got_dyn" != "1" ]]; then
    echo "INVARIANT FAIL: hygiene flags failed (clean_dispose=$got_cd pool_clean=$got_pc dlclose_ok=$got_dc is_dynamic=$got_dyn)" >&2
    return 1
  fi
  if [[ "$xcodebuild_cnt" -ne 0 || "$install_cnt" -ne 0 ]]; then
    echo "INVARIANT FAIL: hot reload invoked cold-start tools (xcodebuild=$xcodebuild_cnt simctl_install=$install_cnt)" >&2
    return 1
  fi
  return 0
}

verify_replay_invariants() {
  local min_replayed="$1"
  local got_replayed="$2"
  local min_skipped="$3"
  local max_skipped="$4"
  local got_skipped="$5"
  local min_scroll_y="$6"
  local got_scroll_y="$7"

  if [[ "$got_replayed" -lt "$min_replayed" ]]; then
    echo "REPLAY INVARIANT FAIL: replayed_events=$got_replayed < $min_replayed" >&2
    return 1
  fi
  if [[ "$got_skipped" -lt "$min_skipped" || "$got_skipped" -gt "$max_skipped" ]]; then
    echo "REPLAY INVARIANT FAIL: skipped_events=$got_skipped outside [$min_skipped, $max_skipped]" >&2
    return 1
  fi
  if ! awk -v actual="$got_scroll_y" -v minv="$min_scroll_y" 'BEGIN { exit !(actual + 0.0 >= minv + 0.0) }'; then
    echo "REPLAY INVARIANT FAIL: scroll offset_y=$got_scroll_y < $min_scroll_y" >&2
    return 1
  fi
  return 0
}

# Negative discrimination self-check: verifier MUST reject PID drift, nonzero xcodebuild, pool_clean=0, and replay regressions.
echo "==> [test-ios-preview] Running negative discrimination self-checks..."
if verify_reload_invariants 100 101 true 1 1 1 1 0 0 2>/dev/null; then
  echo "SELF-CHECK FAIL: verifier accepted forged PID drift" >&2
  exit 1
fi
if verify_reload_invariants 100 100 true 1 1 1 1 1 0 2>/dev/null; then
  echo "SELF-CHECK FAIL: verifier accepted forged nonzero xcodebuild count" >&2
  exit 1
fi
if verify_reload_invariants 100 100 true 1 0 1 1 0 0 2>/dev/null; then
  echo "SELF-CHECK FAIL: verifier accepted forged pool_clean=0" >&2
  exit 1
fi
if verify_reload_invariants 100 100 true 1 1 1 1 0 1 2>/dev/null; then
  echo "SELF-CHECK FAIL: verifier accepted forged nonzero simctl install count" >&2
  exit 1
fi
if verify_replay_invariants 4 0 0 0 0 150 180 2>/dev/null; then
  echo "SELF-CHECK FAIL: verifier accepted forged replayed_events=0" >&2
  exit 1
fi
if verify_replay_invariants 4 4 0 0 1 150 180 2>/dev/null; then
  echo "SELF-CHECK FAIL: verifier accepted forged unexpected skipped_events=1" >&2
  exit 1
fi
if verify_replay_invariants 4 4 0 0 0 150 10 2>/dev/null; then
  echo "SELF-CHECK FAIL: verifier accepted forged lost scroll offset_y=10" >&2
  exit 1
fi
echo "NEGATIVE_SELF_CHECK_OK rejected=7"

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/basis-ios-preview-test.XXXXXX")"
poison_bin="$tmp_root/poison_bin"
spy_dir="$tmp_root/spy"
preview_out="$tmp_root/preview_out"
ext_mod="$tmp_root/ext_app"
ext_assets="$ext_mod/assets"
explicit_assets="$tmp_root/explicit_assets"
custom_mbt="$tmp_root/custom_root.mbt"
preview_log="$tmp_root/preview.log"
preview_pid=""
test_bundle_id="lab.fluxion.basis.ui.previewtest"

# Capture snapshot of main repo _build/native/ before test so we prove zero pollution.
main_native_before=""
if [[ -d "$BASIS_ROOT/_build/native" ]]; then
  main_native_before="$(basis_tool watch-snapshot all "$BASIS_ROOT/_build/native" 2>/dev/null | cksum)"
fi

mkdir -p "$poison_bin" "$spy_dir" "$preview_out" "$ext_mod/src/ui_kit" "$ext_mod/src/app" "$ext_assets" "$explicit_assets"

# 1. Poison python3, python, npm so any invocation fails immediately with exit 99.
for forbidden in python3 python npm; do
  cat > "$poison_bin/$forbidden" <<EOF
#!/usr/bin/env bash
echo "FORBIDDEN DEPENDENCY INVOKED: $forbidden \$*" >&2
exit 99
EOF
  chmod +x "$poison_bin/$forbidden"
done

# 2. Spy wrappers for xcodebuild and xcrun (counting real invocations independently).
REAL_XCODEBUILD="$(command -v xcodebuild)"
REAL_XCRUN="$(command -v xcrun)"
: > "$spy_dir/xcodebuild.count"
: > "$spy_dir/simctl_install.count"

cat > "$poison_bin/xcodebuild" <<EOF
#!/usr/bin/env bash
echo 1 >> "$spy_dir/xcodebuild.count"
exec "$REAL_XCODEBUILD" "\$@"
EOF
chmod +x "$poison_bin/xcodebuild"

cat > "$poison_bin/xcrun" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "simctl" && "\${2:-}" == "install" ]]; then
  echo 1 >> "$spy_dir/simctl_install.count"
fi
exec "$REAL_XCRUN" "\$@"
EOF
chmod +x "$poison_bin/xcrun"

device="$("$REAL_XCRUN" simctl list -j devices available | basis_tool select-sim)"

cleanup() {
  if [[ -n "$preview_pid" ]]; then
    kill "$preview_pid" >/dev/null 2>&1 || true
    wait "$preview_pid" >/dev/null 2>&1 || true
    preview_pid=""
  fi
  "$REAL_XCRUN" simctl terminate "$device" "$test_bundle_id" >/dev/null 2>&1 || true
  "$REAL_XCRUN" simctl uninstall "$device" "$test_bundle_id" >/dev/null 2>&1 || true
  "$REAL_XCRUN" simctl terminate "$device" "lab.fluxion.basis.ui.previewm02" >/dev/null 2>&1 || true
  "$REAL_XCRUN" simctl uninstall "$device" "lab.fluxion.basis.ui.previewm02" >/dev/null 2>&1 || true
  chmod -R u+w "$ext_mod" 2>/dev/null || true
  chmod -R u+w "$tmp_root/m02_app" 2>/dev/null || true
  chmod -R u+w "$explicit_assets" 2>/dev/null || true
  rm -rf "$tmp_root"
}
trap cleanup EXIT

# Pre-build basis_tool outside poisoned PATH (wait: basis_tool itself doesn't need python anyway).
bash "$BASIS_ROOT/scripts/basis-tool.sh" now-ms >/dev/null

# Prepend poison+spy bin to PATH for ALL preview invocations below.
export PATH="$poison_bin:$HOME/.moon/bin:$PATH"

wait_for_log_line() {
  local pattern="$1"
  local timeout_sec="$2"
  local log_file="${3:-$preview_log}"
  local deadline=$(( $(date +%s) + timeout_sec ))
  while [[ "$(date +%s)" -le "$deadline" ]]; do
    if grep -q "$pattern" "$log_file" 2>/dev/null; then
      return 0
    fi
    if [[ -n "$preview_pid" ]] && ! kill -0 "$preview_pid" 2>/dev/null; then
      echo "preview-ios-ui.sh exited prematurely while waiting for '$pattern':" >&2
      cat "$log_file" >&2
      return 1
    fi
    sleep 0.1
  done
  echo "Timed out waiting for log pattern '$pattern':" >&2
  cat "$log_file" >&2
  return 1
}

send_dev_cmd() {
  local pdir="$1"
  local cseq="$2"
  shift 2
  local cmd_file="$pdir/cmd.txt"
  local cmd_tmp="$pdir/.cmd.tmp.$$"
  local resp_file="$pdir/cmd_resp.json"
  {
    printf 'cmd_seq=%s\n' "$cseq"
    for line in "$@"; do
      printf '%s\n' "$line"
    done
  } > "$cmd_tmp"
  mv -f "$cmd_tmp" "$cmd_file"
  local deadline=$(( $(date +%s) + 15 ))
  while [[ "$(date +%s)" -le "$deadline" ]]; do
    if [[ -f "$resp_file" ]]; then
      local got_seq
      got_seq="$(basis_tool ack-get "$resp_file" cmd_seq 2>/dev/null || true)"
      if [[ "$got_seq" == "$cseq" ]]; then
        return 0
      fi
    fi
    sleep 0.05
  done
  echo "Timed out waiting for cmd_resp.json cmd_seq=$cseq" >&2
  [[ -f "$resp_file" ]] && cat "$resp_file" >&2
  return 1
}

timings_ms=()
initial_pid=""
if [[ "$phase" == "m01" || "$phase" == "all" ]]; then

# 3. Verify unsafe asset:// paths and symlink escape staging are strictly rejected under poisoned PATH.
echo "==> [test-ios-preview] Verifying unsafe asset:// URI and symlink escape rejections..."
for bad_uri in \
  "asset://../secret.png" \
  "asset://sub/../../secret.png" \
  "asset:///abs.png" \
  'asset://sub\badge.png' \
  "asset://sub//badge.png" \
  "asset://./badge.png" \
  "asset://badge.png/" \
  "asset://"; do
  if bash "$BASIS_ROOT/scripts/preview-ios-ui.sh" --expect-asset "$bad_uri" --out "$tmp_root/bad_uri_out" --no-open >/dev/null 2>&1; then
    echo "FAIL: preview-ios-ui.sh accepted unsafe --expect-asset '$bad_uri'" >&2
    exit 1
  fi
done

escape_assets="$tmp_root/escape_assets"
mkdir -p "$escape_assets"
printf '%s' "$PNG_12X8_B64" | base64 -d > "$tmp_root/outside_secret.png"
ln -s "$tmp_root/outside_secret.png" "$escape_assets/escape.png"
if basis_tool stage-assets "$escape_assets" "$tmp_root/escape_staged" >/dev/null 2>&1; then
  echo "FAIL: stage-assets accepted escaping symlink!" >&2
  exit 1
fi
echo "UNSAFE_ASSET_GUARD_OK"

# 4. Write realistic read-only multi-package external MoonBit module (app + ui_kit + default assets/).
cat > "$ext_mod/moon.mod" <<'EOF'
name = "demo/preview_ext"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/layout@0.1.0",
}
EOF

cat > "$ext_mod/src/ui_kit/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
}
EOF

cat > "$ext_mod/src/app/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/basis/ui_wire",
  "fluxionlab/layout",
  "demo/preview_ext/ui_kit",
}
EOF

write_ext_version() {
  local label_text="$1"
  local bg_rgb="$2"
  local btn_text="$3"
  chmod -R u+w "$ext_mod" 2>/dev/null || true
  cat > "$ext_mod/src/ui_kit/theme.mbt" <<EOF
///|
pub fn banner_title() -> String {
  "$label_text"
}

///|
pub fn banner_bg() -> @ui.Color {
  @ui.Color::rgb($bg_rgb)
}
EOF
  cat > "$ext_mod/src/app/root.mbt" <<EOF
///|
pub fn preview_root(ctx : @ui.ViewCtx) -> Unit {
  @ui.column(ctx)
  ..style(
    @layout.flex_column()
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
  )
  ..background(@ui_kit.banner_bg())
  ..a11y(role=@ui_wire.A11yRole::Group, label="root_col")
  ..children(c => {
    @ui.static_text(c, @ui_kit.banner_title())
    ..font_size(20.0)
    ..a11y(role=@ui_wire.A11yRole::Text, label="title_text")
    .mount()
    @ui.static_button(c, "$btn_text")
    ..a11y(role=@ui_wire.A11yRole::Button, label="action_btn")
    .mount()
    @ui.image(c, "asset://badge.png")
    ..style(@layout.flex_column().with_size(@layout.px(64.0), @layout.px(48.0)))
    ..a11y(role=@ui_wire.A11yRole::Image, label="badge_img")
    .mount()
  })
  .mount()
}
EOF
  chmod -R a-w "$ext_mod"
}

# Write initial PNG asset (12x8) inside <external-mod>/assets/ (auto-mounted without --assets-dir).
printf '%s' "$PNG_12X8_B64" | base64 -d > "$ext_assets/badge.png"
write_ext_version "ExtV1" "29, 78, 216" "BtnV1"

# Verify read-only chmod succeeded.
if touch "$ext_mod/.should_fail" 2>/dev/null; then
  rm -f "$ext_mod/.should_fail"
  echo "FAIL: external module is not read-only" >&2
  exit 1
fi

# 5. Launch preview-ios-ui.sh --external-mod ... --watch --no-open (auto-mounts <ext_mod>/assets).
echo "==> [test-ios-preview] Launching read-only external multi-package module under poisoned python3/npm PATH..."
bash "$BASIS_ROOT/scripts/preview-ios-ui.sh" \
  --external-mod "$ext_mod" \
  --entry-pkg "demo/preview_ext/app" \
  --entry-fn "preview_root" \
  --expect-asset "asset://badge.png" \
  --bundle-id "$test_bundle_id" \
  --app-name "PreviewExt" \
  --device "$device" \
  --out "$preview_out" \
  --debounce-ms 80 \
  --watch \
  --no-open > "$preview_log" 2>&1 &
preview_pid=$!

wait_for_log_line "^PREVIEW_READY " 90
ready_line="$(grep -m1 "^PREVIEW_READY " "$preview_log")"
echo "$ready_line"

initial_pid="$(printf '%s\n' "$ready_line" | sed -n 's/.*pid=\([0-9]*\).*/\1/p')"
preview_dir="$(printf '%s\n' "$ready_line" | sed -n 's/.*preview_dir=\([^ ]*\).*/\1/p')"
ack_path="$(printf '%s\n' "$ready_line" | sed -n 's/.*ack=\([^ ]*\).*/\1/p')"
sim_stdout="$(printf '%s\n' "$ready_line" | sed -n 's/.*sim_stdout=\([^ ]*\).*/\1/p')"

ready_seq="$(printf '%s\n' "$ready_line" | sed -n 's/.*seq=\([0-9]*\).*/\1/p')"
[[ -n "$initial_pid" && "$initial_pid" -gt 0 ]] || { echo "Invalid initial PID" >&2; exit 1; }
[[ -f "$ack_path" && -d "$preview_dir" ]] || { echo "Missing ack/preview_dir" >&2; exit 1; }
if [[ "$ready_seq" != "0" ]]; then
  echo "FAIL: initial external module codegen failed (expected seq=0, got seq=$ready_seq):" >&2
  cat "$preview_log" >&2
  exit 1
fi

# Verify initial UIKit view tree & auto-mounted 12x8 asset decode.
basis_tool ack-node-has "$ack_path" "title_text" "text" "ExtV1" >/dev/null
basis_tool ack-node-has "$ack_path" "action_btn" "text" "BtnV1" >/dev/null
basis_tool ack-node-has "$ack_path" "root_col" "bg" "#1d4ed8ff" >/dev/null

deadline_img=$(( $(date +%s) + 15 ))
while [[ "$(date +%s)" -le "$deadline_img" ]]; do
  if grep -Fq "BASIS_UI_IOS_ASSET_LOADED source=asset://badge.png width=12 height=8" "$sim_stdout" 2>/dev/null; then
    break
  fi
  sleep 0.1
done
if ! grep -Fq "BASIS_UI_IOS_ASSET_LOADED source=asset://badge.png width=12 height=8" "$sim_stdout" 2>/dev/null; then
  echo "FAIL: initial auto-mounted 12x8 badge.png did not decode!" >&2
  cat "$sim_stdout" >&2
  exit 1
fi
echo "INITIAL_MOUNT_OK pid=$initial_pid text=ExtV1 bg=#1d4ed8ff asset=12x8"

# Record cold-start spy counts, then RESET counters for the hot-reload phase.
cold_xcodebuild="$(wc -l < "$spy_dir/xcodebuild.count" | tr -d '[:space:]')"
cold_install="$(wc -l < "$spy_dir/simctl_install.count" | tr -d '[:space:]')"
echo "COLD_START_COUNTS xcodebuild=$cold_xcodebuild simctl_install=$cold_install"
: > "$spy_dir/xcodebuild.count"
: > "$spy_dir/simctl_install.count"

# 6. Phase A: Source style & text hot modify (v2).
echo "==> [test-ios-preview] Phase A: Source style/text hot reload..."
write_ext_version "ExtV2" "5, 150, 105" "BtnV2"
wait_for_log_line "^PREVIEW_RELOAD_OK seq=1 " 30
reload_line_1="$(grep -m1 "^PREVIEW_RELOAD_OK seq=1 " "$preview_log")"
echo "$reload_line_1"

hot_xb="$(wc -l < "$spy_dir/xcodebuild.count" | tr -d '[:space:]')"
hot_inst="$(wc -l < "$spy_dir/simctl_install.count" | tr -d '[:space:]')"
verify_reload_invariants \
  "$initial_pid" \
  "$(basis_tool ack-get "$ack_path" pid)" \
  "$(basis_tool ack-get "$ack_path" ok)" \
  "$(basis_tool ack-get "$ack_path" clean_dispose)" \
  "$(basis_tool ack-get "$ack_path" pool_clean)" \
  "$(basis_tool ack-get "$ack_path" dlclose_ok)" \
  "$(basis_tool ack-get "$ack_path" is_dynamic)" \
  "$hot_xb" "$hot_inst"
basis_tool ack-node-has "$ack_path" "title_text" "text" "ExtV2" >/dev/null
basis_tool ack-node-has "$ack_path" "action_btn" "text" "BtnV2" >/dev/null
basis_tool ack-node-has "$ack_path" "root_col" "bg" "#059669ff" >/dev/null

# 7. Phase B: Compile error injection & automatic recovery.
echo "==> [test-ios-preview] Phase B: Compile error injection and recovery..."
chmod -R u+w "$ext_mod"
printf 'pub fn broken( -> { @@@\n' > "$ext_mod/src/ui_kit/theme.mbt"
chmod -R a-w "$ext_mod"
wait_for_log_line "^PREVIEW_RELOAD_ERROR seq=2 " 30
err_line="$(grep -m1 "^PREVIEW_RELOAD_ERROR seq=2 " "$preview_log")"
echo "$err_line"
if [[ "$(basis_tool ack-get "$ack_path" pid)" != "$initial_pid" ]]; then
  echo "FAIL: PID changed during compile error!" >&2
  exit 1
fi
if [[ "$(basis_tool ack-get "$ack_path" ok)" != "false" ]]; then
  echo "FAIL: expected ack ok=false during compile error" >&2
  exit 1
fi
err_msg="$(basis_tool ack-get "$ack_path" error)"
[[ -n "$err_msg" ]] || { echo "FAIL: empty error message in ack.json" >&2; exit 1; }
# Existing live UI stays intact during compile error.
basis_tool ack-node-has "$ack_path" "title_text" "text" "ExtV2" >/dev/null

write_ext_version "ExtRecovered" "124, 58, 237" "BtnRecovered"
wait_for_log_line "^PREVIEW_RELOAD_OK seq=3 " 30
echo "$(grep -m1 "^PREVIEW_RELOAD_OK seq=3 " "$preview_log")"
hot_xb="$(wc -l < "$spy_dir/xcodebuild.count" | tr -d '[:space:]')"
hot_inst="$(wc -l < "$spy_dir/simctl_install.count" | tr -d '[:space:]')"
verify_reload_invariants \
  "$initial_pid" \
  "$(basis_tool ack-get "$ack_path" pid)" \
  "$(basis_tool ack-get "$ack_path" ok)" \
  "$(basis_tool ack-get "$ack_path" clean_dispose)" \
  "$(basis_tool ack-get "$ack_path" pool_clean)" \
  "$(basis_tool ack-get "$ack_path" dlclose_ok)" \
  "$(basis_tool ack-get "$ack_path" is_dynamic)" \
  "$hot_xb" "$hot_inst"
basis_tool ack-node-has "$ack_path" "title_text" "text" "ExtRecovered" >/dev/null
basis_tool ack-node-has "$ack_path" "root_col" "bg" "#7c3aedff" >/dev/null

# 8. Phase C: assets/ PNG replacement (12x8 -> 32x24) with zero recompile.
echo "==> [test-ios-preview] Phase C: Live assets/ PNG replacement..."
chmod -R u+w "$ext_mod"
printf '%s' "$PNG_32X24_B64" | base64 -d > "$ext_assets/badge.png.tmp"
mv -f "$ext_assets/badge.png.tmp" "$ext_assets/badge.png"
chmod -R a-w "$ext_mod"
wait_for_log_line "^PREVIEW_ASSETS_OK assets_seq=1 " 30
echo "$(grep -m1 "^PREVIEW_ASSETS_OK assets_seq=1 " "$preview_log")"

deadline_img2=$(( $(date +%s) + 15 ))
while [[ "$(date +%s)" -le "$deadline_img2" ]]; do
  if grep -Fq "BASIS_UI_IOS_ASSET_LOADED source=asset://badge.png width=32 height=24" "$sim_stdout" 2>/dev/null; then
    break
  fi
  sleep 0.1
done
if ! grep -Fq "BASIS_UI_IOS_ASSET_LOADED source=asset://badge.png width=32 height=24" "$sim_stdout" 2>/dev/null; then
  echo "FAIL: updated 32x24 badge.png did not decode!" >&2
  cat "$sim_stdout" >&2
  exit 1
fi
[[ "$(basis_tool ack-get "$ack_path" pid)" == "$initial_pid" ]] || { echo "FAIL: PID changed on asset reload" >&2; exit 1; }
[[ "$(basis_tool ack-get "$ack_path" reloaded_assets)" -ge 1 ]] || { echo "FAIL: reloaded_assets < 1" >&2; exit 1; }

# Trigger a second asset update to verify old assets_v1/ cleanup (N-02).
chmod -R u+w "$ext_mod"
printf '%s' "$PNG_12X8_B64" | base64 -d > "$ext_assets/badge.png.tmp"
mv -f "$ext_assets/badge.png.tmp" "$ext_assets/badge.png"
chmod -R a-w "$ext_mod"
wait_for_log_line "^PREVIEW_ASSETS_OK assets_seq=2 " 30
if [[ -d "$preview_dir/assets_v1" ]]; then
  echo "FAIL: stale container directory assets_v1 was not cleaned up!" >&2
  exit 1
fi
echo "ASSETS_CLEANUP_OK assets_v1_removed=1"

# 9. Phase D: 10 consecutive hot-reload cycles verifying PID constancy, clean_dispose, pool_clean, dlclose_ok, dylib cleanup & timing.
echo "==> [test-ios-preview] Phase D: 10 consecutive hot-reload rounds..."
timings_ms=()
next_expected_seq=4
for round in 1 2 3 4 5 6 7 8 9 10; do
  if (( round % 2 == 1 )); then
    color="15, 118, 110"
    color_hex="#0f766eff"
  else
    color="185, 28, 28"
    color_hex="#b91c1cff"
  fi
  label="Round_${round}"
  write_ext_version "$label" "$color" "Tap_${round}"
  wait_for_log_line "^PREVIEW_RELOAD_OK seq=${next_expected_seq} " 30
  rline="$(grep -m1 "^PREVIEW_RELOAD_OK seq=${next_expected_seq} " "$preview_log")"
  echo "$rline"
  t_ms="$(printf '%s\n' "$rline" | sed -n 's/.*total_ms=\([0-9]*\).*/\1/p')"
  timings_ms+=("$t_ms")

  hot_xb="$(wc -l < "$spy_dir/xcodebuild.count" | tr -d '[:space:]')"
  hot_inst="$(wc -l < "$spy_dir/simctl_install.count" | tr -d '[:space:]')"
  verify_reload_invariants \
    "$initial_pid" \
    "$(basis_tool ack-get "$ack_path" pid)" \
    "$(basis_tool ack-get "$ack_path" ok)" \
    "$(basis_tool ack-get "$ack_path" clean_dispose)" \
    "$(basis_tool ack-get "$ack_path" pool_clean)" \
    "$(basis_tool ack-get "$ack_path" dlclose_ok)" \
    "$(basis_tool ack-get "$ack_path" is_dynamic)" \
    "$hot_xb" "$hot_inst"
  basis_tool ack-node-has "$ack_path" "title_text" "text" "$label" >/dev/null
  basis_tool ack-node-has "$ack_path" "root_col" "bg" "$color_hex" >/dev/null
  next_expected_seq=$((next_expected_seq + 1))
done

# Verify old .dylib files were cleaned up inside container (at most 1 current dylib remains).
dylib_count="$(find "$preview_dir" -maxdepth 1 -name 'app_v*.dylib' | wc -l | tr -d '[:space:]')"
if [[ "$dylib_count" -ne 1 ]]; then
  echo "FAIL: expected exactly 1 live .dylib in container after cleanup, got $dylib_count:" >&2
  ls -la "$preview_dir" >&2
  exit 1
fi
echo "DYLIB_CLEANUP_OK remaining=$dylib_count"

# Stop the --watch process cleanly.
kill "$preview_pid" >/dev/null 2>&1 || true
wait "$preview_pid" >/dev/null 2>&1 || true
preview_pid=""

# 10. Verify explicit --assets-dir override takes precedence over <external-mod>/assets (no watch).
echo "==> [test-ios-preview] Verifying explicit --assets-dir override and zero caller mutation..."
printf '%s' "$PNG_32X24_B64" | base64 -d > "$explicit_assets/badge.png"
override_out="$tmp_root/override_out"
override_log="$tmp_root/override.log"
bash "$BASIS_ROOT/scripts/preview-ios-ui.sh" \
  --external-mod "$ext_mod" \
  --entry-pkg "demo/preview_ext/app" \
  --entry-fn "preview_root" \
  --assets-dir "$explicit_assets" \
  --expect-asset "asset://badge.png" \
  --bundle-id "$test_bundle_id" \
  --app-name "PreviewOverride" \
  --device "$device" \
  --out "$override_out" \
  --no-open > "$override_log" 2>&1
if ! grep -Fq "from $explicit_assets" "$override_log"; then
  echo "FAIL: explicit --assets-dir was not used!" >&2
  cat "$override_log" >&2
  exit 1
fi
echo "EXPLICIT_ASSETS_OVERRIDE_OK"

# 11. Verify --custom <mbt-file> <fn-name> single-file mode leaves caller file untouched.
echo "==> [test-ios-preview] Verifying --custom single-file mode..."
cat > "$custom_mbt" <<'EOF'
///|
pub fn single_preview_root(ctx : @ui.ViewCtx) -> Unit {
  @ui.column(ctx)
  ..a11y(role=@ui_wire.A11yRole::Group, label="custom_col")
  ..children(c => {
    @ui.static_text(c, "CustomSingleV1")
    ..a11y(role=@ui_wire.A11yRole::Text, label="custom_text")
    .mount()
  })
  .mount()
}
EOF
custom_before="$(cksum "$custom_mbt")"
custom_out="$tmp_root/custom_out"
custom_log="$tmp_root/custom.log"
bash "$BASIS_ROOT/scripts/preview-ios-ui.sh" \
  --custom "$custom_mbt" "single_preview_root" \
  --bundle-id "$test_bundle_id" \
  --app-name "PreviewCustom" \
  --device "$device" \
  --out "$custom_out" \
  --no-open > "$custom_log" 2>&1
custom_after="$(cksum "$custom_mbt")"
[[ "$custom_before" == "$custom_after" ]] || { echo "FAIL: --custom modified caller file!" >&2; exit 1; }
custom_ack="$(sed -n 's/.*ack=\([^ ]*\).*/\1/p' "$custom_log" | head -n 1)"
basis_tool ack-node-has "$custom_ack" "custom_text" "text" "CustomSingleV1" >/dev/null
echo "CUSTOM_MODE_OK caller_untouched=1"

# Print M-01 reload timing summary (median and max).
sorted_ms=($(printf '%s\n' "${timings_ms[@]}" | sort -n))
median_ms="${sorted_ms[4]}"
max_ms="${sorted_ms[9]}"
min_ms="${sorted_ms[0]}"
echo "RELOAD_TIMINGS_MS samples=[${timings_ms[*]}] min=${min_ms}ms median=${median_ms}ms max=${max_ms}ms"
echo "M01_PASS pid=$initial_pid rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 median_ms=${median_ms} max_ms=${max_ms}"

fi # end phase m01|all

if [[ "$phase" == "m02" || "$phase" == "all" ]]; then
echo "==> [test-ios-preview] Starting M-02 composite deep-state replay verification..."
m02_mod="$tmp_root/m02_app"
m02_assets="$m02_mod/assets"
m02_out="$tmp_root/m02_out"
m02_log="$tmp_root/m02.log"
m02_bundle_id="lab.fluxion.basis.ui.previewm02"
mkdir -p "$m02_mod/src/ui_kit" "$m02_mod/src/app" "$m02_assets" "$m02_out"
printf '%s' "$PNG_12X8_B64" | base64 -d > "$m02_assets/badge.png"

cat > "$m02_mod/moon.mod" <<'EOF'
name = "demo/preview_m02"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/layout@0.1.0",
}
EOF

cat > "$m02_mod/src/ui_kit/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
}
EOF

cat > "$m02_mod/src/app/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/basis/ui_wire",
  "fluxionlab/layout",
  "demo/preview_m02/ui_kit",
}
EOF

write_m02_version() {
  local detail_title="$1"
  local detail_bg="$2"
  local sheet_btn_text="$3"
  local add_drift_spacer="$4"
  local include_note_input="$5"
  chmod -R u+w "$m02_mod" 2>/dev/null || true
  cat > "$m02_mod/src/ui_kit/theme.mbt" <<EOF
///|
pub fn detail_banner_title() -> String {
  "$detail_title"
}

///|
pub fn detail_banner_bg() -> @ui.Color {
  @ui.Color::rgb($detail_bg)
}
EOF

  local spacer_code=""
  if [[ "$add_drift_spacer" == "1" ]]; then
    spacer_code='    @ui.static_text(home_ctx, "DriftSpacer")
    ..font_size(12.0)
    ..a11y(role=@ui_wire.A11yRole::Text, label="drift_spacer")
    .mount()'
  fi

  local note_atom_code=""
  local note_code=""
  if [[ "$include_note_input" == "1" ]]; then
    note_atom_code='  let note_text = ctx.atom("")'
    note_code='        @ui.text_field(sc)
        ..placeholder("Enter note")
        ..on_change(v => note_text.set(v))
        ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.px(44.0)))
        ..a11y(role=@ui_wire.A11yRole::TextField, label="note_input")
        .mount()
        @ui.text(sc, () => "Echo: " + note_text.get())
        ..font_size(15.0)
        ..a11y(role=@ui_wire.A11yRole::Text, label="note_echo")
        .mount()'
  fi

  cat > "$m02_mod/src/app/root.mbt" <<EOF
///|
pub fn m02_preview_root(ctx : @ui.ViewCtx) -> Unit {
  let nav_ctrl = @ui.NavController::new()
  let sheet_ctrl = @ui.BottomSheetController::new()
$note_atom_code

  @ui.stack(ctx)
  ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
  ..a11y(role=@ui_wire.A11yRole::Group, label="m02_root_stack")
  ..children(st => {
    @ui.navigation_stack(
      st,
      controller=nav_ctrl,
      root_key="home",
      root=home_ctx => {
        @ui.column(home_ctx)
        ..style(
          @layout.flex_column()
          .with_size(@layout.percent(1.0), @layout.percent(1.0))
          .with_padding(@layout.edges_uniform(16.0))
          .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
        )
        ..a11y(role=@ui_wire.A11yRole::Group, label="home_col")
        ..children(home_ctx => {
$spacer_code
          @ui.static_text(home_ctx, "HomeScreen")
          ..font_size(20.0)
          ..a11y(role=@ui_wire.A11yRole::Text, label="home_title")
          .mount()
          @ui.image(home_ctx, "asset://badge.png")
          ..style(@layout.flex_column().with_size(@layout.px(48.0), @layout.px(32.0)))
          ..a11y(role=@ui_wire.A11yRole::Image, label="home_badge")
          .mount()
          @ui.static_button(home_ctx, "Open Detail")
          ..on_press(() => {
            let _ = nav_ctrl.push("detail", detail_ctx => {
              @ui.column(detail_ctx)
              ..style(
                @layout.flex_column()
                .with_size(@layout.percent(1.0), @layout.percent(1.0))
                .with_padding(@layout.edges_uniform(16.0))
                .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
              )
              ..background(@ui_kit.detail_banner_bg())
              ..a11y(role=@ui_wire.A11yRole::Group, label="detail_col")
              ..children(dc => {
                @ui.static_text(dc, @ui_kit.detail_banner_title())
                ..font_size(22.0)
                ..a11y(role=@ui_wire.A11yRole::Text, label="detail_title")
                .mount()
                @ui.image(dc, "asset://badge.png")
                ..style(@layout.flex_column().with_size(@layout.px(64.0), @layout.px(48.0)))
                ..a11y(role=@ui_wire.A11yRole::Image, label="detail_badge")
                .mount()
                @ui.static_button(dc, "Open Sheet")
                ..on_press(() => {
                  let _ = sheet_ctrl.open(sheet_ctx => {
                    @ui.column(sheet_ctx)
                    ..style(
                      @layout.flex_column()
                      .with_size(@layout.percent(1.0), @layout.px(260.0))
                      .with_padding(@layout.edges_uniform(16.0))
                      .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
                    )
                    ..a11y(role=@ui_wire.A11yRole::Group, label="sheet_col")
                    ..children(sc => {
                      @ui.static_text(sc, "SheetPanel")
                      ..font_size(18.0)
                      ..a11y(role=@ui_wire.A11yRole::Text, label="sheet_title")
                      .mount()
$note_code
                      @ui.static_button(sc, "$sheet_btn_text")
                      ..a11y(role=@ui_wire.A11yRole::Button, label="sheet_btn")
                      .mount()
                    })
                    .mount()
                  }, key="detail-sheet")
                })
                ..a11y(role=@ui_wire.A11yRole::Button, label="open_sheet_btn")
                .mount()
                @ui.scroll_view(dc)
                ..vertical(true)
                ..horizontal(false)
                ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.px(320.0)))
                ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="detail_scroll")
                ..children(svc => {
                  @ui.column(svc)
                  ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.px(960.0)))
                  ..a11y(role=@ui_wire.A11yRole::Group, label="scroll_inner")
                  ..children(ic => {
                    for i = 0; i < 12; i = i + 1 {
                      @ui.static_text(ic, "Row_" + i.to_string())
                      ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.px(72.0)))
                      ..a11y(role=@ui_wire.A11yRole::Text, label="scroll_row_" + i.to_string())
                      .mount()
                    }
                  })
                  .mount()
                })
                .mount()
              })
              .mount()
            })
          })
          ..a11y(role=@ui_wire.A11yRole::Button, label="push_detail_btn")
          .mount()
        })
        .mount()
      },
    )
    ..a11y(role=@ui_wire.A11yRole::Group, label="m02_nav")
    .mount()
    @ui.bottom_sheet(st, controller=sheet_ctrl)
    ..a11y(role=@ui_wire.A11yRole::Sheet, label="detail_sheet")
    .mount()
  })
  .mount()
}
EOF
  chmod -R a-w "$m02_mod"
}

write_m02_version "DetailV1" "29, 78, 216" "SheetBtnV1" "0" "1"

: > "$spy_dir/xcodebuild.count"
: > "$spy_dir/simctl_install.count"

bash "$BASIS_ROOT/scripts/preview-ios-ui.sh" \
  --external-mod "$m02_mod" \
  --entry-pkg "demo/preview_m02/app" \
  --entry-fn "m02_preview_root" \
  --expect-asset "asset://badge.png" \
  --bundle-id "$m02_bundle_id" \
  --app-name "PreviewM02" \
  --device "$device" \
  --out "$m02_out" \
  --debounce-ms 80 \
  --watch \
  --no-open > "$m02_log" 2>&1 &
preview_pid=$!

wait_for_log_line "^PREVIEW_READY " 90 "$m02_log"
m02_ready="$(grep -m1 "^PREVIEW_READY " "$m02_log")"
echo "$m02_ready"
m02_pid="$(printf '%s\n' "$m02_ready" | sed -n 's/.*pid=\([0-9]*\).*/\1/p')"
m02_pdir="$(printf '%s\n' "$m02_ready" | sed -n 's/.*preview_dir=\([^ ]*\).*/\1/p')"
m02_ack="$(printf '%s\n' "$m02_ready" | sed -n 's/.*ack=\([^ ]*\).*/\1/p')"
m02_stdout="$(printf '%s\n' "$m02_ready" | sed -n 's/.*sim_stdout=\([^ ]*\).*/\1/p')"
m02_resp="$m02_pdir/cmd_resp.json"

# Reset spy counters before composite interaction & hot reload.
: > "$spy_dir/xcodebuild.count"
: > "$spy_dir/simctl_install.count"

basis_tool ack-node-has "$m02_ack" "home_title" "text" "HomeScreen" >/dev/null
basis_tool ack-node-missing "$m02_ack" "detail_title" >/dev/null

# Drive composite deep interaction: Push Detail -> Scroll -> Open Sheet -> Type Text.
echo "==> [test-ios-preview] M-02: Driving composite deep interaction..."
send_dev_cmd "$m02_pdir" 1 "action=press" "label=push_detail_btn"
basis_tool ack-node-has "$m02_resp" "detail_title" "text" "DetailV1" >/dev/null
basis_tool ack-node-has "$m02_resp" "detail_col" "bg" "#1d4ed8ff" >/dev/null

send_dev_cmd "$m02_pdir" 2 "action=scroll" "label=detail_scroll" "offset_x=0" "offset_y=180"
sc_y1="$(basis_tool ack-node-get "$m02_resp" "detail_scroll" "offset_y")"
awk -v y="$sc_y1" 'BEGIN { exit !(y + 0.0 >= 175.0) }' || { echo "FAIL: initial scroll offset_y=$sc_y1 < 175" >&2; exit 1; }

send_dev_cmd "$m02_pdir" 3 "action=press" "label=open_sheet_btn"
basis_tool ack-node-has "$m02_resp" "detail_sheet" "sheet_open" "true" >/dev/null
basis_tool ack-node-has "$m02_resp" "sheet_btn" "text" "SheetBtnV1" >/dev/null

send_dev_cmd "$m02_pdir" 4 "action=text_input" "label=note_input" "text=DeepHello42" "focused=1"
basis_tool ack-node-has "$m02_resp" "note_input" "text" "DeepHello42" >/dev/null
basis_tool ack-node-has "$m02_resp" "note_echo" "text" "Echo: DeepHello42" >/dev/null

rec_before="$(basis_tool ack-get "$m02_resp" recorded_events)"
[[ "$rec_before" -ge 4 ]] || { echo "FAIL: expected recorded_events >= 4, got $rec_before" >&2; exit 1; }
echo "M02_INTERACTION_OK recorded_events=$rec_before scroll_y=$sc_y1 text=DeepHello42"

# Hot Reload #1: style/text change + leading DriftSpacer (viewId drift fallback!) + preserve deep state.
echo "==> [test-ios-preview] M-02: Hot Reload #1 (style/text + viewId drift + deep state preservation)..."
write_m02_version "DetailV2" "5, 150, 105" "SheetBtnV2" "1" "1"
wait_for_log_line "^PREVIEW_RELOAD_OK seq=1 " 30 "$m02_log"
echo "$(grep -m1 "^PREVIEW_RELOAD_OK seq=1 " "$m02_log")"

hot_xb="$(wc -l < "$spy_dir/xcodebuild.count" | tr -d '[:space:]')"
hot_inst="$(wc -l < "$spy_dir/simctl_install.count" | tr -d '[:space:]')"
verify_reload_invariants \
  "$m02_pid" \
  "$(basis_tool ack-get "$m02_ack" pid)" \
  "$(basis_tool ack-get "$m02_ack" ok)" \
  "$(basis_tool ack-get "$m02_ack" clean_dispose)" \
  "$(basis_tool ack-get "$m02_ack" pool_clean)" \
  "$(basis_tool ack-get "$m02_ack" dlclose_ok)" \
  "$(basis_tool ack-get "$m02_ack" is_dynamic)" \
  "$hot_xb" "$hot_inst"

r1_replayed="$(basis_tool ack-get "$m02_ack" replayed_events)"
r1_skipped="$(basis_tool ack-get "$m02_ack" skipped_events)"
r1_fallback="$(basis_tool ack-get "$m02_ack" fallback_matches)"
r1_scroll="$(basis_tool ack-node-get "$m02_ack" "detail_scroll" "offset_y")"
verify_replay_invariants 4 "$r1_replayed" 0 0 "$r1_skipped" 175 "$r1_scroll"
[[ "$r1_fallback" -ge 1 ]] || { echo "FAIL: expected fallback_matches >= 1 after viewId drift, got $r1_fallback" >&2; exit 1; }

basis_tool ack-node-has "$m02_ack" "detail_title" "text" "DetailV2" >/dev/null
basis_tool ack-node-has "$m02_ack" "detail_col" "bg" "#059669ff" >/dev/null
basis_tool ack-node-has "$m02_ack" "detail_sheet" "sheet_open" "true" >/dev/null
basis_tool ack-node-has "$m02_ack" "sheet_btn" "text" "SheetBtnV2" >/dev/null
basis_tool ack-node-has "$m02_ack" "note_input" "text" "DeepHello42" >/dev/null
basis_tool ack-node-has "$m02_ack" "note_echo" "text" "Echo: DeepHello42" >/dev/null

# Verify async asset:// image loaded at least twice (initial + after hot reload deep state replay).
asset_loads="$(grep -c "BASIS_UI_IOS_ASSET_LOADED source=asset://badge.png width=12 height=8" "$m02_stdout" || true)"
if [[ "$asset_loads" -lt 2 ]]; then
  deadline_m02_img=$(( $(date +%s) + 10 ))
  while [[ "$(date +%s)" -le "$deadline_m02_img" ]]; do
    asset_loads="$(grep -c "BASIS_UI_IOS_ASSET_LOADED source=asset://badge.png width=12 height=8" "$m02_stdout" || true)"
    [[ "$asset_loads" -ge 2 ]] && break
    sleep 0.1
  done
fi
[[ "$asset_loads" -ge 2 ]] || { echo "FAIL: expected >=2 asset loads across hot reload, got $asset_loads" >&2; cat "$m02_stdout" >&2; exit 1; }
echo "M02_RELOAD_PRESERVE_OK replayed=$r1_replayed skipped=$r1_skipped fallback=$r1_fallback scroll_y=$r1_scroll asset_loads=$asset_loads"

# Hot Reload #2: deleted node tolerance (remove note_input & note_echo).
echo "==> [test-ios-preview] M-02: Hot Reload #2 (deleted node tolerance)..."
write_m02_version "DetailV3" "124, 58, 237" "SheetBtnV3" "1" "0"
wait_for_log_line "^PREVIEW_RELOAD_OK seq=2 " 30 "$m02_log"
echo "$(grep -m1 "^PREVIEW_RELOAD_OK seq=2 " "$m02_log")"

hot_xb="$(wc -l < "$spy_dir/xcodebuild.count" | tr -d '[:space:]')"
hot_inst="$(wc -l < "$spy_dir/simctl_install.count" | tr -d '[:space:]')"
verify_reload_invariants \
  "$m02_pid" \
  "$(basis_tool ack-get "$m02_ack" pid)" \
  "$(basis_tool ack-get "$m02_ack" ok)" \
  "$(basis_tool ack-get "$m02_ack" clean_dispose)" \
  "$(basis_tool ack-get "$m02_ack" pool_clean)" \
  "$(basis_tool ack-get "$m02_ack" dlclose_ok)" \
  "$(basis_tool ack-get "$m02_ack" is_dynamic)" \
  "$hot_xb" "$hot_inst"

r2_replayed="$(basis_tool ack-get "$m02_ack" replayed_events)"
r2_skipped="$(basis_tool ack-get "$m02_ack" skipped_events)"
r2_scroll="$(basis_tool ack-node-get "$m02_ack" "detail_scroll" "offset_y")"
verify_replay_invariants 3 "$r2_replayed" 1 8 "$r2_skipped" 175 "$r2_scroll"
basis_tool ack-node-has "$m02_ack" "detail_title" "text" "DetailV3" >/dev/null
basis_tool ack-node-has "$m02_ack" "detail_sheet" "sheet_open" "true" >/dev/null
basis_tool ack-node-has "$m02_ack" "sheet_btn" "text" "SheetBtnV3" >/dev/null
basis_tool ack-node-missing "$m02_ack" "note_input" >/dev/null
echo "M02_DELETED_NODE_TOLERANCE_OK replayed=$r2_replayed skipped=$r2_skipped"

# Reset to root via dev command mailbox.
echo "==> [test-ios-preview] M-02: Resetting state back to root..."
send_dev_cmd "$m02_pdir" 5 "action=reset_state"
[[ "$(basis_tool ack-get "$m02_resp" ok)" == "true" ]] || { echo "FAIL: reset_state returned ok!=true" >&2; exit 1; }
[[ "$(basis_tool ack-get "$m02_resp" pid)" == "$m02_pid" ]] || { echo "FAIL: PID changed on reset_state" >&2; exit 1; }
[[ "$(basis_tool ack-get "$m02_resp" recorded_events)" == "0" ]] || { echo "FAIL: recorded_events != 0 after reset" >&2; exit 1; }
basis_tool ack-node-has "$m02_resp" "home_title" "text" "HomeScreen" >/dev/null
basis_tool ack-node-missing "$m02_resp" "detail_title" >/dev/null

# Hot Reload #3 after reset: confirm ZERO events replay and app stays on root screen.
write_m02_version "DetailV4" "15, 118, 110" "SheetBtnV4" "1" "0"
wait_for_log_line "^PREVIEW_RELOAD_OK seq=3 " 30 "$m02_log"
[[ "$(basis_tool ack-get "$m02_ack" replayed_events)" == "0" ]] || { echo "FAIL: unexpected replay after reset!" >&2; exit 1; }
[[ "$(basis_tool ack-get "$m02_ack" skipped_events)" == "0" ]] || { echo "FAIL: unexpected skipped events after reset!" >&2; exit 1; }
basis_tool ack-node-has "$m02_ack" "home_title" "text" "HomeScreen" >/dev/null
basis_tool ack-node-missing "$m02_ack" "detail_title" >/dev/null
echo "M02_RESET_STATE_OK"

kill "$preview_pid" >/dev/null 2>&1 || true
wait "$preview_pid" >/dev/null 2>&1 || true
preview_pid=""
"$REAL_XCRUN" simctl terminate "$device" "$m02_bundle_id" >/dev/null 2>&1 || true
"$REAL_XCRUN" simctl uninstall "$device" "$m02_bundle_id" >/dev/null 2>&1 || true
chmod -R u+w "$m02_mod" 2>/dev/null || true

echo "M02_PASS pid=$m02_pid replayed=$r1_replayed fallback=$r1_fallback skipped_on_delete=$r2_skipped hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0"
fi # end phase m02|all

# 12. Verify main repo _build/native/ was never polluted by preview runs.
if [[ -n "$main_native_before" ]]; then
  main_native_after="$(basis_tool watch-snapshot all "$BASIS_ROOT/_build/native" 2>/dev/null | cksum)"
  if [[ "$main_native_before" != "$main_native_after" ]]; then
    echo "FAIL: preview runs polluted main repo _build/native/!" >&2
    exit 1
  fi
fi
echo "REPO_BUILD_UNPOLLUTED_OK"
echo "iOS Simulator preview verification passed: phase=$phase failed=0 unknown=0"
