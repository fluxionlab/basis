# fluxionlab/basis

Basis compiles MoonBit business logic to native code. The same application drives an in-memory host, UIKit and Android Views. Start with the counter. None of the samples requires an account, an SMS or a verification service.

## Run the example

Use a Git checkout with symlinks, the [CI toolchain and dependency revisions](.github/workflows/ci.yml), MoonBit in `$HOME/.moon`, Node 22 or later, Python 3.10+ and Clang. Put matching checkouts of delta, layout and locus next to basis, or export `DELTA_DIR`, `LAYOUT_DIR` and `LOCUS_DIR` with their absolute paths. The workspace uses those sources directly. Run the following from the repository root.

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
for target in native js wasm-gc; do
  moon test --target "$target" ./src -v || exit 1
done
```

Each run should report both README tests as `ok`. Run the package so Moon discovers the linked README. The [root package](src/pkg.generated.mbti) provides the version. Import [fluxionlab/basis/app](src/app/pkg.generated.mbti) to build and mount an application, and fluxionlab/delta to create reactive state.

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

## Run on a phone or simulator

Keep the root and switch hosts via the [native entry](src/button_native/entry.mbt), or keep the host and change the function passed to `@app.mount`. The [counter guide](docs/native-button-app/run.md) shows how to build, check symbols and install a selected root. Follow the platform prerequisites in that guide before running the full suite with `bash scripts/ci.sh`.

| Root | Try it |
| --- | --- |
| counter, pairs | [Increment a label by one or two](docs/native-button-app/run.md) |
| editor | [Edit a keyed list with native text fields](docs/keyed-editor/run.md) |
| windowed | [Scroll 10,000 rows while retaining focus](docs/windowed-list/run.md) |
| article | [Edit an illustrated page](docs/adaptive-content/run.md) and [cancel or finish a back gesture](docs/interactive-navigation/run.md) |
| canvas | [Drag a chart marker and undo a whiteboard layer](docs/embedded-canvas/run.md) |

[One-time codes and Passkey sign-in](docs/credential-entry/run.md) are optional. The guide covers configuration, application-provided verification, cancellation and unavailable services. Device measurements and live identity services require separate verification. See the [project profile](docs/agent-project-profile.md), [architecture and validation plan](docs/mobile-architecture-overview.md) and [integration tests](src/upstream_contract_test.mbt).
