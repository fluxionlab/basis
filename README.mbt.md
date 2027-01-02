<h1 align="center">basis</h1>

<p align="center"><strong>One app. Real native views on iOS and Android.</strong></p>

<p align="center">
  Write your mobile app once in MoonBit. basis compiles it to machine code<br>
  and drives UIKit on iPhone and Android Views on Android.
</p>

<p align="center">
  <a href="#see-it-work">See it work</a> ·
  <a href="#what-you-get">What you get</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="docs/guide.md">Guide</a>
</p>

---

Sharing one codebase between iOS and Android usually costs you something: a JavaScript engine in the middle, or widgets that only look like the system's.

basis has neither. A text field is the system's own text field, so autocorrect, input methods and selection behave the way people expect. Scrolling is the system's own scrolling. Your logic is compiled ahead of time and talks to those views directly.

## See it work

A card with a counter and a section that opens and closes:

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
```

The same function runs on an iPhone, on an Android phone, and in memory for tests.

<details>
<summary><strong>Show the test, which taps the buttons without a phone</strong></summary>

```mbt check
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

</details>

## What you get

- **The building blocks of an app.** Text, images, buttons, text fields, scrolling, long lists, navigation, bottom sheets, dialogs and a canvas for custom drawing.
- **Updates that stay small.** When a value changes, only the view that shows it changes. There is no virtual tree to rebuild and compare.
- **Long lists that keep their place.** Only the rows near the screen exist. The text field you are typing in keeps its focus when it scrolls away.
- **Native manners.** Dark mode, larger text sizes, safe areas, haptics, back gestures and accessibility labels are part of the API.
- **Hot reload on the iOS Simulator.** Save a file and the running app picks up the change, with its navigation, typed text and scroll position restored.
- **Tests without devices.** The same app runs in memory, so you can press buttons and check text in ordinary unit tests.

## Get started

You need the MoonBit toolchain ([the version our CI uses](.github/workflows/ci.yml)), Node.js 22+, Python 3.10+ and Clang, plus Xcode for iOS or the Android SDK and NDK for Android. basis and its four libraries are not on mooncakes.io yet, so check them out side by side:

```bash
for repo in basis delta layout locus headless; do
  git clone https://github.com/fluxionlab/$repo
done
```

```bash
cd basis && bash scripts/ensure-deps.sh && moon test --target native ./src
```

On a Mac, open the demo in the iOS Simulator with hot reload:

```bash
bash scripts/preview-ios-ui.sh --watch
```

Ready for your own app? Keep it in its own repository. The [guide](docs/guide.md#run-on-a-phone-or-simulator) shows how to turn it into an iOS app and an Android APK without touching any Swift, Objective-C or Java.

## Samples

| Sample | Try it |
| --- | --- |
| Composable interface | [Build your own screen and run it on iOS and Android](docs/ui-v2/run.md) |
| Long list | [Scroll 10,000 rows without losing focus](docs/windowed-list/run.md) |
| Form editor | [Edit a list with native text fields](docs/keyed-editor/run.md) |
| Article | [An illustrated page](docs/adaptive-content/run.md) with a [back gesture you can cancel](docs/interactive-navigation/run.md) |
| Canvas | [Drag a chart marker, undo on a whiteboard](docs/embedded-canvas/run.md) |
| Sign-in | [One-time codes and passkeys](docs/credential-entry/run.md) |

## Status

Version 0.1.0, in active development. Good for prototypes and for following along; the API can still change before 1.0. Hot reload works on the iOS Simulator only for now. [Tell us what your app needs](https://github.com/fluxionlab/basis/issues).

More detail: [guide](docs/guide.md) · [architecture](docs/mobile-architecture-overview.md) · [project goals](docs/agent-project-profile.md)

<details>
<summary><strong>More runnable examples</strong></summary>

<a id="more-runnable-examples"></a>

These use the earlier, fixed-layout API in `src/app/`. They run as tests together with the example above.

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

</details>

## Part of FluxionLab

One language, [MoonBit](https://www.moonbitlang.com), from the database to the screen. Each project works on its own.

| Project | What it gives you |
| --- | --- |
| [delta](https://github.com/fluxionlab/delta) | State that updates itself, for values and collections |
| [facet](https://github.com/fluxionlab/facet) | Web apps, without a virtual DOM |
| **basis** (you are here) | iOS and Android apps with real native views |
| [prism](https://github.com/fluxionlab/prism) | macOS and Windows desktop apps |
| [axiom](https://github.com/fluxionlab/axiom) | Backends: declare the business rules, keep the data right |
| [layout](https://github.com/fluxionlab/layout) | Flexbox and Grid anywhere, no browser needed |
| [locus](https://github.com/fluxionlab/locus) | 2D scenes that redraw only what changed |
| [headless](https://github.com/fluxionlab/headless) | The hard logic behind lists, trees, text and popovers |
| [facet-benchmark](https://github.com/fluxionlab/facet-benchmark) | facet measured against Solid, Vue and Svelte |

## License

Apache-2.0
