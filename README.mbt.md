# fluxionlab/basis

Basis is the FluxionLab L3 mobile project for iOS and Android. Its goal is to compile MoonBit applications to native code, update UIKit and Android Views incrementally, and embed a 2D canvas where custom drawing is needed.

The public package currently exposes `version()`. The [integration tests](src/upstream_contract_test.mbt) exercise ownership in `delta`, layout patches from `layout`, and rendering and input in `locus`. The [native button sample](docs/native-button-app/run.md) connects two replaceable MoonBit roots to UIKit, Android Views, and an in-memory replay. The [keyed editor](docs/keyed-editor/run.md) uses the same entry for a fully mounted list of native text fields. Its native hosts support optional [Passkey sign-in](docs/credential-entry/run.md) with an application-provided verifier. The [windowed editor](docs/windowed-list/run.md) scrolls 10,000 variable-height rows in a system scroll view and keeps the focused field mounted. The [article sample](docs/adaptive-content/run.md) combines editable rows with a styled title, an asynchronously decoded illustration, and a toolbar that follows system appearance and text size. The [embedded chart](docs/embedded-canvas/run.md) routes a draggable marker inside a native scroll view.

Run `bash scripts/ci.sh` with compatible checkouts of those three dependencies. The [project profile](docs/agent-project-profile.md) defines the package boundaries and test gates. The [mobile architecture guide](docs/mobile-architecture-overview.md) describes the integration order and device validation plan.

```mbt check
///|
test "readme: workspace baseline" {
  assert_eq(@basis.version(), "0.1.0")
}
```
