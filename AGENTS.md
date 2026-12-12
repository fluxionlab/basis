# AGENTS.md — `fluxionlab/basis`

Authoritative project goals, non-goals, architectural invariants, package boundaries, and test gates live in [`docs/agent-project-profile.md`](docs/agent-project-profile.md). For full-stack FluxionLab context, upstream `@delta` / `@layout` / `@locus` integration maps, and iOS/Android native host architecture guidance, read [`docs/mobile-architecture-overview.md`](docs/mobile-architecture-overview.md). Read both first before making design or code changes.

## MoonBit 1.0 Conventions

- `moon.mod` sets `source = "src"`:
  - `src/` is the root facade package (`fluxionlab/basis`).
  - `src/<subpkg>/` defines sub-packages (`fluxionlab/basis/<subpkg>`), each containing its own `moon.pkg`, source `.mbt` files, blackbox tests (`*_test.mbt`), whitebox tests (`*_wbtest.mbt`), and generated interface `pkg.generated.mbti`.
- Separate top-level items with `///|` block markers.
- Never hand-edit `*.mbti` files; run `bash scripts/update-mbti.sh` after code changes (never bare `moon info` without package paths, which would touch `.deps/*`) and verify `pkg.generated.mbti` diffs.
- Keep all isomorphic MoonBit packages under `src/` free of `extern "js"`; isolate any `extern "C"` native host bindings to dedicated native-only bridge packages so core packages pass across `native`, `js`, and `wasm-gc` with zero warnings via `bash scripts/ci.sh`.
- Upstream `fluxionlab/delta` (`.deps/delta`), `fluxionlab/layout` (`.deps/layout`), and `fluxionlab/locus` (`.deps/locus`) are **strictly read-only**; never modify files outside this repository.
