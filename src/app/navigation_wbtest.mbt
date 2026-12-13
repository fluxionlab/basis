///|
test "N1 preview owns a page until the host confirms" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let host = Memory::new(app, (_, _) => (64, 24, 16))
  assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0) && host.tick())
  let scopes = app.stat(11)
  assert_true(
    host.edit(Down) && host.tick() && host.edit(Release) && host.tick(),
  )
  assert_eq(app.stat(11), scopes + 1)
  assert_true(host.close())
}

///|
/// Command zero installs the safe viewport. -1 is idle, -2 tears down.
/// Other rows are (wire event, transaction, percent progress).
let n1 : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (4, 0, 0),
  (5, 0, 0),
  (4, 0, 0),
  (6, 0, 0),
  (16, 1, 0),
  (17, 1, 50),
  (18, 1, 0),
  (-1, 0, 0),
  (16, 2, 0),
  (17, 2, 50),
  (19, 2, 0),
  (-1, 0, 0),
  (-2, 0, 0),
]

///|
// -3 is a single accessibility activation (start + commit in one batch).
// Scroll uses the third column as a logical offset, not a percentage.
let n2 : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (3, 0, 48),
  (12, 0, 0),
  (20, 0, 0),
  (16, 1, 0),
  (17, 1, 50),
  (18, 1, 0),
  (16, 2, 0),
  (17, 2, 75),
  (19, 2, 0),
  (20, 0, 0),
  (16, 3, 0),
  (17, 3, 50),
  (18, 3, 0),
  (-3, 4, 0),
  (-3, 5, 0),
  (-1, 0, 0),
  (-2, 0, 0),
]

///|
/// N3. Snapshot (key, edit) focuses first, then replaces the text.
/// Move takes (key, destination). Negative steps inject captured callbacks:
/// -4 repeats the sequence at new progress, -5 targets the hidden detail,
/// -6 uses a different generation, -7 is out of bounds. -8 refuses the
/// drawer commit and duplicates it from inside submit. -9 and -11 replay
/// an old target after publication. -10 and -12 batch two callbacks.
let n3 : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (1, 3, 0),
  (1, 3, 1),
  (2, 3, 3),
  (3, 0, 48),
  (12, 0, 0),
  (20, 0, 0),
  (17, 1, 25),
  (19, 1, 0),
  (16, 1, 0),
  (17, 1, 50),
  (-4, 1, 25),
  (-5, 1, 0),
  (-6, 1, 0),
  (-7, 1, 101),
  (-7, 1, -1),
  (18, 1, 0),
  (19, 1, 0),
  (16, 2, 0),
  (18, 1, 0),
  (19, 1, 0),
  (17, 2, 75),
  (-8, 2, 0),
  (-1, 0, 0),
  (-9, 2, 0),
  (-12, 3, 0),
  (-10, 4, 50),
  (19, 4, 0),
  (-11, 4, 75),
  (-2, 0, 0),
]

///|
/// N4. Each cold launch shares the N3 prefix through opening detail.
/// -13 / -14 change the viewport, -15 replaces the host and -16 replays
/// a terminal callback captured by the old host. Background first cancels
/// the active gesture synchronously, as do the native lifecycle handlers.
let n4 : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (1, 3, 0),
  (1, 3, 1),
  (2, 3, 3),
  (3, 0, 48),
  (12, 0, 0),
  (16, 1, 0),
  (17, 1, 50),
  (-13, 0, 0),
  (-14, 0, 0),
  (18, 1, 0),
  (16, 2, 0),
  (17, 2, 50),
  (-15, 0, 0),
  (-16, 2, 0),
  (16, 1, 0),
  (-16, 1, 0),
  (19, 1, 0),
  (-2, 0, 0),
]

///|
let n4_half : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (1, 3, 0),
  (1, 3, 1),
  (2, 3, 3),
  (3, 0, 48),
  (12, 0, 0),
  (20, 0, 0),
  (16, 1, 0),
  (17, 1, 50),
  (-2, 0, 0),
]

///|
let n4_refused : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (1, 3, 0),
  (1, 3, 1),
  (2, 3, 3),
  (3, 0, 48),
  (12, 0, 0),
  (20, 0, 0),
  (16, 1, 0),
  (17, 1, 50),
  (-8, 1, 0),
  (-2, 0, 0),
]

///|
let n4_replace : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (1, 3, 0),
  (1, 3, 1),
  (2, 3, 3),
  (3, 0, 48),
  (12, 0, 0),
  (20, 0, 0),
  (16, 1, 0),
  (17, 1, 50),
  (-8, 1, 0),
  (-15, 0, 0),
  (-16, 1, 0),
  (16, 1, 0),
  (-16, 1, 0),
  (19, 1, 0),
  (-3, 2, 0),
  (-2, 0, 0),
]

///|
let n4_repeat : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (1, 3, 0),
  (1, 3, 1),
  (2, 3, 3),
  (3, 0, 48),
  (12, 0, 0),
  (16, 1, 0),
  (17, 1, 50),
  (7, 1, 0),
  (8, 0, 0),
  (19, 1, 0),
  (20, 0, 0),
  (-3, 2, 0),
  (-3, 3, 0),
  (12, 0, 0),
  (20, 0, 0),
  (-3, 4, 0),
  (-3, 5, 0),
  (-2, 0, 0),
]

///|
test "N4 shared interruption replacement and teardown replay" {
  for trace in [n4, n4_half, n4_refused, n4_replace, n4_repeat] {
    replay_article("N4", trace)
  }
}

///|
/// The outer window can change without changing the layout constraint.
/// Compare gestures with the full-screen surface and the actual sheet,
/// including the case where only the keyboard, not safe padding, occludes it.
test "N4 outer navigation extents survive unchanged list geometry" {
  let app = mount(article, 17, 390, 300, 2).unwrap()
  let h = Memory::new(app, (_, _) => (64, 24, 16))
  assert_true(app.editor_viewport(390, 300, 2, 0, 10, 0, 20, 0) && h.tick())
  assert_true(h.edit(Activate) && h.tick())
  assert_true(h.edit(BackStart(1, 1)) && h.edit(BackProgress(1, 1, 0.5)) && h.tick())
  let base = h.base
  assert_true(app.editor_viewport(430, 300, 2, 0, 10, 40, 20, 0) && h.tick())
  assert_eq(h.base, base)
  assert_eq(h.preview_translation(), 215.0)
  assert_true(h.edit(BackCancel(1, 1)) && h.tick())
  assert_true(h.edit(OpenDrawer(1)) && h.tick())
  assert_true(h.edit(BackStart(2, 2)) && h.edit(BackProgress(2, 2, 0.5)) && h.tick())
  let drawer_base = h.base
  assert_eq(h.drawer(), Some((2, 145.0)))
  assert_true(app.editor_viewport(430, 320, 2, 0, 10, 40, 20, 40) && h.tick())
  assert_eq(h.base, drawer_base)
  assert_eq(h.drawer(), Some((2, 135.0)))
  assert_true(h.close() && h.is_drained())
}

///|
test "N3 shared edit and rejection replay" {
  replay_article("N3", n3)
}

///|
test "N1 shared article replay" {
  replay_article("N1", n1)
}

///|
test "N2 shared drawer replay" {
  replay_article("N2", n2)
}

///|
fn replay_article(
  group : String,
  journey : Array[(Int32, Int32, Int32)],
) -> Unit raise {
  for capability in [0, 1] {
    let app = mount(article, 17, 390, 844, 2).unwrap()
    let mut host = Memory::new(
      app,
      (_, _) => (64, 24, 16),
      haptics=capability == 1,
    )
    let mut first : MemoryEditor? = None
    let mut page_view : MemoryDetail? = None
    let mut third : MemoryEditor? = None
    let mut anchor : MemoryEditor? = None
    let editing = group == "N3" || group == "N4"
    let mut old : Memory? = None
    let mut moved = false
    for step, (op, id, percent) in journey {
      let page = host.detail.map(d => d.frame.top()).unwrap_or(0)
      match op {
        -2 => {
          let mounts = app.stat(48)
          let closes = app.stat(50)
          assert_true(host.close() && host.is_drained())
          assert_eq(app.stat(49), mounts)
          assert_eq(app.stat(50), closes)
          assert_true(
            app.rt.diagnostics().is_clean() && app.tree.diagnostics().is_clean(),
          )
          println(
            "\{group} exit cap=\{capability} clean=1 retired=\{host.retired} feedback=\{host.feedback}",
          )
          continue
        }
        -13 => assert_true(app.editor_viewport(844, 390, 2, 47, 0, 47, 21, 0))
        -14 => assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
        -15 => {
          old = Some(host)
          host = host.reconnect(18, 390, 844, 2).unwrap()
          assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
          assert_true(old.unwrap().is_drained() && old.unwrap().feedback == 0)
          println("N4 detach cap=\{capability} step=\{step} clean=1 retired=\{old.unwrap().retired} feedback=\{old.unwrap().feedback}")
          first = None
          third = None
          anchor = None
          page_view = None
        }
        -16 => {
          let event : EditorEvent = BackCommit(page, id)
          assert_false(old.unwrap().edit(event))
          assert_false(
            app.enqueue(event.encode(old.unwrap().generation, app.sequence + 1)),
          )
        }
        7 =>
          assert_true(host.edit(BackCancel(page, id)) && host.edit(Background))
        8 => assert_true(host.edit(Foreground))
        -12 =>
          assert_true(
            host.edit(BackStart(page, id)) && host.edit(BackCancel(page, id)),
          )
        -11 =>
          assert_false(
            host.edit(BackProgress(1, id, percent.to_double() / 100)),
          )
        -10 =>
          assert_true(
            host.edit(BackStart(page, id)) &&
            host.edit(BackProgress(page, id, percent.to_double() / 100)),
          )
        -9 => assert_false(host.edit(BackCommit(2, id)))
        -8 => assert_true(host.edit(BackCommit(page, id)))
        -7 =>
          assert_false(
            host.edit(BackProgress(page, id, percent.to_double() / 100)),
          )
        -6 => {
          let event : EditorEvent = BackCommit(page, id)
          assert_false(
            app.enqueue(event.encode(host.generation + 1, app.sequence + 1)),
          )
        }
        -5 => assert_false(host.edit(BackCommit(1, id)))
        -4 => {
          let event : EditorEvent = BackProgress(
            page,
            id,
            percent.to_double() / 100,
          )
          assert_false(app.enqueue(event.encode(host.generation, app.sequence)))
        }
        -3 =>
          assert_true(
            host.edit(BackStart(page, id)) && host.edit(BackCommit(page, id)),
          )
        -1 => ()
        0 => assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
        _ => {
          let event : EditorEvent = match op {
            1 => {
              let control = third.unwrap()
              assert_eq(control.key, id)
              let value = control.edit
              Snapshot(
                control.tag,
                if percent == 0 {
                  { ..value, version: value.version + 1, focused: true, }
                } else {
                  {
                    ..value,
                    version: value.version + 1,
                    text: "中🙂文",
                    start: 1,
                    end: 3,
                  }
                },
              )
            }
            2 => {
              let control = third.unwrap()
              assert_eq(control.key, id)
              moved = true
              Move(control.tag, percent)
            }
            3 => Scroll(percent.to_double())
            12 => Activate
            20 => OpenDrawer(page)
            4 => Down
            5 => Cancel
            6 => Release
            16 => BackStart(page, id)
            17 => BackProgress(page, id, percent.to_double() / 100)
            18 => BackCancel(page, id)
            19 => BackCommit(page, id)
            _ => abort("unknown navigation input")
          }
          let bytes = event.encode(host.generation, app.sequence + 1)
          assert_eq(word(bytes, 24), op)
          assert_true(host.edit(event))
        }
      }
      let calls = Ref(0)
      let mask = Ref(0)
      let accepted = app.flush(host, bytes => {
        calls.val += 1
        let mut pos = 32
        for _ in 0..<word(bytes, 24) {
          mask.val = mask.val | (1 << word(bytes, pos))
          pos += word(bytes, pos + 4)
        }
        host.apply(bytes, accept=() => {
          if op == -8 {
            guard host.edit(BackCommit(page, id)) && !host.tick() else {
              abort("submit callback")
            }
            false
          } else {
            true
          }
        })
      })
      assert_eq(accepted, op != -8)
      assert_true(host.base == app.base && calls.val <= 1)
      let field = host.editor_at(0).unwrap()
      if first is Some(control) {
        assert_true(physical_equal(control, field))
      } else {
        first = Some(field)
      }
      assert_true(
        field.key == 1 && field.edit.text == "行1·5" && field.rect().y() == 0,
      )
      let (target, tx, progress, text) = host
        .preview()
        .unwrap_or((0, 0, 0.0, ""))
      if host.detail is Some(detail) {
        if page_view is Some(view) {
          assert_true(physical_equal(view, detail))
        } else {
          page_view = Some(detail)
        }
        assert_eq(text, if editing { "中🙂文" } else { "行1·5" })
        assert_false(host.edit(Activate))
        if detail.frame.drawer > 0 {
          assert_false(host.edit(OpenDrawer(target)))
          assert_false(host.edit(OpenDrawer(detail.frame.drawer)))
          assert_false(host.edit(BackStart(target, 99)))
        }
      }
      if host.detail is None {
        page_view = None
      }
      let x = host.preview_translation()
      if op == -13 {
        assert_eq(x, 422.0)
      }
      let modal = if group != "N1" {
        let (drawer, y) = host.drawer().unwrap_or((0, 0.0))
        " drawer=\{drawer},\{y.to_int()}"
      } else {
        ""
      }
      let extra = if editing {
        let index = if moved { 3 } else { 2 }
        let current = host.editor_at(index).unwrap()
        let second = host.editor_at(1).unwrap()
        if third is Some(view) && anchor is Some(held) {
          assert_true(
            physical_equal(current, view) && physical_equal(second, held),
          )
        } else {
          third = Some(current)
          anchor = Some(second)
        }
        assert_eq(current.key, 3)
        assert_eq(second.key, 2)
        assert_eq(host.editor_at(if moved { 2 } else { 3 }).unwrap().key, 4)
        let state = app.editor_snapshot(3).unwrap()
        assert_true(
          state.0 == host.generation &&
          state.1 == current.tag &&
          state.2 == current.edit,
        )
        let edit = Array::makei(17, i => {
          app.stat(1000 + index * 512 + i).to_string()
        }).join(",")
        let offset = host.offset.unwrap()
        let visible = if field.rect().y() + field.rect().height() > offset {
          field
        } else {
          second
        }
        assert_true(visible.rect().y() + visible.rect().height() > offset)
        let delta = offset - visible.rect().y()
        " anchor=\{visible.key},\{delta.to_int()} edit=\{current.rect().y().to_int()},\{edit}"
      } else {
        ""
      }
      let stats = Array::makei(if group != "N1" { 59 } else { 57 }, i => {
        app.stat(i).to_string()
      }).join(",")
      let row = Array::makei(13, i => app.stat(1000 + i).to_string()).join(",")
      println(
        "\{group} frame cap=\{capability} step=\{step} op=\{op} calls=\{calls.val} mask=\{mask.val} flags=\{host.toolbar.unwrap().flags} page=\{target},\{tx},\{(progress*100).to_int()},\{x.to_int()},\{text.length()}\{modal} feedback=\{host.feedback} offset=\{host.offset.unwrap().to_int()}\{extra} row=\{row} work=\{stats} native=\{host.measured},\{host.editor_layouts},\{host.editor_writes},0",
      )
    }
  }
}

///|
test "N1 invalid callbacks and malformed navigation do not publish" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let host = Memory::new(app, (_, _) => (64, 24, 16), haptics=true)
  assert_true(host.tick() && host.edit(Activate) && host.tick())
  for
    op in [
      OpenDrawer(0),
      OpenDrawer(2),
      BackStart(1, 0),
      BackProgress(1, 0, 0.5),
      BackCancel(1, 0),
      BackCommit(1, 0),
      BackStart(2, 1),
      BackProgress(2, 1, 0.5),
      BackCancel(2, 1),
      BackCommit(2, 1),
      BackProgress(1, 1, -0.01),
      BackProgress(1, 1, 1.01),
      BackProgress(1, 1, 0x7ff8000000000000UL.reinterpret_as_double()),
    ] {
    assert_false(host.edit(op))
  }
  assert_eq(app.sequence, 1)
  let frame : NavigationFrame = {
    page: 1,
    drawer: 0,
    transaction: 1,
    progress: 0.5,
  }
  for
    cmd in [
      Navigation({ ..frame, drawer: 1, }, None),
      Navigation({ ..frame, drawer: -1, }, None),
      Navigation({ ..frame, drawer: 2, }, None),
      Navigation({ ..frame, page: 2, }, None),
      Navigation({ ..frame, transaction: 0, }, None),
      Navigation({ ..frame, progress: 1.1, }, None),
      Navigation(frame, Some("replacement")),
    ] {
    assert_false(host.apply(editor_frame(17, app.base, [cmd])))
  }
  assert_true(
    host.edit(BackStart(1, 1)) && host.tick() && host.edit(BackCommit(1, 1)),
  )
  let owner = app.editors.unwrap().navigation.detail.unwrap().owner
  assert_false(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
  assert_true(owner.is_alive() && host.feedback == 0 && host.detail is Some(_))
  assert_true(host.tick() && !owner.is_alive() && host.feedback == 1)
  assert_false(host.edit(BackCommit(1, 1)))
  assert_true(
    host.tick() && host.feedback == 1 && host.close() && host.is_drained(),
  )
}

///|
/// (last input, old publication, intermediate publication). Back gestures
/// always start with transaction 1. -1 refuses a batch, 1 accepts it, 0
/// leaves the input pending or omits the intermediate host altogether.
/// 2 replaces the intermediate host without a tick. 20 mixes in an edit.
let n1_handover : Array[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (16, 0, 0),
  (17, 0, 0),
  (19, 0, 0),
  (16, 1, 0),
  (17, 1, 0),
  (19, -1, 0),
  (0, 0, 2),
  (0, 0, 1),
  (0, 0, -1),
  (18, 0, 0),
  (12, -1, 2),
  (19, 1, -1),
  (12, 0, 0),
  (20, 0, -1),
]

///|
fn handover_tick(host : Memory, publication : Int32) -> Unit raise {
  match publication {
    0 | 2 => ()
    1 => assert_true(host.tick())
    -1 => {
      let calls = Ref(0)
      assert_false(
        host.app.flush(host, bytes => {
          host.apply(bytes, accept=() => {
            calls.val += 1
            false
          })
        }),
      )
      assert_eq(calls.val, 1)
    }
    _ => fail("unknown publication")
  }
}

///|
test "N1 host replacement retains only the accepted page and pending edits" {
  for i, (op, old, middle) in n1_handover {
    let app = mount(article, 17, 390, 844, 2).unwrap()
    let a = Memory::new(app, (_, _) => (64, 24, 16), haptics=true)
    assert_true(a.tick() && a.edit(Activate))
    if op != 12 {
      assert_true(a.tick())
    }
    let owner = app.editors.unwrap().navigation.detail.map(d => d.owner)
    if op >= 16 {
      assert_true(a.edit(BackStart(1, 1)))
      if op == 20 {
        assert_true(
          a.edit(
            Snapshot(a.editor_at(0).unwrap().tag, {
              version: 1,
              text: "好",
              start: 1,
              end: 1,
              marked_start: -1,
              marked_end: -1,
              focused: true,
            }),
          ),
        )
      }
      match op {
        16 => ()
        17 | 20 => assert_true(a.edit(BackProgress(1, 1, 0.5)))
        18 => assert_true(a.edit(BackCancel(1, 1)))
        19 => assert_true(a.edit(BackCommit(1, 1)))
        _ => fail("unknown operation")
      }
    }
    handover_tick(a, old)
    let b = a.reconnect(18, 390, 844, 2).unwrap()
    assert_true(a.is_drained() && !b.edit(BackStart(1, 1)))
    let h = if middle == 0 {
      b
    } else {
      handover_tick(b, middle)
      let c = b.reconnect(19, 390, 844, 2).unwrap()
      assert_true(b.is_drained() && !c.edit(BackStart(1, 1)))
      c
    }
    assert_true(h.tick() && h.tick() && h.base == 1 && app.base == h.base)
    let page = h.preview().map(p => p.0).unwrap_or(0)
    let edit = h.editor_at(0).unwrap().edit
    if op == 20 {
      assert_true(
        edit.text == "好" &&
        edit.version == 1 &&
        edit.start == 1 &&
        edit.end == 1 &&
        edit.focused,
      )
    } else {
      assert_eq(edit.text, "行1·5")
    }
    if page != 0 {
      assert_true(
        h.preview() == Some((1, 0, 0.0, "行1·5")) && owner.unwrap().is_alive(),
      )
      assert_true(
        owner.unwrap().id() ==
        app.editors.unwrap().navigation.detail.unwrap().owner.id(),
      )
      assert_true(h.edit(BackStart(page, 1)) && h.tick())
    } else {
      assert_false(h.edit(BackStart(1, 1)))
    }
    let tx = app.stat(54)
    let mounts = app.stat(48)
    let disposals = app.stat(49)
    let closes = app.stat(50)
    assert_true(h.close() && h.is_drained() && app.stat(49) == mounts)
    let feedback = a.feedback +
      b.feedback +
      (if middle == 0 { 0 } else { h.feedback })
    println(
      "N1 handover case=\{i} input=\{op},\{old},\{middle} page=\{page} tx=\{tx} edit=\{edit.version} mounts=\{mounts} closes=\{closes} disposals=\{disposals} feedback=\{feedback} clean=1",
    )
  }
}
