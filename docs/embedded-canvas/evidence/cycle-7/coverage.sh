#!/bin/bash
set -euo pipefail
# Add 5 frames + 4 packets + 1 exit + 2 pool boundaries to 157 E1–3 rows.
e=docs/embedded-canvas/evidence
tmp=$(mktemp -d "$PWD/_build/tmp/count.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
sed -e 's/==63/==169/' -e 's/mbt:0-3/mbt:0-6/' -e 's/ == 3$/ == 6/' -e "s/startswith(b'CanvasE')/startswith((b'CanvasE', b'CanvasPool '))/" "$e/cycle-4/coverage.sh" >"$tmp/count.sh"
bash "$tmp/count.sh"
bash "$e/cycle-5/population.sh"
python3 - <<'PY'
from pathlib import Path
from subprocess import check_output
import os
for sdk in ('iphoneos','iphonesimulator'):
    app = f'_build/hosts/DerivedData/Build/Products/Release-{sdk}/Basis.app/Basis'
    table = check_output(['nm','-j',app],text=True).splitlines()
    for name in ('_basis_canvas_hold','_chartHold','_basis_canvas_input','_canvas_decode',
                 '-[CounterController stageParagraph:]','-[CounterController beginDraw:]',
                 '-[CounterController endDraw:]','-[CounterController wantsChartCaption]'):
        print(sdk,name,table.count(name))
        assert table.count(name)==1
jdk=Path(os.environ.get('BASIS_JAVA_DEPS','_build/android-source-check'))/'jdk/Contents/Home/bin'
for name in ('Native','CounterActivity$Host'):
    decl=check_output([jdk/'javap','-p','-cp','_build/chart-java/main','lab.fluxion.basis.'+name],text=True)
    for word in ('canvasHold(', 'applyCanvas('):
        lines=[line for line in decl.splitlines() if word in line]
        observed = sorted(line.split(word)[1] for line in lines)
        args = "int, int, double[], int, int, double[]"
        expected = ["int);"] if word=="canvasHold(" else [args + ", double[]);"]
        if name.endswith("$Host") and word=="applyCanvas(":
            expected.append(args + ");")
        assert observed == sorted(expected)
        for line in lines:
            print(name,line)
PY
