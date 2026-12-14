#!/usr/bin/env bash
# From the clean macOS checkout, after CI. First argument is that run's combined log.
set -euo pipefail
file=${1:?expected G log}
grep -E '^(==>|Editor atom|Editor density|Window edge readers|Window size callback|Confirmed control|MoonBit discovery|Total tests:|ABI |JNI:|PixelEdge passed|Publication passed|K2 (Editor|ListPatch|Slot|Event|Command)|K1/K2 (editor platform|E[23])|K1 E1|K2 E4|KE-C|Passed XCTest|XCTest discovered|UIKit gesture|Standalone|Platform |Editor platform|Android device tests not run|\[fluxionlab/basis\] test app/windowed_test)' "$file"
printf 'Expected rejections: '
grep -c '^Rejected ' "$file"
grep '^Rejected ' "$file" | cut -c1-155
printf 'Warnings: '
awk 'tolower($0) ~ /warning:/ {n++;print} END {print n+0;exit (n>0)}' "$file"
