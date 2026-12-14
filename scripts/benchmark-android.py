"""Drive both variants through real Views in a dedicated debug APK."""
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
scene = sys.argv[2]
driver = {"counter": "ButtonBenchmark", "article": "ArticleBenchmark", "canvas": "CanvasBenchmark"}[scene]
activity = package + "/lab.fluxion.basis." + driver
if execute(adb, "get-state") != "device":
    sys.exit("Select one authorized target")
emulated = any(execute(adb, "shell", "getprop", key) == "1"
               for key in ("ro.boot.qemu", "ro.kernel.qemu"))
kind = "simulator" if emulated else "device"
if kind != sys.argv[1]:
    sys.exit("Target does not match requested device class")
execute("bash", "scripts/build-android.sh", scene)
execute("gradle", "-p", "platforms/android", "--project-cache-dir", hosts / "project-cache",
        "--no-daemon", "--console=plain", f"-Psample={scene}", "-Pbenchmark=true",
        "--no-build-cache", "--rerun-tasks", ":app:clean", ":app:assembleDebug")
execute(adb, "install", "-r", hosts / scene / "android/outputs/apk/debug/app-debug.apk")


def run(index, variant):
    cycles = 10 if index == 11 else 1
    tag = "Basis" + secrets.token_hex(6)
    execute(adb, "shell", "am", "force-stop", package)
    execute(adb, "shell", "am", "start", "-W", "-n", activity, "--es", "variant", variant,
            "--es", "kind", kind, "--es", "logTag", tag, "--ei", "cycles", str(cycles))
    try:
        cursor = 0
        for number in range(1, cycles+1):
            prompts = ["READY"]
            if scene == "article":
                prompts += ["OPEN", "CANCEL", "COMMIT"]
            if scene == "canvas":
                prompts += ["RETURN"]
            prefix = ""
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline:
                lines = execute(adb, "logcat", "-d", "-v", "raw", "-s", tag+":I").splitlines()
                events = [line for line in lines if not line.startswith("--------- beginning of ")]
                if len(events) <= cursor:
                    time.sleep(.1)
                    continue
                event = events[cursor]
                cursor += 1
                if prompts:
                    name, seq, x, y, *end_y = event.split()
                    if name != prompts.pop(0) or int(seq) != number or len(end_y) != int(scene == "canvas"):
                        sys.exit("Unexpected device action")
                    if scene == "canvas":
                        target, = end_y
                        execute(adb, "shell", "input", "swipe", str(int(x)), str(int(y)),
                                str(int(x)), str(int(target)), "600")
                    elif name in ("READY", "OPEN"):
                        execute(adb, "shell", "input", "tap", str(int(x)), str(int(y)))
                        if scene == "article" and name == "READY":
                            execute(adb, "shell", "input", "keyevent", "KEYCODE_MOVE_END", "KEYCODE_7")
                    else:
                        # Reported point is the screen center. Start just inside the local left edge.
                        start = max(1, int(int(x) * .01))
                        end = int(x) if name == "CANCEL" else int(int(x) * 1.7)
                        height = str(int(int(y) * .6))
                        execute(adb, "shell", "input", "swipe", str(start), height,
                                str(end), height, "650" if name == "CANCEL" else "900")
                elif event.startswith("PART "):
                    _, offset, fragment = event.split(" ", 2)
                    if int(offset) != len(prefix) or len(fragment) != 1000:
                        sys.exit("Missing device sample fragment")
                    prefix += fragment
                elif event.startswith("SAMPLE "):
                    payload = prefix + event[7:]
                    data = json.loads(payload)
                    if data["variant"] != variant or data["round"] != number:
                        sys.exit("Unexpected device sample")
                    print("BENCH", index, payload, flush=True)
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
