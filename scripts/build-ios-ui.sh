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
  python3 - "$1" <<'PY'
import sys

uri = sys.argv[1]
if not uri.startswith("asset://"):
    sys.exit(f"--expect-asset must start with asset://, got: {uri!r}")
rel = uri[len("asset://"):]
if not rel or rel.startswith("/") or rel.endswith("/") or "\\" in rel or "\x00" in rel or "//" in rel:
    sys.exit(f"Invalid asset:// relative path: {uri!r}")
parts = rel.split("/")
if any(p in ("", ".", "..") for p in parts):
    sys.exit(f"Unsafe asset:// relative path: {uri!r}")
PY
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

bundle_dir_name=$(python3 - "$app_name" <<'PY'
import re, sys

name = sys.argv[1]
if not name or name.strip() != name or "/" in name or "\\" in name or "\x00" in name or ".." in name:
    sys.exit(f"Invalid --app-name: {name!r}")
if re.fullmatch(r"[A-Za-z0-9._-]+", name):
    print(name)
else:
    safe = re.sub(r"[^A-Za-z0-9._-]+", "_", name).strip("._-")
    print(safe or "BasisUI")
PY
)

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
  python3 - "$assets_dir" "$PWD/platforms/shared/assets" "${expect_assets[@]}" <<'PY'
from pathlib import Path
import sys

ext_dir = Path(sys.argv[1]) if sys.argv[1] else None
builtin_dir = Path(sys.argv[2])
for uri in sys.argv[3:]:
    rel = uri[len("asset://"):]
    ext_file = (ext_dir / rel) if ext_dir is not None else None
    builtin_file = builtin_dir / rel
    if (ext_file is not None and ext_file.is_file() and ext_file.stat().st_size > 0) or (
        builtin_file.is_file() and builtin_file.stat().st_size > 0
    ):
        continue
    sys.exit(f"Expected asset not found or empty: {uri} (assets_dir={ext_dir}, builtin={builtin_dir})")
PY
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
  device=$(xcrun simctl list -j devices available | python3 -c '
import json, re, sys
runtimes = json.load(sys.stdin)["devices"]
versions = {
    tuple(map(int, k.split(".iOS-")[1].split("-"))): devices
    for k, devices in runtimes.items()
    if re.search(r"\.iOS-\d+(?:-\d+)*$", k)
}
phones = [
    d for key in sorted(versions, reverse=True)
    for d in versions[key]
    if d["name"].startswith("iPhone") and d["isAvailable"] and key[0] >= 17
]
if not phones:
    sys.exit("An available iPhone simulator (iOS 17+) is required")
print(next((d for d in phones if d["state"] == "Booted"), phones[0])["udid"])
')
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
  copied_assets=$(python3 - "$assets_dir" "$app_bundle" <<'PY'
from pathlib import Path
import shutil
import sys

src_root = Path(sys.argv[1]).resolve()
app_root = Path(sys.argv[2]).resolve()
dst_root = app_root / "assets"

plist_before = (app_root / "Info.plist").read_bytes()
bin_before = (app_root / "BasisUI").stat().st_size

def is_ignored_asset(rel: Path, is_dir: bool = False) -> bool:
    parts = rel.parts
    if not parts:
        return True
    if any(p.startswith(".") for p in parts):
        return True
    dir_parts = parts if is_dir else parts[:-1]
    if any(p.startswith("_") for p in dir_parts):
        return True
    if not is_dir:
        name = parts[-1]
        if name.lower() in ("thumbs.db", "picasa.ini") or name.endswith("~"):
            return True
    return False

dst_root.mkdir(parents=True, exist_ok=True)
count = 0
for item in sorted(src_root.rglob("*")):
    rel = item.relative_to(src_root)
    target = dst_root / rel
    if item.is_dir():
        if is_ignored_asset(rel, is_dir=True):
            continue
        target.mkdir(parents=True, exist_ok=True)
    elif item.is_file():
        if is_ignored_asset(rel, is_dir=False):
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(item, target)
        if not target.is_file() or target.stat().st_size != item.stat().st_size:
            sys.exit(f"Failed to copy asset {rel} into {target}")
        count += 1

if (app_root / "Info.plist").read_bytes() != plist_before:
    sys.exit("Asset bundling unexpectedly modified Info.plist")
if (app_root / "BasisUI").stat().st_size != bin_before:
    sys.exit("Asset bundling unexpectedly modified BasisUI executable")
print(count)
PY
)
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

python3 - "$app_bundle" "$bundle_id" "$app_name" ${expect_assets[@]+"${expect_assets[@]}"} <<'PY'
from pathlib import Path
import plistlib
import sys

app_root = Path(sys.argv[1])
expected_bundle_id = sys.argv[2]
expected_app_name = sys.argv[3]
expected_assets = sys.argv[4:]

with (app_root / "Info.plist").open("rb") as f:
    plist = plistlib.load(f)

actual_id = plist.get("CFBundleIdentifier")
actual_name = plist.get("CFBundleDisplayName")
if actual_id != expected_bundle_id:
    sys.exit(f"CFBundleIdentifier mismatch: expected={expected_bundle_id!r} actual={actual_id!r}")
if actual_name != expected_app_name:
    sys.exit(f"CFBundleDisplayName mismatch: expected={expected_app_name!r} actual={actual_name!r}")

for uri in expected_assets:
    rel = uri[len("asset://"):]
    in_assets = app_root / "assets" / rel
    in_root = app_root / rel
    found = in_assets if in_assets.is_file() else (in_root if in_root.is_file() else None)
    if found is None or found.stat().st_size == 0:
        sys.exit(f"Expected asset missing or empty in .app bundle: {uri} (checked {in_assets} and {in_root})")
PY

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

  smoke_summary=$(python3 - "$smoke_stdout" "$smoke_stderr" "$simctl_pid" "$bundle_id" ${expect_assets[@]+"${expect_assets[@]}"} <<'PY'
from pathlib import Path
import os
import re
import subprocess
import sys
import time

stdout_path = Path(sys.argv[1])
stderr_path = Path(sys.argv[2])
simctl_pid = int(sys.argv[3])
bundle_id = sys.argv[4]
expected_assets = sys.argv[5:]

def is_alive(p: int) -> bool:
    try:
        os.kill(p, 0)
    except OSError:
        return False
    proc = subprocess.run(
        ["ps", "-o", "state=", "-p", str(p)],
        capture_output=True,
        text=True,
    )
    state = proc.stdout.strip()
    return bool(state) and not state.startswith("Z")

pid_re = re.compile(rf"^{re.escape(bundle_id)}:\s*(\d+)\s*$", re.M)
smoke_re = re.compile(
    r"^BASIS_UI_IOS_SMOKE mounted=1 views=(\d+) accepted_frames=(\d+) instance=(\d+)$",
    re.M,
)
asset_re = re.compile(
    r"^BASIS_UI_IOS_ASSET_LOADED source=(\S+) width=(\d+) height=(\d+)$",
    re.M,
)
asset_fail_re = re.compile(
    r"^BASIS_UI_IOS_ASSET_FAILED source=(\S+)$",
    re.M,
)

deadline = time.monotonic() + 30.0
app_pid = None
matched_smoke = None
loaded_assets = {}
expected_set = set(expected_assets)

while time.monotonic() < deadline:
    text = stdout_path.read_text(encoding="utf-8", errors="replace") if stdout_path.exists() else ""
    if app_pid is None:
        pm = pid_re.search(text)
        if pm:
            app_pid = int(pm.group(1))
    m = smoke_re.search(text)
    if m:
        views = int(m.group(1))
        frames = int(m.group(2))
        inst = int(m.group(3))
        if views > 0 and frames >= 1 and inst >= 1:
            matched_smoke = (views, frames, inst)
    for fm in asset_fail_re.finditer(text):
        failed_src = fm.group(1)
        if failed_src in expected_set:
            sys.exit(
                f"Expected asset failed to decode during iOS smoke test: {failed_src}\n"
                f"--- stdout ---\n{text}"
            )
    for am in asset_re.finditer(text):
        src = am.group(1)
        w = int(am.group(2))
        h = int(am.group(3))
        if w > 0 and h > 0:
            loaded_assets[src] = (w, h)
    if matched_smoke is not None and all(uri in loaded_assets for uri in expected_assets):
        break
    if not is_alive(simctl_pid) or (app_pid is not None and not is_alive(app_pid)):
        # Re-read once after exit in case the final lines flushed right as the process died.
        text = stdout_path.read_text(encoding="utf-8", errors="replace") if stdout_path.exists() else ""
        err_text = stderr_path.read_text(encoding="utf-8", errors="replace") if stderr_path.exists() else ""
        for fm in asset_fail_re.finditer(text):
            failed_src = fm.group(1)
            if failed_src in expected_set:
                sys.exit(
                    f"Expected asset failed to decode during iOS smoke test: {failed_src}\n"
                    f"--- stdout ---\n{text}"
                )
        sys.exit(
            f"Standalone iOS app process (app_pid={app_pid}, simctl_pid={simctl_pid}) exited prematurely before smoke criteria passed.\n"
            f"--- stdout ---\n{text}\n--- stderr ---\n{err_text}"
        )
    time.sleep(0.25)

if matched_smoke is None or not all(uri in loaded_assets for uri in expected_assets):
    text = stdout_path.read_text(encoding="utf-8", errors="replace") if stdout_path.exists() else ""
    err_text = stderr_path.read_text(encoding="utf-8", errors="replace") if stderr_path.exists() else ""
    missing = [uri for uri in expected_assets if uri not in loaded_assets]
    sys.exit(
        f"Standalone iOS smoke test timed out (app_pid={app_pid}, matched_smoke={matched_smoke}, missing_assets={missing}).\n"
        f"--- stdout ---\n{text}\n--- stderr ---\n{err_text}"
    )

time.sleep(0.5)
if not is_alive(simctl_pid) or (app_pid is not None and not is_alive(app_pid)):
    text = stdout_path.read_text(encoding="utf-8", errors="replace") if stdout_path.exists() else ""
    err_text = stderr_path.read_text(encoding="utf-8", errors="replace") if stderr_path.exists() else ""
    sys.exit(
        f"Standalone iOS app process (app_pid={app_pid}, simctl_pid={simctl_pid}) crashed during post-mount stability window.\n"
        f"--- stdout ---\n{text}\n--- stderr ---\n{err_text}"
    )

views, frames, inst = matched_smoke
assets_summary = ",".join(f"{u}({loaded_assets[u][0]}x{loaded_assets[u][1]})" for u in expected_assets)
print(f"BASIS_UI_IOS_SMOKE_OK views={views} accepted_frames={frames} instance={inst} assets={assets_summary or 'none'} alive=1")
PY
)
  echo "$smoke_summary"
  cleanup_smoke
  trap - EXIT
fi

echo "iOS UI standalone app verified: app=$app_bundle bundle_id=$bundle_id app_name=$app_name moonbit_init=1 assets=$copied_assets smoke=$smoke_test failed=0 unknown=0"
