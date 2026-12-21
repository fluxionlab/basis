#!/usr/bin/env bash
# Automated end-to-end verification for the Basis Web live-preview host (`C-01`, `C-02`).
# M-01.S1 slice coverage (6/7 M-01 checks; Check 7 full DOM materializer lands in M-01.S2):
#   1. scripts/basis-tool.sh two-level _build/negative.* fallback (R11)
#   2. gen-web-wrapper & --target js --release --deny-warn across all 3 modes / 9 roots,
#      Uint8Array <-> Bytes lossless bridge, rAF wake coalescing, reconnect ext, dispose=1 (R1, R2)
#   3. serve-web / preview-web-ui.sh --port 0 static shell, bundle, assets & --open hook (R3, R4)
#   4. /__assets/<rel_path> path traversal (403) and hidden/metadata (404) security filtering (R4)
#   5. --watch incremental hot-reload SSE state machine (reload / build_error / new-client sync /
#      recovery / --custom ignore( re-validation N-01) (R4)
#   6. Restricted PATH execution with python3 and npm masked/absent (R3)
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
echo "==> [web_ui 1/6] Verifying scripts/basis-tool.sh two-level _build/negative.* fallback..."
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
echo "==> [web_ui 2/6] Preparing read-only external multi-package workspace & assets..."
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
echo "==> [web_ui 3/6 & 4/6] Verifying serve-web --port 0 static serving, --open hook & /__assets/ security..."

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
echo "==> [web_ui 5/6] Verifying --watch SSE reload / build_error / survival / recovery & --custom N-01..."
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
echo "==> [web_ui 6/6] Verifying preview-web-ui.sh under restricted PATH without python3 or npm..."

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

m01_remaining=$((7 - m01_passed))
echo "==> [web_ui] Summary: passed=$m01_passed failed=$m01_failed unknown=$m01_unknown m01_checks_passed=${m01_passed}/7 m01_checks_remaining=${m01_remaining}"
if [[ "$m01_failed" -ne 0 || "$m01_unknown" -ne 0 ]]; then
  exit 1
fi
