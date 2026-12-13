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
test "N1 shared article replay" {
  for capability in [0, 1] {
    let app = mount(article, 17, 390, 844, 2).unwrap()
    let host = Memory::new(app, (_, _) => (64, 24, 16), haptics=capability == 1)
    let mut first : MemoryEditor? = None
    let mut page_view : MemoryDetail? = None
    for step, (op, id, percent) in n1 {
      let page = host.preview().map(p => p.0).unwrap_or(0)
      match op {
        -2 => {
          assert_true(host.close() && host.is_drained())
          assert_true(
            app.rt.diagnostics().is_clean() && app.tree.diagnostics().is_clean(),
          )
          println(
            "N1 exit cap=\{capability} clean=1 retired=\{host.retired} feedback=\{host.feedback}",
          )
          continue
        }
        -1 => ()
        0 => assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
        _ => {
          let event : EditorEvent = match op {
            4 => Down
            5 => Cancel
            6 => Release
            16 => BackStart(page, id)
            17 => BackProgress(page, id, percent.to_double() / 100)
            18 => BackCancel(page, id)
            19 => BackCommit(page, id)
            _ => abort("unknown N1 input")
          }
          let bytes = event.encode(host.generation, app.sequence + 1)
          assert_eq(word(bytes, 24), op)
          assert_true(host.edit(event))
        }
      }
      let calls = Ref(0)
      let mask = Ref(0)
      assert_true(
        app.flush(host, bytes => {
          calls.val += 1
          let mut pos = 32
          for _ in 0..<word(bytes, 24) {
            mask.val = mask.val | (1 << word(bytes, pos))
            pos += word(bytes, pos + 4)
          }
          host.apply(bytes)
        }),
      )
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
        assert_eq(text, "行1·5")
        assert_false(host.edit(Activate))
      }
      let x = host.preview_translation()
      let stats = Array::makei(57, i => app.stat(i).to_string()).join(",")
      let row = Array::makei(13, i => app.stat(1000 + i).to_string()).join(",")
      println(
        "N1 frame cap=\{capability} step=\{step} op=\{op} calls=\{calls.val} mask=\{mask.val} flags=\{host.toolbar.unwrap().flags} page=\{target},\{tx},\{(progress*100).to_int()},\{x.to_int()},\{text.length()} feedback=\{host.feedback} offset=\{host.offset.unwrap().to_int()} row=\{row} work=\{stats} native=\{host.measured},\{host.editor_layouts},\{host.editor_writes},0",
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
  let frame : NavigationFrame = { page: 1, transaction: 1, progress: 0.5, }
  for
    cmd in [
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
