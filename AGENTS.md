# AGENTS.md — `fluxionlab/basis`

Authoritative project goals, non-goals, architectural invariants, package boundaries, and test gates live in [`docs/agent-project-profile.md`](docs/agent-project-profile.md). For full-stack FluxionLab context, verified upstream `@delta` / `@layout` / `@locus` integration maps, MoonBit 1.0 Native C-FFI ABI rules, and iOS/Android host architecture guidance, read [`docs/mobile-architecture-overview.md`](docs/mobile-architecture-overview.md). Read both first before making design or code changes.

## MoonBit 1.0 Conventions

- `moon.mod` sets `source = "src"`:
  - `src/` is the **isomorphic** root facade package (`fluxionlab/basis` — must never import native-only `src/ffi` / `src/*_native` packages so `src/` and `README.mbt.md` compile across `native`, `js`, and `wasm-gc`).
  - `src/<subpkg>/` defines sub-packages (`fluxionlab/basis/<subpkg>`), each containing its own `moon.pkg`, source `.mbt` files, blackbox tests (`*_test.mbt`), whitebox tests (`*_wbtest.mbt`), and generated interface `pkg.generated.mbti`.
  - Native-only C-FFI export packages (`supported_targets = "native"`, `pkgtype(kind: "foreign_library")`) must live under `src/ffi` or `src/*_native` and bind only against portable ISO C11 vtable stubs so `moon test --target native` and `moon build --target native` succeed on both macOS and Linux.
- Separate top-level items with `///|` block markers.
- Never hand-edit `*.mbti` files; run `bash scripts/update-mbti.sh` after code changes (never bare `moon info` without package paths, which would touch `.deps/*`) and verify `pkg.generated.mbti` diffs.
- Before finishing any step or milestone, run `bash scripts/ci.sh` (all gates must pass with zero warnings).
- Upstream `fluxionlab/delta` (`.deps/delta`), `fluxionlab/layout` (`.deps/layout`), and `fluxionlab/locus` (`.deps/locus`) are **strictly read-only**; never modify files outside this repository.
