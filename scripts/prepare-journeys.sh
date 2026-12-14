#!/usr/bin/env bash
# One set of C and Java inputs for the native runner and standalone Android tests.
set -euo pipefail
cd "$(dirname "$0")/.."
hosts="$PWD/_build/hosts"
mkdir -p "$hosts/androidTest"
python3 scripts/passkey-journey.py "$hosts/androidTest/PasskeyJourney.java" > "$hosts/passkey_journey.h"
python3 scripts/journey.py "$hosts/androidTest/Journey.java" > "$hosts/journey.h"
python3 scripts/editor-journey.py "$hosts/androidTest/EditorJourney.java" > "$hosts/editor_journey.h"
python3 scripts/navigation-journey.py "$hosts/androidTest/NavigationJourney.java" > "$hosts/navigation_journey.h"
python3 scripts/canvas-journey.py "$hosts/androidTest/CanvasJourney.java" > "$hosts/canvas_journey.h"
