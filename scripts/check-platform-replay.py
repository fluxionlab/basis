"""Compare each platform's actual counters with its verified archive replay."""
from pathlib import Path
import re
import sys

archive, platform, root = sys.argv[1:]
expected = {}
archive_rows = Path(archive).read_text().splitlines()
platform_rows = Path(platform).read_text().splitlines()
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
        r"freed=(\d+) layouts=(\d+) draws=(\d+) stats=([\d,]+)(?: nativeMeasures=\d+)?", line)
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
            or (key != (5, 6) and (not int(match[6]) or not int(match[7])))):
        sys.exit(f"platform disagreement: {line} vs {expected[key]}")
if not expected or seen != set(expected):
    sys.exit(f"missing platform recovery rows: {set(expected) - seen}")
print(f"Platform recovery root={root} passed={len(seen)} failed=0 unknown=0")
captions = sorted(line for line in archive_rows if line.startswith("FR03 "))
if not captions or sorted(line for line in platform_rows if line.startswith("FR03 ")) != captions:
    sys.exit("wrong or incomplete platform FR03 captions")
print(f"Platform FR03 root={root} passed={len(captions)} failed=0 unknown=0")
