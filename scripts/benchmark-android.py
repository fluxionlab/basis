"""Build both variants into the same separate debug APK, drive real Views via adb."""
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import time


def execute(*command):
    return subprocess.check_output(command, text=True).strip()


sdk = Path(os.environ["ANDROID_HOME"])
adb = sdk / "platform-tools/adb"
hosts = Path("_build/hosts").resolve()
os.environ.update(GRADLE_USER_HOME=str(hosts / "gradle"), TMPDIR=str(hosts / "tmp"))
package = "lab.fluxion.basis.benchmark"
activity = package + "/lab.fluxion.basis.ButtonBenchmark"
if execute(adb, "get-state") != "device":
    sys.exit("Select one authorized target")
emulated = any(execute(adb, "shell", "getprop", key) == "1"
               for key in ("ro.boot.qemu", "ro.kernel.qemu"))
kind = "simulator" if emulated else "device"
if kind != sys.argv[1]:
    sys.exit("Target does not match requested device class")
execute("bash", "scripts/build-android.sh", "counter")
execute("gradle", "-p", "platforms/android", "--project-cache-dir", hosts / "project-cache",
        "--no-daemon", "--console=plain", "-Psample=counter", "-Pbenchmark=true",
        "--no-build-cache", "--rerun-tasks", ":app:clean", ":app:assembleDebug")
execute(adb, "install", "-r", hosts / "counter/android/outputs/apk/debug/app-debug.apk")


def run(index, variant):
    cycles = 10 if index == 11 else 1
    tag = "Basis" + secrets.token_hex(6)
    execute(adb, "shell", "am", "force-stop", package)
    execute(adb, "shell", "am", "start", "-W", "-n", activity, "--es", "variant", variant,
            "--es", "kind", kind, "--es", "logTag", tag, "--ei", "cycles", str(cycles))
    try:
        cursor = 0
        for number in range(1, cycles+1):
            tapped = False
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline:
                lines = execute(adb, "logcat", "-d", "-v", "raw", "-s", tag+":I").splitlines()
                events = [line for line in lines if not line.startswith("--------- beginning of ")]
                if len(events) <= cursor:
                    time.sleep(.1)
                    continue
                event = events[cursor]
                cursor += 1
                if not tapped:
                    name, seq, x, y = event.split()
                    if name != "READY" or int(seq) != number:
                        sys.exit("Unexpected device action")
                    execute(adb, "shell", "input", "tap", str(int(x)), str(int(y)))
                    tapped = True
                elif event.startswith("SAMPLE "):
                    data = json.loads(event[7:])
                    if data["variant"] != variant or data["round"] != number:
                        sys.exit("Unexpected device sample")
                    print("BENCH", index, event[7:], flush=True)
                    break
                else:
                    sys.exit("Unexpected device output")
            else:
                sys.exit(f"Missing device observation at {index}/{variant}/{number}")
    finally:
        execute(adb, "shell", "am", "force-stop", package)


for index in range(-1, 12):
    for second in range(2):
        run(index, "basis" if (index + second) % 2 else "native")
