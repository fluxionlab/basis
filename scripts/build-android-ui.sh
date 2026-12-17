#!/usr/bin/env bash
# Build the independent Phase 2 Android UI host APK and optionally run unit + API 35 device tests.
set -euo pipefail

cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

mode="build"
mode_set=0
custom_root=""

usage() {
  echo "Usage: $0 [build|test] [--custom-root <c-file>]" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    build|test)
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
      custom_root="$2"
      shift 2
      ;;
    *)
      usage
      ;;
  esac
done

if [[ -n "$custom_root" ]]; then
  case "$custom_root" in
    /*) ;;
    *) custom_root="$PWD/$custom_root" ;;
  esac
  if [[ ! -f "$custom_root" || ! -s "$custom_root" ]]; then
    echo "Missing or empty custom root C source: $custom_root" >&2
    exit 1
  fi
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

gradle_args=(
  -p platforms/android_ui
  --project-cache-dir "$dir/project-cache"
  --no-daemon
  --console=plain
)
tasks=(:app:clean :app:assembleDebug)

logger=""
stop_logger() {
  if [[ -n "$logger" ]]; then
    kill "$logger" 2>/dev/null || true
    wait "$logger" 2>/dev/null || true
    logger=""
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
  trap stop_logger EXIT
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

echo "Android UI APK verified: $apk (x86_64 + arm64-v8a, moonbit_init=1)"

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
if len(expected) < 19 or sorted(compiled) != sorted(expected):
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
