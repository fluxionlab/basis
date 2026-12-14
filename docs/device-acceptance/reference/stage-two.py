"""Check fresh stage-two traces. Run at the checkout root after macOS CI.

Supply a complete macOS CI log and an output directory to extract anonymous
records. Optionally pass a Linux log before that directory to compare all
six archives on both platforms. With just the directory, recheck the traces.
"""
from collections import defaultdict
import hashlib
from pathlib import Path
import re
import subprocess
import sys


def require(value, message):
    if not value:
        sys.exit(message)


def grouped(text):
    groups = defaultdict(list)
    for line in text.splitlines():
        if line:
            groups[line.split()[0]].append(line)
    return groups


def save(log, directory, linux=None):
    logs = {"macOS": log.read_text()}
    if linux:
        logs["Linux"] = linux.read_text()
    for platform, content in logs.items():
        require(content.endswith("==> All basis CI gates passed.\n"), f"incomplete {platform} CI run")
    for root in ("counter", "pairs", "editor", "windowed", "article", "canvas"):
        archive = Path("_build/hosts", root, "roundtrip.txt").read_bytes()
        for platform, content in logs.items():
            require(archive and archive.decode() in content, f"{root} differs from {platform} CI")
        print(root, *logs, "C11", len(archive.splitlines()), "records sha256", hashlib.sha256(archive).hexdigest())
    for root in ("editor", "article"):
        base = Path("_build/hosts", root)
        archive = (base / "roundtrip.txt").read_text()
        device = (base / "ios.txt").read_text()
        lines = [line for line in device.splitlines() if line.startswith((
            "XCTest discovered ", "Passed XCTest ", "BasisEditor ", "BasisWindow ", "Handover ",
            "Docked keyboard ", "PixelEdge ", "Publication ", "Adaptive ", "A3 ", "Code ",
            "Passkey path=", "Article back ", "N1 ", "N2 ", "N3 ", "N4 "))]
        require(all(line in logs["macOS"] for line in lines), f"{root} XCTest log does not match")
        (directory / f"{root}-ios.txt").write_text("\n".join(lines) + "\n")
        (directory / f"{root}-c11.txt").write_text(archive)

    for platform, content in logs.items():
        compare_memory(platform, content, directory)


def compare_memory(platform, content, directory):
    sections = re.split(r"^==> \[[4-7]/7\].*?\n", content, flags=re.M)
    require(len(sections) == 5, f"missing {platform} CI stages")
    # Compare in order within each trace family. Suite order differs between the
    # MoonBit runner and the C program. A3 has three extra memory baseline tests.
    shared = grouped((directory / "editor-c11.txt").read_text() + (directory / "article-c11.txt").read_text())
    for extra in ("A5", "A6", "Drawer", "Standalone"):
        require(len(shared.pop(extra)) == 1, f"unexpected archive-only case {extra}")
    for target, section in zip(("native", "js", "wasm-gc"), sections[1:4]):
        tests, found, _ = section.partition("MoonBit discovery passed=")
        require(found, f"missing {target} test discovery")
        memory = grouped(tests)
        memory["A3"] = [l for l in memory["A3"] if not l.startswith("A3 baseline ")]
        for name, expected in shared.items():
            require(memory[name] == expected, f"mismatched {target} and C11 {name}")
        print(platform, target, "ordered matches with C11", len(shared), "groups", sum(map(len, shared.values())), "records")
        traces = [line for line in tests.splitlines() if line.strip() and (
            line.split()[0] in shared or line.startswith(("Handover ", "Code ",
                "[fluxionlab/basis] test app/adaptive_wbtest.mbt:", "[fluxionlab/basis] test app/navigation_wbtest.mbt:")))]
        if target == "native" and platform == "macOS":
            (directory / "memory.txt").write_text("\n".join(traces) + "\n")
        else:
            require(traces == (directory / "memory.txt").read_text().splitlines(), f"inconsistent {target} traces")


def verify(directory):
    editor, article = [directory / f"{scene}-c11.txt" for scene in ("editor", "article")]
    ios, nav = [directory / f"{scene}-ios.txt" for scene in ("editor", "article")]

    def check(name, *args):
        print(name, *[str(arg) if str(arg).startswith("--") else Path(arg).name for arg in args], flush=True)
        subprocess.run([sys.executable, "scripts/" + name + ".py", *args], check=True)

    memory = directory / "memory.txt"
    check("check-editor-coverage", memory)
    check("check-editor-handover", memory)
    check("check-code-entry", "moon", memory)
    check("check-adaptive", "moon", memory)
    check("check-navigation", "moon", memory)
    check("check-editor-coverage", editor)
    check("check-adaptive", "c11", editor)
    check("check-navigation", "c11", article)
    check("check-editor-platform", editor, ios)
    check("check-editor-coverage", "--ios", ios)
    check("check-editor-handover", ios)
    check("check-code-entry", "ios", ios)
    check("passkey-journey", "check", ios)
    check("check-adaptive", "ios", ios)
    check("check-navigation", "ios", nav)


if __name__ == "__main__":
    folder = Path(sys.argv[-1])
    if len(sys.argv) in (3,4):
        folder.mkdir(parents=True, exist_ok=True)
        save(Path(sys.argv[1]), folder, Path(sys.argv[2]) if len(sys.argv) == 4 else None)
    elif len(sys.argv) != 2:
        sys.exit(__doc__)
    verify(folder)
