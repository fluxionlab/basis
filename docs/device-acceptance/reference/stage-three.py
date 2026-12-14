"""Run after CI with OUTPUT MAC_LOG [LINUX_LOG]. Recheck saved evidence with OUTPUT alone."""
from collections import defaultdict
from pathlib import Path
import re
import subprocess
import sys


def require(ok, reason):
    if not ok:
        sys.exit(reason)


def lines(text, prefixes):
    return [line for line in text.splitlines() if line.startswith(prefixes)]


def by_journey(rows):
    groups = defaultdict(list)
    for row in rows:
        groups[row.split()[0]].append(row)
    return groups


def extract(dest, mac, linux=None):
    host = Path("_build/hosts/canvas")
    archive = (host / "roundtrip.txt").read_text()
    bounds = (host / "bounds.txt").read_text()
    ios = lines((host / "ios.txt").read_text(), ("Chart", "XCTest discovered ", "Passed XCTest "))
    require(len(archive.splitlines()) == 214 and len(bounds.splitlines()) == 90 and len(ios) == 167,
            "unexpected canvas population")
    selected = None
    for platform, log in (("macOS", mac), ("Linux", linux)):
        if not log:
            continue
        content = log.read_text()
        require(content.endswith("==> All basis CI gates passed.\n"), f"incomplete {platform} run")
        sections = re.split(r"^==> \[[4-7]/7\].*?\n", content, flags=re.M)
        require(len(sections) == 5, f"missing {platform} stages")
        native = sections[-1]
        require(native.count(archive) == 1 and native.count(bounds) == 1,
                f"wrong {platform} archive or bounds")
        if platform == "macOS":
            run = native.splitlines()
            require(all(line in run for line in ios), "different XCTest run")
        for target, part in zip(("native", "js", "wasm-gc"), sections[1:4]):
            tests, marker, _ = part.partition("MoonBit discovery passed=")
            require(marker, f"missing test discovery {platform} {target}")
            payload = lines(tests, "Canvas")
            # MoonBit tests run independently. Compare in order within each journey.
            require(by_journey(payload) == by_journey(archive.splitlines()),
                    f"different C11 and {platform} {target} journey")
            tests = lines(tests, ("ChartBounds ", "[fluxionlab/basis] test app/canvas_wbtest.mbt:"))
            require(selected is None or selected == tests, f"different discovery or boundaries {platform} {target}")
            selected = tests
            print(platform, target, "C11 matches", len(payload), "bounds", sum(r.startswith("ChartBounds ") for r in tests))
    dest.mkdir(exist_ok=True)
    (dest / "canvas-c11.txt").write_text(archive)
    (dest / "canvas-ios.txt").write_text("\n".join(ios) + "\n")
    (dest / "bounds.txt").write_text(bounds)
    memory = (host / "memory.txt").read_text()
    require(lines(memory, "[fluxionlab/basis] test app/canvas_wbtest.mbt:") ==
            [r for r in selected if r.startswith("[fluxionlab/basis]")], "different native test discovery")
    (dest / "memory.txt").write_text(memory + "\n".join(r for r in selected if r.startswith("ChartBounds ")) + "\n")


def verify(dest):
    c11, ios, memory, bounds = (dest / name for name in ("canvas-c11.txt", "canvas-ios.txt", "memory.txt", "bounds.txt"))
    require(len(c11.read_text().splitlines()) == 214 and len(bounds.read_text().splitlines()) == 90
            and len(ios.read_text().splitlines()) == 167, "wrong record count")
    require(lines(memory.read_text(), "Canvas") == c11.read_text().splitlines(), "different native memory replay")
    require(lines(ios.read_text(),"Passed XCTest ") == ["Passed XCTest passed 5 of 5"], "missing XCTest summary")
    for args in (("moon",memory), ("moon-bounds",memory), ("c11",c11,memory), ("bounds",bounds), ("ios",ios,c11)):
        subprocess.run([sys.executable, "scripts/check-canvas.py", *args], check=True)


if __name__ == "__main__":
    dest, *logs = map(Path, sys.argv[1:])
    if logs:
        extract(dest, *logs)
    verify(dest)
