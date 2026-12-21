#!/usr/bin/env bash
# Automated end-to-end verification for the Basis Web live-preview host (`C-01`, `C-02`).
# M-01 complete coverage (7/7 M-01 checks):
#   1. scripts/basis-tool.sh two-level _build/negative.* fallback (R11)
#   2. gen-web-wrapper & --target js --release --deny-warn across all 3 modes / 9 roots,
#      Uint8Array <-> Bytes lossless bridge, rAF wake coalescing, reconnect ext, dispose=1 (R1, R2)
#   3. serve-web / preview-web-ui.sh --port 0 static shell, bundle, assets & --open hook (R3, R4)
#   4. /__assets/<rel_path> path traversal (403) and hidden/metadata (404) security filtering (R4)
#   5. --watch incremental hot-reload SSE state machine (reload / build_error / new-client sync /
#      recovery / --custom ignore( re-validation N-01) (R4)
#   6. Restricted PATH execution with python3 and npm masked/absent (R3)
#   7. Production platforms/web_ui/ ES Module host (wire.js, text_measurer.js, host.js, main.js):
#      structural 14 ViewKind / 17 DownlinkOp check, geometry/inset-border/clipping/hit-through,
#      Button Press + Pointer local coords, rAF coalescing, CanvasView placeholder, A->B->A text
#      lifecycle, ReorderChildren minimal move, live-reload error overlay, reconnect & dispose=1 (R5, R6, R10)
set -euo pipefail

if [[ $# -ne 0 ]]; then
  echo "Usage: $0" >&2
  exit 2
fi

BASIS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASIS_ROOT"
export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

command -v node >/dev/null 2>&1 || { echo "error: node (22+) is required for scripts/test-web-ui.sh" >&2; exit 1; }
command -v moon >/dev/null 2>&1 || { echo "error: moon is required for scripts/test-web-ui.sh" >&2; exit 1; }

bash scripts/ensure-deps.sh "$BASIS_ROOT"

# Structural guard: platforms/web_ui/ must contain zero .c / .h files (R11).
web_c_files="$(find platforms/web_ui \( -name '*.c' -o -name '*.h' \) -print 2>/dev/null || true)"
if [[ -n "$web_c_files" ]]; then
  echo "error: platforms/web_ui/ must not contain C/C-header files:" >&2
  echo "$web_c_files" >&2
  exit 1
fi

ext_base="$(node - "$BASIS_ROOT" <<'JS'
const fs = require("node:fs");
const path = require("node:path");

const basisRoot = fs.realpathSync(process.argv[2]);
const explicit = (process.env.BASIS_EXTERNAL_TMPDIR || "").trim();

function isInside(child, parent) {
  const rel = path.relative(parent, child);
  return rel === "" || (!rel.startsWith("..") && !path.isAbsolute(rel));
}

function overlaps(cand) {
  return isInside(cand, basisRoot) || isInside(basisRoot, cand);
}

if (explicit) {
  fs.mkdirSync(explicit, { recursive: true });
  const real = fs.realpathSync(explicit);
  if (overlaps(real)) {
    console.error(`BASIS_EXTERNAL_TMPDIR must lie strictly outside basis repo (${basisRoot}): ${real}`);
    process.exit(1);
  }
  console.log(real);
  process.exit(0);
}

const rawCands = [
  process.env.TMPDIR || "",
  process.env.RUNNER_TEMP || "",
  "/tmp",
  "/var/tmp",
];
const cands = [];
const seen = new Set();
for (const raw of rawCands) {
  if (!raw.trim()) continue;
  try {
    const real = fs.realpathSync(raw.trim());
    if (seen.has(real)) continue;
    seen.add(real);
    fs.accessSync(real, fs.constants.W_OK);
    cands.push(real);
  } catch {}
}
for (const c of cands) {
  if (!overlaps(c)) {
    console.log(c);
    process.exit(0);
  }
}
for (const c of cands) {
  if (!isInside(c, basisRoot)) {
    console.log(c);
    process.exit(0);
  }
}
console.error(`Could not find writable temp base outside basis repo (${basisRoot})`);
process.exit(1);
JS
)"

ext_root="$(mktemp -d "$ext_base/basis-web-e2e.XXXXXX")"
neg_fixture=""
declare -a bg_pids=()

cleanup() {
  for pid in "${bg_pids[@]:-}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
  done
  if [[ -n "$neg_fixture" && -d "$neg_fixture" ]]; then
    rm -rf "$neg_fixture"
  fi
  if [[ -n "$ext_root" && -d "$ext_root" ]]; then
    chmod -R u+w "$ext_root" >/dev/null 2>&1 || true
    rm -rf "$ext_root"
  fi
}
trap cleanup EXIT

# Confirm ext_root is strictly disjoint from BASIS_ROOT.
node - "$BASIS_ROOT" "$ext_root" <<'JS'
const fs = require("node:fs");
const path = require("node:path");
const basis = fs.realpathSync(process.argv[2]);
const ext = fs.realpathSync(process.argv[3]);
function isInside(a, b) {
  const rel = path.relative(b, a);
  return rel === "" || (!rel.startsWith("..") && !path.isAbsolute(rel));
}
if (isInside(ext, basis) || isInside(basis, ext)) {
  console.error(`External workspace ${ext} overlaps basis root ${basis}`);
  process.exit(1);
}
console.log(`==> [web_ui] Verified disjoint external workspace: ${ext}`);
JS

m01_passed=0
m01_failed=0
m01_unknown=0

# ==============================================================================
# [1/6] scripts/basis-tool.sh two-level _build/negative.* fallback (R11)
# ==============================================================================
echo "==> [web_ui 1/7] Verifying scripts/basis-tool.sh two-level _build/negative.* fallback..."
mkdir -p "$BASIS_ROOT/_build"
neg_fixture="$(mktemp -d "$BASIS_ROOT/_build/negative.webtest.XXXXXX")"
mkdir -p "$neg_fixture/scripts"
cp "$BASIS_ROOT/scripts/basis-tool.sh" "$neg_fixture/scripts/basis-tool.sh"
if [[ -e "$neg_fixture/tools" ]]; then
  echo "error: negative fixture unexpectedly contains tools/" >&2
  exit 1
fi
(
  cd "$neg_fixture"
  bash scripts/basis-tool.sh validate-custom-root \
    "$BASIS_ROOT/docs/ui-v2/custom_root_template.mbt" custom_orders_root
)
rm -rf "$neg_fixture"
neg_fixture=""

# Negative qualification: isolated dir without tools/basis_tool at . or ../.. must fail.
iso_no_tool="$ext_root/no_tool_root/a/b/c"
mkdir -p "$iso_no_tool/scripts"
cp "$BASIS_ROOT/scripts/basis-tool.sh" "$iso_no_tool/scripts/basis-tool.sh"
if (cd "$iso_no_tool" && bash scripts/basis-tool.sh validate-custom-root \
      "$BASIS_ROOT/docs/ui-v2/custom_root_template.mbt" custom_orders_root >/dev/null 2>&1); then
  echo "error: basis-tool.sh unexpectedly succeeded without tools/basis_tool" >&2
  exit 1
fi
m01_passed=$((m01_passed + 1))
echo "    [PASS] basis-tool.sh two-level fallback & negative isolation verified."

# ==============================================================================
# [2/6] gen-web-wrapper & --target js across 3 modes / 9 roots + R2 JS bridge
# ==============================================================================
echo "==> [web_ui 2/7] Preparing read-only external multi-package workspace & assets..."
ro_root="$ext_root/ro_workspace"
ext_theme="$ro_root/shared_theme"
ext_proj="$ro_root/field_notes"
ext_assets="$ext_root/assets"
mkdir -p "$ext_theme/src" "$ext_proj/src/models" "$ext_proj/src/pages" \
  "$ext_assets/icons" "$ext_assets/_drafts" "$ext_root/tmp"
export TMPDIR="$ext_root/tmp"

# Populate hidden/metadata files in external assets dir (aligned with build-ios-ui.sh).
printf 'ds-store\n' > "$ext_assets/.DS_Store"
: > "$ext_assets/icons/.gitkeep"
printf 'thumbs\n' > "$ext_assets/Thumbs.db"
printf 'picasa\n' > "$ext_assets/picasa.ini"
printf 'backup\n' > "$ext_assets/icons/badge.png~"
printf 'draft\n' > "$ext_assets/_drafts/ignored.png"
printf 'secret-outside\n' > "$ext_root/outside_secret.txt"

# Generate valid 24x24 RGBA PNG icons using Node built-in zlib.
node - "$ext_assets/icons/badge.png" "$ext_assets/icons/sub_icon.png" <<'JS'
const fs = require("node:fs");
const zlib = require("node:zlib");

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) {
      c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
  }
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(tag, data) {
  const tagBuf = Buffer.from(tag, "ascii");
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const crcIn = Buffer.concat([tagBuf, data]);
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(crcIn), 0);
  return Buffer.concat([lenBuf, tagBuf, data, crcBuf]);
}

function makePng(w, h, r, g, b) {
  const rows = [];
  for (let y = 0; y < h; y++) {
    const row = Buffer.alloc(1 + w * 4);
    row[0] = 0;
    for (let x = 0; x < w; x++) {
      const off = 1 + x * 4;
      const inside = x >= 4 && x < w - 4 && y >= 4 && y < h - 4;
      row[off] = inside ? r : 241;
      row[off + 1] = inside ? g : 245;
      row[off + 2] = inside ? b : 249;
      row[off + 3] = 255;
    }
    rows.push(row);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  const sig = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  return Buffer.concat([
    sig,
    chunk("IHDR", ihdr),
    chunk("IDAT", zlib.deflateSync(Buffer.concat(rows))),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

fs.writeFileSync(process.argv[2], makePng(24, 24, 37, 99, 235));
fs.writeFileSync(process.argv[3], makePng(16, 16, 16, 185, 129));
JS

cat > "$ext_theme/moon.mod" <<'EOF'
name = "acme/web_shared_theme"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
}
EOF

cat > "$ext_theme/src/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
}
EOF

cat > "$ext_theme/src/theme.mbt" <<'EOF'
///|
pub fn brand_title_prefix() -> String {
  "Field Notes"
}

///|
pub fn brand_primary() -> @ui.Color {
  @ui.Color::rgb(37, 99, 235)
}
EOF

cat > "$ext_proj/moon.mod" <<'EOF'
name = "acme/web_field_notes"
version = "0.1.0"
source = "src"

import {
  "acme/web_shared_theme@0.1.0",
  "fluxionlab/basis@0.1.0",
  "fluxionlab/delta@0.1.0",
  "fluxionlab/layout@0.1.0",
}
EOF

cat > "$ext_proj/moon.work" <<'EOF'
members = [
  ".",
  "../shared_theme",
]
EOF

cat > "$ext_proj/src/models/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/delta/core",
}
EOF

cat > "$ext_proj/src/models/models.mbt" <<'EOF'
///|
pub struct WebNotesState {
  taps : @core.Atom[Int32]
  wakes : @core.Atom[Int32]
}

///|
pub fn WebNotesState::new(ctx : @ui.ViewCtx) -> WebNotesState {
  { taps: ctx.atom(0), wakes: ctx.atom(0) }
}

///|
pub fn WebNotesState::trigger_triple_wake(
  self : WebNotesState,
  ctx : @ui.ViewCtx,
) -> Unit {
  self.taps.update(n => n + 1)
  self.wakes.update(n => n + 3)
  ctx.request_frame()
  ctx.request_frame()
  ctx.request_frame()
}
EOF

cat > "$ext_proj/src/pages/moon.pkg" <<'EOF'
import {
  "acme/web_field_notes/models",
  "acme/web_shared_theme" @theme,
  "fluxionlab/basis/ui",
  "fluxionlab/basis/ui_wire",
  "fluxionlab/layout",
}
EOF

cat > "$ext_proj/src/pages/pages.mbt" <<'EOF'
///|
pub fn field_notes_root(ctx : @ui.ViewCtx) -> Unit {
  let state = @models.WebNotesState::new(ctx)
  @ui.column(ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.percent(1.0), @layout.percent(1.0))
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
  )
  ..a11y(role=@ui_wire.A11yRole::Group, label="External Web Root")
  ..children(col => {
    @ui.image(col, "asset://icons/badge.png")
    ..style(@layout.flex_column().with_size(@layout.px(24.0), @layout.px(24.0)))
    ..a11y(role=@ui_wire.A11yRole::Image, label="External Badge")
    .mount()

    @ui.text(col, () => {
      let prefix = @theme.brand_title_prefix()
      "\{prefix} | taps=\{state.taps.get()} | wakes=\{state.wakes.get()}"
    })
    ..font_size(16.0)
    ..a11y(role=@ui_wire.A11yRole::Text, label="External Summary")
    .mount()

    @ui.static_button(col, "Triple Wake")
    ..background(@theme.brand_primary())
    ..a11y(role=@ui_wire.A11yRole::Button, label="Triple Wake")
    ..on_press(() => state.trigger_triple_wake(col))
    .mount()
  })
  .mount()
}
EOF

# Keep a writable copy BEFORE locking ro_root read-only (used in Slice 5 --watch tests).
cp -R "$ro_root" "$ext_root/rw_workspace"

# Lock external multi-package workspace read-only (chmod -R a-w).
chmod -R a-w "$ro_root"

# Snapshot read-only external tree state before any build/serve calls.
node - "$ro_root" "$ext_root/ro_snapshot_before.json" <<'JS'
const fs = require("node:fs");
const path = require("node:path");
function walk(dir, base, out) {
  for (const name of fs.readdirSync(dir).sort()) {
    const full = path.join(dir, name);
    const rel = path.relative(base, full);
    const st = fs.lstatSync(full);
    out.push({ rel, mode: st.mode, size: st.size, mtimeMs: Math.round(st.mtimeMs) });
    if (st.isDirectory()) walk(full, base, out);
  }
}
const entries = [];
walk(process.argv[2], process.argv[2], entries);
fs.writeFileSync(process.argv[3], JSON.stringify(entries, null, 2));
JS

out_builtin="$ext_root/out_builtin"
out_custom="$ext_root/out_custom"
out_ext="$ext_root/out_ext"

echo "    Building Mode 1 (built-in 7 roots)..."
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" --build-only --out "$out_builtin"

echo "    Building Mode 2 (--custom single-file template) & qualifying negative custom roots..."
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --custom "docs/ui-v2/custom_root_template.mbt" custom_orders_root \
  --build-only --out "$out_custom"

bad_ignore_mbt="$ext_root/bad_ignore.mbt"
cat > "$bad_ignore_mbt" <<'EOF'
///|
pub fn bad_root(ctx : @ui.ViewCtx) -> Unit {
  ignore(1)
  @ui.static_text(ctx, "bad").mount()
}
EOF
if bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
     --custom "$bad_ignore_mbt" bad_root --build-only --out "$ext_root/out_bad1" >/dev/null 2>&1; then
  echo "error: --custom unexpectedly accepted non-comment ignore(" >&2
  exit 1
fi
if bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
     --custom "docs/ui-v2/custom_root_template.mbt" missing_fn_name --build-only --out "$ext_root/out_bad2" >/dev/null 2>&1; then
  echo "error: --custom unexpectedly accepted missing pub fn" >&2
  exit 1
fi

echo "    Building Mode 3 (--external-mod chmod -R a-w via relative paths)..."
(
  cd "$ro_root"
  bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
    --external-mod "field_notes" \
    --entry-pkg pages \
    --entry-fn field_notes_root \
    --build-only \
    --out "$out_ext"
)

# Verify all 9 bridge entries, Uint8Array <-> Bytes, rAF coalescing, reconnect ext & dispose=1 in Node 22+.
node - "$BASIS_ROOT/src/ui_native/entry.mbt" \
  "$out_builtin/bundle.js" "$out_custom/bundle.js" "$out_ext/bundle.js" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const [entryMbtPath, builtinBundlePath, customBundlePath, extBundlePath] = process.argv.slice(2);

// Derive built-in root population structurally from src/ui_native/entry.mbt select_root.
const entrySrc = fs.readFileSync(entryMbtPath, "utf8");
const selectMatch = entrySrc.match(/pub fn select_root\([\s\S]*?\n\}/);
assert(selectMatch, "Could not locate pub fn select_root in src/ui_native/entry.mbt");
const armRegex = /^\s*([0-9]+|_)\s*=>/gm;
const builtinRoots = [];
let unknownArms = 0;
let sawWildcard = false;
for (const m of selectMatch[0].matchAll(armRegex)) {
  if (m[1] === "_") {
    sawWildcard = true;
  } else if (/^\d+$/.test(m[1])) {
    builtinRoots.push(Number(m[1]));
  } else {
    unknownArms++;
  }
}
if (unknownArms > 0 || !sawWildcard || builtinRoots.length === 0) {
  console.error(`UNKNOWN_SELECT_ROOT_POPULATION: unknown=${unknownArms} roots=${JSON.stringify(builtinRoots)}`);
  process.exit(1);
}
assert.deepEqual(builtinRoots, [0, 1, 2, 3, 4, 5, 6]);

function createSandboxHost() {
  let nextTextId = 1;
  let lastMetrics = [0, 0, 0, 0];
  let lastLines = 1;
  const liveTexts = new Map();
  let retireViolations = 0;
  const frames = [];
  const rafQueue = new Map();
  let nextRafId = 1;
  let rafScheduleCalls = 0;
  let rafCancelCalls = 0;

  const host = {
    shape(text, fontSize, hasMaxW, maxW, fontWeight, textAlign, maxLines, ellipsis) {
      const id = nextTextId++;
      const str = String(text ?? "");
      const rawLines = str.split(/\r\n|\r|\n|\u2028|\u2029/);
      const lc = Math.max(1, maxLines > 0 ? Math.min(rawLines.length, maxLines) : rawLines.length);
      const maxChars = rawLines.reduce((acc, l) => Math.max(acc, l.length), 0);
      let w = Math.max(1, maxChars * fontSize * 0.55);
      if (hasMaxW && maxW > 0) w = Math.min(w, maxW);
      const lineH = Math.ceil(fontSize * 1.25);
      const h = lc * lineH;
      lastMetrics = [w, h, fontSize * 0.8, (lc - 1) * lineH + fontSize * 0.8];
      lastLines = lc;
      liveTexts.set(id, { text: str, fontWeight, textAlign, maxLines, ellipsis });
      return id;
    },
    metric(field) {
      return lastMetrics[field] ?? 0.0;
    },
    lineCount() {
      return lastLines;
    },
    retire(id) {
      if (!liveTexts.has(id)) {
        retireViolations++;
        return;
      }
      liveTexts.delete(id);
    },
    submit(u8, length) {
      assert(u8 instanceof Uint8Array, "submit frame must be a Uint8Array");
      assert.equal(u8.byteLength, length, "submit length must match u8.byteLength");
      assert(u8.byteLength >= 32 && (u8.byteLength & 7) === 0, "8-byte aligned >= 32B frame");
      const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
      assert.equal(dv.getUint32(0, true), 0x55534142, "DOWNLINK_MAGIC");
      assert.equal(dv.getInt32(4, true), 1, "PROTOCOL_VERSION");
      assert.equal(dv.getUint32(8, true), u8.byteLength, "header total_bytes");
      frames.push(new Uint8Array(u8));
      return 1;
    },
  };

  const sandbox = {
    Uint8Array,
    ArrayBuffer,
    DataView,
    Map,
    Set,
    Math,
    Number,
    String,
    Boolean,
    Object,
    Array,
    Error,
    TypeError,
    RangeError,
    console,
    setTimeout,
    clearTimeout,
    __BASIS_WEB_HOST__: host,
    requestAnimationFrame(cb) {
      rafScheduleCalls++;
      const id = nextRafId++;
      rafQueue.set(id, cb);
      return id;
    },
    cancelAnimationFrame(id) {
      rafCancelCalls++;
      rafQueue.delete(id);
    },
  };
  sandbox.globalThis = sandbox;
  return {
    sandbox,
    frames,
    liveTexts,
    getRetireViolations: () => retireViolations,
    getRafStats: () => ({ pending: rafQueue.size, scheduled: rafScheduleCalls, cancelled: rafCancelCalls }),
    drainOneRafFrame() {
      const entries = Array.from(rafQueue.entries());
      rafQueue.clear();
      for (const [, cb] of entries) cb();
      return entries.length;
    },
  };
}

function loadBundle(bundlePath) {
  const env = createSandboxHost();
  const code = fs.readFileSync(bundlePath, "utf8");
  vm.runInNewContext(code, env.sandbox, { filename: bundlePath });
  const b = env.sandbox.__BASIS_UI_BRIDGE__;
  assert(b && typeof b === "object", "__BASIS_UI_BRIDGE__ must be installed");
  for (const fnName of [
    "selectRoot",
    "mount",
    "flush",
    "enqueueEvent",
    "canvasPointer",
    "reconnect",
    "dispose",
    "stat",
  ]) {
    assert.equal(typeof env.sandbox[fnName], "function", `globalThis.${fnName} missing`);
    assert.equal(env.sandbox[fnName], b[fnName], `globalThis.${fnName} must match bridge.${fnName}`);
  }
  return env;
}

function encodeEnvironmentChangedSubarray(hostGen, eventSeq, darkMode, w, h, scale, kbInset, fontScale) {
  // Allocate inside a padded ArrayBuffer at non-zero byteOffset (16) to verify zero-copy subarray support.
  const backing = new ArrayBuffer(16 + 104 + 8);
  const view = new Uint8Array(backing, 16, 104);
  const dv = new DataView(backing, 16, 104);
  dv.setUint32(0, 0x45554142, true); // UPLINK_MAGIC
  dv.setInt32(4, 1, true);           // PROTOCOL_VERSION
  dv.setInt32(8, 104, true);         // total_bytes (extended EnvironmentChanged)
  dv.setInt32(12, hostGen, true);
  dv.setInt32(16, eventSeq, true);
  dv.setInt32(20, 0, true);          // view_id = 0
  dv.setInt32(24, 7, true);          // EnvironmentChanged = 7
  dv.setInt32(28, darkMode ? 1 : 0, true);
  dv.setFloat64(32, w, true);
  dv.setFloat64(40, h, true);
  dv.setFloat64(48, scale, true);
  dv.setFloat64(56, 20.0, true);
  dv.setFloat64(64, 0.0, true);
  dv.setFloat64(72, 16.0, true);
  dv.setFloat64(80, 0.0, true);
  dv.setFloat64(88, kbInset, true);
  dv.setFloat64(96, fontScale, true);
  return view;
}

function encodePressEvent(hostGen, eventSeq, viewId) {
  const buf = new ArrayBuffer(32);
  const dv = new DataView(buf);
  dv.setUint32(0, 0x45554142, true);
  dv.setInt32(4, 1, true);
  dv.setInt32(8, 32, true);
  dv.setInt32(12, hostGen, true);
  dv.setInt32(16, eventSeq, true);
  dv.setInt32(20, viewId, true);
  dv.setInt32(24, 1, true); // Press = 1
  dv.setInt32(28, 0, true);
  return new Uint8Array(buf);
}

function findCreatedViewsByKind(frameU8) {
  const dv = new DataView(frameU8.buffer, frameU8.byteOffset, frameU8.byteLength);
  const opCount = dv.getInt32(24, true);
  let off = 32;
  const byKind = new Map();
  for (let i = 0; i < opCount; i++) {
    const opcode = dv.getUint16(off, true);
    const recLen = dv.getInt32(off + 4, true);
    if (opcode === 1) {
      const viewId = dv.getInt32(off + 8, true);
      const kind = dv.getInt32(off + 12, true);
      if (!byKind.has(kind)) byKind.set(kind, []);
      byKind.get(kind).push(viewId);
    }
    off += recLen;
  }
  return byKind;
}

// 1. Test all 7 built-in roots (0..6).
const builtinEnv = loadBundle(builtinBundlePath);
const s1 = builtinEnv.sandbox;
assert.equal(s1.selectRoot(-1), 0);
assert.equal(s1.selectRoot(7), 0);
assert.equal(s1.mount(1, 390, 844, 2, 2, 0, 0, 0, 0), 0, "invalid darkMode=2 must return 0");

let sawCanvasPointerCheck = false;
for (const rk of builtinRoots) {
  builtinEnv.frames.length = 0;
  assert.equal(s1.selectRoot(rk), 1, `selectRoot(${rk})`);
  const inst = s1.mount(1, 390, 844, 2, 0, 20, 0, 16, 0);
  assert(inst > 0, `mount root ${rk}`);
  assert.equal(s1.flush(inst), 1, `initial flush root ${rk}`);
  assert.equal(builtinEnv.frames.length, 1);

  const created = findCreatedViewsByKind(builtinEnv.frames[0]);
  const canvasIds = created.get(13) || [];
  if (canvasIds.length > 0) {
    // Verify synchronous canvasPointer arbitration entry (e.g. endurance_composite_root & media_forms_root).
    const arb = s1.canvasPointer(inst, 1, canvasIds[0], 1, 1, 24.0, 24.0);
    assert(arb >= 0 && arb <= 7, `expected valid canvas arbitration mask, got ${arb}`);
    // Send matching PointerUp (kind=3) so PointerRouter capture/pointer state returns cleanly before reconnect/dispose.
    const arbUp = s1.canvasPointer(inst, 1, canvasIds[0], 1, 3, 24.0, 24.0);
    assert(arbUp >= 0 && arbUp <= 7, `expected valid canvas up arbitration mask, got ${arbUp}`);
    assert.equal(s1.canvasPointer(inst, 1, canvasIds[0], 1, 99, 24.0, 24.0), -1);
    sawCanvasPointerCheck = true;
  }

  // Lossless Uint8Array subarray uplink event + negative rejections.
  const envEv = encodeEnvironmentChangedSubarray(1, 1, true, 390, 844, 2, 260, 1.15);
  assert.equal(s1.enqueueEvent(inst, envEv), 1);
  assert.equal(s1.enqueueEvent(inst, envEv, 999), 0, "mismatched length must fail");
  assert.equal(s1.enqueueEvent(inst, new Uint8Array(32)), 0, "bad magic must fail");
  assert.equal(s1.flush(inst), 1);

  // Extended reconnect (host_gen=2, keyboard_inset=280, font_scale=1.25).
  assert.equal(s1.reconnect(inst, 2, 414, 896, 3, 1, 44, 0, 34, 0, 280, 1.25), 1);
  assert.equal(s1.stat(inst, 14), 2, "stat(14) host_gen === 2");
  assert.equal(s1.flush(inst), 1);
  const reconDv = new DataView(
    builtinEnv.frames[builtinEnv.frames.length - 1].buffer,
    builtinEnv.frames[builtinEnv.frames.length - 1].byteOffset,
    builtinEnv.frames[builtinEnv.frames.length - 1].byteLength
  );
  assert.equal(reconDv.getInt32(12, true), 2, "reconnected frame host_gen === 2");
  assert.equal(reconDv.getInt32(28, true) & 1, 1, "reconnected frame FLAG_FULL_SYNC");

  assert.equal(s1.dispose(inst), 1, `dispose root ${rk} strict clean`);
  assert.equal(builtinEnv.liveTexts.size, 0, `root ${rk} leaked shaped texts`);
  assert.equal(builtinEnv.getRetireViolations(), 0, `root ${rk} retire violations`);
}
assert(sawCanvasPointerCheck, "expected at least one built-in root to exercise canvasPointer");

// 2. Test --custom single-file root.
const customEnv = loadBundle(customBundlePath);
assert.equal(customEnv.sandbox.selectRoot(0), 1);
assert.equal(customEnv.sandbox.selectRoot(1), 0);
const custInst = customEnv.sandbox.mount(1, 390, 844, 2, false, 20, 0, 16, 0);
assert(custInst > 0);
assert.equal(customEnv.sandbox.flush(custInst), 1);
assert.equal(customEnv.sandbox.reconnect(custInst, 2, 390, 844, 2, true, 20, 0, 16, 0, 0, 1.1), 1);
assert.equal(customEnv.sandbox.flush(custInst), 1);
assert.equal(customEnv.sandbox.dispose(custInst), 1);
assert.equal(customEnv.liveTexts.size, 0);
assert.equal(customEnv.getRetireViolations(), 0);

// 3. Test --external-mod multi-package root + rAF 3-into-1 single-frame wake coalescing.
const extEnv = loadBundle(extBundlePath);
const extInst = extEnv.sandbox.mount(1, 390, 844, 2, 0, 20, 0, 16, 0);
assert(extInst > 0);
assert.equal(extEnv.sandbox.flush(extInst), 1);
assert.equal(extEnv.frames.length, 1);

const extCreated = findCreatedViewsByKind(extEnv.frames[0]);
const btnIds = extCreated.get(6) || [];
assert.equal(btnIds.length, 1, "external root Triple Wake button");

// Spy on bridge.flush invocations to verify 3x request_frame() coalesces into 1 rAF -> 1 flush call.
let flushCalls = 0;
const origExtFlush = extEnv.sandbox.__BASIS_UI_BRIDGE__.flush;
extEnv.sandbox.__BASIS_UI_BRIDGE__.flush = (inst) => {
  flushCalls++;
  return origExtFlush(inst);
};
extEnv.sandbox.flush = extEnv.sandbox.__BASIS_UI_BRIDGE__.flush;

// Enqueue Press on Triple Wake button & flush so on_press fires 3x ctx.request_frame().
assert.equal(extEnv.sandbox.enqueueEvent(extInst, encodePressEvent(1, 1, btnIds[0]), 32), 1);
const rafBefore = extEnv.getRafStats();
assert.equal(extEnv.sandbox.flush(extInst), 1);
const framesAfterPressFlush = extEnv.frames.length;
assert.equal(framesAfterPressFlush, 2, "Press mutation emitted incremental frame #2");
const rafAfter = extEnv.getRafStats();
assert.equal(
  rafAfter.scheduled - rafBefore.scheduled,
  1,
  "3x request_frame() in one tick must coalesce into exactly 1 requestAnimationFrame schedule"
);
assert.equal(rafAfter.pending, 1);
const flushCallsBeforeRaf = flushCalls;
assert.equal(extEnv.drainOneRafFrame(), 1);
assert.equal(flushCalls - flushCallsBeforeRaf, 1, "single rAF tick must execute exactly 1 flush");
assert.equal(extEnv.frames.length, framesAfterPressFlush, "idle coalesced flush must emit 0 redundant frames");

// Also verify pending rAF wake is cancelled cleanly on dispose().
assert.equal(extEnv.sandbox.enqueueEvent(extInst, encodePressEvent(1, 2, btnIds[0]), 32), 1);
assert.equal(extEnv.sandbox.flush(extInst), 1);
assert.equal(extEnv.getRafStats().pending, 1);
assert.equal(extEnv.sandbox.dispose(extInst), 1);
assert.equal(extEnv.getRafStats().pending, 0, "dispose must cancel pending rAF wake");
assert.equal(extEnv.liveTexts.size, 0);
assert.equal(extEnv.getRetireViolations(), 0);
JS
m01_passed=$((m01_passed + 1))
echo "    [PASS] All 9 bridge entries (7 built-in + --custom + chmod -R a-w --external-mod), Uint8Array<->Bytes, rAF coalescing & dispose=1 verified."

# ==============================================================================
# [3/6] & [4/6] serve-web --port 0 static serving, --open hook, /__assets/ 403 & 404
# ==============================================================================
echo "==> [web_ui 3/7 & 4/7] Verifying serve-web --port 0 static serving, --open hook & /__assets/ security..."

# Create an assets copy containing a symlink escaping outside assets root to test symlink 403 escape protection.
assets_with_symlink="$ext_root/assets_symlink_test"
cp -R "$ext_assets" "$assets_with_symlink"
ln -s "$ext_root/outside_secret.txt" "$assets_with_symlink/icons/escape_link.png"

opened_url_file="$ext_root/opened_url.txt"
mock_opener="$ext_root/mock_opener.sh"
cat > "$mock_opener" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$1" > "$opened_url_file"
EOF
chmod +x "$mock_opener"

srv_log="$ext_root/serve_ro.log"
BASIS_WEB_BROWSER_OPENER="$mock_opener" bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$ext_proj" \
  --entry-pkg acme/web_field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir "$assets_with_symlink" \
  --port 0 \
  --open > "$srv_log" 2>&1 &
srv_pid=$!
bg_pids+=("$srv_pid")

# Wait for dynamic port line.
srv_port=""
for _ in $(seq 1 100); do
  if ! kill -0 "$srv_pid" 2>/dev/null; then
    echo "error: preview-web-ui.sh exited prematurely:" >&2
    cat "$srv_log" >&2
    exit 1
  fi
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$srv_log" >/dev/null 2>&1; then
    srv_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$srv_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.05
done
[[ -n "$srv_port" && "$srv_port" -gt 0 ]] || {
  echo "error: failed to capture ephemeral --port 0 URL:" >&2
  cat "$srv_log" >&2
  exit 1
}

# Wait briefly for mock opener double-fork write.
for _ in $(seq 1 40); do
  [[ -s "$opened_url_file" ]] && break
  sleep 0.05
done
[[ "$(cat "$opened_url_file" 2>/dev/null || true)" == "http://127.0.0.1:${srv_port}/" ]] || {
  echo "error: --open did not receive dynamic URL http://127.0.0.1:${srv_port}/" >&2
  exit 1
}

node - "$srv_port" "$out_ext/bundle.js" "$assets_with_symlink/icons/badge.png" "$assets_with_symlink/icons/sub_icon.png" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");

const port = Number(process.argv[2]);
const expectedBundleSize = fs.statSync(process.argv[3]).size;
const expectedBadge = fs.readFileSync(process.argv[4]);
const expectedSubIcon = fs.readFileSync(process.argv[5]);

function rawRequest(method, rawPath) {
  return new Promise((resolve, reject) => {
    const req = http.request(
      { host: "127.0.0.1", port, method, path: rawPath, headers: { Connection: "close" } },
      (res) => {
        const chunks = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => {
          resolve({
            status: res.statusCode,
            headers: res.headers,
            body: Buffer.concat(chunks),
          });
        });
      }
    );
    req.on("error", reject);
    req.end();
  });
}

(async () => {
  // Slice 3: static shell, multi-MB bundle & valid assets.
  const indexRes = await rawRequest("GET", "/");
  assert.equal(indexRes.status, 200);
  assert(String(indexRes.headers["content-type"]).includes("text/html"));
  assert(indexRes.body.toString("utf8").includes("basis-viewport"));

  const cssRes = await rawRequest("GET", "/styles.css");
  assert.equal(cssRes.status, 200);
  assert(String(cssRes.headers["content-type"]).includes("text/css"));

  const mainRes = await rawRequest("GET", "/main.js");
  assert.equal(mainRes.status, 200);
  assert(String(mainRes.headers["content-type"]).includes("text/javascript"));

  const bundleRes = await rawRequest("GET", "/__bundle.js");
  assert.equal(bundleRes.status, 200);
  assert(String(bundleRes.headers["content-type"]).includes("text/javascript"));
  assert.equal(bundleRes.body.length, expectedBundleSize, "full multi-MB JS bundle must stream intact");

  const badgeRes = await rawRequest("GET", "/__assets/icons/badge.png");
  assert.equal(badgeRes.status, 200);
  assert.equal(badgeRes.headers["content-type"], "image/png");
  assert(badgeRes.body.equals(expectedBadge), "badge.png byte-for-byte match");

  const subRes = await rawRequest("GET", "/__assets/icons/sub_icon.png");
  assert.equal(subRes.status, 200);
  assert(subRes.body.equals(expectedSubIcon), "sub_icon.png byte-for-byte match");

  const postRes = await rawRequest("POST", "/");
  assert.equal(postRes.status, 405);

  // Slice 4: strict 403 traversal / malformed encodings & 404 hidden/metadata probes.
  const must403 = [
    "/__assets",
    "/__assets/",
    "/__assets/../moon.mod",
    "/__assets/..%2fmoon.mod",
    "/__assets/..%2Fmoon.mod",
    "/__assets/icons/../../moon.mod",
    "/__assets/./icons/badge.png",
    "/__assets/icons/./badge.png",
    "/__assets//icons/badge.png",
    "/__assets/icons//badge.png",
    "/__assets/icons/",
    "/__assets/a%00.png",
    "/__assets/a\\b.png",
    "/__assets/a%5cb.png",
    "/__assets/a%5Cb.png",
    "/__assets/bad%2G.png",
    "/__assets/trail%",
    "/__assets/icons/escape_link.png",
    "/../moon.mod",
    "/%2e%2e/moon.mod",
    "//index.html",
  ];
  const must404 = [
    "/__assets/.DS_Store",
    "/__assets/%2eDS_Store",
    "/__assets/icons/.gitkeep",
    "/__assets/_drafts/ignored.png",
    "/__assets/_drafts",
    "/__assets/Thumbs.db",
    "/__assets/thumbs.db",
    "/__assets/picasa.ini",
    "/__assets/PICASA.INI",
    "/__assets/icons/badge.png~",
    "/__assets/icons/does_not_exist.png",
    "/does_not_exist.js",
  ];

  let unknown = 0;
  let failed = 0;
  for (const p of must403) {
    const r = await rawRequest("GET", p);
    if (!Number.isInteger(r.status)) unknown++;
    else if (r.status !== 403) {
      console.error(`Expected 403 for ${p}, got ${r.status}`);
      failed++;
    }
  }
  for (const p of must404) {
    const r = await rawRequest("GET", p);
    if (!Number.isInteger(r.status)) unknown++;
    else if (r.status !== 404) {
      console.error(`Expected 404 for ${p}, got ${r.status}`);
      failed++;
    }
  }
  if (unknown > 0 || failed > 0) {
    console.error(`ASSET_SECURITY_FAILURE: failed=${failed} unknown=${unknown}`);
    process.exit(1);
  }
})();
JS

kill -TERM "$srv_pid"
wait "$srv_pid" 2>/dev/null || true

# Also verify default --assets-dir fallback (platforms/shared/assets/Article.png) via direct basis-tool.sh serve-web.
def_srv_log="$ext_root/serve_default_assets.log"
bash "$BASIS_ROOT/scripts/basis-tool.sh" serve-web --basis-root "$BASIS_ROOT" --port 0 > "$def_srv_log" 2>&1 &
def_srv_pid=$!
bg_pids+=("$def_srv_pid")
def_port=""
for _ in $(seq 1 100); do
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$def_srv_log" >/dev/null 2>&1; then
    def_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$def_srv_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.05
done
[[ -n "$def_port" && "$def_port" -gt 0 ]] || { echo "error: default serve-web failed to bind" >&2; exit 1; }
node - "$def_port" "$BASIS_ROOT/platforms/shared/assets/Article.png" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");
const port = Number(process.argv[2]);
const expected = fs.readFileSync(process.argv[3]);
(async () => {
  const body = await new Promise((resolve, reject) => {
    http.get({ host: "127.0.0.1", port, path: "/__assets/Article.png" }, (res) => {
      assert.equal(res.statusCode, 200);
      assert.equal(res.headers["content-type"], "image/png");
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => resolve(Buffer.concat(chunks)));
    }).on("error", reject);
  });
  assert(body.equals(expected), "default platforms/shared/assets/Article.png match");
})();
JS
kill -TERM "$def_srv_pid"
wait "$def_srv_pid" 2>/dev/null || true

# Verify read-only external tree had ZERO writes after both --build-only and serve-web --port 0!
node - "$ro_root" "$ext_root/ro_snapshot_before.json" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
function walk(dir, base, out) {
  for (const name of fs.readdirSync(dir).sort()) {
    const full = path.join(dir, name);
    const rel = path.relative(base, full);
    const st = fs.lstatSync(full);
    out.push({ rel, mode: st.mode, size: st.size, mtimeMs: Math.round(st.mtimeMs) });
    if (st.isDirectory()) walk(full, base, out);
  }
}
const after = [];
walk(process.argv[2], process.argv[2], after);
const before = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
assert.deepEqual(after, before, "Read-only external repository tree was unexpectedly mutated");
JS

m01_passed=$((m01_passed + 2))
echo "    [PASS] serve-web --port 0 static serving, default assets fallback, 403/404 filters & 0-write proof verified."

# ==============================================================================
# [5/6] --watch incremental rebuild SSE reload / build_error / recovery + N-01
# ==============================================================================
echo "==> [web_ui 5/7] Verifying --watch SSE reload / build_error / survival / recovery & --custom N-01..."
rw_proj="$ext_root/rw_workspace/field_notes"
rw_theme="$ext_root/rw_workspace/shared_theme"
rw_assets="$ext_root/rw_assets"
cp -R "$ext_assets" "$rw_assets"
watch_log="$ext_root/serve_watch.log"

bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$rw_proj" \
  --entry-pkg acme/web_field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir "$rw_assets" \
  --port 0 \
  --watch > "$watch_log" 2>&1 &
watch_pid=$!
bg_pids+=("$watch_pid")

watch_port=""
for _ in $(seq 1 120); do
  if ! kill -0 "$watch_pid" 2>/dev/null; then
    echo "error: --watch server exited prematurely:" >&2
    cat "$watch_log" >&2
    exit 1
  fi
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$watch_log" >/dev/null 2>&1; then
    watch_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$watch_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.05
done
[[ -n "$watch_port" && "$watch_port" -gt 0 ]] || { echo "error: --watch failed to bind" >&2; exit 1; }

node - "$watch_port" "$rw_proj/src/pages/pages.mbt" "$rw_theme/src/theme.mbt" "$rw_assets" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");

const port = Number(process.argv[2]);
const pagesMbtPath = process.argv[3];
const themeMbtPath = process.argv[4];
const rwAssetsDir = process.argv[5];
const origPages = fs.readFileSync(pagesMbtPath, "utf8");

function openSseClient() {
  const events = [];
  const waiters = [];
  let buffer = "";
  let req = null;

  function pushEvent(ev) {
    if (waiters.length > 0 && waiters[0].pred(ev)) {
      const w = waiters.shift();
      clearTimeout(w.timer);
      w.resolve(ev);
      return;
    }
    events.push(ev);
  }

  const ready = new Promise((resolve, reject) => {
    req = http.get({ host: "127.0.0.1", port, path: "/__events" }, (res) => {
      assert.equal(res.statusCode, 200);
      assert(String(res.headers["content-type"]).includes("text/event-stream"));
      res.setEncoding("utf8");
      res.on("data", (chunk) => {
        buffer += chunk;
        let idx;
        while ((idx = buffer.indexOf("\n\n")) >= 0) {
          const block = buffer.slice(0, idx);
          buffer = buffer.slice(idx + 2);
          let eventName = "message";
          const dataLines = [];
          for (const line of block.split("\n")) {
            if (line.startsWith("event:")) eventName = line.slice(6).trim();
            else if (line.startsWith("data:")) dataLines.push(line.slice(5).trim());
          }
          if (!["connected", "reload", "build_error"].includes(eventName)) {
            console.error(`UNKNOWN_SSE_EVENT: ${eventName}`);
            process.exit(1);
          }
          pushEvent({ event: eventName, data: JSON.parse(dataLines.join("\n")) });
        }
      });
      resolve();
    });
    req.on("error", reject);
  });

  function nextMatching(pred, label, timeoutMs = 15000) {
    while (events.length > 0) {
      const ev = events.shift();
      if (pred(ev)) return Promise.resolve(ev);
    }
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        reject(new Error(`Timed out waiting for SSE ${label}`));
      }, timeoutMs);
      waiters.push({ pred, resolve, timer });
    });
  }

  function close() {
    if (req) req.destroy();
  }

  return { ready, nextMatching, close };
}

function fetchBundleText() {
  return new Promise((resolve, reject) => {
    http.get({ host: "127.0.0.1", port, path: "/__bundle.js" }, (res) => {
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => {
        assert.equal(res.statusCode, 200);
        resolve(Buffer.concat(chunks).toString("utf8"));
      });
    }).on("error", reject);
  });
}

(async () => {
  const sse1 = openSseClient();
  await sse1.ready;
  const conn1 = await sse1.nextMatching((e) => e.event === "connected", "connected");
  assert.equal(conn1.data.gen, 1);

  // 1. Valid edit in main external package -> SSE reload + updated JS bundle.
  const v2Pages = origPages.replace('"Triple Wake"', '"Triple Wake HotV2"');
  fs.writeFileSync(pagesMbtPath, v2Pages);
  const rel1 = await sse1.nextMatching((e) => e.event === "reload", "reload after pages.mbt edit");
  assert(rel1.data.gen >= 2);
  const bundleV2 = await fetchBundleText();
  assert(bundleV2.includes("Triple Wake HotV2"), "rebuilt bundle must contain updated label");

  // 2. Valid edit in sibling moon.work member package -> SSE reload.
  const origTheme = fs.readFileSync(themeMbtPath, "utf8");
  fs.writeFileSync(themeMbtPath, origTheme.replace('"Field Notes"', '"Field Notes SiblingV2"'));
  const relSibling = await sse1.nextMatching((e) => e.event === "reload", "reload after moon.work sibling edit");
  assert(relSibling.data.gen > rel1.data.gen);
  assert((await fetchBundleText()).includes("Field Notes SiblingV2"));

  // 3. Inject syntax error on line 3 of pages.mbt -> SSE build_error, server stays alive, previous bundle preserved.
  const brokenPages = "///|\npub fn field_notes_root(ctx : @ui.ViewCtx) -> Unit {\n  let broken_syntax = (\n}\n";
  fs.writeFileSync(pagesMbtPath, brokenPages);
  const errEv = await sse1.nextMatching((e) => e.event === "build_error", "build_error after syntax injection");
  assert(String(errEv.data.file).endsWith("pages.mbt"), `expected file ending with pages.mbt, got ${errEv.data.file}`);
  assert(Number.isInteger(errEv.data.line) && errEv.data.line >= 3, `expected line >= 3, got ${errEv.data.line}`);

  // Last good bundle must remain served while in error state.
  const bundleDuringErr = await fetchBundleText();
  assert(bundleDuringErr.includes("Triple Wake HotV2"));

  // Newly connected SSE client must immediately receive connected + active build_error.
  const sse2 = openSseClient();
  await sse2.ready;
  await sse2.nextMatching((e) => e.event === "connected", "sse2 connected");
  const syncErr = await sse2.nextMatching((e) => e.event === "build_error", "sse2 synced build_error");
  assert(String(syncErr.data.file).endsWith("pages.mbt"));

  // 4. Fix syntax error -> automatic recovery SSE reload!
  const v3Pages = origPages.replace('"Triple Wake"', '"Triple Wake RecoveredV3"');
  fs.writeFileSync(pagesMbtPath, v3Pages);
  const relRecovered = await sse1.nextMatching((e) => e.event === "reload", "reload after syntax fix");
  await sse2.nextMatching((e) => e.event === "reload", "sse2 reload after syntax fix");
  assert(relRecovered.data.gen > relSibling.data.gen);
  assert((await fetchBundleText()).includes("Triple Wake RecoveredV3"));

  // 5. Modify --assets-dir file -> fast asset-only SSE reload & served via /__assets/.
  fs.writeFileSync(path.join(rwAssetsDir, "icons", "hot_note.txt"), "hot-asset-v1\n");
  const relAsset = await sse1.nextMatching((e) => e.event === "reload", "reload after --assets-dir change");
  assert(relAsset.data.gen > relRecovered.data.gen);
  const hotAssetBody = await new Promise((resolve, reject) => {
    http.get({ host: "127.0.0.1", port, path: "/__assets/icons/hot_note.txt" }, (res) => {
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => {
        assert.equal(res.statusCode, 200);
        resolve(Buffer.concat(chunks).toString("utf8"));
      });
    }).on("error", reject);
  });
  assert.equal(hotAssetBody, "hot-asset-v1\n");

  sse1.close();
  sse2.close();
})();
JS

kill -TERM "$watch_pid"
wait "$watch_pid" 2>/dev/null || true

# Also verify --custom --watch pre-build re-validation & moon.pkg auto-import sync (review note N-01).
rw_custom="$ext_root/hot_custom_root.mbt"
cp "$BASIS_ROOT/docs/ui-v2/custom_root_template.mbt" "$rw_custom"
cust_watch_log="$ext_root/serve_custom_watch.log"

bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --custom "$rw_custom" custom_orders_root \
  --port 0 \
  --watch > "$cust_watch_log" 2>&1 &
cust_watch_pid=$!
bg_pids+=("$cust_watch_pid")

cust_watch_port=""
for _ in $(seq 1 120); do
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$cust_watch_log" >/dev/null 2>&1; then
    cust_watch_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$cust_watch_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.05
done
[[ -n "$cust_watch_port" && "$cust_watch_port" -gt 0 ]] || { echo "error: --custom --watch failed to bind" >&2; exit 1; }

node - "$cust_watch_port" "$rw_custom" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");

const port = Number(process.argv[2]);
const customPath = process.argv[3];
const origSrc = fs.readFileSync(customPath, "utf8");

function waitSseEvents() {
  const queue = [];
  const waiters = [];
  let buf = "";
  const req = http.get({ host: "127.0.0.1", port, path: "/__events" }, (res) => {
    res.setEncoding("utf8");
    res.on("data", (chunk) => {
      buf += chunk;
      let idx;
      while ((idx = buf.indexOf("\n\n")) >= 0) {
        const block = buf.slice(0, idx);
        buf = buf.slice(idx + 2);
        let event = "message";
        const data = [];
        for (const l of block.split("\n")) {
          if (l.startsWith("event:")) event = l.slice(6).trim();
          else if (l.startsWith("data:")) data.push(l.slice(5).trim());
        }
        const item = { event, data: JSON.parse(data.join("\n")) };
        if (waiters.length > 0 && waiters[0].pred(item)) {
          const w = waiters.shift();
          clearTimeout(w.t);
          w.resolve(item);
        } else {
          queue.push(item);
        }
      }
    });
  });
  return {
    next(pred, label) {
      while (queue.length > 0) {
        const it = queue.shift();
        if (pred(it)) return Promise.resolve(it);
      }
      return new Promise((resolve, reject) => {
        const t = setTimeout(() => reject(new Error(`Timeout waiting for ${label}`)), 15000);
        waiters.push({ pred, resolve, t });
      });
    },
    close: () => req.destroy(),
  };
}

(async () => {
  const sse = waitSseEvents();
  await sse.next((e) => e.event === "connected", "custom connected");

  // Inject forbidden ignore( into custom single-file root -> must emit build_error (N-01).
  const withIgnore = origSrc.replace(
    "let orders = ctx.atom(0)",
    "ignore(99)\n  let orders = ctx.atom(0)"
  );
  fs.writeFileSync(customPath, withIgnore);
  const errEv = await sse.next((e) => e.event === "build_error", "custom ignore( build_error");
  assert.equal(errEv.data.file, "hot_custom_root.mbt");
  assert.equal(errEv.data.code, "forbidden_ignore");
  assert(errEv.data.line >= 5);

  // Fix custom root AND introduce @headless.version() (requiring gen-custom-root-pkg re-sync!).
  const fixedWithHeadless = origSrc.replace(
    '"Basis v2 Custom Root Ready"',
    '"Custom Ready Headless=" + @headless.version()'
  );
  fs.writeFileSync(customPath, fixedWithHeadless);
  await sse.next((e) => e.event === "reload", "custom reload after fix + @headless auto-import");

  const bundleText = await new Promise((resolve, reject) => {
    http.get({ host: "127.0.0.1", port, path: "/__bundle.js" }, (res) => {
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    }).on("error", reject);
  });
  assert(bundleText.includes("Custom Ready Headless="));
  sse.close();
})();
JS

kill -TERM "$cust_watch_pid"
wait "$cust_watch_pid" 2>/dev/null || true

m01_passed=$((m01_passed + 1))
echo "    [PASS] --watch SSE reload / build_error / new-client sync / recovery & --custom N-01 verified."

# ==============================================================================
# [6/6] Restricted PATH without python3 or npm (R3, C-01)
# ==============================================================================
echo "==> [web_ui 6/7] Verifying preview-web-ui.sh under restricted PATH without python3 or npm..."

# Mode A: Trap shadow executables at front of PATH that fail immediately if invoked.
trap_bin="$ext_root/trap_bin"
mkdir -p "$trap_bin"
for forbidden in python3 python npm npx; do
  cat > "$trap_bin/$forbidden" <<EOF
#!/usr/bin/env bash
echo "FORBIDDEN_RUNTIME_INVOKED: $forbidden" >&2
exit 97
EOF
  chmod +x "$trap_bin/$forbidden"
done

PATH="$trap_bin:$PATH" bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$ext_proj" \
  --entry-pkg acme/web_field_notes/pages \
  --entry-fn field_notes_root \
  --build-only \
  --out "$ext_root/out_restricted_trap"
[[ -s "$ext_root/out_restricted_trap/bundle.js" ]] || {
  echo "error: trap-PATH preview-web-ui.sh did not emit bundle.js" >&2
  exit 1
}

# Mode B: Clean-room symlink PATH where python3, python, npm, npx do not exist at all.
clean_bin="$ext_root/clean_bin"
mkdir -p "$clean_bin"
IFS=':' read -r -a path_dirs <<< "$PATH"
for dir in "${path_dirs[@]}"; do
  [[ -d "$dir" && "$dir" != "$trap_bin" ]] || continue
  for entry in "$dir"/*; do
    [[ -x "$entry" && ! -d "$entry" ]] || continue
    base="$(basename "$entry")"
    case "$base" in
      python|python2*|python3*|npm|npx|pnpm|yarn) continue ;;
    esac
    if [[ ! -e "$clean_bin/$base" ]]; then
      ln -s "$entry" "$clean_bin/$base" 2>/dev/null || true
    fi
  done
done

if PATH="$clean_bin" command -v python3 >/dev/null 2>&1 || PATH="$clean_bin" command -v npm >/dev/null 2>&1; then
  echo "error: clean_bin unexpectedly still exposes python3 or npm" >&2
  exit 1
fi

PATH="$clean_bin" bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --build-only \
  --out "$ext_root/out_restricted_clean"
[[ -s "$ext_root/out_restricted_clean/bundle.js" ]] || {
  echo "error: clean-PATH preview-web-ui.sh did not emit bundle.js" >&2
  exit 1
}

m01_passed=$((m01_passed + 1))
echo "    [PASS] Restricted PATH (trap shadow + python3/npm-absent clean PATH) verified."

# ==============================================================================
# [7/7] Production platforms/web_ui/ ES Module host, DOM geometry, hit-through,
#       events, rAF coalescing, error overlay, reconnect & dispose=1 (R5, R6, R10)
# ==============================================================================
echo "==> [web_ui 7/7] Verifying production platforms/web_ui/ ES Modules across built-in, --custom & read-only --external-mod..."

node - \
  "$BASIS_ROOT/platforms/web_ui" \
  "$BASIS_ROOT/src/ui_wire/pkg.generated.mbti" \
  "$out_builtin/bundle.js" \
  "$out_custom/bundle.js" \
  "$out_ext/bundle.js" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { pathToFileURL } = require("node:url");

const [webUiDir, wireMbtiPath, builtinBundlePath, customBundlePath, extBundlePath] = process.argv.slice(2);

function createMockClassList() {
  const set = new Set();
  return {
    add: (...names) => names.forEach((n) => set.add(n)),
    remove: (...names) => names.forEach((n) => set.delete(n)),
    contains: (n) => set.has(n),
    toArray: () => Array.from(set),
  };
}

function createMockElement(tagName) {
  const attrs = new Map();
  const listeners = new Map();
  const style = {};
  const el = {
    tagName: String(tagName).toUpperCase(),
    parentNode: null,
    children: [],
    childNodes: [],
    style,
    classList: createMockClassList(),
    value: "",
    hidden: false,
    _textContent: "",
    clientWidth: 390,
    clientHeight: 844,
    setAttribute(name, val) {
      attrs.set(String(name), String(val));
    },
    getAttribute(name) {
      return attrs.has(String(name)) ? attrs.get(String(name)) : null;
    },
    removeAttribute(name) {
      attrs.delete(String(name));
    },
    hasAttribute(name) {
      return attrs.has(String(name));
    },
    appendChild(child) {
      if (child.parentNode && child.parentNode !== el) {
        child.parentNode.removeChild(child);
      }
      const existing = el.children.indexOf(child);
      if (existing >= 0) el.children.splice(existing, 1);
      el.children.push(child);
      el.childNodes = el.children;
      child.parentNode = el;
      return child;
    },
    insertBefore(child, refNode) {
      if (!refNode) return el.appendChild(child);
      if (child.parentNode && child.parentNode !== el) {
        child.parentNode.removeChild(child);
      }
      const prevIdx = el.children.indexOf(child);
      if (prevIdx >= 0) el.children.splice(prevIdx, 1);
      const refIdx = el.children.indexOf(refNode);
      if (refIdx < 0) {
        el.children.push(child);
      } else {
        el.children.splice(refIdx, 0, child);
      }
      el.childNodes = el.children;
      child.parentNode = el;
      return child;
    },
    removeChild(child) {
      const idx = el.children.indexOf(child);
      if (idx >= 0) {
        el.children.splice(idx, 1);
        el.childNodes = el.children;
        child.parentNode = null;
      }
      return child;
    },
    addEventListener(type, fn) {
      if (!listeners.has(type)) listeners.set(type, []);
      listeners.get(type).push(fn);
    },
    removeEventListener(type, fn) {
      const list = listeners.get(type);
      if (!list) return;
      const idx = list.indexOf(fn);
      if (idx >= 0) list.splice(idx, 1);
    },
    dispatchEvent(ev) {
      const event = {
        target: el,
        currentTarget: el,
        propagationStopped: false,
        stopPropagation() {
          this.propagationStopped = true;
        },
        ...ev,
      };
      let node = el;
      while (node) {
        event.currentTarget = node;
        const list = node._listeners?.get(event.type) || [];
        for (const fn of list.slice()) {
          fn(event);
        }
        if (event.propagationStopped) break;
        node = node.parentNode;
      }
      return true;
    },
    getBoundingClientRect() {
      let x = parseFloat(style.left) || 0;
      let y = parseFloat(style.top) || 0;
      let p = el.parentNode;
      while (p && p.style) {
        x += parseFloat(p.style.left) || 0;
        y += parseFloat(p.style.top) || 0;
        p = p.parentNode;
      }
      return {
        left: x,
        top: y,
        width: parseFloat(style.width) || 0,
        height: parseFloat(style.height) || 0,
        right: x + (parseFloat(style.width) || 0),
        bottom: y + (parseFloat(style.height) || 0),
      };
    },
    _listeners: listeners,
  };
  Object.defineProperty(el, "textContent", {
    get() {
      return el._textContent;
    },
    set(val) {
      el._textContent = String(val ?? "");
      if (el._textContent === "") {
        for (const c of el.children) c.parentNode = null;
        el.children = [];
        el.childNodes = el.children;
      }
    },
  });
  return el;
}

function containsNode(ancestor, node) {
  let cur = node;
  while (cur) {
    if (cur === ancestor) return true;
    cur = cur.parentNode || null;
  }
  return false;
}

function createMockDocument() {
  const byId = new Map();
  let activeElement = null;
  let blurCount = 0;

  function maybeBlurMovedSubtree(node) {
    if (activeElement && containsNode(node, activeElement)) {
      blurCount += 1;
      activeElement = null;
    }
  }

  function createEl(tagName) {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    const el = {
      tagName: String(tagName).toUpperCase(),
      parentNode: null,
      children: [],
      childNodes: [],
      style,
      classList: createMockClassList(),
      value: "",
      hidden: false,
      _textContent: "",
      clientWidth: 390,
      clientHeight: 844,
      setAttribute(name, val) {
        attrs.set(String(name), String(val));
      },
      getAttribute(name) {
        return attrs.has(String(name)) ? attrs.get(String(name)) : null;
      },
      removeAttribute(name) {
        attrs.delete(String(name));
      },
      hasAttribute(name) {
        return attrs.has(String(name));
      },
      focus() {
        activeElement = el;
      },
      blur() {
        if (activeElement === el) {
          activeElement = null;
          blurCount += 1;
        }
      },
      contains(node) {
        return containsNode(el, node);
      },
      appendChild(child) {
        if (child.parentNode) {
          // Real browsers detach and blur focused subtrees when passed as moved node to appendChild.
          maybeBlurMovedSubtree(child);
          const prevList = child.parentNode.children;
          const existing = prevList.indexOf(child);
          if (existing >= 0) prevList.splice(existing, 1);
          child.parentNode.childNodes = prevList;
        }
        el.children.push(child);
        el.childNodes = el.children;
        child.parentNode = el;
        return child;
      },
      insertBefore(child, refNode) {
        if (!refNode) return el.appendChild(child);
        if (child.parentNode) {
          // Real browsers detach and blur focused subtrees when passed as moved node to insertBefore.
          maybeBlurMovedSubtree(child);
          const prevList = child.parentNode.children;
          const existing = prevList.indexOf(child);
          if (existing >= 0) prevList.splice(existing, 1);
          child.parentNode.childNodes = prevList;
        }
        const refIdx = el.children.indexOf(refNode);
        if (refIdx < 0) {
          el.children.push(child);
        } else {
          el.children.splice(refIdx, 0, child);
        }
        el.childNodes = el.children;
        child.parentNode = el;
        return child;
      },
      removeChild(child) {
        const idx = el.children.indexOf(child);
        if (idx >= 0) {
          maybeBlurMovedSubtree(child);
          el.children.splice(idx, 1);
          el.childNodes = el.children;
          child.parentNode = null;
        }
        return child;
      },
      addEventListener(type, fn) {
        if (!listeners.has(type)) listeners.set(type, []);
        listeners.get(type).push(fn);
      },
      removeEventListener(type, fn) {
        const list = listeners.get(type);
        if (!list) return;
        const idx = list.indexOf(fn);
        if (idx >= 0) list.splice(idx, 1);
      },
      dispatchEvent(ev) {
        const event = {
          target: el,
          currentTarget: el,
          propagationStopped: false,
          stopPropagation() {
            this.propagationStopped = true;
          },
          ...ev,
        };
        let node = el;
        while (node) {
          event.currentTarget = node;
          const list = node._listeners?.get(event.type) || [];
          for (const fn of list.slice()) {
            fn(event);
          }
          if (event.propagationStopped) break;
          node = node.parentNode;
        }
        return true;
      },
      getBoundingClientRect() {
        let x = parseFloat(style.left) || 0;
        let y = parseFloat(style.top) || 0;
        let p = el.parentNode;
        while (p && p.style) {
          x += parseFloat(p.style.left) || 0;
          y += parseFloat(p.style.top) || 0;
          p = p.parentNode;
        }
        return {
          left: x,
          top: y,
          width: parseFloat(style.width) || 0,
          height: parseFloat(style.height) || 0,
          right: x + (parseFloat(style.width) || 0),
          bottom: y + (parseFloat(style.height) || 0),
        };
      },
      _listeners: listeners,
    };
    Object.defineProperty(el, "textContent", {
      get() {
        return el._textContent;
      },
      set(val) {
        el._textContent = String(val ?? "");
        if (el._textContent === "") {
          for (const c of el.children) {
            maybeBlurMovedSubtree(c);
            c.parentNode = null;
          }
          el.children = [];
          el.childNodes = el.children;
        }
      },
    });
    return el;
  }

  const viewport = createEl("div");
  viewport.setAttribute("id", "basis-viewport");
  byId.set("basis-viewport", viewport);

  const errBox = createEl("div");
  errBox.setAttribute("id", "basis-build-error");
  errBox.hidden = true;
  const errLoc = createEl("span");
  errLoc.setAttribute("id", "basis-build-error-loc");
  const errMsg = createEl("div");
  errMsg.setAttribute("id", "basis-build-error-msg");
  const errRaw = createEl("pre");
  errRaw.setAttribute("id", "basis-build-error-raw");
  byId.set("basis-build-error", errBox);
  byId.set("basis-build-error-loc", errLoc);
  byId.set("basis-build-error-msg", errMsg);
  byId.set("basis-build-error-raw", errRaw);

  return {
    createElement: createEl,
    getElementById: (id) => byId.get(id) ?? null,
    get activeElement() {
      return activeElement;
    },
    get blurCount() {
      return blurCount;
    },
    resetBlurCount() {
      blurCount = 0;
    },
    head: createEl("head"),
    body: createEl("body"),
    viewport,
    errBox,
    errLoc,
    errMsg,
    errRaw,
  };
}

function createMockCanvas() {
  let font = "400 14px sans-serif";
  return {
    getContext(kind) {
      if (kind !== "2d") return null;
      return {
        get font() {
          return font;
        },
        set font(v) {
          font = String(v);
        },
        measureText(str) {
          const m = font.match(/(\d+(?:\.\d+)?)px/);
          const size = m ? parseFloat(m[1]) : 14;
          let width = 0;
          for (const ch of String(str ?? "")) {
            const cp = ch.codePointAt(0) ?? 0;
            width += cp > 0x2e7f ? size : size * 0.56;
          }
          return { width };
        },
      };
    },
  };
}

function hitTest(rootEl, x, y) {
  function walk(node) {
    for (let i = node.children.length - 1; i >= 0; i--) {
      const child = node.children[i];
      const hit = walk(child);
      if (hit) return hit;
    }
    if (node === rootEl) return null;
    if (node.style.pointerEvents === "none") return null;
    const r = node.getBoundingClientRect();
    if (x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) {
      return node;
    }
    return null;
  }
  return walk(rootEl);
}

function loadBundleWithHost(bundlePath, hostGlobal) {
  const rafQueue = new Map();
  let nextRafId = 1;
  let rafScheduledCount = 0;
  const sandbox = {
    Uint8Array,
    ArrayBuffer,
    DataView,
    Map,
    Set,
    Math,
    Number,
    String,
    Boolean,
    Object,
    Array,
    Error,
    TypeError,
    RangeError,
    Intl,
    console,
    setTimeout,
    clearTimeout,
    __BASIS_WEB_HOST__: hostGlobal,
    requestAnimationFrame(cb) {
      rafScheduledCount++;
      const id = nextRafId++;
      rafQueue.set(id, cb);
      return id;
    },
    cancelAnimationFrame(id) {
      rafQueue.delete(id);
    },
  };
  sandbox.globalThis = sandbox;
  const code = fs.readFileSync(bundlePath, "utf8");
  vm.runInNewContext(code, sandbox, { filename: bundlePath });
  return {
    sandbox,
    bridge: sandbox.__BASIS_UI_BRIDGE__,
    getRafScheduledCount: () => rafScheduledCount,
    getPendingRafCount: () => rafQueue.size,
    drainOneRafFrame() {
      const batch = Array.from(rafQueue.entries());
      rafQueue.clear();
      for (const [, cb] of batch) cb();
      return batch.length;
    },
  };
}

function parseEnumVariants(src, enumName) {
  const re = new RegExp(`pub\\(all\\) enum ${enumName} \\{([\\s\\S]*?)\\n\\}`);
  const match = src.match(re);
  assert(match, `Could not find enum ${enumName} in pkg.generated.mbti`);
  const variants = [];
  for (const line of match[1].split("\n")) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    const nameMatch = trimmed.match(/^([A-Za-z_][A-Za-z0-9_]*)/);
    if (nameMatch) variants.push(nameMatch[1]);
  }
  return variants;
}

function encodeSyntheticFrame({ hostGen = 1, frameSeq = 1, baseSeq = 0, flags = 1, records = [] }) {
  const recTotal = records.reduce((acc, r) => acc + r.byteLength, 0);
  const totalBytes = 32 + recTotal;
  const buf = new ArrayBuffer(totalBytes);
  const u8 = new Uint8Array(buf);
  const dv = new DataView(buf);
  dv.setUint32(0, 0x55534142, true);
  dv.setInt32(4, 1, true);
  dv.setUint32(8, totalBytes, true);
  dv.setInt32(12, hostGen, true);
  dv.setInt32(16, frameSeq, true);
  dv.setInt32(20, baseSeq, true);
  dv.setInt32(24, records.length, true);
  dv.setInt32(28, flags, true);
  let off = 32;
  for (const r of records) {
    u8.set(r, off);
    off += r.byteLength;
  }
  return u8;
}

function recCreateView(viewId, kind) {
  const b = new ArrayBuffer(16);
  const dv = new DataView(b);
  dv.setUint16(0, 1, true);
  dv.setUint16(2, 0, true);
  dv.setInt32(4, 16, true);
  dv.setInt32(8, viewId, true);
  dv.setInt32(12, kind, true);
  return new Uint8Array(b);
}

function recDestroyView(viewId) {
  const b = new ArrayBuffer(16);
  const dv = new DataView(b);
  dv.setUint16(0, 9, true);
  dv.setUint16(2, 0, true);
  dv.setInt32(4, 16, true);
  dv.setInt32(8, viewId, true);
  dv.setInt32(12, 0, true);
  return new Uint8Array(b);
}

function recSetShapedText(viewId, shapedTextId, text) {
  const units = text.length;
  const strBytes = units * 2;
  const alignedStr = (strBytes + 7) & ~7;
  const recLen = 32 + alignedStr;
  const b = new ArrayBuffer(recLen);
  const dv = new DataView(b);
  dv.setUint16(0, 7, true);
  dv.setUint16(2, 0, true);
  dv.setInt32(4, recLen, true);
  dv.setInt32(8, viewId, true);
  dv.setInt32(12, shapedTextId, true);
  dv.setUint32(16, 0x0f172aff, true);
  dv.setInt32(20, units, true);
  dv.setFloat64(24, 14, true);
  for (let i = 0; i < units; i++) {
    dv.setUint16(32 + i * 2, text.charCodeAt(i), true);
  }
  return new Uint8Array(b);
}

(async () => {
  const wire = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
  const { createTextMeasurer } = await import(pathToFileURL(path.join(webUiDir, "text_measurer.js")).href);
  const { createBasisWebHost } = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);
  const mainMod = await import(pathToFileURL(path.join(webUiDir, "main.js")).href);

  // 1. Structural population check against src/ui_wire/pkg.generated.mbti (zero unknown).
  const mbtiSrc = fs.readFileSync(wireMbtiPath, "utf8");
  const viewKinds = parseEnumVariants(mbtiSrc, "ViewKind");
  const downlinkOps = parseEnumVariants(mbtiSrc, "DownlinkOp");
  assert.equal(viewKinds.length, 14, "expected 14 ViewKind variants in pkg.generated.mbti");
  assert.equal(downlinkOps.length, 17, "expected 17 DownlinkOp variants in pkg.generated.mbti");
  for (const vk of viewKinds) {
    assert(vk in wire.ViewKind, `wire.ViewKind missing ${vk}`);
    assert.equal(wire.VIEW_KIND_NAMES[wire.ViewKind[vk]], vk, `VIEW_KIND_NAMES mismatch for ${vk}`);
  }
  for (const op of downlinkOps) {
    assert(op in wire.DownlinkOp, `wire.DownlinkOp missing ${op}`);
  }

  // Verify hard newline splitting preserves trailing empty line ("A\nB\n" -> 3 lines).
  const tm = createTextMeasurer({ createCanvas: createMockCanvas });
  const idNl = tm.shape("A\nB\n", 14, 0, 0, 400, 0, 0, 0);
  assert.equal(tm.lineCount(), 3, "trailing empty line must count as line 3");
  assert.equal(tm.get(idNl).lines.length, 3);
  tm.retire(idNl);
  assert.equal(tm.liveCount(), 0);

  // 2. Negative wire & frame rejection tests.
  const badOpRec = new Uint8Array(16);
  new DataView(badOpRec.buffer).setUint16(0, 99, true);
  new DataView(badOpRec.buffer).setInt32(4, 16, true);
  assert.equal(wire.validateAndDecodeFrame(encodeSyntheticFrame({ records: [badOpRec] })).ok, false);
  assert.equal(wire.validateAndDecodeFrame(encodeSyntheticFrame({ records: [recCreateView(1, 99)] })).ok, false);
  assert.equal(
    wire.validateAndDecodeFrame(encodeSyntheticFrame({ records: [recDestroyView(1), recCreateView(2, 1)] })).ok,
    false,
    "out-of-order phase frame must be rejected"
  );

  // 3. Run all 7 built-in roots (0..6) through REAL host.js + wire.js + text_measurer.js.
  let sawCanvasPlaceholder = false;
  for (let rk = 0; rk <= 6; rk++) {
    const doc = createMockDocument();
    const env = loadBundleWithHost(builtinBundlePath, null);
    const host = createBasisWebHost({
      container: doc.viewport,
      doc,
      win: env.sandbox,
      createCanvas: createMockCanvas,
    });
    assert.equal(env.bridge.selectRoot(rk), 1, `selectRoot(${rk})`);
    const inst = host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2, darkMode: false });
    assert(inst > 0, `host.mount built-in root ${rk}`);
    const st1 = host.getStats();
    assert.equal(st1.rejectedFrames, 0, `root ${rk} must not reject any frame`);
    assert(st1.acceptedFrames >= 1, `root ${rk} must accept initial frame`);
    assert(st1.viewCount > 0, `root ${rk} must materialize DOM views`);

    for (const v of host.getViews()) {
      assert.equal(v.el.style.position, "absolute", "every view must use absolute positioning");
      assert.equal(v.el.style.boxSizing, "border-box", "every view must use border-box");
      assert.notEqual(v.el.style.display, "flex", "must not use CSS Flexbox on business nodes");
      assert.notEqual(v.el.style.display, "grid", "must not use CSS Grid on business nodes");
      if (v.kind === wire.ViewKind.CanvasView) {
        sawCanvasPlaceholder = true;
        assert.equal(v.el.getAttribute("data-canvas-placeholder"), "true");
      }
    }

    assert.equal(host.reconnect({ hostGen: 2, width: 390, height: 844, scale: 2, darkMode: true, fontScale: 1.15 }), 1);
    assert.equal(host.getStats().hostGen, 2);
    assert.equal(host.getStats().rejectedFrames, 0);

    const disp = host.dispose();
    assert.equal(disp.ok, true, `root ${rk} dispose ok`);
    assert.equal(disp.clean, 1, `root ${rk} bridge dispose clean=1`);
    assert.equal(disp.liveTexts, 0, `root ${rk} liveTexts=0`);
    assert.equal(disp.liveViews, 0, `root ${rk} liveViews=0`);
    assert.equal(disp.retireViolations, 0, `root ${rk} retireViolations=0`);
  }
  assert(sawCanvasPlaceholder, "expected at least one built-in root to materialize CanvasView placeholder");

  // 4. Deep assertions on showcase_card_root: inset border, hit-through, pointer local coords, Button Press,
  //    Details toggle, ReorderChildren minimal move, reconnect dark mode, and dispose=1.
  {
    const doc = createMockDocument();
    const env = loadBundleWithHost(builtinBundlePath, null);
    const host = createBasisWebHost({
      container: doc.viewport,
      doc,
      win: env.sandbox,
      createCanvas: createMockCanvas,
    });
    assert.equal(env.bridge.selectRoot(0), 1);
    host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2, darkMode: false });

    const profileCard = host.findByLabel("Profile Card");
    assert(profileCard, "Profile Card must exist");
    assert(String(profileCard.el.style.boxShadow).startsWith("inset 0 0 0 1px"), "1px border must use inset boxShadow");
    assert.equal(profileCard.el.style.border, "none", "CSS border must stay none to avoid child origin shift");

    const badgeStack = host.findByLabel("Badge Stack");
    const actionBar = host.findByLabel("Action Bar");
    const incBtn = host.findByLabel("Increment");
    const detailsBtn = host.findByLabel("Toggle Details");
    const counterTitle = host.findByLabel("Counter Title");
    const statusSubtitle = host.findByLabel("Status Subtitle");
    assert(badgeStack && actionBar && incBtn && detailsBtn && counterTitle && statusSubtitle);
    assert.equal(badgeStack.el.style.pointerEvents, "none", "non-interactive Stack must pass through");
    assert.equal(actionBar.el.style.pointerEvents, "none", "non-interactive Row must pass through");
    assert.equal(incBtn.el.style.pointerEvents, "auto", "Button must accept pointer events");
    assert.equal(incBtn.el.textContent, "Increment", "SetShapedText must populate Button text (N-02)");
    assert.equal(counterTitle.el.textContent, "Count: 0");

    // Negative hit-through: insert a non-interactive full-coverage sibling overlay on top of Increment button.
    const overlay = doc.createElement("div");
    overlay.style.position = "absolute";
    overlay.style.left = "0px";
    overlay.style.top = "0px";
    overlay.style.width = "390px";
    overlay.style.height = "844px";
    overlay.style.pointerEvents = "none";
    doc.viewport.appendChild(overlay);
    const incRect = incBtn.el.getBoundingClientRect();
    const hitEl = hitTest(doc.viewport, incRect.left + 8, incRect.top + 8);
    assert.equal(hitEl, incBtn.el, "non-interactive overlay must not swallow Button hit-test");
    doc.viewport.removeChild(overlay);

    // Send PointerDown + PointerUp with local coordinates + click Press -> verify decoded (x, y) & rAF flush -> Count: 1!
    const capturedEvents = [];
    const origEnqueue = env.bridge.enqueueEvent;
    env.bridge.enqueueEvent = (inst, u8, len) => {
      capturedEvents.push(new Uint8Array(u8));
      return origEnqueue(inst, u8, len);
    };
    incBtn.el.dispatchEvent({ type: "pointerdown", clientX: incRect.left + 12, clientY: incRect.top + 6 });
    incBtn.el.dispatchEvent({ type: "pointerup", clientX: incRect.left + 12, clientY: incRect.top + 6 });
    incBtn.el.dispatchEvent({ type: "click" });
    env.bridge.enqueueEvent = origEnqueue;
    assert.equal(capturedEvents.length, 3, "expected PointerDown, PointerUp, Press uplink events");
    const pdDv = new DataView(capturedEvents[0].buffer);
    const puDv = new DataView(capturedEvents[1].buffer);
    const prDv = new DataView(capturedEvents[2].buffer);
    assert.equal(pdDv.getInt32(24, true), wire.UplinkKind.PointerDown);
    assert.equal(pdDv.getFloat64(32, true), 12);
    assert.equal(pdDv.getFloat64(40, true), 6);
    assert.equal(puDv.getInt32(24, true), wire.UplinkKind.PointerUp);
    assert.equal(puDv.getFloat64(32, true), 12);
    assert.equal(puDv.getFloat64(40, true), 6);
    assert.equal(prDv.getInt32(24, true), wire.UplinkKind.Press);
    assert.equal(env.getPendingRafCount(), 1, "multiple interactions in one tick coalesce to 1 rAF");
    env.drainOneRafFrame();
    assert.equal(counterTitle.el.textContent, "Count: 1", "Button Press must update reactive DOM text");

    // Toggle Details -> mounts conditional Details Panel.
    detailsBtn.el.dispatchEvent({ type: "click" });
    env.drainOneRafFrame();
    assert(host.findByLabel("Details Panel"), "Details Panel should mount after Toggle Details");

    // Negative frame rejection checks on live host.
    assert.equal(host.submit(encodeSyntheticFrame({ hostGen: 1, frameSeq: 99, baseSeq: 1, flags: 0, records: [recCreateView(999, 99)] })), 0);
    assert.equal(host.submit(encodeSyntheticFrame({ hostGen: 1, frameSeq: 99, baseSeq: 1, flags: 0, records: [badOpRec] })), 0);
    host.setRejectNext(true);
    assert.equal(host.submit(encodeSyntheticFrame({ hostGen: 1, frameSeq: 99, baseSeq: host.getStats().lastSeq, flags: 0, records: [] })), 0);

    // Verify ReorderChildren performs minimal in-place DOM move without calling removeChild on unchanged nodes.
    const parentEl = actionBar.el;
    let removeCalls = 0;
    const origRemove = parentEl.removeChild;
    parentEl.removeChild = (c) => {
      removeCalls++;
      return origRemove.call(parentEl, c);
    };
    const origChildren = actionBar.children.slice();
    const swapped = [origChildren[0], origChildren[2], origChildren[1]];
    const reorderRecBuf = new ArrayBuffer(16 + 16);
    const rdv = new DataView(reorderRecBuf);
    rdv.setUint16(0, 4, true);
    rdv.setUint16(2, 0, true);
    rdv.setInt32(4, 32, true);
    rdv.setInt32(8, actionBar.viewId, true);
    rdv.setInt32(12, 3, true);
    rdv.setInt32(16, swapped[0], true);
    rdv.setInt32(20, swapped[1], true);
    rdv.setInt32(24, swapped[2], true);
    assert.equal(
      host.submit(
        encodeSyntheticFrame({
          hostGen: 1,
          frameSeq: host.getStats().lastSeq + 1,
          baseSeq: host.getStats().lastSeq,
          flags: 0,
          records: [new Uint8Array(reorderRecBuf)],
        })
      ),
      1
    );
    assert.equal(removeCalls, 0, "ReorderChildren must move nodes in place without removeChild detaching");
    parentEl.removeChild = origRemove;

    // Reconnect in dark mode.
    assert.equal(host.reconnect({ hostGen: 2, width: 390, height: 844, scale: 2, darkMode: true }), 1);
    const darkSubtitle = host.findByLabel("Status Subtitle");
    assert(darkSubtitle && darkSubtitle.el.textContent.includes("Theme: Dark"), "reconnect darkMode must re-materialize");

    const disp = host.dispose();
    assert.equal(disp.ok, true);
    assert.equal(disp.liveTexts, 0);
    assert.equal(disp.liveViews, 0);
    assert.equal(disp.retireViolations, 0);
  }

  // 5. ShapedTextId A -> B -> A acquire-before-retire & Phase B rejection safety test.
  {
    const doc = createMockDocument();
    const host = createBasisWebHost({ container: doc.viewport, doc, win: {}, createCanvas: createMockCanvas });
    const idA = host.measurer.shape("Alpha", 14, 0, 0, 400, 0, 0, 0);
    const idB = host.measurer.shape("Beta", 14, 0, 0, 400, 0, 0, 0);
    assert.equal(host.submit(encodeSyntheticFrame({
      hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
      records: [recCreateView(1, wire.ViewKind.Text), recSetShapedText(1, idA, "Alpha")],
    })), 1);
    // Reject next frame referencing idB -> idB candidateHeld cancelled, idA still alive.
    host.setRejectNext(true);
    assert.equal(host.submit(encodeSyntheticFrame({
      hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
      records: [recSetShapedText(1, idB, "Beta")],
    })), 0);
    assert(host.measurer.get(idA), "idA must remain alive after rejected frame");
    // Same-frame A -> B -> A must keep A alive without premature release.
    assert.equal(host.submit(encodeSyntheticFrame({
      hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
      records: [recSetShapedText(1, idB, "Beta"), recSetShapedText(1, idA, "Alpha")],
    })), 1);
    assert(host.measurer.get(idA), "idA must survive same-frame A->B->A");
    host.measurer.retire(idA);
    host.measurer.retire(idB);
    assert(host.measurer.get(idA), "idA viewHeld keeps it alive after layout retire");
    assert.equal(host.measurer.get(idB), null, "idB must be freed once layoutHeld and viewHeld are 0");
    assert.equal(host.dispose().ok, true);
    assert.equal(host.measurer.liveCount(), 0);
    assert.equal(host.measurer.getStats().retireViolations, 0);
  }

  // 6. Mode 2 (--custom) single-file template root through real host.js.
  {
    const doc = createMockDocument();
    const env = loadBundleWithHost(customBundlePath, null);
    const host = createBasisWebHost({ container: doc.viewport, doc, win: env.sandbox, createCanvas: createMockCanvas });
    assert.equal(env.bridge.selectRoot(0), 1);
    host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2, darkMode: false });
    const summary = host.findByLabel("Order Summary");
    const addBtn = host.findByLabel("Add Order");
    assert(summary && addBtn);
    assert.equal(summary.el.textContent, "Orders: 0");
    addBtn.el.dispatchEvent({ type: "click" });
    env.drainOneRafFrame();
    assert.equal(summary.el.textContent, "Orders: 1");
    assert.equal(host.dispose().ok, true);
  }

  // 7. Mode 3 (chmod -R a-w --external-mod) root through real host.js + 3x rAF wake coalescing.
  {
    const doc = createMockDocument();
    const env = loadBundleWithHost(extBundlePath, null);
    const host = createBasisWebHost({ container: doc.viewport, doc, win: env.sandbox, createCanvas: createMockCanvas });
    host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2, darkMode: false });
    const summary = host.findByLabel("External Summary");
    const wakeBtn = host.findByLabel("Triple Wake");
    assert(summary && wakeBtn);
    assert.equal(summary.el.textContent, "Field Notes | taps=0 | wakes=0");
    const rafBefore = env.getRafScheduledCount();
    wakeBtn.el.dispatchEvent({ type: "click" });
    assert.equal(env.getRafScheduledCount() - rafBefore, 1, "click schedules 1 rAF");
    env.drainOneRafFrame();
    assert.equal(summary.el.textContent, "Field Notes | taps=1 | wakes=3");
    assert(env.getPendingRafCount() <= 1, "3x request_frame() inside on_press must coalesce to <=1 pending rAF");
    if (env.getPendingRafCount() === 1) env.drainOneRafFrame();
    assert.equal(host.dispose().ok, true);
  }

  // 8. DEF-01 regression: ReorderChildren preserves focused node/subtree (0 blur) across
  //    parentId == 0 and parentId > 0, removes stale omitted children, and maintains cross-parent consistency.
  {
    const recInsert = (p, c, i) => {
      const u = new Uint8Array(24), dv = new DataView(u.buffer);
      dv.setUint16(0, 2, true); dv.setInt32(4, 24, true);
      dv.setInt32(8, p, true); dv.setInt32(12, c, true); dv.setInt32(16, i, true);
      return u;
    };
    const recReorder = (p, ids) => {
      const raw = 16 + ids.length * 4, len = (raw + 7) & ~7;
      const u = new Uint8Array(len), dv = new DataView(u.buffer);
      dv.setUint16(0, 4, true); dv.setInt32(4, len, true);
      dv.setInt32(8, p, true); dv.setInt32(12, ids.length, true);
      ids.forEach((id, i) => dv.setInt32(16 + i * 4, id, true));
      return u;
    };

    // Multi-direction nested focus reorder (parentId > 0).
    for (const [label, nextOrder] of [
      ["[2,3,5]->[3,2,5]", [3, 2, 5]],
      ["[2,3,5]->[5,3,2]", [5, 3, 2]],
      ["[2,3,5]->[5,2,3]", [5, 2, 3]],
      ["[2,3,5]->[2,5,3]", [2, 5, 3]],
    ]) {
      const doc = createMockDocument();
      const host = createBasisWebHost({ container: doc.viewport, doc, win: {}, createCanvas: createMockCanvas });
      assert.equal(host.submit(encodeSyntheticFrame({
        hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
        records: [
          recCreateView(1, wire.ViewKind.Column),
          recCreateView(2, wire.ViewKind.Box),
          recCreateView(3, wire.ViewKind.Box),
          recCreateView(4, wire.ViewKind.TextField),
          recCreateView(5, wire.ViewKind.Box),
          recInsert(0, 1, 0),
          recInsert(1, 2, 0),
          recInsert(1, 3, 1),
          recInsert(3, 4, 0),
          recInsert(1, 5, 2),
        ],
      })), 1);
      const input = host.getView(4).el;
      input.focus();
      doc.resetBlurCount();
      assert.equal(host.submit(encodeSyntheticFrame({
        hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
        records: [recReorder(1, nextOrder)],
      })), 1);
      const domOrder = host.getView(1).el.children.map((c) => Number(c.getAttribute("data-view-id")));
      assert.deepEqual(domOrder, nextOrder, `DEF-01 DOM order mismatch for ${label}`);
      assert.equal(doc.blurCount, 0, `DEF-01 unexpected blur on ${label}`);
      assert.equal(doc.activeElement, input, `DEF-01 activeElement lost on ${label}`);
      assert.equal(host.dispose().ok, true);
    }

    // Root-level (parentId == 0) reorder with direct focus + stale omission + cross-parent move.
    {
      const doc = createMockDocument();
      const host = createBasisWebHost({ container: doc.viewport, doc, win: {}, createCanvas: createMockCanvas });
      assert.equal(host.submit(encodeSyntheticFrame({
        hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
        records: [
          recCreateView(1, wire.ViewKind.Box),
          recCreateView(2, wire.ViewKind.TextField),
          recCreateView(3, wire.ViewKind.Box),
          recCreateView(4, wire.ViewKind.Box),
          recInsert(0, 1, 0),
          recInsert(0, 2, 1),
          recInsert(0, 3, 2),
          recInsert(3, 4, 0),
        ],
      })), 1);
      const rootInput = host.getView(2).el;
      rootInput.focus();
      doc.resetBlurCount();
      // Move 4 from parent 3 into root, omit 1 (stale), keep focused 2 stationary:
      assert.equal(host.submit(encodeSyntheticFrame({
        hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
        records: [recReorder(0, [2, 4, 3])],
      })), 1);
      assert.equal(doc.blurCount, 0, "DEF-01 root reorder must not blur focused sibling");
      assert.equal(doc.activeElement, rootInput);
      assert.deepEqual(
        doc.viewport.children.map((c) => Number(c.getAttribute("data-view-id"))),
        [2, 4, 3],
        "DEF-01 root DOM must drop stale child 1 and adopt cross-parent child 4"
      );
      assert.equal(host.getView(1).parentId, -1, "omitted stale child parentId must reset to -1");
      assert.equal(host.getView(4).parentId, 0, "adopted child parentId must update to 0");
      assert.deepEqual(host.getView(3).children, [], "old parent children list must drop moved child 4");
      assert.equal(host.dispose().ok, true);
    }
  }

  // 9. DEF-02 regression: main.js SSE live-reload error overlay + bootWebPreview reconnect(hostGen=2)
  //    followed by resize/prefers-color-scheme update + sendEvent refuses extra header spoofing.
  {
    const doc = createMockDocument();
    const sseListeners = new Map();
    const winListeners = new Map();
    const mqListeners = new Map();
    let darkMode = false;
    let reloaded = false;
    class MockEventSource {
      constructor(url) {
        assert.equal(url, "/__events");
      }
      addEventListener(name, fn) {
        sseListeners.set(name, fn);
      }
    }
    const env = loadBundleWithHost(builtinBundlePath, null);
    env.sandbox.EventSource = MockEventSource;
    env.sandbox.document = doc;
    env.sandbox.location = { reload: () => { reloaded = true; } };
    env.sandbox.devicePixelRatio = 2;
    env.sandbox.addEventListener = (type, fn) => {
      if (!winListeners.has(type)) winListeners.set(type, []);
      winListeners.get(type).push(fn);
    };
    env.sandbox.matchMedia = () => ({
      get matches() { return darkMode; },
      addEventListener(type, fn) {
        if (!mqListeners.has(type)) mqListeners.set(type, []);
        mqListeners.get(type).push(fn);
      },
    });
    assert.equal(env.bridge.selectRoot(0), 1);

    const booted = await mainMod.bootWebPreview(env.sandbox);
    assert(booted.host && booted.host.getStats().viewCount > 0, "bootWebPreview must mount initial root");
    sseListeners.get("build_error")({
      data: JSON.stringify({ file: "pages.mbt", line: 3, column: 2, message: "syntax error", raw: "let x = (" }),
    });
    assert.equal(doc.errBox.hidden, false, "build_error must show overlay");
    assert.equal(doc.errLoc.textContent, "pages.mbt:3:2");
    assert.equal(doc.errMsg.textContent, "syntax error");
    sseListeners.get("reload")({});
    assert.equal(doc.errBox.hidden, true, "reload must hide overlay");
    assert.equal(reloaded, true, "reload must call location.reload()");

    // Reconnect with hostGen=2, then trigger resize + prefers-color-scheme change -> must send hostGen=2!
    assert.equal(booted.host.reconnect({ hostGen: 2, width: 390, height: 844, scale: 2, darkMode: false }), 1);
    darkMode = true;
    for (const fn of winListeners.get("resize") || []) fn();
    env.drainOneRafFrame();
    const afterResize = booted.host.findByLabel("Status Subtitle");
    assert(afterResize && afterResize.el.textContent.includes("Theme: Dark"), "DEF-02 resize after reconnect(hostGen=2) must update UI to Dark");

    darkMode = false;
    for (const fn of mqListeners.get("change") || []) fn();
    env.drainOneRafFrame();
    const afterMq = booted.host.findByLabel("Status Subtitle");
    assert(afterMq && afterMq.el.textContent.includes("Theme: Light"), "DEF-02 prefers-color-scheme change after reconnect(hostGen=2) must update UI to Light");
    assert.equal(booted.host.dispose().ok, true);

    // sendEvent must never allow extra to override authoritative hostGen/eventSeq/viewId/kind.
    const captured = [];
    const fakeBridge = {
      mount: () => 1,
      flush: () => 1,
      reconnect: () => 1,
      dispose: () => 1,
      enqueueEvent: (_inst, u8) => {
        captured.push(new Uint8Array(u8));
        return 1;
      },
    };
    const spoofHost = createBasisWebHost({ container: createMockDocument().viewport, doc: createMockDocument(), win: {}, bridge: fakeBridge });
    spoofHost.mount(fakeBridge, { hostGen: 2 });
    assert.equal(
      spoofHost.sendEvent(wire.UplinkKind.Press, 5, {
        hostGen: 1,
        eventSeq: 999,
        viewId: 99,
        kind: wire.UplinkKind.ImageFailed,
        requestId: 1,
      }),
      true
    );
    const dv = new DataView(captured[0].buffer);
    assert.equal(dv.getInt32(12, true), 2, "DEF-02 sendEvent must keep authoritative hostGen");
    assert.equal(dv.getInt32(16, true), 1, "DEF-02 sendEvent must keep authoritative eventSeq");
    assert.equal(dv.getInt32(20, true), 5, "DEF-02 sendEvent must keep authoritative viewId");
    assert.equal(dv.getInt32(24, true), wire.UplinkKind.Press, "DEF-02 sendEvent must keep authoritative kind");
    spoofHost.dispose();
  }

  console.log("    [PASS] Structural 14 ViewKind/17 DownlinkOp check, all 7 built-in + --custom + ro --external-mod DOM host, hit-through, A->B->A, rAF coalescing & main.js overlay verified.");
})();
JS

m01_passed=$((m01_passed + 1))

# ---------------------------------------------------------------------------
# M-02 (R5, R7, R8, R-04): 4 capabilities full positive/negative/race suite
# ---------------------------------------------------------------------------
m02_passed=0
m02_failed=0
m02_unknown=0

echo "==> [web_ui M-02 1/4] Verifying R5 complex typography (hard newlines, Intl.Segmenter + fallback, max_lines/ellipsis, font_weight, text_align)..."
node - "$BASIS_ROOT/platforms/web_ui" "$out_builtin/bundle.js" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { pathToFileURL } = require("node:url");

const [webUiDir, builtinBundlePath] = process.argv.slice(2);

function createMockClassList() {
  const s = new Set();
  return { add: (...a) => a.forEach((x) => s.add(x)), remove: (...a) => a.forEach((x) => s.delete(x)), contains: (x) => s.has(x) };
}

function createMockDocument() {
  let activeElement = null;
  function createEl(tagName) {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    const el = {
      tagName: String(tagName).toUpperCase(),
      parentNode: null,
      children: [],
      childNodes: [],
      style,
      classList: createMockClassList(),
      value: "",
      _textContent: "",
      clientWidth: 390,
      clientHeight: 844,
      scrollLeft: 0,
      scrollTop: 0,
      setAttribute(k, v) { attrs.set(String(k), String(v)); },
      getAttribute(k) { return attrs.has(String(k)) ? attrs.get(String(k)) : null; },
      removeAttribute(k) { attrs.delete(String(k)); },
      hasAttribute(k) { return attrs.has(String(k)); },
      focus() { activeElement = el; },
      blur() { if (activeElement === el) activeElement = null; },
      contains(node) { let c = node; while (c) { if (c === el) return true; c = c.parentNode; } return false; },
      appendChild(c) {
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        el.children.push(c); el.childNodes = el.children; c.parentNode = el; return c;
      },
      insertBefore(c, r) {
        if (!r) return el.appendChild(c);
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        const ri = el.children.indexOf(r);
        if (ri < 0) el.children.push(c); else el.children.splice(ri, 0, c);
        el.childNodes = el.children; c.parentNode = el; return c;
      },
      removeChild(c) {
        const i = el.children.indexOf(c);
        if (i >= 0) { el.children.splice(i, 1); el.childNodes = el.children; c.parentNode = null; }
        return c;
      },
      addEventListener(t, fn) { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
      removeEventListener(t, fn) { const l = listeners.get(t); if (!l) return; const i = l.indexOf(fn); if (i >= 0) l.splice(i, 1); },
      dispatchEvent(ev) {
        const event = { target: el, currentTarget: el, propagationStopped: false, stopPropagation() { this.propagationStopped = true; }, ...ev };
        let node = el;
        while (node) {
          event.currentTarget = node;
          for (const fn of (node._listeners?.get(event.type) || []).slice()) fn(event);
          if (event.propagationStopped) break;
          node = node.parentNode;
        }
        return true;
      },
      _listeners: listeners,
    };
    Object.defineProperty(el, "textContent", {
      get() { return el._textContent; },
      set(v) {
        el._textContent = String(v ?? "");
        if (el._textContent === "") { for (const c of el.children) c.parentNode = null; el.children = []; el.childNodes = el.children; }
      },
    });
    return el;
  }
  const viewport = createEl("div");
  return { createElement: createEl, get activeElement() { return activeElement; }, viewport };
}

function createMockCanvas() {
  let font = "400 14px sans-serif";
  return {
    getContext(kind) {
      if (kind !== "2d") return null;
      return {
        get font() { return font; },
        set font(v) { font = String(v); },
        measureText(str) {
          const m = font.match(/(\d+(?:\.\d+)?)px/);
          const size = m ? parseFloat(m[1]) : 14;
          let width = 0;
          for (const ch of String(str ?? "")) {
            const cp = ch.codePointAt(0) ?? 0;
            width += cp > 0x2e7f ? size : size * 0.56;
          }
          return { width };
        },
        clearRect() {},
        drawImage() {},
        fillRect() {},
      };
    },
  };
}

function hasLoneSurrogate(s) {
  for (let i = 0; i < s.length; i++) {
    const u = s.charCodeAt(i);
    if (u >= 0xd800 && u <= 0xdbff) {
      if (i + 1 >= s.length) return true;
      const n = s.charCodeAt(i + 1);
      if (n < 0xdc00 || n > 0xdfff) return true;
      i += 1;
    } else if (u >= 0xdc00 && u <= 0xdfff) {
      return true;
    }
  }
  return false;
}

function loadBundleWithHost(bundlePath, hostGlobal) {
  const rafQueue = new Map();
  let nextId = 1;
  const sandbox = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    __BASIS_WEB_HOST__: hostGlobal,
    requestAnimationFrame(cb) { const id = nextId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(fs.readFileSync(bundlePath, "utf8"), sandbox, { filename: bundlePath });
  return {
    sandbox,
    bridge: sandbox.__BASIS_UI_BRIDGE__,
    drainRaf() { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); },
  };
}

(async () => {
  const tmMod = await import(pathToFileURL(path.join(webUiDir, "text_measurer.js")).href);
  const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);

  // 1. Direct text_measurer.js checks across both Intl.Segmenter and no-Segmenter fallback.
  for (const disableSegmenter of [false, true]) {
    const m = tmMod.createTextMeasurer({ createCanvas: createMockCanvas, disableSegmenter });
    const idEmpty = m.shape("", 16, 0, 0, 400, 0, 0, 0);
    assert(idEmpty > 0);
    assert.equal(m.lineCount(), 1, `empty string must be 1 line (fallback=${disableSegmenter})`);
    assert.equal(m.metric(1), m.get(idEmpty).lineHeight, "empty string height == lineHeight");
    assert.equal(m.metric(0), 0, "empty string width == 0");

    for (const sep of ["\n", "\r\n", "\r", "\u2028", "\u2029"]) {
      const idHard = m.shape(`A${sep}B${sep}`, 16, 0, 0, 400, 0, 0, 0);
      assert.equal(m.lineCount(), 3, `hard newline U+${sep.charCodeAt(0).toString(16)} must keep trailing empty line`);
      assert.deepEqual(m.get(idHard).lines, ["A", "B", ""]);
      m.retire(idHard);
    }

    // CJK + Latin mixed wrap
    const idMix = m.shape("你好世界 Hello Basis 预览测试", 16, 1, 96, 400, 0, 0, 0);
    assert(m.lineCount() >= 2, `CJK+Latin mixed text must wrap (fallback=${disableSegmenter})`);
    for (const line of m.get(idMix).lines) {
      assert.equal(hasLoneSurrogate(line), false, "no lone UTF-16 surrogates in CJK wrap");
    }

    // Narrow Emoji must not split UTF-16 surrogate pairs
    const idEmoji = m.shape("😀😀😀", 16, 1, 10, 400, 0, 0, 0);
    assert.equal(m.lineCount(), 3, `narrow Emoji must advance one grapheme per line (fallback=${disableSegmenter})`);
    for (const line of m.get(idEmoji).lines) {
      assert.equal(hasLoneSurrogate(line), false, "no lone UTF-16 surrogates in Emoji wrap");
    }

    // max_lines truncation + ellipsis convergence even at very narrow width
    const idEll = m.shape("Long multi-line copy designed to exceed two lines inside a 120px box", 16, 1, 120, 400, 0, 2, 1);
    const eEll = m.get(idEll);
    assert.equal(eEll.lines.length, 2, "max_lines=2 must truncate to 2 lines");
    assert.equal(eEll.truncated, true);
    assert(eEll.lines[1].endsWith("\u2026"), "ellipsized last line must end with U+2026");
    assert(eEll.width <= 120 + 0.01, "ellipsized width must converge within max_width");

    const idTinyEll = m.shape("ABCDEFGH", 16, 1, 4, 400, 0, 1, 1);
    assert.equal(m.get(idTinyEll).lines[0], "\u2026", "tiny max_width ellipsis must still terminate with U+2026");

    m.retire(idEmpty);
    m.retire(idMix);
    m.retire(idEmoji);
    m.retire(idEll);
    m.retire(idTinyEll);
    assert.equal(m.liveCount(), 0, "ShapedTextId table must drain to 0");
    assert.equal(m.getStats().retireViolations, 0, "retireViolations must be 0");
  }

  // 2. Real media_forms_root (selectRoot(5)) typography DOM checks.
  const doc = createMockDocument();
  const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: {}, createCanvas: createMockCanvas });
  const env = loadBundleWithHost(builtinBundlePath, host.adapter);
  host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2 });
  // Remount with media_forms_root (selectRoot(5))
  assert.equal(host.dispose().ok, true);
  const doc2 = createMockDocument();
  const host2 = hostMod.createBasisWebHost({ container: doc2.viewport, doc: doc2, win: {}, createCanvas: createMockCanvas });
  const env2 = loadBundleWithHost(builtinBundlePath, host2.adapter);
  assert.equal(env2.bridge.selectRoot(5), 1, "selectRoot(5) must select media_forms_root");
  assert(host2.mount(env2.bridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);
  // Update sandbox ref for rAF
  const reg = host2.findByLabel("RegularText");
  const bold = host2.findByLabel("BoldText");
  const reactW = host2.findByLabel("ReactiveWeightText");
  const centered = host2.findByLabel("CenteredText");
  const right = host2.findByLabel("RightAlignedText");
  const unclamped = host2.findByLabel("UnclampedText");
  const clamped = host2.findByLabel("ClampedText");
  const hardNl = host2.findByLabel("HardNewlineText");
  const narrowEmoji = host2.findByLabel("NarrowEmojiText");
  assert(reg && bold && reactW && centered && right && unclamped && clamped && hardNl && narrowEmoji, "all media_forms_root typography nodes must exist");

  assert.equal(reg.el.style.fontWeight, "400");
  assert.equal(bold.el.style.fontWeight, "700");
  assert.equal(reactW.el.style.fontWeight, "400");
  assert.equal(centered.el.style.textAlign, "center");
  assert.equal(right.el.style.textAlign, "right");
  assert.equal(hardNl.el.getAttribute("data-line-count"), "3", "HardNewlineText A\\nB\\n must be 3 lines");
  assert.equal(hardNl.el.textContent, "A\nB\n");
  assert(Number(narrowEmoji.el.getAttribute("data-line-count")) >= 2, "NarrowEmojiText must wrap across >= 2 lines");
  assert.equal(hasLoneSurrogate(narrowEmoji.el.textContent), false, "NarrowEmojiText must never split surrogate pairs");
  assert(Number(unclamped.el.getAttribute("data-line-count")) > Number(clamped.el.getAttribute("data-line-count")));
  assert.equal(clamped.el.getAttribute("data-line-count"), "2");
  assert.equal(clamped.el.getAttribute("data-ellipsized"), "true");
  assert(clamped.el.textContent.endsWith("\u2026"), "ClampedText must end with ellipsis");

  // Toggle reactive font_weight 400 -> 700
  const toggleWeightBtn = host2.findByLabel("ToggleWeightBtn");
  assert(toggleWeightBtn);
  toggleWeightBtn.el.dispatchEvent({ type: "click" });
  host2.flush();
  assert.equal(host2.findByLabel("ReactiveWeightText").el.style.fontWeight, "700", "reactive font_weight must update to 700");

  const d2 = host2.dispose();
  assert.equal(d2.ok, true, `media_forms_root dispose must be clean: ${JSON.stringify(d2)}`);
  assert.equal(d2.liveTexts, 0);
  assert.equal(d2.retireViolations, 0);
  console.log("    [PASS] R5 complex typography (hard newlines, Segmenter + fallback, Emoji, max_lines/ellipsis, weight/align) verified.");
})();
JS
m02_passed=$((m02_passed + 1))

echo "==> [web_ui M-02 2/4] Verifying R7 async images (asset://, memory:// PNG/RGBA8, SRC_IN tint, URL revoke, external block & R-04 race)..."
# Start a short-lived serve-web instance for real HTTP /__assets/icons/badge.png fetch verification.
m02_srv_log="$ext_root/m02_serve.log"
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$ext_proj" \
  --entry-pkg acme/web_field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir "$ext_assets" \
  --port 0 >"$m02_srv_log" 2>&1 &
m02_srv_pid=$!
bg_pids+=("$m02_srv_pid")
m02_url=""
for _ in $(seq 1 100); do
  if ! kill -0 "$m02_srv_pid" 2>/dev/null; then
    echo "error: M-02 preview-web-ui.sh exited prematurely:" >&2
    cat "$m02_srv_log" >&2
    exit 1
  fi
  if [[ -f "$m02_srv_log" ]]; then
    m02_url="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+' "$m02_srv_log" | head -n 1 || true)"
    if [[ -n "$m02_url" ]]; then break; fi
  fi
  sleep 0.1
done
if [[ -z "$m02_url" ]]; then
  echo "error: M-02 serve-web did not print listening URL" >&2
  cat "$m02_srv_log" >&2
  exit 1
fi

node - "$BASIS_ROOT/platforms/web_ui" "$out_builtin/bundle.js" "$out_ext/bundle.js" "$m02_url" "$ext_assets/icons/badge.png" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const vm = require("node:vm");
const zlib = require("node:zlib");
const { pathToFileURL } = require("node:url");

const [webUiDir, builtinBundlePath, extBundlePath, serveUrl, badgePngPath] = process.argv.slice(2);

function httpGetBuffer(url) {
  return new Promise((resolve, reject) => {
    http.get(url, (res) => {
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => resolve({ status: res.statusCode, body: Buffer.concat(chunks) }));
    }).on("error", reject);
  });
}

function readPngDims(bytes) {
  if (!bytes || bytes.length < 24) return null;
  if (bytes[0] !== 0x89 || bytes[1] !== 0x50 || bytes[2] !== 0x4e || bytes[3] !== 0x47) return null;
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  return { w: dv.getUint32(16, false), h: dv.getUint32(20, false) };
}

function createUrlTracker() {
  let seq = 1;
  const live = new Map();
  const created = [];
  const revoked = [];
  return {
    createObjectURL(blob) {
      const u = `blob:basis-test/${seq++}`;
      live.set(u, blob);
      created.push(u);
      return u;
    },
    revokeObjectURL(u) {
      if (live.has(u)) {
        live.delete(u);
        revoked.push(u);
      }
    },
    getBlob: (u) => live.get(u) ?? null,
    stats: () => ({ created: created.length, revoked: revoked.length, live: live.size }),
  };
}

function createImageTestDoc() {
  const imgRecords = [];
  const canvasOps = [];
  let activeElement = null;

  function createEl(tagName) {
    const tag = String(tagName).toUpperCase();
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    const el = {
      tagName: tag,
      parentNode: null,
      children: [],
      childNodes: [],
      style,
      classList: { add() {}, remove() {}, contains() { return false; } },
      value: "",
      _textContent: "",
      naturalWidth: 0,
      naturalHeight: 0,
      onload: null,
      onerror: null,
      _src: "",
      setAttribute(k, v) {
        const key = String(k);
        const val = String(v);
        attrs.set(key, val);
        if (tag === "IMG" && key === "src") {
          el._src = val;
          imgRecords.push({ el, url: val });
        }
      },
      getAttribute(k) { return attrs.has(String(k)) ? attrs.get(String(k)) : null; },
      removeAttribute(k) {
        attrs.delete(String(k));
        if (tag === "IMG" && k === "src") el._src = "";
      },
      hasAttribute(k) { return attrs.has(String(k)); },
      focus() { activeElement = el; },
      blur() { if (activeElement === el) activeElement = null; },
      contains(node) { let c = node; while (c) { if (c === el) return true; c = c.parentNode; } return false; },
      appendChild(c) {
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        el.children.push(c); el.childNodes = el.children; c.parentNode = el; return c;
      },
      insertBefore(c, r) {
        if (!r) return el.appendChild(c);
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        const ri = el.children.indexOf(r);
        if (ri < 0) el.children.push(c); else el.children.splice(ri, 0, c);
        el.childNodes = el.children; c.parentNode = el; return c;
      },
      removeChild(c) {
        const i = el.children.indexOf(c);
        if (i >= 0) { el.children.splice(i, 1); el.childNodes = el.children; c.parentNode = null; }
        return c;
      },
      addEventListener(t, fn) { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
      removeEventListener(t, fn) { const l = listeners.get(t); if (!l) return; const i = l.indexOf(fn); if (i >= 0) l.splice(i, 1); },
      dispatchEvent(ev) {
        const event = { target: el, currentTarget: el, propagationStopped: false, stopPropagation() { this.propagationStopped = true; }, ...ev };
        let node = el;
        while (node) {
          event.currentTarget = node;
          for (const fn of (node._listeners?.get(event.type) || []).slice()) fn(event);
          if (event.propagationStopped) break;
          node = node.parentNode;
        }
        return true;
      },
      getContext(kind) {
        if (kind !== "2d") return null;
        return {
          _font: "400 14px sans-serif",
          _gco: "source-over",
          _fill: "",
          get font() { return this._font; },
          set font(v) { this._font = String(v); },
          get globalCompositeOperation() { return this._gco; },
          set globalCompositeOperation(v) { this._gco = v; canvasOps.push({ canvas: el, op: "gco", value: v }); },
          get fillStyle() { return this._fill; },
          set fillStyle(v) { this._fill = v; canvasOps.push({ canvas: el, op: "fillStyle", value: v }); },
          measureText(s) {
            const m = this._font.match(/(\d+(?:\.\d+)?)px/);
            const size = m ? parseFloat(m[1]) : 14;
            let w = 0; for (const ch of String(s ?? "")) w += (ch.codePointAt(0) ?? 0) > 0x2e7f ? size : size * 0.56;
            return { width: w };
          },
          clearRect() { canvasOps.push({ canvas: el, op: "clearRect" }); },
          drawImage(img, x, y, w, h) { canvasOps.push({ canvas: el, op: "drawImage", src: img.src, w, h }); },
          fillRect(x, y, w, h) { canvasOps.push({ canvas: el, op: "fillRect", w, h, gco: this._gco, fill: this._fill }); },
        };
      },
      _listeners: listeners,
    };
    if (tag === "IMG") {
      Object.defineProperty(el, "src", {
        get() { return el._src; },
        set(v) {
          el._src = String(v);
          attrs.set("src", el._src);
          imgRecords.push({ el, url: el._src });
        },
      });
    }
    Object.defineProperty(el, "textContent", {
      get() { return el._textContent; },
      set(v) {
        el._textContent = String(v ?? "");
        if (el._textContent === "") { for (const c of el.children) c.parentNode = null; el.children = []; el.childNodes = el.children; }
      },
    });
    return el;
  }

  return {
    createElement: createEl,
    viewport: createEl("div"),
    imgRecords,
    canvasOps,
    get activeElement() { return activeElement; },
  };
}

function loadBundleWithHost(bundlePath, hostGlobal) {
  const rafQueue = new Map();
  let nextId = 1;
  const sandbox = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    __BASIS_WEB_HOST__: hostGlobal,
    requestAnimationFrame(cb) { const id = nextId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(fs.readFileSync(bundlePath, "utf8"), sandbox, { filename: bundlePath });
  return {
    bridge: sandbox.__BASIS_UI_BRIDGE__,
    drainRaf() { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); },
  };
}

function encodeFrame({ hostGen = 1, frameSeq = 1, baseSeq = 0, flags = 1, records = [] }) {
  const totalBytes = 32 + records.reduce((a, r) => a + r.byteLength, 0);
  const buf = new ArrayBuffer(totalBytes);
  const u8 = new Uint8Array(buf);
  const dv = new DataView(buf);
  dv.setUint32(0, 0x55534142, true); dv.setInt32(4, 1, true); dv.setUint32(8, totalBytes, true);
  dv.setInt32(12, hostGen, true); dv.setInt32(16, frameSeq, true); dv.setInt32(20, baseSeq, true);
  dv.setInt32(24, records.length, true); dv.setInt32(28, flags, true);
  let off = 32; for (const r of records) { u8.set(r, off); off += r.byteLength; }
  return u8;
}

function recCreateView(viewId, kind) {
  const b = new ArrayBuffer(16); const dv = new DataView(b);
  dv.setUint16(0, 1, true); dv.setUint16(2, 0, true); dv.setInt32(4, 16, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, kind, true); return new Uint8Array(b);
}

function recDestroyView(viewId) {
  const b = new ArrayBuffer(16); const dv = new DataView(b);
  dv.setUint16(0, 9, true); dv.setUint16(2, 0, true); dv.setInt32(4, 16, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, 0, true); return new Uint8Array(b);
}

function recRegisterImage(imageId, format, width, height, payload) {
  const recLen = (32 + payload.byteLength + 7) & ~7;
  const b = new ArrayBuffer(recLen); const u8 = new Uint8Array(b); const dv = new DataView(b);
  dv.setUint16(0, 16, true); dv.setUint16(2, 0, true); dv.setInt32(4, recLen, true);
  dv.setInt32(8, imageId, true); dv.setInt32(12, format, true);
  dv.setInt32(16, width, true); dv.setInt32(20, height, true);
  dv.setInt32(24, payload.byteLength, true); dv.setInt32(28, 0, true);
  u8.set(payload, 32); return u8;
}

function recUnregisterImage(imageId) {
  const b = new ArrayBuffer(16); const dv = new DataView(b);
  dv.setUint16(0, 17, true); dv.setUint16(2, 0, true); dv.setInt32(4, 16, true);
  dv.setInt32(8, imageId, true); dv.setInt32(12, 0, true); return new Uint8Array(b);
}

function recSetImage(viewId, requestId, tintRgba, source) {
  const units = source.length;
  const recLen = 24 + (((units * 2) + 7) & ~7);
  const b = new ArrayBuffer(recLen); const dv = new DataView(b);
  dv.setUint16(0, 8, true); dv.setUint16(2, 0, true); dv.setInt32(4, recLen, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, requestId, true);
  dv.setUint32(16, tintRgba >>> 0, true); dv.setInt32(20, units, true);
  for (let i = 0; i < units; i++) dv.setUint16(24 + i * 2, source.charCodeAt(i), true);
  return new Uint8Array(b);
}

(async () => {
  const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);

  // 1. Validate pure-JS RGBA8 -> PNG encoder with Node zlib.inflateSync!
  const rgba2x2 = new Uint8Array([
    255, 0, 0, 255,   0, 255, 0, 255,
    0, 0, 255, 255,   255, 255, 0, 255,
  ]);
  const pngBytes = hostMod.encodeRgba8ToPng(2, 2, rgba2x2);
  const dims = readPngDims(pngBytes);
  assert.deepEqual(dims, { w: 2, h: 2 }, "encoded RGBA8 PNG must have valid 2x2 IHDR");
  const idatOff = 8 + 25; // sig + IHDR
  const idatLen = new DataView(pngBytes.buffer, pngBytes.byteOffset, pngBytes.byteLength).getUint32(idatOff, false);
  const inflated = zlib.inflateSync(pngBytes.subarray(idatOff + 8, idatOff + 8 + idatLen));
  assert.equal(inflated.length, 2 * (1 + 8));
  assert.equal(inflated[0], 0);
  assert.deepEqual(Array.from(inflated.subarray(1, 9)), Array.from(rgba2x2.subarray(0, 8)));

  // 2. Real media_forms_root (selectRoot(5)): memory RGBA8/PNG, asset://, invalid, blocked https://, tint SRC_IN, UnregisterImage URL revoke
  const doc = createImageTestDoc();
  const urlTracker = createUrlTracker();
  const rafQueue = new Map();
  let nextRafId = 1;
  const winObj = {
    requestAnimationFrame(cb) { const id = nextRafId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
    setTimeout,
    clearTimeout,
  };
  const drainRaf = () => { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); };
  const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: winObj, urlApi: urlTracker });
  const env = loadBundleWithHost(builtinBundlePath, host.adapter);
  assert.equal(env.bridge.selectRoot(5), 1);
  assert(host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);

  // Wait for async blocked https:// dispatchImageFailedAsync
  await new Promise((r) => setTimeout(r, 20));
  drainRaf();
  env.drainRaf();

  // Verify ZERO network requests for https://
  assert.equal(doc.imgRecords.some((r) => /^https?:\/\//i.test(r.url)), false, "https:// image source must NEVER assign img.src");
  const blockedView = host.findByLabel("BlockedHttpImage");
  assert.equal(blockedView.el.getAttribute("data-image-state"), "failed");
  assert.equal(blockedView.el.getAttribute("data-image-tinted"), "false");

  // Verify TintedMemoryImage is NOT tinted (no solid block!) before onload completes.
  const tintedView = host.findByLabel("TintedMemoryImage");
  assert.equal(tintedView.el.getAttribute("data-image-tinted"), "false", "pending tinted image must NOT draw solid color block");
  assert(tintedView.imageTintCanvas === null || tintedView.imageTintCanvas.style.display === "none");

  // Verify InvalidAssetImage fails with NO solid red rectangle.
  const invalidAsset = host.findByLabel("InvalidAssetImage");
  assert(invalidAsset.imageEl && invalidAsset.imageEl.src === "/__assets/does_not_exist.png");
  invalidAsset.imageEl.onerror();
  assert.equal(invalidAsset.el.getAttribute("data-image-state"), "failed");
  assert.equal(invalidAsset.el.getAttribute("data-image-tinted"), "false", "failed tinted image must NOT draw solid color block");

  // Verify MemoryRgbaImage & MemoryPngImage decode real PNG Blobs
  const memRgba = host.findByLabel("MemoryRgbaImage");
  const memPng = host.findByLabel("MemoryPngImage");
  assert(memRgba.imageEl.src.startsWith("blob:basis-test/"));
  assert(memPng.imageEl.src.startsWith("blob:basis-test/"));
  const rgbaBlobBytes = new Uint8Array(await urlTracker.getBlob(memRgba.imageEl.src).arrayBuffer());
  const pngBlobBytes = new Uint8Array(await urlTracker.getBlob(memPng.imageEl.src).arrayBuffer());
  const rgbaD = readPngDims(rgbaBlobBytes);
  const pngD = readPngDims(pngBlobBytes);
  assert.deepEqual(rgbaD, { w: 2, h: 2 });
  assert.deepEqual(pngD, { w: 2, h: 2 });
  memRgba.imageEl.naturalWidth = rgbaD.w; memRgba.imageEl.naturalHeight = rgbaD.h; memRgba.imageEl.onload();
  memPng.imageEl.naturalWidth = pngD.w; memPng.imageEl.naturalHeight = pngD.h; memPng.imageEl.onload();

  // Verify TintedMemoryImage SRC_IN draw sequence after onload!
  tintedView.imageEl.naturalWidth = 2; tintedView.imageEl.naturalHeight = 2; tintedView.imageEl.onload();
  assert.equal(tintedView.el.getAttribute("data-image-state"), "loaded");
  assert.equal(tintedView.el.getAttribute("data-image-tinted"), "true");
  assert.equal(tintedView.imageTintCanvas.style.display, "block");
  assert.equal(tintedView.imageEl.style.display, "none");
  const tOps = doc.canvasOps.filter((o) => o.canvas === tintedView.imageTintCanvas);
  const drawIdx = tOps.findIndex((o) => o.op === "drawImage");
  const srcInIdx = tOps.findIndex((o) => o.op === "gco" && o.value === "source-in");
  const fillIdx = tOps.findIndex((o) => o.op === "fillRect" && o.gco === "source-in");
  assert(drawIdx >= 0 && srcInIdx > drawIdx && fillIdx > srcInIdx, "SRC_IN tint must drawImage -> source-in -> fillRect");

  // Verify AssetImage loads /__assets/Article.png
  const assetView = host.findByLabel("AssetImage");
  assert.equal(assetView.imageEl.src, "/__assets/Article.png");
  assetView.imageEl.naturalWidth = 64; assetView.imageEl.naturalHeight = 48; assetView.imageEl.onload();

  drainRaf();
  env.drainRaf();
  const statusAfterLoad = host.findByLabel("MediaFormsStatus").el.textContent;
  assert.equal(statusAfterLoad, "loaded=3 failed=2 submits=0 asset=64x48", `unexpected status: ${statusAfterLoad}`);

  // Unmount dynamic subtree -> DynamicMemoryImage UnregisterImage revokes ObjectURL!
  const beforeUnmountLive = urlTracker.stats().live;
  host.findByLabel("ToggleDynamicBtn").el.dispatchEvent({ type: "click" });
  host.flush();
  assert.equal(urlTracker.stats().live, beforeUnmountLive - 1, "UnregisterImage must immediately revokeObjectURL");

  const dMedia = host.dispose();
  assert.equal(dMedia.ok, true, `media_forms_root dispose must be clean: ${JSON.stringify(dMedia)}`);
  assert.equal(dMedia.liveImages, 0);
  assert.equal(dMedia.activeObjectUrls, 0);
  assert.equal(urlTracker.stats().live, 0, "all created ObjectURLs must be revoked on dispose");
  assert.equal(urlTracker.stats().created, urlTracker.stats().revoked);

  // 3. Stale callback race press test (R-04): request swap, DestroyView, same-ID overwrite, reconnect!
  const raceEvents = [];
  const fakeBridge = {
    mount: () => 1,
    flush: () => 1,
    reconnect: () => 1,
    dispose: () => 1,
    enqueueEvent(_inst, u8) {
      const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
      raceEvents.push({ hostGen: dv.getInt32(12, true), viewId: dv.getInt32(20, true), kind: dv.getInt32(24, true), reqId: dv.getInt32(28, true) });
      return 1;
    },
  };
  const rDoc = createImageTestDoc();
  const rUrls = createUrlTracker();
  const rHost = hostMod.createBasisWebHost({ container: rDoc.viewport, doc: rDoc, win: {}, urlApi: rUrls, bridge: fakeBridge });
  rHost.mount(fakeBridge, { hostGen: 1 });
  assert.equal(rHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
    records: [recCreateView(10, 7), recRegisterImage(7, 2, 2, 2, pngBytes), recSetImage(10, 1, 0, "asset://a.png")],
  })), 1);
  const v10 = rHost.getView(10);
  const staleOnload1 = v10.imageEl.onload;
  // Swap to requestId=2
  assert.equal(rHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
    records: [recSetImage(10, 2, 0, "asset://b.png")],
  })), 1);
  v10.imageEl.naturalWidth = 10; v10.imageEl.naturalHeight = 10;
  staleOnload1(); // MUST be ignored
  assert.equal(raceEvents.length, 0, "stale reqId=1 onload must be silently ignored");
  assert(rHost.getStats().staleImageCallbacksIgnored >= 1);

  // Same-ID RegisterImage overwrite must revoke previous ObjectURL immediately.
  const firstMemUrlCount = rUrls.stats().live;
  assert.equal(rHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 3, baseSeq: 2, flags: 0,
    records: [recRegisterImage(7, 2, 2, 2, pngBytes), recSetImage(10, 3, 0, "memory://7")],
  })), 1);
  assert.equal(rUrls.stats().live, firstMemUrlCount, "same-ID RegisterImage overwrite must revoke old ObjectURL");
  assert.equal(rUrls.stats().revoked, 1);
  const staleOnloadMem = v10.imageEl.onload;
  assert.equal(rHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 4, baseSeq: 3, flags: 0,
    records: [recUnregisterImage(7), recDestroyView(10)],
  })), 1);
  assert.equal(rUrls.stats().live, 0, "UnregisterImage must revoke ObjectURL");
  staleOnloadMem(); // Destroyed view + unregistered image MUST be ignored
  assert.equal(raceEvents.length, 0, "post-DestroyView/UnregisterImage onload must be ignored");

  // Reconnect bumps hostGen; late callback from gen 1 MUST be ignored
  assert.equal(rHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 5, baseSeq: 4, flags: 0,
    records: [recCreateView(11, 7), recSetImage(11, 1, 0, "asset://c.png")],
  })), 1);
  const staleOnloadGen1 = rHost.getView(11).imageEl.onload;
  rHost.reconnect({ hostGen: 2 });
  staleOnloadGen1();
  assert.equal(raceEvents.length, 0, "post-reconnect gen=1 onload must be ignored");
  assert.equal(rHost.dispose().ok, true);
  assert.equal(rUrls.stats().live, 0);

  // 4. External read-only multi-package app (out_ext/bundle.js) real asset://icons/badge.png HTTP fetch!
  const eDoc = createImageTestDoc();
  const eHost = hostMod.createBasisWebHost({ container: eDoc.viewport, doc: eDoc, win: {}, urlApi: createUrlTracker() });
  const eEnv = loadBundleWithHost(extBundlePath, eHost.adapter);
  assert(eHost.mount(eEnv.bridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);
  const extImgRec = eDoc.imgRecords.find((r) => r.url === "/__assets/icons/badge.png");
  assert(extImgRec, "external app asset://icons/badge.png must map to /__assets/icons/badge.png");
  const liveResp = await httpGetBuffer(`${serveUrl}${extImgRec.url}`);
  assert.equal(liveResp.status, 200, "live serve-web must serve /__assets/icons/badge.png");
  const expectedBadge = fs.readFileSync(badgePngPath);
  assert(liveResp.body.equals(expectedBadge), "live HTTP asset bytes must match external badge.png");
  const bDims = readPngDims(liveResp.body);
  extImgRec.el.naturalWidth = bDims.w; extImgRec.el.naturalHeight = bDims.h; extImgRec.el.onload();
  eEnv.drainRaf();
  assert.equal(eHost.dispose().ok, true);

  console.log("    [PASS] R7 async images (PNG/RGBA8 memory://, asset:// live HTTP, SRC_IN tint, URL revoke, external block & R-04 race) verified.");
})();
JS
kill -TERM "$m02_srv_pid" 2>/dev/null || true
wait "$m02_srv_pid" 2>/dev/null || true
m02_passed=$((m02_passed + 1))

echo "==> [web_ui M-02 3/4] Verifying R8.1 ScrollView & 50,000-row VirtualList zero-echo scrolling (R-04 scroll race)..."
node - "$BASIS_ROOT/platforms/web_ui" "$out_builtin/bundle.js" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { pathToFileURL } = require("node:url");

const [webUiDir, builtinBundlePath] = process.argv.slice(2);

function createScrollTestDoc({ floorScroll = false, maxScrollX = Infinity, maxScrollY = Infinity, simulateFocusAutoScroll = false } = {}) {
  let activeElement = null;
  function createEl(tagName) {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    let scrollLeft = 0;
    let scrollTop = 0;
    const el = {
      tagName: String(tagName).toUpperCase(),
      parentNode: null,
      children: [],
      childNodes: [],
      style,
      classList: { add() {}, remove() {}, contains() { return false; } },
      value: "",
      _textContent: "",
      _onScrollAssign: null,
      setAttribute(k, v) { attrs.set(String(k), String(v)); },
      getAttribute(k) { return attrs.has(String(k)) ? attrs.get(String(k)) : null; },
      removeAttribute(k) { attrs.delete(String(k)); },
      hasAttribute(k) { return attrs.has(String(k)); },
      focus() {
        activeElement = el;
        el.dispatchEvent({ type: "focus" });
        if (simulateFocusAutoScroll) {
          let p = el.parentNode;
          while (p) {
            if (p.getAttribute("data-view-kind") === "ScrollView") {
              p.scrollTop = 414;
              p.dispatchEvent({ type: "scroll" });
              break;
            }
            p = p.parentNode;
          }
        }
      },
      blur() { if (activeElement === el) { activeElement = null; el.dispatchEvent({ type: "blur" }); } },
      contains(node) { let c = node; while (c) { if (c === el) return true; c = c.parentNode; } return false; },
      appendChild(c) {
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        el.children.push(c); el.childNodes = el.children; c.parentNode = el; return c;
      },
      insertBefore(c, r) {
        if (!r) return el.appendChild(c);
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        const ri = el.children.indexOf(r);
        if (ri < 0) el.children.push(c); else el.children.splice(ri, 0, c);
        el.childNodes = el.children; c.parentNode = el; return c;
      },
      removeChild(c) {
        const i = el.children.indexOf(c);
        if (i >= 0) { el.children.splice(i, 1); el.childNodes = el.children; c.parentNode = null; }
        return c;
      },
      addEventListener(t, fn, capture = false) {
        const key = capture ? `${t}:capture` : t;
        if (!listeners.has(key)) listeners.set(key, []);
        listeners.get(key).push(fn);
      },
      removeEventListener(t, fn, capture = false) {
        const key = capture ? `${t}:capture` : t;
        const l = listeners.get(key);
        if (!l) return;
        const i = l.indexOf(fn);
        if (i >= 0) l.splice(i, 1);
      },
      dispatchEvent(ev) {
        const event = { target: el, currentTarget: el, propagationStopped: false, stopPropagation() { this.propagationStopped = true; }, ...ev };
        const path = [];
        let node = el;
        while (node) { path.push(node); node = node.parentNode; }
        for (let i = path.length - 1; i >= 0; i--) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(`${event.type}:capture`) || []).slice()) fn(event);
          if (event.propagationStopped) return true;
        }
        for (let i = 0; i < path.length; i++) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(event.type) || []).slice()) fn(event);
          if (event.propagationStopped) break;
        }
        return true;
      },
      _listeners: listeners,
    };
    Object.defineProperty(el, "scrollLeft", {
      get() { return scrollLeft; },
      set(v) {
        const clamped = Math.max(0, Math.min(maxScrollX, v));
        scrollLeft = floorScroll ? Math.floor(clamped) : clamped;
        if (typeof el._onScrollAssign === "function") el._onScrollAssign("x", scrollLeft);
      },
    });
    Object.defineProperty(el, "scrollTop", {
      get() { return scrollTop; },
      set(v) {
        const clamped = Math.max(0, Math.min(maxScrollY, v));
        scrollTop = floorScroll ? Math.floor(clamped) : clamped;
        if (typeof el._onScrollAssign === "function") el._onScrollAssign("y", scrollTop);
      },
    });
    Object.defineProperty(el, "textContent", {
      get() { return el._textContent; },
      set(v) {
        el._textContent = String(v ?? "");
        if (el._textContent === "") { for (const c of el.children) c.parentNode = null; el.children = []; el.childNodes = el.children; }
      },
    });
    return el;
  }
  return {
    createElement: createEl,
    viewport: createEl("div"),
    get activeElement() { return activeElement; },
  };
}

function loadBundleWithHost(bundlePath, hostGlobal) {
  const rafQueue = new Map();
  let nextId = 1;
  const sandbox = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    __BASIS_WEB_HOST__: hostGlobal,
    requestAnimationFrame(cb) { const id = nextId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(fs.readFileSync(bundlePath, "utf8"), sandbox, { filename: bundlePath });
  return {
    bridge: sandbox.__BASIS_UI_BRIDGE__,
    drainRaf() { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); },
  };
}

function encodeFrame({ hostGen = 1, frameSeq = 1, baseSeq = 0, flags = 1, records = [] }) {
  const totalBytes = 32 + records.reduce((a, r) => a + r.byteLength, 0);
  const buf = new ArrayBuffer(totalBytes); const u8 = new Uint8Array(buf); const dv = new DataView(buf);
  dv.setUint32(0, 0x55534142, true); dv.setInt32(4, 1, true); dv.setUint32(8, totalBytes, true);
  dv.setInt32(12, hostGen, true); dv.setInt32(16, frameSeq, true); dv.setInt32(20, baseSeq, true);
  dv.setInt32(24, records.length, true); dv.setInt32(28, flags, true);
  let off = 32; for (const r of records) { u8.set(r, off); off += r.byteLength; }
  return u8;
}

function recCreateView(viewId, kind) {
  const b = new ArrayBuffer(16); const dv = new DataView(b);
  dv.setUint16(0, 1, true); dv.setUint16(2, 0, true); dv.setInt32(4, 16, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, kind, true); return new Uint8Array(b);
}

function recSetLayoutFrame(viewId, x, y, w, h) {
  const b = new ArrayBuffer(48); const dv = new DataView(b);
  dv.setUint16(0, 5, true); dv.setUint16(2, 0, true); dv.setInt32(4, 48, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, 0, true);
  dv.setFloat64(16, x, true); dv.setFloat64(24, y, true); dv.setFloat64(32, w, true); dv.setFloat64(40, h, true);
  return new Uint8Array(b);
}

function recSetScrollProps(viewId, flags, cw, ch, ox, oy) {
  const b = new ArrayBuffer(48); const dv = new DataView(b);
  dv.setUint16(0, 10, true); dv.setUint16(2, 0, true); dv.setInt32(4, 48, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, flags, true);
  dv.setFloat64(16, cw, true); dv.setFloat64(24, ch, true); dv.setFloat64(32, ox, true); dv.setFloat64(40, oy, true);
  return new Uint8Array(b);
}

(async () => {
  const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);

  // 1. Real list_editor_scale_50k_root (selectRoot(2))
  const doc = createScrollTestDoc();
  const rafQueue = new Map();
  let nextRafId = 1;
  const winObj = {
    requestAnimationFrame(cb) { const id = nextRafId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
    setTimeout,
    clearTimeout,
  };
  const drainRaf = () => { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); };
  const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: winObj });
  const env = loadBundleWithHost(builtinBundlePath, host.adapter);
  assert.equal(env.bridge.selectRoot(2), 1, "selectRoot(2) must select list_editor_scale_50k_root");
  assert(host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);

  const sv = host.findByLabel("Main Virtual List");
  assert(sv && sv.contentEl, "Main Virtual List must have contentEl");
  assert.equal(sv.el.style.overflowX, "hidden");
  assert.equal(sv.el.style.overflowY, "auto");
  const totalH = parseFloat(sv.contentEl.style.height);
  assert(totalH > 5_000_000, `50k virtual list contentHeight must exceed 5,000,000px, got ${totalH}`);
  const initialRowCount = sv.contentEl.children.length;
  assert(initialRowCount > 0 && initialRowCount < 60, `initial windowed DOM row count must be bounded (<60), got ${initialRowCount}`);

  // Focus an input inside row 1, then test user wheel & touchmove gestures blur it (DEF-04)!
  const input1 = host.findByLabel("Input 1");
  assert(input1);
  input1.el.focus();
  drainRaf();
  assert.equal(doc.activeElement, input1.el);

  // User wheel gesture scroll far down to row ~900+ -> MUST blur focused TextField!
  sv.el.dispatchEvent({ type: "wheel" });
  sv.el.scrollTop = 120000;
  sv.el.dispatchEvent({ type: "scroll" });
  drainRaf();
  assert.equal(doc.activeElement, null, "user wheel scroll must blur focused TextField");
  assert(host.getStats().blurOnScrollCount >= 1);
  const scrolledRowCount = sv.contentEl.children.length;
  assert(scrolledRowCount > 0 && scrolledRowCount < 60, `scrolled windowed DOM row count must stay bounded (<60), got ${scrolledRowCount}`);
  assert(host.findByLabel("Row Card 1") === null, "Row Card 1 must be recycled after scrolling to y=120000");

  // Scroll back to top via touchmove gesture -> also verify MultilineTextField (<textarea>) presence & touchmove blur!
  sv.el.dispatchEvent({ type: "touchmove" });
  sv.el.scrollTop = 0;
  sv.el.dispatchEvent({ type: "scroll" });
  drainRaf();
  const multi = host.findByLabel("Input 3");
  assert(multi && multi.el.tagName === "TEXTAREA", "Input 3 must be a MultilineTextField <textarea>");
  multi.el.focus();
  drainRaf();
  assert.equal(doc.activeElement, multi.el);
  sv.el.dispatchEvent({ type: "touchmove" });
  drainRaf();
  assert.equal(doc.activeElement, null, "user touchmove scroll must blur focused MultilineTextField");

  const d50k = host.dispose();
  assert.equal(d50k.ok, true, `50k virtual list dispose must be clean: ${JSON.stringify(d50k)}`);
  assert.equal(d50k.liveTexts, 0);
  assert.equal(d50k.liveViews, 0);
  assert.equal(d50k.liveImages, 0);
  assert.equal(d50k.activeObjectUrls, 0);

  // 2. Synthetic R-04 async echo suppression fence test (sync + microtask + delayed setTimeout + consecutive corrections)
  const sentScrollOffsets = [];
  const fakeBridge = {
    mount: () => 1, flush: () => 1, reconnect: () => 1, dispose: () => 1,
    enqueueEvent(_inst, u8) {
      const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
      if (dv.getInt32(24, true) === 8) {
        sentScrollOffsets.push({ x: dv.getFloat64(32, true), y: dv.getFloat64(40, true) });
      }
      return 1;
    },
  };
  const sDoc = createScrollTestDoc();
  const sHost = hostMod.createBasisWebHost({ container: sDoc.viewport, doc: sDoc, win: {}, bridge: fakeBridge });
  sHost.mount(fakeBridge, { hostGen: 1 });
  assert.equal(sHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
    records: [recCreateView(20, 8), recSetLayoutFrame(20, 0, 0, 390, 800)],
  })), 1);
  const sView = sHost.getView(20);
  sView.el._onScrollAssign = () => {
    // Synchronous echo inside setter!
    sView.el.dispatchEvent({ type: "scroll" });
  };

  // Correction #1 -> offsetY = 400
  assert.equal(sHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
    records: [recSetScrollProps(20, 1 | 4, 390, 10000, 0, 400)], // APPLY_OFFSET_CORRECTION | VERTICAL
  })), 1);
  // Microtask echo at 400
  await Promise.resolve();
  sView.el.dispatchEvent({ type: "scroll" });
  assert.equal(sentScrollOffsets.length, 0, "sync + microtask scroll echoes at 400 must be suppressed");

  // Consecutive correction #2 -> offsetY = 650 before timer expires
  assert.equal(sHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 3, baseSeq: 2, flags: 0,
    records: [recSetScrollProps(20, 1 | 4, 390, 10000, 0, 650)],
  })), 1);
  // Delayed macrotask echo at 650
  await new Promise((r) => setTimeout(r, 12));
  sView.el.dispatchEvent({ type: "scroll" });
  assert.equal(sentScrollOffsets.length, 0, "delayed macrotask scroll echo at 650 must be suppressed");
  assert(sHost.getStats().scrollEchoesSuppressed >= 2, "scrollEchoesSuppressed counter must track suppressed async echoes");

  // Real user scroll away from 650 -> 900 MUST emit ScrollChanged(0, 900)!
  sView.el._onScrollAssign = null;
  sView.el.scrollTop = 900;
  sView.el.dispatchEvent({ type: "scroll" });
  assert.equal(sentScrollOffsets.length, 1, "real user scroll to 900 must emit ScrollChanged");
  assert.equal(sentScrollOffsets[0].y, 900);

  assert.equal(sHost.dispose().ok, true);

  // 3. DEF-04 & DEF-06 regression: real media_forms_root focus() auto-scroll below fold must PRESERVE focus,
  //    even after non-scrolling background taps (pointerdown+pointerup/pointercancel) or boundary wheel/touchmove!
  const runMediaFormsFocusSequence = async (label, preGestureFn, expectDragClearedBeforeFocus = false) => {
    const fDoc = createScrollTestDoc({ simulateFocusAutoScroll: true });
    const fRaf = new Map();
    let fNext = 1;
    const fWin = {
      requestAnimationFrame(cb) { const id = fNext++; fRaf.set(id, cb); return id; },
      cancelAnimationFrame(id) { fRaf.delete(id); },
      setTimeout,
      clearTimeout,
    };
    const drainFRaf = () => { const b = Array.from(fRaf.values()); fRaf.clear(); for (const cb of b) cb(); };
    const fHost = hostMod.createBasisWebHost({ container: fDoc.viewport, doc: fDoc, win: fWin });
    const fEnv = loadBundleWithHost(builtinBundlePath, fHost.adapter);
    const blurFocusEvents = [];
    const origEnqueue = fEnv.bridge.enqueueEvent.bind(fEnv.bridge);
    const wrappedBridge = {
      ...fEnv.bridge,
      enqueueEvent(inst, u8, len) {
        const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
        const kind = dv.getInt32(24, true);
        if (kind === 10 /* TextInputFocus */ && dv.getInt32(32, true) === 0) {
          blurFocusEvents.push(dv.getInt32(20, true));
        }
        return origEnqueue(inst, u8, len);
      },
    };
    assert.equal(fEnv.bridge.selectRoot(5), 1);
    assert(fHost.mount(wrappedBridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);
    const fPwd = fHost.findByLabel("PasswordField");
    const fSv = fHost.findByLabel("MediaFormsScroll");
    assert(fPwd && fSv);

    await preGestureFn(fSv, fHost, fDoc, drainFRaf);
    drainFRaf();
    if (expectDragClearedBeforeFocus) {
      assert.equal(fSv.userScrollDragging, false, `${label}: userScrollDragging must already be false before focus()`);
    }
    const blursBefore = blurFocusEvents.length;
    fPwd.el.focus(); // triggers native auto-scroll + scroll event
    drainFRaf();
    assert(fSv.el.scrollTop > 0, `${label}: focus() auto-scroll must scroll MediaFormsScroll (>0), got ${fSv.el.scrollTop}`);
    assert.equal(fDoc.activeElement, fPwd.el, `${label}: focus() auto-scroll must NEVER blur PasswordField`);
    assert.equal(fHost.getStats().blurOnScrollCount, 0, `${label}: non-gesture auto-scroll must not increment blurOnScrollCount`);
    assert.equal(blurFocusEvents.length, blursBefore, `${label}: must not emit TextInputFocus(focused=false) during auto-scroll`);

    // Positive check: user wheel gesture after focus DOES blur PasswordField & emit TextInputFocus(focused=false)
    fSv.el.dispatchEvent({ type: "wheel", deltaX: 0, deltaY: 120 });
    drainFRaf();
    assert.equal(fDoc.activeElement, null, `${label}: user wheel gesture must blur PasswordField`);
    assert.equal(fHost.getStats().blurOnScrollCount, 1);
    assert.equal(blurFocusEvents.length, blursBefore + 1);
    const disp = fHost.dispose();
    assert.equal(disp.ok, true, `${label}: dispose must be clean: ${JSON.stringify(disp)}`);
    assert.equal(disp.pendingTimers, 0, `${label}: dispose must cancel all pending timers`);
  };

  await runMediaFormsFocusSequence("DEF-06 background tap (pointerdown+pointerup)", (sv) => {
    sv.el.dispatchEvent({ type: "pointerdown" });
    sv.el.dispatchEvent({ type: "pointerup" });
  }, true);
  await runMediaFormsFocusSequence("DEF-04 direct focus()", () => {}, true);
  await runMediaFormsFocusSequence("DEF-06 background tap cancel (pointerdown+pointercancel)", (sv) => {
    sv.el.dispatchEvent({ type: "pointerdown" });
    sv.el.dispatchEvent({ type: "pointercancel" });
  }, true);
  await runMediaFormsFocusSequence("DEF-06 top-boundary overscroll wheel (deltaY=-120)", (sv) => {
    sv.el.dispatchEvent({ type: "wheel", deltaX: 0, deltaY: -120 });
  }, true);
  await runMediaFormsFocusSequence("DEF-06 synthetic wheel without delta (no scroll)", (sv) => {
    sv.el.dispatchEvent({ type: "wheel" });
  }, false);
  await runMediaFormsFocusSequence("DEF-06 boundary touchmove (no scroll)", (sv) => {
    sv.el.dispatchEvent({ type: "touchmove" });
  }, false);
  await runMediaFormsFocusSequence("DEF-06 boundary touchmove + touchend (no scroll)", (sv) => {
    sv.el.dispatchEvent({ type: "touchmove" });
    sv.el.dispatchEvent({ type: "touchend" });
  }, true);
  await runMediaFormsFocusSequence("DEF-06 unconsumed touchmove TTL auto-expiry", async (sv) => {
    sv.el.dispatchEvent({ type: "touchmove" });
    assert.equal(sv.userScrollDragging, true);
    await new Promise((r) => setTimeout(r, 140));
  }, true);

  // Active scrollbar drag (pointerdown held -> scroll -> pointerup) MUST still report dragging=true and blur,
  // and downlink SetTextInputProps(focused=true) after boundary touchmove MUST preserve focus!
  {
    const dragEvents = [];
    const dBridge = {
      mount: () => 1, flush: () => 1, reconnect: () => 1, dispose: () => 1,
      enqueueEvent(_inst, u8) {
        const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
        const kind = dv.getInt32(24, true);
        if (kind === 8) {
          dragEvents.push({
            kind,
            offsetY: dv.getFloat64(40, true),
            dragging: (dv.getInt32(28, true) & 1) !== 0,
          });
        }
        return 1;
      },
    };
    const dDoc = createScrollTestDoc({ simulateFocusAutoScroll: true });
    const dHost = hostMod.createBasisWebHost({ container: dDoc.viewport, doc: dDoc, win: { setTimeout, clearTimeout }, bridge: dBridge });
    dHost.mount(dBridge, { hostGen: 1 });
    const recInsert = (parentId, childId, index) => {
      const b = new ArrayBuffer(24); const dv = new DataView(b);
      dv.setUint16(0, 2, true); dv.setUint16(2, 0, true); dv.setInt32(4, 24, true);
      dv.setInt32(8, parentId, true); dv.setInt32(12, childId, true); dv.setInt32(16, index, true);
      dv.setInt32(20, 0, true);
      return new Uint8Array(b);
    };
    const recSetInputFocus = (viewId, focused, basisVer) => {
      const b = new ArrayBuffer(64); const dv = new DataView(b);
      dv.setUint16(0, 11, true); dv.setUint16(2, 0, true); dv.setInt32(4, 64, true);
      dv.setInt32(8, viewId, true);
      dv.setInt32(12, basisVer, true);
      dv.setInt32(16, 0, true); dv.setInt32(20, 0, true);
      dv.setInt32(24, -1, true); dv.setInt32(28, -1, true);
      dv.setInt32(32, (focused ? 1 : 0) | 8, true); // TEXT_INPUT_FLAG_FOCUSED | TEXT_INPUT_FLAG_EDITABLE
      dv.setInt32(36, 0, true);
      dv.setUint32(40, 0x111111ff, true);
      dv.setUint32(44, 0, true);
      dv.setFloat64(48, 14, true);
      dv.setInt32(56, 0, true); dv.setInt32(60, 0, true);
      return new Uint8Array(b);
    };
    assert.equal(dHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
      records: [
        recCreateView(30, 8), // ScrollView
        recCreateView(31, 9), // TextField
        recInsert(0, 30, 0),
        recInsert(30, 31, 0),
        recSetLayoutFrame(30, 0, 0, 390, 800),
        recSetLayoutFrame(31, 0, 900, 350, 44),
        recSetScrollProps(30, 4, 390, 2000, 0, 0),
      ],
    })), 1);
    const dSv = dHost.getView(30);
    const dTf = dHost.getView(31);
    // 1) Active scrollbar drag (pointerdown held -> scroll -> pointerup)
    dSv.el.dispatchEvent({ type: "pointerdown" });
    assert.equal(dSv.userScrollDragging, true);
    dSv.el.scrollTop = 120;
    dSv.el.dispatchEvent({ type: "scroll" });
    assert.equal(dragEvents.length, 1);
    assert.equal(dragEvents[0].dragging, true, "active scrollbar drag must report dragging=true");
    dSv.el.dispatchEvent({ type: "pointerup" });
    assert.equal(dSv.userScrollDragging, false, "pointerup must clear scrollbar drag state");
    // 2) Boundary touchmove followed by downlink SetTextInputProps(focused=true) auto-scroll preserves focus!
    dSv.el.scrollTop = 0;
    dSv.el.dispatchEvent({ type: "touchmove" });
    assert.equal(dHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
      records: [recSetInputFocus(31, true, 1)],
    })), 1);
    assert.equal(dDoc.activeElement, dTf.el, "DEF-06 downlink focused=true auto-scroll after touchmove must preserve focus");
    assert.equal(dHost.getStats().blurOnScrollCount, 0);
    const dDisp = dHost.dispose();
    assert.equal(dDisp.ok, true);
    assert.equal(dDisp.pendingTimers, 0);
  }

  // 4. DEF-05 regression: X/Y dual-axis fractional flooring (45.8->45, 123.7->123) and container clamping (120->80, 900->500)
  const fcScrolls = [];
  const fcBridge = {
    mount: () => 1, flush: () => 1, reconnect: () => 1, dispose: () => 1,
    enqueueEvent(_inst, u8) {
      const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
      if (dv.getInt32(24, true) === 8) {
        fcScrolls.push({ x: dv.getFloat64(32, true), y: dv.getFloat64(40, true) });
      }
      return 1;
    },
  };
  const fcDoc = createScrollTestDoc({ floorScroll: true, maxScrollX: 80, maxScrollY: 500 });
  const fcHost = hostMod.createBasisWebHost({ container: fcDoc.viewport, doc: fcDoc, win: {}, bridge: fcBridge });
  fcHost.mount(fcBridge, { hostGen: 1 });
  assert.equal(fcHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
    records: [recCreateView(40, 8), recSetLayoutFrame(40, 0, 0, 390, 800)],
  })), 1);
  const fcView = fcHost.getView(40);
  // Fractional X/Y floored by browser
  assert.equal(fcHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
    records: [recSetScrollProps(40, 1 | 2 | 4, 1000, 5000, 45.8, 123.7)],
  })), 1);
  fcView.el.dispatchEvent({ type: "scroll" });
  assert.equal(fcScrolls.length, 0, "DEF-05 floored fractional X/Y echo must be suppressed");
  // Clamped X/Y exceeding browser maxScrollX=80, maxScrollY=500
  assert.equal(fcHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 3, baseSeq: 2, flags: 0,
    records: [recSetScrollProps(40, 1 | 2 | 4, 1000, 5000, 120, 900)],
  })), 1);
  await Promise.resolve();
  fcView.el.dispatchEvent({ type: "scroll" });
  assert.equal(fcScrolls.length, 0, "DEF-05 clamped X/Y echo must be suppressed");
  // Real user scroll afterwards still emits!
  fcView.el.scrollTop = 200;
  fcView.el.dispatchEvent({ type: "scroll" });
  assert.equal(fcScrolls.length, 1, "DEF-05 real user scroll after clamped echo must emit");
  assert.equal(fcScrolls[0].y, 200);
  assert.equal(fcHost.dispose().ok, true);

  console.log("    [PASS] R8.1 50k VirtualList bounded DOM, wheel/touchmove blur, DEF-04 focus auto-scroll & DEF-05 floor/clamp echo fence verified.");
})();
JS
m02_passed=$((m02_passed + 1))

echo "==> [web_ui M-02 4/4] Verifying R8.2 TextField/MultilineTextField attrs, version/IME fence, Enter submit & blur rules..."
node - "$BASIS_ROOT/platforms/web_ui" "$out_builtin/bundle.js" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { pathToFileURL } = require("node:url");

const [webUiDir, builtinBundlePath] = process.argv.slice(2);

function createInputTestDoc() {
  let activeElement = null;
  function createEl(tagName) {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    const el = {
      tagName: String(tagName).toUpperCase(),
      parentNode: null,
      children: [],
      childNodes: [],
      style,
      classList: { add() {}, remove() {}, contains() { return false; } },
      value: "",
      selectionStart: 0,
      selectionEnd: 0,
      _textContent: "",
      setSelectionRange(s, e) { el.selectionStart = s; el.selectionEnd = e; },
      setAttribute(k, v) { attrs.set(String(k), String(v)); },
      getAttribute(k) { return attrs.has(String(k)) ? attrs.get(String(k)) : null; },
      removeAttribute(k) { attrs.delete(String(k)); },
      hasAttribute(k) { return attrs.has(String(k)); },
      focus() { activeElement = el; },
      blur() { if (activeElement === el) { activeElement = null; el.dispatchEvent({ type: "blur" }); } },
      contains(node) { let c = node; while (c) { if (c === el) return true; c = c.parentNode; } return false; },
      appendChild(c) {
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        el.children.push(c); el.childNodes = el.children; c.parentNode = el; return c;
      },
      insertBefore(c, r) {
        if (!r) return el.appendChild(c);
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        const ri = el.children.indexOf(r);
        if (ri < 0) el.children.push(c); else el.children.splice(ri, 0, c);
        el.childNodes = el.children; c.parentNode = el; return c;
      },
      removeChild(c) {
        const i = el.children.indexOf(c);
        if (i >= 0) { el.children.splice(i, 1); el.childNodes = el.children; c.parentNode = null; }
        return c;
      },
      addEventListener(t, fn, capture = false) {
        const key = capture ? `${t}:capture` : t;
        if (!listeners.has(key)) listeners.set(key, []);
        listeners.get(key).push(fn);
      },
      removeEventListener(t, fn, capture = false) {
        const key = capture ? `${t}:capture` : t;
        const l = listeners.get(key);
        if (!l) return;
        const i = l.indexOf(fn);
        if (i >= 0) l.splice(i, 1);
      },
      dispatchEvent(ev) {
        const event = { target: el, currentTarget: el, propagationStopped: false, stopPropagation() { this.propagationStopped = true; }, preventDefault() {}, ...ev };
        const path = [];
        let node = el;
        while (node) { path.push(node); node = node.parentNode; }
        for (let i = path.length - 1; i >= 0; i--) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(`${event.type}:capture`) || []).slice()) fn(event);
          if (event.propagationStopped) return true;
        }
        for (let i = 0; i < path.length; i++) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(event.type) || []).slice()) fn(event);
          if (event.propagationStopped) break;
        }
        return true;
      },
      _listeners: listeners,
    };
    Object.defineProperty(el, "textContent", {
      get() { return el._textContent; },
      set(v) {
        el._textContent = String(v ?? "");
        if (el._textContent === "") { for (const c of el.children) c.parentNode = null; el.children = []; el.childNodes = el.children; }
      },
    });
    return el;
  }
  return { createElement: createEl, viewport: createEl("div"), get activeElement() { return activeElement; } };
}

function loadBundleWithHost(bundlePath, hostGlobal) {
  const rafQueue = new Map();
  let nextId = 1;
  const sandbox = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    __BASIS_WEB_HOST__: hostGlobal,
    requestAnimationFrame(cb) { const id = nextId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(fs.readFileSync(bundlePath, "utf8"), sandbox, { filename: bundlePath });
  return {
    bridge: sandbox.__BASIS_UI_BRIDGE__,
    drainRaf() { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); },
  };
}

function encodeFrame({ hostGen = 1, frameSeq = 1, baseSeq = 0, flags = 1, records = [] }) {
  const totalBytes = 32 + records.reduce((a, r) => a + r.byteLength, 0);
  const buf = new ArrayBuffer(totalBytes); const u8 = new Uint8Array(buf); const dv = new DataView(buf);
  dv.setUint32(0, 0x55534142, true); dv.setInt32(4, 1, true); dv.setUint32(8, totalBytes, true);
  dv.setInt32(12, hostGen, true); dv.setInt32(16, frameSeq, true); dv.setInt32(20, baseSeq, true);
  dv.setInt32(24, records.length, true); dv.setInt32(28, flags, true);
  let off = 32; for (const r of records) { u8.set(r, off); off += r.byteLength; }
  return u8;
}

function recCreateView(viewId, kind) {
  const b = new ArrayBuffer(16); const dv = new DataView(b);
  dv.setUint16(0, 1, true); dv.setUint16(2, 0, true); dv.setInt32(4, 16, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, kind, true); return new Uint8Array(b);
}

function recSetTextInputProps({
  viewId, basisVersion = 0, selStart = 0, selEnd = 0, markedStart = -1, markedEnd = -1,
  inputFlags = 8 | 4, autofillKind = 0, keyboardType = 0, returnKeyType = 0,
  textRgba = 0x0f172aff, fontSize = 15, text = "", placeholder = "",
}) {
  const tUnits = text.length;
  const pUnits = placeholder.length;
  const recLen = 64 + ((((tUnits + pUnits) * 2) + 7) & ~7);
  const b = new ArrayBuffer(recLen); const dv = new DataView(b);
  dv.setUint16(0, 11, true); dv.setUint16(2, 0, true); dv.setInt32(4, recLen, true);
  dv.setInt32(8, viewId, true); dv.setInt32(12, basisVersion, true);
  dv.setInt32(16, selStart, true); dv.setInt32(20, selEnd, true);
  dv.setInt32(24, markedStart, true); dv.setInt32(28, markedEnd, true);
  dv.setInt32(32, inputFlags, true); dv.setInt32(36, autofillKind, true);
  dv.setUint32(40, textRgba >>> 0, true);
  dv.setUint32(44, (keyboardType & 0xff) | ((returnKeyType & 0xff) << 8), true);
  dv.setFloat64(48, fontSize, true);
  dv.setInt32(56, tUnits, true); dv.setInt32(60, pUnits, true);
  for (let i = 0; i < tUnits; i++) dv.setUint16(64 + i * 2, text.charCodeAt(i), true);
  for (let i = 0; i < pUnits; i++) dv.setUint16(64 + tUnits * 2 + i * 2, placeholder.charCodeAt(i), true);
  return new Uint8Array(b);
}

(async () => {
  const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);

  // 1. Real media_forms_root (selectRoot(5)) form attributes, Enter submit, IME Enter ignore & tap-to-blur
  const doc = createInputTestDoc();
  const rafQueue = new Map();
  let nextRafId = 1;
  const winObj = {
    requestAnimationFrame(cb) { const id = nextRafId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
    setTimeout,
    clearTimeout,
  };
  const drainRaf = () => { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); };
  const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: winObj });
  const env = loadBundleWithHost(builtinBundlePath, host.adapter);
  assert.equal(env.bridge.selectRoot(5), 1);
  assert(host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);

  const email = host.findByLabel("EmailField");
  const pwd = host.findByLabel("PasswordField");
  const dynField = host.findByLabel("DynamicSubmitField");
  assert(email && pwd && dynField);

  assert.equal(email.el.getAttribute("inputmode"), "email");
  assert.equal(email.el.getAttribute("autocomplete"), "email");
  assert.equal(email.el.getAttribute("enterkeyhint"), "next");
  assert.equal(email.el.getAttribute("autocorrect"), "on");
  assert.equal(email.el.getAttribute("type"), "text", "Email keeps type=text so setSelectionRange never throws");
  assert.equal(pwd.el.getAttribute("type"), "password");
  assert.equal(pwd.el.getAttribute("autocomplete"), "current-password");
  assert.equal(pwd.el.getAttribute("enterkeyhint"), "done");
  assert.equal(dynField.el.getAttribute("autocomplete"), "username");
  assert.equal(dynField.el.getAttribute("enterkeyhint"), "go");

  // Single-line Enter while NOT composing -> submits!
  pwd.el.focus();
  pwd.el.dispatchEvent({ type: "focus" });
  pwd.el.value = "secret123";
  pwd.el.selectionStart = 9; pwd.el.selectionEnd = 9;
  pwd.el.dispatchEvent({ type: "input" });
  pwd.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
  drainRaf();
  assert(host.findByLabel("MediaFormsStatus").el.textContent.includes("submits=1"), "non-composing Enter must emit TextInputSubmit");

  // Enter during IME composition -> MUST NOT submit!
  pwd.el.dispatchEvent({ type: "compositionstart" });
  pwd.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
  drainRaf();
  assert(host.findByLabel("MediaFormsStatus").el.textContent.includes("submits=1"), "IME composing Enter must NOT submit");
  pwd.el.dispatchEvent({ type: "compositionend" });

  // Clicking a Button must NOT blur active input via container tap-to-blur handler!
  const beforeBtnBlur = host.getStats().blurOnTapCount;
  host.findByLabel("ToggleWeightBtn").el.dispatchEvent({ type: "pointerdown" });
  assert.equal(host.getStats().blurOnTapCount, beforeBtnBlur, "tapping Button must not trigger tap-to-blur");

  // Clicking non-input/non-button text label MUST blur active input!
  assert.equal(doc.activeElement, pwd.el);
  host.findByLabel("MediaFormsStatus").el.dispatchEvent({ type: "pointerdown" });
  assert.equal(doc.activeElement, null, "tapping non-input/non-button area must blur active input");
  assert.equal(host.getStats().blurOnTapCount, beforeBtnBlur + 1);

  assert.equal(host.dispose().ok, true);

  // 2. Synthetic basis_version + IME composition fence + MultilineTextField Enter + focused=false blur
  const captured = [];
  const fakeBridge = {
    mount: () => 1, flush: () => 1, reconnect: () => 1, dispose: () => 1,
    enqueueEvent(_inst, u8) {
      const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
      const kind = dv.getInt32(24, true);
      captured.push({
        kind,
        ver: dv.byteLength >= 36 ? dv.getInt32(32, true) : 0,
        markedStart: dv.byteLength >= 48 ? dv.getInt32(44, true) : -1,
        markedEnd: dv.byteLength >= 52 ? dv.getInt32(48, true) : -1,
      });
      return 1;
    },
  };
  const iDoc = createInputTestDoc();
  const iHost = hostMod.createBasisWebHost({ container: iDoc.viewport, doc: iDoc, win: {}, bridge: fakeBridge });
  iHost.mount(fakeBridge, { hostGen: 1 });
  assert.equal(iHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
    records: [
      recCreateView(30, 9),
      recCreateView(31, 10),
      recSetTextInputProps({ viewId: 30, basisVersion: 0, inputFlags: 8 | 4, text: "", placeholder: "Name" }),
      recSetTextInputProps({ viewId: 31, basisVersion: 0, inputFlags: 2 | 4, text: "line1", placeholder: "Notes" }), // editable=false
    ],
  })), 1);

  const single = iHost.getView(30);
  const multi = iHost.getView(31);
  assert.equal(multi.el.getAttribute("readonly"), "readonly", "editable=false must set readonly");
  multi.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
  assert.equal(captured.some((e) => e.kind === 14), false, "MultilineTextField Enter must NOT emit TextInputSubmit");

  // User types "hi" -> localVersion = 1
  single.el.focus();
  single.el.dispatchEvent({ type: "focus" });
  single.el.value = "hi"; single.el.selectionStart = 2; single.el.selectionEnd = 2;
  single.el.dispatchEvent({ type: "input" });
  assert.equal(single.localVersion, 1);

  // Stale downlink basisVersion=0 < localVersion=1 -> MUST BE REJECTED
  assert.equal(iHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
    records: [recSetTextInputProps({ viewId: 30, basisVersion: 0, inputFlags: 1 | 8 | 4, text: "stale", selStart: 0, selEnd: 5 })],
  })), 1);
  assert.equal(single.el.value, "hi", "stale basis_version < localVersion must be rejected");
  assert.equal(iHost.getStats().textStaleWritesIgnored, 1);

  // IME composition active: even basisVersion=99 MUST NOT overwrite composing text!
  single.el.dispatchEvent({ type: "compositionstart" });
  single.el.value = "hinihao"; single.el.selectionStart = 7; single.el.selectionEnd = 7;
  single.el.dispatchEvent({ type: "compositionupdate", data: "nihao" });
  const compSnap = captured.filter((e) => e.kind === 9).at(-1);
  assert(compSnap && compSnap.markedStart === 2 && compSnap.markedEnd === 7, `expected marked range [2,7], got ${JSON.stringify(compSnap)}`);
  assert.equal(iHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 3, baseSeq: 2, flags: 0,
    records: [recSetTextInputProps({ viewId: 30, basisVersion: 99, inputFlags: 1 | 8 | 4, text: "server_overwrite", selStart: 0, selEnd: 16 })],
  })), 1);
  assert.equal(single.el.value, "hinihao", "IME composing state must block downlink overwrite");
  assert.equal(iHost.getStats().textComposingWritesIgnored, 1);

  // End composition with committed text "hi你好" -> clears marked range
  single.el.value = "hi你好"; single.el.selectionStart = 4; single.el.selectionEnd = 4;
  single.el.dispatchEvent({ type: "compositionend" });
  const endSnap = captured.filter((e) => e.kind === 9).at(-1);
  assert.equal(endSnap.markedStart, -1);
  assert.equal(endSnap.markedEnd, -1);

  // Matching basisVersion >= localVersion AFTER compositionend -> APPLIED!
  assert.equal(iHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 4, baseSeq: 3, flags: 0,
    records: [recSetTextInputProps({ viewId: 30, basisVersion: single.localVersion, inputFlags: 1 | 8 | 4, text: "confirmed", selStart: 0, selEnd: 9 })],
  })), 1);
  assert.equal(single.el.value, "confirmed");
  assert.equal(iHost.getStats().textWritesApplied, 1);

  // Downlink focused=false -> MUST blur active input!
  assert.equal(iDoc.activeElement, single.el);
  assert.equal(iHost.submit(encodeFrame({
    hostGen: 1, frameSeq: 5, baseSeq: 4, flags: 0,
    records: [recSetTextInputProps({ viewId: 30, basisVersion: single.localVersion, inputFlags: 8, text: "confirmed" })],
  })), 1);
  assert.equal(iDoc.activeElement, null, "downlink focused=false must blur active input");

  // DEF-03 regression (separate frame & same-frame) on both TextField and MultilineTextField!
  for (const [vid, isSingle] of [[30, true], [31, false]]) {
    const v = iHost.getView(vid);
    // Case A: IME composing -> downlink focused=false (applyTextSelection=false) -> next frame write + refocus Enter
    v.el.focus(); v.el.dispatchEvent({ type: "focus" });
    v.el.dispatchEvent({ type: "compositionstart" });
    v.el.value = "ni"; v.el.selectionStart = 2; v.el.selectionEnd = 2;
    v.el.dispatchEvent({ type: "compositionupdate", data: "ni" });
    assert.equal(v.isComposing, true);
    const fBase = iHost.getStats().lastSeq;
    assert.equal(iHost.submit(encodeFrame({
      hostGen: 1, frameSeq: fBase + 1, baseSeq: fBase, flags: 0,
      records: [recSetTextInputProps({ viewId: vid, basisVersion: v.localVersion, inputFlags: 8, text: "ni" })],
    })), 1);
    assert.equal(iDoc.activeElement, null, `DEF-03 Case A view ${vid} must blur`);
    assert.equal(v.isComposing, false, `DEF-03 Case A view ${vid} must clear isComposing`);
    assert.equal(v.markedStart, -1);
    assert.equal(v.markedEnd, -1);
    assert.equal(iHost.submit(encodeFrame({
      hostGen: 1, frameSeq: fBase + 2, baseSeq: fBase + 1, flags: 0,
      records: [recSetTextInputProps({ viewId: vid, basisVersion: v.localVersion, inputFlags: 8 | 4, text: "reset_val", selStart: 0, selEnd: 9 })],
    })), 1);
    assert.equal(v.el.value, "reset_val", `DEF-03 Case A view ${vid} subsequent write must apply`);

    // Case B: IME composing -> SAME-FRAME downlink focused=false + applyTextSelection=true
    v.el.focus(); v.el.dispatchEvent({ type: "focus" });
    v.el.dispatchEvent({ type: "compositionstart" });
    v.el.value = "wo"; v.el.selectionStart = 2; v.el.selectionEnd = 2;
    v.el.dispatchEvent({ type: "compositionupdate", data: "wo" });
    const fSame = iHost.getStats().lastSeq;
    assert.equal(iHost.submit(encodeFrame({
      hostGen: 1, frameSeq: fSame + 1, baseSeq: fSame, flags: 0,
      records: [recSetTextInputProps({ viewId: vid, basisVersion: v.localVersion, inputFlags: 8 | 4, text: "cleared_by_app", selStart: 0, selEnd: 14 })],
    })), 1);
    assert.equal(iDoc.activeElement, null);
    assert.equal(v.isComposing, false);
    assert.equal(v.el.value, "cleared_by_app", `DEF-03 Case B view ${vid} same-frame write must apply`);
    if (isSingle) {
      const submitsBefore = captured.filter((e) => e.kind === 14).length;
      v.el.focus(); v.el.dispatchEvent({ type: "focus" });
      v.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
      assert.equal(captured.filter((e) => e.kind === 14).length, submitsBefore + 1, "DEF-03 refocus Enter must emit TextInputSubmit");
    }
  }

  assert.equal(iHost.dispose().ok, true);
  console.log("    [PASS] R8.2 TextField/MultilineTextField attrs, version/IME fence, DEF-03 downlink blur reset, Enter submit & blur verified.");
})();
JS
m02_passed=$((m02_passed + 1))

# ==============================================================================
# M-03: NavigationStack / BottomSheet / ModalDialog two-tier isolation, R-05 IME
#       isolation & focus restore, 14 ViewKind structural population audit &
#       read-only external multi-package full-feature suite (R9, R10, C-02)
# ==============================================================================
m03_passed=0
m03_failed=0
m03_unknown=0

echo "==> [web_ui M-03 1/2] Verifying R9/R-05 NavigationStack, BottomSheet, ModalDialog, two-tier isolation & IME focus restore..."
node - "$BASIS_ROOT/platforms/web_ui" "$out_builtin/bundle.js" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { pathToFileURL } = require("node:url");

const [webUiDir, builtinBundlePath] = process.argv.slice(2);

function createOverlayTestDoc() {
  let activeElement = null;
  const docListeners = new Map();
  function addL(map, t, fn, capture = false) {
    const k = capture ? `${t}:capture` : t;
    if (!map.has(k)) map.set(k, []);
    map.get(k).push(fn);
  }
  function remL(map, t, fn, capture = false) {
    const k = capture ? `${t}:capture` : t;
    const arr = map.get(k);
    if (!arr) return;
    const i = arr.indexOf(fn);
    if (i >= 0) arr.splice(i, 1);
  }
  function createEl(tagName) {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    const el = {
      tagName: String(tagName).toUpperCase(),
      parentNode: null,
      children: [],
      childNodes: [],
      style,
      classList: { add() {}, remove() {}, contains() { return false; } },
      hidden: false,
      inert: false,
      value: "",
      selectionStart: 0,
      selectionEnd: 0,
      scrollLeft: 0,
      scrollTop: 0,
      _textContent: "",
      setSelectionRange(s, e) { el.selectionStart = s; el.selectionEnd = e; },
      setAttribute(k, v) { attrs.set(String(k), String(v)); },
      getAttribute(k) { return attrs.has(String(k)) ? attrs.get(String(k)) : null; },
      removeAttribute(k) { attrs.delete(String(k)); },
      hasAttribute(k) { return attrs.has(String(k)); },
      getBoundingClientRect() {
        let left = 0, top = 0, cur = el;
        while (cur) {
          const lx = parseFloat(cur.style.left);
          const ly = parseFloat(cur.style.top);
          if (Number.isFinite(lx)) left += lx;
          if (Number.isFinite(ly)) top += ly;
          cur = cur.parentNode;
        }
        const width = parseFloat(el.style.width) || 0;
        const height = parseFloat(el.style.height) || 0;
        return { left, top, width, height, right: left + width, bottom: top + height };
      },
      focus() {
        if (el.inert) return;
        activeElement = el;
      },
      blur() {
        if (activeElement === el) {
          activeElement = null;
          el.dispatchEvent({ type: "blur" });
        }
      },
      contains(node) { let c = node; while (c) { if (c === el) return true; c = c.parentNode; } return false; },
      appendChild(c) {
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        el.children.push(c); el.childNodes = el.children; c.parentNode = el; return c;
      },
      insertBefore(c, r) {
        if (!r) return el.appendChild(c);
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        const ri = el.children.indexOf(r);
        if (ri < 0) el.children.push(c); else el.children.splice(ri, 0, c);
        el.childNodes = el.children; c.parentNode = el; return c;
      },
      removeChild(c) {
        const i = el.children.indexOf(c);
        if (i >= 0) { el.children.splice(i, 1); el.childNodes = el.children; c.parentNode = null; }
        return c;
      },
      addEventListener(t, fn, capture = false) { addL(listeners, t, fn, capture); },
      removeEventListener(t, fn, capture = false) { remL(listeners, t, fn, capture); },
      dispatchEvent(ev) {
        const event = {
          target: el,
          currentTarget: el,
          propagationStopped: false,
          defaultPrevented: false,
          stopPropagation() { this.propagationStopped = true; },
          preventDefault() { this.defaultPrevented = true; },
          ...ev,
        };
        const path = [];
        let node = el;
        while (node) { path.push(node); node = node.parentNode; }
        // Capture from doc -> root -> el
        for (const fn of (docListeners.get(`${event.type}:capture`) || []).slice()) fn(event);
        if (event.propagationStopped) return true;
        for (let i = path.length - 1; i >= 0; i--) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(`${event.type}:capture`) || []).slice()) fn(event);
          if (event.propagationStopped) return true;
        }
        // Bubble from el -> root -> doc
        for (let i = 0; i < path.length; i++) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(event.type) || []).slice()) fn(event);
          if (event.propagationStopped) return true;
        }
        for (const fn of (docListeners.get(event.type) || []).slice()) fn(event);
        return true;
      },
      _listeners: listeners,
    };
    Object.defineProperty(el, "textContent", {
      get() { return el._textContent; },
      set(v) {
        el._textContent = String(v ?? "");
        if (el._textContent === "") { for (const c of el.children) c.parentNode = null; el.children = []; el.childNodes = el.children; }
      },
    });
    return el;
  }
  const viewport = createEl("div");
  const doc = {
    createElement: createEl,
    viewport,
    get activeElement() { return activeElement; },
    set activeElement(v) { activeElement = v; },
    addEventListener(t, fn, capture = false) { addL(docListeners, t, fn, capture); },
    removeEventListener(t, fn, capture = false) { remL(docListeners, t, fn, capture); },
    dispatchEvent(ev) {
      const event = {
        target: doc,
        currentTarget: doc,
        propagationStopped: false,
        defaultPrevented: false,
        stopPropagation() { this.propagationStopped = true; },
        preventDefault() { this.defaultPrevented = true; },
        ...ev,
      };
      for (const fn of (docListeners.get(`${event.type}:capture`) || []).slice()) fn(event);
      if (event.propagationStopped) return true;
      for (const fn of (docListeners.get(event.type) || []).slice()) fn(event);
      return true;
    },
    _docListenerCount() {
      let n = 0;
      for (const arr of docListeners.values()) n += arr.length;
      return n;
    },
  };
  return doc;
}

function loadBundleWithHost(bundlePath, hostGlobal) {
  const rafQueue = new Map();
  let nextId = 1;
  const sandbox = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    __BASIS_WEB_HOST__: hostGlobal,
    requestAnimationFrame(cb) { const id = nextId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(fs.readFileSync(bundlePath, "utf8"), sandbox, { filename: bundlePath });
  return {
    bridge: sandbox.__BASIS_UI_BRIDGE__,
    drainRaf() { const b = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of b) cb(); },
  };
}

function createHostWin() {
  const rafQueue = new Map();
  let nextRafId = 1;
  const winListeners = new Map();
  const winObj = {
    requestAnimationFrame(cb) { const id = nextRafId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
    setTimeout,
    clearTimeout,
    addEventListener(t, fn, capture = false) {
      const k = capture ? `${t}:capture` : t;
      if (!winListeners.has(k)) winListeners.set(k, []);
      winListeners.get(k).push(fn);
    },
    removeEventListener(t, fn, capture = false) {
      const k = capture ? `${t}:capture` : t;
      const arr = winListeners.get(k);
      if (!arr) return;
      const i = arr.indexOf(fn);
      if (i >= 0) arr.splice(i, 1);
    },
    _listenerCount() {
      let n = 0;
      for (const arr of winListeners.values()) n += arr.length;
      return n;
    },
  };
  const drainRaf = (maxRounds = 4) => {
    for (let r = 0; r < maxRounds && rafQueue.size > 0; r++) {
      const b = Array.from(rafQueue.values());
      rafQueue.clear();
      for (const cb of b) cb();
    }
  };
  return { winObj, drainRaf };
}

(async () => {
  const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);
  const wire = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);

  // =========================================================================
  // 1. modal_sheet_interactive_root (selectRoot(6)) end-to-end journey
  // =========================================================================
  {
    const doc = createOverlayTestDoc();
    const { winObj, drainRaf } = createHostWin();
    const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: winObj });
    const env = loadBundleWithHost(builtinBundlePath, host.adapter);
    assert.equal(env.bridge.selectRoot(6), 1, "selectRoot(6) modal_sheet_interactive_root");
    assert(host.mount(env.bridge, { hostGen: 1, width: 390, height: 700, scale: 2 }) > 0);
    drainRaf();

    const baseContent = host.findByLabel("Base Content");
    const statusText = host.findByLabel("Interactive Status");
    const sheet = host.findByLabel("Interactive BottomSheet");
    const modal = host.findByLabel("Interactive ModalDialog");
    const openSheetBtn = host.findByLabel("Open Two-Page Sheet");
    const baseActionBtn = host.findByLabel("Base Action");
    assert(baseContent && statusText && sheet && modal && openSheetBtn && baseActionBtn);

    const statusStr = () => {
      assert(statusText.el.textContent.length > 0);
      return statusText.text;
    };
    // Closed overlays must NOT block clicks to underlying base buttons.
    assert.equal(sheet.el.style.pointerEvents, "none");
    assert.equal(modal.el.style.pointerEvents, "none");
    assert.equal(baseContent.a11yIsolated, false);
    baseActionBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert(statusStr().includes("BT:1"), `expected BT:1, got ${statusStr()}`);

    // Open 2-page BottomSheet -> only page 2 visible & active; page 1 hidden/isolated & preserved; Base isolated.
    openSheetBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert.equal(sheet.children.length, 2, "2-page BottomSheet must keep both pages mounted");
    const sheetPage1 = host.getView(sheet.children[0]);
    const sheetPage2 = host.getView(sheet.children[1]);
    assert.equal(baseContent.a11yIsolated, true);
    assert.equal(baseContent.el.inert, true);
    assert.equal(baseContent.el.getAttribute("aria-hidden"), "true");
    assert.equal(baseActionBtn.el.style.pointerEvents, "none");
    assert.equal(sheet.a11yIsolated, false);
    assert.equal(sheet.el.getAttribute("aria-modal"), "true");
    assert.equal(sheet.el.style.pointerEvents, "auto");
    assert.equal(sheetPage1.a11yIsolated, true);
    assert.equal(sheetPage1.el.hidden, true);
    assert.equal(sheetPage1.el.style.display, "none");
    assert.equal(sheetPage2.a11yIsolated, false);
    assert.equal(sheetPage2.el.hidden, false);
    assert.equal(sheetPage2.el.style.display, "");
    assert(statusStr().includes("SD:2 SDM:0 P1D:0 P2D:0"), statusStr());

    // Clicking isolated Base Action while BottomSheet is open MUST NOT fire.
    baseActionBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert(statusStr().includes("BT:1"), "isolated Base Action must remain blocked");

    // Downward drag CANCEL on BottomSheet starting on a Button (< 0.45 threshold) ->
    // translateY feedback, snap back, AND suppress trailing browser click on the Button!
    const sheetLockedBtn = host.findByLabel("Sheet Present Locked Alert");
    const sheetDismBtn = host.findByLabel("Sheet Present Dismissible");
    assert(sheetLockedBtn && sheetDismBtn);
    sheetLockedBtn.el.dispatchEvent({ type: "pointerdown", pointerId: 1, clientX: 195, clientY: 260, buttons: 1, timeStamp: 100 });
    sheetLockedBtn.el.dispatchEvent({ type: "pointermove", pointerId: 1, clientX: 195, clientY: 360, buttons: 1, timeStamp: 250 });
    drainRaf();
    assert(sheet.el.style.transform.startsWith("translateY("), `expected translateY during sheet drag, got '${sheet.el.style.transform}'`);
    sheetLockedBtn.el.dispatchEvent({ type: "pointerup", pointerId: 1, clientX: 195, clientY: 360, buttons: 0, timeStamp: 350 });
    sheetLockedBtn.el.dispatchEvent({ type: "click" }); // trailing browser click after drag must be suppressed!
    drainRaf();
    assert.equal(sheet.el.style.transform, "", "cancelled sheet drag must reset translateY");
    assert(statusStr().includes("SD:2 SDM:0 P1D:0 P2D:0 MO:0"), "cancelled sheet drag over button must keep sheet open and suppress trailing click");

    // Present locked Alert ModalDialog over open 2-page BottomSheet -> two-level isolation (Modal > Sheet > Base)!
    sheetLockedBtn.el.dispatchEvent({ type: "click" });
    drainRaf();

    assert.equal(modal.el.getAttribute("data-modal-open"), "true");
    assert.equal(modal.a11yIsolated, false);
    assert.equal(modal.el.getAttribute("aria-modal"), "true");
    assert.equal(modal.el.style.pointerEvents, "auto");
    assert.equal(sheet.a11yIsolated, true, "ModalDialog must isolate open BottomSheet");
    assert.equal(sheet.el.inert, true);
    assert.equal(sheet.el.getAttribute("aria-hidden"), "true");
    assert.equal(sheet.el.style.pointerEvents, "none");
    assert.equal(sheetDismBtn.el.style.pointerEvents, "none");
    assert.equal(baseContent.a11yIsolated, true);

    // Clicking isolated BottomSheet button under open ModalDialog MUST NOT fire.
    sheetDismBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert(statusStr().includes("MO:1 MK:locked_alert"), "isolated sheet button must not replace locked modal");

    const alertCard = host.findByLabel("Locked Alert Card");
    const lockedBackdrop = host.findByLabel("Modal Overlay Backdrop");
    assert(alertCard && lockedBackdrop);
    assert.equal(alertCard.el.getAttribute("role"), "alertdialog");
    assert.equal(lockedBackdrop.pointerEvents, true);

    // Non-dismissible backdrop tap MUST NOT close modal.
    lockedBackdrop.el.dispatchEvent({ type: "pointerdown", clientX: 12, clientY: 12 });
    lockedBackdrop.el.dispatchEvent({ type: "pointerup", clientX: 12, clientY: 12 });
    drainRaf();
    assert(statusStr().includes("MO:1 MK:locked_alert MDM:0 MC:0 MD:0"), statusStr());

    // Escape key on non-dismissible modal MUST NOT close modal.
    doc.dispatchEvent({ type: "keydown", key: "Escape" });
    drainRaf();
    assert(statusStr().includes("MO:1 MK:locked_alert MDM:0 MC:0 MD:0"), "Escape on locked alert must not dismiss");

    // Replace with dismissible Dialog modal -> cancelled backdrop touch does NOT close, completed touch DOES close!
    const replaceBtn = host.findByLabel("Replace With Dismissible");
    assert(replaceBtn);
    replaceBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    host.flush();
    const dialogCard = host.findByLabel("Dismissible Dialog Card");
    const openBackdrop = host.findByLabel("Modal Overlay Backdrop");
    assert(dialogCard && openBackdrop);
    assert.equal(dialogCard.el.getAttribute("role"), "dialog");
    assert(statusStr().includes("MO:1 MK:dismissible_dialog MDM:0 MC:0 MD:1"), statusStr());

    // Cancelled touch must NOT dismiss.
    openBackdrop.el.dispatchEvent({ type: "pointerdown", clientX: 12, clientY: 12 });
    openBackdrop.el.dispatchEvent({ type: "pointercancel", clientX: 12, clientY: 12 });
    openBackdrop.el.dispatchEvent({ type: "pointerup", clientX: 12, clientY: 12 });
    drainRaf();
    assert.equal(modal.el.getAttribute("data-modal-open"), "true");

    // Completed backdrop touch MUST dismiss modal & demote isolation back to BottomSheet!
    openBackdrop.el.dispatchEvent({ type: "pointerdown", clientX: 12, clientY: 12 });
    openBackdrop.el.dispatchEvent({ type: "pointerup", clientX: 12, clientY: 12 });
    drainRaf();
    host.flush();
    assert.equal(modal.el.getAttribute("data-modal-open"), "false");
    assert.equal(modal.el.style.pointerEvents, "none");
    assert.equal(sheet.a11yIsolated, false, "BottomSheet must become interactive after ModalDialog closes");
    assert.equal(sheet.el.inert, false);
    assert.equal(sheet.el.getAttribute("aria-modal"), "true");
    assert.equal(baseContent.a11yIsolated, true, "Base Content must stay isolated while BottomSheet remains open");
    assert(statusStr().includes("MO:0 MK: MDM:1 MC:0 MD:2"), statusStr());

    // Re-open dismissible modal from restored BottomSheet & dismiss via Escape key -> NavTransaction Start -> Commit!
    sheetDismBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert.equal(modal.el.getAttribute("data-modal-open"), "true");
    doc.dispatchEvent({ type: "keydown", key: "Escape" });
    drainRaf();
    host.flush();
    assert.equal(modal.el.getAttribute("data-modal-open"), "false");
    assert.equal(sheet.a11yIsolated, false);
    assert(statusStr().includes("MO:0 MK: MDM:2 MC:1 MD:3"), `expected Escape commit MC:1, got ${statusStr()}`);

    // Downward drag COMMIT on 2-page BottomSheet (>= 0.45 threshold) -> full-stack disposal & Base Content unisolated!
    sheetPage2.el.dispatchEvent({ type: "pointerdown", pointerId: 2, clientX: 195, clientY: 220, buttons: 1, timeStamp: 500 });
    sheetPage2.el.dispatchEvent({ type: "pointermove", pointerId: 2, clientX: 195, clientY: 560, buttons: 1, timeStamp: 650 });
    drainRaf();
    assert(sheet.el.style.transform.startsWith("translateY("));
    sheetPage2.el.dispatchEvent({ type: "pointerup", pointerId: 2, clientX: 195, clientY: 560, buttons: 0, timeStamp: 750 });
    drainRaf();
    host.flush();
    assert.equal(sheet.el.getAttribute("data-sheet-open"), "false");
    assert.equal(sheet.el.style.pointerEvents, "none");
    assert.equal(baseContent.a11yIsolated, false);
    assert.equal(baseContent.el.inert, false);
    assert.equal(baseActionBtn.el.style.pointerEvents, "auto");
    assert(statusStr().includes("SD:0 SDM:1 P1D:1 P2D:1"), statusStr());

    baseActionBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert(statusStr().includes("BT:2"), "restored Base Action must be clickable");

    const disp = host.dispose();
    assert.equal(disp.ok, true, `modal_sheet_interactive_root dispose clean: ${JSON.stringify(disp)}`);
    assert.equal(disp.globalListeners, 0);
    assert.equal(doc._docListenerCount(), 0, "doc listeners must be 0 after dispose");
    assert.equal(winObj._listenerCount(), 0, "win listeners must be 0 after dispose");
  }

  // =========================================================================
  // 2. nav_canvas_golden_root (selectRoot(3)): NavigationStack edge swipe
  //    cancel/commit, BottomSheet backdrop tap, CanvasView pool cleanup & R-05
  //    IME composition isolation + focus restoration across NavStack & Sheet
  // =========================================================================
  {
    const doc = createOverlayTestDoc();
    const { winObj, drainRaf } = createHostWin();
    const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: winObj });
    const env = loadBundleWithHost(builtinBundlePath, host.adapter);
    assert.equal(env.bridge.selectRoot(3), 1, "selectRoot(3) nav_canvas_golden_root");
    assert(host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);
    drainRaf();

    const navStack = host.getViews().find((v) => v.kind === wire.ViewKind.NavigationStack);
    const searchInput = host.findByLabel("Search Input");
    const openItem1 = host.findByLabel("Open Item 1");
    assert(navStack && searchInput && openItem1);

    // Focus Search Input & enter active IME composition BEFORE pushing Detail page (R-05).
    searchInput.el.focus();
    searchInput.el.dispatchEvent({ type: "focus" });
    searchInput.el.dispatchEvent({ type: "compositionstart" });
    searchInput.el.value = "nihao";
    searchInput.el.selectionStart = 5;
    searchInput.el.selectionEnd = 5;
    searchInput.el.dispatchEvent({ type: "compositionupdate", data: "nihao" });
    assert.equal(searchInput.isComposing, true);
    assert.equal(doc.activeElement, searchInput.el);

    // Push detail-1 page via Open Item 1 button.
    openItem1.el.dispatchEvent({ type: "mousedown" });
    openItem1.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert.equal(navStack.children.length, 2);
    const homePage = host.getView(navStack.children[0]);
    const detailPage = host.getView(navStack.children[1]);
    assert.equal(homePage.a11yIsolated, true);
    assert.equal(homePage.el.inert, true);
    assert.equal(homePage.el.getAttribute("aria-hidden"), "true");
    assert.equal(detailPage.a11yIsolated, false);

    // R-05: Search Input must have been blurred with IME state cleared & savedFocusForRestore=true.
    assert.equal(doc.activeElement, null, "isolated Search Input must be blurred");
    assert.equal(searchInput.isComposing, false, "R-05 isolation must clear isComposing");
    assert.equal(searchInput.markedStart, -1);
    assert.equal(searchInput.markedEnd, -1);
    assert.equal(searchInput.savedFocusForRestore, true);

    // Verify CanvasView placeholder active_text_ids are held while detail-1 is mounted.
    const chartCanvas = host.findByLabel("Chart Canvas");
    assert(chartCanvas && chartCanvas.kind === wire.ViewKind.CanvasView);
    assert(chartCanvas.canvasHeldTextIds.length > 0, "Chart Canvas must hold active_text_ids");

    // On detail-1: focus Detail Note Input in IME composition, open Detail Action Sheet, then tap sheet backdrop!
    const detailNote = host.findByLabel("Detail Note Input");
    const openSheetBtn = host.findByLabel("Open Sheet");
    const detailSheet = host.findByLabel("Detail Action Sheet");
    assert(detailNote && openSheetBtn && detailSheet);

    detailNote.el.focus();
    detailNote.el.dispatchEvent({ type: "focus" });
    detailNote.el.dispatchEvent({ type: "compositionstart" });
    detailNote.el.value = "caogao";
    detailNote.el.selectionStart = 6;
    detailNote.el.selectionEnd = 6;
    detailNote.el.dispatchEvent({ type: "compositionupdate", data: "caogao" });
    assert.equal(detailNote.isComposing, true);

    openSheetBtn.el.dispatchEvent({ type: "mousedown" });
    openSheetBtn.el.dispatchEvent({ type: "click" });
    drainRaf();
    assert.equal(detailSheet.el.getAttribute("data-sheet-open"), "true");
    assert.equal(doc.activeElement, null, "Detail Note Input must blur on BottomSheet isolation");
    assert.equal(detailNote.isComposing, false, "R-05 Detail Note Input IME must clear on sheet isolation");
    assert.equal(detailNote.savedFocusForRestore, true);

    // Click empty backdrop on Detail Action Sheet (target === detailSheet.el) -> Start -> Commit dismiss!
    detailSheet.el.dispatchEvent({ type: "pointerdown", pointerId: 3, clientX: 195, clientY: 60, buttons: 1, timeStamp: 100 });
    detailSheet.el.dispatchEvent({ type: "pointerup", pointerId: 3, clientX: 195, clientY: 60, buttons: 0, timeStamp: 160 });
    drainRaf();
    host.flush();
    assert.equal(detailSheet.el.getAttribute("data-sheet-open"), "false");
    assert.equal(doc.activeElement, detailNote.el, "R-05 Detail Note Input focus must restore after BottomSheet close");
    assert.equal(detailNote.isComposing, false, "R-05 restored Detail Note Input must not have stale isComposing");

    // NavigationStack left-edge back swipe CANCEL (progress 100/390 ~ 0.256 < 0.5).
    navStack.el.dispatchEvent({ type: "pointerdown", pointerId: 4, clientX: 10, clientY: 400, offsetX: 10, offsetY: 400, buttons: 1, timeStamp: 300 });
    navStack.el.dispatchEvent({ type: "pointermove", pointerId: 4, clientX: 110, clientY: 400, buttons: 1, timeStamp: 500 });
    drainRaf();
    assert(detailPage.el.style.transform.startsWith("translateX("), `expected translateX during edge swipe, got '${detailPage.el.style.transform}'`);
    navStack.el.dispatchEvent({ type: "pointerup", pointerId: 4, clientX: 110, clientY: 400, buttons: 0, timeStamp: 650 });
    drainRaf();
    assert.equal(detailPage.el.style.transform, "", "cancelled edge swipe must reset translateX");
    assert.equal(navStack.children.length, 2, "cancelled edge swipe must keep detail page pushed");

    // NavigationStack left-edge back swipe COMMIT (progress 250/390 ~ 0.641 >= 0.5).
    navStack.el.dispatchEvent({ type: "pointerdown", pointerId: 5, clientX: 8, clientY: 400, offsetX: 8, offsetY: 400, buttons: 1, timeStamp: 800 });
    navStack.el.dispatchEvent({ type: "pointermove", pointerId: 5, clientX: 258, clientY: 400, buttons: 1, timeStamp: 950 });
    drainRaf();
    assert(detailPage.el.style.transform.startsWith("translateX("));
    navStack.el.dispatchEvent({ type: "pointerup", pointerId: 5, clientX: 258, clientY: 400, buttons: 0, timeStamp: 1050 });
    drainRaf();
    host.flush();
    assert.equal(navStack.children.length, 1, "committed edge swipe must pop detail page");
    assert.equal(homePage.a11yIsolated, false);
    assert.equal(homePage.el.inert, false);

    // R-05: Search Input focus restored after NavigationStack pop & Enter submit works without stale IME lock!
    assert.equal(doc.activeElement, searchInput.el, "R-05 Search Input focus must restore after NavigationStack pop");
    assert.equal(searchInput.isComposing, false);
    const submitsBefore = host.getStats().textSubmitsSent;
    searchInput.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
    assert.equal(host.getStats().textSubmitsSent, submitsBefore + 1, "R-05 restored input Enter must emit TextInputSubmit");

    const disp = host.dispose();
    assert.equal(disp.ok, true, `nav_canvas_golden_root dispose clean: ${JSON.stringify(disp)}`);
    assert.equal(disp.liveTexts, 0);
    assert.equal(disp.globalListeners, 0);
  }

  // =========================================================================
  // 3. Synthetic two-tier R-05 focus priority & downlink write after restore
  //    (Modal > Sheet > Base, all with IME-composing inputs + DestroyView cleanup)
  // =========================================================================
  {
    function encodeFrame({ hostGen = 1, frameSeq = 1, baseSeq = 0, flags = 1, records = [] }) {
      const totalBytes = 32 + records.reduce((a, r) => a + r.byteLength, 0);
      const buf = new ArrayBuffer(totalBytes); const u8 = new Uint8Array(buf); const dv = new DataView(buf);
      dv.setUint32(0, 0x55534142, true); dv.setInt32(4, 1, true); dv.setUint32(8, totalBytes, true);
      dv.setInt32(12, hostGen, true); dv.setInt32(16, frameSeq, true); dv.setInt32(20, baseSeq, true);
      dv.setInt32(24, records.length, true); dv.setInt32(28, flags, true);
      let off = 32; for (const r of records) { u8.set(r, off); off += r.byteLength; }
      return u8;
    }
    function recCreateView(viewId, kind) {
      const b = new ArrayBuffer(16); const dv = new DataView(b);
      dv.setUint16(0, 1, true); dv.setUint16(2, 0, true); dv.setInt32(4, 16, true);
      dv.setInt32(8, viewId, true); dv.setInt32(12, kind, true); return new Uint8Array(b);
    }
    function recInsertChild(parentId, childId, index) {
      const b = new ArrayBuffer(24); const dv = new DataView(b);
      dv.setUint16(0, 2, true); dv.setUint16(2, 0, true); dv.setInt32(4, 24, true);
      dv.setInt32(8, parentId, true); dv.setInt32(12, childId, true); dv.setInt32(16, index, true);
      return new Uint8Array(b);
    }
    function recSetNavOverlay(viewId, activePageId, txId, navFlags, progress = 0) {
      const b = new ArrayBuffer(32); const dv = new DataView(b);
      dv.setUint16(0, 12, true); dv.setUint16(2, 0, true); dv.setInt32(4, 32, true);
      dv.setInt32(8, viewId, true); dv.setInt32(12, activePageId, true); dv.setInt32(16, txId, true);
      dv.setInt32(20, navFlags, true); dv.setFloat64(24, progress, true);
      return new Uint8Array(b);
    }
    function recSetTextInput(viewId, basisVersion, inputFlags, text, selStart = 0, selEnd = 0) {
      const tUnits = text.length;
      const recLen = 64 + (((tUnits * 2) + 7) & ~7);
      const b = new ArrayBuffer(recLen); const dv = new DataView(b);
      dv.setUint16(0, 11, true); dv.setUint16(2, 0, true); dv.setInt32(4, recLen, true);
      dv.setInt32(8, viewId, true); dv.setInt32(12, basisVersion, true);
      dv.setInt32(16, selStart, true); dv.setInt32(20, selEnd, true);
      dv.setInt32(24, -1, true); dv.setInt32(28, -1, true);
      dv.setInt32(32, inputFlags, true); dv.setInt32(36, 0, true);
      dv.setUint32(40, 0x0f172aff, true); dv.setUint32(44, 0, true);
      dv.setFloat64(48, 14, true); dv.setInt32(56, tUnits, true); dv.setInt32(60, 0, true);
      for (let i = 0; i < tUnits; i++) dv.setUint16(64 + i * 2, text.charCodeAt(i), true);
      return new Uint8Array(b);
    }
    function recDestroyView(viewId) {
      const b = new ArrayBuffer(16); const dv = new DataView(b);
      dv.setUint16(0, 9, true); dv.setUint16(2, 0, true); dv.setInt32(4, 16, true);
      dv.setInt32(8, viewId, true); return new Uint8Array(b);
    }

    const events = [];
    const fakeBridge = {
      mount: () => 1, flush: () => 1, reconnect: () => 1, dispose: () => 1,
      enqueueEvent(_inst, u8) {
        const dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
        events.push({
          viewId: dv.getInt32(20, true),
          kind: dv.getInt32(24, true),
          markedStart: dv.byteLength >= 48 ? dv.getInt32(44, true) : -1,
          markedEnd: dv.byteLength >= 52 ? dv.getInt32(48, true) : -1,
        });
        return 1;
      },
    };
    const sDoc = createOverlayTestDoc();
    const { winObj: sWin } = createHostWin();
    const sHost = hostMod.createBasisWebHost({ container: sDoc.viewport, doc: sDoc, win: sWin, bridge: fakeBridge });
    sHost.mount(fakeBridge, { hostGen: 1 });
    // Tree: root Stack(1) -> [BaseCol(2) -> BaseInput(3), Sheet(4) -> SheetPage(5) -> SheetInput(6), Modal(7) -> ModalPage(8)]
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 1, baseSeq: 0, flags: 1,
      records: [
        recCreateView(1, 3), recCreateView(2, 1), recCreateView(3, 9),
        recCreateView(4, 12), recCreateView(5, 1), recCreateView(6, 9),
        recCreateView(7, 14), recCreateView(8, 1),
        recInsertChild(0, 1, 0),
        recInsertChild(1, 2, 0), recInsertChild(2, 3, 0),
        recInsertChild(1, 4, 1), recInsertChild(4, 5, 0), recInsertChild(5, 6, 0),
        recInsertChild(1, 7, 2), recInsertChild(7, 8, 0),
        recSetTextInput(3, 0, 8 | 4, "base"),
        recSetTextInput(6, 0, 8 | 4, "sheet"),
        recSetNavOverlay(4, 0, 0, 0, 0),
        recSetNavOverlay(7, 0, 0, 0, 0),
      ],
    })), 1);

    const baseTf = sHost.getView(3);
    const sheetTf = sHost.getView(6);
    const baseCol = sHost.getView(2);
    const sheetV = sHost.getView(4);

    // Focus baseTf in IME composition with caret at [2, 2].
    baseTf.el.focus(); baseTf.el.dispatchEvent({ type: "focus" });
    baseTf.el.selectionStart = 2; baseTf.el.selectionEnd = 2;
    baseTf.el.dispatchEvent({ type: "compositionstart" });
    baseTf.el.value = "banise"; baseTf.el.selectionStart = 4; baseTf.el.selectionEnd = 4;
    baseTf.el.dispatchEvent({ type: "compositionupdate", data: "ni" });
    assert.equal(baseTf.isComposing, true);

    // Open Sheet -> isolates BaseCol, clears baseTf IME, saves focus, emits clean marked=-1 snapshot.
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 2, baseSeq: 1, flags: 0,
      records: [recSetNavOverlay(4, 5, 0, 1 | 4, 0)],
    })), 1);
    assert.equal(sDoc.activeElement, null);
    assert.equal(baseTf.isComposing, false);
    assert.equal(baseTf.savedFocusForRestore, true);
    const cleanSnap = events.filter((e) => e.viewId === 3 && e.kind === 9).at(-1);
    assert(cleanSnap && cleanSnap.markedStart === -1 && cleanSnap.markedEnd === -1, "isolation must flush clean non-composing snapshot");

    // Focus sheetTf in IME composition, then open ModalDialog -> isolates Sheet & clears sheetTf IME!
    sheetTf.el.focus(); sheetTf.el.dispatchEvent({ type: "focus" });
    sheetTf.el.dispatchEvent({ type: "compositionstart" });
    sheetTf.el.value = "shwo"; sheetTf.el.selectionStart = 4; sheetTf.el.selectionEnd = 4;
    sheetTf.el.dispatchEvent({ type: "compositionupdate", data: "wo" });
    assert.equal(sheetTf.isComposing, true);

    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 3, baseSeq: 2, flags: 0,
      records: [recSetNavOverlay(7, 8, 0, 1, 0)],
    })), 1);
    assert.equal(sheetV.a11yIsolated, true);
    assert.equal(sDoc.activeElement, null);
    assert.equal(sheetTf.isComposing, false);
    assert.equal(sheetTf.savedFocusForRestore, true);

    // Close ModalDialog with restore_focus=true -> MUST restore focus to Sheet (higher tier), NOT Base!
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 4, baseSeq: 3, flags: 0,
      records: [recSetNavOverlay(7, 0, 0, 2, 0)],
    })), 1);
    assert.equal(sheetV.a11yIsolated, false);
    assert.equal(baseCol.a11yIsolated, true);
    assert.equal(sDoc.activeElement, sheetTf.el, "closing Modal over Sheet must restore focus to Sheet first");
    assert.equal(sheetTf.isComposing, false);
    // Downlink text write on restored sheetTf MUST succeed (not blocked by stale isComposing)!
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 5, baseSeq: 4, flags: 0,
      records: [recSetTextInput(6, sheetTf.localVersion, 1 | 8 | 4, "sheet_ok", 8, 8)],
    })), 1);
    assert.equal(sheetTf.el.value, "sheet_ok");

    // Close Sheet with restore_focus=true -> MUST restore focus to Base!
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 6, baseSeq: 5, flags: 0,
      records: [recSetNavOverlay(4, 0, 0, 2, 0)],
    })), 1);
    assert.equal(baseCol.a11yIsolated, false);
    assert.equal(sDoc.activeElement, baseTf.el, "closing Sheet must restore focus to Base");
    assert.equal(baseTf.isComposing, false);
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 7, baseSeq: 6, flags: 0,
      records: [recSetTextInput(3, baseTf.localVersion, 1 | 8 | 4, "base_ok", 7, 7)],
    })), 1);
    assert.equal(baseTf.el.value, "base_ok");
    const subBefore = events.filter((e) => e.viewId === 3 && e.kind === 14).length;
    baseTf.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
    assert.equal(events.filter((e) => e.viewId === 3 && e.kind === 14).length, subBefore + 1);

    // Re-open ModalDialog then DestroyView(ModalDialog) -> BaseCol must immediately unisolate!
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 8, baseSeq: 7, flags: 0,
      records: [recSetNavOverlay(7, 8, 0, 1, 0)],
    })), 1);
    assert.equal(baseCol.a11yIsolated, true);
    assert.equal(sHost.submit(encodeFrame({
      hostGen: 1, frameSeq: 9, baseSeq: 8, flags: 0,
      records: [recDestroyView(7)],
    })), 1);
    assert.equal(baseCol.a11yIsolated, false, "DestroyView of open ModalDialog must release sibling isolation");

    const sDisp = sHost.dispose();
    assert.equal(sDisp.ok, true);
    assert.equal(sDisp.globalListeners, 0);
    assert.equal(sDoc._docListenerCount(), 0);
    assert.equal(sWin._listenerCount(), 0);
  }

  console.log("    [PASS] R9/R-05 NavigationStack, BottomSheet, ModalDialog, two-tier isolation, Escape, drag gestures & IME focus restore verified.");
})();
JS
m03_passed=$((m03_passed + 1))

echo "==> [web_ui M-03 2/2] Verifying structural 14-ViewKind population audit & comprehensive chmod a-w external multi-package app..."
ro_full_root="$ext_root/ro_full_workspace"
full_theme="$ro_full_root/full_theme"
full_app="$ro_full_root/full_app"
mkdir -p "$full_theme/src" "$full_app/src/models" "$full_app/src/pages"

cat > "$full_theme/moon.mod" <<'EOF'
name = "acme/web_full_theme"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
}
EOF

cat > "$full_theme/src/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
}
EOF

cat > "$full_theme/src/theme.mbt" <<'EOF'
///|
pub fn surface_bg() -> @ui.Color {
  @ui.Color::rgb(248, 250, 252)
}

///|
pub fn accent_blue() -> @ui.Color {
  @ui.Color::rgb(37, 99, 235)
}
EOF

cat > "$full_app/moon.mod" <<'EOF'
name = "acme/web_full_app"
version = "0.1.0"
source = "src"

import {
  "acme/web_full_theme@0.1.0",
  "fluxionlab/basis@0.1.0",
  "fluxionlab/delta@0.1.0",
  "fluxionlab/layout@0.1.0",
  "fluxionlab/locus@0.1.0",
}
EOF

cat > "$full_app/moon.work" <<'EOF'
members = [
  ".",
  "../full_theme",
]
EOF

cat > "$full_app/src/models/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/delta/core",
}
EOF

cat > "$full_app/src/models/state.mbt" <<'EOF'
///|
pub struct FullAppState {
  note : @core.Atom[String]
  submits : @core.Atom[Int32]
  modal_dismisses : @core.Atom[Int32]
  sheet_dismisses : @core.Atom[Int32]
}

///|
pub fn FullAppState::new(ctx : @ui.ViewCtx) -> FullAppState {
  {
    note: ctx.atom(""),
    submits: ctx.atom(0),
    modal_dismisses: ctx.atom(0),
    sheet_dismisses: ctx.atom(0),
  }
}
EOF

cat > "$full_app/src/pages/moon.pkg" <<'EOF'
import {
  "acme/web_full_app/models",
  "acme/web_full_theme" @theme,
  "fluxionlab/basis/ui",
  "fluxionlab/basis/ui_wire",
  "fluxionlab/layout",
  "fluxionlab/locus",
}
EOF

cat > "$full_app/src/pages/app.mbt" <<'EOF'
///|
pub fn full_suite_root(ctx : @ui.ViewCtx) -> Unit {
  let state = @models.FullAppState::new(ctx)
  let nav = @ui.NavController::new()
  let sheet = @ui.BottomSheetController::new()
  let modal = @ui.ModalDialogController::new()
  let canvas_ctrl = @ui.CanvasController::new()
  let cap_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let img_w = ctx.atom(0)

  @ui.stack(ctx)
  ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
  ..a11y(role=@ui_wire.A11yRole::Group, label="Full Root Stack")
  ..children(root_stack => {
    @ui.navigation_stack(
      root_stack,
      controller=nav,
      root_key="home",
      root=home_ctx => {
        @ui.column(home_ctx)
        ..style(
          @layout.flex_column()
          .with_size(@layout.percent(1.0), @layout.percent(1.0))
          .with_padding(@layout.edges_uniform(12.0))
          .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
        )
        ..background(@theme.surface_bg())
        ..a11y(role=@ui_wire.A11yRole::Group, label="Full Home Page")
        ..children(col => {
          @ui.row(col)
          ..style(
            @layout.flex_row()
            .with_align_items(@layout.AlignItems::Center)
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..a11y(role=@ui_wire.A11yRole::Group, label="Full Header Row")
          ..children(row => {
            @ui.image(row, "asset://icons/badge.png")
            ..style(@layout.flex_column().with_size(@layout.px(24.0), @layout.px(24.0)))
            ..a11y(role=@ui_wire.A11yRole::Image, label="Full Badge Image")
            ..on_loaded((w, _h) => img_w.set(w.to_int()))
            .mount()

            @ui.text(row, () => {
              "双语预览 FullSuite W:\{img_w.get()} SUB:\{state.submits.get()} SD:\{state.sheet_dismisses.get()} MD:\{state.modal_dismisses.get()} N:\{state.note.get()}"
            })
            ..font_size(14.0)
            ..font_weight(@ui.FontWeight::Bold)
            ..text_align(@ui.TextAlign::Start)
            ..max_lines(2)
            ..ellipsis(true)
            ..a11y(role=@ui_wire.A11yRole::Header, label="Full Status Text")
            .mount()
          })
          .mount()

          @ui.box(col)
          ..style(@layout.flex_column().with_padding(@layout.edges_uniform(8.0)))
          ..border(@theme.accent_blue(), 1.0)
          ..corner_radius(8.0)
          ..a11y(role=@ui_wire.A11yRole::Group, label="Full Form Box")
          ..children(box_ctx => {
            @ui.text_field(box_ctx)
            ..value("")
            ..placeholder("单行搜索")
            ..return_key_type(@ui_wire.ReturnKeyType::Done)
            ..a11y(role=@ui_wire.A11yRole::TextField, label="Full Single Input")
            ..on_change(v => state.note.set(v))
            ..on_submit(() => state.submits.update(n => n + 1))
            .mount()

            @ui.multiline_text_field(box_ctx)
            ..value("第一行\n第二行")
            ..placeholder("多行备注")
            ..style(@layout.flex_column().with_height(@layout.px(56.0)))
            ..a11y(role=@ui_wire.A11yRole::TextField, label="Full Multi Input")
            .mount()
          })
          .mount()

          @ui.scroll_view(col)
          ..style(@layout.flex_column().with_flex_grow(1.0).with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
          ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="Full ScrollView")
          ..children(sc => {
            @ui.canvas_view(sc)
            ..style(@layout.BoxStyle::default().with_size(@layout.px(240.0), @layout.px(48.0)).with_flex_shrink(0.0))
            ..a11y(role=@ui_wire.A11yRole::Canvas, label="Full Canvas Placeholder")
            ..controller(canvas_ctrl)
            ..setup((scene, _router, _scope) => {
              let cap = scene.create_node(
                visual=@locus.NodeVisual::from_text_run(@locus.TextRunVisual::new(@locus.Color::black())),
                rect=@locus.Rect::new(4.0, 4.0, 200.0, 20.0),
              )
              let _ = scene.append_child(scene.root(), cap)
              cap_node.val = cap
              let _ = canvas_ctrl
            })
            ..on_prepare(pctx => {
              if pctx.scene().contains(cap_node.val) {
                let _ = pctx.measure_and_attach_text(
                  cap_node.val,
                  "Canvas Pool Text",
                  style=@layout.TextStyle::default().with_font_size(12.0),
                  max_width=200.0,
                )
              }
            })
            .mount()

            @ui.static_button(sc, "Push Detail")
            ..background(@theme.accent_blue())
            ..a11y(role=@ui_wire.A11yRole::Button, label="Full Push Detail")
            ..on_press(() => {
              let _ = nav.push("detail", dctx => {
                @ui.column(dctx)
                ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)).with_padding(@layout.edges_uniform(16.0)))
                ..a11y(label="Full Detail Page")
                ..children(dc => {
                  @ui.static_text(dc, "Detail View")
                  ..a11y(label="Full Detail Title")
                  .mount()
                })
                .mount()
              })
            })
            .mount()

            @ui.static_button(sc, "Open Sheet")
            ..a11y(role=@ui_wire.A11yRole::Button, label="Full Open Sheet")
            ..on_press(() => {
              let _ = sheet.open(key="ext_sheet", sctx => {
                @ui.column(sctx)
                ..style(@layout.flex_column().with_padding(@layout.edges_uniform(12.0)))
                ..a11y(label="Full Sheet Body")
                ..children(sb => {
                  @ui.static_button(sb, "Open Modal From Sheet")
                  ..a11y(label="Full Sheet Open Modal")
                  ..on_press(() => {
                    let _ = modal.present(
                      key="ext_modal",
                      dismissible=true,
                      backdrop_label="Full Modal Backdrop",
                      mctx => {
                        @ui.column(mctx)
                        ..style(@layout.flex_column().with_padding(@layout.edges_uniform(12.0)))
                        ..a11y(role=@ui_wire.A11yRole::Dialog, label="Full Modal Card")
                        ..children(mc => {
                          @ui.static_text(mc, "External Modal")
                          ..a11y(label="Full Modal Title")
                          .mount()
                        })
                        .mount()
                      },
                    )
                  })
                  .mount()
                })
                .mount()
              })
            })
            .mount()
          })
          .mount()
        })
        .mount()
      },
    )
    ..a11y(label="Full NavStack")
    .mount()

    @ui.bottom_sheet(root_stack, controller=sheet)
    ..a11y(label="Full BottomSheet")
    ..on_dismiss(() => state.sheet_dismisses.update(n => n + 1))
    .mount()

    @ui.modal_dialog(root_stack, controller=modal)
    ..a11y(role=@ui_wire.A11yRole::Dialog, label="Full ModalDialog")
    ..on_dismiss(() => state.modal_dismisses.update(n => n + 1))
    .mount()
  })
  .mount()
}
EOF

chmod -R a-w "$ro_full_root"

# Snapshot read-only full external workspace BEFORE build.
node - "$ro_full_root" "$ext_root/ro_full_before.json" <<'JS'
const fs = require("node:fs");
const path = require("node:path");
function walk(dir, base, out) {
  for (const name of fs.readdirSync(dir).sort()) {
    const full = path.join(dir, name);
    const st = fs.lstatSync(full);
    out.push({ rel: path.relative(base, full), mode: st.mode, size: st.size, mtimeMs: Math.round(st.mtimeMs) });
    if (st.isDirectory()) walk(full, base, out);
  }
}
const entries = [];
walk(process.argv[2], process.argv[2], entries);
fs.writeFileSync(process.argv[3], JSON.stringify(entries, null, 2));
JS

out_full_ext="$ext_root/out_full_ext"
(
  cd "$ro_full_root"
  bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
    --external-mod "full_app" \
    --entry-pkg pages \
    --entry-fn full_suite_root \
    --build-only \
    --out "$out_full_ext"
)

# Verify ZERO writes to the read-only full external workspace.
node - "$ro_full_root" "$ext_root/ro_full_before.json" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
function walk(dir, base, out) {
  for (const name of fs.readdirSync(dir).sort()) {
    const full = path.join(dir, name);
    const st = fs.lstatSync(full);
    out.push({ rel: path.relative(base, full), mode: st.mode, size: st.size, mtimeMs: Math.round(st.mtimeMs) });
    if (st.isDirectory()) walk(full, base, out);
  }
}
const after = [];
walk(process.argv[2], process.argv[2], after);
const before = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
assert.deepEqual(after, before, "chmod -R a-w full external workspace must receive ZERO writes");
JS

# Serve full external app assets via preview-web-ui.sh --port 0 and verify ALL 14 ViewKinds structurally!
full_srv_log="$ext_root/full_srv.log"
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$full_app" \
  --entry-pkg pages \
  --entry-fn full_suite_root \
  --assets-dir "$ext_assets" \
  --port 0 > "$full_srv_log" 2>&1 &
full_srv_pid=$!
bg_pids+=("$full_srv_pid")

full_srv_url=""
for _ in $(seq 1 160); do
  if [[ -f "$full_srv_log" ]]; then
    full_srv_url="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+' "$full_srv_log" | head -n 1 || true)"
    if [[ -n "$full_srv_url" ]]; then break; fi
  fi
  sleep 0.05
done
if [[ -z "$full_srv_url" ]]; then
  echo "error: full external serve-web failed to start" >&2
  cat "$full_srv_log" >&2
  exit 1
fi

node - "$BASIS_ROOT/src/ui_wire/pkg.generated.mbti" "$BASIS_ROOT/platforms/web_ui" \
  "$out_full_ext/bundle.js" "$full_srv_url" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const vm = require("node:vm");
const { pathToFileURL } = require("node:url");

const [mbtiPath, webUiDir, fullBundlePath, srvUrl] = process.argv.slice(2);

// Structural population derivation from src/ui_wire/pkg.generated.mbti (NO hardcoded list!).
const mbtiSrc = fs.readFileSync(mbtiPath, "utf8");
const m = mbtiSrc.match(/pub\(all\)\s+enum\s+ViewKind\s*\{([\s\S]*?)\}/);
assert(m, "Could not parse pub(all) enum ViewKind from src/ui_wire/pkg.generated.mbti");
const authoritativeViewKinds = m[1]
  .split(/\r?\n/)
  .map((l) => l.trim())
  .filter((l) => l && !l.startsWith("//"))
  .map((l) => l.replace(/\(.*$/, "").trim());
assert(authoritativeViewKinds.length > 0, "empty ViewKind population");

function httpGetBuffer(urlStr) {
  return new Promise((resolve, reject) => {
    http.get(urlStr, (res) => {
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => resolve({ status: res.statusCode, body: Buffer.concat(chunks) }));
    }).on("error", reject);
  });
}

function parsePngDims(buf) {
  if (buf.length < 24 || buf[0] !== 0x89 || buf[1] !== 0x50 || buf[2] !== 0x4e || buf[3] !== 0x47) return null;
  return { width: buf.readUInt32BE(16), height: buf.readUInt32BE(20) };
}

function createFullDoc(baseUrl) {
  let activeElement = null;
  const docListeners = new Map();
  const pendingLoads = [];
  function addL(map, t, fn, capture = false) {
    const k = capture ? `${t}:capture` : t;
    if (!map.has(k)) map.set(k, []);
    map.get(k).push(fn);
  }
  function remL(map, t, fn, capture = false) {
    const k = capture ? `${t}:capture` : t;
    const arr = map.get(k);
    if (!arr) return;
    const i = arr.indexOf(fn);
    if (i >= 0) arr.splice(i, 1);
  }
  function createEl(tagName) {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    let _src = "";
    const el = {
      tagName: String(tagName).toUpperCase(),
      parentNode: null,
      children: [],
      childNodes: [],
      style,
      classList: { add() {}, remove() {}, contains() { return false; } },
      hidden: false,
      inert: false,
      value: "",
      selectionStart: 0,
      selectionEnd: 0,
      scrollLeft: 0,
      scrollTop: 0,
      naturalWidth: 0,
      naturalHeight: 0,
      onload: null,
      onerror: null,
      _textContent: "",
      setSelectionRange(s, e) { el.selectionStart = s; el.selectionEnd = e; },
      setAttribute(k, v) { attrs.set(String(k), String(v)); },
      getAttribute(k) { return attrs.has(String(k)) ? attrs.get(String(k)) : null; },
      removeAttribute(k) { attrs.delete(String(k)); },
      hasAttribute(k) { return attrs.has(String(k)); },
      focus() { if (!el.inert) activeElement = el; },
      blur() { if (activeElement === el) { activeElement = null; el.dispatchEvent({ type: "blur" }); } },
      contains(node) { let c = node; while (c) { if (c === el) return true; c = c.parentNode; } return false; },
      appendChild(c) {
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        el.children.push(c); el.childNodes = el.children; c.parentNode = el; return c;
      },
      insertBefore(c, r) {
        if (!r) return el.appendChild(c);
        if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); }
        const ri = el.children.indexOf(r);
        if (ri < 0) el.children.push(c); else el.children.splice(ri, 0, c);
        el.childNodes = el.children; c.parentNode = el; return c;
      },
      removeChild(c) {
        const i = el.children.indexOf(c);
        if (i >= 0) { el.children.splice(i, 1); el.childNodes = el.children; c.parentNode = null; }
        return c;
      },
      addEventListener(t, fn, capture = false) { addL(listeners, t, fn, capture); },
      removeEventListener(t, fn, capture = false) { remL(listeners, t, fn, capture); },
      dispatchEvent(ev) {
        const event = {
          target: el, currentTarget: el, propagationStopped: false,
          stopPropagation() { this.propagationStopped = true; }, preventDefault() {}, ...ev,
        };
        const path = [];
        let node = el;
        while (node) { path.push(node); node = node.parentNode; }
        for (const fn of (docListeners.get(`${event.type}:capture`) || []).slice()) fn(event);
        if (event.propagationStopped) return true;
        for (let i = path.length - 1; i >= 0; i--) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(`${event.type}:capture`) || []).slice()) fn(event);
          if (event.propagationStopped) return true;
        }
        for (let i = 0; i < path.length; i++) {
          event.currentTarget = path[i];
          for (const fn of (path[i]._listeners?.get(event.type) || []).slice()) fn(event);
          if (event.propagationStopped) return true;
        }
        for (const fn of (docListeners.get(event.type) || []).slice()) fn(event);
        return true;
      },
      _listeners: listeners,
    };
    if (String(tagName).toLowerCase() === "img") {
      Object.defineProperty(el, "src", {
        get() { return _src; },
        set(val) {
          _src = String(val ?? "");
          attrs.set("src", _src);
          const url = _src.startsWith("/") ? `${baseUrl}${_src}` : _src;
          const p = httpGetBuffer(url).then((res) => {
            const dims = res.status === 200 ? parsePngDims(res.body) : null;
            if (dims) {
              el.naturalWidth = dims.width;
              el.naturalHeight = dims.height;
              if (typeof el.onload === "function") el.onload();
            } else if (typeof el.onerror === "function") {
              el.onerror();
            }
          }).catch(() => {
            if (typeof el.onerror === "function") el.onerror();
          });
          pendingLoads.push(p);
        },
      });
    }
    Object.defineProperty(el, "textContent", {
      get() { return el._textContent; },
      set(v) {
        el._textContent = String(v ?? "");
        if (el._textContent === "") { for (const c of el.children) c.parentNode = null; el.children = []; el.childNodes = el.children; }
      },
    });
    return el;
  }
  const doc = {
    createElement: createEl,
    viewport: createEl("div"),
    get activeElement() { return activeElement; },
    set activeElement(v) { activeElement = v; },
    addEventListener(t, fn, capture = false) { addL(docListeners, t, fn, capture); },
    removeEventListener(t, fn, capture = false) { remL(docListeners, t, fn, capture); },
    dispatchEvent(ev) {
      const event = { target: doc, currentTarget: doc, propagationStopped: false, stopPropagation() { this.propagationStopped = true; }, preventDefault() {}, ...ev };
      for (const fn of (docListeners.get(`${event.type}:capture`) || []).slice()) fn(event);
      if (event.propagationStopped) return true;
      for (const fn of (docListeners.get(event.type) || []).slice()) fn(event);
      return true;
    },
    async waitLoads() {
      while (pendingLoads.length > 0) {
        const batch = pendingLoads.splice(0, pendingLoads.length);
        await Promise.all(batch);
      }
    },
  };
  return doc;
}

(async () => {
  const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);
  const wire = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);

  const doc = createFullDoc(srvUrl);
  const rafQueue = new Map();
  let nextRaf = 1;
  const winObj = {
    requestAnimationFrame(cb) { const id = nextRaf++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQueue.delete(id); },
    setTimeout,
    clearTimeout,
  };
  const drainRaf = () => {
    for (let r = 0; r < 4 && rafQueue.size > 0; r++) {
      const b = Array.from(rafQueue.values());
      rafQueue.clear();
      for (const cb of b) cb();
    }
  };
  const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: winObj });
  const sandbox = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    __BASIS_WEB_HOST__: host.adapter,
    requestAnimationFrame: winObj.requestAnimationFrame,
    cancelAnimationFrame: winObj.cancelAnimationFrame,
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(fs.readFileSync(fullBundlePath, "utf8"), sandbox, { filename: fullBundlePath });
  const bridge = sandbox.__BASIS_UI_BRIDGE__;

  assert(host.mount(bridge, { hostGen: 1, width: 390, height: 844, scale: 2 }) > 0);
  await doc.waitLoads();
  drainRaf();

  // Collect observed ViewKinds from DOM & verify 100% coverage of all 14 structurally derived ViewKinds!
  const observedKinds = new Set();
  const unknownKinds = [];
  const authSet = new Set(authoritativeViewKinds);
  for (const v of host.getViews()) {
    const name = v.el.getAttribute("data-view-kind");
    if (!authSet.has(name)) {
      unknownKinds.push(name);
    } else {
      observedKinds.add(name);
    }
  }
  assert.equal(unknownKinds.length, 0, `unknown ViewKinds encountered: ${JSON.stringify(unknownKinds)}`);
  const missingKinds = authoritativeViewKinds.filter((k) => !observedKinds.has(k));
  assert.deepEqual(missingKinds, [], `missing ViewKinds from full external app: ${JSON.stringify(missingKinds)}`);
  assert.equal(observedKinds.size, authoritativeViewKinds.length);
  assert.equal(authoritativeViewKinds.length, 14, "expected 14 ViewKind variants");

  // Verify live HTTP asset://icons/badge.png loaded 24x24 & updated reactive status!
  const statusView = host.findByLabel("Full Status Text");
  const fullStatusStr = () => {
    assert(statusView.el.textContent.length > 0);
    return statusView.text;
  };
  assert(fullStatusStr().includes("W:24"), `expected live HTTP badge W:24, got '${fullStatusStr()}'`);
  const canvasV = host.findByLabel("Full Canvas Placeholder");
  assert(canvasV && canvasV.canvasHeldTextIds.length === 1, "CanvasView placeholder must hold active_text_ids");

  // Verify IME isolation -> Sheet -> Modal -> Escape -> Sheet backdrop -> restored focus + Enter submit!
  const singleTf = host.findByLabel("Full Single Input");
  singleTf.el.focus();
  singleTf.el.dispatchEvent({ type: "focus" });
  singleTf.el.dispatchEvent({ type: "compositionstart" });
  singleTf.el.value = "测试";
  singleTf.el.selectionStart = 2; singleTf.el.selectionEnd = 2;
  singleTf.el.dispatchEvent({ type: "compositionupdate", data: "测试" });

  host.findByLabel("Full Open Sheet").el.dispatchEvent({ type: "mousedown" });
  host.findByLabel("Full Open Sheet").el.dispatchEvent({ type: "click" });
  drainRaf();
  assert.equal(doc.activeElement, null);
  assert.equal(singleTf.isComposing, false);

  host.findByLabel("Full Sheet Open Modal").el.dispatchEvent({ type: "click" });
  drainRaf();
  assert.equal(host.findByLabel("Full BottomSheet").a11yIsolated, true);
  assert.equal(host.findByLabel("Full ModalDialog").el.getAttribute("data-modal-open"), "true");

  // Escape closes ModalDialog
  doc.dispatchEvent({ type: "keydown", key: "Escape" });
  drainRaf();
  host.flush();
  assert.equal(host.findByLabel("Full ModalDialog").el.getAttribute("data-modal-open"), "false");
  assert.equal(host.findByLabel("Full BottomSheet").a11yIsolated, false);

  // Backdrop click closes BottomSheet & restores focus to Full Single Input
  const extSheet = host.findByLabel("Full BottomSheet");
  extSheet.el.dispatchEvent({ type: "click" });
  drainRaf();
  host.flush();
  assert.equal(doc.activeElement, singleTf.el, "External app must restore focus after sheet close");
  assert.equal(singleTf.isComposing, false);
  singleTf.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
  drainRaf();
  assert(fullStatusStr().includes("SUB:1 SD:1 MD:1"), `expected SUB:1 SD:1 MD:1, got '${fullStatusStr()}'`);

  // Push NavigationStack detail page -> reconnect preserves active page -> dispose strictly clean!
  host.findByLabel("Full Push Detail").el.dispatchEvent({ type: "click" });
  drainRaf();
  assert.equal(host.findByLabel("Full NavStack").children.length, 2);
  assert.equal(host.reconnect({ hostGen: 2, width: 414, height: 896, scale: 2, darkMode: true, fontScale: 1.15 }), 1);
  assert.equal(host.findByLabel("Full NavStack").children.length, 2, "reconnect must preserve pushed NavigationStack page");

  const disp = host.dispose();
  assert.equal(disp.ok, true, `full external app dispose clean: ${JSON.stringify(disp)}`);
  assert.equal(disp.liveTexts, 0);
  assert.equal(disp.liveViews, 0);
  assert.equal(disp.liveImages, 0);
  assert.equal(disp.activeObjectUrls, 0);
  assert.equal(disp.pendingTimers, 0);
  assert.equal(disp.globalListeners, 0);

  console.log(`    [PASS] Structural 14/14 ViewKind population audit (unknown=0) & read-only external full-feature app verified.`);
})();
JS

kill -TERM "$full_srv_pid" 2>/dev/null || true
wait "$full_srv_pid" 2>/dev/null || true
m03_passed=$((m03_passed + 1))

m01_remaining=$((7 - m01_passed))
m02_remaining=$((4 - m02_passed))
m03_web_remaining=$((2 - m03_passed))
echo "==> [web_ui] Summary: passed=$((m01_passed + m02_passed + m03_passed)) failed=$((m01_failed + m02_failed + m03_failed)) unknown=$((m01_unknown + m02_unknown + m03_unknown)) m01_checks_passed=${m01_passed}/7 m01_checks_remaining=${m01_remaining} m02_capabilities_passed=${m02_passed}/4 m02_capabilities_remaining=${m02_remaining} m03_gates_passed=${m03_passed}/2 m03_web_gates_remaining=${m03_web_remaining}"
if [[ "$m01_failed" -ne 0 || "$m01_unknown" -ne 0 || "$m02_failed" -ne 0 || "$m02_unknown" -ne 0 || "$m03_failed" -ne 0 || "$m03_unknown" -ne 0 ]]; then
  exit 1
fi
