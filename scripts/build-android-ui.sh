#!/usr/bin/env bash
# Build the independent Phase 2 Android UI host APK and optionally run unit + API 35 device tests
# or standalone external-asset/custom-root API 35 smoke verification.
set -euo pipefail

caller_pwd="$PWD"
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

mode="build"
mode_set=0
custom_root=""
assets_dir=""
application_id=""
expect_assets=()

usage() {
  cat >&2 <<'EOF'
Usage: scripts/build-android-ui.sh [build|test|smoke] [options]
  --custom-root <c-file>    Path to generated MoonBit C file (default: build src/ui_native)
  --assets-dir <dir>        Read-only external directory merged into APK assets/ via Gradle sourceSets
  --expect-asset <uri>      Expected asset:// URI (verified in APK and during smoke; repeatable)
  --application-id <id>     Optional Android applicationId override (default: lab.fluxion.basis.ui)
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
    build|test|smoke)
      if [[ "$mode_set" -ne 0 ]]; then
        usage
      fi
      mode="$1"
      mode_set=1
      shift
      ;;
    --custom-root)
      [[ $# -ge 2 ]] || usage
      if [[ -n "$custom_root" || -z "$2" || "$2" == -* ]]; then
        usage
      fi
      custom_root="$(resolve_path "$2")"
      shift 2
      ;;
    --assets-dir)
      [[ $# -ge 2 ]] || usage
      if [[ -n "$assets_dir" || -z "$2" || "$2" == -* ]]; then
        usage
      fi
      assets_dir="$(resolve_path "$2")"
      shift 2
      ;;
    --expect-asset)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      validate_asset_uri "$2"
      expect_assets+=("$2")
      shift 2
      ;;
    --application-id)
      [[ $# -ge 2 ]] || usage
      if [[ -n "$application_id" || -z "$2" || "$2" == -* ]]; then
        usage
      fi
      application_id="$2"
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

if [[ -n "$custom_root" ]]; then
  if [[ ! -f "$custom_root" || ! -s "$custom_root" ]]; then
    echo "Missing or empty custom root C source: $custom_root" >&2
    exit 1
  fi
fi

if [[ -n "$assets_dir" ]]; then
  if [[ ! -d "$assets_dir" ]]; then
    echo "Missing --assets-dir directory: $assets_dir" >&2
    exit 1
  fi
  assets_dir=$(python3 - "$assets_dir" <<'PY'
from pathlib import Path
import sys

p = Path(sys.argv[1]).resolve()
if not p.is_dir():
    sys.exit(f"Missing --assets-dir directory: {p}")
print(p)
PY
)
fi

if [[ -n "$application_id" ]]; then
  if [[ ! "$application_id" =~ ^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$ ]]; then
    echo "Invalid --application-id: $application_id" >&2
    exit 2
  fi
fi

if [[ ${#expect_assets[@]} -gt 0 ]]; then
  python3 - "$assets_dir" "$PWD/platforms/android_ui/app/src/main/assets" "${expect_assets[@]}" <<'PY'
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

sdk=${ANDROID_HOME:?Android SDK required}
ndk="$sdk/ndk/27.2.12479018"
hosts="$PWD/_build/hosts"
dir="$hosts/ui_native"
export TMPDIR="$hosts/tmp"
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$hosts/gradle}"
mkdir -p "$TMPDIR" "$dir/jni"

for tool in "$sdk/build-tools/35.0.0/aapt2" \
            "$sdk/cmake/3.22.1/bin/cmake" \
            "$sdk/platforms/android-35/android.jar" \
            "$ndk/source.properties"; do
  [[ -s "$tool" ]] || { echo "Missing Android tool: $tool" >&2; exit 1; }
done

javac -version 2>&1 | grep -E '^javac 17[.]'
gradle --version | grep -E '^Gradle 8\.9$'

if [[ -n "$custom_root" ]]; then
  echo "==> [android_ui] Using custom root C source: $custom_root"
  if [[ ! "$custom_root" -ef "$dir/ui_native.c" ]]; then
    cp "$custom_root" "$dir/ui_native.c"
  fi
else
  echo "==> [android_ui] Building src/ui_native release artifact..."
  moon build --target native --release --deny-warn ./src/ui_native
  cp "_build/native/release/build/fluxionlab/basis/ui_native/ui_native.c" "$dir/ui_native.c"
fi

echo "==> [android_ui] Generating JNI header via javac -h..."
javac -h "$dir/jni" -d "$dir/jni" \
  platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/UiNative.java
[[ -s "$dir/jni/lab_fluxion_basis_ui_UiNative.h" ]] || {
  echo "Missing generated JNI header lab_fluxion_basis_ui_UiNative.h" >&2
  exit 1
}

pkg_id="${application_id:-lab.fluxion.basis.ui}"

gradle_args=(
  -p platforms/android_ui
  --project-cache-dir "$dir/project-cache"
  --no-daemon
  --console=plain
)
if [[ -n "$assets_dir" ]]; then
  echo "==> [android_ui] Merging external read-only assets dir: $assets_dir"
  gradle_args+=("-PbasisAssetsDir=$assets_dir")
fi
if [[ -n "$application_id" ]]; then
  gradle_args+=("-PbasisApplicationId=$application_id")
fi
tasks=(:app:clean :app:assembleDebug)

logger=""
smoke_cleanup_pkg=""
smoke_uninstall=0
stop_logger() {
  if [[ -n "$logger" ]]; then
    kill "$logger" 2>/dev/null || true
    wait "$logger" 2>/dev/null || true
    logger=""
  fi
}
cleanup_all() {
  stop_logger
  if [[ -n "$smoke_cleanup_pkg" && -n "${adb:-}" ]]; then
    "$adb" shell am force-stop "$smoke_cleanup_pkg" >/dev/null 2>&1 || true
    if [[ "$smoke_uninstall" -eq 1 ]]; then
      "$adb" uninstall "$smoke_cleanup_pkg" >/dev/null 2>&1 || true
    fi
    smoke_cleanup_pkg=""
  fi
}

if [[ "$mode" == test ]]; then
  adb="$sdk/platform-tools/adb"
  [[ $("$adb" get-state) == device ]]
  "$adb" shell getprop ro.product.cpu.abi | grep -E '^(arm64-v8a|x86_64)$'
  "$adb" logcat -G 16M >/dev/null 2>&1 || true
  stamp=$("$adb" shell date +%s | tr -d '\r')
  : > "$dir/android_ui_logcat.txt"
  "$adb" logcat -v raw -T "${stamp}.000" -s BasisUI:I > "$dir/android_ui_logcat.txt" &
  logger=$!
  trap cleanup_all EXIT
  tasks+=(:app:testDebugUnitTest :app:connectedDebugAndroidTest)
fi

output="$dir/android"
gradle_status=0
gradle "${gradle_args[@]}" --no-build-cache --rerun-tasks "${tasks[@]}" || gradle_status=$?
if [[ $gradle_status -ne 0 ]]; then
  python3 - "$output" <<'PY' || true
import glob, sys, xml.etree.ElementTree as ET
base = sys.argv[1]
for pattern in (
    base + "/outputs/androidTest-results/connected/**/*.xml",
    base + "/test-results/testDebugUnitTest/**/*.xml",
):
    for path in sorted(glob.glob(pattern, recursive=True)):
        root = ET.parse(path).getroot()
        for tc in root.iter("testcase"):
            cls = tc.attrib.get("classname", "")
            name = tc.attrib.get("name", "")
            for fail in tc.findall("failure"):
                sys.stderr.write(f"=== FAILURE {cls}.{name} ===\n{fail.text or ''}\n")
PY
  exit "$gradle_status"
fi

apk="$output/outputs/apk/debug/app-debug.apk"
[[ -s "$apk" ]] || { echo "Missing APK: $apk" >&2; exit 1; }

nm_tools=("$ndk"/toolchains/llvm/prebuilt/*/bin/llvm-nm)
for abi in x86_64 arm64-v8a; do
  so="$dir/libbasis_ui-${abi}.so"
  unzip -p "$apk" "lib/${abi}/libbasis_ui.so" > "$so"
  test -s "$so"
  arch="x86-64"
  if [[ "$abi" == arm64-v8a ]]; then arch="ARM aarch64"; fi
  file "$so" | grep -F "$arch"
  python3 scripts/check-ui-jni.py "${nm_tools[0]}" -D "$so"
  "${nm_tools[0]}" -D -g "$so" | awk '$2=="T" && $3=="moonbit_init" { n++ } END { exit n!=1 }'
done

packaged_assets=0
if [[ -n "$assets_dir" || ${#expect_assets[@]} -gt 0 ]]; then
  packaged_assets=$(python3 - "$apk" "$assets_dir" ${expect_assets[@]+"${expect_assets[@]}"} <<'PY'
from pathlib import Path
import sys
import zipfile

apk_path = Path(sys.argv[1])
assets_dir = Path(sys.argv[2]) if sys.argv[2] else None
expected_uris = sys.argv[3:]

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

with zipfile.ZipFile(apk_path, "r") as zf:
    entries = {info.filename: info.file_size for info in zf.infolist()}
    copied = 0
    if assets_dir is not None:
        for item in sorted(assets_dir.rglob("*")):
            if item.is_file():
                rel_path = item.relative_to(assets_dir)
                if is_ignored_asset(rel_path):
                    continue
                rel = rel_path.as_posix()
                apk_key = f"assets/{rel}"
                if apk_key not in entries:
                    sys.exit(f"External asset missing from APK: {apk_key}")
                if entries[apk_key] != item.stat().st_size:
                    sys.exit(
                        f"External asset size mismatch in APK for {apk_key}: "
                        f"apk={entries[apk_key]} src={item.stat().st_size}"
                    )
                copied += 1
    for uri in expected_uris:
        rel = uri[len("asset://"):]
        apk_key = f"assets/{rel}"
        if apk_key not in entries or entries[apk_key] <= 0:
            sys.exit(f"Expected asset missing or empty in APK: {apk_key}")
print(copied)
PY
)
fi

echo "Android UI APK verified: $apk (pkg=$pkg_id, x86_64 + arm64-v8a, moonbit_init=1, external_assets=$packaged_assets)"

if [[ "$mode" == smoke ]]; then
  adb="$sdk/platform-tools/adb"
  [[ $("$adb" get-state) == device ]]
  "$adb" shell getprop ro.product.cpu.abi | grep -E '^(arm64-v8a|x86_64)$'

  smoke_cleanup_pkg="$pkg_id"
  if [[ -n "$application_id" ]]; then
    smoke_uninstall=1
  fi
  trap cleanup_all EXIT

  echo "==> [android_ui] Installing APK and running API 35 smoke test for $pkg_id..."
  "$adb" shell am force-stop "$pkg_id" >/dev/null 2>&1 || true
  "$adb" uninstall "$pkg_id" >/dev/null 2>&1 || true
  "$adb" install -r "$apk"

  "$adb" logcat -G 16M >/dev/null 2>&1 || true
  stamp=$("$adb" shell date +%s | tr -d '\r')
  smoke_log="$dir/android_ui_smoke_logcat.txt"
  : > "$smoke_log"
  "$adb" logcat -v tag -T "${stamp}.000" -s BasisUI:I AndroidRuntime:E DEBUG:F > "$smoke_log" &
  logger=$!

  "$adb" shell am start -W -S -n "${pkg_id}/lab.fluxion.basis.ui.BasisUIActivity"

  smoke_summary=$(python3 - "$smoke_log" "$adb" "$pkg_id" ${expect_assets[@]+"${expect_assets[@]}"} <<'PY'
from pathlib import Path
import re
import subprocess
import sys
import time

log_path = Path(sys.argv[1])
adb = sys.argv[2]
pkg_id = sys.argv[3]
expected_assets = sys.argv[4:]

def get_pid() -> str:
    proc = subprocess.run([adb, "shell", "pidof", pkg_id], capture_output=True, text=True)
    return proc.stdout.strip()

smoke_re = re.compile(
    r"BASIS_UI_ANDROID_SMOKE mounted=1 views=(\d+) instance=(\d+)(?: accepted_frames=(\d+))?"
)
asset_re = re.compile(
    r"BASIS_UI_ANDROID_ASSET_LOADED source=(\S+) width=(\d+) height=(\d+)"
)
asset_fail_re = re.compile(
    r"BASIS_UI_ANDROID_ASSET_FAILED source=(\S+)"
)
crash_re = re.compile(r"(FATAL EXCEPTION|Fatal signal)")

deadline = time.monotonic() + 30.0
matched_smoke = None
loaded_assets = {}
expected_set = set(expected_assets)

while time.monotonic() < deadline:
    text = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
    if crash_re.search(text):
        sys.exit(f"Fatal crash detected during Android smoke test for {pkg_id}:\n{text}")
    m = smoke_re.search(text)
    if m:
        views = int(m.group(1))
        inst = int(m.group(2))
        frames = int(m.group(3)) if m.group(3) else 1
        if views > 0 and inst > 0 and frames >= 1:
            matched_smoke = (views, inst, frames)
    for fm in asset_fail_re.finditer(text):
        failed_src = fm.group(1)
        if failed_src in expected_set:
            sys.exit(
                f"Expected asset failed to decode during Android smoke test: {failed_src}\n"
                f"--- logcat ---\n{text}"
            )
    for am in asset_re.finditer(text):
        src = am.group(1)
        w = int(am.group(2))
        h = int(am.group(3))
        if w > 0 and h > 0:
            loaded_assets[src] = (w, h)
    if matched_smoke is not None and all(uri in loaded_assets for uri in expected_assets):
        break
    time.sleep(0.5)

text = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
if crash_re.search(text):
    sys.exit(f"Fatal crash detected during Android smoke test for {pkg_id}:\n{text}")
if matched_smoke is None or not all(uri in loaded_assets for uri in expected_assets):
    missing = [uri for uri in expected_assets if uri not in loaded_assets]
    sys.exit(
        f"Android smoke test timed out (matched_smoke={matched_smoke}, missing_assets={missing}).\n"
        f"--- logcat ---\n{text}"
    )

time.sleep(1.0)
pid = get_pid()
text = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
if crash_re.search(text) or not pid:
    sys.exit(
        f"Android app {pkg_id} failed post-mount stability check (pid={pid!r}).\n"
        f"--- logcat ---\n{text}"
    )

views, inst, frames = matched_smoke
assets_summary = ",".join(f"{u}({loaded_assets[u][0]}x{loaded_assets[u][1]})" for u in expected_assets)
print(
    f"BASIS_UI_ANDROID_SMOKE_OK pkg={pkg_id} pid={pid} views={views} instance={inst} "
    f"accepted_frames={frames} assets={assets_summary or 'none'} alive=1"
)
PY
)
  echo "$smoke_summary"
  cleanup_all
  trap - EXIT
  echo "Android UI smoke test passed: apk=$apk pkg=$pkg_id abis=2 moonbit_init=1 assets=$packaged_assets failed=0 unknown=0"
fi

if [[ "$mode" == test ]]; then
  sleep 0.5
  kill -0 "$logger"
  stop_logger
  trap - EXIT

  classes="$output/intermediates/javac"
  unit_count=$(python3 - "$output/test-results/testDebugUnitTest" "$classes/debugUnitTest" <<'PY'
from pathlib import Path
import re, subprocess, sys
from xml.etree import ElementTree

folder, classes_dir = sys.argv[1], sys.argv[2]
expected = []
for path in Path("platforms/android_ui/app/src/test").rglob("*.java"):
    source = path.read_text(encoding="utf-8")
    methods = re.findall(r"@Test\s+public void (\w+)\(\)", source)
    if len(methods) != source.count("@Test"):
        sys.exit(f"unknown unit test declaration in {path}")
    pkg = re.search(r"package ([\w.]+);", source)[1]
    expected.extend((pkg + "." + path.stem, name) for name in methods)

out = subprocess.check_output([
    "java",
    "--add-exports", "java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED",
    "--add-exports", "java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED",
    "scripts/AndroidTests.java", classes_dir
], text=True)
compiled = [tuple(line.split()) for line in out.splitlines() if line.strip()]
print(f"BasisUI Android unit compiled: {compiled}", file=sys.stderr)
if len(expected) < 6 or sorted(compiled) != sorted(expected):
    sys.exit(f"BasisUI Android unit compiled mismatch: expected={expected} compiled={compiled}")

found = []
for path in Path(folder).rglob("TEST-*.xml"):
    report = ElementTree.parse(path)
    for suite in report.iter("testsuite"):
        if any(int(suite.get(k, "0")) for k in ("errors", "failures", "skipped", "disabled")):
            sys.exit(f"unsuccessful BasisUI unit tests in {path}")
    for case in report.iter("testcase"):
        if list(case) or case.get("status", "run") != "run":
            sys.exit(f"incomplete BasisUI unit case in {path}: {case.attrib}")
        found.append((case.get("classname"), case.get("name")))
print(f"BasisUI Android unit discovered: {found}", file=sys.stderr)
if sorted(found) != sorted(expected):
    sys.exit(f"BasisUI Android unit discovered mismatch: expected={expected} found={found}")
print(len(found))
PY
  )

  android_count=$(python3 - "$output/outputs/androidTest-results/connected" "$classes/debugAndroidTest" <<'PY'
from pathlib import Path
import re, subprocess, sys
from xml.etree import ElementTree

folder, classes_dir = sys.argv[1], sys.argv[2]
expected = []
for path in Path("platforms/android_ui/app/src/androidTest").rglob("*.java"):
    source = path.read_text(encoding="utf-8")
    methods = re.findall(r"@Test\s+public void (\w+)\(\)", source)
    if len(methods) != source.count("@Test"):
        sys.exit(f"unknown instrumented test declaration in {path}")
    pkg = re.search(r"package ([\w.]+);", source)[1]
    expected.extend((pkg + "." + path.stem, name) for name in methods)

out = subprocess.check_output([
    "java",
    "--add-exports", "java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED",
    "--add-exports", "java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED",
    "scripts/AndroidTests.java", classes_dir
], text=True)
compiled = [tuple(line.split()) for line in out.splitlines() if line.strip()]
print(f"BasisUI Android instrumented compiled: {compiled}", file=sys.stderr)
if len(expected) < 29 or sorted(compiled) != sorted(expected):
    sys.exit(f"BasisUI Android instrumented compiled mismatch: expected={expected} compiled={compiled}")

found = []
for path in Path(folder).rglob("TEST-*.xml"):
    report = ElementTree.parse(path)
    for suite in report.iter("testsuite"):
        if any(int(suite.get(k, "0")) for k in ("errors", "failures", "skipped", "disabled")):
            sys.exit(f"unsuccessful BasisUI instrumented tests in {path}")
    for case in report.iter("testcase"):
        if list(case) or case.get("status", "run") != "run":
            sys.exit(f"incomplete BasisUI instrumented case in {path}: {case.attrib}")
        found.append((case.get("classname"), case.get("name")))
print(f"BasisUI Android instrumented discovered: {found}", file=sys.stderr)
if sorted(found) != sorted(expected):
    sys.exit(f"BasisUI Android instrumented discovered mismatch: expected={expected} found={found}")
print(len(found))
PY
  )

  echo "==> [android_ui] Extracting Android View-readback Q-01 (15-step), Q-02 (18-step) & Q-03 (19-step) golden JSONs..."
  python3 - "$dir/android_ui_logcat.txt" "$dir/android_golden.json" "$dir/android_list_editor_golden.json" "$dir/android_nav_canvas_golden.json" <<'PY'
import base64, gzip, re, sys
from pathlib import Path

log_text = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")

def extract_payload(prefix: str, chunk_tag: str, gunzip: bool) -> bytes:
    chunks = []
    collecting = False
    done = False
    expected_len = None
    for line in log_text.splitlines():
        s = line.strip()
        if s == f"{prefix}_BEGIN":
            chunks.clear()
            collecting = True
            done = False
            expected_len = None
        elif s.startswith(f"{prefix}_END") and collecting:
            m = re.search(r"len=(\d+)", s)
            if m:
                expected_len = int(m.group(1))
            collecting = False
            done = True
            break
        elif collecting and s.startswith(f"{chunk_tag} "):
            chunks.append(s[len(chunk_tag) + 1:].strip())
    if not done or not chunks:
        sys.exit(f"Failed to extract {chunk_tag} payload from {sys.argv[1]}")
    raw = base64.b64decode("".join(chunks))
    decoded = gzip.decompress(raw) if gunzip else raw
    if expected_len is not None and len(decoded) != expected_len:
        sys.exit(f"Truncated {prefix} payload in logcat: decoded={len(decoded)} expected={expected_len}")
    return decoded

Path(sys.argv[2]).write_bytes(
    extract_payload("BASIS_UI_ANDROID_GOLDEN", "BASIS_UI_ANDROID_GOLDEN_B64", False)
)
Path(sys.argv[3]).write_bytes(
    extract_payload("BASIS_UI_ANDROID_LIST_EDITOR_GOLDEN", "BASIS_UI_ANDROID_LIST_EDITOR_GOLDEN_GZB64", True)
)
Path(sys.argv[4]).write_bytes(
    extract_payload("BASIS_UI_ANDROID_NAV_CANVAS_GOLDEN", "BASIS_UI_ANDROID_NAV_CANVAS_GOLDEN_GZB64", True)
)
endurance_lines = [
    line.strip()
    for line in log_text.splitlines()
    if line.strip().startswith("BASIS_UI_ANDROID_ENDURANCE ")
]
if not endurance_lines or not re.search(
    r"^BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=\d+ clean=1$",
    endurance_lines[-1],
):
    sys.exit(f"Missing or invalid BASIS_UI_ANDROID_ENDURANCE summary in {sys.argv[1]}: {endurance_lines}")
print(endurance_lines[-1])
PY

  python3 scripts/check-ui-golden.py "$dir/android_golden.json" | tee "$dir/android_golden_check.txt"
  python3 scripts/check-ui-list-editor-golden.py "$dir/android_list_editor_golden.json" | tee "$dir/android_list_editor_golden_check.txt"
  python3 scripts/check-ui-nav-canvas-golden.py "$dir/android_nav_canvas_golden.json" | tee "$dir/android_nav_canvas_golden_check.txt"
  echo "Android UI host verification passed: abis=2 moonbit_init=1 unit_tests=${unit_count} android_tests=${android_count} golden_reconciled=3 failed=0 unknown=0"
fi
