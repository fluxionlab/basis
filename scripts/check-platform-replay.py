"""Compare each platform's actual counters with its verified archive replay."""
from pathlib import Path
import re
import sys

android = sys.argv[1] == "--android"
archive, platform, root = sys.argv[2:] if android else sys.argv[1:]
native_count = r" nativeMeasures=([1-9]\d*|0)" if android else ""
expected = {}
archive_rows = Path(archive).read_text().splitlines()
platform_rows = Path(platform).read_text().splitlines()

# The ordinary gestures precede the separate recovery fixtures. Validate them
# against the same input table compiled for C11, XCTest and Android.
def check_steps():
    import ast
    source = Path("src/app/journey_wbtest.mbt").read_text()
    journey = ast.literal_eval(re.search(r"^let journey : [^=]+ = (\[[^\]]*\])", source, re.M)[1])
    archive_steps = [row for row in archive_rows if row.startswith("root=")]
    device_steps = [row for row in platform_rows if row.startswith("Basis trace ") and " step=" in row]
    if not journey or len(journey) != len(archive_steps) or len(journey) != len(device_steps):
        sys.exit(f"wrong journey length: {len(journey)}, C11 {len(archive_steps)}, platform {len(device_steps)}")
    for step, (_, first, second, inputs, commits, reads, colors) in enumerate(journey):
        value = {"1": first, "2": second}[root]
        header = f"root={root} step={step}"
        archive_header = f"{header} value={value} measured={reads} retired={reads-1} stats: "
        device_header = f"Basis trace {header} text={value} measures={reads} "
        commands = commits + 2
        expected = [1, inputs, reads, colors, reads, reads-1, reads*3+1,
                    reads+2 if root == "1" else 3, commands, 32*commits+48*commands,
                    commits, 7, 2, 3, 3, 0, 0]
        if archive_steps[step] != archive_header + " ".join(map(str, expected)):
            sys.exit(f"archive journey disagreement: {archive_steps[step]}")
        match = re.fullmatch(re.escape(device_header) +
            r"layouts=([1-9]\d*) draws=([1-9]\d*) stats=([\d,]+)" + native_count, device_steps[step])
        if not match or (android and not int(match[4])):
            sys.exit(f"platform journey disagreement: {device_steps[step]}")
        actual = list(map(int, match[3].split(",")))
        # Geometry changes depend on actual font advances, checked in platform tests.
        if len(actual) != len(expected) or not 3 <= actual[7] <= reads+2 or (
                actual[:7] + actual[8:] != expected[:7] + expected[8:]):
            sys.exit(f"platform journey counters: {device_steps[step]}")
    print(f"Platform journey root={root} passed={len(journey)} failed=0 unknown=0")


check_steps()

for line in archive_rows:
    if not line.startswith("S"):
        continue
    header = re.match(rf"S([1-5]) root={root} (?:retry=([01]) )?row=(\d+) ", line)
    if not header:
        sys.exit(f"unknown archive trace: {line}")
    key = (int(header[1] + (header[2] or "")), int(header[3]))
    if key in expected:
        sys.exit(f"duplicate archive trace: {key}")
    fields = dict(re.findall(r"(\w+)=(\d+)", line))
    counts = [int(x) for x in re.split("[ ,]", re.split(" stats: | stats=", line)[1])]
    if len(counts) != 17:
        sys.exit(f"unknown statistic vector: {line}")
    measured = int(fields["measured"]) if "measured" in fields else counts[2]
    retired = int(fields["retired"]) if "retired" in fields else measured - 1
    expected[key] = (measured, retired, int(fields["freed"]), counts)

seen = set()
for line in platform_rows:
    if not line.startswith("Basis trace ") or " step=" in line:
        continue
    match = re.fullmatch(
        rf"Basis trace root={root} path=(\d+) row=(\d+) measures=(\d+) retired=(\d+) "
        r"freed=(\d+) layouts=(\d+) draws=(\d+) stats=([\d,]+)" + native_count, line)
    if not match:
        sys.exit(f"unknown platform trace: {line}")
    key = int(match[1]), int(match[2])
    if key in seen or key not in expected:
        sys.exit(f"duplicate or unknown platform trace: {key}")
    seen.add(key)
    measures, retired, freed, ref = expected[key]
    actual = list(map(int, match[8].split(",")))
    # Changed boxes depend on platform font metrics. Check the actual
    # frames in XCTest/instrumentation instead of assuming digit widths.
    if (tuple(map(int, match.group(3, 4, 5))) != (measures, retired, freed)
            or len(actual) != 17 or actual[:7] + actual[8:] != ref[:7] + ref[8:]
            or (key != (5, 6) and (not int(match[6]) or not int(match[7])
                                   or (android and not int(match[9]))))):
        sys.exit(f"platform disagreement: {line} vs {expected[key]}")
if not expected or seen != set(expected):
    sys.exit(f"missing platform recovery rows: {set(expected) - seen}")
print(f"Platform recovery root={root} passed={len(seen)} failed=0 unknown=0")
captions = sorted(line for line in archive_rows if line.startswith("FR03 "))
if not captions or sorted(line for line in platform_rows if line.startswith("FR03 ")) != captions:
    sys.exit("wrong or incomplete platform FR03 captions")
print(f"Platform FR03 root={root} passed={len(captions)} failed=0 unknown=0")
