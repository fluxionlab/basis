# fluxionlab/basis

Basis compiles MoonBit business logic to native code. The same application drives an in-memory host, UIKit and Android Views. Start with the counter. None of the samples requires an account, an SMS or a verification service.

## Run the example

Use a Git checkout with symlinks, the [CI toolchain and dependency revisions](.github/workflows/ci.yml), MoonBit in `$HOME/.moon`, Node 22 or later, Python 3.10+ and Clang. Put matching checkouts of `delta`, `layout`, `locus`, and `headless` next to basis, or export `DELTA_DIR`, `LAYOUT_DIR`, `LOCUS_DIR`, and `HEADLESS_DIR` with their absolute paths (linked read-only under `.deps/{delta,layout,locus,headless}`). The workspace uses those sources directly (pinned Wave 1 upstream SHAs: `delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`, `layout` `4639a577273d97fd9635fa73a875f631819d268f`, `locus` `51ecabf64e1aa16a222e028e22092f531191ebab`, `headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`). Run the following from the repository root.

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
for target in native js wasm-gc; do
  moon test --target "$target" ./src -v || exit 1
done
```

Each run should report all three README tests as `ok` (the baseline check, the Phase 1 `@app` roots, and the Phase 2 composable `@ui` card). Run the package so Moon discovers the linked README. The [root package](src/pkg.generated.mbti) provides the version. Import [fluxionlab/basis/app](src/app/pkg.generated.mbti) for Phase 1 fixed-slot roots, [fluxionlab/basis/ui](src/ui/pkg.generated.mbti) for Phase 2 arbitrary-depth `ViewCtx` components, and `fluxionlab/delta` / `fluxionlab/layout` for reactive state and box styles.

```mbt check
///|
test "readme: workspace baseline" {
  assert_eq(@basis.version(), "0.1.0")
}

///|
fn by_fives(rt : @delta.Runtime) -> @app.Column {
  let count = @delta.atom(rt, 20)
  @app.column()
  ..text(() => count.get().to_string())
  ..button(() => count.update(n => n + 5))
}

///|
test "readme: press and close three business roots" {
  for
    (root, before, after) in [
      (@app.counter, "0", "1"),
      (@app.pairs, "10", "12"),
      (by_fives, "20", "25"),
    ] {
    let app = @app.mount(root, 1, 320, 480, 2).unwrap()
    let host = @app.Memory::new(app, (_, size) => (40, size, size * 0.8))
    assert_true(host.tick())
    let label = host.view(2).unwrap()
    assert_eq(label.text, Some(before))
    assert_true(host.send(Press))
    assert_true(host.tick())
    assert_eq(label.text, Some(after))
    assert_true(physical_equal(label, host.view(2).unwrap()))
    assert_true(host.close())
    assert_true(host.is_drained())
  }
}
```

The root runs once inside its owner scope. Mount takes a host generation, logical width and height, and display scale. The memory host supplies deterministic width, height and baseline measurements. Its first tick publishes the label in slot 2. The next tick delivers the press and updates that same view. Closing releases the application and its presentation resources.

## Phase 2 composable UI (`src/ui/`)

For arbitrary-depth nested mobile layouts, import [fluxionlab/basis/ui](src/ui/pkg.generated.mbti). Each component function receives a `@ui.ViewCtx`, cascades builder properties with `..`, and terminates with `.mount() -> Unit` (zero `ignore(...)` warnings under `--deny-warn`) or `.handle() -> @ui.ViewHandle` when a handle is needed. Each component runs once in its own `@delta.OwnerScope`, with view-scoped callback slots backed by `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell` that clear automatically in `on_cleanup` to prevent Perceus RC reference cycles. Internally, `src/ui/` delegates virtual list height/max-width trees and reorder validation to `@headless` (`FenwickSizes`, `SpanMaxTree`, `validate_reorder_info`) without leaking `@headless` into the public `.mbti` facade and converts 31-bit text pool handles through `@layout.ShapedTextId::{from_pool_index, to_pool_index}`, while `src/ui_wire/` delegates embedded `@locus` v1 frame validation to zero-allocation `@locus.validate_frame_view`.

```mbt check
///|
fn composable_counter_card(ctx : @ui.ViewCtx) -> Unit {
  let count = ctx.atom(0)
  let show_details = ctx.atom(false)

  @ui.column(ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.percent(1.0), @layout.percent(1.0))
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
  )
  ..background(@ui.Color::rgb(241, 245, 249))
  ..a11y(label="Readme Root")
  ..children(root => {
    @ui.box(root)
    ..style(
      @layout.flex_column()
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
    )
    ..background(@ui.Color::white())
    ..corner_radius(12.0)
    ..a11y(label="Readme Card")
    ..children(card => {
      @ui.text(card, () => "Total: " + count.get().to_string())
      ..font_size(18.0)
      ..color(@ui.Color::rgb(15, 23, 42))
      ..a11y(label="Total Label")
      .mount()

      @ui.row(card)
      ..style(
        @layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..children(actions => {
        @ui.button(actions, () => "Increment")
        ..a11y(label="Increment")
        ..on_press(() => count.update(v => v + 1))
        .mount()

        @ui.button(actions, () => "Toggle Details")
        ..background(@ui.Color::rgb(71, 85, 105))
        ..a11y(label="Toggle Details")
        ..on_press(() => show_details.update(v => !v))
        .mount()
      })
      .mount()

      card.mount_dynamic(() => show_details.get(), branch => {
        @ui.text(branch, () => "Details: " + count.get().to_string())
        ..font_size(14.0)
        ..a11y(label="Details Text")
        .mount()
      })
    })
    .mount()
  })
  .mount()
}

///|
test "readme: composable ui card with zero ignore" {
  let app = @ui.UiApp::mount(
    composable_counter_card,
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  let label = host.find_by_a11y_label("Total Label").unwrap()
  assert_eq(label.shaped_text.unwrap().text(), "Total: 0")
  assert_true(host.find_by_a11y_label("Details Text") is None)

  // Idle frame performs zero layout solves and emits zero ops.
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_layout_solves, 0)

  // Press Increment and verify reactive text update.
  let inc_btn = host.find_by_a11y_label("Increment").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(inc_btn.view_id)))
  assert_true(host.tick(app))
  assert_eq(
    host.find_by_a11y_label("Total Label").unwrap().shaped_text.unwrap().text(),
    "Total: 1",
  )

  // Toggle dynamic details subtree on and back off.
  let toggle_btn = host.find_by_a11y_label("Toggle Details").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(toggle_btn.view_id)))
  assert_true(host.tick(app))
  assert_eq(
    host.find_by_a11y_label("Details Text").unwrap().shaped_text.unwrap().text(),
    "Details: 1",
  )
  assert_true(app.enqueue_event_bytes(host.encode_press(toggle_btn.view_id)))
  assert_true(host.tick(app))
  assert_true(host.find_by_a11y_label("Details Text") is None)

  // Strict teardown: all scopes, views, callbacks, and text pool handles drain to zero.
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(app.is_strictly_clean())
  assert_eq(app.active_view_count(), 0)
  assert_eq(app.active_callback_slot_count(), 0)
  assert_true(host.text_pool().is_clean())
}
```

## Run on a phone or simulator

For Phase 2 composable `ViewCtx` apps (`src/ui/` + `src/ui_native/`), follow the [Phase 2 UI v2 guide](docs/ui-v2/run.md) to build and package either an **external multi-package MoonBit repository** (recommended for real apps) or a single-file custom root without modifying C11, UIKit, JNI or Java host code.

### External multi-package business repository & standalone app packaging

Create an independent MoonBit module outside the `basis` repository with its own `moon.mod` and business sub-packages (for example `src/models/` and `src/pages/`):

```text
# <external-app>/moon.mod
name = "acme/field_notes"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/basis@0.1.0",
  "fluxionlab/delta@0.1.0",
  "fluxionlab/layout@0.1.0",
  "fluxionlab/locus@0.1.0",
}
```

Export your composable root entry (for example `pub fn field_notes_root(ctx : @ui.ViewCtx) -> Unit` in `acme/field_notes/pages`, referencing bundled static images via `"asset://icons/badge.png"` and using zero `ignore(...)`). Because MoonBit's C backend emits `#export_name` symbols only from the final `foreign_library` root package, register the entry via `@ui_native.register_app_root` either automatically through `scripts/build-ui-root.sh --external-mod` (which bridges all four read-only upstreams `delta`/`layout`/`locus`/`headless` and generates a read-only temporary `foreign_library` wrapper forwarding all `basis_ui_*` exports) or from a thin `foreign_library` entry package inside your own repository:

```moonbit nocheck
///|
fn init {
  @ui_native.register_app_root(@pages.field_notes_root)
}
```

Place static image files under an external assets directory (for example `<external-assets>/icons/badge.png` for `"asset://icons/badge.png"`), then build the single release native archive (`moonbit_init == 1`) and package standalone iOS / Android apps from the `basis` repository root without modifying `basis` or writing into the external repository:

```bash
# 1. Build read-only external multi-package module into a single release archive & verify ABI + C11
bash scripts/build-ui-root.sh \
  --external-mod /path/to/external-app \
  --entry-pkg acme/field_notes/pages \
  --entry-fn field_notes_root \
  --out _build/hosts/external_app

_build/hosts/external_app/basis_ui_roundtrip --verify-default-root

# 2. Package standalone iOS Simulator .app with external assets (no BasisUIHostTests attached) and smoke-test
bash scripts/build-ios-ui.sh \
  --custom-root _build/hosts/external_app/ui_native.c \
  --assets-dir /path/to/external-assets \
  --bundle-id lab.fluxion.external.fieldnotes \
  --app-name FieldNotes \
  --expect-asset asset://icons/badge.png \
  --smoke-test

# 3. Package Android dual-ABI APK (arm64-v8a + x86_64) with read-only Gradle asset merge and optional API 35 smoke test
bash scripts/build-android-ui.sh build \
  --custom-root _build/hosts/external_app/ui_native.c \
  --assets-dir /path/to/external-assets \
  --application-id lab.fluxion.external.fieldnotes \
  --expect-asset asset://icons/badge.png

# With an API 35 emulator/device connected:
bash scripts/build-android-ui.sh smoke \
  --custom-root _build/hosts/external_app/ui_native.c \
  --assets-dir /path/to/external-assets \
  --application-id lab.fluxion.external.fieldnotes \
  --expect-asset asset://icons/badge.png

# Run the built-in out-of-repo multi-package end-to-end verification script
bash scripts/test-external-app.sh
```

## Live Web preview & style iteration (no simulator required)

Iterate on layouts, typography, dark mode, safe areas, keyboard insets, `@locus` `CanvasView` drawings, and UX accessibility without starting an iOS Simulator or Android Emulator. The preview host (`platforms/web_ui/` + `scripts/preview-web-ui.sh`) compiles your app with `--target js` and runs a local POSIX C11 HTTP/SSE hot-reload server with **zero Python and zero `npm` runtime dependencies**.

```bash
# Preview the built-in showcase app with hot-reload and auto-open
bash scripts/preview-web-ui.sh --watch --open

# Preview a single-file custom ViewCtx root
bash scripts/preview-web-ui.sh \
  --custom docs/ui-v2/custom_root_template.mbt custom_orders_root \
  --watch --open

# Preview a read-only external multi-package MoonBit repository with static assets
bash scripts/preview-web-ui.sh \
  --external-mod /path/to/external-app \
  --entry-pkg acme/field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir /path/to/external-assets \
  --watch --open

# Run the full Node 22+ automated Web host verification suite (includes CanvasView LCDS 17/17 & read-only external app)
bash scripts/test-web-ui.sh
```

The browser preview bar includes:
- **HMR state replay**: Records UI interactions (`replay.js`, including `Press`, `TextInputSnapshot`/`TextInputSubmit`, `NavTransaction`, `EnvironmentChanged`, and `CanvasA11yAction`), replays them automatically across `--watch` rebuilds, and supports `Step` / `Reset` / `Export` / `Import` trace JSON.
- **Device environment simulation**: 5 presets (`iPhone SE`, `iPhone 14`, `iPhone 16 Pro`, `iPhone 16 Pro Max`, `Android`), Portrait/Landscape rotation, Fit-to-Window scaling, Light/Dark mode (`Alt+D`), Safe Area overlay and inset editors, simulated keyboard slider / `300pt` toggle, and Dynamic Font Scale (`0.85x–2.0x` with `1.0x`/`1.35x` presets).
- **Inspector & UX Audit**: Visual box model, spacing rulers, searchable view tree, dual color formats, touch-target (`< 44pt`) and WCAG contrast (`4.5:1` / `3.0:1`) audit overlays, `@locus` `CanvasView` virtual accessibility proxy focus boxes & action buttons (`Activate` / `Increment` / `Decrement` / `Delete`), and one-click `Backing Lost` (`CanvasBackingLost`) recovery testing.

**Platform boundary**: Web live preview is for rapid UI iteration and protocol verification. Before shipping, always validate final rendering and native behaviors on **iOS Simulator / device** (UIKit / CoreText / IME / safe area / gestures) and **Android Emulator / device** (Views / StaticLayout / ART GC / JNI / Predictive Back), as well as hardware-specific performance and identity services. See the [Phase 2 UI v2 guide](docs/ui-v2/run.md) for full options and differences.

For Phase 1 fixed-slot roots (`src/app/` + `src/button_native/`), keep the root and switch hosts via the [native entry](src/button_native/entry.mbt), or keep the host and change the function passed to `@app.mount`. The [counter guide](docs/native-button-app/run.md) shows how to build, check symbols and install a selected root. Follow the platform prerequisites in that guide before running the full suite with `bash scripts/ci.sh`.

| Root | Try it |
| --- | --- |
| ui-v2 (`src/ui/`) | [Replace a composable `ViewCtx` business root and run C11 / iOS / Android](docs/ui-v2/run.md) |
| counter, pairs | [Increment a label by one or two](docs/native-button-app/run.md) |
| editor | [Edit a keyed list with native text fields](docs/keyed-editor/run.md) |
| windowed | [Scroll 10,000 rows while retaining focus](docs/windowed-list/run.md) |
| article | [Edit an illustrated page](docs/adaptive-content/run.md) and [cancel or finish a back gesture](docs/interactive-navigation/run.md) |
| canvas | [Drag a chart marker and undo a whiteboard layer](docs/embedded-canvas/run.md) |

[One-time codes and Passkey sign-in](docs/credential-entry/run.md) are optional. The guide covers configuration, application-provided verification, cancellation and unavailable services. Device measurements and live identity services require separate verification. See the [project profile](docs/agent-project-profile.md), [architecture and validation plan](docs/mobile-architecture-overview.md) and [integration tests](src/upstream_contract_test.mbt).
