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
        assert.equal(v.el.getAttribute("data-canvas-backing"), "true");
        assert.equal(v.el.getAttribute("data-canvas-placeholder"), null);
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
  assert(sawCanvasPlaceholder, "expected at least one built-in root to materialize CanvasView backing");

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

# ==============================================================================
# [Q-02 M-01] IIFE HMR hot-swap, classified SSE, deterministic replay & fallback
# ==============================================================================
m01_replay_passed=0
m01_replay_failed=0
m01_replay_unknown=0

echo "==> [web_ui Q-02 M-01 1/5] Verifying IIFE bundle isolation & classified SSE reload..."
m01_cls_dir="$ext_root/m01_classified_sse"
mkdir -p "$m01_cls_dir/assets/icons" "$m01_cls_dir/web_ui"
cp "$BASIS_ROOT/platforms/web_ui/"* "$m01_cls_dir/web_ui/"
cp "$ext_assets/icons/badge.png" "$m01_cls_dir/assets/icons/badge.png"
m01_cls_log="$ext_root/m01_cls_serve.log"
bash "$BASIS_ROOT/scripts/basis-tool.sh" serve-web \
  --basis-root "$BASIS_ROOT" \
  --external-mod "$ext_proj" \
  --entry-pkg acme/web_field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir "$m01_cls_dir/assets" \
  --web-ui-dir "$m01_cls_dir/web_ui" \
  --port 0 \
  --watch >"$m01_cls_log" 2>&1 &
m01_cls_pid=$!
bg_pids+=("$m01_cls_pid")
m01_cls_port=""
for _ in $(seq 1 120); do
  if ! kill -0 "$m01_cls_pid" 2>/dev/null; then
    echo "error: m01 classified SSE server exited early" >&2
    cat "$m01_cls_log" >&2
    exit 1
  fi
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m01_cls_log" >/dev/null 2>&1; then
    m01_cls_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m01_cls_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.05
done
[[ -n "$m01_cls_port" && "$m01_cls_port" -gt 0 ]] || { echo "error: m01 classified SSE server failed to bind" >&2; cat "$m01_cls_log" >&2; exit 1; }

node --input-type=module - "$BASIS_ROOT/platforms/web_ui" "$out_builtin/bundle.js" "$out_ext/bundle.js" "$m01_cls_port" "$m01_cls_dir" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [webUiDir, builtinBundlePath, extBundlePath, portStr, clsDir] = process.argv.slice(2);
const port = Number(portStr);
const { createBasisWebHost } = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);
const { parseReloadPayload, connectLiveReload } = await import(pathToFileURL(path.join(webUiDir, "main.js")).href);

function makeMiniEl(tag = "div") {
  const attrs = new Map();
  const listeners = new Map();
  const el = {
    tagName: tag.toUpperCase(),
    style: {},
    children: [],
    parentNode: null,
    classList: { add() {}, remove() {}, contains: () => false },
    setAttribute(k, v) { attrs.set(k, String(v)); },
    getAttribute(k) { return attrs.get(k) ?? null; },
    removeAttribute(k) { attrs.delete(k); },
    appendChild(c) { c.parentNode = el; el.children.push(c); return c; },
    removeChild(c) { const i = el.children.indexOf(c); if (i >= 0) el.children.splice(i, 1); c.parentNode = null; },
    insertBefore(c, ref) { const i = el.children.indexOf(ref); c.parentNode = el; if (i >= 0) el.children.splice(i, 0, c); else el.children.push(c); },
    addEventListener(t, fn) { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
    removeEventListener(t, fn) { const arr = listeners.get(t); if (!arr) return; const i = arr.indexOf(fn); if (i >= 0) arr.splice(i, 1); },
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 390, height: 844 }),
    textContent: "",
    value: "",
    focus() {},
    blur() {},
  };
  return el;
}

function makeMiniDoc() {
  const viewport = makeMiniEl("div");
  viewport.clientWidth = 390;
  viewport.clientHeight = 844;
  return {
    activeElement: null,
    viewport,
    createElement: (tag) => makeMiniEl(tag),
    getElementById: (id) => (id === "basis-viewport" ? viewport : null),
  };
}

// 1a. Both built-in and external bundles must be IIFE-wrapped.
const builtinCode = fs.readFileSync(builtinBundlePath, "utf8");
const extCode = fs.readFileSync(extBundlePath, "utf8");
assert(builtinCode.startsWith("(() => {\n") && builtinCode.endsWith("\n})();\n"), "builtin bundle must be IIFE-wrapped");
assert(extCode.startsWith("(() => {\n") && extCode.endsWith("\n})();\n"), "external bundle must be IIFE-wrapped");

// 1b. Negative control: stripping IIFE wrapper and evaluating twice in the same realm MUST throw SyntaxError!
const rawUnwrapped = builtinCode.slice("(() => {\n".length, -"\n})();\n".length);
{
  const negCtx = vm.createContext({
    console, TextEncoder, TextDecoder, Uint8Array, Uint16Array, Int32Array, Uint32Array,
    ArrayBuffer, DataView, Math, Map, Set, Object, Array, Number, String, Boolean, Error, TypeError, RangeError,
    setTimeout, clearTimeout,
  });
  negCtx.globalThis = negCtx;
  vm.runInContext(rawUnwrapped, negCtx, { filename: "unwrapped.js" });
  let sawSyntaxErr = false;
  try {
    vm.runInContext(rawUnwrapped, negCtx, { filename: "unwrapped_2nd.js" });
  } catch (err) {
    sawSyntaxErr = Boolean(err && err.name === "SyntaxError" && String(err.message).includes("already been declared"));
  }
  assert.equal(sawSyntaxErr, true, "unwrapped MoonBit JS bundle 2nd eval in same realm MUST throw SyntaxError");
}

// 1c. Positive control: IIFE-wrapped bundle evaluated 3x consecutively in the SAME realm with clean dispose().
{
  const doc = makeMiniDoc();
  const sandbox = {
    console, TextEncoder, TextDecoder, Uint8Array, Uint16Array, Int32Array, Uint32Array,
    ArrayBuffer, DataView, Math, Map, Set, Object, Array, Number, String, Boolean, Error, TypeError, RangeError,
    setTimeout, clearTimeout,
    document: doc,
    requestAnimationFrame: () => 1,
    cancelAnimationFrame: () => {},
  };
  sandbox.globalThis = sandbox;
  const ctx = vm.createContext(sandbox);
  for (let round = 1; round <= 3; round++) {
    delete sandbox.__BASIS_UI_BRIDGE__;
    vm.runInContext(builtinCode, ctx, { filename: `bundle_gen_${round}.js` });
    assert(sandbox.__BASIS_UI_BRIDGE__, `round ${round} must install __BASIS_UI_BRIDGE__`);
    const host = createBasisWebHost({ container: doc.viewport, doc, win: sandbox });
    assert(host.mount(sandbox.__BASIS_UI_BRIDGE__, { hostGen: round, width: 390, height: 844, scale: 2 }) > 0);
    assert(host.getStats().viewCount > 0);
    const disp = host.dispose();
    assert.equal(disp.ok, true, `round ${round} dispose must be strictly clean: ${JSON.stringify(disp)}`);
    assert.equal(disp.clean, 1);
    assert.equal(disp.liveTexts, 0);
    assert.equal(disp.pendingTimers, 0);
    assert.equal(disp.globalListeners, 0);
    assert.equal(disp.retireViolations, 0);
  }
}

// 1d. parseReloadPayload & connectLiveReload dispatch matrix (including Q-01 empty payload compat).
assert.deepEqual(parseReloadPayload({}), { kind: "shell", gen: 0 });
assert.deepEqual(parseReloadPayload({ data: '{"gen":4}' }), { kind: "bundle", gen: 4 });
assert.deepEqual(parseReloadPayload({ data: '{"gen":5,"kind":"bundle"}' }), { kind: "bundle", gen: 5 });
assert.deepEqual(parseReloadPayload({ data: '{"gen":6,"kind":"assets"}' }), { kind: "assets", gen: 6 });
assert.deepEqual(parseReloadPayload({ data: '{"gen":7,"kind":"shell"}' }), { kind: "shell", gen: 7 });
assert.deepEqual(parseReloadPayload({ data: "not-json" }), { kind: "shell", gen: 0 });

{
  const listeners = new Map();
  let bundleCalls = 0, assetCalls = 0, fullCalls = 0;
  const fakeWin = {
    document: makeMiniDoc(),
    location: { reload: () => { fullCalls += 1; } },
    EventSource: class { addEventListener(k, fn) { listeners.set(k, fn); } },
  };
  connectLiveReload(fakeWin, {
    onBundleReload: () => { bundleCalls += 1; },
    onAssetsReload: () => { assetCalls += 1; },
  });
  listeners.get("reload")({ data: '{"gen":2,"kind":"bundle"}' });
  listeners.get("reload")({ data: '{"gen":3,"kind":"assets"}' });
  listeners.get("reload")({ data: '{"gen":4,"kind":"shell"}' });
  listeners.get("reload")({});
  assert.equal(bundleCalls, 1);
  assert.equal(assetCalls, 1);
  assert.equal(fullCalls, 2);
}

// 1e. Live --watch classified SSE payloads: assets -> kind:"assets", web_ui -> kind:"shell".
function openSse() {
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
        const dataLines = [];
        for (const l of block.split("\n")) {
          if (l.startsWith("event:")) event = l.slice(6).trim();
          else if (l.startsWith("data:")) dataLines.push(l.slice(5).trim());
        }
        const item = { event, data: JSON.parse(dataLines.join("\n")) };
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
        const t = setTimeout(() => reject(new Error(`Timeout waiting for ${label}`)), 10000);
        waiters.push({ pred, resolve, t });
      });
    },
    close: () => req.destroy(),
  };
}

const sse = openSse();
try {
  await sse.next((e) => e.event === "connected", "connected");
  // Touch assets directory -> must emit reload with kind="assets".
  fs.writeFileSync(path.join(clsDir, "assets", "icons", "new_badge.txt"), "asset-v2");
  const assetEv = await sse.next((e) => e.event === "reload", "assets reload");
  assert.equal(assetEv.data.kind, "assets", `expected kind=assets, got ${JSON.stringify(assetEv.data)}`);

  // Touch web_ui directory -> must emit reload with kind="shell".
  const cssPath = path.join(clsDir, "web_ui", "styles.css");
  fs.writeFileSync(cssPath, fs.readFileSync(cssPath, "utf8") + "\n/* shell bump */\n");
  const shellEv = await sse.next((e) => e.event === "reload", "shell reload");
  assert.equal(shellEv.data.kind, "shell", `expected kind=shell, got ${JSON.stringify(shellEv.data)}`);
} finally {
  sse.close();
}

// 1f. Verify host.refreshAssets appends cache-busting ?v=<gen> without clearing image source attr.
{
  const doc = makeMiniDoc();
  const seenSrcs = [];
  const origCreate = doc.createElement;
  doc.createElement = (tag) => {
    const el = origCreate(tag);
    if (tag === "img") {
      let cur = "";
      Object.defineProperty(el, "src", {
        get: () => cur,
        set: (v) => { cur = v; seenSrcs.push(v); },
      });
    }
    return el;
  };
  const wireMod = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
  function encodeSyntheticFrame(records) {
    let total = 32;
    for (const r of records) total += r.recLen;
    const buf = new ArrayBuffer(total);
    const u8 = new Uint8Array(buf);
    const dv = new DataView(buf);
    dv.setUint32(0, wireMod.DOWNLINK_MAGIC, true);
    dv.setInt32(4, 1, true);
    dv.setUint32(8, total, true);
    dv.setInt32(12, 1, true); // hostGen
    dv.setInt32(16, 1, true); // frameSeq
    dv.setInt32(20, 0, true); // baseSeq
    dv.setInt32(24, records.length, true); // opCount
    dv.setInt32(28, wireMod.FLAG_FULL_SYNC, true); // flags
    let off = 32;
    for (const r of records) {
      dv.setUint16(off, r.op, true);
      dv.setUint16(off + 2, 0, true);
      dv.setInt32(off + 4, r.recLen, true);
      r.write(dv, off);
      off += r.recLen;
    }
    return u8;
  }
  const srcStr = "asset://icons/badge.png";
  const imgRecLen = 24 + Math.ceil((srcStr.length * 2) / 8) * 8;
  const host = createBasisWebHost({ container: doc.viewport, doc, win: { setTimeout, clearTimeout } });
  const frame = encodeSyntheticFrame([
    {
      op: wireMod.DownlinkOp.CreateView,
      recLen: 16,
      write(dv, off) {
        dv.setInt32(off + 8, 1, true);
        dv.setInt32(off + 12, wireMod.ViewKind.Image, true);
      },
    },
    {
      op: wireMod.DownlinkOp.InsertChild,
      recLen: 24,
      write(dv, off) {
        dv.setInt32(off + 8, 0, true);
        dv.setInt32(off + 12, 1, true);
        dv.setInt32(off + 16, 0, true);
        dv.setInt32(off + 20, 0, true);
      },
    },
    {
      op: wireMod.DownlinkOp.SetImage,
      recLen: imgRecLen,
      write(dv, off) {
        dv.setInt32(off + 8, 1, true);
        dv.setInt32(off + 12, 7, true);
        dv.setUint32(off + 16, 0, true);
        dv.setInt32(off + 20, srcStr.length, true);
        for (let i = 0; i < srcStr.length; i++) {
          dv.setUint16(off + 24 + i * 2, srcStr.charCodeAt(i), true);
        }
      },
    },
  ]);
  assert.equal(host.submit(frame), 1);
  assert.equal(host.refreshAssets(9), 1);
  assert(seenSrcs[0] === "/__assets/icons/badge.png", `initial src=${seenSrcs[0]}`);
  assert(seenSrcs[1] === "/__assets/icons/badge.png?v=9", `refreshed src=${seenSrcs[1]}`);
  assert.equal(host.getView(1).el.getAttribute("data-image-source"), "asset://icons/badge.png");
  assert.equal(host.dispose().ok, true);
}

console.log("    [PASS] M-01 1/5: IIFE bundle isolation (neg+pos), 3x hot-swap & classified SSE (bundle/assets/shell) verified.");
MJS
kill -TERM "$m01_cls_pid" 2>/dev/null || true
wait "$m01_cls_pid" 2>/dev/null || true
m01_replay_passed=$((m01_replay_passed + 1))

echo "==> [web_ui Q-02 M-01 2/5] Verifying 14/14 UplinkKind classification (unknown=0) & bounded event folding..."
node --input-type=module - "$BASIS_ROOT/platforms/web_ui" <<'MJS'
import assert from "node:assert/strict";
import path from "node:path";
import { pathToFileURL } from "node:url";

const [webUiDir] = process.argv.slice(2);
const { UplinkKind, NavTransactionPhase, ViewKind } = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
const { auditUplinkClassification, classifyUplinkKind, createReplayController } = await import(pathToFileURL(path.join(webUiDir, "replay.js")).href);

// Structural check over ALL authoritative UplinkKind entries (14/14).
const audit = auditUplinkClassification(UplinkKind);
assert.equal(audit.total, 14, `expected 14 UplinkKind members, got ${audit.total}`);
assert.equal(audit.record.length, 11, `expected 11 recordable kinds, got ${audit.record.length}`);
assert.equal(audit.exclude.length, 3, `expected 3 excluded kinds, got ${audit.exclude.length}`);
assert.equal(audit.unknown.length, 0);
assert.equal(audit.ok, true);

// Negative control: unknown UplinkKind MUST fail audit!
const negAudit = auditUplinkClassification({ ...UplinkKind, SyntheticUnknownFuture: 999 });
assert.equal(negAudit.ok, false);
assert.equal(negAudit.unknown.length, 1);
assert.equal(classifyUplinkKind(999), "unknown");

// Folding bounds & non-folding safety boundaries.
const t0 = performance.now();
const replay = createReplayController({ initialEnv: { width: 390, height: 844, scale: 2, darkMode: false } });

// Excluded & unknown events must NOT be recorded.
assert.equal(replay.record({ kind: UplinkKind.ImageLoaded, viewId: 1, payload: {} }), false);
assert.equal(replay.record({ kind: UplinkKind.ImageFailed, viewId: 1, payload: {} }), false);
assert.equal(replay.record({ kind: UplinkKind.CanvasBackingLost, viewId: 1, payload: {} }), false);
assert.equal(replay.record({ kind: 999, viewId: 1, payload: {} }), false);
assert.equal(replay.getEvents().length, 0);

// 200 consecutive ScrollChanged on same view -> 1 entry with final offset.
for (let i = 1; i <= 200; i++) {
  assert.equal(replay.record({
    kind: UplinkKind.ScrollChanged, viewId: 10, viewKind: ViewKind.ScrollView,
    payload: { offsetX: 0, offsetY: i * 10, viewportW: 390, viewportH: 600, dragging: true, decelerating: false },
  }), true);
}
assert.equal(replay.getEvents().length, 1);
assert.equal(replay.getEvents()[0].payload.offsetY, 2000);

// Scroll on a different view must NOT fold into view 10.
replay.record({
  kind: UplinkKind.ScrollChanged, viewId: 11, viewKind: ViewKind.ScrollView,
  payload: { offsetX: 0, offsetY: 50, viewportW: 390, viewportH: 600, dragging: false, decelerating: false },
});
assert.equal(replay.getEvents().length, 2);

// 200 consecutive non-committing TextInputSnapshot on same view -> 1 entry with final text.
for (let i = 1; i <= 200; i++) {
  const txt = `t${i}`;
  replay.record({
    kind: UplinkKind.TextInputSnapshot, viewId: 20, viewKind: ViewKind.TextField,
    payload: { text: txt, selStart: txt.length, selEnd: txt.length, markedStart: -1, markedEnd: -1, focused: true },
  });
}
assert.equal(replay.getEvents().length, 3);
assert.equal(replay.getEvents()[2].payload.text, "t200");

// Intervening TextInputSubmit MUST prevent folding subsequent snapshot.
replay.record({ kind: UplinkKind.TextInputSubmit, viewId: 20, viewKind: ViewKind.TextField, payload: {} });
replay.record({
  kind: UplinkKind.TextInputSnapshot, viewId: 20, viewKind: ViewKind.TextField,
  payload: { text: "after", selStart: 5, selEnd: 5, focused: true },
});
assert.equal(replay.getEvents().length, 5);

// 50 consecutive EnvironmentChanged -> 1 entry.
for (let i = 1; i <= 50; i++) {
  replay.record({
    kind: UplinkKind.EnvironmentChanged, viewId: 0,
    payload: { width: 390, height: 844, scale: 2, darkMode: i % 2 === 0, fontScale: 1 + i * 0.01 },
  });
}
assert.equal(replay.getEvents().length, 6);
assert.equal(replay.getEvents()[5].payload.darkMode, true);
assert(Math.abs(replay.getEvents()[5].payload.fontScale - 1.5) < 1e-6);

// NavTransaction: Start + 50x Progress (tx=1) + Commit -> 3 entries.
replay.record({ kind: UplinkKind.NavTransaction, viewId: 30, viewKind: ViewKind.BottomSheet, payload: { transactionId: 1, phase: NavTransactionPhase.Start, progress: 0 } });
for (let i = 1; i <= 50; i++) {
  replay.record({ kind: UplinkKind.NavTransaction, viewId: 30, viewKind: ViewKind.BottomSheet, payload: { transactionId: 1, phase: NavTransactionPhase.Progress, progress: i / 100 } });
}
replay.record({ kind: UplinkKind.NavTransaction, viewId: 30, viewKind: ViewKind.BottomSheet, payload: { transactionId: 1, phase: NavTransactionPhase.Commit, progress: 1 } });
// Different txId Progress must NOT fold across tx boundary.
replay.record({ kind: UplinkKind.NavTransaction, viewId: 30, viewKind: ViewKind.BottomSheet, payload: { transactionId: 2, phase: NavTransactionPhase.Progress, progress: 0.2 } });
replay.record({ kind: UplinkKind.NavTransaction, viewId: 30, viewKind: ViewKind.BottomSheet, payload: { transactionId: 3, phase: NavTransactionPhase.Progress, progress: 0.3 } });
assert.equal(replay.getEvents().length, 11);
assert.equal(replay.getEvents()[7].payload.progress, 0.5);

const elapsedMs = performance.now() - t0;
const snap = replay.getSnapshot();
assert.equal(snap.rawRecordedCount, 507);
assert.equal(snap.foldedCount, 496);
assert(elapsedMs < 200, `folding 507 events must be fast, took ${elapsedMs.toFixed(2)}ms`);

console.log(`    [PASS] M-01 2/5: 14/14 UplinkKind audit (11 rec / 3 excl / 0 unk) & 507->11 event folding (${elapsedMs.toFixed(2)}ms) verified.`);
MJS
m01_replay_passed=$((m01_replay_passed + 1))

echo "==> [web_ui Q-02 M-01 3/5] Verifying trace JSON export/import round-trip, rejection guards & Step/Reset/Toggle UI..."
node --input-type=module - "$BASIS_ROOT/platforms/web_ui" "$out_builtin/bundle.js" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [webUiDir, builtinBundlePath] = process.argv.slice(2);
const { UplinkKind } = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
const { parseAndValidateTraceJson } = await import(pathToFileURL(path.join(webUiDir, "replay.js")).href);
const { bootWebPreview } = await import(pathToFileURL(path.join(webUiDir, "main.js")).href);

// Negative trace JSON controls.
const badCases = [
  "",
  "{bad json",
  "[]",
  JSON.stringify({ schema: "wrong", version: 1, events: [] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 2, events: [] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: "nope" }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: 999, viewId: 1, payload: {} }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.ImageLoaded, viewId: 1, payload: {} }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.Press, kindName: "Wrong", viewId: 1, payload: {} }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.EnvironmentChanged, viewId: 1, payload: { width: 390, height: 844, scale: 2, darkMode: false } }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.EnvironmentChanged, viewId: 0, payload: { width: 390, height: 844, scale: 2, darkMode: false, safeTop: -5 } }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.EnvironmentChanged, viewId: 0, payload: { width: 390, height: 844, scale: 2, darkMode: false, fontScale: 99 } }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.TextInputSnapshot, viewId: 5, payload: { text: "hi", selStart: 0, selEnd: 9 } }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.TextInputSnapshot, viewId: 5, payload: { text: "\ud800", selStart: 0, selEnd: 1 } }] }),
  JSON.stringify({ schema: "basis-web-trace/v1", version: 1, events: [{ kind: UplinkKind.NavTransaction, viewId: 5, payload: { transactionId: 1, phase: 2, progress: 1.5 } }] }),
];
for (const [idx, bad] of badCases.entries()) {
  const res = parseAndValidateTraceJson(bad);
  assert.equal(res.ok, false, `bad trace case #${idx} must be rejected: ${bad}`);
}

function makeDom() {
  const byId = new Map();
  function mk(tag, id = "") {
    const attrs = new Map();
    const listeners = new Map();
    const el = {
      tagName: tag.toUpperCase(),
      id,
      style: {},
      children: [],
      parentNode: null,
      hidden: id === "basis-build-error",
      checked: id === "basis-hmr-preserve",
      textContent: "",
      value: "",
      clientWidth: id === "basis-viewport" ? 390 : 0,
      clientHeight: id === "basis-viewport" ? 844 : 0,
      classList: { add() {}, remove() {}, contains: () => false },
      setAttribute(k, v) { attrs.set(k, String(v)); },
      getAttribute(k) { return attrs.get(k) ?? null; },
      removeAttribute(k) { attrs.delete(k); },
      appendChild(c) { c.parentNode = el; el.children.push(c); return c; },
      removeChild(c) { const i = el.children.indexOf(c); if (i >= 0) el.children.splice(i, 1); c.parentNode = null; },
      insertBefore(c, ref) { const i = el.children.indexOf(ref); c.parentNode = el; if (i >= 0) el.children.splice(i, 0, c); else el.children.push(c); },
      addEventListener(t, fn) { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
      removeEventListener(t, fn) { const arr = listeners.get(t); if (!arr) return; const i = arr.indexOf(fn); if (i >= 0) arr.splice(i, 1); },
      dispatchEvent(ev) { for (const fn of (listeners.get(ev.type) || []).slice()) fn({ ...ev, target: ev.target || el, stopPropagation() {}, preventDefault() {} }); },
      getBoundingClientRect: () => ({ left: 0, top: 0, width: 390, height: 844 }),
      focus() { doc.activeElement = el; el.dispatchEvent({ type: "focus" }); },
      blur() { if (doc.activeElement === el) doc.activeElement = null; el.dispatchEvent({ type: "blur" }); },
      click() { el.dispatchEvent({ type: "click" }); },
      setSelectionRange(a, b) { el.selectionStart = a; el.selectionEnd = b; },
      selectionStart: 0,
      selectionEnd: 0,
    };
    if (id) byId.set(id, el);
    return el;
  }
  const doc = {
    activeElement: null,
    createElement: (tag) => mk(tag),
    getElementById: (id) => byId.get(id) ?? null,
    querySelectorAll: () => [],
  };
  mk("div", "basis-build-error");
  mk("span", "basis-build-error-loc");
  mk("div", "basis-build-error-msg");
  mk("pre", "basis-build-error-raw");
  mk("span", "basis-hmr-status");
  mk("span", "basis-replay-count");
  mk("input", "basis-hmr-preserve");
  mk("button", "basis-replay-step");
  mk("button", "basis-replay-reset");
  mk("button", "basis-replay-export");
  mk("button", "basis-replay-import");
  mk("input", "basis-replay-file");
  mk("div", "basis-viewport");
  return doc;
}

const bundleCode = fs.readFileSync(builtinBundlePath, "utf8");
function makeWin(doc) {
  let fullReloads = 0;
  const sseListeners = new Map();
  const win = {
    console, TextEncoder, TextDecoder, Uint8Array, Uint16Array, Int32Array, Uint32Array,
    ArrayBuffer, DataView, Math, Map, Set, Object, Array, Number, String, Boolean, Error, TypeError, RangeError,
    setTimeout, clearTimeout,
    document: doc,
    devicePixelRatio: 2,
    location: { reload: () => { fullReloads += 1; } },
    addEventListener() {},
    removeEventListener() {},
    matchMedia: () => ({ matches: false, addEventListener() {} }),
    EventSource: class { addEventListener(k, fn) { sseListeners.set(k, fn); } },
    requestAnimationFrame: () => 1,
    cancelAnimationFrame: () => {},
    __getFullReloads: () => fullReloads,
    __sseListeners: sseListeners,
  };
  win.globalThis = win;
  return win;
}

// Boot modal_sheet_interactive_root (index 6 in built-in demo registry).
const docA = makeDom();
const winA = makeWin(docA);
const ctxA = vm.createContext(winA);
const loadFromCode = async () => {
  delete winA.__BASIS_UI_BRIDGE__;
  vm.runInContext(bundleCode, ctxA, { filename: "builtin_a.js" });
  const br = winA.__BASIS_UI_BRIDGE__;
  assert.equal(br.selectRoot(6), 1);
  return br;
};
const stateA = await bootWebPreview(winA, { loadBundle: loadFromCode });
const openBtn = stateA.host.findByLabel("Open Two-Page Sheet") || stateA.host.getViews().find((v) => v.kind === 6 && String(v.a11yLabel).includes("Sheet"));
assert(openBtn, "expected Open Two-Page Sheet button in modal_sheet_interactive_root");
openBtn.el.click();
stateA.host.flush();
const sheetOpenA = stateA.host.getViews().find((v) => v.kind === 12);
assert.equal(sheetOpenA?.el.getAttribute("data-sheet-open"), "true", "sheet must open after click");

// Change environment to dark mode via sendEvent.
assert.equal(stateA.host.sendEvent(UplinkKind.EnvironmentChanged, 0, {
  width: 390, height: 844, scale: 2, darkMode: true, safeTop: 0, safeLeft: 0, safeBottom: 0, safeRight: 0, keyboardInset: 0, fontScale: 1,
}), true);
stateA.host.flush();

const exportedJson = stateA.replay.exportJson();
assert.equal(stateA.host.dispose().ok, true);

// Import into a brand new session -> must reproduce open sheet & darkMode!
const docB = makeDom();
const winB = makeWin(docB);
const ctxB = vm.createContext(winB);
const loadB = async () => {
  delete winB.__BASIS_UI_BRIDGE__;
  vm.runInContext(bundleCode, ctxB, { filename: "builtin_b.js" });
  const br = winB.__BASIS_UI_BRIDGE__;
  assert.equal(br.selectRoot(6), 1);
  return br;
};
const stateB = await bootWebPreview(winB, { loadBundle: loadB });
const importedRes = stateB.importTraceAndReplay(exportedJson);
assert.equal(importedRes.ok, true, `importTraceAndReplay failed: ${JSON.stringify(importedRes)}`);
assert.equal(stateB.host.getViews().find((v) => v.kind === 12)?.el.getAttribute("data-sheet-open"), "true");
assert.equal(stateB.host.getEnvironment().darkMode, true);
assert.equal(docB.getElementById("basis-hmr-status").getAttribute("data-status"), "replayed");

// Reject invalid JSON via importTraceAndReplay without destroying live state.
const badImp = stateB.importTraceAndReplay("{not valid");
assert.equal(badImp.ok, false);
assert.equal(docB.getElementById("basis-hmr-status").getAttribute("data-status"), "error");
assert.equal(stateB.host.getViews().find((v) => v.kind === 12)?.el.getAttribute("data-sheet-open"), "true");

// Step replay from start (1/N -> N/N) using toolbar Step button.
const stepBtn = docB.getElementById("basis-replay-step");
stepBtn.click();
assert.equal(stateB.replay.getSnapshot().stepCursor, 1);
assert.equal(docB.getElementById("basis-replay-count").textContent, "1/2");
stepBtn.click();
assert.equal(stateB.replay.getSnapshot().stepCursor, 2);
assert.equal(stateB.host.getViews().find((v) => v.kind === 12)?.el.getAttribute("data-sheet-open"), "true");
assert.equal(stateB.host.getEnvironment().darkMode, true);

// Reset button clears history & returns to initial closed sheet.
docB.getElementById("basis-replay-reset").click();
assert.equal(stateB.replay.getSnapshot().eventCount, 0);
assert.equal(stateB.host.getViews().find((v) => v.kind === 12)?.el.getAttribute("data-sheet-open"), "false");

// Preserve State OFF -> bundle reload falls back to full location.reload().
const preserveChk = docB.getElementById("basis-hmr-preserve");
preserveChk.checked = false;
preserveChk.dispatchEvent({ type: "change" });
assert.equal(stateB.replay.isPreserveState(), false);
await stateB.hotReload({ kind: "bundle", gen: 2 });
assert.equal(winB.__getFullReloads(), 1, "preserveState=false must trigger location.reload()");
assert.equal(stateB.host.dispose().ok, true);

console.log("    [PASS] M-01 3/5: Trace JSON validation (15 bad cases rejected), round-trip, Step/Reset & Preserve toggle verified.");
MJS
m01_replay_passed=$((m01_replay_passed + 1))

echo "==> [web_ui Q-02 M-01 4/5 & 5/5] Verifying live --watch external multi-pkg HMR replay (BottomSheet + input + style) & refactor degradation..."
m01_hmr_mod="$ext_root/m01_hmr_ext_mod"
mkdir -p "$m01_hmr_mod/src/pages"
cat > "$m01_hmr_mod/moon.mod" <<'EOF'
name = "acme/hmr_preview"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/layout@0.1.0",
}
EOF
cat > "$m01_hmr_mod/src/pages/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/layout",
}
EOF
cat > "$m01_hmr_mod/src/pages/root.mbt" <<'EOF'
///|
pub fn hmr_sheet_root(ctx : @ui.ViewCtx) -> Unit {
  let sheet = @ui.BottomSheetController::new()
  let note = ctx.atom("")
  let scroll_y = ctx.atom(0.0)
  @ui.stack(ctx)
  ..style(
    @layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)),
  )
  ..a11y(label="HMR Root Stack")
  ..children(sctx => {
    @ui.column(sctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.percent(1.0), @layout.percent(1.0))
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
    )
    ..bind_background(() => {
      if sctx.dark_mode() {
        @ui.Color::rgb(0x0f, 0x17, 0x2a)
      } else {
        @ui.Color::rgb(0xf8, 0xfa, 0xfc)
      }
    })
    ..children(c => {
      @ui.static_text(c, "Sheet Style V1")
      ..font_size(18.0)
      ..a11y(label="HMR Title")
      .mount()
      @ui.box(c)
      ..style(@layout.flex_column().with_size(@layout.px(200.0), @layout.px(64.0)))
      ..corner_radius(8.0)
      ..background(@ui.Color::rgb(0x25, 0x63, 0xeb))
      ..a11y(label="Styled Card")
      .mount()
      @ui.static_button(c, "Open HMR Sheet")
      ..style(@layout.flex_row().with_size(@layout.px(200.0), @layout.px(48.0)))
      ..a11y(label="Open HMR Sheet")
      ..on_press(() => {
        let opened = sheet.open(key="hmr_sheet_p1", sh => {
          @ui.column(sh)
          ..style(
            @layout.flex_column()
            .with_size(@layout.percent(1.0), @layout.percent(1.0))
            .with_padding(@layout.edges_uniform(16.0))
            .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
          )
          ..background(@ui.Color::rgb(255, 255, 255))
          ..children(sc => {
            @ui.static_text(sc, "Inside Sheet")
            ..font_size(16.0)
            .mount()
            @ui.text_field(sc)
            ..style(@layout.flex_row().with_size(@layout.px(260.0), @layout.px(44.0)))
            ..value("")
            ..placeholder("Type note")
            ..on_change(v => note.set(v))
            ..a11y(label="Sheet Note Input")
            .mount()
            @ui.text(sc, () => "Mirror: " + note.get())
            ..a11y(label="Sheet Note Mirror")
            .mount()
          })
          .mount()
        })
        let _ = opened
      })
      .mount()
      @ui.scroll_view(c)
      ..style(@layout.flex_column().with_size(@layout.px(300.0), @layout.px(180.0)))
      ..on_scroll(ev => scroll_y.set(ev.offset_y()))
      ..a11y(label="HMR Scroll")
      ..children(sc => {
        @ui.column(sc)
        ..style(
          @layout.flex_column()
          .with_padding(@layout.edges_uniform(4.0))
          .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
        )
        ..children(lc => {
          for i = 0; i < 20; i = i + 1 {
            @ui.static_text(lc, "Row \{i}")
            ..style(@layout.flex_row().with_height(@layout.px(40.0)))
            .mount()
          }
        })
        .mount()
      })
      .mount()
    })
    .mount()

    @ui.bottom_sheet(sctx, controller=sheet)
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(
        @layout.DimensionEdges::new(
          @layout.px(200.0),
          @layout.px(0.0),
          @layout.px(0.0),
          @layout.px(0.0),
        ),
      ),
    )
    ..a11y(label="HMR Sheet")
    .mount()
  })
  .mount()
}
EOF
m01_hmr_log="$ext_root/m01_hmr_serve.log"
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$m01_hmr_mod" \
  --entry-pkg "acme/hmr_preview/pages" \
  --entry-fn "hmr_sheet_root" \
  --port 0 \
  --watch >"$m01_hmr_log" 2>&1 &
m01_hmr_pid=$!
bg_pids+=("$m01_hmr_pid")
m01_hmr_port=""
for _ in $(seq 1 120); do
  if ! kill -0 "$m01_hmr_pid" 2>/dev/null; then
    echo "error: m01 HMR watch server exited early" >&2
    cat "$m01_hmr_log" >&2
    exit 1
  fi
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m01_hmr_log" >/dev/null 2>&1; then
    m01_hmr_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m01_hmr_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.05
done
[[ -n "$m01_hmr_port" && "$m01_hmr_port" -gt 0 ]] || { echo "error: m01 HMR watch server failed to bind" >&2; cat "$m01_hmr_log" >&2; exit 1; }

node --input-type=module - "$BASIS_ROOT/platforms/web_ui" "$m01_hmr_port" "$m01_hmr_mod/src/pages/root.mbt" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [webUiDir, portStr, rootMbtPath] = process.argv.slice(2);
const port = Number(portStr);
const origMbt = fs.readFileSync(rootMbtPath, "utf8");
const { UplinkKind } = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
const { bootWebPreview } = await import(pathToFileURL(path.join(webUiDir, "main.js")).href);

function fetchText(reqPath) {
  return new Promise((resolve, reject) => {
    http.get({ host: "127.0.0.1", port, path: reqPath }, (res) => {
      if (res.statusCode !== 200) {
        reject(new Error(`GET ${reqPath} returned HTTP ${res.statusCode}`));
        res.resume();
        return;
      }
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    }).on("error", reject);
  });
}

function openSse() {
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
        const dataLines = [];
        for (const l of block.split("\n")) {
          if (l.startsWith("event:")) event = l.slice(6).trim();
          else if (l.startsWith("data:")) dataLines.push(l.slice(5).trim());
        }
        const item = { event, data: JSON.parse(dataLines.join("\n")) };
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
        const t = setTimeout(() => reject(new Error(`Timeout waiting for ${label}`)), 25000);
        waiters.push({ pred, resolve, t });
      });
    },
    close: () => req.destroy(),
  };
}

function makeDom() {
  const byId = new Map();
  function mk(tag, id = "") {
    const attrs = new Map();
    const listeners = new Map();
    const el = {
      tagName: tag.toUpperCase(),
      id,
      style: {},
      children: [],
      parentNode: null,
      hidden: id === "basis-build-error",
      checked: id === "basis-hmr-preserve",
      textContent: "",
      value: "",
      scrollLeft: 0,
      scrollTop: 0,
      clientWidth: id === "basis-viewport" ? 390 : 0,
      clientHeight: id === "basis-viewport" ? 844 : 0,
      classList: { add() {}, remove() {}, contains: () => false },
      setAttribute(k, v) { attrs.set(k, String(v)); },
      getAttribute(k) { return attrs.get(k) ?? null; },
      removeAttribute(k) { attrs.delete(k); },
      appendChild(c) { c.parentNode = el; el.children.push(c); return c; },
      removeChild(c) { const i = el.children.indexOf(c); if (i >= 0) el.children.splice(i, 1); c.parentNode = null; },
      insertBefore(c, ref) { const i = el.children.indexOf(ref); c.parentNode = el; if (i >= 0) el.children.splice(i, 0, c); else el.children.push(c); },
      addEventListener(t, fn) { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
      removeEventListener(t, fn) { const arr = listeners.get(t); if (!arr) return; const i = arr.indexOf(fn); if (i >= 0) arr.splice(i, 1); },
      dispatchEvent(ev) { for (const fn of (listeners.get(ev.type) || []).slice()) fn({ ...ev, target: ev.target || el, stopPropagation() {}, preventDefault() {} }); },
      getBoundingClientRect: () => ({ left: 0, top: 0, width: 390, height: 844 }),
      focus() { doc.activeElement = el; el.dispatchEvent({ type: "focus" }); },
      blur() { if (doc.activeElement === el) doc.activeElement = null; el.dispatchEvent({ type: "blur" }); },
      click() { el.dispatchEvent({ type: "click" }); },
      setSelectionRange(a, b) { el.selectionStart = a; el.selectionEnd = b; },
      selectionStart: 0,
      selectionEnd: 0,
    };
    if (id) byId.set(id, el);
    return el;
  }
  const doc = {
    activeElement: null,
    createElement: (tag) => mk(tag),
    getElementById: (id) => byId.get(id) ?? null,
    querySelectorAll: () => [],
  };
  mk("div", "basis-build-error");
  mk("span", "basis-build-error-loc");
  mk("div", "basis-build-error-msg");
  mk("pre", "basis-build-error-raw");
  mk("span", "basis-hmr-status");
  mk("span", "basis-replay-count");
  mk("input", "basis-hmr-preserve");
  mk("button", "basis-replay-step");
  mk("button", "basis-replay-reset");
  mk("button", "basis-replay-export");
  mk("button", "basis-replay-import");
  mk("input", "basis-replay-file");
  mk("div", "basis-viewport");
  return doc;
}

const doc = makeDom();
let fullReloadCount = 0;
const loadedUrls = [];
const sse = openSse();
const win = {
  console, TextEncoder, TextDecoder, Uint8Array, Uint16Array, Int32Array, Uint32Array,
  ArrayBuffer, DataView, Math, Map, Set, Object, Array, Number, String, Boolean, Error, TypeError, RangeError,
  setTimeout, clearTimeout,
  document: doc,
  devicePixelRatio: 2,
  location: { reload: () => { fullReloadCount += 1; } },
  addEventListener() {},
  removeEventListener() {},
  matchMedia: () => ({ matches: false, addEventListener() {} }),
  requestAnimationFrame: () => 1,
  cancelAnimationFrame: () => {},
};
win.globalThis = win;
const vmCtx = vm.createContext(win);

async function loadFromServer(url) {
  loadedUrls.push(url);
  const jsCode = await fetchText(url);
  delete win.__BASIS_UI_BRIDGE__;
  vm.runInContext(jsCode, vmCtx, { filename: url });
  assert(win.__BASIS_UI_BRIDGE__, `bridge missing after evaluating ${url}`);
  return win.__BASIS_UI_BRIDGE__;
}

try {
  await sse.next((e) => e.event === "connected", "hmr connected");
  const state = await bootWebPreview(win, { loadBundle: loadFromServer });
  assert(state.host.getStats().viewCount > 0);

  // Verify V1 style & initial state.
  assert.equal(state.host.findByLabel("HMR Title").el.textContent, "Sheet Style V1");
  assert.equal(state.host.findByLabel("Styled Card").el.style.borderRadius, "8px");

  // Interact: scroll list, switch dark mode, open BottomSheet, type text into sheet input.
  const scroller = state.host.findByLabel("HMR Scroll");
  scroller.el.scrollTop = 120;
  scroller.el.dispatchEvent({ type: "scroll" });
  state.host.flush();

  assert.equal(state.host.sendEvent(UplinkKind.EnvironmentChanged, 0, {
    width: 390, height: 844, scale: 2, darkMode: true,
    safeTop: 0, safeLeft: 0, safeBottom: 0, safeRight: 0, keyboardInset: 0, fontScale: 1,
  }), true);
  state.host.flush();

  state.host.findByLabel("Open HMR Sheet").el.click();
  state.host.flush();
  assert.equal(state.host.findByLabel("HMR Sheet").el.getAttribute("data-sheet-open"), "true");

  const inputV1 = state.host.findByLabel("Sheet Note Input");
  inputV1.el.focus();
  inputV1.el.value = "HMR Kept Text";
  inputV1.el.selectionStart = 13;
  inputV1.el.selectionEnd = 13;
  inputV1.el.dispatchEvent({ type: "input" });
  state.host.flush();
  assert.equal(state.host.findByLabel("Sheet Note Mirror").el.textContent, "Mirror: HMR Kept Text");

  // --- M-01 4/5: Modify source style (color + corner_radius + title) -> live --watch HMR ---
  const v2Mbt = origMbt
    .replace('"Sheet Style V1"', '"Sheet Style V2"')
    .replace("corner_radius(8.0)", "corner_radius(20.0)")
    .replace("Color::rgb(0x25, 0x63, 0xeb)", "Color::rgb(0x10, 0xb9, 0x81)");
  fs.writeFileSync(rootMbtPath, v2Mbt);

  const reloadV2 = await sse.next((e) => e.event === "reload", "hmr reload v2");
  assert.equal(reloadV2.data.kind, "bundle");
  assert(reloadV2.data.gen >= 2);
  const hmrResV2 = await state.hotReload(reloadV2.data);

  assert.equal(fullReloadCount, 0, "style HMR must NOT trigger location.reload()");
  assert.equal(hmrResV2.disposeResult.ok, true, `V1->V2 dispose must be clean: ${JSON.stringify(hmrResV2.disposeResult)}`);
  assert.equal(hmrResV2.disposeResult.clean, 1);
  assert.equal(hmrResV2.disposeResult.liveTexts, 0);
  assert.equal(hmrResV2.disposeResult.pendingTimers, 0);
  assert.equal(hmrResV2.disposeResult.globalListeners, 0);
  assert.equal(hmrResV2.disposeResult.retireViolations, 0);
  assert.equal(hmrResV2.replayResult.ok, true, `V1->V2 replay must succeed: ${JSON.stringify(hmrResV2.replayResult)}`);

  // Verify preserved state + updated V2 styles!
  assert.equal(state.host.findByLabel("HMR Sheet").el.getAttribute("data-sheet-open"), "true", "sheet must stay open after HMR");
  assert.equal(state.host.findByLabel("Sheet Note Input").el.value, "HMR Kept Text", "input text must stay after HMR");
  assert.equal(state.host.findByLabel("Sheet Note Mirror").el.textContent, "Mirror: HMR Kept Text");
  assert.equal(state.host.getEnvironment().darkMode, true, "darkMode must persist after HMR");
  assert.equal(state.host.findByLabel("HMR Title").el.textContent, "Sheet Style V2");
  assert.equal(state.host.findByLabel("Styled Card").el.style.borderRadius, "20px");
  assert.equal(state.host.findByLabel("Styled Card").el.style.backgroundColor, "rgb(16, 185, 129)");
  assert.equal(state.host.findByLabel("HMR Scroll").el.scrollTop, 120, "scroll offset must be restored after HMR");

  // Echo suppression check: an echo scroll event at offset 120 immediately after replay MUST be suppressed!
  const beforeEcho = state.host.getStats().scrollEchoesSuppressed;
  const beforeRecorded = state.replay.getSnapshot().rawRecordedCount;
  state.host.findByLabel("HMR Scroll").el.dispatchEvent({ type: "scroll" });
  assert.equal(state.host.getStats().scrollEchoesSuppressed, beforeEcho + 1, "post-replay scroll echo must be suppressed");
  assert.equal(state.replay.getSnapshot().rawRecordedCount, beforeRecorded, "suppressed echo must NOT re-record");

  // Post-HMR interactive typing must still pass the version fence!
  const inputV2 = state.host.findByLabel("Sheet Note Input");
  inputV2.el.value = "HMR Kept Text + More";
  inputV2.el.selectionStart = 20;
  inputV2.el.selectionEnd = 20;
  inputV2.el.dispatchEvent({ type: "input" });
  state.host.flush();
  assert.equal(state.host.findByLabel("Sheet Note Mirror").el.textContent, "Mirror: HMR Kept Text + More");

  console.log("    [PASS] M-01 4/5: Live external multi-pkg --watch HMR replayed BottomSheet + input + scroll + dark mode with V2 styles & zero echo.");

  // --- M-01 5/5: Structural refactor removes TextField -> safe tail truncation & graceful banner ---
  const v3Mbt = v2Mbt.replace(
    /@ui\.text_field\(sc\)[\s\S]*?\.\.a11y\(label="Sheet Note Input"\)\n\s*\.mount\(\)/,
    '@ui.static_text(sc, "Input Removed In V3")\n            ..a11y(label="Removed Placeholder")\n            .mount()'
  );
  assert(v3Mbt !== v2Mbt, "test regex must rewrite text_field in root.mbt");
  fs.writeFileSync(rootMbtPath, v3Mbt);

  const reloadV3 = await sse.next((e) => e.event === "reload", "hmr reload v3 refactor");
  assert.equal(reloadV3.data.kind, "bundle");
  const totalBeforeRefactor = state.replay.getSnapshot().eventCount;
  const hmrResV3 = await state.hotReload(reloadV3.data);

  assert.equal(fullReloadCount, 0, "refactor degradation must NOT trigger location.reload() or white-screen");
  assert.equal(hmrResV3.disposeResult.ok, true, `V2->V3 dispose must be clean: ${JSON.stringify(hmrResV3.disposeResult)}`);
  assert.equal(hmrResV3.replayResult.ok, false);
  assert.equal(hmrResV3.replayResult.degraded, true);
  assert(hmrResV3.replayResult.applied >= 1 && hmrResV3.replayResult.applied < totalBeforeRefactor,
    `expected partial prefix kept, got ${JSON.stringify(hmrResV3.replayResult)}`);
  assert.equal(state.replay.getSnapshot().eventCount, hmrResV3.replayResult.applied, "invalid tail must be truncated");
  assert.equal(doc.getElementById("basis-hmr-status").getAttribute("data-status"), "degraded");
  assert(doc.getElementById("basis-hmr-status").textContent.includes("Kept"), "degraded banner must report kept prefix");
  assert.equal(state.host.getEnvironment().darkMode, true, "current simulated environment must remain synced after tail truncation");
  assert(state.host.findByLabel("Removed Placeholder"), "refactored V3 view must be mounted and live");

  // Exception / flush failure safety check inside replay controller.
  const throwRes = state.replay.replayAll({
    host: {
      applyReplayEvent: () => { throw new Error("synthetic replay boom"); },
      getEnvironment: () => ({ width: 390, height: 844, scale: 2, darkMode: false }),
    },
    fallbackEnv: { width: 390, height: 844, scale: 2, darkMode: true },
  });
  assert.equal(throwRes.ok, false);
  assert.equal(throwRes.degraded, true);
  assert.equal(throwRes.reason, "exception");

  const finalDisp = state.host.dispose();
  assert.equal(finalDisp.ok, true, `final dispose must be strictly clean: ${JSON.stringify(finalDisp)}`);
  assert.equal(finalDisp.liveTexts, 0);
  assert.equal(finalDisp.pendingTimers, 0);
  assert.equal(finalDisp.globalListeners, 0);
  assert.equal(finalDisp.retireViolations, 0);

  console.log("    [PASS] M-01 5/5: Structural refactor tail truncation, env sync, exception safety & clean dispose verified.");
} finally {
  sse.close();
}
MJS
kill -TERM "$m01_hmr_pid" 2>/dev/null || true
wait "$m01_hmr_pid" 2>/dev/null || true
m01_replay_passed=$((m01_replay_passed + 2))

# ---------------------------------------------------------------------------
# [Q-02 M-02] Mobile environment simulation toolbar, visualScale & HMR combo
# ---------------------------------------------------------------------------
m02_env_passed=0
m02_env_failed=0
m02_env_unknown=0

echo "==> [web_ui Q-02 M-02 1/4] Verifying 5 device presets, orientation flip & EnvironmentChanged 88B/104B payloads..."
node --input-type=module - "$BASIS_ROOT" "$out_builtin/bundle.js" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [repoRoot, bundlePath] = process.argv.slice(2);
const webUiDir = path.join(repoRoot, "platforms/web_ui");
const toolbarMod = await import(pathToFileURL(path.join(webUiDir, "toolbar.js")).href);
const wireMod = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);

function createToolbarDom(stageW = 1200, stageH = 1000) {
  const byId = new Map();
  const makeEl = (tag, id = "") => {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    const children = [];
    const el = {
      tagName: tag.toUpperCase(),
      id,
      className: "",
      style,
      children,
      parentNode: null,
      hidden: false,
      checked: false,
      value: "",
      textContent: "",
      clientWidth: id === "basis-viewport-stage" ? stageW : 0,
      clientHeight: id === "basis-viewport-stage" ? stageH : 0,
      scrollLeft: 0,
      scrollTop: 0,
      scrollWidth: 0,
      scrollHeight: 0,
      isContentEditable: false,
      setAttribute(k, v) { attrs.set(k, String(v)); },
      getAttribute(k) { return attrs.has(k) ? attrs.get(k) : null; },
      removeAttribute(k) { attrs.delete(k); },
      appendChild(c) { c.parentNode = el; children.push(c); return c; },
      removeChild(c) {
        const i = children.indexOf(c);
        if (i >= 0) children.splice(i, 1);
        c.parentNode = null;
        return c;
      },
      remove() {
        if (el.parentNode) el.parentNode.removeChild(el);
      },
      addEventListener(type, fn, capture = false) {
        const key = `${type}:${capture ? "c" : "b"}`;
        if (!listeners.has(key)) listeners.set(key, []);
        listeners.get(key).push(fn);
      },
      removeEventListener(type, fn, capture = false) {
        const key = `${type}:${capture ? "c" : "b"}`;
        const arr = listeners.get(key);
        if (!arr) return;
        const i = arr.indexOf(fn);
        if (i >= 0) arr.splice(i, 1);
      },
      dispatch(type, ev = {}) {
        const eventObj = { target: el, defaultPrevented: false, preventDefault() { this.defaultPrevented = true; }, stopPropagation() {}, ...ev };
        for (const key of [`${type}:c`, `${type}:b`]) {
          for (const fn of (listeners.get(key) || []).slice()) fn(eventObj);
        }
        return eventObj;
      },
      getBoundingClientRect() {
        return {
          left: parseFloat(style.left || "0") || 0,
          top: parseFloat(style.top || "0") || 0,
          width: parseFloat(style.width || "0") || 0,
          height: parseFloat(style.height || "0") || 0,
        };
      },
      focus() { doc.activeElement = el; },
      blur() { if (doc.activeElement === el) doc.activeElement = null; },
      setSelectionRange() {},
    };
    if (id) byId.set(id, el);
    return el;
  };
  const doc = {
    body: makeEl("body"),
    head: makeEl("head"),
    activeElement: null,
    createElement: (tag) => makeEl(tag),
    getElementById: (id) => byId.get(id) || null,
    querySelectorAll: () => [],
    addEventListener() {},
    removeEventListener() {},
  };
  const ids = [
    ["div", "basis-build-error"],
    ["span", "basis-build-error-loc"],
    ["div", "basis-build-error-msg"],
    ["pre", "basis-build-error-raw"],
    ["span", "basis-hmr-status"],
    ["input", "basis-hmr-preserve"],
    ["button", "basis-replay-step"],
    ["span", "basis-replay-count"],
    ["button", "basis-replay-reset"],
    ["button", "basis-replay-export"],
    ["button", "basis-replay-import"],
    ["input", "basis-replay-file"],
    ["select", "basis-env-preset"],
    ["button", "basis-env-rotate"],
    ["span", "basis-env-dimensions"],
    ["input", "basis-env-fit"],
    ["span", "basis-env-fit-scale"],
    ["button", "basis-env-dark"],
    ["input", "basis-env-safe-overlay"],
    ["input", "basis-safe-top"],
    ["input", "basis-safe-left"],
    ["input", "basis-safe-bottom"],
    ["input", "basis-safe-right"],
    ["input", "basis-env-keyboard"],
    ["span", "basis-env-keyboard-val"],
    ["button", "basis-env-keyboard-toggle"],
    ["input", "basis-env-font-scale"],
    ["span", "basis-env-font-scale-val"],
    ["button", "basis-env-font-100"],
    ["button", "basis-env-font-135"],
    ["div", "basis-viewport-stage"],
    ["div", "basis-viewport-scaler"],
    ["div", "basis-viewport-frame"],
    ["div", "basis-viewport"],
    ["div", "basis-safe-area-overlay"],
    ["div", "basis-keyboard-overlay"],
  ];
  for (const [tag, id] of ids) makeEl(tag, id);
  byId.get("basis-hmr-preserve").checked = true;
  byId.get("basis-env-fit").checked = true;
  byId.get("basis-env-safe-overlay").checked = false;
  byId.get("basis-safe-area-overlay").hidden = true;
  byId.get("basis-keyboard-overlay").hidden = true;
  return { doc, byId, makeEl };
}

function loadRawBridge(code) {
  let rafId = 1;
  const rafQueue = new Map();
  const winListeners = new Map();
  const sandbox = {
    console,
    Uint8Array, Uint16Array, Uint32Array, Int8Array, Int16Array, Int32Array,
    Float32Array, Float64Array, DataView, ArrayBuffer, Math, Number, String,
    Boolean, Object, Array, Map, Set, JSON, Error, TypeError, RangeError, Date,
    Promise, setTimeout, clearTimeout,
    requestAnimationFrame: (cb) => { const id = rafId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame: (id) => { rafQueue.delete(id); },
    addEventListener: (type, fn) => {
      if (!winListeners.has(type)) winListeners.set(type, []);
      winListeners.get(type).push(fn);
    },
    removeEventListener: (type, fn) => {
      const arr = winListeners.get(type);
      if (!arr) return;
      const i = arr.indexOf(fn);
      if (i >= 0) arr.splice(i, 1);
    },
    dispatchWindowEvent: (type, ev = {}) => {
      const eventObj = { defaultPrevented: false, preventDefault() { this.defaultPrevented = true; }, ...ev };
      for (const fn of (winListeners.get(type) || []).slice()) fn(eventObj);
      return eventObj;
    },
    drainRaf: () => {
      const cbs = Array.from(rafQueue.values());
      rafQueue.clear();
      for (const cb of cbs) cb(16);
    },
  };
  sandbox.globalThis = sandbox;
  sandbox.self = sandbox;
  sandbox.window = sandbox;
  vm.runInNewContext(code, sandbox, { filename: bundlePath });
  return { bridge: sandbox.__BASIS_UI_BRIDGE__, sandbox };
}

const bundleCode = fs.readFileSync(bundlePath, "utf8");
const { bridge, sandbox } = loadRawBridge(bundleCode);
assert.equal(bridge.selectRoot(1), 1, "selectRoot(1) media/forms root");

const { doc, byId } = createToolbarDom(1200, 1000);
const capturedFrames = [];
const origEnqueue = bridge.enqueueEvent;
bridge.enqueueEvent = (inst, u8, len) => {
  capturedFrames.push({ len, bytes: u8.slice(0, len) });
  return origEnqueue(inst, u8, len);
};

const toolbar = toolbarMod.createPreviewToolbar({
  doc,
  win: sandbox,
  presetId: "iphone-14",
  onEnvironmentChange: (nextEnv) => {
    host.sendEvent(wireMod.UplinkKind.EnvironmentChanged, 0, nextEnv);
    host.requestFrame(host.getInstanceId());
    sandbox.drainRaf();
  },
});

const host = hostMod.createBasisWebHost({
  container: byId.get("basis-viewport"),
  doc,
  win: sandbox,
  getVisualScale: () => toolbar.getVisualScale(),
});

assert(host.mount(bridge, { hostGen: 1, ...toolbar.getEnv() }) > 0);
toolbar.attach();

assert.equal(toolbarMod.DEVICE_PRESETS.length, 5, "must provide 5 device presets");
assert.equal(byId.get("basis-env-preset").children.length, 5, "preset select must populate all 5 options");

const expectedPresets = [
  ["iphone-se", 375, 667, 2, 20, 0, 0, 0],
  ["iphone-14", 390, 844, 3, 47, 0, 34, 0],
  ["iphone-16-pro", 393, 852, 3, 59, 0, 34, 0],
  ["iphone-16-pro-max", 440, 956, 3, 62, 0, 34, 0],
  ["android", 360, 800, 3, 24, 0, 16, 0],
];

// Verify all 5 presets drive MoonBit @ui with exact 88B EnvironmentChanged payloads.
for (const [id, w, h, scale, st, sl, sb, sr] of expectedPresets) {
  if (id === "iphone-14") continue;
  capturedFrames.length = 0;
  const res = toolbar.setPreset(id);
  assert.equal(res.ok, true, `preset ${id} must succeed`);
  assert.equal(capturedFrames.length, 1, `preset ${id} must emit 1 EnvironmentChanged`);
  assert.equal(capturedFrames[0].len, 88, `preset ${id} with kb=0,fs=1 must encode as 88B`);
  const dv = new DataView(capturedFrames[0].bytes.buffer, capturedFrames[0].bytes.byteOffset, capturedFrames[0].len);
  assert.equal(dv.getInt32(24, true), wireMod.UplinkKind.EnvironmentChanged);
  assert.equal(dv.getFloat64(32, true), w);
  assert.equal(dv.getFloat64(40, true), h);
  assert.equal(dv.getFloat64(48, true), scale);
  assert.equal(dv.getFloat64(56, true), st);
  assert.equal(dv.getFloat64(64, true), sl);
  assert.equal(dv.getFloat64(72, true), sb);
  assert.equal(dv.getFloat64(80, true), sr);
  assert.equal(byId.get("basis-viewport").style.width, `${w}px`);
  assert.equal(byId.get("basis-viewport").style.height, `${h}px`);
  assert.equal(byId.get("basis-env-dimensions").textContent, `${w}×${h} @${scale}x`);
}

// Verify preset switch preserves darkMode, keyboardInset, and fontScale -> 104B payload.
toolbar.setDarkMode(true);
toolbar.setKeyboardInset(180);
toolbar.setFontScale(1.35);
capturedFrames.length = 0;
toolbar.setPreset("iphone-14");
assert.equal(capturedFrames.length, 1);
assert.equal(capturedFrames[0].len, 104, "kb>0 or fs!=1 must encode as 104B");
{
  const dv = new DataView(capturedFrames[0].bytes.buffer, capturedFrames[0].bytes.byteOffset, capturedFrames[0].len);
  assert.equal(dv.getInt32(28, true), 1, "darkMode preserved");
  assert.equal(dv.getFloat64(88, true), 180, "keyboardInset preserved");
  assert.equal(dv.getFloat64(96, true), 1.35, "fontScale preserved");
}

// Verify orientation flip swaps width/height and rotates safe areas losslessly (double flip restores).
const beforeFlip = toolbar.getEnv();
const flip1 = toolbar.toggleOrientation();
assert.equal(flip1.ok, true);
assert.equal(flip1.env.width, beforeFlip.height);
assert.equal(flip1.env.height, beforeFlip.width);
assert.equal(flip1.env.safeTop, 0);
assert.equal(flip1.env.safeLeft, 47);
assert.equal(flip1.env.safeBottom, 0);
assert.equal(flip1.env.safeRight, 34);
assert.equal(toolbar.getState().orientation, "landscape");
assert.equal(byId.get("basis-env-rotate").getAttribute("data-orientation"), "landscape");

const flip2 = toolbar.toggleOrientation();
assert.equal(flip2.ok, true);
assert.deepEqual(flip2.env, beforeFlip, "double orientation flip must restore exact portrait dimensions & safe areas");

// Negative control: unknown preset rejected without emitting frame.
capturedFrames.length = 0;
const badPreset = toolbar.setPreset("nonexistent-phone");
assert.equal(badPreset.ok, false);
assert.equal(capturedFrames.length, 0);

toolbar.dispose();
assert.equal(toolbar.getListenerCount(), 0);
assert.equal(host.dispose().ok, true);
console.log("    [PASS] M-02 1/4: 5 device presets, lossless orientation flip & 88B/104B EnvironmentChanged wire payloads verified.");
MJS
m02_env_passed=$((m02_env_passed + 1))

echo "==> [web_ui Q-02 M-02 2/4] Verifying Fit-to-Window decoupling, resize isolation (N-03) & scaled pointer/drag coords (R-04)..."
node --input-type=module - "$BASIS_ROOT" "$out_builtin/bundle.js" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [repoRoot, bundlePath] = process.argv.slice(2);
const webUiDir = path.join(repoRoot, "platforms/web_ui");
const toolbarMod = await import(pathToFileURL(path.join(webUiDir, "toolbar.js")).href);
const wireMod = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);
const mainMod = await import(pathToFileURL(path.join(webUiDir, "main.js")).href);

function createFullPreviewEnv(stageW, stageH) {
  const byId = new Map();
  const winListeners = new Map();
  const mqListeners = new Map();
  let rafId = 1;
  const rafQueue = new Map();
  const makeEl = (tag, id = "") => {
    const attrs = new Map();
    const listeners = new Map();
    const style = {};
    const children = [];
    const el = {
      tagName: tag.toUpperCase(),
      id,
      className: "",
      style,
      children,
      parentNode: null,
      hidden: false,
      checked: false,
      value: "",
      textContent: "",
      clientWidth: id === "basis-viewport-stage" ? stageW : (id === "basis-viewport" ? 390 : 0),
      clientHeight: id === "basis-viewport-stage" ? stageH : (id === "basis-viewport" ? 844 : 0),
      scrollLeft: 0, scrollTop: 0, scrollWidth: 0, scrollHeight: 0,
      setAttribute(k, v) { attrs.set(k, String(v)); },
      getAttribute(k) { return attrs.has(k) ? attrs.get(k) : null; },
      removeAttribute(k) { attrs.delete(k); },
      appendChild(c) { c.parentNode = el; children.push(c); return c; },
      removeChild(c) { const i = children.indexOf(c); if (i >= 0) children.splice(i, 1); c.parentNode = null; return c; },
      remove() { if (el.parentNode) el.parentNode.removeChild(el); },
      addEventListener(type, fn, capture = false) {
        const key = `${type}:${capture ? "c" : "b"}`;
        if (!listeners.has(key)) listeners.set(key, []);
        listeners.get(key).push(fn);
      },
      removeEventListener(type, fn, capture = false) {
        const key = `${type}:${capture ? "c" : "b"}`;
        const arr = listeners.get(key);
        if (!arr) return;
        const i = arr.indexOf(fn);
        if (i >= 0) arr.splice(i, 1);
      },
      dispatch(type, ev = {}) {
        const e = { target: el, defaultPrevented: false, preventDefault() { this.defaultPrevented = true; }, stopPropagation() {}, ...ev };
        for (const key of [`${type}:c`, `${type}:b`]) {
          for (const fn of (listeners.get(key) || []).slice()) fn(e);
        }
        return e;
      },
      getBoundingClientRect() {
        return {
          left: parseFloat(style.left || "0") || 0,
          top: parseFloat(style.top || "0") || 0,
          width: parseFloat(style.width || "0") || 0,
          height: parseFloat(style.height || "0") || 0,
        };
      },
      focus() { doc.activeElement = el; },
      blur() { if (doc.activeElement === el) doc.activeElement = null; },
      setSelectionRange() {},
    };
    if (id) byId.set(id, el);
    return el;
  };
  const doc = {
    body: makeEl("body"), head: makeEl("head"), activeElement: null,
    createElement: (tag) => makeEl(tag),
    getElementById: (id) => byId.get(id) || null,
    querySelectorAll: () => [],
    addEventListener() {}, removeEventListener() {},
  };
  for (const [tag, id] of [
    ["div", "basis-build-error"], ["span", "basis-build-error-loc"], ["div", "basis-build-error-msg"], ["pre", "basis-build-error-raw"],
    ["span", "basis-hmr-status"], ["input", "basis-hmr-preserve"], ["button", "basis-replay-step"], ["span", "basis-replay-count"],
    ["button", "basis-replay-reset"], ["button", "basis-replay-export"], ["button", "basis-replay-import"], ["input", "basis-replay-file"],
    ["select", "basis-env-preset"], ["button", "basis-env-rotate"], ["span", "basis-env-dimensions"], ["input", "basis-env-fit"],
    ["span", "basis-env-fit-scale"], ["button", "basis-env-dark"], ["input", "basis-env-safe-overlay"],
    ["input", "basis-safe-top"], ["input", "basis-safe-left"], ["input", "basis-safe-bottom"], ["input", "basis-safe-right"],
    ["input", "basis-env-keyboard"], ["span", "basis-env-keyboard-val"], ["button", "basis-env-keyboard-toggle"],
    ["input", "basis-env-font-scale"], ["span", "basis-env-font-scale-val"], ["button", "basis-env-font-100"], ["button", "basis-env-font-135"],
    ["div", "basis-viewport-stage"], ["div", "basis-viewport-scaler"], ["div", "basis-viewport-frame"], ["div", "basis-viewport"],
    ["div", "basis-safe-area-overlay"], ["div", "basis-keyboard-overlay"],
  ]) makeEl(tag, id);
  byId.get("basis-hmr-preserve").checked = true;
  byId.get("basis-env-fit").checked = true;
  const win = {
    document: doc,
    devicePixelRatio: 2,
    matchMedia: () => ({ matches: false, addEventListener: (t, fn) => { mqListeners.set(t, fn); } }),
    location: { reload() {} },
    addEventListener: (type, fn) => {
      if (!winListeners.has(type)) winListeners.set(type, []);
      winListeners.get(type).push(fn);
    },
    removeEventListener: (type, fn) => {
      const arr = winListeners.get(type);
      if (!arr) return;
      const i = arr.indexOf(fn);
      if (i >= 0) arr.splice(i, 1);
    },
    requestAnimationFrame: (cb) => { const id = rafId++; rafQueue.set(id, cb); return id; },
    cancelAnimationFrame: (id) => { rafQueue.delete(id); },
    drainRaf: () => { const cbs = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of cbs) cb(16); },
    EventSource: class { addEventListener() {} close() {} },
  };
  return { doc, byId, win, winListeners };
}

// Part A: Fit-to-Window scaling & window.resize isolation (N-03) via bootWebPreview.
const bundleCode = fs.readFileSync(bundlePath, "utf8");
const env = createFullPreviewEnv(600, 500);
const sandbox = {
  ...env.win,
  console, Uint8Array, Uint16Array, Uint32Array, Int8Array, Int16Array, Int32Array,
  Float32Array, Float64Array, DataView, ArrayBuffer, Math, Number, String, Boolean,
  Object, Array, Map, Set, JSON, Error, TypeError, RangeError, Date, Promise,
  setTimeout, clearTimeout,
};
sandbox.globalThis = sandbox;
sandbox.self = sandbox;
sandbox.window = sandbox;
vm.runInNewContext(bundleCode, sandbox, { filename: bundlePath });
const bridge = sandbox.__BASIS_UI_BRIDGE__;
assert.equal(bridge.selectRoot(1), 1);

const state = await mainMod.bootWebPreview(sandbox, {
  loadBundle: async () => bridge,
});
env.win.drainRaf();

const expectedFit = toolbarMod.computeFitScale(600, 500, 390, 844, 32);
assert(expectedFit < 0.6 && expectedFit > 0.5, `expected fitScale ~0.5545, got ${expectedFit}`);
assert.equal(state.toolbar.getVisualScale(), expectedFit);
assert.equal(env.byId.get("basis-viewport-frame").style.transform, `scale(${expectedFit})`);
assert.equal(env.byId.get("basis-viewport").style.width, "390px", "logical viewport width must stay untouched");
assert.equal(env.byId.get("basis-viewport").style.height, "844px", "logical viewport height must stay untouched");
assert.equal(state.host.getEnvironment().width, 390);
assert.equal(state.host.getEnvironment().height, 844);
assert.equal(state.host.getEnvironment().scale, 3, "logical scale must NOT change under fit scaling");

// Select Android + Dark + 1.35x, then trigger window.resize -> must ONLY adjust fitScale, ZERO env change!
state.toolbar.setPreset("android");
state.toolbar.setDarkMode(true);
state.toolbar.setFontScale(1.35);
env.win.drainRaf();
const eventsBeforeResize = state.replay.getSnapshot().eventCount;
const envBeforeResize = state.host.getEnvironment();
env.byId.get("basis-viewport-stage").clientWidth = 420;
env.byId.get("basis-viewport-stage").clientHeight = 440;
for (const fn of env.winListeners.get("resize") || []) fn();
env.win.drainRaf();
assert.equal(state.replay.getSnapshot().eventCount, eventsBeforeResize, "window.resize must NOT emit EnvironmentChanged in toolbar mode");
assert.deepEqual(state.host.getEnvironment(), envBeforeResize, "window.resize must preserve chosen preset/theme/fontScale");
assert.equal(state.toolbar.getVisualScale(), toolbarMod.computeFitScale(420, 440, 360, 800, 32));

// Turning Fit off restores visualScale to 1.0 without altering logical env.
state.toolbar.setFitToWindow(false);
assert.equal(state.toolbar.getVisualScale(), 1.0);
assert.equal(env.byId.get("basis-viewport-frame").style.transform, "none");
assert.deepEqual(state.host.getEnvironment(), envBeforeResize);
state.toolbar.dispose();
assert.equal(state.host.dispose().ok, true);

// Part B: Scaled coordinate conversion & drag thresholds/velocity in host.js (visualScale = 0.5).
const VISUAL_SCALE = 0.5;
const recEvents = [];
const mkBuf = (records) => {
  let payloadBytes = 0;
  for (const r of records) payloadBytes += r.byteLength;
  const totalBytes = 32 + payloadBytes;
  const u8 = new Uint8Array(totalBytes);
  const dv = new DataView(u8.buffer);
  dv.setUint32(0, wireMod.DOWNLINK_MAGIC, true);
  dv.setInt32(4, wireMod.PROTOCOL_VERSION, true);
  dv.setUint32(8, totalBytes, true);
  dv.setInt32(12, 1, true); // hostGen
  dv.setInt32(16, 1, true); // frameSeq
  dv.setInt32(20, 0, true); // baseSeq
  dv.setInt32(24, records.length, true); // opCount
  dv.setInt32(28, wireMod.FLAG_FULL_SYNC, true); // flags
  let off = 32;
  for (const r of records) {
    u8.set(r, off);
    off += r.byteLength;
  }
  return u8;
};
const recCreate = (id, kind) => {
  const b = new ArrayBuffer(16); const d = new DataView(b);
  d.setUint16(0, wireMod.DownlinkOp.CreateView, true); d.setUint16(2, 0, true); d.setInt32(4, 16, true);
  d.setInt32(8, id, true); d.setInt32(12, kind, true);
  return new Uint8Array(b);
};
const recInsert = (pid, cid, idx) => {
  const b = new ArrayBuffer(24); const d = new DataView(b);
  d.setUint16(0, wireMod.DownlinkOp.InsertChild, true); d.setUint16(2, 0, true); d.setInt32(4, 24, true);
  d.setInt32(8, pid, true); d.setInt32(12, cid, true); d.setInt32(16, idx, true);
  return new Uint8Array(b);
};
const recFrame = (id, x, y, w, h) => {
  const b = new ArrayBuffer(48); const d = new DataView(b);
  d.setUint16(0, wireMod.DownlinkOp.SetLayoutFrame, true); d.setUint16(2, 0, true); d.setInt32(4, 48, true);
  d.setInt32(8, id, true); d.setInt32(12, 0, true);
  d.setFloat64(16, x, true); d.setFloat64(24, y, true); d.setFloat64(32, w, true); d.setFloat64(40, h, true);
  return new Uint8Array(b);
};
const recBoxStyle = (id, flags) => {
  const b = new ArrayBuffer(56); const d = new DataView(b);
  d.setUint16(0, wireMod.DownlinkOp.SetBoxStyle, true); d.setUint16(2, 0, true); d.setInt32(4, 56, true);
  d.setInt32(8, id, true); d.setUint32(12, 0xffffffff, true); d.setUint32(16, 0, true); d.setInt32(20, 0, true);
  d.setFloat64(24, 0, true); d.setFloat64(32, 0, true); d.setFloat64(40, 1, true);
  d.setInt32(48, 0, true); d.setInt32(52, flags, true);
  return new Uint8Array(b);
};
const recNavProps = (id, activePageViewId, flags) => {
  const b = new ArrayBuffer(32); const d = new DataView(b);
  d.setUint16(0, wireMod.DownlinkOp.SetNavOverlayProps, true); d.setUint16(2, 0, true); d.setInt32(4, 32, true);
  d.setInt32(8, id, true); d.setInt32(12, activePageViewId, true); d.setInt32(16, 0, true);
  d.setInt32(20, flags, true); d.setFloat64(24, 0, true);
  return new Uint8Array(b);
};

const envB = createFullPreviewEnv(600, 500);
let frameApplyStatus = 0;
const syntheticBridge = {
  mount: () => 1,
  reconnect: () => 1,
  dispose: () => 1,
  enqueueEvent: (_inst, u8, len) => {
    const dv = new DataView(u8.buffer, u8.byteOffset, len);
    const viewId = dv.getInt32(20, true);
    const kind = dv.getInt32(24, true);
    const aux = dv.getInt32(28, true);
    if (kind === wireMod.UplinkKind.PointerDown || kind === wireMod.UplinkKind.PointerUp) {
      recEvents.push({ kind, viewId, x: dv.getFloat64(32, true), y: dv.getFloat64(40, true) });
    } else if (kind === wireMod.UplinkKind.NavTransaction) {
      recEvents.push({ kind, viewId, txId: dv.getInt32(32, true), phase: aux, progress: dv.getFloat64(40, true) });
    }
    return 1;
  },
  flush: () => {
    // Phase 1 (structural), then Phase 2 (properties).
    const frame = mkBuf([
      recCreate(1, wireMod.ViewKind.NavigationStack),
      recCreate(2, wireMod.ViewKind.Box),
      recCreate(3, wireMod.ViewKind.Box),
      recCreate(4, wireMod.ViewKind.BottomSheet),
      recInsert(0, 1, 0),
      recInsert(1, 2, 0),
      recInsert(1, 3, 1),
      recInsert(0, 4, 1),
      recFrame(1, 0, 0, 390, 844),
      recNavProps(1, 3, 0),
      recFrame(2, 50, 100, 200, 120),
      recBoxStyle(2, wireMod.BOX_STYLE_FLAG_POINTER_EVENTS),
      recFrame(3, 0, 0, 390, 844),
      recBoxStyle(3, 0),
      recFrame(4, 0, 444, 390, 400),
      recNavProps(4, 0, wireMod.NAV_FLAG_SHEET_OPEN),
    ]);
    frameApplyStatus = envB.win.__BASIS_WEB_HOST__.submit(frame, frame.byteLength);
    return 1;
  },
};
const hostB = hostMod.createBasisWebHost({
  container: envB.byId.get("basis-viewport"),
  doc: envB.doc,
  win: envB.win,
  getVisualScale: () => VISUAL_SCALE,
});
envB.win.__BASIS_WEB_HOST__ = hostB.adapter;
hostB.mount(syntheticBridge, { hostGen: 1, width: 390, height: 844, scale: 2 });
assert.equal(frameApplyStatus, 1, "synthetic wire frame must be accepted strictly");

// 1) Box PointerDown with scaled clientX/clientY + slightly rounded rect.width (0.25px drift)
const boxView = hostB.getView(2);
boxView.el.getBoundingClientRect = () => ({ left: 100, top: 50, width: 100.25, height: 60 });
boxView.el.dispatch("pointerdown", { clientX: 100 + 80 * (100.25 / 200), clientY: 50 + 40 * VISUAL_SCALE, target: boxView.el });
assert.equal(recEvents.length, 1);
assert(Math.abs(recEvents[0].x - 80) < 0.01, `expected logical x=80, got ${recEvents[0].x}`);
assert(Math.abs(recEvents[0].y - 40) < 0.01, `expected logical y=40, got ${recEvents[0].y}`);

// 2) Box PointerDown with offsetX/offsetY must NOT be double-scaled!
boxView.el.dispatch("pointerdown", { offsetX: 25, offsetY: 17, target: boxView.el });
assert.equal(recEvents.length, 2);
assert.equal(recEvents[1].x, 25, "offsetX must NOT be divided by visualScale");
assert.equal(recEvents[1].y, 17, "offsetY must NOT be divided by visualScale");

// 3) NavigationStack edge-swipe under visualScale=0.5:
//    logical x=40 (visual offset 20 <= 32) must NOT start a back-swipe!
const navView = hostB.getView(1);
navView.el.getBoundingClientRect = () => ({ left: 100, top: 50, width: 195, height: 422 });
recEvents.length = 0;
navView.el.dispatch("pointerdown", { clientX: 100 + 40 * VISUAL_SCALE, clientY: 200, pointerId: 7, timeStamp: 100, target: navView.el });
envB.byId.get("basis-viewport").dispatch("pointermove", { clientX: 100 + 240 * VISUAL_SCALE, clientY: 200, pointerId: 7, timeStamp: 200 });
envB.byId.get("basis-viewport").dispatch("pointerup", { clientX: 100 + 240 * VISUAL_SCALE, clientY: 200, pointerId: 7, timeStamp: 220 });
assert.equal(recEvents.filter((e) => e.kind === wireMod.UplinkKind.NavTransaction).length, 0, "logical x=40 must NOT falsely trigger edge-swipe under 0.5x scale");

//    logical x=12, drag right logical 200pt (visual 100px) -> progress 200/390 = 0.5128 >= 0.5 -> COMMIT!
recEvents.length = 0;
navView.el.dispatch("pointerdown", { clientX: 100 + 12 * VISUAL_SCALE, clientY: 200, pointerId: 8, timeStamp: 300, target: navView.el });
envB.byId.get("basis-viewport").dispatch("pointermove", { clientX: 100 + 212 * VISUAL_SCALE, clientY: 200, pointerId: 8, timeStamp: 600 });
envB.byId.get("basis-viewport").dispatch("pointerup", { clientX: 100 + 212 * VISUAL_SCALE, clientY: 200, pointerId: 8, timeStamp: 620 });
const navTx = recEvents.filter((e) => e.kind === wireMod.UplinkKind.NavTransaction && e.viewId === 1);
assert(navTx.some((e) => e.phase === wireMod.NavTransactionPhase.Commit), `scaled 200pt drag must commit NavStack (got ${JSON.stringify(navTx)})`);
const progEv = navTx.find((e) => e.phase === wireMod.NavTransactionPhase.Progress);
assert(progEv && Math.abs(progEv.progress - 200 / 390) < 0.01, `expected logical progress ~0.513, got ${JSON.stringify(progEv)}`);

// 4) BottomSheet drag down logical 200pt (visual 100px) on 400pt sheet -> progress 0.50 >= 0.45 -> COMMIT!
const sheetView = hostB.getView(4);
sheetView.el.getBoundingClientRect = () => ({ left: 100, top: 272, width: 195, height: 200 });
recEvents.length = 0;
sheetView.el.dispatch("pointerdown", { clientX: 150, clientY: 272 + 20 * VISUAL_SCALE, pointerId: 9, timeStamp: 700, target: sheetView.el });
envB.byId.get("basis-viewport").dispatch("pointermove", { clientX: 150, clientY: 272 + 220 * VISUAL_SCALE, pointerId: 9, timeStamp: 1000 });
envB.byId.get("basis-viewport").dispatch("pointerup", { clientX: 150, clientY: 272 + 220 * VISUAL_SCALE, pointerId: 9, timeStamp: 1020 });
const sheetTx = recEvents.filter((e) => e.kind === wireMod.UplinkKind.NavTransaction && e.viewId === 4);
assert(sheetTx.some((e) => e.phase === wireMod.NavTransactionPhase.Commit), `scaled 200pt sheet drag must commit (got ${JSON.stringify(sheetTx)})`);
const sheetProg = sheetTx.find((e) => e.phase === wireMod.NavTransactionPhase.Progress);
assert(sheetProg && Math.abs(sheetProg.progress - 0.5) < 0.01, `expected logical sheet progress 0.5, got ${JSON.stringify(sheetProg)}`);

assert.equal(hostB.dispose().ok, true);
console.log("    [PASS] M-02 2/4: Fit-to-Window decoupling, resize isolation (N-03) & 0.5x scaled pointer/drag/velocity coords verified.");
MJS
m02_env_passed=$((m02_env_passed + 1))

echo "==> [web_ui Q-02 M-02 3/4] Verifying Light/Dark + Alt+D guard, Safe Area overlay/clamping, Keyboard 300pt overlay & Font Scale clamping..."
node --input-type=module - "$BASIS_ROOT" <<'MJS'
import assert from "node:assert/strict";
import path from "node:path";
import { pathToFileURL } from "node:url";

const [repoRoot] = process.argv.slice(2);
const toolbarMod = await import(pathToFileURL(path.join(repoRoot, "platforms/web_ui/toolbar.js")).href);

const byId = new Map();
const winListeners = new Map();
const makeEl = (tag, id = "") => {
  const attrs = new Map();
  const listeners = new Map();
  const style = {};
  const children = [];
  const el = {
    tagName: tag.toUpperCase(), id, className: "", style, children, parentNode: null,
    hidden: false, checked: false, value: "", textContent: "", isContentEditable: false,
    setAttribute(k, v) { attrs.set(k, String(v)); },
    getAttribute(k) { return attrs.has(k) ? attrs.get(k) : null; },
    appendChild(c) { c.parentNode = el; children.push(c); return c; },
    addEventListener(t, fn) { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
    removeEventListener(t, fn) { const a = listeners.get(t); if (!a) return; const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); },
    dispatch(t, ev = {}) {
      const e = { target: el, defaultPrevented: false, preventDefault() { this.defaultPrevented = true; }, ...ev };
      for (const fn of (listeners.get(t) || []).slice()) fn(e);
      return e;
    },
  };
  if (id) byId.set(id, el);
  return el;
};
const doc = { body: makeEl("body"), activeElement: null, createElement: (t) => makeEl(t), getElementById: (id) => byId.get(id) || null };
const win = {
  addEventListener(t, fn) { if (!winListeners.has(t)) winListeners.set(t, []); winListeners.get(t).push(fn); },
  removeEventListener(t, fn) { const a = winListeners.get(t); if (!a) return; const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); },
  dispatchKey(ev) {
    const e = { defaultPrevented: false, preventDefault() { this.defaultPrevented = true; }, ...ev };
    for (const fn of (winListeners.get("keydown") || []).slice()) fn(e);
    return e;
  },
};
for (const [tag, id] of [
  ["select", "basis-env-preset"], ["button", "basis-env-rotate"], ["span", "basis-env-dimensions"],
  ["input", "basis-env-fit"], ["span", "basis-env-fit-scale"], ["button", "basis-env-dark"],
  ["input", "basis-env-safe-overlay"], ["input", "basis-safe-top"], ["input", "basis-safe-left"],
  ["input", "basis-safe-bottom"], ["input", "basis-safe-right"], ["input", "basis-env-keyboard"],
  ["span", "basis-env-keyboard-val"], ["button", "basis-env-keyboard-toggle"],
  ["input", "basis-env-font-scale"], ["span", "basis-env-font-scale-val"],
  ["button", "basis-env-font-100"], ["button", "basis-env-font-135"],
  ["div", "basis-viewport-stage"], ["div", "basis-viewport-scaler"], ["div", "basis-viewport-frame"],
  ["div", "basis-viewport"], ["div", "basis-safe-area-overlay"], ["div", "basis-keyboard-overlay"],
]) makeEl(tag, id);

const emitted = [];
const tb = toolbarMod.createPreviewToolbar({
  doc, win, presetId: "iphone-14",
  onEnvironmentChange: (e) => emitted.push(e),
});
tb.attach();

// Light/Dark button + Alt+D shortcut.
byId.get("basis-env-dark").dispatch("click");
assert.equal(tb.getEnv().darkMode, true);
assert.equal(byId.get("basis-env-dark").textContent, "Dark");
assert.equal(byId.get("basis-env-dark").getAttribute("aria-pressed"), "true");

const handled = win.dispatchKey({ key: "d", altKey: true, target: doc.body });
assert.equal(handled.defaultPrevented, true);
assert.equal(tb.getEnv().darkMode, false, "Alt+D outside editable must toggle theme");

// DEF-M02-01 regression: macOS Option+D dispatches { altKey: true, key: "∂", code: "KeyD" }.
const macHandled = win.dispatchKey({ key: "∂", code: "KeyD", altKey: true, target: doc.body });
assert.equal(macHandled.defaultPrevented, true, "macOS Option+D must call preventDefault()");
assert.equal(tb.getEnv().darkMode, true, "macOS Option+D must toggle darkMode");
const macHandledBack = win.dispatchKey({ key: "∂", code: "KeyD", altKey: true, target: doc.body });
assert.equal(macHandledBack.defaultPrevented, true);
assert.equal(tb.getEnv().darkMode, false, "macOS Option+D second press must toggle back to Light");

// Negative controls: Alt+D (incl. macOS Option+D) inside INPUT, TEXTAREA, SELECT, contenteditable or isComposing MUST be ignored.
const countBefore = emitted.length;
const ceEl = makeEl("div");
ceEl.isContentEditable = true;
const ceAttrEl = makeEl("div");
ceAttrEl.setAttribute("contenteditable", "true");
const shortcutVariants = [
  { key: "d", altKey: true },
  { key: "D", altKey: true },
  { key: "∂", code: "KeyD", altKey: true },
];
for (const focusTarget of [makeEl("input"), makeEl("textarea"), makeEl("select"), ceEl, ceAttrEl]) {
  for (const variant of shortcutVariants) {
    const ev = win.dispatchKey({ ...variant, target: focusTarget });
    assert.equal(ev.defaultPrevented, false, `Alt+D (${variant.key}) must be ignored in ${focusTarget.tagName}`);
    assert.equal(tb.getEnv().darkMode, false);
  }
}
for (const variant of shortcutVariants) {
  const compEv = win.dispatchKey({ ...variant, isComposing: true, target: doc.body });
  assert.equal(compEv.defaultPrevented, false, `Alt+D (${variant.key}) must be ignored during IME composition`);
  assert.equal(tb.getEnv().darkMode, false);
}
doc.activeElement = makeEl("input");
for (const variant of shortcutVariants) {
  win.dispatchKey({ ...variant, target: doc.body });
  assert.equal(tb.getEnv().darkMode, false, `Alt+D (${variant.key}) must check doc.activeElement as well`);
}
doc.activeElement = null;
assert.equal(emitted.length, countBefore, "ignored shortcuts must emit 0 frames");

// Safe area overlay toggle + 4-edge numeric clamping & rejection.
byId.get("basis-env-safe-overlay").checked = true;
byId.get("basis-env-safe-overlay").dispatch("change");
assert.equal(byId.get("basis-safe-area-overlay").hidden, false);
const topBar = byId.get("basis-safe-area-overlay").children.find((c) => c.getAttribute("data-safe-edge") === "top");
const botBar = byId.get("basis-safe-area-overlay").children.find((c) => c.getAttribute("data-safe-edge") === "bottom");
assert.equal(topBar.style.height, "47px");
assert.equal(botBar.style.height, "34px");

const negSafe = tb.setSafeArea({ safeTop: -15 });
assert.equal(negSafe.ok, true);
assert.equal(negSafe.env.safeTop, 0, "negative safeTop must be clamped to 0");
assert(negSafe.clampedFields.includes("safeTop"));
assert.equal(byId.get("basis-safe-top").value, "0", "input value must sync back after clamping");
assert.equal(topBar.hidden, true);

const emBeforeBadSafe = emitted.length;
const nanSafe = tb.setSafeArea({ safeLeft: "abc" });
assert.equal(nanSafe.ok, false, "non-numeric safeLeft must be rejected");
assert.equal(emitted.length, emBeforeBadSafe, "rejected safeLeft must emit 0 frames");

// Keyboard inset slider (0..360), quick 300pt toggle & overlay sync + clamping/rejection.
byId.get("basis-env-keyboard-toggle").dispatch("click");
assert.equal(tb.getEnv().keyboardInset, 300);
assert.equal(byId.get("basis-keyboard-overlay").hidden, false);
assert.equal(byId.get("basis-keyboard-overlay").style.height, "300px");
assert.equal(byId.get("basis-keyboard-overlay").getAttribute("data-inset"), "300");
assert.equal(byId.get("basis-env-keyboard-val").textContent, "300pt");

const overKb = tb.setKeyboardInset(999);
assert.equal(overKb.env.keyboardInset, 360, "keyboardInset > 360 must be clamped to 360");
const underKb = tb.setKeyboardInset(-40);
assert.equal(underKb.env.keyboardInset, 0, "keyboardInset < 0 must be clamped to 0");
assert.equal(byId.get("basis-keyboard-overlay").hidden, true);
const badKb = tb.setKeyboardInset(NaN);
assert.equal(badKb.ok, false);

// Font scale slider (0.85..2.0) + 1.0x / 1.35x quick buttons + clamping/rejection.
byId.get("basis-env-font-135").dispatch("click");
assert.equal(tb.getEnv().fontScale, 1.35);
assert.equal(byId.get("basis-env-font-scale-val").textContent, "1.35x");
assert.equal(byId.get("basis-env-font-135").getAttribute("aria-pressed"), "true");
byId.get("basis-env-font-100").dispatch("click");
assert.equal(tb.getEnv().fontScale, 1.0);
assert.equal(tb.setFontScale(0.4).env.fontScale, 0.85, "fontScale < 0.85 clamped to 0.85");
assert.equal(tb.setFontScale(4.5).env.fontScale, 2.0, "fontScale > 2.0 clamped to 2.0");
assert.equal(tb.setFontScale(Infinity).ok, false, "Infinity fontScale rejected");

tb.dispose();
assert.equal(tb.getListenerCount(), 0, "toolbar.dispose must remove all listeners");
console.log("    [PASS] M-02 3/4: Dark+Alt+D focus guard, Safe Area overlay/clamping, Keyboard 300pt overlay & Font Scale clamping verified.");
MJS
m02_env_passed=$((m02_env_passed + 1))

echo "==> [web_ui Q-02 M-02 4/4] Verifying combined live --watch HMR replay (iPhone 16 Pro + Dark + 1.35x + KB 300pt + BottomSheet + input)..."
m02_hmr_mod="$ext_root/m02_env_hmr_mod"
mkdir -p "$m02_hmr_mod/src/pages"
cat > "$m02_hmr_mod/moon.mod" <<'EOF'
name = "acme/hmr_env_preview"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/layout@0.1.0",
}
EOF
cat > "$m02_hmr_mod/src/pages/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/layout",
}
EOF
cat > "$m02_hmr_mod/src/pages/root.mbt" <<'EOF'
///|
pub fn hmr_env_root(ctx : @ui.ViewCtx) -> Unit {
  let sheet = @ui.BottomSheetController::new()
  let note = ctx.atom("")
  @ui.stack(ctx)
  ..style(
    @layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)),
  )
  ..a11y(label="HMR Root Stack")
  ..children(sctx => {
    @ui.column(sctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.percent(1.0), @layout.percent(1.0))
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
    )
    ..bind_background(() => {
      if sctx.dark_mode() {
        @ui.Color::rgb(0x0f, 0x17, 0x2a)
      } else {
        @ui.Color::rgb(0xf8, 0xfa, 0xfc)
      }
    })
    ..children(c => {
      @ui.static_text(c, "Sheet Style V1")
      ..font_size(18.0)
      ..a11y(label="HMR Title")
      .mount()
      @ui.box(c)
      ..style(@layout.flex_column().with_size(@layout.px(200.0), @layout.px(64.0)))
      ..corner_radius(8.0)
      ..background(@ui.Color::rgb(0x25, 0x63, 0xeb))
      ..a11y(label="Styled Card")
      .mount()
      @ui.static_button(c, "Open HMR Sheet")
      ..style(@layout.flex_row().with_size(@layout.px(200.0), @layout.px(48.0)))
      ..a11y(label="Open HMR Sheet")
      ..on_press(() => {
        let opened = sheet.open(key="hmr_env_sheet", sh => {
          @ui.column(sh)
          ..style(
            @layout.flex_column()
            .with_size(@layout.percent(1.0), @layout.percent(1.0))
            .with_padding(@layout.edges_uniform(16.0))
            .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
          )
          ..background(@ui.Color::rgb(255, 255, 255))
          ..children(sc => {
            @ui.static_text(sc, "Inside Sheet")
            ..font_size(16.0)
            .mount()
            @ui.text_field(sc)
            ..style(@layout.flex_row().with_size(@layout.px(260.0), @layout.px(44.0)))
            ..value("")
            ..placeholder("Type note")
            ..on_change(v => note.set(v))
            ..a11y(label="Sheet Note Input")
            .mount()
            @ui.text(sc, () => "Mirror: " + note.get())
            ..a11y(label="Sheet Note Mirror")
            .mount()
          })
          .mount()
        })
        let _ = opened
      })
      .mount()
    })
    .mount()
    @ui.bottom_sheet(sctx, controller=sheet)
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(
        @layout.DimensionEdges::new(
          @layout.px(200.0),
          @layout.px(0.0),
          @layout.px(0.0),
          @layout.px(0.0),
        ),
      ),
    )
    ..a11y(label="HMR Sheet")
    .mount()
  })
  .mount()
}
EOF
m02_log="$ext_root/m02_hmr_serve.log"
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$m02_hmr_mod" \
  --entry-pkg "acme/hmr_env_preview/pages" \
  --entry-fn "hmr_env_root" \
  --port 0 \
  --watch >"$m02_log" 2>&1 &
m02_hmr_pid=$!
bg_pids+=("$m02_hmr_pid")
m02_port=""
for _ in $(seq 1 120); do
  if ! kill -0 "$m02_hmr_pid" 2>/dev/null; then
    echo "error: m02 HMR watch server exited early" >&2
    cat "$m02_log" >&2
    exit 1
  fi
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m02_log" >/dev/null 2>&1; then
    m02_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m02_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.05
done
[[ -n "$m02_port" && "$m02_port" -gt 0 ]] || { echo "error: m02 HMR watch server failed to bind" >&2; cat "$m02_log" >&2; exit 1; }

node --input-type=module - "$BASIS_ROOT" "http://127.0.0.1:${m02_port}" "$m02_hmr_mod/src/pages/root.mbt" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [repoRoot, baseUrl, rootMbtPath] = process.argv.slice(2);
const mainMod = await import(pathToFileURL(path.join(repoRoot, "platforms/web_ui/main.js")).href);

function fetchText(url) {
  return new Promise((resolve, reject) => {
    http.get(url, (res) => {
      let body = "";
      res.setEncoding("utf8");
      res.on("data", (chunk) => { body += chunk; });
      res.on("end", () => resolve({ status: res.statusCode, body }));
    }).on("error", reject);
  });
}

function openSse(url) {
  const queue = [];
  const waiters = [];
  let req = null;
  let closed = false;
  const push = (item) => {
    if (waiters.length > 0) waiters.shift()(item);
    else queue.push(item);
  };
  req = http.get(url, (res) => {
    let buf = "";
    res.setEncoding("utf8");
    res.on("data", (chunk) => {
      buf += chunk;
      let idx;
      while ((idx = buf.indexOf("\n\n")) >= 0) {
        const block = buf.slice(0, idx);
        buf = buf.slice(idx + 2);
        let evName = "message";
        const dataLines = [];
        for (const line of block.split("\n")) {
          if (line.startsWith("event:")) evName = line.slice(6).trim();
          else if (line.startsWith("data:")) dataLines.push(line.slice(5).trim());
        }
        if (dataLines.length > 0) {
          let parsed = dataLines.join("\n");
          try { parsed = JSON.parse(parsed); } catch {}
          push({ event: evName, data: parsed });
        }
      }
    });
  });
  req.on("error", () => {});
  return {
    async next(predicate, label, timeoutMs = 20000) {
      const deadline = Date.now() + timeoutMs;
      while (!closed) {
        for (let i = 0; i < queue.length; i++) {
          if (predicate(queue[i])) return queue.splice(i, 1)[0];
        }
        const rem = deadline - Date.now();
        if (rem <= 0) throw new Error(`SSE timeout waiting for ${label}`);
        const item = await new Promise((resolve, reject) => {
          const timer = setTimeout(() => reject(new Error(`SSE timeout waiting for ${label}`)), rem);
          waiters.push((v) => { clearTimeout(timer); resolve(v); });
        });
        if (predicate(item)) return item;
      }
      throw new Error(`SSE closed while waiting for ${label}`);
    },
    close() { closed = true; if (req) req.destroy(); },
  };
}

const byId = new Map();
const winListeners = new Map();
let rafId = 1;
const rafQueue = new Map();
let fullReloadCount = 0;
const makeEl = (tag, id = "") => {
  const attrs = new Map();
  const listeners = new Map();
  const style = {};
  const children = [];
  const el = {
    tagName: tag.toUpperCase(), id, className: "", style, children, parentNode: null,
    hidden: false, checked: false, value: "", textContent: "",
    clientWidth: id === "basis-viewport-stage" ? 640 : (id === "basis-viewport" ? 390 : 0),
    clientHeight: id === "basis-viewport-stage" ? 620 : (id === "basis-viewport" ? 844 : 0),
    scrollLeft: 0, scrollTop: 0, scrollWidth: 0, scrollHeight: 0,
    setAttribute(k, v) { attrs.set(k, String(v)); },
    getAttribute(k) { return attrs.has(k) ? attrs.get(k) : null; },
    removeAttribute(k) { attrs.delete(k); },
    appendChild(c) { c.parentNode = el; children.push(c); return c; },
    removeChild(c) { const i = children.indexOf(c); if (i >= 0) children.splice(i, 1); c.parentNode = null; return c; },
    remove() { if (el.parentNode) el.parentNode.removeChild(el); },
    addEventListener(type, fn, capture = false) {
      const key = `${type}:${capture ? "c" : "b"}`;
      if (!listeners.has(key)) listeners.set(key, []);
      listeners.get(key).push(fn);
    },
    removeEventListener(type, fn, capture = false) {
      const key = `${type}:${capture ? "c" : "b"}`;
      const arr = listeners.get(key);
      if (!arr) return;
      const i = arr.indexOf(fn);
      if (i >= 0) arr.splice(i, 1);
    },
    dispatch(type, ev = {}) {
      const e = { target: el, defaultPrevented: false, preventDefault() { this.defaultPrevented = true; }, stopPropagation() {}, ...ev };
      for (const key of [`${type}:c`, `${type}:b`]) {
        for (const fn of (listeners.get(key) || []).slice()) fn(e);
      }
      return e;
    },
    getBoundingClientRect() {
      return { left: parseFloat(style.left || "0") || 0, top: parseFloat(style.top || "0") || 0, width: parseFloat(style.width || "0") || 0, height: parseFloat(style.height || "0") || 0 };
    },
    focus() { doc.activeElement = el; },
    blur() { if (doc.activeElement === el) doc.activeElement = null; },
    setSelectionRange() {},
  };
  if (id) byId.set(id, el);
  return el;
};
const doc = {
  body: makeEl("body"), head: makeEl("head"), activeElement: null,
  createElement: (t) => makeEl(t), getElementById: (id) => byId.get(id) || null,
  querySelectorAll: () => [], addEventListener() {}, removeEventListener() {},
};
for (const [tag, id] of [
  ["div", "basis-build-error"], ["span", "basis-build-error-loc"], ["div", "basis-build-error-msg"], ["pre", "basis-build-error-raw"],
  ["span", "basis-hmr-status"], ["input", "basis-hmr-preserve"], ["button", "basis-replay-step"], ["span", "basis-replay-count"],
  ["button", "basis-replay-reset"], ["button", "basis-replay-export"], ["button", "basis-replay-import"], ["input", "basis-replay-file"],
  ["select", "basis-env-preset"], ["button", "basis-env-rotate"], ["span", "basis-env-dimensions"], ["input", "basis-env-fit"],
  ["span", "basis-env-fit-scale"], ["button", "basis-env-dark"], ["input", "basis-env-safe-overlay"],
  ["input", "basis-safe-top"], ["input", "basis-safe-left"], ["input", "basis-safe-bottom"], ["input", "basis-safe-right"],
  ["input", "basis-env-keyboard"], ["span", "basis-env-keyboard-val"], ["button", "basis-env-keyboard-toggle"],
  ["input", "basis-env-font-scale"], ["span", "basis-env-font-scale-val"], ["button", "basis-env-font-100"], ["button", "basis-env-font-135"],
  ["div", "basis-viewport-stage"], ["div", "basis-viewport-scaler"], ["div", "basis-viewport-frame"], ["div", "basis-viewport"],
  ["div", "basis-safe-area-overlay"], ["div", "basis-keyboard-overlay"],
]) makeEl(tag, id);
byId.get("basis-hmr-preserve").checked = true;
byId.get("basis-env-fit").checked = true;

const sandbox = {
  console, Uint8Array, Uint16Array, Uint32Array, Int8Array, Int16Array, Int32Array,
  Float32Array, Float64Array, DataView, ArrayBuffer, Math, Number, String, Boolean,
  Object, Array, Map, Set, JSON, Error, TypeError, RangeError, Date, Promise,
  setTimeout, clearTimeout,
  document: doc,
  devicePixelRatio: 2,
  location: { reload: () => { fullReloadCount += 1; } },
  matchMedia: () => ({ matches: false, addEventListener() {} }),
  EventSource: class { addEventListener() {} close() {} },
  addEventListener: (t, fn) => { if (!winListeners.has(t)) winListeners.set(t, []); winListeners.get(t).push(fn); },
  removeEventListener: (t, fn) => { const a = winListeners.get(t); if (!a) return; const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); },
  requestAnimationFrame: (cb) => { const id = rafId++; rafQueue.set(id, cb); return id; },
  cancelAnimationFrame: (id) => { rafQueue.delete(id); },
};
sandbox.globalThis = sandbox; sandbox.self = sandbox; sandbox.window = sandbox;
const drainRaf = () => { const cbs = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of cbs) cb(16); };

const loadBundle = async (url) => {
  const res = await fetchText(`${baseUrl}${url}`);
  assert.equal(res.status, 200);
  vm.runInNewContext(res.body, sandbox, { filename: url });
  return sandbox.__BASIS_UI_BRIDGE__;
};

const sse = openSse(`${baseUrl}/__events`);
try {
  const state = await mainMod.bootWebPreview(sandbox, { loadBundle });
  drainRaf();

  // Drive full M-02 environment + M-01 interaction state.
  state.toolbar.setPreset("iphone-16-pro");
  state.toolbar.setDarkMode(true);
  state.toolbar.setFontScale(1.35);
  state.toolbar.toggleQuickKeyboard();
  drainRaf();

  const openBtn = state.host.findByLabel("Open HMR Sheet");
  assert(openBtn);
  openBtn.el.dispatch("click");
  drainRaf();

  const input = state.host.findByLabel("Sheet Note Input");
  assert(input);
  input.el.value = "Combo HMR Note!";
  input.el.dispatch("input");
  drainRaf();

  // Modify external MoonBit source -> trigger live --watch SSE reload.
  const v1Mbt = fs.readFileSync(rootMbtPath, "utf8");
  const v2Mbt = v1Mbt
    .replace("Sheet Style V1", "Sheet Style M02-V2")
    .replace("corner_radius(8.0)", "corner_radius(22.0)")
    .replace("@ui.Color::rgb(0x25, 0x63, 0xeb)", "@ui.Color::rgb(0x10, 0xb9, 0x81)");
  assert(v2Mbt !== v1Mbt);
  fs.writeFileSync(rootMbtPath, v2Mbt);

  const reloadV2 = await sse.next((e) => e.event === "reload", "M-02 combo HMR reload");
  assert.equal(reloadV2.data.kind, "bundle");
  const hmrRes = await state.hotReload(reloadV2.data);
  drainRaf();

  assert.equal(fullReloadCount, 0, "combo HMR must not trigger location.reload()");
  assert.equal(hmrRes.disposeResult.ok, true);
  assert.equal(hmrRes.replayResult.ok, true);

  const envAfter = state.host.getEnvironment();
  assert.equal(envAfter.width, 393);
  assert.equal(envAfter.height, 852);
  assert.equal(envAfter.safeTop, 59);
  assert.equal(envAfter.darkMode, true);
  assert.equal(envAfter.fontScale, 1.35);
  assert.equal(envAfter.keyboardInset, 300);

  // Verify toolbar DOM & keyboard overlay stayed synced after replay.
  assert.equal(byId.get("basis-env-preset").value, "iphone-16-pro");
  assert.equal(byId.get("basis-env-dark").getAttribute("aria-pressed"), "true");
  assert.equal(byId.get("basis-env-font-scale-val").textContent, "1.35x");
  assert.equal(byId.get("basis-keyboard-overlay").hidden, false);
  assert.equal(byId.get("basis-keyboard-overlay").style.height, "300px");

  // Verify BottomSheet, typed text & new V2 styles survived HMR.
  assert.equal(state.host.findByLabel("HMR Title").el.textContent, "Sheet Style M02-V2");
  assert.equal(state.host.findByLabel("Styled Card").el.style.borderRadius, "22px");
  assert.equal(state.host.findByLabel("Sheet Note Input").el.value, "Combo HMR Note!");
  assert.equal(state.host.findByLabel("Sheet Note Mirror").el.textContent, "Mirror: Combo HMR Note!");

  // Trigger resize after HMR -> must preserve all combo state!
  byId.get("basis-viewport-stage").clientWidth = 500;
  for (const fn of winListeners.get("resize") || []) fn();
  assert.equal(state.host.getEnvironment().darkMode, true);
  assert.equal(state.host.getEnvironment().fontScale, 1.35);
  assert.equal(state.host.getEnvironment().keyboardInset, 300);

  // DEF-M02-02 regression: multi-env trace Step & Reset must keep host, toolbar, viewport, frame & overlays 100% synced!
  const assertEnvSynced = (label) => {
    const hEnv = state.host.getEnvironment();
    const tEnv = state.toolbar.getEnv();
    assert.deepEqual(tEnv, hEnv, `${label}: toolbar.getEnv() must match host.getEnvironment()`);
    assert.equal(byId.get("basis-viewport").style.width, `${hEnv.width}px`, `${label}: viewport width`);
    assert.equal(byId.get("basis-viewport").style.height, `${hEnv.height}px`, `${label}: viewport height`);
    assert.equal(byId.get("basis-viewport-frame").style.width, `${hEnv.width}px`, `${label}: frame width`);
    assert.equal(byId.get("basis-viewport-frame").style.height, `${hEnv.height}px`, `${label}: frame height`);
    assert.equal(byId.get("basis-env-dark").getAttribute("aria-pressed"), hEnv.darkMode ? "true" : "false", `${label}: dark button`);
    assert.equal(byId.get("basis-env-dark").textContent, hEnv.darkMode ? "Dark" : "Light", `${label}: dark button text`);
    assert.equal(byId.get("basis-safe-top").value, String(hEnv.safeTop), `${label}: safeTop input`);
    assert.equal(byId.get("basis-safe-bottom").value, String(hEnv.safeBottom), `${label}: safeBottom input`);
    const safeTopBar = byId.get("basis-safe-area-overlay").children.find((c) => c.getAttribute("data-safe-edge") === "top");
    if (safeTopBar) {
      assert.equal(safeTopBar.style.height, `${hEnv.safeTop}px`, `${label}: safeTop overlay height`);
    }
    assert.equal(byId.get("basis-keyboard-overlay").hidden, hEnv.keyboardInset <= 0, `${label}: kb overlay visibility`);
    assert.equal(byId.get("basis-keyboard-overlay").style.height, `${hEnv.keyboardInset}px`, `${label}: kb overlay height`);
    assert.equal(byId.get("basis-env-font-scale-val").textContent, `${hEnv.fontScale.toFixed(2).replace(/0$/, "")}x`, `${label}: font readout`);
  };
  const stepTraceJson = JSON.stringify({
    schema: "basis-web-trace/v1",
    version: 1,
    initialEnv: { width: 390, height: 844, scale: 3, darkMode: false, safeTop: 47, safeLeft: 0, safeBottom: 34, safeRight: 0, keyboardInset: 0, fontScale: 1.0 },
    events: [
      { kind: 7, kindName: "EnvironmentChanged", viewId: 0, viewKind: 0, a11yLabel: "", payload: { width: 375, height: 667, scale: 2, darkMode: false, safeTop: 20, safeLeft: 0, safeBottom: 0, safeRight: 0, keyboardInset: 0, fontScale: 1.0 } },
      { kind: 1, kindName: "Press", viewId: state.host.findByLabel("Open HMR Sheet").viewId, viewKind: 6, a11yLabel: "Open HMR Sheet", payload: {} },
      { kind: 7, kindName: "EnvironmentChanged", viewId: 0, viewKind: 0, a11yLabel: "", payload: { width: 393, height: 852, scale: 3, darkMode: true, safeTop: 59, safeLeft: 0, safeBottom: 34, safeRight: 0, keyboardInset: 300, fontScale: 1.35 } },
    ],
  });
  const impRes = state.importTraceAndReplay(stepTraceJson);
  assert.equal(impRes.ok, true);
  assertEnvSynced("after importTraceAndReplay");
  // Click Step -> restarts to initialEnv and applies event 0 (iPhone SE 375x667 Light kb=0).
  byId.get("basis-replay-step").dispatch("click");
  assert.equal(state.host.getEnvironment().width, 375);
  assert.equal(state.host.getEnvironment().darkMode, false);
  assert.equal(state.host.getEnvironment().keyboardInset, 0);
  assert.equal(byId.get("basis-env-preset").value, "iphone-se");
  assertEnvSynced("after Step to iPhone SE");
  // Click Step again twice -> step through Press and back to iPhone 16 Pro Dark kb=300!
  byId.get("basis-replay-step").dispatch("click");
  assertEnvSynced("after Step 2 (Press)");
  byId.get("basis-replay-step").dispatch("click");
  assert.equal(state.host.getEnvironment().width, 393);
  assert.equal(state.host.getEnvironment().darkMode, true);
  assert.equal(state.host.getEnvironment().keyboardInset, 300);
  assert.equal(byId.get("basis-env-preset").value, "iphone-16-pro");
  assertEnvSynced("after Step 3 (back to iPhone 16 Pro Dark kb=300)");
  // Click Reset -> single authoritative path keeps host, toolbar, frame & overlays identical.
  byId.get("basis-replay-reset").dispatch("click");
  assertEnvSynced("after Reset click");

  state.toolbar.dispose();
  assert.equal(state.host.dispose().ok, true);
  console.log("    [PASS] M-02 4/4: Combined live --watch HMR (iPhone 16 Pro + Dark + 1.35x + KB 300pt + BottomSheet + input + V2 style) & Step/Reset sync verified.");
} finally {
  sse.close();
}
MJS
kill -TERM "$m02_hmr_pid" 2>/dev/null || true
wait "$m02_hmr_pid" 2>/dev/null || true
m02_env_passed=$((m02_env_passed + 1))

m03_inspector_passed=0
m03_inspector_failed=0
m03_inspector_unknown=0

echo "==> [web_ui Q-02 M-03 1/3] Verifying Inspect box model, parent/sibling rulers, ScrollView offset, 0.5x pick, dual color formats, tree search, click blocking & zero leak..."
node --input-type=module - "$BASIS_ROOT" <<'MJS'
import assert from "node:assert/strict";
import path from "node:path";
import { pathToFileURL } from "node:url";

const basisRoot = process.argv[2];
const wire = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/wire.js")).href);
const insp = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/inspector.js")).href);

const makeEl = (tag, id = "") => {
  const attrs = new Map();
  const listeners = new Map();
  const classes = new Set();
  const style = {};
  const el = {
    tagName: tag.toUpperCase(),
    id,
    style,
    value: "",
    textContent: "",
    hidden: false,
    scrollLeft: 0,
    scrollTop: 0,
    children: [],
    parentNode: null,
    className: "",
    classList: {
      add: (...names) => { for (const n of names) if (n) classes.add(n); },
      remove: (...names) => { for (const n of names) classes.delete(n); },
      contains: (n) => classes.has(n),
    },
    setAttribute(k, v) { attrs.set(k, String(v)); },
    getAttribute(k) { return attrs.get(k) ?? null; },
    removeAttribute(k) { attrs.delete(k); },
    appendChild(child) { child.parentNode = el; el.children.push(child); return child; },
    removeChild(child) { const i = el.children.indexOf(child); if (i >= 0) el.children.splice(i, 1); child.parentNode = null; return child; },
    addEventListener(type, fn) { if (!listeners.has(type)) listeners.set(type, []); listeners.get(type).push(fn); },
    removeEventListener(type, fn) {
      const a = listeners.get(type);
      if (!a) return;
      const i = a.indexOf(fn);
      if (i >= 0) a.splice(i, 1);
    },
    getListenerCount() {
      let n = 0;
      for (const a of listeners.values()) n += a.length;
      return n;
    },
    dispatch(type, extra = {}) {
      let prevented = false;
      let stopped = false;
      const ev = {
        type, target: el, currentTarget: el,
        preventDefault() { prevented = true; },
        stopPropagation() { stopped = true; },
        ...extra,
      };
      for (const fn of (listeners.get(type) || []).slice()) fn(ev);
      return { ev, prevented, stopped };
    },
    getBoundingClientRect() {
      return { left: 100, top: 80, width: 195, height: 422 };
    },
  };
  if (id) byId.set(id, el);
  return el;
};

const byId = new Map();
const doc = {
  createElement: (t) => makeEl(t),
  getElementById: (id) => byId.get(id) || null,
};
for (const [tag, id] of [
  ["button", "basis-inspect-toggle"], ["button", "basis-audit-toggle"], ["span", "basis-audit-count"],
  ["aside", "basis-inspector-panel"], ["button", "basis-inspector-tab-inspect"], ["button", "basis-inspector-tab-audit"],
  ["button", "basis-inspector-close"], ["div", "basis-inspector-pane-inspect"], ["div", "basis-inspector-pane-audit"],
  ["input", "basis-tree-search"], ["button", "basis-tree-expand-all"], ["button", "basis-tree-collapse-all"],
  ["div", "basis-inspector-tree"], ["div", "basis-inspector-detail"],
  ["div", "basis-audit-summary"], ["div", "basis-audit-list"],
  ["div", "basis-viewport"], ["div", "basis-audit-overlay"], ["div", "basis-inspector-overlay"],
]) makeEl(tag, id);

// Dual color format assertions (opaque + translucent + transparent).
const opaque = insp.formatDualColor(0x2563ebff);
assert.equal(opaque.hex, "#2563EB");
assert.equal(opaque.moonbit, "Color::rgb(0x25, 0x63, 0xEB)");
const translucent = insp.formatDualColor(0x10b98180);
assert.equal(translucent.hex, "#10B98180");
assert.equal(translucent.moonbit, "Color::rgba(0x10, 0xB9, 0x81, 0x80)");
const transparent = insp.formatDualColor(0x00000000);
assert.equal(transparent.hex, "#00000000");
assert.equal(transparent.moonbit, "Color::rgba(0x00, 0x00, 0x00, 0x00)");

// Build deterministic synthetic host with nested ScrollView & sibling layout.
const shapedMap = new Map([
  [1, { fontSize: 16, fontWeight: 700, maxLines: 2, ellipsis: true, truncated: false, width: 140, height: 22, lines: ["Card Title"] }],
]);
const scrollEl = makeEl("div");
scrollEl.scrollTop = 40;
scrollEl.scrollLeft = 0;

const viewMap = new Map([
  [1, {
    viewId: 1, kind: wire.ViewKind.Column, parentId: 0, children: [2], detached: false,
    x: 0, y: 0, width: 390, height: 844,
    bgRgba: 0xffffffff, borderRgba: 0, borderWidth: 0, cornerRadius: 0, opacity: 1,
    a11yRole: 1, a11yLabel: "Root Column", pointerEvents: false, clipsToBounds: false, a11yIsolated: false,
    hasShapedText: false, shapedTextId: 0, text: "", textRgba: 0, fontSize: 14, el: makeEl("div"),
  }],
  [2, {
    viewId: 2, kind: wire.ViewKind.ScrollView, parentId: 1, children: [3, 4], detached: false,
    x: 0, y: 50, width: 390, height: 600,
    bgRgba: 0xf8fafcff, borderRgba: 0, borderWidth: 0, cornerRadius: 0, opacity: 1,
    a11yRole: 7, a11yLabel: "Main Scroll", pointerEvents: false, clipsToBounds: true, a11yIsolated: false,
    hasShapedText: false, shapedTextId: 0, text: "", textRgba: 0, fontSize: 14, el: scrollEl,
  }],
  [3, {
    viewId: 3, kind: wire.ViewKind.Box, parentId: 2, children: [5], detached: false,
    x: 20, y: 60, width: 200, height: 100,
    bgRgba: 0x2563ebff, borderRgba: 0x10b98180, borderWidth: 2, cornerRadius: 14, opacity: 0.9,
    a11yRole: 1, a11yLabel: "Primary Card", pointerEvents: false, clipsToBounds: false, a11yIsolated: false,
    hasShapedText: false, shapedTextId: 0, text: "", textRgba: 0, fontSize: 14, el: makeEl("div"),
  }],
  [4, {
    viewId: 4, kind: wire.ViewKind.Button, parentId: 2, children: [], detached: false,
    x: 20, y: 176, width: 200, height: 48,
    bgRgba: 0x0f172aff, borderRgba: 0, borderWidth: 0, cornerRadius: 10, opacity: 1,
    a11yRole: 3, a11yLabel: "Submit Action", pointerEvents: true, clipsToBounds: false, a11yIsolated: false,
    hasShapedText: false, shapedTextId: 0, text: "", textRgba: 0, fontSize: 14, el: makeEl("button"),
  }],
  [5, {
    viewId: 5, kind: wire.ViewKind.Text, parentId: 3, children: [], detached: false,
    x: 16, y: 12, width: 160, height: 24,
    bgRgba: 0x00000000, borderRgba: 0, borderWidth: 0, cornerRadius: 0, opacity: 1,
    a11yRole: 2, a11yLabel: "Card Heading", pointerEvents: false, clipsToBounds: false, a11yIsolated: false,
    hasShapedText: true, shapedTextId: 1, text: "Card Title", textRgba: 0xffffffff, fontSize: 16, el: makeEl("div"),
  }],
]);
const mockHost = {
  getRootChildren: () => [1],
  getView: (id) => viewMap.get(id) || null,
  getViews: () => Array.from(viewMap.values()),
  getEnvironment: () => ({ width: 390, height: 844, scale: 3, darkMode: false }),
  measurer: { get: (id) => shapedMap.get(id) || null },
};

let visualScale = 0.5;
let businessClicks = 0;
let copiedValues = [];
let layoutToggleCalls = 0;
const inspector = insp.createInspectorController({
  doc,
  win: { setTimeout, clearTimeout },
  getHost: () => mockHost,
  getEnv: () => mockHost.getEnvironment(),
  getVisualScale: () => visualScale,
  onLayoutChange: () => { layoutToggleCalls += 1; },
  clipboardWrite: async (t) => { copiedValues.push(t); return true; },
});
inspector.attach();

// Initially disabled: overlay has 0 listeners and business clicks pass through.
assert.equal(inspector.isInspectEnabled(), false);
assert.equal(inspector.getState().overlayListenerCount, 0);
byId.get("basis-inspector-overlay").hidden && (businessClicks += 1);
assert.equal(businessClicks, 1);

// Enable Inspect mode.
inspector.setInspectEnabled(true);
assert.equal(inspector.isInspectEnabled(), true);
assert.equal(layoutToggleCalls, 1);
assert.equal(byId.get("basis-inspector-overlay").hidden, false);
assert(inspector.getState().overlayListenerCount > 0);

// ScrollView offset check: view #3 is at (20, 50+60-40=70, 200, 100); #5 is at (36, 82, 160, 24).
const snap = inspector.getSnapshot();
assert.deepEqual(snap.byId.get(3).rect, { x: 20, y: 70, width: 200, height: 100 });
assert.deepEqual(snap.byId.get(5).rect, { x: 36, y: 82, width: 160, height: 24 });

// At visualScale=0.5, logical (50, 90) maps to client (100+25=125, 80+45=125) -> hits #5 ("Card Heading").
const ov = byId.get("basis-inspector-overlay");
const clickRes = ov.dispatch("click", { clientX: 125, clientY: 125 });
assert.equal(clickRes.prevented, true, "Inspect overlay must preventDefault()");
assert.equal(clickRes.stopped, true, "Inspect overlay must stopPropagation()");
assert.equal(inspector.getSelectedViewId(), 5, "0.5x scaled click must pick inner Text #5 after scroll offset");

// Select #3 to verify parent insets, sibling gap (176 - 160 = 16pt) & dual color formats.
inspector.selectView(3);
const guides = inspector.computeSpacingGuides(3);
assert.equal(guides.parent.top, 20, "parent top inset after scrollTop=40 (70 - 50)");
assert.equal(guides.parent.left, 20);
assert.equal(guides.parent.right, 170);
assert.equal(guides.siblings.length, 1);
assert.equal(guides.siblings[0].siblingId, 4);
assert.equal(guides.siblings[0].gap, 16);

const detailEl = byId.get("basis-inspector-detail");
const colorRows = detailEl.children.filter((c) => c.getAttribute("data-color-field"));
const bgRow = colorRows.find((r) => r.getAttribute("data-color-field") === "background");
const borderRow = colorRows.find((r) => r.getAttribute("data-color-field") === "border");
assert.equal(bgRow.getAttribute("data-color-hex"), "#2563EB");
assert.equal(bgRow.getAttribute("data-color-moonbit"), "Color::rgb(0x25, 0x63, 0xEB)");
assert.equal(borderRow.getAttribute("data-color-hex"), "#10B98180");
assert.equal(borderRow.getAttribute("data-color-moonbit"), "Color::rgba(0x10, 0xB9, 0x81, 0x80)");

// Test copy chip.
const findAll = (el, pred, out = []) => {
  if (pred(el)) out.push(el);
  for (const c of el.children || []) findAll(c, pred, out);
  return out;
};
const mbChip = findAll(bgRow, (e) => e.getAttribute("data-copy-value") === "Color::rgb(0x25, 0x63, 0xEB)")[0];
assert(mbChip);
mbChip.dispatch("click");
assert.equal(inspector.getLastCopied(), "Color::rgb(0x25, 0x63, 0xEB)");
assert(copiedValues.includes("Color::rgb(0x25, 0x63, 0xEB)"));

// Verify #5 detail exposes fontSize, fontWeight, max_lines, ellipsis & a11y.
inspector.selectView(5);
const detailTexts = findAll(detailEl, (e) => Boolean(e.textContent)).map((e) => e.textContent).join(" | ");
assert(detailTexts.includes("16pt"));
assert(detailTexts.includes("700"));
assert(detailTexts.includes("max_lines"));
assert(detailTexts.includes("ellipsis"));
assert(detailTexts.includes("Card Heading"));

// Tree collapse / expand & search by id / ViewKind / a11y_label.
inspector.setNodeCollapsed(3, true);
let treeIds = byId.get("basis-inspector-tree").children.map((r) => Number(r.getAttribute("data-tree-view-id")));
assert(!treeIds.includes(5), "collapsing #3 must hide child #5");
inspector.expandAll();
treeIds = byId.get("basis-inspector-tree").children.map((r) => Number(r.getAttribute("data-tree-view-id")));
assert(treeIds.includes(5));

inspector.setSearchQuery("Submit");
treeIds = byId.get("basis-inspector-tree").children.map((r) => Number(r.getAttribute("data-tree-view-id")));
assert(treeIds.includes(4) && treeIds.includes(2) && treeIds.includes(1) && !treeIds.includes(3));
inspector.setSearchQuery("Button");
treeIds = byId.get("basis-inspector-tree").children.map((r) => Number(r.getAttribute("data-tree-view-id")));
assert(treeIds.includes(4) && !treeIds.includes(5));
inspector.setSearchQuery("#5");
treeIds = byId.get("basis-inspector-tree").children.map((r) => Number(r.getAttribute("data-tree-view-id")));
assert(treeIds.includes(5) && treeIds.includes(3) && !treeIds.includes(4));

// Disable Inspect -> overlay hidden & 0 listeners remain.
inspector.setInspectEnabled(false);
assert.equal(byId.get("basis-inspector-overlay").hidden, true);
assert.equal(inspector.getState().overlayListenerCount, 0);
assert.equal(ov.getListenerCount(), 0);
inspector.dispose();
assert.equal(inspector.getState().totalListenerCount, 0);
assert.equal(inspector.getState().pendingTimers, 0);
console.log("    [PASS] M-03 1/3: Inspect box model, parent/sibling rulers, ScrollView offset, 0.5x pick, dual color formats, tree search, click blocking & 0 leak verified.");
MJS
m03_inspector_passed=$((m03_inspector_passed + 1))

echo "==> [web_ui Q-02 M-03 2/3] Verifying UX Audit (real external multi-pkg defects + compliant controls + BottomSheet/ModalDialog a11y_isolated zero false positives)..."
m03_audit_mod="$ext_root/m03_audit_mod"
mkdir -p "$m03_audit_mod/src/pages"
cat > "$m03_audit_mod/moon.mod" <<'EOF'
name = "acme/m03_audit_preview"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/layout@0.1.0",
}
EOF
cat > "$m03_audit_mod/src/pages/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/layout",
}
EOF
cat > "$m03_audit_mod/src/pages/root.mbt" <<'EOF'
///|
pub fn audit_root(ctx : @ui.ViewCtx) -> Unit {
  let sheet = @ui.BottomSheetController::new()
  let modal = @ui.ModalDialogController::new()
  @ui.stack(ctx)
  ..style(
    @layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)),
  )
  ..a11y(label="Audit Root")
  ..children(sctx => {
    @ui.scroll_view(sctx)
    ..style(
      @layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)),
    )
    ..background(@ui.Color::rgb(0xff, 0xff, 0xff))
    ..a11y(label="Audit Base Scroll")
    ..children(sc => {
      @ui.column(sc)
      ..style(
        @layout.flex_column()
        .with_size(@layout.percent(1.0), @layout.auto_dim())
        .with_padding(@layout.edges_uniform(16.0))
        .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
      )
      ..background(@ui.Color::rgb(0xff, 0xff, 0xff))
      ..children(c => {
        // 1. Injected small touch target (< 44pt)
        @ui.static_button(c, "X")
        ..style(@layout.flex_row().with_size(@layout.px(30.0), @layout.px(32.0)))
        ..background(@ui.Color::rgb(0x1d, 0x4e, 0xd8))
        ..text_color(@ui.Color::rgb(0xff, 0xff, 0xff))
        ..a11y(label="Tiny Defect Button")
        .mount()

        // 2. Compliant button (>= 44pt) - negative control
        @ui.static_button(c, "Open Sheet")
        ..style(@layout.flex_row().with_size(@layout.px(180.0), @layout.px(48.0)))
        ..background(@ui.Color::rgb(0x1d, 0x4e, 0xd8))
        ..text_color(@ui.Color::rgb(0xff, 0xff, 0xff))
        ..a11y(label="Compliant Open Sheet")
        ..on_press(() => {
          let opened = sheet.open(key="audit_sheet", sh => {
            @ui.column(sh)
            ..style(
              @layout.flex_column()
              .with_size(@layout.percent(1.0), @layout.percent(1.0))
              .with_padding(@layout.edges_uniform(16.0))
              .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
            )
            ..background(@ui.Color::rgb(0xff, 0xff, 0xff))
            ..children(shc => {
              @ui.static_button(shc, "S")
              ..style(@layout.flex_row().with_size(@layout.px(28.0), @layout.px(28.0)))
              ..background(@ui.Color::rgb(0x0f, 0x17, 0x2a))
              ..text_color(@ui.Color::rgb(0xff, 0xff, 0xff))
              ..a11y(label="Sheet Tiny Button")
              .mount()
              @ui.static_button(shc, "Open Modal")
              ..style(@layout.flex_row().with_size(@layout.px(180.0), @layout.px(48.0)))
              ..background(@ui.Color::rgb(0x0f, 0x17, 0x2a))
              ..text_color(@ui.Color::rgb(0xff, 0xff, 0xff))
              ..a11y(label="Compliant Open Modal")
              ..on_press(() => {
                let mopened = modal.present(key="audit_modal", md => {
                  @ui.column(md)
                  ..style(
                    @layout.flex_column()
                    .with_size(@layout.percent(1.0), @layout.percent(1.0))
                    .with_padding(@layout.edges_uniform(16.0)),
                  )
                  ..background(@ui.Color::rgb(0xff, 0xff, 0xff))
                  ..children(mc => {
                    @ui.static_text(mc, "Modal Compliant Text")
                    ..font_size(16.0)
                    ..color(@ui.Color::rgb(0x0f, 0x17, 0x2a))
                    ..a11y(label="Modal Ok Text")
                    .mount()
                  })
                  .mount()
                })
                let _ = mopened
              })
              .mount()
            })
            .mount()
          })
          let _ = opened
        })
        .mount()

        // 3. Injected low contrast text on white bg
        @ui.static_text(c, "Low contrast caption")
        ..font_size(14.0)
        ..color(@ui.Color::rgb(0xcc, 0xcc, 0xcc))
        ..a11y(label="Low Contrast Defect")
        .mount()

        // 4. Injected translucent backdrop composite low contrast text (white on rgba(0,0,0,0.2) over white => #CCCCCC)
        @ui.box(c)
        ..style(@layout.flex_column().with_size(@layout.px(240.0), @layout.px(48.0)))
        ..background(@ui.Color::rgba(0x00, 0x00, 0x00, 0x33))
        ..a11y(label="Translucent Card")
        ..children(tc => {
          @ui.static_text(tc, "White on 20% scrim")
          ..font_size(14.0)
          ..color(@ui.Color::rgb(0xff, 0xff, 0xff))
          ..a11y(label="Composite Low Contrast Defect")
          .mount()
        })
        .mount()

        // 5. Compliant high contrast text - negative control
        @ui.static_text(c, "Readable body copy")
        ..font_size(14.0)
        ..color(@ui.Color::rgb(0x0f, 0x17, 0x2a))
        ..a11y(label="Compliant Body Text")
        .mount()

        // 6. Compliant large text (>= 18pt, ratio ~3.54:1 >= 3.0:1) - negative control
        @ui.static_text(c, "Large Heading")
        ..font_size(20.0)
        ..color(@ui.Color::rgb(0x88, 0x88, 0x88))
        ..a11y(label="Compliant Large Text")
        .mount()

        // 7. Injected truncated text (max_lines=1 + ellipsis)
        @ui.static_text(c, "This is a deliberately very long single line label that must truncate cleanly")
        ..style(@layout.flex_column().with_size(@layout.px(120.0), @layout.auto_dim()))
        ..font_size(14.0)
        ..max_lines(1)
        ..ellipsis(true)
        ..color(@ui.Color::rgb(0x0f, 0x17, 0x2a))
        ..a11y(label="Truncated Text Defect")
        .mount()

        // 8. DEF-M03-02 false negative: white bg -> opacity(0.5) -> black card -> white text (~3.95:1 < 4.5:1)
        @ui.box(c)
        ..style(@layout.flex_column().with_size(@layout.px(240.0), @layout.px(40.0)))
        ..opacity(0.5)
        ..children(oc => {
          @ui.box(oc)
          ..style(@layout.flex_column().with_size(@layout.px(240.0), @layout.px(40.0)))
          ..background(@ui.Color::rgb(0x00, 0x00, 0x00))
          ..children(ic => {
            @ui.static_text(ic, "Nested Opacity Defect")
            ..font_size(14.0)
            ..color(@ui.Color::rgb(0xff, 0xff, 0xff))
            ..a11y(label="Nested Opacity Defect")
            .mount()
          })
          .mount()
        })
        .mount()

        // 9. DEF-M03-02 false positive: black bg -> opacity(0.5) -> white card -> black text (~5.32:1 >= 4.5:1)
        @ui.box(c)
        ..style(@layout.flex_column().with_size(@layout.px(240.0), @layout.px(40.0)))
        ..background(@ui.Color::rgb(0x00, 0x00, 0x00))
        ..children(bc => {
          @ui.box(bc)
          ..style(@layout.flex_column().with_size(@layout.px(240.0), @layout.px(40.0)))
          ..opacity(0.5)
          ..children(oc => {
            @ui.box(oc)
            ..style(@layout.flex_column().with_size(@layout.px(240.0), @layout.px(40.0)))
            ..background(@ui.Color::rgb(0xff, 0xff, 0xff))
            ..children(ic => {
              @ui.static_text(ic, "Nested Opacity Compliant")
              ..font_size(14.0)
              ..color(@ui.Color::rgb(0x00, 0x00, 0x00))
              ..a11y(label="Nested Opacity Compliant")
              .mount()
            })
            .mount()
          })
          .mount()
        })
        .mount()
      })
      .mount()
    })
    .mount()

    @ui.bottom_sheet(sctx, controller=sheet)
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(
        @layout.DimensionEdges::new(
          @layout.px(220.0),
          @layout.px(0.0),
          @layout.px(0.0),
          @layout.px(0.0),
        ),
      ),
    )
    ..a11y(label="Audit Sheet")
    .mount()

    @ui.modal_dialog(sctx, controller=modal)
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(
        @layout.DimensionEdges::new(
          @layout.px(180.0),
          @layout.px(24.0),
          @layout.px(180.0),
          @layout.px(24.0),
        ),
      ),
    )
    ..a11y(label="Audit Modal")
    .mount()
  })
  .mount()
}

///|
pub fn static_noop_env_root(ctx : @ui.ViewCtx) -> Unit {
  // DEF-M03-04: fixed-size static root that does NOT subscribe to ctx.dark_mode() or viewport env.
  @ui.column(ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.px(320.0), @layout.px(240.0))
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
  )
  ..a11y(label="Static Noop Root")
  ..children(c => {
    @ui.static_text(c, "Static Viewport Text")
    ..font_size(14.0)
    ..color(@ui.Color::rgb(0x11, 0x18, 0x27))
    ..a11y(label="Static Viewport Text")
    .mount()

    @ui.text_field(c)
    ..style(@layout.flex_column().with_size(@layout.px(240.0), @layout.px(44.0)))
    ..background(@ui.Color::transparent())
    ..font_size(14.0)
    ..color(@ui.Color::rgb(0x11, 0x18, 0x27))
    ..placeholder("Type here")
    ..a11y(label="Static Uncontrolled Input")
    .mount()
  })
  .mount()
}
EOF
m03_audit_out="$ext_root/m03_audit_build"
m03_static_out="$ext_root/m03_static_build"
mkdir -p "$m03_audit_out" "$m03_static_out"
node --input-type=module - "$BASIS_ROOT" "$m03_audit_mod" "$m03_audit_out" "$m03_static_out" <<'MJS'
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [, , basisRoot, extMod, outDir, staticOutDir] = process.argv;
execFileSync("bash", [
  path.join(basisRoot, "scripts/preview-web-ui.sh"),
  "--external-mod", extMod,
  "--entry-pkg", "acme/m03_audit_preview/pages",
  "--entry-fn", "audit_root",
  "--build-only",
  "--out", outDir,
], { stdio: "pipe" });
execFileSync("bash", [
  path.join(basisRoot, "scripts/preview-web-ui.sh"),
  "--external-mod", extMod,
  "--entry-pkg", "acme/m03_audit_preview/pages",
  "--entry-fn", "static_noop_env_root",
  "--build-only",
  "--out", staticOutDir,
], { stdio: "pipe" });
const bundleSrc = fs.readFileSync(path.join(outDir, "bundle.js"), "utf8");
const staticBundleSrc = fs.readFileSync(path.join(staticOutDir, "bundle.js"), "utf8");

const mainMod = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/main.js")).href);
const insp = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/inspector.js")).href);
const wire = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/wire.js")).href);

// Direct math sanity checks on Porter-Duff + WCAG + overflow tolerance.
const white = insp.unpackRgba(0xffffffff);
const scrim = { r: 0, g: 0, b: 0, a: 0x33 / 255 };
const comp = insp.sourceOver(white, scrim);
assert(insp.contrastRatioFromColors(white, comp) < 2.0);
assert.equal(insp.isLargeText(18, 400), true);
assert.equal(insp.isLargeText(14, 700), true);
assert.equal(insp.isLargeText(14, 400), false);
assert(Math.abs(insp.computeContrastRatio(0x000000ff, 0xffffffff) - 21.0) < 0.05);
const overflowHost = {
  getRootChildren: () => [1],
  getView: (id) => id === 1 ? {
    viewId: 1, kind: wire.ViewKind.Text, parentId: 0, children: [], detached: false,
    x: 0, y: 0, width: 100, height: 20, bgRgba: 0xffffffff, borderRgba: 0, borderWidth: 0, cornerRadius: 0,
    opacity: 1, a11yRole: 2, a11yLabel: "Overflow Check", pointerEvents: false, clipsToBounds: false, a11yIsolated: false,
    hasShapedText: true, shapedTextId: 10, text: "Hi", textRgba: 0x000000ff, fontSize: 14, el: {},
  } : null,
  getEnvironment: () => ({ width: 390, height: 844, darkMode: false }),
  measurer: { get: () => ({ fontSize: 14, fontWeight: 400, maxLines: 0, ellipsis: false, truncated: false, width: 104, height: 18 }) },
};
assert.equal(insp.runUxAudit(overflowHost).byCategory.truncation.length, 1);
overflowHost.measurer.get = () => ({ fontSize: 14, fontWeight: 400, maxLines: 0, ellipsis: false, truncated: false, width: 100.4, height: 20.4 });
assert.equal(insp.runUxAudit(overflowHost).byCategory.truncation.length, 0, "within 0.5pt tolerance must not false-positive");

const byId = new Map();
const rafQueue = new Map();
let rafId = 1;
const makeEl = (tag, id = "") => {
  const attrs = new Map();
  const listeners = new Map();
  const classes = new Set();
  const style = {};
  const el = {
    tagName: tag.toUpperCase(), id, style, value: "", textContent: "", hidden: false,
    scrollLeft: 0, scrollTop: 0, clientWidth: 390, clientHeight: 844, children: [], parentNode: null, className: "",
    classList: {
      add: (...ns) => ns.forEach((n) => n && classes.add(n)),
      remove: (...ns) => ns.forEach((n) => classes.delete(n)),
      contains: (n) => classes.has(n),
    },
    setAttribute: (k, v) => attrs.set(k, String(v)),
    getAttribute: (k) => attrs.get(k) ?? null,
    removeAttribute: (k) => attrs.delete(k),
    appendChild: (c) => { c.parentNode = el; el.children.push(c); return c; },
    removeChild: (c) => { const i = el.children.indexOf(c); if (i >= 0) el.children.splice(i, 1); c.parentNode = null; return c; },
    addEventListener: (t, fn) => { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
    removeEventListener: (t, fn) => { const a = listeners.get(t); if (!a) return; const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); },
    dispatch: (t, extra = {}) => {
      const ev = { type: t, target: el, currentTarget: el, preventDefault() {}, stopPropagation() {}, ...extra };
      for (const fn of (listeners.get(t) || []).slice()) fn(ev);
    },
    getBoundingClientRect: () => ({ left: 0, top: 0, width: parseFloat(style.width || "390") || 390, height: parseFloat(style.height || "844") || 844 }),
  };
  if (id) byId.set(id, el);
  return el;
};
const doc = {
  body: makeEl("body"), head: makeEl("head"), activeElement: null,
  createElement: (t) => makeEl(t), getElementById: (id) => byId.get(id) || null, querySelectorAll: () => [],
};
for (const [tag, id] of [
  ["div", "basis-build-error"], ["span", "basis-build-error-loc"], ["div", "basis-build-error-msg"], ["pre", "basis-build-error-raw"],
  ["span", "basis-hmr-status"], ["input", "basis-hmr-preserve"], ["button", "basis-replay-step"], ["span", "basis-replay-count"],
  ["button", "basis-replay-reset"], ["button", "basis-replay-export"], ["button", "basis-replay-import"], ["input", "basis-replay-file"],
  ["select", "basis-env-preset"], ["button", "basis-env-rotate"], ["span", "basis-env-dimensions"], ["input", "basis-env-fit"],
  ["span", "basis-env-fit-scale"], ["button", "basis-env-dark"], ["input", "basis-env-safe-overlay"],
  ["input", "basis-safe-top"], ["input", "basis-safe-left"], ["input", "basis-safe-bottom"], ["input", "basis-safe-right"],
  ["input", "basis-env-keyboard"], ["span", "basis-env-keyboard-val"], ["button", "basis-env-keyboard-toggle"],
  ["input", "basis-env-font-scale"], ["span", "basis-env-font-scale-val"], ["button", "basis-env-font-100"], ["button", "basis-env-font-135"],
  ["button", "basis-inspect-toggle"], ["button", "basis-audit-toggle"], ["span", "basis-audit-count"],
  ["aside", "basis-inspector-panel"], ["button", "basis-inspector-tab-inspect"], ["button", "basis-inspector-tab-audit"],
  ["button", "basis-inspector-close"], ["div", "basis-inspector-pane-inspect"], ["div", "basis-inspector-pane-audit"],
  ["input", "basis-tree-search"], ["button", "basis-tree-expand-all"], ["button", "basis-tree-collapse-all"],
  ["div", "basis-inspector-tree"], ["div", "basis-inspector-detail"],
  ["div", "basis-audit-summary"], ["div", "basis-audit-list"],
  ["div", "basis-viewport-stage"], ["div", "basis-viewport-scaler"], ["div", "basis-viewport-frame"], ["div", "basis-viewport"],
  ["div", "basis-safe-area-overlay"], ["div", "basis-keyboard-overlay"], ["div", "basis-audit-overlay"], ["div", "basis-inspector-overlay"],
]) makeEl(tag, id);
byId.get("basis-hmr-preserve").checked = true;
byId.get("basis-env-fit").checked = true;

const sandbox = {
  console, Uint8Array, Uint16Array, Uint32Array, Int8Array, Int16Array, Int32Array,
  Float32Array, Float64Array, DataView, ArrayBuffer, Math, Number, String, Boolean,
  Object, Array, Map, Set, JSON, Error, TypeError, RangeError, Date, Promise,
  setTimeout, clearTimeout,
  document: doc, devicePixelRatio: 2,
  location: { reload() {} },
  matchMedia: () => ({ matches: false, addEventListener() {} }),
  EventSource: class { addEventListener() {} close() {} },
  addEventListener() {}, removeEventListener() {},
  requestAnimationFrame: (cb) => { const id = rafId++; rafQueue.set(id, cb); return id; },
  cancelAnimationFrame: (id) => rafQueue.delete(id),
};
sandbox.globalThis = sandbox; sandbox.self = sandbox; sandbox.window = sandbox;
const drainRaf = () => { const cbs = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of cbs) cb(16); };

const state = await mainMod.bootWebPreview(sandbox, {
  loadBundle: async (url) => {
    vm.runInNewContext(bundleSrc, sandbox, { filename: url });
    return sandbox.__BASIS_UI_BRIDGE__;
  },
});
drainRaf();

// Phase 0: Both Inspect & Audit closed -> refreshCount stays 0 (zero idle DOM rebuilds).
assert.equal(state.inspector.getState().refreshCount, 0);

// Phase A: Base layer active -> MUST detect all 5 injected defects (incl. DEF-M03-02 nested opacity) & 0 false positives.
state.inspector.setAuditEnabled(true);
const baseAudit = state.inspector.getLastAudit();
const baseLabels = new Set(baseAudit.issues.map((i) => i.a11yLabel));
assert(baseLabels.has("Tiny Defect Button"), "must detect <44pt button");
assert(baseLabels.has("Low Contrast Defect"), "must detect low contrast text on white bg");
assert(baseLabels.has("Composite Low Contrast Defect"), "must detect Porter-Duff composite low contrast text");
assert(baseLabels.has("Nested Opacity Defect"), "DEF-M03-02: must detect white text inside opacity=0.5 black card over white bg");
assert(baseLabels.has("Truncated Text Defect"), "must detect max_lines/ellipsis truncated text");
assert(!baseLabels.has("Nested Opacity Compliant"), "DEF-M03-02: must NOT false-positive black text inside opacity=0.5 white card over black bg");
assert(!baseLabels.has("Compliant Open Sheet"), "must NOT flag >=44pt button");
assert(!baseLabels.has("Compliant Body Text"), "must NOT flag high contrast body text");
assert(!baseLabels.has("Compliant Large Text"), "must NOT flag compliant large text (>=18pt, >=3.0:1)");
assert(!baseLabels.has("Sheet Tiny Button"), "closed BottomSheet defects must NOT be scanned");
assert.equal(baseAudit.byCategory.touch_target.length, 1);
assert.equal(baseAudit.byCategory.contrast.length, 3);
assert.equal(baseAudit.byCategory.truncation.length, 1);
assert.equal(byId.get("basis-audit-overlay").children.length, 5);

// DEF-M03-01 live scroll sync & visibleRect clipping (NO manual runAudit/refresh call!).
const baseScroll = state.host.findByLabel("Audit Base Scroll");
assert(baseScroll);
baseScroll.el.scrollTop = 120;
baseScroll.el.dispatch("scroll");
drainRaf();
const overlayIdsAfterScroll = new Set(byId.get("basis-audit-overlay").children.map((e) => Number(e.getAttribute("data-audit-view-id"))));
const tinyBtnId = state.host.findByLabel("Tiny Defect Button").viewId;
assert(!overlayIdsAfterScroll.has(tinyBtnId), "DEF-M03-01: scrolled-out tiny button must be clipped from audit overlay");
assert(byId.get("basis-audit-list").children.some((e) => Number(e.getAttribute("data-audit-list-view-id")) === tinyBtnId), "scrolled-out item must remain in audit list");
baseScroll.el.scrollTop = 0;
baseScroll.el.dispatch("scroll");
drainRaf();
assert.equal(byId.get("basis-audit-overlay").children.length, 5, "scrolling back to 0 must restore all 5 overlay boxes automatically");

// Click an Audit list item when inspectEnabled=false -> auto-enables Inspect, selects node & shows inspect pane.
const firstItem = byId.get("basis-audit-list").children[0];
assert(firstItem);
firstItem.dispatch("click");
assert.equal(state.inspector.isInspectEnabled(), true);
assert.equal(state.inspector.getState().activeTab, "inspect");
assert.equal(byId.get("basis-inspector-pane-inspect").hidden, false);
assert.equal(state.inspector.getSelectedViewId(), Number(firstItem.getAttribute("data-audit-list-view-id")));

// DEF-M03-03: Click Audit list item when inspectEnabled=true AND activeTab="audit" -> MUST switch back to inspect pane!
state.inspector.setActiveTab("audit");
assert.equal(state.inspector.getState().activeTab, "audit");
assert.equal(byId.get("basis-inspector-pane-inspect").hidden, true);
const secondItem = byId.get("basis-audit-list").children[1];
assert(secondItem);
secondItem.dispatch("click");
assert.equal(state.inspector.getState().activeTab, "inspect", "DEF-M03-03: activeTab must switch back to inspect");
assert.equal(byId.get("basis-inspector-pane-inspect").hidden, false, "DEF-M03-03: inspect detail pane must become visible");
assert.equal(state.inspector.getSelectedViewId(), Number(secondItem.getAttribute("data-audit-list-view-id")));

// Phase B: Open BottomSheet -> MUST auto-refresh via authoritative host frame commit (NO manual runAudit!).
state.inspector.setInspectEnabled(false);
state.host.findByLabel("Compliant Open Sheet").el.dispatch("click");
drainRaf();
const sheetAudit = state.inspector.getLastAudit();
const sheetLabels = new Set(sheetAudit.issues.map((i) => i.a11yLabel));
assert(sheetAudit.isolatedCount > 0, "base layer must be recorded as isolated");
assert(sheetLabels.has("Sheet Tiny Button"), "DEF-M03-01: active BottomSheet tiny button must auto-appear");
assert(!sheetLabels.has("Tiny Defect Button"), "isolated base tiny button must NOT be flagged");
assert(!sheetLabels.has("Low Contrast Defect"), "isolated base contrast defect must NOT be flagged");
assert(!sheetLabels.has("Composite Low Contrast Defect"), "isolated base composite defect must NOT be flagged");
assert(!sheetLabels.has("Nested Opacity Defect"), "isolated base nested opacity defect must NOT be flagged");
assert(!sheetLabels.has("Truncated Text Defect"), "isolated base truncation defect must NOT be flagged");
assert(!sheetLabels.has("Compliant Open Modal"), "compliant >=44pt sheet button must NOT be flagged");
assert.equal(byId.get("basis-audit-count").textContent, "1", "DEF-M03-01: count badge must auto-update to 1");
assert.equal(byId.get("basis-audit-overlay").children.length, 1, "DEF-M03-01: overlay must auto-update to 1");

// Phase C: Open ModalDialog on top of BottomSheet -> MUST auto-refresh to 0 issues (NO manual runAudit!).
state.host.findByLabel("Compliant Open Modal").el.dispatch("click");
drainRaf();
const modalAudit = state.inspector.getLastAudit();
assert.equal(modalAudit.issues.length, 0, "DEF-M03-01: active ModalDialog must auto-refresh to 0 issues");
assert.equal(byId.get("basis-audit-count").textContent, "0");
assert.equal(byId.get("basis-audit-overlay").children.length, 0);

state.inspector.dispose();
state.toolbar.dispose();
assert.equal(state.host.dispose().ok, true);

// Phase D (DEF-M03-04): Unsubscribed static root where bridge.flush() hits ops.is_empty() (acceptedFrames unchanged).
// Verify Light->Dark contrast detection, uncontrolled TextField input, Dark->Light clearing, Rotate viewport sync,
// sync host.flush() ops.is_empty() notification & zero idle refresh overhead without manual runAudit().
byId.clear();
rafQueue.clear();
for (const [tag, id] of [
  ["div", "basis-build-error"], ["span", "basis-build-error-loc"], ["div", "basis-build-error-msg"], ["pre", "basis-build-error-raw"],
  ["span", "basis-hmr-status"], ["input", "basis-hmr-preserve"], ["button", "basis-replay-step"], ["span", "basis-replay-count"],
  ["button", "basis-replay-reset"], ["button", "basis-replay-export"], ["button", "basis-replay-import"], ["input", "basis-replay-file"],
  ["select", "basis-env-preset"], ["button", "basis-env-rotate"], ["span", "basis-env-dimensions"], ["input", "basis-env-fit"],
  ["span", "basis-env-fit-scale"], ["button", "basis-env-dark"], ["input", "basis-env-safe-overlay"],
  ["input", "basis-safe-top"], ["input", "basis-safe-left"], ["input", "basis-safe-bottom"], ["input", "basis-safe-right"],
  ["input", "basis-env-keyboard"], ["span", "basis-env-keyboard-val"], ["button", "basis-env-keyboard-toggle"],
  ["input", "basis-env-font-scale"], ["span", "basis-env-font-scale-val"], ["button", "basis-env-font-100"], ["button", "basis-env-font-135"],
  ["button", "basis-inspect-toggle"], ["button", "basis-audit-toggle"], ["span", "basis-audit-count"],
  ["aside", "basis-inspector-panel"], ["button", "basis-inspector-tab-inspect"], ["button", "basis-inspector-tab-audit"],
  ["button", "basis-inspector-close"], ["div", "basis-inspector-pane-inspect"], ["div", "basis-inspector-pane-audit"],
  ["input", "basis-tree-search"], ["button", "basis-tree-expand-all"], ["button", "basis-tree-collapse-all"],
  ["div", "basis-inspector-tree"], ["div", "basis-inspector-detail"],
  ["div", "basis-audit-summary"], ["div", "basis-audit-list"],
  ["div", "basis-viewport-stage"], ["div", "basis-viewport-scaler"], ["div", "basis-viewport-frame"], ["div", "basis-viewport"],
  ["div", "basis-safe-area-overlay"], ["div", "basis-keyboard-overlay"], ["div", "basis-audit-overlay"], ["div", "basis-inspector-overlay"],
]) makeEl(tag, id);
byId.get("basis-hmr-preserve").checked = true;
byId.get("basis-env-fit").checked = true;
delete sandbox.__BASIS_UI_BRIDGE__;
const staticState = await mainMod.bootWebPreview(sandbox, {
  loadBundle: async (url) => {
    vm.runInNewContext(staticBundleSrc, sandbox, { filename: url });
    return sandbox.__BASIS_UI_BRIDGE__;
  },
});
drainRaf();

// Idle closed: Light <-> Dark ops.is_empty() flush must keep refreshCount === 0.
assert.equal(staticState.inspector.getState().refreshCount, 0);
byId.get("basis-env-dark").dispatch("click");
drainRaf();
byId.get("basis-env-dark").dispatch("click");
drainRaf();
assert.equal(staticState.inspector.getState().refreshCount, 0, "DEF-M03-04: closed Inspector/Audit must incur 0 refreshes on ops.is_empty() flush");

// Enable Audit in Light mode: dark text (#111827) on Light viewport (#F8FAFC) is compliant.
staticState.inspector.setAuditEnabled(true);
assert.equal(staticState.inspector.getLastAudit().viewportBgRgba, 0xf8fafcff);
assert.equal(staticState.inspector.getLastAudit().issues.length, 0);

// Light -> Dark (ops.is_empty(), acceptedFrames unchanged, NO manual runAudit):
const framesL2D = staticState.host.getStats().acceptedFrames;
const refL2D = staticState.inspector.getState().refreshCount;
byId.get("basis-env-dark").dispatch("click");
assert.equal(staticState.inspector.getState().refreshCount, refL2D, "must not blind-refresh before async rAF");
drainRaf();
assert.equal(staticState.host.getStats().acceptedFrames, framesL2D, "DEF-M03-04: unsubscribed Light->Dark must be ops.is_empty()");
assert.equal(staticState.inspector.getState().refreshCount, refL2D + 1, "DEF-M03-04: Light->Dark ops.is_empty() flush must trigger exactly 1 refresh");
assert.equal(staticState.inspector.getLastAudit().viewportBgRgba, 0x0f172aff, "DEF-M03-04: viewportBgRgba must auto-sync to dark");
assert(staticState.inspector.getLastAudit().issues.some((i) => i.a11yLabel === "Static Viewport Text" && i.category === "contrast"), "DEF-M03-04: must auto-detect dark-on-dark contrast defect");
assert.equal(byId.get("basis-audit-count").textContent, "1");
assert.equal(byId.get("basis-audit-overlay").children.length, 1);

// Uncontrolled TextField typing while Dark (ops.is_empty(), acceptedFrames unchanged):
const staticInput = staticState.host.findByLabel("Static Uncontrolled Input");
assert(staticInput);
const framesInp = staticState.host.getStats().acceptedFrames;
const refInp = staticState.inspector.getState().refreshCount;
staticInput.el.value = "TypedDark";
staticInput.el.selectionStart = 9;
staticInput.el.selectionEnd = 9;
staticInput.el.dispatch("input");
drainRaf();
assert.equal(staticState.host.getStats().acceptedFrames, framesInp, "DEF-M03-04: uncontrolled TextField input must be ops.is_empty()");
assert.equal(staticState.inspector.getState().refreshCount, refInp + 1, "DEF-M03-04: uncontrolled TextField ops.is_empty() flush must trigger exactly 1 refresh");
assert(staticState.inspector.getLastAudit().issues.some((i) => i.a11yLabel === "Static Uncontrolled Input" && i.category === "contrast"), "DEF-M03-04: must auto-detect typed TextField contrast defect");
assert.equal(byId.get("basis-audit-count").textContent, "2");

// Dark -> Light (ops.is_empty(), acceptedFrames unchanged, NO manual runAudit):
const framesD2L = staticState.host.getStats().acceptedFrames;
const refD2L = staticState.inspector.getState().refreshCount;
byId.get("basis-env-dark").dispatch("click");
drainRaf();
assert.equal(staticState.host.getStats().acceptedFrames, framesD2L, "DEF-M03-04: unsubscribed Dark->Light must be ops.is_empty()");
assert.equal(staticState.inspector.getState().refreshCount, refD2L + 1, "DEF-M03-04: Dark->Light ops.is_empty() flush must trigger exactly 1 refresh");
assert.equal(staticState.inspector.getLastAudit().viewportBgRgba, 0xf8fafcff, "DEF-M03-04: viewportBgRgba must auto-sync back to light");
assert.equal(staticState.inspector.getLastAudit().issues.length, 0, "DEF-M03-04: stale dark contrast issues must auto-clear");
assert.equal(byId.get("basis-audit-count").textContent, "0");
assert.equal(byId.get("basis-audit-overlay").children.length, 0);

// Fixed-size Rotate (ops.is_empty(), acceptedFrames unchanged) + sync host.flush() check:
const vpW0 = staticState.inspector.getSnapshot().viewportWidth;
const vpH0 = staticState.inspector.getSnapshot().viewportHeight;
const framesRot = staticState.host.getStats().acceptedFrames;
const refRot = staticState.inspector.getState().refreshCount;
byId.get("basis-env-rotate").dispatch("click");
drainRaf();
assert.equal(staticState.host.getStats().acceptedFrames, framesRot, "DEF-M03-04: fixed-size rotate must be ops.is_empty()");
assert.equal(staticState.inspector.getState().refreshCount, refRot + 1, "DEF-M03-04: rotate ops.is_empty() flush must trigger exactly 1 refresh");
assert.equal(staticState.inspector.getSnapshot().viewportWidth, vpH0);
assert.equal(staticState.inspector.getSnapshot().viewportHeight, vpW0);

const refSync = staticState.inspector.getState().refreshCount;
assert.equal(staticState.host.flush(), 1);
assert.equal(staticState.inspector.getState().refreshCount, refSync + 1, "DEF-M03-04: sync host.flush() ops.is_empty() must also trigger exactly 1 refresh");

staticState.inspector.dispose();
staticState.toolbar.dispose();
assert.equal(staticState.host.dispose().ok, true);
console.log("    [PASS] M-03 2/3: UX Audit auto-sync (scroll/clip/Sheet/Modal/ops.is_empty env & input), nested opacity (FN+FP), Audit->Inspect tab switch & 0 false positives verified.");
MJS
m03_inspector_passed=$((m03_inspector_passed + 1))

echo "==> [web_ui Q-02 M-03 3/3] Verifying live --watch HMR + env combo (Dark + 1.35x + scaled) synced with Inspector & UX Audit..."
m03_hmr_mod="$ext_root/m03_hmr_inspector_mod"
mkdir -p "$m03_hmr_mod/src/pages"
cat > "$m03_hmr_mod/moon.mod" <<'EOF'
name = "acme/m03_hmr_inspector"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/layout@0.1.0",
}
EOF
cat > "$m03_hmr_mod/src/pages/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/layout",
}
EOF
cat > "$m03_hmr_mod/src/pages/root.mbt" <<'EOF'
///|
pub fn inspector_hmr_root(ctx : @ui.ViewCtx) -> Unit {
  @ui.column(ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.percent(1.0), @layout.percent(1.0))
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
  )
  ..bind_background(() => {
    if ctx.dark_mode() {
      @ui.Color::rgb(0x0f, 0x17, 0x2a)
    } else {
      @ui.Color::rgb(0xf8, 0xfa, 0xfc)
    }
  })
  ..a11y(label="Inspector HMR Root")
  ..children(c => {
    @ui.box(c)
    ..style(@layout.flex_column().with_size(@layout.px(220.0), @layout.px(64.0)))
    ..corner_radius(8.0)
    ..background(@ui.Color::rgb(0x25, 0x63, 0xeb))
    ..a11y(label="Inspector Target Card")
    .mount()
    @ui.static_button(c, "Hi")
    ..style(@layout.flex_row().with_size(@layout.px(32.0), @layout.px(32.0)))
    ..background(@ui.Color::rgb(0x1d, 0x4e, 0xd8))
    ..text_color(@ui.Color::rgb(0xff, 0xff, 0xff))
    ..a11y(label="Small HMR Button")
    .mount()
  })
  .mount()
}
EOF
m03_hmr_log="$ext_root/m03_hmr_serve.log"
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$m03_hmr_mod" \
  --entry-pkg "acme/m03_hmr_inspector/pages" \
  --entry-fn "inspector_hmr_root" \
  --port 0 \
  --watch >"$m03_hmr_log" 2>&1 &
m03_hmr_pid=$!
bg_pids+=("$m03_hmr_pid")
m03_port=""
for _ in $(seq 1 120); do
  if ! kill -0 "$m03_hmr_pid" 2>/dev/null; then
    echo "error: m03 HMR watch server exited early" >&2
    cat "$m03_hmr_log" >&2
    exit 1
  fi
  if grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m03_hmr_log" >/dev/null 2>&1; then
    m03_port="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+/' "$m03_hmr_log" | head -n 1 | sed -E 's#http://127\.0\.0\.1:([0-9]+)/#\1#')"
    break
  fi
  sleep 0.25
done
[[ -n "$m03_port" ]] || { echo "error: m03 HMR server did not print URL" >&2; cat "$m03_hmr_log" >&2; exit 1; }

node --input-type=module - "$BASIS_ROOT" "http://127.0.0.1:${m03_port}" "$m03_hmr_mod/src/pages/root.mbt" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [, , basisRoot, baseUrl, rootMbtPath] = process.argv;
const mainMod = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/main.js")).href);

const fetchText = (url) => new Promise((resolve, reject) => {
  http.get(url, (res) => {
    const chunks = [];
    res.on("data", (d) => chunks.push(d));
    res.on("end", () => resolve({ status: res.statusCode, body: Buffer.concat(chunks).toString("utf8") }));
  }).on("error", reject);
});
const openSse = (url) => {
  const queue = [];
  const waiters = [];
  let req = null;
  let buf = "";
  const push = (ev) => { const w = waiters.shift(); if (w) w(ev); else queue.push(ev); };
  req = http.get(url, (res) => {
    res.setEncoding("utf8");
    res.on("data", (chunk) => {
      buf += chunk;
      let idx;
      while ((idx = buf.indexOf("\n\n")) >= 0) {
        const block = buf.slice(0, idx);
        buf = buf.slice(idx + 2);
        let event = "message";
        let data = "";
        for (const line of block.split("\n")) {
          if (line.startsWith("event:")) event = line.slice(6).trim();
          else if (line.startsWith("data:")) data += line.slice(5).trim();
        }
        if (data) {
          try { push({ event, data: JSON.parse(data) }); } catch { push({ event, data }); }
        }
      }
    });
  });
  return {
    next(pred, label, timeoutMs = 45000) {
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error(`SSE timeout: ${label}`)), timeoutMs);
        const loop = () => {
          while (queue.length > 0) {
            const ev = queue.shift();
            if (pred(ev)) { clearTimeout(timer); resolve(ev); return; }
          }
          waiters.push((ev) => {
            if (pred(ev)) { clearTimeout(timer); resolve(ev); }
            else loop();
          });
        };
        loop();
      });
    },
    close() { if (req) req.destroy(); },
  };
};

const byId = new Map();
const rafQueue = new Map();
let rafId = 1;
const makeEl = (tag, id = "") => {
  const attrs = new Map();
  const listeners = new Map();
  const classes = new Set();
  const style = {};
  const el = {
    tagName: tag.toUpperCase(), id, style, value: "", textContent: "", hidden: false,
    scrollLeft: 0, scrollTop: 0, clientWidth: 390, clientHeight: 844, children: [], parentNode: null, className: "",
    classList: {
      add: (...ns) => ns.forEach((n) => n && classes.add(n)),
      remove: (...ns) => ns.forEach((n) => classes.delete(n)),
      contains: (n) => classes.has(n),
    },
    setAttribute: (k, v) => attrs.set(k, String(v)),
    getAttribute: (k) => attrs.get(k) ?? null,
    removeAttribute: (k) => attrs.delete(k),
    appendChild: (c) => { c.parentNode = el; el.children.push(c); return c; },
    removeChild: (c) => { const i = el.children.indexOf(c); if (i >= 0) el.children.splice(i, 1); c.parentNode = null; return c; },
    addEventListener: (t, fn) => { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
    removeEventListener: (t, fn) => { const a = listeners.get(t); if (!a) return; const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); },
    dispatch: (t, extra = {}) => {
      const ev = { type: t, target: el, currentTarget: el, preventDefault() {}, stopPropagation() {}, ...extra };
      for (const fn of (listeners.get(t) || []).slice()) fn(ev);
    },
    getBoundingClientRect: () => ({ left: 0, top: 0, width: parseFloat(style.width || "390") || 390, height: parseFloat(style.height || "844") || 844 }),
  };
  if (id) byId.set(id, el);
  return el;
};
const doc = {
  body: makeEl("body"), head: makeEl("head"), activeElement: null,
  createElement: (t) => makeEl(t), getElementById: (id) => byId.get(id) || null, querySelectorAll: () => [],
};
for (const [tag, id] of [
  ["div", "basis-build-error"], ["span", "basis-build-error-loc"], ["div", "basis-build-error-msg"], ["pre", "basis-build-error-raw"],
  ["span", "basis-hmr-status"], ["input", "basis-hmr-preserve"], ["button", "basis-replay-step"], ["span", "basis-replay-count"],
  ["button", "basis-replay-reset"], ["button", "basis-replay-export"], ["button", "basis-replay-import"], ["input", "basis-replay-file"],
  ["select", "basis-env-preset"], ["button", "basis-env-rotate"], ["span", "basis-env-dimensions"], ["input", "basis-env-fit"],
  ["span", "basis-env-fit-scale"], ["button", "basis-env-dark"], ["input", "basis-env-safe-overlay"],
  ["input", "basis-safe-top"], ["input", "basis-safe-left"], ["input", "basis-safe-bottom"], ["input", "basis-safe-right"],
  ["input", "basis-env-keyboard"], ["span", "basis-env-keyboard-val"], ["button", "basis-env-keyboard-toggle"],
  ["input", "basis-env-font-scale"], ["span", "basis-env-font-scale-val"], ["button", "basis-env-font-100"], ["button", "basis-env-font-135"],
  ["button", "basis-inspect-toggle"], ["button", "basis-audit-toggle"], ["span", "basis-audit-count"],
  ["aside", "basis-inspector-panel"], ["button", "basis-inspector-tab-inspect"], ["button", "basis-inspector-tab-audit"],
  ["button", "basis-inspector-close"], ["div", "basis-inspector-pane-inspect"], ["div", "basis-inspector-pane-audit"],
  ["input", "basis-tree-search"], ["button", "basis-tree-expand-all"], ["button", "basis-tree-collapse-all"],
  ["div", "basis-inspector-tree"], ["div", "basis-inspector-detail"],
  ["div", "basis-audit-summary"], ["div", "basis-audit-list"],
  ["div", "basis-viewport-stage"], ["div", "basis-viewport-scaler"], ["div", "basis-viewport-frame"], ["div", "basis-viewport"],
  ["div", "basis-safe-area-overlay"], ["div", "basis-keyboard-overlay"], ["div", "basis-audit-overlay"], ["div", "basis-inspector-overlay"],
]) makeEl(tag, id);
byId.get("basis-hmr-preserve").checked = true;
byId.get("basis-env-fit").checked = true;

const sandbox = {
  console, Uint8Array, Uint16Array, Uint32Array, Int8Array, Int16Array, Int32Array,
  Float32Array, Float64Array, DataView, ArrayBuffer, Math, Number, String, Boolean,
  Object, Array, Map, Set, JSON, Error, TypeError, RangeError, Date, Promise,
  setTimeout, clearTimeout,
  document: doc, devicePixelRatio: 2,
  location: { reload() {} },
  matchMedia: () => ({ matches: false, addEventListener() {} }),
  EventSource: class { addEventListener() {} close() {} },
  addEventListener() {}, removeEventListener() {},
  requestAnimationFrame: (cb) => { const id = rafId++; rafQueue.set(id, cb); return id; },
  cancelAnimationFrame: (id) => rafQueue.delete(id),
};
sandbox.globalThis = sandbox; sandbox.self = sandbox; sandbox.window = sandbox;
const drainRaf = () => { const cbs = Array.from(rafQueue.values()); rafQueue.clear(); for (const cb of cbs) cb(16); };

const sse = openSse(`${baseUrl}/__events`);
try {
  const state = await mainMod.bootWebPreview(sandbox, {
    loadBundle: async (url) => {
      const res = await fetchText(`${baseUrl}${url}`);
      assert.equal(res.status, 200);
      vm.runInNewContext(res.body, sandbox, { filename: url });
      return sandbox.__BASIS_UI_BRIDGE__;
    },
  });
  drainRaf();

  // Enable Inspect + Audit FIRST, THEN switch Dark + 1.35x -> async rAF commit must auto-refresh Inspector!
  state.inspector.setInspectEnabled(true);
  state.inspector.setAuditEnabled(true);
  const framesBeforeEnv = state.host.getStats().acceptedFrames;
  const refreshesBeforeEnv = state.inspector.getState().refreshCount;
  state.toolbar.setDarkMode(true);
  state.toolbar.setFontScale(1.35);
  assert.equal(state.inspector.getState().refreshCount, refreshesBeforeEnv, "must NOT blind-refresh before async rAF frame commit");
  drainRaf();
  assert(state.host.getStats().acceptedFrames > framesBeforeEnv, "subscribed root must emit downlink ops on Dark + 1.35x");
  assert.equal(state.inspector.getState().refreshCount, refreshesBeforeEnv + 1, "DEF-M03-01/04: op-emitting rAF commit must trigger exactly 1 refresh (no double refresh)");
  assert.equal(state.inspector.getSnapshot().viewportBgRgba, 0x0f172aff, "Inspector snapshot must auto-sync dark viewport background after rAF commit");

  const cardV1 = state.host.findByLabel("Inspector Target Card");
  assert(cardV1);
  state.inspector.selectView(cardV1.viewId);
  const bgRowV1 = byId.get("basis-inspector-detail").children.find((e) => e.getAttribute("data-color-field") === "background");
  assert.equal(bgRowV1.getAttribute("data-color-hex"), "#2563EB");
  assert.equal(state.inspector.getLastAudit().byCategory.touch_target.length, 1);

  // Trigger real --watch HMR changing card color (#2563EB -> #10B981) and fixing small button (32x32 -> 120x48).
  const v1Mbt = fs.readFileSync(rootMbtPath, "utf8");
  const v2Mbt = v1Mbt
    .replace("@ui.Color::rgb(0x25, 0x63, 0xeb)", "@ui.Color::rgb(0x10, 0xb9, 0x81)")
    .replace("@layout.px(32.0), @layout.px(32.0)", "@layout.px(120.0), @layout.px(48.0)");
  assert(v2Mbt !== v1Mbt);
  fs.writeFileSync(rootMbtPath, v2Mbt);

  const reloadV2 = await sse.next((e) => e.event === "reload", "M-03 HMR reload");
  assert.equal(reloadV2.data.kind, "bundle");
  const hmrRes = await state.hotReload(reloadV2.data);
  drainRaf();
  assert.equal(hmrRes.disposeResult.ok, true);
  assert.equal(hmrRes.replayResult.ok, true);

  // Verify Inspector auto-synced to V2 color & Audit cleared fixed touch target!
  const cardV2 = state.host.findByLabel("Inspector Target Card");
  assert(cardV2);
  state.inspector.selectView(cardV2.viewId);
  const bgRowV2 = byId.get("basis-inspector-detail").children.find((e) => e.getAttribute("data-color-field") === "background");
  assert.equal(bgRowV2.getAttribute("data-color-hex"), "#10B981");
  assert.equal(bgRowV2.getAttribute("data-color-moonbit"), "Color::rgb(0x10, 0xB9, 0x81)");
  assert.equal(state.inspector.getLastAudit().byCategory.touch_target.length, 0, "fixed V2 button must clear touch_target issue");
  assert.equal(state.host.getEnvironment().darkMode, true);
  assert.equal(state.host.getEnvironment().fontScale, 1.35);

  state.inspector.dispose();
  state.toolbar.dispose();
  assert.equal(state.inspector.getState().totalListenerCount, 0);
  assert.equal(state.host.dispose().ok, true);
  console.log("    [PASS] M-03 3/3: Live --watch HMR + env combo synced cleanly with Inspector dual color formats & UX Audit re-scan.");
} finally {
  sse.close();
}
MJS
kill -TERM "$m03_hmr_pid" 2>/dev/null || true
wait "$m03_hmr_pid" 2>/dev/null || true
m03_inspector_passed=$((m03_inspector_passed + 1))

# --- M-01: @locus CanvasView complete protocol closure (5 checks) ---
m01_canvas_passed=0
m01_canvas_failed=0
m01_canvas_unknown=0

echo "==> [web_ui Q-03 M-01 1/5..5/5] Verifying 17/17 LCDS opcodes, deterministic RGBA8 pixel readback, damage union contract, sync canvasPointer arbitration, virtual a11y + Inspector + BackingLost, and built-in canvas roots..."
node --input-type=module - "$BASIS_ROOT" "$out_builtin/bundle.js" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [basisRoot, builtinBundlePath] = process.argv.slice(2);
const wire = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/wire.js")).href);
const lc = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/locus_canvas.js")).href);
const hostMod = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/host.js")).href);
const replayMod = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/replay.js")).href);
const inspMod = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/inspector.js")).href);

// ---------------- Deterministic Software RGBA8 Canvas 2D Stub ----------------
function parseCssColor(str) {
  if (!str || typeof str !== "string") return [0, 0, 0, 0];
  const s = str.trim().toLowerCase();
  if (s === "transparent") return [0, 0, 0, 0];
  let m = s.match(/^rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)$/);
  if (m) {
    return [
      Math.max(0, Math.min(255, Math.round(Number(m[1])))),
      Math.max(0, Math.min(255, Math.round(Number(m[2])))),
      Math.max(0, Math.min(255, Math.round(Number(m[3])))),
      m[4] !== undefined ? Math.max(0, Math.min(1, Number(m[4]))) : 1,
    ];
  }
  m = s.match(/^#([0-9a-f]{6})$/);
  if (m) {
    const n = parseInt(m[1], 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255, 1];
  }
  return [0, 0, 0, 1];
}

function blendChannel(mode, cs, cd) {
  switch (mode) {
    case "multiply": return cs * cd;
    case "screen": return cs + cd - cs * cd;
    case "overlay": return cd < 0.5 ? 2 * cs * cd : 1 - 2 * (1 - cs) * (1 - cd);
    case "darken": return Math.min(cs, cd);
    case "lighten": return Math.max(cs, cd);
    default: return cs;
  }
}

function blendPixel(buf, idx, sr, sg, sb, sa, op) {
  if (sa < 0) sa = 0;
  if (sa > 1) sa = 1;
  const dr = buf[idx] / 255;
  const dg = buf[idx + 1] / 255;
  const db = buf[idx + 2] / 255;
  const da = buf[idx + 3] / 255;
  let outA = 0, outR = 0, outG = 0, outB = 0;
  if (op === "destination-out") {
    outA = da * (1 - sa);
    outR = dr * (1 - sa);
    outG = dg * (1 - sa);
    outB = db * (1 - sa);
    if (outA > 0) { outR /= outA; outG /= outA; outB /= outA; }
  } else if (op === "source-in") {
    outA = sa * da;
    outR = sr; outG = sg; outB = sb;
  } else if (op === "destination-in") {
    outA = da * sa;
    outR = dr; outG = dg; outB = db;
  } else if (op === "lighter") {
    outA = Math.min(1, sa + da);
    const pr = Math.min(1, sr * sa + dr * da);
    const pg = Math.min(1, sg * sa + dg * da);
    const pb = Math.min(1, sb * sa + db * da);
    if (outA > 0) { outR = pr / outA; outG = pg / outA; outB = pb / outA; }
  } else if (op === "source-over") {
    outA = sa + da * (1 - sa);
    if (outA > 0) {
      outR = (sr * sa + dr * da * (1 - sa)) / outA;
      outG = (sg * sa + dg * da * (1 - sa)) / outA;
      outB = (sb * sa + db * da * (1 - sa)) / outA;
    }
  } else {
    const br = blendChannel(op, sr, dr);
    const bg = blendChannel(op, sg, dg);
    const bb = blendChannel(op, sb, db);
    outA = sa + da * (1 - sa);
    if (outA > 0) {
      const pr = sa * (1 - da) * sr + sa * da * br + (1 - sa) * da * dr;
      const pg = sa * (1 - da) * sg + sa * da * bg + (1 - sa) * da * dg;
      const pb = sa * (1 - da) * sb + sa * da * bb + (1 - sa) * da * db;
      outR = pr / outA; outG = pg / outA; outB = pb / outA;
    }
  }
  buf[idx] = Math.round(Math.max(0, Math.min(1, outR)) * 255);
  buf[idx + 1] = Math.round(Math.max(0, Math.min(1, outG)) * 255);
  buf[idx + 2] = Math.round(Math.max(0, Math.min(1, outB)) * 255);
  buf[idx + 3] = Math.round(Math.max(0, Math.min(1, outA)) * 255);
}

class SoftGradient {
  constructor(kind, params) { this.kind = kind; this.params = params; this.stops = []; }
  addColorStop(offset, color) {
    this.stops.push({ offset, rgba: parseCssColor(color) });
    this.stops.sort((a, b) => a.offset - b.offset);
  }
  sample(lx, ly) {
    if (this.stops.length === 0) return [0, 0, 0, 0];
    let t = 0;
    if (this.kind === "linear") {
      const [x0, y0, x1, y1] = this.params;
      const dx = x1 - x0, dy = y1 - y0;
      const len2 = dx * dx + dy * dy;
      t = len2 > 0 ? ((lx - x0) * dx + (ly - y0) * dy) / len2 : 0;
    } else {
      const [cx, cy, r0, , , r1] = this.params;
      const dist = Math.hypot(lx - cx, ly - cy);
      t = r1 > r0 ? (dist - r0) / (r1 - r0) : 0;
    }
    t = Math.max(0, Math.min(1, t));
    if (t <= this.stops[0].offset) return this.stops[0].rgba;
    const last = this.stops[this.stops.length - 1];
    if (t >= last.offset) return last.rgba;
    for (let i = 0; i < this.stops.length - 1; i++) {
      const a = this.stops[i], b = this.stops[i + 1];
      if (t >= a.offset && t <= b.offset) {
        const span = b.offset - a.offset;
        const f = span > 0 ? (t - a.offset) / span : 0;
        return [
          a.rgba[0] + (b.rgba[0] - a.rgba[0]) * f,
          a.rgba[1] + (b.rgba[1] - a.rgba[1]) * f,
          a.rgba[2] + (b.rgba[2] - a.rgba[2]) * f,
          a.rgba[3] + (b.rgba[3] - a.rgba[3]) * f,
        ];
      }
    }
    return last.rgba;
  }
}

function pointInPolys(px, py, polys, rule) {
  let winding = 0;
  let crossings = 0;
  for (const poly of polys) {
    const n = poly.length;
    if (n < 3) continue;
    for (let i = 0; i < n; i++) {
      const p1 = poly[i];
      const p2 = poly[(i + 1) % n];
      const y1 = p1[1], y2 = p2[1];
      if ((y1 > py) !== (y2 > py)) {
        const ix = p1[0] + ((py - y1) * (p2[0] - p1[0])) / (y2 - y1);
        if (px < ix) crossings ^= 1;
      }
      if (y1 <= py) {
        if (y2 > py && (p2[0] - p1[0]) * (py - y1) - (px - p1[0]) * (y2 - y1) > 0) winding += 1;
      } else {
        if (y2 <= py && (p2[0] - p1[0]) * (py - y1) - (px - p1[0]) * (y2 - y1) < 0) winding -= 1;
      }
    }
  }
  return rule === "evenodd" ? crossings === 1 : winding !== 0;
}

function distToSegment(px, py, x1, y1, x2, y2) {
  const dx = x2 - x1, dy = y2 - y1;
  const len2 = dx * dx + dy * dy;
  if (len2 === 0) return Math.hypot(px - x1, py - y1);
  const t = Math.max(0, Math.min(1, ((px - x1) * dx + (py - y1) * dy) / len2));
  return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
}

function mulMat(m, a, b, c, d, e, f) {
  return [
    m[0] * a + m[2] * b,
    m[1] * a + m[3] * b,
    m[0] * c + m[2] * d,
    m[1] * c + m[3] * d,
    m[0] * e + m[2] * f + m[4],
    m[1] * e + m[3] * f + m[5],
  ];
}

function invertMat(m) {
  const det = m[0] * m[3] - m[1] * m[2];
  if (Math.abs(det) < 1e-12) return [1, 0, 0, 1, 0, 0];
  return [
    m[3] / det,
    -m[1] / det,
    -m[2] / det,
    m[0] / det,
    (m[2] * m[5] - m[3] * m[4]) / det,
    (m[1] * m[4] - m[0] * m[5]) / det,
  ];
}

function createMockClassList() {
  const s = new Set();
  return {
    add: (...c) => c.forEach((x) => x && s.add(x)),
    remove: (...c) => c.forEach((x) => s.delete(x)),
    contains: (c) => s.has(c),
    toString: () => Array.from(s).join(" "),
  };
}

function makeSoftCanvas(tag = "canvas") {
  let _w = 1, _h = 1;
  let _data = new Uint8ClampedArray(4);
  const attrs = new Map();
  const listeners = new Map();
  const classList = createMockClassList();
  const stateOf = () => ({
    m: [1, 0, 0, 1, 0, 0],
    clip: null,
    globalAlpha: 1,
    globalCompositeOperation: "source-over",
    fillStyle: "#000000",
    strokeStyle: "#000000",
    lineWidth: 1,
    lineCap: "butt",
    lineJoin: "miter",
    miterLimit: 10,
    shadowColor: "transparent",
    shadowBlur: 0,
    shadowOffsetX: 0,
    shadowOffsetY: 0,
    font: "14px sans-serif",
    textBaseline: "alphabetic",
    textAlign: "left",
  });
  let st = stateOf();
  const stack = [];
  let polys = [];
  let curPoly = null;
  let lastPt = [0, 0];

  const tx = (x, y) => [st.m[0] * x + st.m[2] * y + st.m[4], st.m[1] * x + st.m[3] * y + st.m[5]];
  const sampleStyle = (style, px, py) => {
    if (style instanceof SoftGradient) {
      const inv = invertMat(st.m);
      const lx = inv[0] * px + inv[2] * py + inv[4];
      const ly = inv[1] * px + inv[3] * py + inv[5];
      return style.sample(lx, ly);
    }
    return parseCssColor(style);
  };
  const writePx = (px, py, style, alphaOverride = null) => {
    const x = px | 0, y = py | 0;
    if (x < 0 || y < 0 || x >= _w || y >= _h) return;
    if (st.clip && !st.clip[y * _w + x]) return;
    const rgba = Array.isArray(style) ? style : sampleStyle(style, x + 0.5, y + 0.5);
    const a = (alphaOverride !== null ? alphaOverride : rgba[3]) * st.globalAlpha;
    if (a <= 0 && st.globalCompositeOperation === "source-over") return;
    blendPixel(_data, (y * _w + x) * 4, rgba[0] / 255, rgba[1] / 255, rgba[2] / 255, a, st.globalCompositeOperation);
  };
  const applyShadowForMask = (maskFn) => {
    const srgba = parseCssColor(st.shadowColor);
    if (srgba[3] <= 0) return;
    const fillRgba = Array.isArray(st.fillStyle) ? st.fillStyle : parseCssColor(String(st.fillStyle));
    const casterAlpha = Number.isFinite(fillRgba[3]) ? fillRgba[3] : 1;
    const baseAlpha = srgba[3] * casterAlpha;
    if (baseAlpha <= 0) return;
    const blur = Math.max(0, Math.round(st.shadowBlur));
    const ox = st.shadowOffsetX || 0;
    const oy = st.shadowOffsetY || 0;
    const step = blur > 8 ? Math.max(1, Math.floor(blur / 4)) : 1;
    const rad = Math.max(0, blur);
    for (let y = 0; y < _h; y++) {
      for (let x = 0; x < _w; x++) {
        if (st.clip && !st.clip[y * _w + x]) continue;
        if (rad === 0) {
          if (maskFn(x + 0.5 - ox, y + 0.5 - oy)) {
            writePx(x, y, srgba, baseAlpha);
          }
          continue;
        }
        let sum = 0, cnt = 0;
        for (let dy = -rad; dy <= rad; dy += step) {
          for (let dx = -rad; dx <= rad; dx += step) {
            cnt += 1;
            if (maskFn(x + 0.5 - ox + dx, y + 0.5 - oy + dy)) sum += 1;
          }
        }
        if (sum > 0) {
          writePx(x, y, srgba, baseAlpha * (sum / cnt));
        }
      }
    }
  };

  const ctx = {
    get globalAlpha() { return st.globalAlpha; },
    set globalAlpha(v) { st.globalAlpha = Number(v); },
    get globalCompositeOperation() { return st.globalCompositeOperation; },
    set globalCompositeOperation(v) { st.globalCompositeOperation = String(v); },
    get fillStyle() { return st.fillStyle; },
    set fillStyle(v) { st.fillStyle = v; },
    get strokeStyle() { return st.strokeStyle; },
    set strokeStyle(v) { st.strokeStyle = v; },
    get lineWidth() { return st.lineWidth; },
    set lineWidth(v) { st.lineWidth = Number(v); },
    get lineCap() { return st.lineCap; },
    set lineCap(v) { st.lineCap = String(v); },
    get lineJoin() { return st.lineJoin; },
    set lineJoin(v) { st.lineJoin = String(v); },
    get miterLimit() { return st.miterLimit; },
    set miterLimit(v) { st.miterLimit = Number(v); },
    get shadowColor() { return st.shadowColor; },
    set shadowColor(v) { st.shadowColor = String(v); },
    get shadowBlur() { return st.shadowBlur; },
    set shadowBlur(v) { st.shadowBlur = Number(v); },
    get shadowOffsetX() { return st.shadowOffsetX; },
    set shadowOffsetX(v) { st.shadowOffsetX = Number(v); },
    get shadowOffsetY() { return st.shadowOffsetY; },
    set shadowOffsetY(v) { st.shadowOffsetY = Number(v); },
    get font() { return st.font; },
    set font(v) { st.font = String(v); },
    get textBaseline() { return st.textBaseline; },
    set textBaseline(v) { st.textBaseline = String(v); },
    get textAlign() { return st.textAlign; },
    set textAlign(v) { st.textAlign = String(v); },
    save() {
      stack.push({ ...st, m: st.m.slice(), clip: st.clip ? st.clip.slice() : null });
    },
    restore() {
      if (stack.length > 0) st = stack.pop();
    },
    setTransform(a, b, c, d, e, f) { st.m = [a, b, c, d, e, f]; },
    transform(a, b, c, d, e, f) { st.m = mulMat(st.m, a, b, c, d, e, f); },
    scale(sx, sy) { st.m = mulMat(st.m, sx, 0, 0, sy, 0, 0); },
    translate(dx, dy) { st.m = mulMat(st.m, 1, 0, 0, 1, dx, dy); },
    beginPath() { polys = []; curPoly = null; },
    moveTo(x, y) {
      const p = tx(x, y);
      curPoly = [p];
      polys.push(curPoly);
      lastPt = [x, y];
    },
    lineTo(x, y) {
      const p = tx(x, y);
      if (!curPoly) { curPoly = [p]; polys.push(curPoly); }
      else curPoly.push(p);
      lastPt = [x, y];
    },
    rect(x, y, w, h) {
      const p0 = tx(x, y), p1 = tx(x + w, y), p2 = tx(x + w, y + h), p3 = tx(x, y + h);
      polys.push([p0, p1, p2, p3]);
      curPoly = null;
      lastPt = [x, y];
    },
    quadraticCurveTo(cx, cy, x, y) {
      const [x0, y0] = lastPt;
      if (!curPoly) { curPoly = [tx(x0, y0)]; polys.push(curPoly); }
      const steps = 10;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps, mt = 1 - t;
        curPoly.push(tx(mt * mt * x0 + 2 * mt * t * cx + t * t * x, mt * mt * y0 + 2 * mt * t * cy + t * t * y));
      }
      lastPt = [x, y];
    },
    bezierCurveTo(c1x, c1y, c2x, c2y, x, y) {
      const [x0, y0] = lastPt;
      if (!curPoly) { curPoly = [tx(x0, y0)]; polys.push(curPoly); }
      const steps = 12;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps, mt = 1 - t;
        curPoly.push(tx(
          mt * mt * mt * x0 + 3 * mt * mt * t * c1x + 3 * mt * t * t * c2x + t * t * t * x,
          mt * mt * mt * y0 + 3 * mt * mt * t * c1y + 3 * mt * t * t * c2y + t * t * t * y
        ));
      }
      lastPt = [x, y];
    },
    closePath() { curPoly = null; },
    clip(rule = "nonzero") {
      const next = new Uint8Array(_w * _h);
      const prev = st.clip;
      for (let y = 0; y < _h; y++) {
        for (let x = 0; x < _w; x++) {
          const i = y * _w + x;
          if (prev && !prev[i]) continue;
          if (pointInPolys(x + 0.5, y + 0.5, polys, rule)) next[i] = 1;
        }
      }
      st.clip = next;
    },
    clearRect(x, y, w, h) {
      const p0 = tx(x, y), p1 = tx(x + w, y), p2 = tx(x + w, y + h), p3 = tx(x, y + h);
      const poly = [p0, p1, p2, p3];
      const minX = Math.max(0, Math.floor(Math.min(p0[0], p1[0], p2[0], p3[0])));
      const maxX = Math.min(_w, Math.ceil(Math.max(p0[0], p1[0], p2[0], p3[0])));
      const minY = Math.max(0, Math.floor(Math.min(p0[1], p1[1], p2[1], p3[1])));
      const maxY = Math.min(_h, Math.ceil(Math.max(p0[1], p1[1], p2[1], p3[1])));
      for (let py = minY; py < maxY; py++) {
        for (let px = minX; px < maxX; px++) {
          const i = py * _w + px;
          if (st.clip && !st.clip[i]) continue;
          if (pointInPolys(px + 0.5, py + 0.5, [poly], "nonzero")) {
            const o = i * 4;
            _data[o] = 0; _data[o + 1] = 0; _data[o + 2] = 0; _data[o + 3] = 0;
          }
        }
      }
    },
    fillRect(x, y, w, h) {
      const p0 = tx(x, y), p1 = tx(x + w, y), p2 = tx(x + w, y + h), p3 = tx(x, y + h);
      const poly = [p0, p1, p2, p3];
      const minX = Math.max(0, Math.floor(Math.min(p0[0], p1[0], p2[0], p3[0])));
      const maxX = Math.min(_w, Math.ceil(Math.max(p0[0], p1[0], p2[0], p3[0])));
      const minY = Math.max(0, Math.floor(Math.min(p0[1], p1[1], p2[1], p3[1])));
      const maxY = Math.min(_h, Math.ceil(Math.max(p0[1], p1[1], p2[1], p3[1])));
      for (let py = minY; py < maxY; py++) {
        for (let px = minX; px < maxX; px++) {
          if (pointInPolys(px + 0.5, py + 0.5, [poly], "nonzero")) {
            writePx(px, py, st.fillStyle);
          }
        }
      }
    },
    strokeRect(x, y, w, h) {
      const saved = polys;
      polys = [[tx(x, y), tx(x + w, y), tx(x + w, y + h), tx(x, y + h)]];
      this.stroke();
      polys = saved;
    },
    fill(rule = "nonzero") {
      const snap = polys;
      if (parseCssColor(st.shadowColor)[3] > 0) {
        applyShadowForMask((px, py) => pointInPolys(px, py, snap, rule));
      }
      for (let py = 0; py < _h; py++) {
        for (let px = 0; px < _w; px++) {
          if (pointInPolys(px + 0.5, py + 0.5, snap, rule)) {
            writePx(px, py, st.fillStyle);
          }
        }
      }
    },
    stroke() {
      const scaleAvg = Math.max(1e-6, (Math.hypot(st.m[0], st.m[1]) + Math.hypot(st.m[2], st.m[3])) * 0.5);
      const halfW = Math.max(0.5, st.lineWidth * scaleAvg * 0.5);
      for (let py = 0; py < _h; py++) {
        for (let px = 0; px < _w; px++) {
          let hit = false;
          for (const poly of polys) {
            if (poly.length < 2) continue;
            for (let i = 0; i < poly.length; i++) {
              const a = poly[i], b = poly[(i + 1) % poly.length];
              if (distToSegment(px + 0.5, py + 0.5, a[0], a[1], b[0], b[1]) <= halfW) {
                hit = true;
                break;
              }
            }
            if (hit) break;
          }
          if (hit) writePx(px, py, st.strokeStyle);
        }
      }
    },
    createLinearGradient(x0, y0, x1, y1) { return new SoftGradient("linear", [x0, y0, x1, y1]); },
    createRadialGradient(x0, y0, r0, x1, y1, r1) { return new SoftGradient("radial", [x0, y0, r0, x1, y1, r1]); },
    measureText(str) {
      const fm = st.font.match(/(\d+(?:\.\d+)?)px/);
      const fs = fm ? Number(fm[1]) : 14;
      return { width: String(str).length * fs * 0.55 };
    },
    fillText(str, x, y) {
      const s = String(str ?? "");
      if (!s) return;
      const fm = st.font.match(/(\d+(?:\.\d+)?)px/);
      const fs = fm ? Number(fm[1]) : 14;
      const w = Math.max(2, s.length * fs * 0.55);
      this.fillRect(x, y - fs * 0.75, w, Math.max(2, fs * 0.75));
    },
    drawImage(src, sx, sy, sw, sh, dx, dy, dw, dh) {
      if (!src) return;
      let sW = 0, sH = 0, sData = null;
      if (src._rawData) { sW = src.width; sH = src.height; sData = src._rawData; }
      else if (src.data && src.width > 0 && src.height > 0) { sW = src.width; sH = src.height; sData = src.data; }
      else if (src._decodedRgba && src.naturalWidth > 0) { sW = src.naturalWidth; sH = src.naturalHeight; sData = src._decodedRgba; }
      if (!sData || sW <= 0 || sH <= 0) return;
      if (arguments.length === 5) { dx = sx; dy = sy; dw = sw; dh = sh; sx = 0; sy = 0; sw = sW; sh = sH; }
      else if (arguments.length === 3) { dx = sx; dy = sy; dw = sW; dh = sH; sx = 0; sy = 0; sw = sW; sh = sH; }
      const p0 = tx(dx, dy), p1 = tx(dx + dw, dy), p2 = tx(dx + dw, dy + dh), p3 = tx(dx, dy + dh);
      const minX = Math.max(0, Math.floor(Math.min(p0[0], p1[0], p2[0], p3[0])));
      const maxX = Math.min(_w, Math.ceil(Math.max(p0[0], p1[0], p2[0], p3[0])));
      const minY = Math.max(0, Math.floor(Math.min(p0[1], p1[1], p2[1], p3[1])));
      const maxY = Math.min(_h, Math.ceil(Math.max(p0[1], p1[1], p2[1], p3[1])));
      const inv = invertMat(st.m);
      for (let py = minY; py < maxY; py++) {
        for (let px = minX; px < maxX; px++) {
          const lx = inv[0] * (px + 0.5) + inv[2] * (py + 0.5) + inv[4];
          const ly = inv[1] * (px + 0.5) + inv[3] * (py + 0.5) + inv[5];
          if (lx < dx || lx >= dx + dw || ly < dy || ly >= dy + dh) continue;
          const u = (lx - dx) / dw;
          const v = (ly - dy) / dh;
          const ix = Math.max(0, Math.min(sW - 1, Math.floor(sx + u * sw)));
          const iy = Math.max(0, Math.min(sH - 1, Math.floor(sy + v * sh)));
          const o = (iy * sW + ix) * 4;
          writePx(px, py, [sData[o], sData[o + 1], sData[o + 2], sData[o + 3] / 255]);
        }
      }
    },
    createImageData(w, h) { return { width: w, height: h, data: new Uint8ClampedArray(w * h * 4) }; },
    putImageData(imgData, dx, dy) {
      for (let y = 0; y < imgData.height; y++) {
        for (let x = 0; x < imgData.width; x++) {
          const px = dx + x, py = dy + y;
          if (px < 0 || py < 0 || px >= _w || py >= _h) continue;
          const so = (y * imgData.width + x) * 4, d = (py * _w + px) * 4;
          _data[d] = imgData.data[so]; _data[d + 1] = imgData.data[so + 1];
          _data[d + 2] = imgData.data[so + 2]; _data[d + 3] = imgData.data[so + 3];
        }
      }
    },
    getImageData(x, y, w, h) {
      const out = new Uint8ClampedArray(w * h * 4);
      for (let j = 0; j < h; j++) {
        for (let i = 0; i < w; i++) {
          const px = x + i, py = y + j;
          if (px < 0 || py < 0 || px >= _w || py >= _h) continue;
          const so = (py * _w + px) * 4, d = (j * w + i) * 4;
          out[d] = _data[so]; out[d + 1] = _data[so + 1]; out[d + 2] = _data[so + 2]; out[d + 3] = _data[so + 3];
        }
      }
      return { width: w, height: h, data: out };
    },
  };

  return {
    tagName: tag.toUpperCase(),
    get width() { return _w; },
    set width(v) { _w = Math.max(1, v | 0); _data = new Uint8ClampedArray(_w * _h * 4); st = stateOf(); stack.length = 0; },
    get height() { return _h; },
    set height(v) { _h = Math.max(1, v | 0); _data = new Uint8ClampedArray(_w * _h * 4); st = stateOf(); stack.length = 0; },
    get _rawData() { return _data; },
    classList,
    style: { position: "", left: "", top: "", width: "", height: "", display: "" },
    parentNode: null,
    children: [],
    setAttribute: (k, v) => attrs.set(k, String(v)),
    getAttribute: (k) => attrs.get(k) ?? null,
    removeAttribute: (k) => attrs.delete(k),
    addEventListener: (t, fn) => { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
    removeEventListener: (t, fn) => { const a = listeners.get(t); if (a) { const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); } },
    getContext: (kind) => (kind === "2d" ? ctx : null),
  };
}

function makeDom() {
  const byId = new Map();
  const makeEl = (tag) => {
    if (String(tag).toLowerCase() === "canvas") return makeSoftCanvas("canvas");
    const attrs = new Map();
    const listeners = [];
    const el = {
      tagName: String(tag).toUpperCase(),
      className: "",
      classList: createMockClassList(),
      style: { touchAction: "", position: "", left: "", top: "", width: "", height: "", pointerEvents: "" },
      children: [],
      parentNode: null,
      hidden: false,
      textContent: "",
      scrollLeft: 0,
      scrollTop: 0,
      scrollWidth: 400,
      scrollHeight: 1200,
      clientWidth: 390,
      clientHeight: 844,
      capturedPointers: new Set(),
      setAttribute(k, v) { attrs.set(k, String(v)); if (k === "id") byId.set(String(v), el); },
      getAttribute: (k) => attrs.get(k) ?? null,
      removeAttribute: (k) => attrs.delete(k),
      appendChild(child) {
        if (child.parentNode && child.parentNode.removeChild) child.parentNode.removeChild(child);
        child.parentNode = el;
        el.children.push(child);
        return child;
      },
      insertBefore(child, ref) {
        if (child.parentNode && child.parentNode.removeChild) child.parentNode.removeChild(child);
        child.parentNode = el;
        const idx = ref ? el.children.indexOf(ref) : -1;
        if (idx >= 0) el.children.splice(idx, 0, child);
        else el.children.push(child);
        return child;
      },
      removeChild(child) {
        const i = el.children.indexOf(child);
        if (i >= 0) { el.children.splice(i, 1); child.parentNode = null; }
      },
      addEventListener(type, fn, capture = false) { listeners.push({ type, fn, capture: Boolean(capture) }); },
      removeEventListener(type, fn, capture = false) {
        const i = listeners.findIndex((r) => r.type === type && r.fn === fn && r.capture === Boolean(capture));
        if (i >= 0) listeners.splice(i, 1);
      },
      dispatchEvent(ev) {
        if (!ev.target) ev.target = el;
        let defaultPrevented = false;
        let stopped = false;
        ev.preventDefault = () => { defaultPrevented = true; ev.defaultPrevented = true; };
        ev.stopPropagation = () => { stopped = true; };
        for (const r of listeners.filter((x) => x.type === ev.type && x.capture).slice()) r.fn(ev);
        if (!stopped) {
          for (const r of listeners.filter((x) => x.type === ev.type && !x.capture).slice()) r.fn(ev);
        }
        return { defaultPrevented, stopped };
      },
      setPointerCapture(pid) { el.capturedPointers.add(pid); },
      releasePointerCapture(pid) { el.capturedPointers.delete(pid); },
      getBoundingClientRect() {
        const parsePx = (s) => Number.parseFloat(s) || 0;
        const scale = Number(el._visualScale || 1);
        return {
          left: parsePx(el.style.left) * scale,
          top: parsePx(el.style.top) * scale,
          width: parsePx(el.style.width) * scale,
          height: parsePx(el.style.height) * scale,
        };
      },
    };
    return el;
  };
  const viewport = makeEl("div");
  viewport.setAttribute("id", "basis-viewport");
  const doc = {
    viewport,
    body: makeEl("body"),
    createElement: (tag) => makeEl(tag),
    getElementById: (id) => byId.get(id) ?? null,
    _register: (id, el) => { el.setAttribute("id", id); return el; },
  };
  return doc;
}

// ---------------- LCDS Binary Frame Builder Helper ----------------
class LcdsBuilder {
  constructor() { this.chunks = []; this.damage = []; this.cmds = []; }
  addDamage(x, y, w, h) { this.damage.push([x, y, w, h]); return this; }
  addOp(opcode, writer) {
    const body = [];
    const pushI32 = (v) => { const b = new Uint8Array(4); new DataView(b.buffer).setInt32(0, v, true); body.push(b); };
    const pushF64 = (v) => { const b = new Uint8Array(8); new DataView(b.buffer).setFloat64(0, v, true); body.push(b); };
    const pushRect = (x, y, w, h) => { pushF64(x); pushF64(y); pushF64(w); pushF64(h); };
    const pushRadii = (r) => { for (let i = 0; i < 8; i++) pushF64(r); };
    const pushColor = (r, g, b, a) => { pushF64(r); pushF64(g); pushF64(b); pushF64(a); };
    const pushSolid = (r, g, b, a) => { pushI32(1); pushI32(0); pushColor(r, g, b, a); };
    const pushStroke = (w, align, paintFn) => { pushF64(w); pushF64(4); pushI32(0); pushI32(0); pushI32(align); pushI32(0); paintFn(); };
    writer({ pushI32, pushF64, pushRect, pushRadii, pushColor, pushSolid, pushStroke });
    const payLen = body.reduce((s, b) => s + b.byteLength, 0);
    const recLen = 8 + payLen;
    const out = new Uint8Array(recLen);
    const dv = new DataView(out.buffer);
    dv.setInt32(0, opcode, true);
    dv.setInt32(4, recLen, true);
    let off = 8;
    for (const b of body) { out.set(b, off); off += b.byteLength; }
    this.cmds.push(out);
    return this;
  }
  build(flags = 0) {
    const total = 24 + this.damage.length * 32 + this.cmds.reduce((s, c) => s + c.byteLength, 0);
    const out = new Uint8Array(total);
    const dv = new DataView(out.buffer);
    dv.setUint32(0, lc.LOCUS_WIRE_MAGIC, true);
    dv.setInt32(4, lc.LOCUS_WIRE_VERSION, true);
    dv.setInt32(8, this.damage.length, true);
    dv.setInt32(12, this.cmds.length, true);
    dv.setInt32(16, total, true);
    dv.setInt32(20, flags, true);
    let off = 24;
    for (const [x, y, w, h] of this.damage) {
      dv.setFloat64(off, x, true); dv.setFloat64(off + 8, y, true);
      dv.setFloat64(off + 16, w, true); dv.setFloat64(off + 24, h, true);
      off += 32;
    }
    for (const c of this.cmds) { out.set(c, off); off += c.byteLength; }
    return out;
  }
}

const pxAt = (canvas, x, y) => {
  const d = canvas.getContext("2d").getImageData(x, y, 1, 1).data;
  return [d[0], d[1], d[2], d[3]];
};
const diffPixels = (a, b) => {
  assert.equal(a.width, b.width);
  assert.equal(a.height, b.height);
  const da = a.getContext("2d").getImageData(0, 0, a.width, a.height).data;
  const db = b.getContext("2d").getImageData(0, 0, b.width, b.height).data;
  let diff = 0;
  for (let i = 0; i < da.length; i += 4) {
    if (da[i] !== db[i] || da[i + 1] !== db[i + 1] || da[i + 2] !== db[i + 2] || da[i + 3] !== db[i + 3]) diff += 1;
  }
  return diff;
};

// ---------------- Check 1/5: Authoritative 17/17 LCDS opcodes & negative wire rejection ----------------
{
  const hdrText = fs.readFileSync(path.join(basisRoot, "platforms/shared/basis_ui_canvas.h"), "utf8");
  const authOps = [];
  for (const m of hdrText.matchAll(/BASIS_LOCUS_OP_[A-Z0-9_]+\s*=\s*(\d+)/g)) {
    authOps.push(Number(m[1]));
  }
  authOps.sort((a, b) => a - b);
  assert.equal(authOps.length, 17, "authoritative header must declare exactly 17 LCDS opcodes");
  for (const op of authOps) {
    assert(lc.LOCUS_OP_NAMES[op], `missing LOCUS_OP_NAMES mapping for opcode ${op}`);
  }
  assert.equal(Object.keys(lc.LOCUS_OP_NAMES).length, 17, "must not contain extra unknown opcodes");
  assert.equal(Object.keys(lc.LocusOp).length, 17);

  // Dimension limits & non-finite rejection
  assert.equal(lc.computeBackingSize(100, 50, 2).width, 200);
  assert.equal(lc.computeBackingSize(100, 50, 2).height, 100);
  assert.equal(lc.computeBackingSize(16385, 10, 1).ok, false);
  assert.equal(lc.computeBackingSize(100, NaN, 1).ok, false);
  assert.equal(lc.computeBackingSize(Infinity, 10, 1).ok, false);
  assert.equal(lc.computeBackingSize(0, 10, 1).ok, false);

  // Valid baseline frame
  const okWire = new LcdsBuilder()
    .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 10, 10); w.pushSolid(1, 0, 0, 1); })
    .build();
  assert.equal(lc.validateAndDecodeLocusFrame(okWire, []).ok, true);

  // Negative mutations: bad magic, bad version, unaligned, bad flags, unknown opcode, unbalanced stack, unauthorized text
  const mut = (fn) => { const c = okWire.slice(); fn(new DataView(c.buffer), c); return c; };
  assert.equal(lc.validateAndDecodeLocusFrame(mut((dv) => dv.setUint32(0, 0xdeadbeef, true))).ok, false);
  assert.equal(lc.validateAndDecodeLocusFrame(mut((dv) => dv.setInt32(4, 99, true))).ok, false);
  assert.equal(lc.validateAndDecodeLocusFrame(okWire.subarray(0, okWire.byteLength - 4)).ok, false);
  assert.equal(lc.validateAndDecodeLocusFrame(mut((dv) => dv.setInt32(20, 2, true))).ok, false);
  assert.equal(lc.validateAndDecodeLocusFrame(mut((dv) => dv.setInt32(24, 99, true))).ok, false);

  const unbal = new LcdsBuilder()
    .addOp(lc.LocusOp.PushTransform, (w) => { w.pushF64(1); w.pushF64(0); w.pushF64(0); w.pushF64(1); w.pushF64(0); w.pushF64(0); })
    .build();
  assert.equal(lc.validateAndDecodeLocusFrame(unbal).error, "UNBALANCED_STACK");

  const authTextWire = new LcdsBuilder()
    .addOp(lc.LocusOp.DrawTextRun, (w) => {
      w.pushI32(42); w.pushI32(0); w.pushF64(0);
      w.pushRect(0, 0, 50, 20); w.pushColor(0, 0, 0, 1);
      w.pushI32(0); w.pushI32(0); w.pushColor(0, 0, 0, 0); w.pushF64(1);
    }).build();
  assert.equal(lc.validateAndDecodeLocusFrame(authTextWire, [1, 2, 3]).error, "UNAUTHORIZED_TEXT");
  assert.equal(lc.validateAndDecodeLocusFrame(authTextWire, [1, 42]).ok, true);

  console.log("    [PASS] M-01 1/5: 17/17 authoritative LCDS opcodes verified (unknown=0) & malformed frames rejected.");
}

// ---------------- Check 2/5: 17/17 LCDS instruction pixel readback & Section 4.1 damage union contract ----------------
{
  const c = makeSoftCanvas();
  const b = lc.createCanvasBackingState(c);
  const { createTextMeasurer } = await import(pathToFileURL(path.join(basisRoot, "platforms/web_ui/text_measurer.js")).href);
  const measurer = createTextMeasurer({ createCanvas: () => makeSoftCanvas() });
  const tid = measurer.shape("Hi", 12, false, 0, 700);
  const rgbaImg = { width: 2, height: 2, data: new Uint8ClampedArray([255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 0, 255]) };
  const resolveImage = (id) => (id === 7 ? { ready: true, source: rgbaImg, width: 2, height: 2 } : { ready: false, pending: true });

  // Build ONE frame exercising ALL 17 LCDS opcodes!
  const all17 = new LcdsBuilder()
    .addOp(lc.LocusOp.PushTransform, (w) => { w.pushF64(1); w.pushF64(0); w.pushF64(0); w.pushF64(1); w.pushF64(0); w.pushF64(0); })
    .addOp(lc.LocusOp.PushClipRect, (w) => w.pushRect(0, 0, 64, 64))
    .addOp(lc.LocusOp.PushClipRoundedRect, (w) => { w.pushRect(0, 0, 64, 64); w.pushRadii(4); })
    .addOp(lc.LocusOp.PushClipPath, (w) => { w.pushI32(0); w.pushI32(5); w.pushI32(0); w.pushI32(0); w.pushF64(0); w.pushF64(0); w.pushI32(1); w.pushI32(0); w.pushF64(64); w.pushF64(0); w.pushI32(1); w.pushI32(0); w.pushF64(64); w.pushF64(64); w.pushI32(1); w.pushI32(0); w.pushF64(0); w.pushF64(64); w.pushI32(4); w.pushI32(0); })
    .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(2, 2, 16, 16); w.pushSolid(1, 0, 0, 1); })
    .addOp(lc.LocusOp.DrawRectStroke, (w) => { w.pushRect(20, 2, 12, 12); w.pushStroke(2, lc.LocusStrokeAlign.Inside, () => w.pushSolid(0, 1, 0, 1)); })
    .addOp(lc.LocusOp.DrawRoundedRectFill, (w) => { w.pushRect(2, 22, 16, 16); w.pushRadii(4); w.pushI32(2); w.pushI32(2); w.pushF64(2); w.pushF64(22); w.pushF64(18); w.pushF64(38); w.pushF64(0); w.pushColor(0, 0, 1, 1); w.pushF64(1); w.pushColor(0, 1, 1, 1); })
    .addOp(lc.LocusOp.DrawRoundedRectStroke, (w) => { w.pushRect(22, 22, 14, 14); w.pushRadii(3); w.pushStroke(2, lc.LocusStrokeAlign.Outside, () => w.pushSolid(1, 1, 0, 1)); })
    .addOp(lc.LocusOp.DrawBoxShadow, (w) => { w.pushRect(42, 22, 12, 12); w.pushRadii(2); w.pushF64(2); w.pushF64(2); w.pushF64(1); w.pushF64(0); w.pushColor(0, 0, 0, 1); w.pushI32(0); w.pushI32(0); })
    .addOp(lc.LocusOp.DrawPathFill, (w) => { w.pushI32(1); w.pushI32(4); w.pushI32(0); w.pushI32(0); w.pushF64(2); w.pushF64(44); w.pushI32(1); w.pushI32(0); w.pushF64(16); w.pushF64(44); w.pushI32(1); w.pushI32(0); w.pushF64(9); w.pushF64(58); w.pushI32(4); w.pushI32(0); w.pushI32(3); w.pushI32(2); w.pushF64(9); w.pushF64(50); w.pushF64(10); w.pushF64(0); w.pushColor(1, 0, 1, 1); w.pushF64(1); w.pushColor(0.2, 0, 0.2, 1); })
    .addOp(lc.LocusOp.DrawPathStroke, (w) => { w.pushI32(0); w.pushI32(3); w.pushI32(0); w.pushI32(0); w.pushF64(20); w.pushF64(44); w.pushI32(2); w.pushI32(0); w.pushF64(28); w.pushF64(58); w.pushF64(34); w.pushF64(44); w.pushI32(3); w.pushI32(0); w.pushF64(36); w.pushF64(48); w.pushF64(38); w.pushF64(54); w.pushF64(40); w.pushF64(50); w.pushStroke(2, lc.LocusStrokeAlign.Center, () => w.pushSolid(1, 0.5, 0, 1)); })
    .addOp(lc.LocusOp.PushOpacityLayer, (w) => { w.pushF64(0.5); w.pushRect(40, 2, 16, 16); w.pushI32(lc.LocusBlendMode.Multiply); w.pushI32(0); })
    .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(40, 2, 16, 16); w.pushSolid(0, 0.8, 0.8, 1); })
    .addOp(lc.LocusOp.PopOpacityLayer, () => {})
    .addOp(lc.LocusOp.DrawTextRun, (w) => { w.pushI32(tid); w.pushI32(1); w.pushF64(52); w.pushRect(42, 42, 20, 16); w.pushColor(1, 1, 1, 1); w.pushI32(lc.LocusTextDecoration.Underline); w.pushI32(1); w.pushColor(1, 0, 0, 1); w.pushF64(1); })
    .addOp(lc.LocusOp.DrawImage, (w) => { w.pushI32(7); w.pushI32(lc.LocusImageFit.Fill); w.pushI32(0); w.pushI32(0); w.pushRect(50, 4, 10, 10); w.pushRect(0, 0, 0, 0); w.pushRadii(0); })
    .addOp(lc.LocusOp.PopClip, () => {})
    .addOp(lc.LocusOp.PopClip, () => {})
    .addOp(lc.LocusOp.PopClip, () => {})
    .addOp(lc.LocusOp.PopTransform, () => {})
    .build();

  const res17 = lc.applyLocusFrameToBacking(b, {
    logicalWidth: 64, logicalHeight: 64, scale: 1, fullRedraw: true, activeTextIds: [tid], wireBytes: all17,
  }, { createCanvas: () => makeSoftCanvas(), measurer, resolveImage });
  assert.equal(res17.ok, true);
  assert.equal(res17.rendered, true);
  for (let op = 1; op <= 17; op++) {
    assert(b.opCounts[op] >= 1, `LCDS opcode ${op} must be executed at least once`);
  }
  assert.deepEqual(pxAt(c, 8, 8), [255, 0, 0, 255], "DrawRectFill red pixel");
  assert.deepEqual(pxAt(c, 20, 6), [0, 255, 0, 255], "DrawRectStroke Inside green pixel");
  assert.deepEqual(pxAt(c, 52, 6), [255, 0, 0, 255], "DrawImage RGBA8 top-left red pixel");
  assert.deepEqual(pxAt(c, 57, 11), [255, 255, 0, 255], "DrawImage RGBA8 bottom-right yellow pixel");
  assert.equal(measurer.getStats().drawInFlightCount, 0, "Party 4 drawInFlight must drain to 0 after draw");

  // Party 4 drawInFlight protection test: retire layout while DrawTextRun active keeps entry alive until endDrawFlight.
  assert.equal(measurer.beginDrawFlight(tid), true);
  assert.equal(measurer.retire(tid), true);
  assert.equal(measurer.liveCount(), 1, "drawInFlight must keep shaped text alive after layout retire");
  assert.equal(measurer.endDrawFlight(tid), true);
  assert.equal(measurer.liveCount(), 0, "shaped text must free once all 4 parties drop");

  // Section 4.1 overlapping damage rect zero double-blending + incremental vs full diff_pixels === 0!
  const cInc = makeSoftCanvas();
  const bInc = lc.createCanvasBackingState(cInc);
  const cFull = makeSoftCanvas();
  const bFull = lc.createCanvasBackingState(cFull);
  const overlapWire = new LcdsBuilder()
    .addDamage(0, 0, 20, 20)
    .addDamage(10, 0, 20, 20)
    .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 30, 20); w.pushSolid(1, 0, 0, 0.5); })
    .build();
  lc.applyLocusFrameToBacking(bInc, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: false, activeTextIds: [], wireBytes: overlapWire });
  lc.applyLocusFrameToBacking(bFull, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: overlapWire });
  assert.equal(diffPixels(cInc, cFull), 0, "incremental overlapping damage must match full redraw bit-for-bit");
  assert.equal(pxAt(cInc, 15, 10)[3], 128, "overlapping damage pixel must NOT double-blend (expected alpha 128, got single pass)");

  // Empty command damage clear (deleting last primitive!)
  const clearDmgWire = new LcdsBuilder().addDamage(0, 0, 10, 10).build();
  lc.applyLocusFrameToBacking(bInc, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: false, activeTextIds: [], wireBytes: clearDmgWire });
  assert.deepEqual(pxAt(cInc, 5, 5), [0, 0, 0, 0], "empty-command damage rect must clear pixels to transparent");
  assert.equal(pxAt(cInc, 25, 10)[3], 128, "pixels outside damage rect must stay untouched");

  // wireLen === 0 without fullRedraw preserves pixels; damage=0 && cmd=0 skips!
  const beforeSkip = bInc.renderCount;
  lc.applyLocusFrameToBacking(bInc, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: false, activeTextIds: [], wireBytes: new Uint8Array(0) });
  assert.equal(bInc.renderCount, beforeSkip);
  assert.equal(pxAt(cInc, 25, 10)[3], 128, "wireLen=0 must preserve existing backing pixels");
  const noopWire = new LcdsBuilder().build();
  const rNoop = lc.applyLocusFrameToBacking(bInc, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: false, activeTextIds: [], wireBytes: noopWire });
  assert.equal(rNoop.skipped, true);

  // Oversized dimension >16384 clears backing & reports error
  const rBig = lc.applyLocusFrameToBacking(bInc, { logicalWidth: 20000, logicalHeight: 20, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: new Uint8Array(0) });
  assert.equal(rBig.ok, false);
  assert.equal(bInc.physW, 0);

  console.log("    [PASS] M-01 2/5: All 17/17 LCDS opcodes rendered, Party 4 drawInFlight verified, zero double-blend & diff_pixels===0.");
}

// ---------------- Helpers to build minimal Downlink frames ----------------
function makeDownlink(seq, fullSync, ops) {
  const payLen = ops.reduce((s, o) => s + o.byteLength, 0);
  const total = 32 + payLen;
  const out = new Uint8Array(total);
  const dv = new DataView(out.buffer);
  dv.setUint32(0, wire.DOWNLINK_MAGIC, true);
  dv.setInt32(4, wire.PROTOCOL_VERSION, true);
  dv.setUint32(8, total, true);
  dv.setInt32(12, 1, true);
  dv.setInt32(16, seq, true);
  dv.setInt32(20, fullSync ? 0 : Math.max(0, seq - 1), true);
  dv.setInt32(24, ops.length, true);
  dv.setInt32(28, fullSync ? 1 : 0, true);
  let off = 32;
  for (const o of ops) { out.set(o, off); off += o.byteLength; }
  return out;
}
function opCreateView(id, kind) {
  const b = new Uint8Array(16); const dv = new DataView(b.buffer);
  dv.setInt32(0, wire.DownlinkOp.CreateView, true); dv.setInt32(4, 16, true);
  dv.setInt32(8, id, true); dv.setInt32(12, kind, true); return b;
}
function opInsertChild(parentId, childId, index) {
  const b = new Uint8Array(24); const dv = new DataView(b.buffer);
  dv.setInt32(0, wire.DownlinkOp.InsertChild, true); dv.setInt32(4, 24, true);
  dv.setInt32(8, parentId, true); dv.setInt32(12, childId, true); dv.setInt32(16, index, true); return b;
}
function opSetLayout(id, x, y, w, h) {
  const b = new Uint8Array(48); const dv = new DataView(b.buffer);
  dv.setInt32(0, wire.DownlinkOp.SetLayoutFrame, true); dv.setInt32(4, 48, true);
  dv.setInt32(8, id, true); dv.setFloat64(16, x, true); dv.setFloat64(24, y, true);
  dv.setFloat64(32, w, true); dv.setFloat64(40, h, true); return b;
}
function opSetCanvasFrame(id, flags, lw, lh, scale, activeIds, wireBytes) {
  const idsPad = Math.ceil((48 + activeIds.length * 4) / 8) * 8;
  const total = idsPad + wireBytes.byteLength;
  const b = new Uint8Array(total); const dv = new DataView(b.buffer);
  dv.setInt32(0, wire.DownlinkOp.SetCanvasFrame, true); dv.setInt32(4, total, true);
  dv.setInt32(8, id, true); dv.setInt32(12, flags, true);
  dv.setFloat64(16, lw, true); dv.setFloat64(24, lh, true); dv.setFloat64(32, scale, true);
  dv.setInt32(40, activeIds.length, true); dv.setInt32(44, wireBytes.byteLength, true);
  for (let i = 0; i < activeIds.length; i++) dv.setInt32(48 + i * 4, activeIds[i], true);
  b.set(wireBytes, idsPad);
  return b;
}
function opSetCanvasA11yNodes(id, nodes) {
  const enc = (s) => { const u = new Uint16Array(s.length); for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i); return u; };
  const chunks = [];
  for (const n of nodes) {
    const lu = enc(n.label || ""); const vu = enc(n.value || "");
    const raw = 56 + (lu.length + vu.length) * 2;
    const al = Math.ceil(raw / 8) * 8;
    const c = new Uint8Array(al); const dv = new DataView(c.buffer);
    dv.setInt32(0, n.itemId, true); dv.setInt32(4, n.role, true); dv.setInt32(8, n.actionsMask, true);
    dv.setFloat64(16, n.x, true); dv.setFloat64(24, n.y, true); dv.setFloat64(32, n.width, true); dv.setFloat64(40, n.height, true);
    dv.setInt32(48, lu.length, true); dv.setInt32(52, vu.length, true);
    for (let i = 0; i < lu.length; i++) dv.setUint16(56 + i * 2, lu[i], true);
    for (let i = 0; i < vu.length; i++) dv.setUint16(56 + lu.length * 2 + i * 2, vu[i], true);
    chunks.push(c);
  }
  const total = 16 + chunks.reduce((s, c) => s + c.byteLength, 0);
  const b = new Uint8Array(total); const dv = new DataView(b.buffer);
  dv.setInt32(0, wire.DownlinkOp.SetCanvasA11yNodes, true); dv.setInt32(4, total, true);
  dv.setInt32(8, id, true); dv.setInt32(12, nodes.length, true);
  let off = 16;
  for (const c of chunks) { b.set(c, off); off += c.byteLength; }
  return b;
}

// ---------------- Check 3/5: Sync canvasPointer 3-bit arbitration, 0.5x scale, scroll lock/unlock & zero duplicate async events ----------------
{
  const doc = makeDom();
  const events = [];
  const cpCalls = [];
  let returnMask = wire.CANVAS_ARBITRATION_CONSUMED | wire.CANVAS_ARBITRATION_CAPTURED | wire.CANVAS_ARBITRATION_PREVENT_PARENT;
  let hostRef = null;
  const fakeBridge = {
    mount: () => 1,
    reconnect: () => 1,
    dispose: () => 1,
    enqueueEvent(inst, bytes) {
      const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
      events.push({ kind: dv.getInt32(24, true), viewId: dv.getInt32(20, true), aux: dv.getInt32(28, true), itemId: bytes.byteLength >= 36 ? dv.getInt32(32, true) : 0 });
      return 1;
    },
    canvasPointer(inst, gen, viewId, pid, kind, x, y) {
      cpCalls.push({ inst, gen, viewId, pid, kind, x, y });
      return returnMask;
    },
    flush() {
      if (hostRef && hostRef.getStats().acceptedFrames === 0) {
        const frame = makeDownlink(1, true, [
          opCreateView(1, wire.ViewKind.ScrollView),
          opCreateView(2, wire.ViewKind.CanvasView),
          opInsertChild(0, 1, 0),
          opInsertChild(1, 2, 0),
          opSetLayout(1, 0, 0, 200, 200),
          opSetLayout(2, 0, 0, 200, 200),
          opSetCanvasFrame(2, 1, 200, 200, 2, [], new LcdsBuilder().addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 50, 50); w.pushSolid(0, 0, 1, 1); }).build()),
        ]);
        hostRef.submit(frame, frame.byteLength);
      }
      return 1;
    },
  };
  const win = { requestAnimationFrame: () => 1, cancelAnimationFrame: () => {}, setTimeout, clearTimeout, addEventListener: () => {}, removeEventListener: () => {} };
  hostRef = hostMod.createBasisWebHost({ container: doc.viewport, doc, win, createCanvas: () => makeSoftCanvas(), getVisualScale: () => 0.5 });
  hostRef.mount(fakeBridge, { hostGen: 1, width: 200, height: 200, scale: 2 });
  const scrollV = hostRef.getView(1);
  const canvasV = hostRef.getView(2);
  assert.equal(canvasV.el.style.pointerEvents, "auto", "N-02: non-isolated CanvasView must accept pointer hits");
  canvasV.el._visualScale = 0.5;
  canvasV.canvasEl._visualScale = 0.5;

  // Dispatch pointerdown targeting CHILD <canvas> at 0.5x visual scale (clientX=25 => logicalX=50).
  const d1 = canvasV.el.dispatchEvent({ type: "pointerdown", pointerId: 10, target: canvasV.canvasEl, clientX: 25, clientY: 15 });
  assert.equal(cpCalls.length, 1);
  assert.equal(cpCalls[0].x, 50, "must undo 0.5x visualScale for child <canvas> target");
  assert.equal(cpCalls[0].y, 30);
  assert.equal(d1.stopped, true, "CONSUMED must call stopPropagation()");
  assert.equal(d1.defaultPrevented, true, "PREVENT_PARENT must call preventDefault()");
  assert.equal(canvasV.el.capturedPointers.has(10), true, "CAPTURED must call setPointerCapture");
  assert.equal(scrollV.el.style.touchAction, "none", "PREVENT_PARENT must lock ancestor ScrollView");
  const wEv = scrollV.el.dispatchEvent({ type: "wheel", deltaY: 50 });
  assert.equal(wEv.defaultPrevented, true, "locked ScrollView must prevent wheel scrolling");

  // Second pointer keeps lock alive when first lifts!
  canvasV.el.dispatchEvent({ type: "pointerdown", pointerId: 11, target: canvasV.el, clientX: 10, clientY: 10 });
  returnMask = wire.CANVAS_ARBITRATION_CONSUMED | wire.CANVAS_ARBITRATION_PREVENT_PARENT;
  canvasV.el.dispatchEvent({ type: "pointerup", pointerId: 10, target: canvasV.el, clientX: 25, clientY: 15 });
  assert.equal(scrollV.el.style.touchAction, "none", "scroll lock must stay held while second pointer prevents");
  returnMask = 0;
  canvasV.el.dispatchEvent({ type: "pointerup", pointerId: 11, target: canvasV.el, clientX: 10, clientY: 10 });
  assert.equal(scrollV.el.style.touchAction, "", "scroll lock must release when last preventing pointer lifts");

  const asyncPointers = events.filter((e) => e.kind === wire.UplinkKind.PointerDown || e.kind === wire.UplinkKind.PointerUp || e.kind === wire.UplinkKind.PointerCancel);
  assert.equal(asyncPointers.length, 0, "CanvasView must NEVER emit async PointerDown/Up/Cancel");

  // Reconnect releases active canvas capture/lock cleanly
  returnMask = wire.CANVAS_ARBITRATION_CONSUMED | wire.CANVAS_ARBITRATION_CAPTURED | wire.CANVAS_ARBITRATION_PREVENT_PARENT;
  canvasV.el.dispatchEvent({ type: "pointerdown", pointerId: 12, target: canvasV.el, clientX: 5, clientY: 5 });
  assert.equal(scrollV.el.style.touchAction, "none");
  assert.equal(hostRef.reconnect({ hostGen: 2, width: 200, height: 200, scale: 2 }), 1);
  assert.equal(scrollV.el.style.touchAction, "", "reconnect must release canvas scroll lock");
  assert.equal(hostRef.dispose().ok, true);
  console.log("    [PASS] M-01 3/5: Sync canvasPointer 3-bit arbitration, 0.5x scale, multi-pointer scroll lock/unlock & zero async pointer duplicates verified.");
}

// ---------------- Check 4/5: Virtual a11y nodes, Inspector focus/actions (N-01), replay.js & BackingLost recovery ----------------
{
  const doc = makeDom();
  const detailEl = doc._register("basis-inspector-detail", doc.createElement("div"));
  const overlayEl = doc._register("basis-inspector-overlay", doc.createElement("div"));
  const panelEl = doc._register("basis-inspector-panel", doc.createElement("aside"));
  const treeEl = doc._register("basis-inspector-tree", doc.createElement("div"));
  const recorded = [];
  const uplinkLog = [];
  let frameSeq = 1;
  let hostRef = null;
  let pendingRestore = false;

  const fakeBridge = {
    mount: () => 1,
    reconnect: () => 1,
    dispose: () => 1,
    enqueueEvent(inst, bytes) {
      const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
      const kind = dv.getInt32(24, true);
      const aux = dv.getInt32(28, true);
      const itemId = bytes.byteLength >= 36 ? dv.getInt32(32, true) : 0;
      uplinkLog.push({ kind, aux, itemId });
      if (kind === wire.UplinkKind.CanvasBackingLost) pendingRestore = true;
      return 1;
    },
    canvasPointer: () => 0,
    flush() {
      if (hostRef && (hostRef.getStats().acceptedFrames === 0 || pendingRestore)) {
        const isRestore = pendingRestore;
        pendingRestore = false;
        const wBytes = new LcdsBuilder().addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 80, 60); w.pushSolid(0.1, 0.6, 0.9, 1); }).build();
        const frame = makeDownlink(frameSeq++, !isRestore, [
          ...(isRestore ? [] : [opCreateView(5, wire.ViewKind.CanvasView), opInsertChild(0, 5, 0), opSetLayout(5, 10, 20, 120, 80)]),
          opSetCanvasFrame(5, 1, 120, 80, 1, [], wBytes),
          opSetCanvasA11yNodes(5, [
            { itemId: 11, role: wire.A11yRole.Adjustable, actionsMask: 15, x: 10, y: 12, width: 30, height: 24, label: "Bar 1", value: "60" },
          ]),
        ]);
        hostRef.submit(frame, frame.byteLength);
      }
      return 1;
    },
  };
  const replay = replayMod.createReplayController({ preserveState: true });
  let inspectorRef = null;
  const win = { requestAnimationFrame: () => 1, cancelAnimationFrame: () => {}, setTimeout, clearTimeout, addEventListener: () => {}, removeEventListener: () => {} };
  hostRef = hostMod.createBasisWebHost({
    container: doc.viewport, doc, win, createCanvas: () => makeSoftCanvas(),
    onEventSent: (rec) => { recorded.push(rec); replay.record(rec); },
    onFrameCommitted: () => { if (inspectorRef) inspectorRef.refresh(); },
  });
  hostRef.mount(fakeBridge, { hostGen: 1, width: 200, height: 200, scale: 1 });
  const cv = hostRef.getView(5);
  assert.equal(cv.canvasA11yLayerEl.style.pointerEvents, "none", "virtual a11y layer must be non-intrusive");
  assert.equal(cv.canvasA11yLayerEl.children.length, 1);
  assert.equal(cv.canvasA11yLayerEl.children[0].getAttribute("aria-label"), "Bar 1");

  inspectorRef = inspMod.createInspectorController({
    doc, win, getHost: () => hostRef, getEnv: () => hostRef.getEnvironment(),
    detailEl, overlayEl, panelEl, treeEl,
  });
  inspectorRef.setInspectEnabled(true);
  inspectorRef.selectCanvasA11yNode(5, 11);
  const focusBox = overlayEl.children.find((e) => e.getAttribute("data-inspect-canvas-a11y-id") === "11");
  assert(focusBox, "Inspector must highlight selected virtual canvas a11y node focus box");
  assert.equal(focusBox.style.left, "20px", "focus box must add canvas origin (10 + 10)");
  assert.equal(focusBox.style.top, "32px", "focus box must add canvas origin (20 + 12)");

  // N-01: verify Inspector Delete button sends action code 4 (NOT mask bit 8)!
  const card = detailEl.children.find((e) => e.getAttribute("data-inspector-canvas-a11y-item") === "11");
  assert(card);
  const actRow = card.children.find((e) => e.className === "basis-canvas-a11y-actions");
  const delBtn = actRow.children.find((e) => e.getAttribute("data-canvas-a11y-action-name") === "Delete");
  assert(delBtn);
  assert.equal(delBtn.getAttribute("data-canvas-a11y-action"), "4", "Delete action code must be 4 (not bit 8)");
  delBtn.dispatchEvent({ type: "click" });
  const lastUp = uplinkLog[uplinkLog.length - 1];
  assert.equal(lastUp.kind, wire.UplinkKind.CanvasA11yAction);
  assert.equal(lastUp.aux, 4, "wire CanvasA11yAction for Delete must be 4");
  assert.equal(replay.getEvents().some((e) => e.kind === wire.UplinkKind.CanvasA11yAction && e.payload.action === 4), true, "replay.js must record CanvasA11yAction");

  // BackingLost clears pixels, sends UplinkKind::CanvasBackingLost (excluded from replay), and restores on flush!
  const beforeLost = pxAt(cv.canvasEl, 10, 10);
  assert(beforeLost[3] === 255, "canvas must have opaque pixels before BackingLost");
  assert.equal(hostRef.triggerCanvasBackingLost(5), 1);
  assert.equal(uplinkLog[uplinkLog.length - 1].kind, wire.UplinkKind.CanvasBackingLost);
  assert.equal(replay.getEvents().some((e) => e.kind === wire.UplinkKind.CanvasBackingLost), false, "CanvasBackingLost must stay excluded from replay");
  hostRef.flush();
  const afterRestore = pxAt(cv.canvasEl, 10, 10);
  assert.deepEqual(afterRestore, beforeLost, "CanvasBackingLost must fully restore canvas pixels");

  // Clearing nodes removes proxy DOM cleanly
  const clearNodesFrame = makeDownlink(frameSeq++, false, [opSetCanvasA11yNodes(5, [])]);
  hostRef.submit(clearNodesFrame, clearNodesFrame.byteLength);
  assert.equal(cv.canvasA11yLayerEl.children.length, 0);

  inspectorRef.dispose();
  assert.equal(hostRef.dispose().ok, true);
  console.log("    [PASS] M-01 4/5: Virtual a11y layer, Inspector focus/actions (N-01 code 1..4), replay.js recording & BackingLost recovery verified.");
}

// ---------------- Check 5/5: Built-in nav_canvas_golden_root (3), endurance_composite_root (4) & media_forms_root (6) ----------------
{
  const loadBuiltIn = (hostAdapter) => {
    const rafQ = new Map();
    let rid = 1;
    const sb = {
      console, Uint8Array, Uint16Array, Uint32Array, Int8Array, Int16Array, Int32Array,
      Float32Array, Float64Array, DataView, ArrayBuffer, Math, Number, String, Boolean,
      Object, Array, Map, Set, JSON, Error, TypeError, RangeError, Date, Promise,
      setTimeout, clearTimeout,
      requestAnimationFrame: (cb) => { const id = rid++; rafQ.set(id, cb); return id; },
      cancelAnimationFrame: (id) => rafQ.delete(id),
      __BASIS_WEB_HOST__: hostAdapter,
    };
    sb.globalThis = sb; sb.self = sb; sb.window = sb;
    vm.runInNewContext(fs.readFileSync(builtinBundlePath, "utf8"), sb, { filename: "builtin_bundle.js" });
    return {
      bridge: sb.__BASIS_UI_BRIDGE__,
      win: sb,
      drainRaf: () => { const cbs = Array.from(rafQ.values()); rafQ.clear(); for (const cb of cbs) cb(16); },
    };
  };

  // Root 3: nav_canvas_golden_root — navigate to detail page, verify dual canvases render, drag bar, Delete clears canvas, dispose=1!
  {
    const doc = makeDom();
    const env = loadBuiltIn(null);
    const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: env.win, createCanvas: () => makeSoftCanvas() });
    assert.equal(env.bridge.selectRoot(3), 1);
    host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 1, darkMode: false });
    const openBtn = host.getViews().find((v) => v.kind === wire.ViewKind.Button && /Item #1|Telemetry|Open/i.test(v.a11yLabel || v.text || ""));
    if (openBtn) {
      openBtn.el.dispatchEvent({ type: "click" });
      env.drainRaf();
      host.flush();
    }
    const chartCv = host.findByLabel("Chart Canvas");
    const sparkCv = host.findByLabel("Mini Sparkline Canvas");
    assert(chartCv && sparkCv, "nav_canvas_golden_root must mount BOTH Chart Canvas and Mini Sparkline Canvas");
    for (const cv of [chartCv, sparkCv]) {
      assert.equal(cv.el.getAttribute("data-canvas-backing"), "true");
      assert.equal(cv.el.getAttribute("data-canvas-backing-error"), null);
      assert(cv.canvasBacking.physW > 0 && cv.canvasBacking.physH > 0);
      assert(cv.canvasBacking.renderCount >= 1);
      const raw = cv.canvasEl._rawData;
      let nonZero = 0;
      for (let i = 3; i < raw.length; i += 4) { if (raw[i] > 0) nonZero += 1; }
      assert(nonZero > 0, `CanvasView #${cv.viewId} (${cv.a11yLabel}) must render visible pixels`);
    }
    // Exercise sync pointer drag on Chart Canvas & verify BackingLost + Delete empty-command clear
    chartCv.el.dispatchEvent({ type: "pointerdown", pointerId: 1, target: chartCv.canvasEl, offsetX: 30, offsetY: 60 });
    chartCv.el.dispatchEvent({ type: "pointermove", pointerId: 1, target: chartCv.canvasEl, offsetX: 70, offsetY: 60 });
    chartCv.el.dispatchEvent({ type: "pointerup", pointerId: 1, target: chartCv.canvasEl, offsetX: 70, offsetY: 60 });
    env.drainRaf();
    host.flush();
    assert(host.getStats().canvasPointerCalls >= 3, "built-in Chart Canvas drag must call sync canvasPointer");

    assert(host.triggerCanvasBackingLost(chartCv.viewId) >= 1);
    env.drainRaf();
    host.flush();
    assert(chartCv.canvasBacking.physW > 0 && chartCv.canvasBacking.renderCount >= 2);

    const barNode = chartCv.canvasA11yNodes.find((n) => (n.actionsMask & wire.CANVAS_A11Y_ACTION_DELETE) !== 0);
    assert(barNode, "Chart Canvas Primary Bar must expose Delete action mask");
    assert.equal(host.triggerCanvasA11yAction(chartCv.viewId, barNode.itemId, wire.CANVAS_A11Y_ACTION_CODE_DELETE), true);
    env.drainRaf();
    host.flush();
    assert.equal(chartCv.canvasBacking.lastCommandCount, 0, "Delete on Chart Canvas must emit empty-command damage clear");
    assert(chartCv.canvasBacking.lastDamageCount > 0, "Delete on Chart Canvas must include non-empty damage rect");
    assert.equal(chartCv.canvasA11yLayerEl.children.length, 0, "Delete must clear virtual a11y nodes");
    const disp = host.dispose();
    assert.equal(disp.ok, true);
    assert.equal(disp.clean, 1);
    assert.equal(disp.liveTexts, 0);
    assert.equal(disp.retireViolations, 0);
  }

  // Root 4: endurance_composite_root (navigate to detail page containing Endurance Canvas)
  {
    const doc = makeDom();
    const env = loadBuiltIn(null);
    const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: env.win, createCanvas: () => makeSoftCanvas() });
    assert.equal(env.bridge.selectRoot(4), 1);
    host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 1, darkMode: false });
    const pushBtn = host.findByLabel("Endurance Push Detail");
    assert(pushBtn, "endurance_composite_root must expose Endurance Push Detail button");
    pushBtn.el.dispatchEvent({ type: "click" });
    env.drainRaf();
    host.flush();
    const endCv = host.findByLabel("Endurance Canvas");
    assert(endCv, "endurance_composite_root detail page must mount Endurance Canvas");
    assert.equal(endCv.el.getAttribute("data-canvas-backing-error"), null);
    assert(endCv.canvasBacking.physW > 0 && endCv.canvasBacking.physH > 0);
    assert(endCv.canvasBacking.renderCount >= 1);
    endCv.el.dispatchEvent({ type: "pointerdown", pointerId: 1, target: endCv.canvasEl, offsetX: 30, offsetY: 50 });
    endCv.el.dispatchEvent({ type: "pointermove", pointerId: 1, target: endCv.canvasEl, offsetX: 60, offsetY: 50 });
    endCv.el.dispatchEvent({ type: "pointerup", pointerId: 1, target: endCv.canvasEl, offsetX: 60, offsetY: 50 });
    env.drainRaf();
    host.flush();
    const disp = host.dispose();
    assert.equal(disp.ok, true);
    assert.equal(disp.clean, 1);
    assert.equal(disp.liveTexts, 0);
    assert.equal(disp.retireViolations, 0);
  }

  // Root 5: media_forms_root (DrawImageCanvas RGBA8 + PNG) — N-03
  {
    const doc = makeDom();
    const env = loadBuiltIn(null);
    const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win: env.win, createCanvas: () => makeSoftCanvas() });
    assert.equal(env.bridge.selectRoot(5), 1);
    host.mount(env.bridge, { hostGen: 1, width: 390, height: 844, scale: 1, darkMode: false });
    const drawImgCv = host.findByLabel("DrawImageCanvas");
    assert(drawImgCv, "media_forms_root must mount DrawImageCanvas");
    assert.equal(drawImgCv.el.getAttribute("data-canvas-backing-error"), null);
    assert(drawImgCv.canvasBacking.opCounts[lc.LocusOp.DrawImage] >= 1, "DrawImageCanvas must execute DrawImage opcode");
    const raw = drawImgCv.canvasEl._rawData;
    let nonZero = 0;
    for (let i = 3; i < raw.length; i += 4) { if (raw[i] > 0) nonZero += 1; }
    assert(nonZero > 0, "DrawImageCanvas RGBA8 slice must render visible pixels");
    const disp = host.dispose();
    assert.equal(disp.ok, true);
    assert.equal(disp.clean, 1);
    assert.equal(disp.liveTexts, 0);
    assert.equal(disp.retireViolations, 0);
  }

  console.log("    [PASS] M-01 5/5: Built-in nav_canvas_golden_root, endurance_composite_root & media_forms_root DrawImageCanvas rendered & disposed clean=1.");
}

// ---------------- DEF-01..DEF-05 Regression Suite ----------------
{
  const failures = [];
  const checkDef = async (name, fn) => {
    try {
      await fn();
      console.log(`    [PASS] ${name}`);
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      failures.push(`${name}: ${msg}`);
      console.error(`    [FAIL] ${name}: ${msg}`);
    }
  };

  // DEF-01: Uncaptured pointer released outside CanvasView + mask < 0 must NOT deadlock next pointerdown with same pointerId.
  await checkDef("DEF-01 pointer lifecycle no deadlock (outside release & mask<0)", () => {
    const doc = makeDom();
    let mask = 0;
    let calls = 0;
    const kinds = [];
    let hostRef = null;
    const win = {
      requestAnimationFrame: () => 1, cancelAnimationFrame: () => {}, setTimeout, clearTimeout,
      _listeners: [],
      addEventListener(t, fn, c = false) { this._listeners.push({ t, fn, c: Boolean(c) }); },
      removeEventListener(t, fn, c = false) {
        const i = this._listeners.findIndex((r) => r.t === t && r.fn === fn && r.c === Boolean(c));
        if (i >= 0) this._listeners.splice(i, 1);
      },
      dispatchEvent(ev) {
        if (!ev.target) ev.target = doc.body;
        ev.preventDefault = () => { ev.defaultPrevented = true; };
        ev.stopPropagation = () => {};
        for (const r of this._listeners.filter((x) => x.t === ev.type && x.c).slice()) r.fn(ev);
      },
    };
    const fakeBridge = {
      mount: () => 1, reconnect: () => 1, dispose: () => 1, enqueueEvent: () => 1,
      canvasPointer(_inst, _gen, _vid, _pid, k) { calls += 1; kinds.push(k); return mask; },
      flush() {
        if (hostRef && hostRef.getStats().acceptedFrames === 0) {
          const f = makeDownlink(1, true, [
            opCreateView(1, wire.ViewKind.ScrollView),
            opCreateView(2, wire.ViewKind.CanvasView),
            opInsertChild(0, 1, 0),
            opInsertChild(1, 2, 0),
            opSetLayout(1, 0, 0, 200, 200),
            opSetLayout(2, 0, 0, 200, 200),
          ]);
          hostRef.submit(f, f.byteLength);
        }
        return 1;
      },
    };
    hostRef = hostMod.createBasisWebHost({ container: doc.viewport, doc, win, createCanvas: () => makeSoftCanvas() });
    hostRef.mount(fakeBridge, { hostGen: 1, width: 200, height: 200, scale: 1 });
    const cv = hostRef.getView(2);
    const sv = hostRef.getView(1);

    // 1) mask=0 (uncaptured), release on window (outside canvas), re-press same pointerId=1
    mask = 0;
    cv.el.dispatchEvent({ type: "pointerdown", pointerId: 1, target: cv.canvasEl, clientX: 10, clientY: 10 });
    win.dispatchEvent({ type: "pointerup", pointerId: 1, target: doc.body, clientX: 300, clientY: 300 });
    assert.equal(cv.activeCanvasPointers.size, 0, "outside pointerup must clear activeCanvasPointers");
    const callsBefore2nd = calls;
    cv.el.dispatchEvent({ type: "pointerdown", pointerId: 1, target: cv.canvasEl, clientX: 20, clientY: 20 });
    assert.equal(calls, callsBefore2nd + 1, "second pointerdown with same pointerId must NOT deadlock");
    win.dispatchEvent({ type: "pointerup", pointerId: 1, target: doc.body, clientX: 20, clientY: 20 });
    assert.equal(cv.activeCanvasPointers.size, 0);

    // 2) mask=CONSUMED (no capture), outside release
    mask = wire.CANVAS_ARBITRATION_CONSUMED;
    cv.el.dispatchEvent({ type: "pointerdown", pointerId: 2, target: cv.canvasEl, clientX: 10, clientY: 10 });
    win.dispatchEvent({ type: "pointercancel", pointerId: 2, target: doc.body, clientX: 10, clientY: 10 });
    assert.equal(cv.activeCanvasPointers.size, 0);

    // 3) mask < 0 must NOT leak activeCanvasPointers or scroll lock
    mask = -1;
    const beforeErr = calls;
    cv.el.dispatchEvent({ type: "pointerdown", pointerId: 3, target: cv.canvasEl, clientX: 5, clientY: 5 });
    assert.equal(calls, beforeErr + 1);
    assert.equal(cv.activeCanvasPointers.size, 0, "mask < 0 must clean up activeCanvasPointers");
    assert.equal(sv.el.style.touchAction, "", "mask < 0 must not leave ScrollView locked");
    assert.equal(hostRef.dispose().ok, true);
  });

  // DEF-02: Empty physical damage skips repaint even when commands > 0; malformed frame preserves existing backing size & pixels.
  await checkDef("DEF-02 empty physDamage skip & malformed frame zero side-effects", () => {
    const c = makeSoftCanvas();
    const b = lc.createCanvasBackingState(c);
    const semiRed = new LcdsBuilder()
      .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 40, 40); w.pushSolid(1, 0, 0, 0.5); })
      .build();
    lc.applyLocusFrameToBacking(b, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: semiRed });
    assert.deepEqual(pxAt(c, 10, 10), [255, 0, 0, 128]);

    // Off-canvas damage rect + non-empty command -> physDamage.length === 0 -> must SKIP!
    const offDmg = new LcdsBuilder()
      .addDamage(100, 100, 20, 20)
      .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 40, 40); w.pushSolid(1, 0, 0, 0.5); })
      .build();
    const rOff = lc.applyLocusFrameToBacking(b, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: false, activeTextIds: [], wireBytes: offDmg });
    assert.equal(rOff.rendered, false, "off-canvas physDamage must skip render");
    assert.deepEqual(pxAt(c, 10, 10), [255, 0, 0, 128], "must NOT double-blend when physDamage is empty");

    // Zero damage rects + non-empty command -> must SKIP!
    const zeroDmg = new LcdsBuilder()
      .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 40, 40); w.pushSolid(1, 0, 0, 0.5); })
      .build();
    const rZero = lc.applyLocusFrameToBacking(b, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: false, activeTextIds: [], wireBytes: zeroDmg });
    assert.equal(rZero.rendered, false, "damage_count===0 incremental frame must skip render");
    assert.deepEqual(pxAt(c, 10, 10), [255, 0, 0, 128]);

    // Malformed frame WITH changed dimensions must preserve 40x40 green pixels untouched!
    const green = new LcdsBuilder()
      .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 40, 40); w.pushSolid(0, 1, 0, 1); })
      .build();
    lc.applyLocusFrameToBacking(b, { logicalWidth: 40, logicalHeight: 40, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: green });
    const bad = green.slice();
    new DataView(bad.buffer).setUint32(0, 0xdeadbeef, true);
    const rBad = lc.applyLocusFrameToBacking(b, { logicalWidth: 80, logicalHeight: 80, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: bad });
    assert.equal(rBad.ok, false);
    assert.equal(b.physW, 40, "malformed frame must not mutate physW");
    assert.equal(c.width, 40, "malformed frame must not resize canvas");
    assert.deepEqual(pxAt(c, 10, 10), [0, 255, 0, 255], "malformed frame must preserve existing pixels");
  });

  // DEF-03: Async PNG decode redraws incremental frame strictly within its damage union; source_rect safely clamped.
  await checkDef("DEF-03 async PNG incremental redraw preserves undamaged region & source_rect clamp", () => {
    const doc = makeDom();
    let pendingImgEl = null;
    const origCreate = doc.createElement;
    doc.createElement = (tag) => {
      const el = origCreate(tag);
      if (String(tag).toLowerCase() === "img") pendingImgEl = el;
      return el;
    };
    const origUrl = globalThis.URL;
    const fakeUrlApi = { createObjectURL: () => "blob:fake-png-1", revokeObjectURL: () => {} };
    let hostRef = null;
    const win = { requestAnimationFrame: () => 1, cancelAnimationFrame: () => {}, setTimeout, clearTimeout, addEventListener: () => {}, removeEventListener: () => {} };
    const fakeBridge = {
      mount: () => 1, reconnect: () => 1, dispose: () => 1, enqueueEvent: () => 1, canvasPointer: () => 0,
      flush() {
        if (hostRef && hostRef.getStats().acceptedFrames === 0) {
          const f1 = makeDownlink(1, true, [
            opCreateView(5, wire.ViewKind.CanvasView),
            opInsertChild(0, 5, 0),
            opSetLayout(5, 0, 0, 100, 50),
            opSetCanvasFrame(5, 1, 100, 50, 1, [], new LcdsBuilder().addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 40, 40); w.pushSolid(0, 0, 1, 1); }).build()),
          ]);
          hostRef.submit(f1, f1.byteLength);
        }
        return 1;
      },
    };
    hostRef = hostMod.createBasisWebHost({ container: doc.viewport, doc, win, createCanvas: () => makeSoftCanvas(), urlApi: fakeUrlApi, blobFactory: (p) => p });
    hostRef.mount(fakeBridge, { hostGen: 1, width: 100, height: 50, scale: 1 });
    const cv = hostRef.getView(5);
    assert.deepEqual(pxAt(cv.canvasEl, 10, 10), [0, 0, 255, 255]);

    // Register PNG image 9 (not decoded yet) + incremental frame damaging only (50,0,40,40)
    const pngHdr = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    const opReg = new Uint8Array(40);
    const rdv = new DataView(opReg.buffer);
    rdv.setInt32(0, wire.DownlinkOp.RegisterImage, true); rdv.setInt32(4, 40, true);
    rdv.setInt32(8, 9, true); rdv.setInt32(12, wire.IMAGE_FORMAT_PNG, true);
    rdv.setInt32(16, 2, true); rdv.setInt32(20, 2, true); rdv.setInt32(24, 8, true);
    opReg.set(pngHdr, 32);
    const drawImgWire = new LcdsBuilder()
      .addDamage(50, 0, 40, 40)
      .addOp(lc.LocusOp.DrawImage, (w) => {
        w.pushI32(9); w.pushI32(lc.LocusImageFit.Fill); w.pushI32(1); w.pushI32(0);
        w.pushRect(50, 0, 40, 40); w.pushRect(-1, -1, 10, 10); w.pushRadii(0);
      })
      .build();
    const f2 = makeDownlink(2, false, [opReg, opSetCanvasFrame(5, 0, 100, 50, 1, [], drawImgWire)]);
    assert.equal(hostRef.submit(f2, f2.byteLength), 1);
    assert(pendingImgEl && typeof pendingImgEl.onload === "function", "PNG decode img element must be created");

    // Complete async PNG decode as 2x2 opaque green
    pendingImgEl.naturalWidth = 2;
    pendingImgEl.naturalHeight = 2;
    pendingImgEl._decodedRgba = new Uint8ClampedArray([
      0, 255, 0, 255,  0, 255, 0, 255,
      0, 255, 0, 255,  0, 255, 0, 255,
    ]);
    pendingImgEl.onload();
    assert.deepEqual(pxAt(cv.canvasEl, 10, 10), [0, 0, 255, 255], "async PNG redraw must preserve undamaged blue box");
    assert.deepEqual(pxAt(cv.canvasEl, 60, 10), [0, 255, 0, 255], "async PNG redraw must paint green image in damaged rect (clamped source_rect)");

    // Empty intersection source_rect must safely skip without throwing
    const cSrc = makeSoftCanvas(); const bSrc = lc.createCanvasBackingState(cSrc);
    const outSrcWire = new LcdsBuilder().addOp(lc.LocusOp.DrawImage, (w) => {
      w.pushI32(9); w.pushI32(0); w.pushI32(1); w.pushI32(0);
      w.pushRect(0, 0, 20, 20); w.pushRect(10, 10, 5, 5); w.pushRadii(0);
    }).build();
    const rOut = lc.applyLocusFrameToBacking(bSrc, { logicalWidth: 20, logicalHeight: 20, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: outSrcWire }, { resolveImage: (id) => hostRef.resolveCanvasImage(id) });
    assert.equal(rOut.ok, true);
    assert.deepEqual(pxAt(cSrc, 5, 5), [0, 0, 0, 0]);
    assert.equal(hostRef.dispose().ok, true);
    void origUrl;
  });

  // DEF-04: PushOpacityLayer strictly clipped to bounds across all 10 BlendModes (esp. DstIn, SrcIn, Clear) + empty bounds skip.
  await checkDef("DEF-04 PushOpacityLayer bounds isolation across 10 BlendModes & empty bounds", () => {
    for (const bm of [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]) {
      const c = makeSoftCanvas();
      const b = lc.createCanvasBackingState(c);
      const wireBm = new LcdsBuilder()
        .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 100, 100); w.pushSolid(0, 0, 1, 1); })
        .addOp(lc.LocusOp.PushOpacityLayer, (w) => { w.pushF64(1.0); w.pushRect(20, 20, 40, 40); w.pushI32(bm); w.pushI32(0); })
        .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(25, 25, 20, 20); w.pushSolid(1, 0, 0, 1); })
        .addOp(lc.LocusOp.PopOpacityLayer, () => {})
        .build();
      const res = lc.applyLocusFrameToBacking(b, { logicalWidth: 100, logicalHeight: 100, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: wireBm }, { createCanvas: () => makeSoftCanvas() });
      assert.equal(res.ok, true);
      assert.deepEqual(pxAt(c, 5, 5), [0, 0, 255, 255], `BlendMode ${bm} must NOT alter pixels outside bounds (5,5)`);
    }
    // Empty bounds skips layer completely
    const cE = makeSoftCanvas(); const bE = lc.createCanvasBackingState(cE);
    const wireEmpty = new LcdsBuilder()
      .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 50, 50); w.pushSolid(0, 0, 1, 1); })
      .addOp(lc.LocusOp.PushOpacityLayer, (w) => { w.pushF64(1.0); w.pushRect(10, 10, 0, 20); w.pushI32(lc.LocusBlendMode.DstIn); w.pushI32(0); })
      .addOp(lc.LocusOp.DrawRectFill, (w) => { w.pushRect(0, 0, 50, 50); w.pushSolid(1, 0, 0, 1); })
      .addOp(lc.LocusOp.PopOpacityLayer, () => {})
      .build();
    lc.applyLocusFrameToBacking(bE, { logicalWidth: 50, logicalHeight: 50, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: wireEmpty }, { createCanvas: () => makeSoftCanvas() });
    assert.deepEqual(pxAt(cE, 25, 25), [0, 0, 255, 255], "empty bounds opacity layer must be skipped");
  });

  // DEF-05: DrawBoxShadow HiDPI blur scaling consistency & single-pass semi-transparent alpha (no double-blend).
  await checkDef("DEF-05 DrawBoxShadow HiDPI scale consistency & single-pass alpha", () => {
    const shWire = new LcdsBuilder()
      .addOp(lc.LocusOp.DrawBoxShadow, (w) => {
        w.pushRect(20, 20, 30, 30); w.pushRadii(0);
        w.pushF64(0); w.pushF64(0); w.pushF64(8); w.pushF64(0);
        w.pushColor(0, 0, 0, 1); w.pushI32(0); w.pushI32(0);
      }).build();
    const c1 = makeSoftCanvas(); const b1 = lc.createCanvasBackingState(c1);
    const c2 = makeSoftCanvas(); const b2 = lc.createCanvasBackingState(c2);
    lc.applyLocusFrameToBacking(b1, { logicalWidth: 100, logicalHeight: 100, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: shWire });
    lc.applyLocusFrameToBacking(b2, { logicalWidth: 100, logicalHeight: 100, scale: 2, fullRedraw: true, activeTextIds: [], wireBytes: shWire });
    const a1 = pxAt(c1, 54, 35)[3];
    const a2 = pxAt(c2, 108, 70)[3];
    assert(a1 > 0 && a2 > 0, `expected shadow pixels at dx=4pt (got a1=${a1}, a2=${a2})`);
    assert(Math.abs(a1 - a2) <= 25, `HiDPI shadowBlur must match across scale=1/2 (got a1=${a1}, a2=${a2})`);

    // Semi-transparent single-pass alpha (blur=4, offset=(16,0), rgba(0,0,0,0.4) -> core alpha <= 105, NOT 126+)
    const semiWire = new LcdsBuilder()
      .addOp(lc.LocusOp.DrawBoxShadow, (w) => {
        w.pushRect(10, 10, 40, 40); w.pushRadii(0);
        w.pushF64(16); w.pushF64(0); w.pushF64(4); w.pushF64(0);
        w.pushColor(0, 0, 0, 0.4); w.pushI32(0); w.pushI32(0);
      }).build();
    const cs = makeSoftCanvas(); const bs = lc.createCanvasBackingState(cs);
    lc.applyLocusFrameToBacking(bs, { logicalWidth: 100, logicalHeight: 100, scale: 1, fullRedraw: true, activeTextIds: [], wireBytes: semiWire });
    const coreA = pxAt(cs, 58, 30)[3];
    assert(coreA >= 90 && coreA <= 106, `semi-transparent shadow core alpha must be single-pass ~102 (got ${coreA})`);
  });

  if (failures.length > 0) {
    throw new Error(`DEF regression failures:\n${failures.join("\n")}`);
  }
}
MJS
m01_canvas_passed=5

# ==============================================================================
# [Q-03 M-02] Out-of-repo read-only full-feature E2E + HMR, CI wiring, docs & redlines (3 checks)
# ==============================================================================
m02_ci_docs_passed=0
m02_ci_docs_failed=0
m02_ci_docs_unknown=0

echo "==> [web_ui Q-03 M-02 1/3] Verifying out-of-repo read-only (chmod a-w) multi-package full-feature app (Bold, secure+submit, asset:// PNG, draggable CanvasView LCDS pixels + sync arbitration + a11y + BackingLost, NavStack + multi-level BottomSheet + ModalDialog, async wake) & --watch HMR replay..."
m02_ro_root="$ext_root/m02_ro_studio_workspace"
m02_ro_theme="$m02_ro_root/studio_theme"
m02_ro_app="$m02_ro_root/studio_app"
mkdir -p "$m02_ro_theme/src" "$m02_ro_app/src/models" "$m02_ro_app/src/pages"

cat > "$m02_ro_theme/moon.mod" <<'EOF'
name = "acme/studio_theme"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
}
EOF

cat > "$m02_ro_theme/src/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
}
EOF

cat > "$m02_ro_theme/src/theme.mbt" <<'EOF'
///|
pub fn studio_surface() -> @ui.Color {
  @ui.Color::rgb(248, 250, 252)
}

///|
pub fn studio_accent() -> @ui.Color {
  @ui.Color::rgb(37, 99, 235)
}
EOF

cat > "$m02_ro_app/moon.mod" <<'EOF'
name = "acme/studio_app"
version = "0.1.0"
source = "src"

import {
  "acme/studio_theme@0.1.0",
  "fluxionlab/basis@0.1.0",
  "fluxionlab/delta@0.1.0",
  "fluxionlab/layout@0.1.0",
  "fluxionlab/locus@0.1.0",
}
EOF

cat > "$m02_ro_app/moon.work" <<'EOF'
members = [
  ".",
  "../studio_theme",
]
EOF

cat > "$m02_ro_app/src/models/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/delta/core",
}
EOF

cat > "$m02_ro_app/src/models/state.mbt" <<'EOF'
///|
pub struct StudioState {
  passcode : @core.Atom[String]
  submits : @core.Atom[Int32]
  wakes : @core.Atom[Int32]
  canvas_taps : @core.Atom[Int32]
  a11y_count : @core.Atom[Int32]
  badge_dims : @core.Atom[String]
  marker_x : @core.Atom[Int32]
  sheet_dismisses : @core.Atom[Int32]
  modal_dismisses : @core.Atom[Int32]
  nav : @ui.NavController
  sheet : @ui.BottomSheetController
  modal : @ui.ModalDialogController
  canvas_ctrl : @ui.CanvasController
}

///|
pub fn StudioState::new(ctx : @ui.ViewCtx) -> StudioState {
  {
    passcode: ctx.atom(""),
    submits: ctx.atom(0),
    wakes: ctx.atom(0),
    canvas_taps: ctx.atom(0),
    a11y_count: ctx.atom(0),
    badge_dims: ctx.atom("pending"),
    marker_x: ctx.atom(24),
    sheet_dismisses: ctx.atom(0),
    modal_dismisses: ctx.atom(0),
    nav: @ui.NavController::new(),
    sheet: @ui.BottomSheetController::new(),
    modal: @ui.ModalDialogController::new(),
    canvas_ctrl: @ui.CanvasController::new(),
  }
}

///|
pub fn StudioState::status_line(self : StudioState) -> String {
  "W:\{self.badge_dims.get()} SUB:\{self.submits.get()} WK:\{self.wakes.get()} TAP:\{self.canvas_taps.get()} A11Y:\{self.a11y_count.get()} MX:\{self.marker_x.get()} SD:\{self.sheet_dismisses.get()} MD:\{self.modal_dismisses.get()} TAG:V1"
}

///|
pub fn StudioState::bump_wake(self : StudioState, ctx : @ui.ViewCtx) -> Unit {
  self.wakes.update(n => n + 1)
  ctx.request_frame()
}

///|
pub fn StudioState::record_submit(self : StudioState, ctx : @ui.ViewCtx) -> Unit {
  self.submits.update(n => n + 1)
  self.wakes.update(n => n + 1)
  ctx.request_frame()
}
EOF

cat > "$m02_ro_app/src/pages/moon.pkg" <<'EOF'
import {
  "acme/studio_app/models",
  "acme/studio_theme" @theme,
  "fluxionlab/basis/ui",
  "fluxionlab/basis/ui_wire",
  "fluxionlab/layout",
  "fluxionlab/locus",
}
EOF

cat > "$m02_ro_app/src/pages/app.mbt" <<'EOF'
///|
fn build_studio_home(home_ctx : @ui.ViewCtx, state : @models.StudioState) -> Unit {
  let marker_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())

  @ui.scroll_view(home_ctx)
  ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
  ..background(@theme.studio_surface())
  ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="Studio Scroll")
  ..children(sc => {
    @ui.column(sc)
    ..style(
      @layout.flex_column()
      .with_width(@layout.percent(1.0))
      .with_padding(@layout.edges_uniform(12.0))
      .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0))
      .with_flex_shrink(0.0),
    )
    ..a11y(role=@ui_wire.A11yRole::Group, label="Studio Home Body")
    ..children(col => {
      @ui.row(col)
      ..style(
        @layout.flex_row()
        .with_align_items(@layout.AlignItems::Center)
        .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
      )
      ..a11y(role=@ui_wire.A11yRole::Group, label="Studio Header")
      ..children(hdr => {
        @ui.image(hdr, "asset://icons/badge.png")
        ..style(@layout.flex_column().with_size(@layout.px(24.0), @layout.px(24.0)))
        ..corner_radius(6.0)
        ..a11y(role=@ui_wire.A11yRole::Image, label="Studio Badge")
        ..on_loaded((w, h) => state.badge_dims.set("\{w.round().to_int()}x\{h.round().to_int()}"))
        .mount()

        @ui.static_text(hdr, "Studio Canvas")
        ..font_size(20.0)
        ..font_weight(@ui.FontWeight::Bold)
        ..color(@ui.Color::rgb(15, 23, 42))
        ..a11y(role=@ui_wire.A11yRole::Header, label="Studio Title")
        .mount()
      })
      .mount()

      @ui.text(col, () => state.status_line())
      ..font_size(13.0)
      ..color(@ui.Color::rgb(30, 41, 59))
      ..a11y(role=@ui_wire.A11yRole::Text, label="Studio Status")
      .mount()

      @ui.text_field(col)
      ..style(@layout.flex_column().with_size(@layout.px(280.0), @layout.px(44.0)))
      ..placeholder("Vault Passcode")
      ..secure(true)
      ..autofill(@ui_wire.AutofillKind::Password)
      ..return_key_type(@ui_wire.ReturnKeyType::Done)
      ..background(@ui.Color::white())
      ..border(@ui.Color::rgb(203, 213, 225), 1.0)
      ..corner_radius(8.0)
      ..a11y(role=@ui_wire.A11yRole::TextField, label="Studio Passcode")
      ..on_change(v => state.passcode.set(v))
      ..on_submit(() => state.record_submit(col))
      .mount()

      @ui.row(col)
      ..style(@layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
      ..children(actions => {
        @ui.static_button(actions, "Wake Async")
        ..background(@theme.studio_accent())
        ..a11y(role=@ui_wire.A11yRole::Button, label="Studio Wake")
        ..on_press(() => state.bump_wake(actions))
        .mount()

        @ui.static_button(actions, "Open Detail")
        ..background(@ui.Color::rgb(15, 118, 110))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Studio Open Detail")
        ..on_press(() => {
          let _ = state.nav.push("detail", dctx => {
            @ui.column(dctx)
            ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)).with_padding(@layout.edges_uniform(16.0)))
            ..a11y(role=@ui_wire.A11yRole::Group, label="Studio Detail Page")
            ..children(dc => {
              @ui.static_text(dc, "Detail Screen")
              ..font_weight(@ui.FontWeight::Bold)
              ..a11y(role=@ui_wire.A11yRole::Header, label="Studio Detail Title")
              .mount()

              @ui.static_button(dc, "Back")
              ..a11y(role=@ui_wire.A11yRole::Button, label="Studio Back")
              ..on_press(() => {
                let _ = state.nav.pop()
              })
              .mount()
            })
            .mount()
          })
        })
        .mount()

        @ui.static_button(actions, "Open Sheet")
        ..background(@ui.Color::rgb(71, 85, 105))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Studio Open Sheet")
        ..on_press(() => {
          let _ = state.sheet.open(key="lvl1", sctx => {
            @ui.column(sctx)
            ..style(@layout.flex_column().with_padding(@layout.edges_uniform(12.0)).with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
            ..a11y(role=@ui_wire.A11yRole::Group, label="Studio Sheet L1")
            ..children(sb1 => {
              @ui.static_text(sb1, "Sheet Level 1")
              ..a11y(label="Studio Sheet L1 Title")
              .mount()

              @ui.static_button(sb1, "Push Sheet L2")
              ..a11y(role=@ui_wire.A11yRole::Button, label="Studio Push Sheet L2")
              ..on_press(() => {
                let _ = state.sheet.push("lvl2", s2ctx => {
                  @ui.column(s2ctx)
                  ..style(@layout.flex_column().with_padding(@layout.edges_uniform(12.0)).with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
                  ..a11y(role=@ui_wire.A11yRole::Group, label="Studio Sheet L2")
                  ..children(sb2 => {
                    @ui.static_text(sb2, "Sheet Level 2")
                    ..a11y(label="Studio Sheet L2 Title")
                    .mount()

                    @ui.static_button(sb2, "Open Modal")
                    ..a11y(role=@ui_wire.A11yRole::Button, label="Studio Open Modal")
                    ..on_press(() => {
                      let _ = state.modal.present(
                        key="studio_modal",
                        dismissible=true,
                        backdrop_label="Studio Modal Backdrop",
                        mctx => {
                          @ui.column(mctx)
                          ..style(@layout.flex_column().with_padding(@layout.edges_uniform(12.0)))
                          ..a11y(role=@ui_wire.A11yRole::Dialog, label="Studio Modal Card")
                          ..children(mc => {
                            @ui.static_text(mc, "Confirm Action")
                            ..a11y(label="Studio Modal Title")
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
        })
        .mount()
      })
      .mount()

      @ui.canvas_view(col)
      ..style(
        @layout.BoxStyle::default()
        .with_size(@layout.px(280.0), @layout.px(120.0))
        .with_flex_shrink(0.0),
      )
      ..controller(state.canvas_ctrl)
      ..background(@ui.Color::white())
      ..border(@ui.Color::rgb(203, 213, 225), 1.0)
      ..corner_radius(10.0)
      ..a11y(role=@ui_wire.A11yRole::Canvas, label="Studio Sketch Pad")
      ..bind_a11y_nodes(() => {
        let mx = state.marker_x.get().to_double()
        [
          @ui_wire.WireCanvasA11yNode::new(
            item_id=101,
            role=@ui_wire.A11yRole::Adjustable,
            actions_mask=15,
            rect=@ui_wire.WireRect::new(mx, 36.0, 36.0, 44.0),
            label="Marker Slider",
            value="x=\{state.marker_x.get()}",
          ),
        ]
      })
      ..setup((scene, _router, _scope) => {
        let track = scene.create_node(
          visual=@locus.NodeVisual::from_box(
            @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0xe2e8f0ffU)),
          ),
          rect=@locus.Rect::new(16.0, 50.0, 248.0, 16.0),
        )
        let marker = scene.create_node(
          visual=@locus.NodeVisual::from_box(
            @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x2563ebffU)),
          ),
          rect=@locus.Rect::new(24.0, 36.0, 36.0, 44.0),
        )
        let _ = scene.append_child(scene.root(), track)
        let _ = scene.append_child(scene.root(), marker)
        marker_node.val = marker
      })
      ..on_a11y_action((item_id, action) => {
        if item_id == 101 {
          state.a11y_count.update(n => n + 1)
          let cur = state.marker_x.get()
          let next_x = match action {
            Increment => (cur + 40).min(220)
            Decrement => (cur - 40).max(16)
            Activate => 144
            Delete => 24
          }
          state.marker_x.set(next_x)
          state.canvas_ctrl.mark_dirty()
          col.request_frame()
        }
      })
      ..on_prepare(pctx => {
        if pctx.scene().contains(marker_node.val) {
          let _ = pctx
            .scene()
            .set_rect(
              marker_node.val,
              @locus.Rect::new(state.marker_x.get().to_double(), 36.0, 36.0, 44.0),
            )
        }
      })
      ..on_pointer(p => {
        match p.kind() {
          Down => {
            p.consume()
            p.prevent_parent_scroll()
            if p.scene().contains(marker_node.val) {
              let _ = p.set_pointer_capture(marker_node.val)
            }
            let nx = p.x().max(16.0).min(220.0).round().to_int()
            state.marker_x.set(nx)
            if p.scene().contains(marker_node.val) {
              let _ = p
                .scene()
                .set_rect(
                  marker_node.val,
                  @locus.Rect::new(nx.to_double(), 36.0, 36.0, 44.0),
                )
            }
            p.mark_dirty()
            state.canvas_taps.update(n => n + 1)
            col.request_frame()
          }
          Move => {
            p.consume()
            p.prevent_parent_scroll()
            let nx = p.x().max(16.0).min(220.0).round().to_int()
            state.marker_x.set(nx)
            if p.scene().contains(marker_node.val) {
              let _ = p
                .scene()
                .set_rect(
                  marker_node.val,
                  @locus.Rect::new(nx.to_double(), 36.0, 36.0, 44.0),
                )
            }
            p.mark_dirty()
            col.request_frame()
          }
          Up | Cancel => {
            let _ = p.release_pointer_capture()
            p.allow_parent_scroll()
            p.consume()
          }
        }
      })
      .mount()
    })
    .mount()
  })
  .mount()
}

///|
pub fn studio_root(ctx : @ui.ViewCtx) -> Unit {
  let state = @models.StudioState::new(ctx)

  @ui.stack(ctx)
  ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
  ..background(@theme.studio_surface())
  ..a11y(role=@ui_wire.A11yRole::Group, label="Studio Root")
  ..children(st => {
    @ui.navigation_stack(
      st,
      controller=state.nav,
      root_key="home",
      root=home_ctx => build_studio_home(home_ctx, state),
    )
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(@layout.dim_edges_uniform(@layout.px(0.0)))
      .with_size(@layout.percent(1.0), @layout.percent(1.0)),
    )
    ..a11y(role=@ui_wire.A11yRole::Group, label="Studio NavStack")
    .mount()

    @ui.bottom_sheet(st, controller=state.sheet)
    ..a11y(role=@ui_wire.A11yRole::Sheet, label="Studio BottomSheet")
    ..on_dismiss(() => state.sheet_dismisses.update(n => n + 1))
    .mount()

    @ui.modal_dialog(st, controller=state.modal)
    ..a11y(role=@ui_wire.A11yRole::Dialog, label="Studio ModalDialog")
    ..on_dismiss(() => state.modal_dismisses.update(n => n + 1))
    .mount()
  })
  .mount()
}
EOF

# Guard: zero non-comment ignore( across external studio blueprints.
node - "$m02_ro_app/src" <<'JS'
const fs = require("node:fs");
const path = require("node:path");
function walk(d, out) {
  for (const name of fs.readdirSync(d)) {
    const p = path.join(d, name);
    const st = fs.statSync(p);
    if (st.isDirectory()) walk(p, out);
    else if (name.endsWith(".mbt")) out.push(p);
  }
}
const files = [];
walk(process.argv[2], files);
if (files.length < 2) throw new Error(`expected >=2 .mbt files, got ${files.length}`);
for (const f of files) {
  const lines = fs.readFileSync(f, "utf8").split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    const code = lines[i].replace(/\/\/.*$/, "").replace(/"(?:\\.|[^"\\])*"/g, '""');
    if (code.includes("ignore(")) {
      throw new Error(`non-comment ignore( in ${f}:${i + 1}`);
    }
  }
}
JS

# Lock read-only BEFORE build and live serving (N-04).
chmod -R a-w "$m02_ro_root"
node - "$m02_ro_root" "$ext_root/m02_ro_before.json" <<'JS'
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

m02_out_ro="$ext_root/m02_out_ro"
(
  cd "$m02_ro_root"
  bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
    --external-mod "studio_app" \
    --entry-pkg pages \
    --entry-fn studio_root \
    --build-only \
    --out "$m02_out_ro"
)

m02_ro_srv_log="$ext_root/m02_ro_serve.log"
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$m02_ro_app" \
  --entry-pkg pages \
  --entry-fn studio_root \
  --assets-dir "$ext_assets" \
  --port 0 > "$m02_ro_srv_log" 2>&1 &
m02_ro_srv_pid=$!
bg_pids+=("$m02_ro_srv_pid")

m02_ro_url=""
for _ in $(seq 1 160); do
  if [[ -f "$m02_ro_srv_log" ]]; then
    m02_ro_url="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+' "$m02_ro_srv_log" | head -n 1 || true)"
    if [[ -n "$m02_ro_url" ]]; then break; fi
  fi
  sleep 0.05
done
if [[ -z "$m02_ro_url" ]]; then
  echo "error: m02 read-only serve-web failed to start" >&2
  cat "$m02_ro_srv_log" >&2
  exit 1
fi

# Decoupled writable copy for --watch HMR replay (N-04).
m02_rw_root="$ext_root/m02_rw_studio_workspace"
cp -R "$m02_ro_root" "$m02_rw_root"
chmod -R u+w "$m02_rw_root"
m02_rw_app="$m02_rw_root/studio_app"
m02_rw_srv_log="$ext_root/m02_rw_watch.log"
bash "$BASIS_ROOT/scripts/preview-web-ui.sh" \
  --external-mod "$m02_rw_app" \
  --entry-pkg pages \
  --entry-fn studio_root \
  --assets-dir "$ext_assets" \
  --watch \
  --port 0 > "$m02_rw_srv_log" 2>&1 &
m02_rw_srv_pid=$!
bg_pids+=("$m02_rw_srv_pid")

m02_rw_url=""
for _ in $(seq 1 160); do
  if [[ -f "$m02_rw_srv_log" ]]; then
    m02_rw_url="$(grep -Eo 'http://127\.0\.0\.1:[0-9]+' "$m02_rw_srv_log" | head -n 1 || true)"
    if [[ -n "$m02_rw_url" ]]; then break; fi
  fi
  sleep 0.05
done
if [[ -z "$m02_rw_url" ]]; then
  echo "error: m02 writable --watch serve-web failed to start" >&2
  cat "$m02_rw_srv_log" >&2
  exit 1
fi

node --input-type=module - "$BASIS_ROOT/platforms/web_ui" "$m02_out_ro/bundle.js" "$m02_ro_url" "$m02_rw_url" "$m02_rw_app/src/models/state.mbt" <<'MJS'
import assert from "node:assert/strict";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import vm from "node:vm";
import { pathToFileURL } from "node:url";

const [webUiDir, roBundlePath, roUrl, rwUrl, rwAppMbtPath] = process.argv.slice(2);
const hostMod = await import(pathToFileURL(path.join(webUiDir, "host.js")).href);
const wire = await import(pathToFileURL(path.join(webUiDir, "wire.js")).href);
const mainMod = await import(pathToFileURL(path.join(webUiDir, "main.js")).href);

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

function parseCssRgba(str) {
  const m = String(str || "").match(/rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/i);
  if (m) {
    return [
      Math.round(Number(m[1])),
      Math.round(Number(m[2])),
      Math.round(Number(m[3])),
      m[4] !== undefined ? Math.round(Number(m[4]) * 255) : 255,
    ];
  }
  const hx = String(str || "").match(/^#([0-9a-f]{6})$/i);
  if (hx) {
    const n = parseInt(hx[1], 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255, 255];
  }
  return [0, 0, 0, 255];
}

// Minimal deterministic RGBA8 software Canvas 2D backing supporting clip/clearRect/fillRect/transform/getImageData.
function makeM02Canvas() {
  let w = 1, h = 1;
  let data = new Uint8ClampedArray(4);
  const attrs = new Map();
  const listeners = new Map();
  let st = { m: [1, 0, 0, 1, 0, 0], clip: null, fillStyle: "#000000", strokeStyle: "#000000", lineWidth: 1, globalAlpha: 1, globalCompositeOperation: "source-over" };
  const stack = [];
  let rects = [];
  const tx = (x, y) => [st.m[0] * x + st.m[2] * y + st.m[4], st.m[1] * x + st.m[3] * y + st.m[5]];
  const pxRect = (x, y, rw, rh) => {
    const p0 = tx(x, y), p1 = tx(x + rw, y + rh);
    return [
      Math.max(0, Math.floor(Math.min(p0[0], p1[0]))),
      Math.max(0, Math.floor(Math.min(p0[1], p1[1]))),
      Math.min(w, Math.ceil(Math.max(p0[0], p1[0]))),
      Math.min(h, Math.ceil(Math.max(p0[1], p1[1]))),
    ];
  };
  const ctx = {
    get fillStyle() { return st.fillStyle; }, set fillStyle(v) { st.fillStyle = v; },
    get strokeStyle() { return st.strokeStyle; }, set strokeStyle(v) { st.strokeStyle = v; },
    get lineWidth() { return st.lineWidth; }, set lineWidth(v) { st.lineWidth = Number(v); },
    get globalAlpha() { return st.globalAlpha; }, set globalAlpha(v) { st.globalAlpha = Number(v); },
    get globalCompositeOperation() { return st.globalCompositeOperation; }, set globalCompositeOperation(v) { st.globalCompositeOperation = String(v); },
    lineCap: "butt", lineJoin: "miter", miterLimit: 10, shadowColor: "transparent", shadowBlur: 0, shadowOffsetX: 0, shadowOffsetY: 0, font: "14px sans-serif", textBaseline: "alphabetic", textAlign: "left",
    save() { stack.push({ ...st, m: st.m.slice(), clip: st.clip ? st.clip.slice() : null }); },
    restore() { if (stack.length > 0) st = stack.pop(); },
    setTransform(a, b, c, d, e, f) { st.m = [a, b, c, d, e, f]; },
    transform(a, b, c, d, e, f) {
      const m = st.m;
      st.m = [m[0]*a+m[2]*b, m[1]*a+m[3]*b, m[0]*c+m[2]*d, m[1]*c+m[3]*d, m[0]*e+m[2]*f+m[4], m[1]*e+m[3]*f+m[5]];
    },
    scale(sx, sy) { ctx.transform(sx, 0, 0, sy, 0, 0); },
    translate(dx, dy) { ctx.transform(1, 0, 0, 1, dx, dy); },
    beginPath() { rects = []; },
    rect(x, y, rw, rh) { rects.push(pxRect(x, y, rw, rh)); },
    moveTo() {}, lineTo() {}, quadraticCurveTo() {}, bezierCurveTo() {}, closePath() {},
    clip() {
      const next = new Uint8Array(w * h);
      for (const [x0, y0, x1, y1] of rects) {
        for (let py = y0; py < y1; py++) {
          for (let px = x0; px < x1; px++) {
            const idx = py * w + px;
            if (!st.clip || st.clip[idx]) next[idx] = 1;
          }
        }
      }
      st.clip = next;
    },
    clearRect(x, y, rw, rh) {
      const [x0, y0, x1, y1] = pxRect(x, y, rw, rh);
      for (let py = y0; py < y1; py++) {
        for (let px = x0; px < x1; px++) {
          const idx = py * w + px;
          if (st.clip && !st.clip[idx]) continue;
          const o = idx * 4;
          data[o] = 0; data[o + 1] = 0; data[o + 2] = 0; data[o + 3] = 0;
        }
      }
    },
    fillRect(x, y, rw, rh) {
      const [x0, y0, x1, y1] = pxRect(x, y, rw, rh);
      const rgba = parseCssRgba(st.fillStyle);
      for (let py = y0; py < y1; py++) {
        for (let px = x0; px < x1; px++) {
          const idx = py * w + px;
          if (st.clip && !st.clip[idx]) continue;
          const o = idx * 4;
          data[o] = rgba[0]; data[o + 1] = rgba[1]; data[o + 2] = rgba[2]; data[o + 3] = rgba[3];
        }
      }
    },
    strokeRect() {},
    fill() {
      const rgba = parseCssRgba(st.fillStyle);
      for (const [x0, y0, x1, y1] of rects) {
        for (let py = y0; py < y1; py++) {
          for (let px = x0; px < x1; px++) {
            const idx = py * w + px;
            if (st.clip && !st.clip[idx]) continue;
            const o = idx * 4;
            data[o] = rgba[0]; data[o + 1] = rgba[1]; data[o + 2] = rgba[2]; data[o + 3] = rgba[3];
          }
        }
      }
    },
    stroke() {},
    fillText() {},
    drawImage() {},
    createLinearGradient: () => ({ addColorStop() {} }),
    createRadialGradient: () => ({ addColorStop() {} }),
    measureText: (s) => ({ width: String(s || "").length * 7 }),
    getImageData(x, y, rw, rh) {
      const out = new Uint8ClampedArray(rw * rh * 4);
      for (let j = 0; j < rh; j++) {
        for (let i = 0; i < rw; i++) {
          const px = x + i, py = y + j;
          if (px < 0 || py < 0 || px >= w || py >= h) continue;
          const so = (py * w + px) * 4, d = (j * rw + i) * 4;
          out[d] = data[so]; out[d + 1] = data[so + 1]; out[d + 2] = data[so + 2]; out[d + 3] = data[so + 3];
        }
      }
      return { width: rw, height: rh, data: out };
    },
  };
  return {
    tagName: "CANVAS",
    get width() { return w; },
    set width(v) { w = Math.max(1, v | 0); data = new Uint8ClampedArray(w * h * 4); st = { m: [1,0,0,1,0,0], clip: null, fillStyle: "#000000", strokeStyle: "#000000", lineWidth: 1, globalAlpha: 1, globalCompositeOperation: "source-over" }; stack.length = 0; },
    get height() { return h; },
    set height(v) { h = Math.max(1, v | 0); data = new Uint8ClampedArray(w * h * 4); st = { m: [1,0,0,1,0,0], clip: null, fillStyle: "#000000", strokeStyle: "#000000", lineWidth: 1, globalAlpha: 1, globalCompositeOperation: "source-over" }; stack.length = 0; },
    get _rawData() { return data; },
    style: { position: "", left: "", top: "", width: "", height: "", display: "", touchAction: "" },
    classList: { add() {}, remove() {}, contains() { return false; } },
    parentNode: null, children: [],
    setAttribute: (k, v) => attrs.set(String(k), String(v)),
    getAttribute: (k) => attrs.get(String(k)) ?? null,
    removeAttribute: (k) => attrs.delete(String(k)),
    hasAttribute: (k) => attrs.has(String(k)),
    setPointerCapture() {},
    releasePointerCapture() {},
    hasPointerCapture() { return false; },
    getBoundingClientRect: () => ({ left: 0, top: 0, width: w, height: h }),
    addEventListener: (t, fn) => { if (!listeners.has(t)) listeners.set(t, []); listeners.get(t).push(fn); },
    removeEventListener: (t, fn) => { const a = listeners.get(t); if (a) { const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); } },
    getContext: (k) => (k === "2d" ? ctx : null),
  };
}

function pxAt(canvas, x, y) {
  const o = (y * canvas.width + x) * 4;
  const d = canvas._rawData;
  return [d[o], d[o + 1], d[o + 2], d[o + 3]];
}

function makeStudioDom(baseUrl) {
  const byId = new Map();
  const docListeners = new Map();
  const pendingLoads = [];
  let activeElement = null;
  const addL = (m, t, fn, c = false) => { const k = c ? `${t}:c` : t; if (!m.has(k)) m.set(k, []); m.get(k).push(fn); };
  const remL = (m, t, fn, c = false) => { const k = c ? `${t}:c` : t; const a = m.get(k); if (a) { const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); } };
  const makeEl = (tag) => {
    if (String(tag).toLowerCase() === "canvas") return makeM02Canvas();
    const attrs = new Map();
    const listeners = new Map();
    const style = { touchAction: "", position: "", left: "", top: "", width: "", height: "", pointerEvents: "", borderRadius: "", backgroundColor: "", fontWeight: "" };
    let _src = "";
    const el = {
      tagName: String(tag).toUpperCase(),
      className: "",
      classList: { add() {}, remove() {}, contains() { return false; } },
      style,
      parentNode: null,
      children: [],
      childNodes: [],
      hidden: false,
      inert: false,
      disabled: false,
      checked: true,
      type: "",
      value: "",
      selectionStart: 0,
      selectionEnd: 0,
      scrollLeft: 0,
      scrollTop: 0,
      clientWidth: 390,
      clientHeight: 844,
      naturalWidth: 0,
      naturalHeight: 0,
      onload: null,
      onerror: null,
      _textContent: "",
      _listeners: listeners,
      setSelectionRange(s, e) { el.selectionStart = s; el.selectionEnd = e; },
      setPointerCapture() {},
      releasePointerCapture() {},
      hasPointerCapture() { return false; },
      getBoundingClientRect() {
        const w = parseFloat(style.width) || el.clientWidth || 280;
        const h = parseFloat(style.height) || el.clientHeight || 120;
        return { left: 0, top: 0, width: w, height: h };
      },
      setAttribute(k, v) { const key = String(k), val = String(v); attrs.set(key, val); if (key === "id") byId.set(val, el); if (key === "type") el.type = val; },
      getAttribute(k) { return attrs.has(String(k)) ? attrs.get(String(k)) : null; },
      removeAttribute(k) { attrs.delete(String(k)); },
      hasAttribute(k) { return attrs.has(String(k)); },
      focus() { if (!el.inert) activeElement = el; },
      blur() { if (activeElement === el) { activeElement = null; el.dispatchEvent({ type: "blur" }); } },
      click() { el.dispatchEvent({ type: "click" }); },
      contains(node) { let c = node; while (c) { if (c === el) return true; c = c.parentNode; } return false; },
      appendChild(c) { if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); } el.children.push(c); el.childNodes = el.children; c.parentNode = el; return c; },
      insertBefore(c, r) { if (!r) return el.appendChild(c); if (c.parentNode) { const p = c.parentNode.children; const i = p.indexOf(c); if (i >= 0) p.splice(i, 1); } const ri = el.children.indexOf(r); if (ri < 0) el.children.push(c); else el.children.splice(ri, 0, c); el.childNodes = el.children; c.parentNode = el; return c; },
      removeChild(c) { const i = el.children.indexOf(c); if (i >= 0) { el.children.splice(i, 1); el.childNodes = el.children; c.parentNode = null; } return c; },
      addEventListener(t, fn, c = false) { addL(listeners, t, fn, c); },
      removeEventListener(t, fn, c = false) { remL(listeners, t, fn, c); },
      querySelector(sel) {
        if (sel === "[data-canvas-a11y-layer=\"true\"]") {
          return el.children.find((ch) => ch.getAttribute && ch.getAttribute("data-canvas-a11y-layer") === "true") || null;
        }
        return null;
      },
      dispatchEvent(ev) {
        const event = { target: el, currentTarget: el, propagationStopped: false, defaultPrevented: false, stopPropagation() { this.propagationStopped = true; }, preventDefault() { this.defaultPrevented = true; }, ...ev };
        const path = [];
        let node = el;
        while (node) { path.push(node); node = node.parentNode; }
        for (const fn of (docListeners.get(`${event.type}:c`) || []).slice()) fn(event);
        if (event.propagationStopped) return true;
        for (let i = path.length - 1; i >= 0; i--) { event.currentTarget = path[i]; for (const fn of (path[i]._listeners?.get(`${event.type}:c`) || []).slice()) fn(event); if (event.propagationStopped) return true; }
        for (let i = 0; i < path.length; i++) { event.currentTarget = path[i]; for (const fn of (path[i]._listeners?.get(event.type) || []).slice()) fn(event); if (event.propagationStopped) return true; }
        for (const fn of (docListeners.get(event.type) || []).slice()) fn(event);
        return true;
      },
    };
    if (String(tag).toLowerCase() === "img") {
      Object.defineProperty(el, "src", {
        get() { return _src; },
        set(val) {
          _src = String(val ?? "");
          attrs.set("src", _src);
          const url = _src.startsWith("/") ? `${baseUrl}${_src}` : _src;
          const p = httpGetBuffer(url).then((res) => {
            const dims = res.status === 200 ? parsePngDims(res.body) : null;
            if (dims) { el.naturalWidth = dims.width; el.naturalHeight = dims.height; if (typeof el.onload === "function") el.onload(); }
            else if (typeof el.onerror === "function") el.onerror();
          }).catch(() => { if (typeof el.onerror === "function") el.onerror(); });
          pendingLoads.push(p);
        },
      });
    }
    Object.defineProperty(el, "textContent", {
      get() { return el._textContent; },
      set(v) { el._textContent = String(v ?? ""); if (el._textContent === "") { for (const c of el.children) c.parentNode = null; el.children = []; el.childNodes = el.children; } },
    });
    return el;
  };
  const body = makeEl("body");
  const viewport = makeEl("div");
  viewport.setAttribute("id", "basis-viewport");
  body.appendChild(viewport);
  const preserveCb = makeEl("input");
  preserveCb.setAttribute("id", "basis-hmr-preserve");
  preserveCb.checked = true;
  body.appendChild(preserveCb);
  const doc = {
    body,
    viewport,
    createElement: makeEl,
    getElementById: (id) => byId.get(id) || null,
    get activeElement() { return activeElement; },
    set activeElement(v) { activeElement = v; },
    addEventListener: (t, fn, c = false) => addL(docListeners, t, fn, c),
    removeEventListener: (t, fn, c = false) => remL(docListeners, t, fn, c),
    dispatchEvent(ev) {
      const event = { target: doc, currentTarget: doc, propagationStopped: false, stopPropagation() { this.propagationStopped = true; }, preventDefault() {}, ...ev };
      for (const fn of (docListeners.get(`${event.type}:c`) || []).slice()) fn(event);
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

// Open SSE stream for live --watch reload events.
function openSse(baseUrl) {
  const events = [];
  const waiters = [];
  let req = null;
  let closed = false;
  const push = (ev) => {
    for (let i = 0; i < waiters.length; i++) {
      if (waiters[i].pred(ev)) { const w = waiters.splice(i, 1)[0]; clearTimeout(w.t); w.res(ev); return; }
    }
    events.push(ev);
  };
  const connect = () => {
    req = http.get(`${baseUrl}/__events`, (res) => {
      let buf = "";
      let curEv = "message";
      let curData = "";
      res.setEncoding("utf8");
      res.on("data", (chunk) => {
        buf += chunk;
        const lines = buf.split(/\r?\n/);
        buf = lines.pop();
        for (const line of lines) {
          if (line.startsWith("event:")) curEv = line.slice(6).trim();
          else if (line.startsWith("data:")) curData += line.slice(5).trim();
          else if (line === "") {
            if (curData) {
              let parsed = curData;
              try { parsed = JSON.parse(curData); } catch {}
              push({ event: curEv, data: parsed });
            }
            curEv = "message"; curData = "";
          }
        }
      });
    });
    req.on("error", () => { if (!closed) {} });
  };
  connect();
  return {
    next(pred, label, timeoutMs = 45000) {
      const idx = events.findIndex(pred);
      if (idx >= 0) return Promise.resolve(events.splice(idx, 1)[0]);
      return new Promise((res, rej) => {
        const t = setTimeout(() => rej(new Error(`SSE timeout waiting for ${label}`)), timeoutMs);
        waiters.push({ pred, res, t });
      });
    },
    close() { closed = true; if (req) req.destroy(); },
  };
}

// ---------- Phase A: Read-only full-feature E2E (Bold, secure+submit, asset:// PNG, CanvasView pixels + sync drag + a11y + BackingLost, NavStack + multi-level BottomSheet + ModalDialog, wake, dispose=1) ----------
{
  const doc = makeStudioDom(roUrl);
  const rafQ = new Map();
  let nextRaf = 1;
  const win = {
    requestAnimationFrame(cb) { const id = nextRaf++; rafQ.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQ.delete(id); },
    setTimeout, clearTimeout, addEventListener() {}, removeEventListener() {},
  };
  const drainRaf = () => {
    for (let i = 0; i < 6 && rafQ.size > 0; i++) {
      const b = Array.from(rafQ.values()); rafQ.clear();
      for (const cb of b) cb();
    }
  };
  const host = hostMod.createBasisWebHost({ container: doc.viewport, doc, win, createCanvas: () => makeM02Canvas() });
  const sandbox = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    __BASIS_WEB_HOST__: host.adapter,
    requestAnimationFrame: win.requestAnimationFrame, cancelAnimationFrame: win.cancelAnimationFrame,
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(fs.readFileSync(roBundlePath, "utf8"), sandbox, { filename: roBundlePath });
  const bridge = sandbox.__BASIS_UI_BRIDGE__;

  assert(host.mount(bridge, { hostGen: 1, width: 390, height: 844, scale: 1, darkMode: false }) > 0);
  await doc.waitLoads();
  drainRaf();

  const statusText = () => host.findByLabel("Studio Status").text;
  assert(statusText().includes("W:24x24"), `expected real HTTP PNG W:24x24, got '${statusText()}'`);
  assert(statusText().includes("TAG:V1"), `expected TAG:V1, got '${statusText()}'`);

  // Bold title check
  const titleV = host.findByLabel("Studio Title");
  assert(titleV && Number(titleV.el.style.fontWeight) >= 700, `expected bold title, got fontWeight='${titleV?.el?.style?.fontWeight}'`);

  // Secure password field + on_submit + async wake
  const pwV = host.findByLabel("Studio Passcode");
  assert(pwV && pwV.el.getAttribute("type") === "password", `expected secure password input, got type='${pwV?.el?.getAttribute("type")}'`);
  pwV.el.focus();
  pwV.el.value = "s3cr3t";
  pwV.el.selectionStart = 6; pwV.el.selectionEnd = 6;
  pwV.el.dispatchEvent({ type: "input" });
  pwV.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
  drainRaf();
  assert(statusText().includes("SUB:1 WK:1"), `expected SUB:1 WK:1 after password submit, got '${statusText()}'`);

  // Draggable @ui.canvas_view pixel readback + sync canvasPointer + parent ScrollView lock/unlock
  const sv = host.findByLabel("Studio Scroll");
  const cv = host.findByLabel("Studio Sketch Pad");
  assert(cv && cv.canvasEl && cv.canvasBacking, "CanvasView must have persistent <canvas> backing");
  assert.equal(cv.el.getAttribute("data-canvas-backing-error"), null);
  assert.deepEqual(pxAt(cv.canvasEl, 36, 58), [37, 99, 235, 255], "initial marker blue pixel must be at x=36");
  assert.notDeepEqual(pxAt(cv.canvasEl, 160, 58), [37, 99, 235, 255], "marker blue pixel must NOT yet be at x=160");

  cv.el.dispatchEvent({ type: "pointerdown", pointerId: 1, target: cv.canvasEl, clientX: 36, clientY: 58 });
  assert.equal(sv.el.style.touchAction, "none", "PREVENT_PARENT must lock ancestor ScrollView");
  cv.el.dispatchEvent({ type: "pointermove", pointerId: 1, target: cv.canvasEl, clientX: 160, clientY: 58 });
  drainRaf();
  assert.deepEqual(pxAt(cv.canvasEl, 175, 58), [37, 99, 235, 255], "marker blue pixel must move to x=175 after drag");
  assert.notDeepEqual(pxAt(cv.canvasEl, 30, 58), [37, 99, 235, 255], "marker blue pixel must clear from old x=30");
  cv.el.dispatchEvent({ type: "pointerup", pointerId: 1, target: cv.canvasEl, clientX: 160, clientY: 58 });
  drainRaf();
  assert.equal(sv.el.style.touchAction, "", "pointerup must release ancestor ScrollView lock");
  assert(statusText().includes("TAP:1 A11Y:0 MX:160"), `expected TAP:1 A11Y:0 MX:160 after drag, got '${statusText()}'`);

  // Virtual a11y node + CanvasA11yAction Increment
  const a11yLayer = cv.el.querySelector('[data-canvas-a11y-layer="true"]');
  assert(a11yLayer && a11yLayer.children.length === 1, "expected 1 virtual canvas a11y proxy node");
  assert.equal(a11yLayer.children[0].getAttribute("data-canvas-a11y-item-id"), "101");
  assert.equal(host.triggerCanvasA11yAction(cv.viewId, 101, 2), true);
  drainRaf();
  assert(statusText().includes("A11Y:1 MX:200"), `expected A11Y:1 MX:200 after a11y Increment, got '${statusText()}'`);
  assert.deepEqual(pxAt(cv.canvasEl, 215, 58), [37, 99, 235, 255], "a11y Increment must repaint marker at x=215");

  // CanvasBackingLost recovery
  const blRes = host.triggerCanvasBackingLost(cv.viewId);
  assert.equal(blRes, 1);
  drainRaf();
  assert.deepEqual(pxAt(cv.canvasEl, 215, 58), [37, 99, 235, 255], "CanvasBackingLost recovery must restore marker pixels");

  // NavStack push/pop
  host.findByLabel("Studio Open Detail").el.click();
  drainRaf();
  assert.equal(host.findByLabel("Studio NavStack").children.length, 2);
  host.findByLabel("Studio Back").el.click();
  drainRaf();
  assert.equal(host.findByLabel("Studio NavStack").children.length, 1);

  // Multi-level BottomSheet (L1 -> L2) + ModalDialog + Escape + dismiss
  host.findByLabel("Studio Open Sheet").el.click();
  drainRaf();
  assert(host.findByLabel("Studio Sheet L1"), "BottomSheet L1 must mount");
  host.findByLabel("Studio Push Sheet L2").el.click();
  drainRaf();
  assert(host.findByLabel("Studio Sheet L2"), "BottomSheet L2 must mount");
  host.findByLabel("Studio Open Modal").el.click();
  drainRaf();
  assert.equal(host.findByLabel("Studio ModalDialog").el.getAttribute("data-modal-open"), "true");
  doc.dispatchEvent({ type: "keydown", key: "Escape" });
  drainRaf();
  host.flush();
  assert.equal(host.findByLabel("Studio ModalDialog").el.getAttribute("data-modal-open"), "false");
  host.findByLabel("Studio BottomSheet").el.click();
  drainRaf();
  host.flush();

  // Explicit Wake Async button
  host.findByLabel("Studio Wake").el.click();
  drainRaf();
  assert(statusText().includes("WK:2") && statusText().includes("SD:1 MD:1"), `expected WK:2 and SD:1 MD:1, got '${statusText()}'`);

  const disp = host.dispose();
  assert.equal(disp.ok, true, `m02 read-only dispose must succeed: ${JSON.stringify(disp)}`);
  assert.equal(disp.clean, 1);
  assert.equal(disp.liveTexts, 0);
  assert.equal(disp.liveViews, 0);
  assert.equal(disp.liveImages, 0);
  assert.equal(disp.activeObjectUrls, 0);
  assert.equal(disp.pendingTimers, 0);
  assert.equal(disp.globalListeners, 0);
  assert.equal(disp.retireViolations, 0);
}

// ---------- Phase B: Writable copy --watch live HMR state replay ----------
{
  const sse = openSse(rwUrl);
  const doc = makeStudioDom(rwUrl);
  const rafQ = new Map();
  let nextRaf = 1;
  const win = {
    Uint8Array, ArrayBuffer, DataView, Map, Set, Math, Number, String, Boolean,
    Object, Array, Error, TypeError, RangeError, Intl, console, setTimeout, clearTimeout,
    document: doc,
    devicePixelRatio: 1,
    location: { reload() { throw new Error("unexpected full page reload during HMR"); } },
    addEventListener() {}, removeEventListener() {},
    matchMedia: () => ({ matches: false, addEventListener() {} }),
    requestAnimationFrame(cb) { const id = nextRaf++; rafQ.set(id, cb); return id; },
    cancelAnimationFrame(id) { rafQ.delete(id); },
  };
  win.globalThis = win;
  const vmCtx = vm.createContext(win);
  const loadFromRw = async (url) => {
    const fullUrl = url.startsWith("/") ? `${rwUrl}${url}` : url;
    const buf = (await httpGetBuffer(fullUrl)).body;
    delete win.__BASIS_UI_BRIDGE__;
    vm.runInContext(buf.toString("utf8"), vmCtx, { filename: fullUrl });
    assert(win.__BASIS_UI_BRIDGE__, `bridge missing from ${fullUrl}`);
    return win.__BASIS_UI_BRIDGE__;
  };
  try {
    await sse.next((e) => e.event === "connected", "m02 hmr connected");
    const state = await mainMod.bootWebPreview(win, { loadBundle: loadFromRw });
    await doc.waitLoads();
    for (let i = 0; i < 4 && rafQ.size > 0; i++) { const b = Array.from(rafQ.values()); rafQ.clear(); b.forEach((f) => f()); }

    // Interact with V1: passcode submit + canvas virtual a11y Increment + open BottomSheet L1
    const pw = state.host.findByLabel("Studio Passcode");
    pw.el.focus();
    pw.el.value = "hmr-pw";
    pw.el.selectionStart = 6; pw.el.selectionEnd = 6;
    pw.el.dispatchEvent({ type: "input" });
    pw.el.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false, keyCode: 13 });
    state.host.flush();

    const cv1 = state.host.findByLabel("Studio Sketch Pad");
    assert.equal(state.host.triggerCanvasA11yAction(cv1.viewId, 101, 2), true);
    state.host.flush();

    state.host.findByLabel("Studio Open Sheet").el.click();
    state.host.flush();
    assert(state.host.findByLabel("Studio Sheet L1"), "Sheet L1 open before HMR");
    const s1 = state.host.findByLabel("Studio Status").text;
    assert(s1.includes("SUB:1 WK:1"), `expected SUB:1 WK:1, got '${s1}'`);
    assert(s1.includes("A11Y:1 MX:64") && s1.includes("TAG:V1"), `expected A11Y:1 MX:64 and TAG:V1, got '${s1}'`);

    // Modify source TAG:V1 -> TAG:V2 -> wait for live --watch SSE reload -> hotReload with replay
    const orig = fs.readFileSync(rwAppMbtPath, "utf8");
    const updated = orig.replace("TAG:V1", "TAG:V2");
    assert.notEqual(updated, orig);
    fs.writeFileSync(rwAppMbtPath, updated);

    const reloadEv = await sse.next((e) => e.event === "reload", "m02 hmr reload v2");
    assert.equal(reloadEv.data.kind, "bundle");
    const hmrRes = await state.hotReload(reloadEv.data);
    await doc.waitLoads();
    for (let i = 0; i < 4 && rafQ.size > 0; i++) { const b = Array.from(rafQ.values()); rafQ.clear(); b.forEach((f) => f()); }

    assert.equal(hmrRes.disposeResult.ok, true);
    assert.equal(hmrRes.disposeResult.clean, 1);
    assert.equal(hmrRes.replayResult.ok, true);

    const s2 = state.host.findByLabel("Studio Status").text;
    assert(s2.includes("TAG:V2"), `HMR V2 tag must appear, got '${s2}'`);
    assert(s2.includes("SUB:1"), `HMR must preserve submit count, got '${s2}'`);
    assert(s2.includes("A11Y:1 MX:64"), `HMR must preserve CanvasA11yAction, got '${s2}'`);
    assert.equal(state.host.findByLabel("Studio Passcode").el.value, "hmr-pw");
    assert(state.host.findByLabel("Studio Sheet L1"), "HMR must preserve open BottomSheet L1");
    const cv2 = state.host.findByLabel("Studio Sketch Pad");
    assert.deepEqual(pxAt(cv2.canvasEl, 76, 58), [37, 99, 235, 255], "HMR replayed a11y Increment must repaint marker pixels at x=76");

    const finalDisp = state.host.dispose();
    assert.equal(finalDisp.ok, true);
    assert.equal(finalDisp.clean, 1);
    assert.equal(finalDisp.liveTexts, 0);
    assert.equal(finalDisp.liveViews, 0);
    assert.equal(finalDisp.retireViolations, 0);
  } finally {
    sse.close();
  }
}
console.log("    [PASS] M-02 1/3: Read-only chmod a-w external multi-pkg full-feature app (pixels, sync drag, a11y, BackingLost, NavStack+L2 Sheet+Modal, wake, dispose=1) & --watch HMR replay verified.");
MJS

# Verify ZERO writes to the read-only external workspace.
node - "$m02_ro_root" "$ext_root/m02_ro_before.json" <<'JS'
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
assert.deepEqual(after, before, "chmod -R a-w m02 studio workspace must receive ZERO writes");
JS

kill -TERM "$m02_ro_srv_pid" "$m02_rw_srv_pid" 2>/dev/null || true
wait "$m02_ro_srv_pid" "$m02_rw_srv_pid" 2>/dev/null || true
m02_ci_docs_passed=$((m02_ci_docs_passed + 1))

echo "==> [web_ui Q-03 M-02 2/3] Verifying scripts/test-ui-native.sh wiring & locked test-host-failures.sh compatibility..."
bash -n scripts/test-ui-native.sh
bash -n scripts/test-host-failures.sh
bash -n scripts/preview-web-ui.sh
node - "$BASIS_ROOT" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const root = process.argv[2];
const uiNative = fs.readFileSync(path.join(root, "scripts/test-ui-native.sh"), "utf8");
const c11ExitIdx = uiNative.indexOf('if [[ $c11_only -eq 1 ]]; then');
const extAppIdx = uiNative.indexOf("bash scripts/test-external-app.sh");
const webUiIdx = uiNative.indexOf("bash scripts/test-web-ui.sh");
assert(c11ExitIdx >= 0, "missing --c11-only early exit in test-ui-native.sh");
assert(extAppIdx > c11ExitIdx, "test-external-app.sh must run after --c11-only exit");
assert(webUiIdx > extAppIdx, "test-web-ui.sh must run after --c11-only exit and test-external-app.sh");
assert(uiNative.slice(webUiIdx).includes('tee "$out/web_ui.txt"'), "test-web-ui.sh output must be tee'd to $out/web_ui.txt");
const previewShCode = fs.readFileSync(path.join(root, "scripts/preview-web-ui.sh"), "utf8")
  .split(/\r?\n/)
  .filter((l) => !l.trim().startsWith("#"))
  .join("\n");
assert(!/\bpython3?\b/.test(previewShCode), "preview-web-ui.sh must not invoke python");
assert(!/\bnpm\b/.test(previewShCode), "preview-web-ui.sh must not invoke npm");
console.log("    [PASS] M-02 2/3: test-ui-native.sh wiring strictly after --c11-only & zero python/npm in preview-web-ui.sh.");
JS
m02_ci_docs_passed=$((m02_ci_docs_passed + 1))

echo "==> [web_ui Q-03 M-02 3/3] Verifying README symlink, 4 synchronized docs & zero private absolute paths..."
[[ src/README.mbt.md -ef README.mbt.md ]] || { echo "error: src/README.mbt.md does not link to README.mbt.md" >&2; exit 1; }
[[ "$(readlink src/README.mbt.md)" == "../README.mbt.md" ]] || { echo "error: src/README.mbt.md symlink must be relative ../README.mbt.md" >&2; exit 1; }
node - "$BASIS_ROOT" <<'JS'
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const root = process.argv[2];

const docSpecs = [
  {
    file: "README.mbt.md",
    required: ["preview-web-ui.sh", "--external-mod", "--assets-dir", "--watch", "--open", "replay.js", "Backing Lost", "iOS Simulator", "Android Emulator"],
  },
  {
    file: "docs/ui-v2/run.md",
    required: ["preview-web-ui.sh", "--external-mod", "--assets-dir", "--watch", "--open", "replay.js", "toolbar.js", "inspector.js", "SetCanvasA11yNodes", "CanvasA11yAction", "CanvasBackingLost", "CoreText", "StaticLayout", "test-web-ui.sh"],
  },
  {
    file: "docs/mobile-architecture-overview.md",
    required: ["platforms/web_ui/", "preview-web-ui.sh", "locus_canvas.js", "canvasPointer", "SetCanvasA11yNodes", "CanvasBackingLost", "replay.js", "inspector.js", "test-web-ui.sh", "CoreText", "StaticLayout"],
  },
  {
    file: "docs/agent-project-profile.md",
    required: ["platforms/web_ui/", "preview-web-ui.sh", "test-web-ui.sh", "--external-mod", "--assets-dir", "--watch", "--open", "CanvasBackingLost", "iOS", "Android"],
  },
];

for (const spec of docSpecs) {
  const full = path.join(root, spec.file);
  assert(fs.existsSync(full), `missing required doc: ${spec.file}`);
  const txt = fs.readFileSync(full, "utf8");
  for (const kw of spec.required) {
    assert(txt.includes(kw), `doc ${spec.file} missing required keyword/command: ${kw}`);
  }
}

// Private absolute path scan across docs, preview/test scripts, and web_ui modules.
const privRe = new RegExp("(?:/" + "(?:Users|home)/[A-Za-z0-9._-]+|C:\\\\" + "Users\\\\[A-Za-z0-9._-]+)");
const scanTargets = [
  "README.mbt.md",
  "docs/ui-v2/run.md",
  "docs/mobile-architecture-overview.md",
  "docs/agent-project-profile.md",
  "scripts/preview-web-ui.sh",
  "scripts/test-web-ui.sh",
  "scripts/test-ui-native.sh",
];
for (const f of fs.readdirSync(path.join(root, "platforms/web_ui"))) {
  scanTargets.push(path.join("platforms/web_ui", f));
}
for (const rel of scanTargets) {
  const txt = fs.readFileSync(path.join(root, rel), "utf8");
  const m = txt.match(privRe);
  assert(!m, `private absolute path leak found in ${rel}: ${m ? m[0] : ""}`);
}
console.log("    [PASS] M-02 3/3: README symlink, 4 docs complete, zero private absolute paths.");
JS
m02_ci_docs_passed=$((m02_ci_docs_passed + 1))

m01_remaining=$((7 - m01_passed))
m02_remaining=$((4 - m02_passed))
m03_web_remaining=$((2 - m03_passed))
m01_replay_remaining=$((5 - m01_replay_passed))
m02_env_remaining=$((4 - m02_env_passed))
m03_inspector_remaining=$((3 - m03_inspector_passed))
m01_canvas_remaining=$((5 - m01_canvas_passed))
m02_ci_docs_remaining=$((3 - m02_ci_docs_passed))
echo "==> [web_ui] Summary: passed=$((m01_passed + m02_passed + m03_passed + m01_replay_passed + m02_env_passed + m03_inspector_passed + m01_canvas_passed + m02_ci_docs_passed)) failed=$((m01_failed + m02_failed + m03_failed + m01_replay_failed + m02_env_failed + m03_inspector_failed + m01_canvas_failed + m02_ci_docs_failed)) unknown=$((m01_unknown + m02_unknown + m03_unknown + m01_replay_unknown + m02_env_unknown + m03_inspector_unknown + m01_canvas_unknown + m02_ci_docs_unknown)) m01_checks_passed=${m01_passed}/7 m01_checks_remaining=${m01_remaining} m02_capabilities_passed=${m02_passed}/4 m02_capabilities_remaining=${m02_remaining} m03_gates_passed=${m03_passed}/2 m03_web_gates_remaining=${m03_web_remaining} m01_replay_checks_passed=${m01_replay_passed}/5 m01_replay_checks_remaining=${m01_replay_remaining} m02_env_checks_passed=${m02_env_passed}/4 m02_env_checks_remaining=${m02_env_remaining} m03_inspector_gates_passed=${m03_inspector_passed}/3 m03_inspector_gates_remaining=${m03_inspector_remaining} m01_canvas_checks_passed=${m01_canvas_passed}/5 m01_canvas_checks_remaining=${m01_canvas_remaining} m02_ci_docs_checks_passed=${m02_ci_docs_passed}/3 m02_ci_docs_checks_remaining=${m02_ci_docs_remaining}"
if [[ "$m01_failed" -ne 0 || "$m01_unknown" -ne 0 || "$m02_failed" -ne 0 || "$m02_unknown" -ne 0 || "$m03_failed" -ne 0 || "$m03_unknown" -ne 0 || "$m01_replay_failed" -ne 0 || "$m01_replay_unknown" -ne 0 || "$m02_env_failed" -ne 0 || "$m02_env_unknown" -ne 0 || "$m03_inspector_failed" -ne 0 || "$m03_inspector_unknown" -ne 0 || "$m01_canvas_failed" -ne 0 || "$m01_canvas_unknown" -ne 0 || "$m02_ci_docs_failed" -ne 0 || "$m02_ci_docs_unknown" -ne 0 ]]; then
  exit 1
fi
