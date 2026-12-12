# fluxionlab/basis

Compile-to-native iOS & Android application framework in MoonBit 1.0 (**FluxionLab L3 Mobile**). Run-once components, zero Virtual DOM, surgical `UIKit` & `Android Views` mutations driven by `fluxionlab/delta` (`@delta`) and `fluxionlab/layout` (`@layout`), with embedded 2D scene-graph surfaces powered by `fluxionlab/locus` (`@locus`).

- **Project Profile & Invariants**: [`docs/agent-project-profile.md`](docs/agent-project-profile.md)
- **Full-Stack & Mobile Native Architecture Overview**: [`docs/mobile-architecture-overview.md`](docs/mobile-architecture-overview.md)

```mbt check
///|
test "readme: workspace baseline" {
  assert_eq(@basis.version(), "0.1.0")
}
```
