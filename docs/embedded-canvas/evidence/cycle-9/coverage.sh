#!/bin/bash
set -euo pipefail
# The original 169 rows plus 11 batches, 17 frames, 13 callbacks and four exits.
sed 's/==169/==214/' docs/embedded-canvas/evidence/cycle-7/coverage.sh | bash
