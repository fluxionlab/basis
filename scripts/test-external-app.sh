#!/usr/bin/env bash
# End-to-end verification of a realistic multi-package external MoonBit business
# repository created strictly outside the basis repository tree:
#   - Independent moon.mod + >= 2 business sub-packages (models + pages)
#   - 0 non-comment ignore( in business blueprints
#   - Covers bold title, secure password TextField + on_submit, real asset:// PNG,
#     touchable @ui.canvas_view, NavStack + BottomSheet, and async wake (request_frame)
#   - Read-only external tree (chmod -R a-w) built via scripts/build-ui-root.sh --external-mod
#   - Verified on C11 roundtrip, macOS standalone iOS .app --smoke-test, and
#     Android API 35 smoke (when BASIS_ANDROID=required).
set -euo pipefail

if [[ $# -ne 0 ]]; then
  echo "Usage: $0" >&2
  exit 2
fi

BASIS_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$BASIS_ROOT"
export PATH="$HOME/.moon/bin:$PATH"

case ${BASIS_ANDROID:-} in
  ""|required) ;;
  *) echo "Unknown BASIS_ANDROID option: ${BASIS_ANDROID}" >&2; exit 1 ;;
esac

if [[ ${BASIS_IOS:-} == required && $(uname -s) != Darwin ]]; then
  echo "Required iOS external app test needs macOS (Darwin)" >&2
  exit 1
fi

ext_base=$(python3 - "$BASIS_ROOT" <<'PY'
from pathlib import Path
import os
import sys

basis_root = Path(sys.argv[1]).resolve()
explicit = os.environ.get("BASIS_EXTERNAL_TMPDIR", "").strip()

def is_inside_basis(cand: Path) -> bool:
    return cand == basis_root or basis_root in cand.parents

def overlaps_basis(cand: Path) -> bool:
    return is_inside_basis(cand) or cand in basis_root.parents

if explicit:
    cand = Path(explicit).expanduser().resolve()
    if overlaps_basis(cand):
        sys.exit(
            f"BASIS_EXTERNAL_TMPDIR must be strictly outside basis repository "
            f"(basis={basis_root}, got={cand})"
        )
    cand.mkdir(parents=True, exist_ok=True)
    if not cand.is_dir() or not os.access(cand, os.W_OK):
        sys.exit(f"BASIS_EXTERNAL_TMPDIR is not a writable directory: {cand}")
    print(cand)
    sys.exit(0)

candidates: list[Path] = []
seen: set[Path] = set()
for raw in (
    os.environ.get("TMPDIR", "").strip(),
    os.environ.get("RUNNER_TEMP", "").strip(),
    "/tmp",
    "/var/tmp",
):
    if not raw:
        continue
    cand = Path(raw).expanduser().resolve()
    if cand in seen:
        continue
    seen.add(cand)
    if cand.is_dir() and os.access(cand, os.W_OK):
        candidates.append(cand)

# Pass 1: prefer a writable base completely disjoint from basis_root
# (neither inside basis_root nor an ancestor of basis_root).
for cand in candidates:
    if not overlaps_basis(cand):
        print(cand)
        sys.exit(0)

# Pass 2: allow an ancestor temp base (e.g. /tmp when basis_root is /tmp/<clone>)
# as long as it is not inside basis_root; mktemp -d creates a fresh sibling
# directory that is strictly disjoint from basis_root (re-verified below).
for cand in candidates:
    if not is_inside_basis(cand):
        print(cand)
        sys.exit(0)

sys.exit(
    f"Could not find a writable temporary directory strictly outside basis repository ({basis_root})"
)
PY
)

ext_root="$(mktemp -d "$ext_base/basis-ext-e2e.XXXXXX")"
cleanup() {
  if [[ -n "${ext_root:-}" && -d "$ext_root" ]]; then
    chmod -R u+w "$ext_root" >/dev/null 2>&1 || true
    rm -rf "$ext_root"
  fi
}
trap cleanup EXIT

python3 - "$BASIS_ROOT" "$ext_root" <<'PY'
from pathlib import Path
import sys

basis_real = Path(sys.argv[1]).resolve()
ext_real = Path(sys.argv[2]).resolve()

if ext_real == basis_real:
    sys.exit(f"External directory {ext_real} must not equal basis root {basis_real}")

try:
    ext_real.relative_to(basis_real)
    sys.exit(f"External directory {ext_real} must not lie inside basis root {basis_real}")
except ValueError:
    pass

try:
    basis_real.relative_to(ext_real)
    sys.exit(f"External directory {ext_real} must not be an ancestor of basis root {basis_real}")
except ValueError:
    pass

print(f"==> [external_app] Verified external workspace outside basis repo: {ext_real}")
PY

ext_proj="$ext_root/field_notes"
ext_assets="$ext_root/assets"
build_out="$ext_root/out_native"
ios_out="$ext_root/out_ios"
ext_tmp="$ext_root/tmp"

mkdir -p "$ext_proj/src/models" "$ext_proj/src/pages" "$ext_assets/icons" "$ext_assets/_drafts" "$ext_tmp"
export TMPDIR="$ext_tmp"

# Populate hidden/metadata files in external assets dir to verify [Q03-P2-B]
# filtering across iOS bundle copy and Android APK verification.
printf 'ds-store-meta\n' > "$ext_assets/.DS_Store"
: > "$ext_assets/icons/.gitkeep"
printf 'thumbs-meta\n' > "$ext_assets/Thumbs.db"
printf 'picasa-meta\n' > "$ext_assets/picasa.ini"
printf 'backup-meta\n' > "$ext_assets/icons/badge.png~"
printf 'draft-meta\n' > "$ext_assets/_drafts/ignored.png"

# Generate a valid 24x24 RGBA PNG icon strictly outside the basis repository.
python3 - "$ext_assets/icons/badge.png" <<'PY'
from pathlib import Path
import struct
import sys
import zlib

w, h = 24, 24
rows = bytearray()
for y in range(h):
    rows.append(0)
    for x in range(w):
        if 4 <= x < 20 and 4 <= y < 20:
            rows.extend((37, 99, 235, 255))
        else:
            rows.extend((241, 245, 249, 255))

def chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
png = (
    b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", ihdr)
    + chunk(b"IDAT", zlib.compress(bytes(rows)))
    + chunk(b"IEND", b"")
)
Path(sys.argv[1]).write_bytes(png)
PY

cat > "$ext_proj/moon.mod" <<'EOF'
name = "acme/field_notes"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/delta@0.1.0",
  "fluxionlab/layout@0.1.0",
  "fluxionlab/locus@0.1.0",
}
EOF

cat > "$ext_proj/src/models/moon.pkg" <<'EOF'
import {
  "fluxionlab/basis/ui",
  "fluxionlab/delta/core",
}
EOF

cat > "$ext_proj/src/models/models.mbt" <<'EOF'
///|
pub struct FieldNotesState {
  note_count : @core.Atom[Int32]
  passcode : @core.Atom[String]
  submit_count : @core.Atom[Int32]
  badge_dims : @core.Atom[String]
  canvas_taps : @core.Atom[Int32]
  wake_ticks : @core.Atom[Int32]
  nav : @ui.NavController
  sheet : @ui.BottomSheetController
  canvas_ctrl : @ui.CanvasController
}

///|
pub fn FieldNotesState::new(ctx : @ui.ViewCtx) -> FieldNotesState {
  {
    note_count: ctx.atom(0),
    passcode: ctx.atom(""),
    submit_count: ctx.atom(0),
    badge_dims: ctx.atom("pending"),
    canvas_taps: ctx.atom(0),
    wake_ticks: ctx.atom(0),
    nav: @ui.NavController::new(),
    sheet: @ui.BottomSheetController::new(),
    canvas_ctrl: @ui.CanvasController::new(),
  }
}

///|
pub fn FieldNotesState::status_text(self : FieldNotesState) -> String {
  "Notes: \{self.note_count.get()} | Submits: \{self.submit_count.get()} | Wakes: \{self.wake_ticks.get()} | Canvas: \{self.canvas_taps.get()}"
}

///|
pub fn FieldNotesState::badge_summary(self : FieldNotesState) -> String {
  "Badge: \{self.badge_dims.get()}"
}

///|
pub fn FieldNotesState::record_note_and_wake(
  self : FieldNotesState,
  ctx : @ui.ViewCtx,
) -> Unit {
  self.note_count.update(n => n + 1)
  self.wake_ticks.update(n => n + 1)
  ctx.request_frame()
}

///|
pub fn FieldNotesState::record_submit(
  self : FieldNotesState,
  ctx : @ui.ViewCtx,
) -> Unit {
  self.submit_count.update(n => n + 1)
  self.wake_ticks.update(n => n + 1)
  ctx.request_frame()
}

///|
pub fn FieldNotesState::record_canvas_tap(
  self : FieldNotesState,
  ctx : @ui.ViewCtx,
) -> Unit {
  self.canvas_taps.update(n => n + 1)
  self.canvas_ctrl.mark_dirty()
  ctx.request_frame()
}

///|
pub fn FieldNotesState::record_badge_loaded(
  self : FieldNotesState,
  width : Double,
  height : Double,
) -> Unit {
  let w = width.round().to_int()
  let h = height.round().to_int()
  self.badge_dims.set("\{w}x\{h}")
}
EOF

cat > "$ext_proj/src/pages/moon.pkg" <<'EOF'
import {
  "acme/field_notes/models",
  "fluxionlab/basis/ui",
  "fluxionlab/basis/ui_wire",
  "fluxionlab/layout",
  "fluxionlab/locus",
}
EOF

cat > "$ext_proj/src/pages/pages.mbt" <<'EOF'
///|
fn build_sheet_panel(
  sheet_ctx : @ui.ViewCtx,
  state : @models.FieldNotesState,
) -> Unit {
  @ui.box(sheet_ctx)
  ..style(
    @layout.flex_column()
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
  )
  ..background(@ui.Color::white())
  ..corner_radius(14.0)
  ..a11y(role=@ui_wire.A11yRole::Sheet, label="Quick Actions Sheet")
  ..children(panel => {
    @ui.static_text(panel, "Quick Actions")
    ..font_size(16.0)
    ..font_weight(@ui.FontWeight::Bold)
    ..color(@ui.Color::rgb(15, 23, 42))
    ..a11y(role=@ui_wire.A11yRole::Header, label="Quick Actions Title")
    .mount()

    @ui.row(panel)
    ..style(
      @layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
    )
    ..children(actions => {
      @ui.static_button(actions, "Wake Sync")
      ..background(@ui.Color::rgb(37, 99, 235))
      ..a11y(role=@ui_wire.A11yRole::Button, label="Wake Sync")
      ..on_press(() => state.record_note_and_wake(actions))
      .mount()

      @ui.static_button(actions, "Dismiss")
      ..background(@ui.Color::rgb(100, 116, 139))
      ..a11y(role=@ui_wire.A11yRole::Button, label="Dismiss Sheet")
      ..on_press(() => {
        let _ = state.sheet.dismiss()
      })
      .mount()
    })
    .mount()
  })
  .mount()
}

///|
fn build_detail_page(
  detail_ctx : @ui.ViewCtx,
  state : @models.FieldNotesState,
) -> Unit {
  @ui.column(detail_ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.percent(1.0), @layout.percent(1.0))
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
  )
  ..background(@ui.Color::rgb(248, 250, 252))
  ..a11y(role=@ui_wire.A11yRole::Group, label="Detail Page")
  ..children(page => {
    @ui.static_text(page, "Field Note Detail")
    ..font_size(18.0)
    ..font_weight(@ui.FontWeight::Bold)
    ..color(@ui.Color::rgb(15, 23, 42))
    ..a11y(role=@ui_wire.A11yRole::Header, label="Detail Title")
    .mount()

    @ui.text(page, () => state.status_text())
    ..font_size(14.0)
    ..color(@ui.Color::rgb(51, 65, 85))
    ..a11y(role=@ui_wire.A11yRole::Text, label="Detail Status")
    .mount()

    @ui.static_button(page, "Back Home")
    ..background(@ui.Color::rgb(15, 118, 110))
    ..a11y(role=@ui_wire.A11yRole::Button, label="Back Home")
    ..on_press(() => {
      let _ = state.nav.pop()
    })
    .mount()
  })
  .mount()
}

///|
fn build_home_page(
  home_ctx : @ui.ViewCtx,
  state : @models.FieldNotesState,
) -> Unit {
  let marker_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())

  @ui.scroll_view(home_ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.percent(1.0), @layout.percent(1.0)),
  )
  ..background(@ui.Color::rgb(241, 245, 249))
  ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="Field Notes Scroll")
  ..children(sc => {
    @ui.column(sc)
    ..bind_style(() => {
      let sa = sc.safe_area()
      @layout.flex_column()
      .with_width(@layout.percent(1.0))
      .with_padding(
        @layout.LengthPercentageEdges::new(
          @layout.lp_px(sa.top() + 14.0),
          @layout.lp_px(sa.right() + 14.0),
          @layout.lp_px(sa.bottom() + 14.0),
          @layout.lp_px(sa.left() + 14.0),
        ),
      )
      .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0))
      .with_flex_shrink(0.0)
    })
    ..a11y(role=@ui_wire.A11yRole::Group, label="Field Notes Home")
    ..children(col => {
      // Bold title + real asset:// PNG badge icon
      @ui.row(col)
      ..style(
        @layout.flex_row()
        .with_align_items(@layout.AlignItems::Center)
        .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
      )
      ..a11y(role=@ui_wire.A11yRole::Group, label="Header Row")
      ..children(hdr => {
        @ui.image(hdr, "asset://icons/badge.png")
        ..style(@layout.flex_column().with_size(@layout.px(24.0), @layout.px(24.0)))
        ..corner_radius(6.0)
        ..a11y(role=@ui_wire.A11yRole::Image, label="Field Badge")
        ..on_loaded((w, h) => state.record_badge_loaded(w, h))
        .mount()

        @ui.static_text(hdr, "Field Notes")
        ..font_size(20.0)
        ..font_weight(@ui.FontWeight::Bold)
        ..color(@ui.Color::rgb(15, 23, 42))
        ..a11y(role=@ui_wire.A11yRole::Header, label="Field Notes Title")
        .mount()
      })
      .mount()

      // Reactive status & badge metadata
      @ui.text(col, () => state.status_text())
      ..font_size(14.0)
      ..color(@ui.Color::rgb(30, 41, 59))
      ..a11y(role=@ui_wire.A11yRole::Text, label="Field Notes Status")
      .mount()

      @ui.text(col, () => state.badge_summary())
      ..font_size(12.0)
      ..color(@ui.Color::rgb(100, 116, 139))
      ..a11y(role=@ui_wire.A11yRole::Text, label="Badge Status")
      .mount()

      // Secure password TextField with on_submit
      @ui.text_field(col)
      ..style(@layout.flex_column().with_size(@layout.px(280.0), @layout.px(42.0)))
      ..placeholder("Vault Passcode")
      ..secure(true)
      ..autofill(@ui_wire.AutofillKind::Password)
      ..return_key_type(@ui_wire.ReturnKeyType::Done)
      ..background(@ui.Color::white())
      ..border(@ui.Color::rgb(203, 213, 225), 1.0)
      ..corner_radius(8.0)
      ..a11y(role=@ui_wire.A11yRole::TextField, label="Vault Passcode")
      ..on_change(v => state.passcode.set(v))
      ..on_submit(() => state.record_submit(col))
      .mount()

      // Action buttons: Capture Note (triggers wake), NavStack push, BottomSheet open
      @ui.row(col)
      ..style(
        @layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..children(actions => {
        @ui.static_button(actions, "Capture Note")
        ..background(@ui.Color::rgb(37, 99, 235))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Capture Note")
        ..on_press(() => state.record_note_and_wake(actions))
        .mount()

        @ui.static_button(actions, "Open Detail")
        ..background(@ui.Color::rgb(15, 118, 110))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Open Detail")
        ..on_press(() => {
          let _ = state.nav.push("detail", d => build_detail_page(d, state))
        })
        .mount()

        @ui.static_button(actions, "Open Sheet")
        ..background(@ui.Color::rgb(71, 85, 105))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Open Sheet")
        ..on_press(() => {
          let _ = state.sheet.open(s => build_sheet_panel(s, state), key="quick")
        })
        .mount()
      })
      .mount()

      // Touchable @ui.canvas_view sketch pad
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
      ..a11y(role=@ui_wire.A11yRole::Canvas, label="Sketch Pad")
      ..setup((scene, _router, _scope) => {
        let track = scene.create_node(
          visual=@locus.NodeVisual::from_box(
            @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0xe2e8f0ffU)),
          ),
          rect=@locus.Rect::new(16.0, 52.0, 248.0, 16.0),
        )
        let marker = scene.create_node(
          visual=@locus.NodeVisual::from_box(
            @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x2563ebffU)),
          ),
          rect=@locus.Rect::new(24.0, 40.0, 32.0, 40.0),
        )
        let _ = scene.append_child(scene.root(), track)
        let _ = scene.append_child(scene.root(), marker)
        marker_node.val = marker
      })
      ..on_pointer(p => {
        match p.kind() {
          Down | Move => {
            p.consume()
            p.prevent_parent_scroll()
            let next_x = p.x().max(16.0).min(232.0)
            let next_y = p.y().max(16.0).min(64.0)
            if p.scene().contains(marker_node.val) {
              let _ = p
                .scene()
                .set_rect(
                  marker_node.val,
                  @locus.Rect::new(next_x, next_y, 32.0, 40.0),
                )
            }
            p.mark_dirty()
            state.record_canvas_tap(col)
          }
          Up | Cancel => {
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
pub fn field_notes_root(ctx : @ui.ViewCtx) -> Unit {
  let state = @models.FieldNotesState::new(ctx)

  @ui.stack(ctx)
  ..style(
    @layout.flex_column().with_size(
      @layout.percent(1.0),
      @layout.percent(1.0),
    ),
  )
  ..background(@ui.Color::rgb(241, 245, 249))
  ..a11y(role=@ui_wire.A11yRole::Group, label="Field Notes Root")
  ..children(st => {
    @ui.navigation_stack(
      st,
      controller=state.nav,
      root_key="home",
      root=home_ctx => build_home_page(home_ctx, state),
    )
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(@layout.dim_edges_uniform(@layout.px(0.0)))
      .with_size(@layout.percent(1.0), @layout.percent(1.0)),
    )
    ..a11y(role=@ui_wire.A11yRole::Group, label="Field Notes NavStack")
    .mount()

    @ui.bottom_sheet(st, controller=state.sheet)
    ..a11y(role=@ui_wire.A11yRole::Sheet, label="Field Notes BottomSheet")
    .mount()
  })
  .mount()
}
EOF

# Verify 0 non-comment ignore( across all generated external business blueprints.
python3 - "$ext_proj/src" <<'PY'
from pathlib import Path
import sys

def strip_comments_and_strings(line: str) -> str:
    if line.lstrip().startswith("#|"):
        return ""
    out: list[str] = []
    stack: list[list] = [["code", 0]]
    i, n = 0, len(line)
    while i < n:
        mode = stack[-1][0]
        ch = line[i]
        if mode == "str":
            if ch == "\\":
                if i + 1 < n and line[i + 1] == "{":
                    out.append(" ")
                    stack.append(["code", 1])
                    i += 2
                    continue
                i += 2
                continue
            if ch == '"':
                out.append('""')
                stack.pop()
                i += 1
                continue
            i += 1
            continue
        if ch == "/" and i + 1 < n and line[i + 1] == "/":
            break
        if ch == '"':
            stack.append(["str", 0])
            i += 1
            continue
        if ch == "'":
            out.append("''")
            i += 1
            escaped = False
            while i < n:
                c = line[i]
                if escaped:
                    escaped = False
                elif c == "\\":
                    escaped = True
                elif c == "'":
                    i += 1
                    break
                i += 1
            continue
        if ch == "{" and len(stack) > 1:
            stack[-1][1] += 1
            out.append(ch)
            i += 1
            continue
        if ch == "}" and len(stack) > 1:
            stack[-1][1] -= 1
            if stack[-1][1] == 0:
                out.append(" ")
                stack.pop()
            else:
                out.append(ch)
            i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)

src_root = Path(sys.argv[1])
mbt_files = sorted(src_root.rglob("*.mbt"))
if len(mbt_files) < 2:
    sys.exit(f"Expected >= 2 business .mbt files in external project, got {len(mbt_files)}")
for path in mbt_files:
    hits = [
        idx for idx, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1)
        if "ignore(" in strip_comments_and_strings(raw)
    ]
    if hits:
        sys.exit(f"Non-comment ignore( found in external business blueprint {path}: lines {hits}")
print(f"==> [external_app] Verified {len(mbt_files)} sub-package blueprints with 0 non-comment ignore(")
PY

# Lock external repository read-only to prove zero writes into the external project.
chmod -R a-w "$ext_proj"

echo "==> [external_app] Building read-only external multi-package app via build-ui-root.sh --external-mod (relative paths from external dir)..."
(
  cd "$ext_root"
  bash "$BASIS_ROOT/scripts/build-ui-root.sh" \
    --external-mod "field_notes" \
    --entry-pkg acme/field_notes/pages \
    --entry-fn field_notes_root \
    --out "out_native"
)
[[ -x "$build_out/basis_ui_roundtrip" && -s "$build_out/ui_native.c" ]] || {
  echo "Relative-path build-ui-root.sh --external-mod did not populate $build_out" >&2
  exit 1
}

echo "==> [external_app] Verifying build-ui-root.sh --custom relative path & @headless auto-import..."
cat > "$ext_root/custom_rel_root.mbt" <<'EOF'
///|
pub fn custom_rel_root(ctx : @ui.ViewCtx) -> Unit {
  let ver = @headless.version()
  let count = ctx.atom(0)
  @ui.column(ctx)
  ..a11y(role=@ui_wire.A11yRole::Group, label="Custom Rel Root")
  ..children(col => {
    @ui.text(col, () => "Headless \{ver}: \{count.get()}")
    ..a11y(role=@ui_wire.A11yRole::Text, label="Custom Rel Status")
    .mount()

    @ui.static_button(col, "Bump")
    ..a11y(role=@ui_wire.A11yRole::Button, label="Bump")
    ..on_press(() => count.update(n => n + 1))
    .mount()
  })
  .mount()
}
EOF
(
  cd "$ext_root"
  bash "$BASIS_ROOT/scripts/build-ui-root.sh" \
    --custom "custom_rel_root.mbt" custom_rel_root \
    --out "out_custom_rel"
)
[[ -x "$ext_root/out_custom_rel/basis_ui_roundtrip" && -s "$ext_root/out_custom_rel/ui_native.a" ]] || {
  echo "Relative-path build-ui-root.sh --custom did not populate $ext_root/out_custom_rel" >&2
  exit 1
}
"$ext_root/out_custom_rel/basis_ui_roundtrip" \
  --verify-default-root \
  --expect-button "Bump" \
  --expect-label "Custom Rel Status" \
  --expect-before "Headless 0.1.0: 0" \
  --expect-after "Headless 0.1.0: 1"

echo "==> [external_app] Running C11 default-root interaction, reconnect & strict teardown verification..."
"$build_out/basis_ui_roundtrip" \
  --verify-default-root \
  --expect-button "Capture Note" \
  --expect-label "Field Notes Status" \
  --expect-before "Notes: 0 | Submits: 0 | Wakes: 0 | Canvas: 0" \
  --expect-after "Notes: 1 | Submits: 0 | Wakes: 1 | Canvas: 0"

echo "==> [external_app] Running C11 comprehensive feature probe (Bold, secure+on_submit, asset:// PNG, canvas pointer, NavStack+BottomSheet, wake)..."
cat > "$build_out/ext_feature_probe.c" <<'EOF'
#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_host.h"

#include <assert.h>
#include <inttypes.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int utf16_equals_ascii(const uint16_t *u16, int32_t len, const char *s) {
  size_t slen = strlen(s);
  if ((size_t)len != slen) {
    return 0;
  }
  for (size_t i = 0; i < slen; i++) {
    if (u16[i] != (uint16_t)(unsigned char)s[i]) {
      return 0;
    }
  }
  return 1;
}

int main(int argc, char **argv) {
  if (argc != 2) {
    fprintf(stderr, "Usage: %s <assets-dir>\n", argv[0]);
    return 2;
  }
  moonbit_init();

  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);
  basis_ui_host_set_asset_root(&host, argv[1]);

  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 20.0, 0.0, 16.0, 0.0);
  assert(inst > 0);
  basis_ui_host_bind_wake(&host, inst);
  assert(basis_ui_host_tick(&host, inst) == 1);

  /* 1. Bold title verification */
  const basis_ui_view_t *title = basis_ui_host_find_by_a11y_label(&host, "Field Notes Title");
  assert(title != NULL && title->has_shaped_text);
  const basis_ui_text_obj_t *title_obj =
      (const basis_ui_text_obj_t *)basis_text_pool_get(&host.pool, title->shaped_text_id);
  assert(title_obj != NULL && title_obj->font_weight >= 700);

  /* 2. Real external asset://icons/badge.png decode + intrinsic size callback */
  assert(basis_ui_host_process_pending_images(&host, inst) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  const basis_ui_view_t *badge = basis_ui_host_find_by_a11y_label(&host, "Field Badge");
  assert(badge != NULL && badge->image_load_state == 1);
  assert(badge->image_decoded_width == 24 && badge->image_decoded_height == 24);
  const basis_ui_view_t *badge_status = basis_ui_host_find_by_a11y_label(&host, "Badge Status");
  assert(badge_status != NULL &&
         utf16_equals_ascii(badge_status->text, badge_status->text_len, "Badge: 24x24"));

  /* 3. Secure password field + on_submit + async wake */
  const basis_ui_view_t *pw = basis_ui_host_find_by_a11y_label(&host, "Vault Passcode");
  assert(pw != NULL && pw->kind == BASIS_UI_VIEW_TEXT_FIELD && pw->text_input_secure == 1);
  int32_t wakes_before = atomic_load(&host.wake_count);
  assert(basis_ui_host_enqueue_text_input_submit(&host, inst, pw->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(atomic_load(&host.wake_count) > wakes_before);
  assert(basis_ui_host_drain_wake(&host, inst) == 1);

  /* 4. Touchable @ui.canvas_view pointer Down / Move / Up */
  const basis_ui_view_t *canvas = basis_ui_host_find_by_a11y_label(&host, "Sketch Pad");
  assert(canvas != NULL && canvas->kind == BASIS_UI_VIEW_CANVAS_VIEW && canvas->canvas_backing != NULL);
  int32_t canvas_id = canvas->view_id;
  int32_t arb_down = basis_ui_host_canvas_pointer(&host, inst, canvas_id, 1, 0, 80.0, 50.0);
  assert((arb_down & 1) != 0 && (arb_down & 4) != 0); /* CONSUMED | PREVENT_PARENT */
  int32_t arb_move = basis_ui_host_canvas_pointer(&host, inst, canvas_id, 1, 1, 140.0, 56.0);
  assert((arb_move & 1) != 0 && (arb_move & 4) != 0);
  int32_t arb_up = basis_ui_host_canvas_pointer(&host, inst, canvas_id, 1, 2, 140.0, 56.0);
  assert((arb_up & 1) != 0);
  assert(basis_ui_host_tick(&host, inst) == 1);
  const basis_ui_view_t *status = basis_ui_host_find_by_a11y_label(&host, "Field Notes Status");
  assert(status != NULL &&
         utf16_equals_ascii(status->text, status->text_len,
                            "Notes: 0 | Submits: 1 | Wakes: 1 | Canvas: 2"));

  /* 5. BottomSheet open + Wake Sync button + dismiss */
  const basis_ui_view_t *open_sheet = basis_ui_host_find_by_a11y_label(&host, "Open Sheet");
  assert(open_sheet != NULL);
  assert(basis_ui_host_enqueue_press(&host, inst, open_sheet->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(basis_ui_host_find_by_a11y_label(&host, "Quick Actions Title") != NULL);
  const basis_ui_view_t *wake_sync = basis_ui_host_find_by_a11y_label(&host, "Wake Sync");
  assert(wake_sync != NULL);
  int32_t wakes_before_sync = atomic_load(&host.wake_count);
  assert(basis_ui_host_enqueue_press(&host, inst, wake_sync->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(atomic_load(&host.wake_count) > wakes_before_sync);
  const basis_ui_view_t *dismiss_sheet = basis_ui_host_find_by_a11y_label(&host, "Dismiss Sheet");
  assert(dismiss_sheet != NULL);
  assert(basis_ui_host_enqueue_press(&host, inst, dismiss_sheet->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(basis_ui_host_find_by_a11y_label(&host, "Quick Actions Title") == NULL);

  /* 6. NavStack push detail page + pop back home */
  const basis_ui_view_t *open_detail = basis_ui_host_find_by_a11y_label(&host, "Open Detail");
  assert(open_detail != NULL);
  assert(basis_ui_host_enqueue_press(&host, inst, open_detail->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(basis_ui_host_find_by_a11y_label(&host, "Detail Title") != NULL);
  const basis_ui_view_t *back_home = basis_ui_host_find_by_a11y_label(&host, "Back Home");
  assert(back_home != NULL);
  assert(basis_ui_host_enqueue_press(&host, inst, back_home->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(basis_ui_host_find_by_a11y_label(&host, "Detail Title") == NULL);

  /* 7. Strict clean teardown */
  int32_t total_wakes = atomic_load(&host.wake_count);
  basis_ui_host_unbind_wake(&host, inst);
  basis_ui_host_destroy_views(&host);
  basis_ui_install(basis_ui_host_callbacks(&host));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&host.pool));
  assert(host.destroyed_text_objs == host.pool.alloc_count);
  assert(basis_ui_host_deinit(&host) == 0);

  printf(
      "C11 external feature probe passed: bold=1 secure_submit=1 asset_png=24x24 "
      "canvas_pointer=1 nav_stack=1 bottom_sheet=1 wakes=%" PRId32 " clean=1\n",
      total_wakes);
  return 0;
}
EOF

clang -std=c11 -I"$HOME/.moon/include" -Isrc/ui_native -Iplatforms/shared \
  -fwrapv -fno-strict-aliasing -ffp-contract=off \
  -Wall -Wextra -Werror -Wswitch-enum \
  "$build_out/ext_feature_probe.c" \
  "$build_out/basis_text_pool.o" \
  "$build_out/basis_ui_wire.o" \
  "$build_out/basis_ui_canvas.o" \
  "$build_out/basis_ui_host.o" \
  "$build_out/ui_native.a" \
  -pthread -lm -o "$build_out/ext_feature_probe"
"$build_out/ext_feature_probe" "$ext_assets"

ios_ran=0
if [[ $(uname -s) == Darwin ]]; then
  echo "==> [external_app] Building & smoke-testing standalone iOS Simulator .app with external PNG asset..."
  bash scripts/build-ios-ui.sh \
    --custom-root "$build_out/ui_native.c" \
    --assets-dir "$ext_assets" \
    --bundle-id lab.fluxion.external.fieldnotes \
    --app-name FieldNotes \
    --expect-asset asset://icons/badge.png \
    --out "$ios_out" \
    --smoke-test
  for skipped in ".DS_Store" "icons/.gitkeep" "Thumbs.db" "picasa.ini" "icons/badge.png~" "_drafts"; do
    if [[ -e "$ios_out/FieldNotes.app/assets/$skipped" ]]; then
      echo "Ignored asset unexpectedly copied into iOS bundle: $skipped" >&2
      exit 1
    fi
  done
  [[ -s "$ios_out/FieldNotes.app/assets/icons/badge.png" ]] || {
    echo "Expected external asset missing from iOS bundle: icons/badge.png" >&2
    exit 1
  }
  ios_ran=1
fi

android_ran=0
if [[ ${BASIS_ANDROID:-} == required ]]; then
  echo "==> [external_app] Building & smoke-testing Android API 35 APK with external PNG asset..."
  bash scripts/build-android-ui.sh smoke \
    --custom-root "$build_out/ui_native.c" \
    --assets-dir "$ext_assets" \
    --application-id lab.fluxion.external.fieldnotes \
    --expect-asset asset://icons/badge.png
  android_ran=1
fi

echo "External multi-package app E2E passed: ext_root=$ext_root pkgs=2 readonly=1 c11=1 ios=$ios_ran android=$android_ran failed=0 unknown=0"
