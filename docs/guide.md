# basis guide

The detailed reference behind the [README](../README.mbt.md): toolchain setup, both API generations, packaging and hot reload.

Basis compiles MoonBit business logic to native code. The same application drives an in-memory host, UIKit and Android Views. Start with the counter. None of the samples requires an account, an SMS or a verification service.

## Run the example

Use a Git checkout with symlinks, the [CI toolchain and dependency revisions](../.github/workflows/ci.yml), MoonBit in `$HOME/.moon`, Node 22 or later, Python 3.10+ and Clang. Put matching checkouts of `delta`, `layout`, `locus`, and `headless` next to basis, or export `DELTA_DIR`, `LAYOUT_DIR`, `LOCUS_DIR`, and `HEADLESS_DIR` with their absolute paths (linked read-only under `.deps/{delta,layout,locus,headless}`). The workspace uses those sources directly (pinned Wave 1 upstream SHAs: `delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`, `layout` `4639a577273d97fd9635fa73a875f631819d268f`, `locus` `51ecabf64e1aa16a222e028e22092f531191ebab`, `headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`). Run the following from the repository root.

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
for target in native js wasm-gc; do
  moon test --target "$target" ./src -v || exit 1
done
```

Each run should report all three README tests as `ok` (the baseline check, the Phase 1 `@app` roots, and the Phase 2 composable `@ui` card). Run the package so Moon discovers the linked README. The [root package](../src/pkg.generated.mbti) provides the version. Import [fluxionlab/basis/app](../src/app/pkg.generated.mbti) for Phase 1 fixed-slot roots, [fluxionlab/basis/ui](../src/ui/pkg.generated.mbti) for Phase 2 arbitrary-depth `ViewCtx` components, and `fluxionlab/delta` / `fluxionlab/layout` for reactive state and box styles.

The README tests `readme: workspace baseline` and `readme: press and close three business roots` show this API in [runnable form](../README.mbt.md#more-runnable-examples).

The root runs once inside its owner scope. Mount takes a host generation, logical width and height, and display scale. The memory host supplies deterministic width, height and baseline measurements. Its first tick publishes the label in slot 2. The next tick delivers the press and updates that same view. Closing releases the application and its presentation resources.

## Phase 2 composable UI (`src/ui/`)

For arbitrary-depth nested mobile layouts, import [fluxionlab/basis/ui](../src/ui/pkg.generated.mbti). Each component function receives a `@ui.ViewCtx`, cascades builder properties with `..`, and terminates with `.mount() -> Unit` (zero `ignore(...)` warnings under `--deny-warn`) or `.handle() -> @ui.ViewHandle` when a handle is needed. Each component runs once in its own `@delta.OwnerScope`, with view-scoped callback slots backed by `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell` that clear automatically in `on_cleanup` to prevent Perceus RC reference cycles. Internally, `src/ui/` delegates virtual list height/max-width trees and reorder validation to `@headless` (`FenwickSizes`, `SpanMaxTree`, `validate_reorder_info`) without leaking `@headless` into the public `.mbti` facade and converts 31-bit text pool handles through `@layout.ShapedTextId::{from_pool_index, to_pool_index}`, while `src/ui_wire/` delegates embedded `@locus` v1 frame validation to zero-allocation `@locus.validate_frame_view`.

The [counter card in the README](../README.mbt.md#see-it-work) is a complete, tested example.

## Run on a phone or simulator

For Phase 2 composable `ViewCtx` apps (`src/ui/` + `src/ui_native/`), follow the [Phase 2 UI v2 guide](ui-v2/run.md) to build and package either an **external multi-package MoonBit repository** (recommended for real apps) or a single-file custom root without modifying C11, UIKit, JNI or Java host code.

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

### iOS Simulator in-process hot reload, state replay & native Dev HUD (macOS)

For fast UI iteration directly on real UIKit and CoreText without `python3` or `npm` runtime dependencies, use `scripts/preview-ios-ui.sh` (backed by the native MoonBit helper `tools/basis_tool`). After one cold install, `--watch` incrementally compiles and signs `app_v<N>.dylib` (`dlopen` with `RTLD_NOW | RTLD_LOCAL`) and stages updated `assets/` inside the running simulator process (constant `PID`, zero `xcodebuild` or `simctl install` during hot reload). Production builds and `iphoneos` remain statically linked with `#if TARGET_OS_SIMULATOR` isolation and `_moonbit_init == 1`:

```bash
# Default built-in root, single-file custom root, or read-only external multi-package module
bash scripts/preview-ios-ui.sh --watch
bash scripts/preview-ios-ui.sh --custom docs/ui-v2/custom_root_template.mbt custom_orders_root --watch
bash scripts/preview-ios-ui.sh \
  --external-mod /path/to/external-app \
  --entry-pkg acme/field_notes/pages \
  --entry-fn field_notes_root \
  --assets-dir /path/to/external-assets \
  --watch

# End-to-end automated verifier (also wired into scripts/test-native-hosts.sh and scripts/ci.sh on macOS)
bash scripts/test-ios-preview.sh
```

Development mode (`BASIS_DEV_MODE=1`) also enables `BasisUIDevReplay` (bounded uplink event recording and fault-tolerant cross-generation state replay across `NavigationStack`, `BottomSheet`, `TextField`, and `ScrollView`, with one-tap reset) and the container-isolated native UIKit `BasisUIDevHUD` (wireframe/frame/CoreText inspector, `modalA11yIsolate`-aware `< 44×44pt` touch-target audit, and persistent Dark Mode / `fontScale` overrides). Pass `--no-open` in headless runs. See the [Phase 2 UI v2 guide](ui-v2/run.md) for details.

For Phase 1 fixed-slot roots (`src/app/` + `src/button_native/`), keep the root and switch hosts via the [native entry](../src/button_native/entry.mbt), or keep the host and change the function passed to `@app.mount`. The [counter guide](native-button-app/run.md) shows how to build, check symbols and install a selected root. Follow the platform prerequisites in that guide before running the full suite with `bash scripts/ci.sh`.

| Root | Try it |
| --- | --- |
| ui-v2 (`src/ui/`) | [Replace a composable `ViewCtx` business root and run C11 / iOS / Android](ui-v2/run.md) |
| counter, pairs | [Increment a label by one or two](native-button-app/run.md) |
| editor | [Edit a keyed list with native text fields](keyed-editor/run.md) |
| windowed | [Scroll 10,000 rows while retaining focus](windowed-list/run.md) |
| article | [Edit an illustrated page](adaptive-content/run.md) and [cancel or finish a back gesture](interactive-navigation/run.md) |
| canvas | [Drag a chart marker and undo a whiteboard layer](embedded-canvas/run.md) |

[One-time codes and Passkey sign-in](credential-entry/run.md) are optional. The guide covers configuration, application-provided verification, cancellation and unavailable services. Device measurements and live identity services require separate verification. See the [project profile](agent-project-profile.md), [architecture and validation plan](mobile-architecture-overview.md) and [integration tests](../src/upstream_contract_test.mbt).
