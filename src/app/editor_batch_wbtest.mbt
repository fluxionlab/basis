///|
test "batch membership follows final keys, including corrections after rejection" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let list = app.editors.unwrap()
  let b = host.editor_at(1).unwrap()
  let items = list.source
  items.set(0, { key: 65, text: "甲", })
  assert_true(host.tick())
  assert_eq(host.editor_at(0).unwrap().edit.text, "甲")
  items.set(0, { key: 66, text: "错", })
  assert_false(host.tick())
  assert_eq(host.editor_at(0).unwrap().edit.text, "甲")
  items.set(0, { key: 65, text: "正", })
  assert_true(host.tick())
  assert_eq(host.editor_at(0).unwrap().edit.text, "正")
  // Temporary duplicate and removal inside a batch preserve all survivors.
  let before = items.peek_array()
  items.unshift(before[1])
  ignore(items.splice(2, 1))
  assert_true(host.tick())
  assert_true(physical_equal(host.editor_at(0).unwrap(), b))
  assert_eq(list.mounts, 3)
  assert_true(host.close() && host.is_drained())
}

///|
test "E2 and E4 keyed projection, branch, retirement and late input" {
  for path in 0..<(5 + overlap.length()) {
    let mode = if path == 0 || path >= 5 {
      0
    } else if path == 4 {
      3
    } else {
      1
    }
    let app = mount(rt => editor_fixture_root(rt, mode), 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let list = app.editors.unwrap()
    let controls : Map[Int32, MemoryEditor] = Map([])
    let rows : Map[Int32, EditorRow] = Map([])
    let track = if path == 0 { "E2" } else if path >= 5 { "KE2" } else { "E4" }
    let branch = path >= 5 && overlap[path - 5] == 24
    if branch {
      assert_true(editor_fixture_action(app, 26))
    }
    let actions = match path {
      0 => e2
      1 | 2 => e4
      3 | 4 => [0]
      _ => {
        let action = overlap[path - 5]
        e2[:6].to_owned() + [action, 0, action + 10, 0]
      }
    }
    let old = Ref(0)
    for step, action in actions {
      match action {
        0 => ()
        1 | 2 => assert_true(host.edit(Snapshot(old.val, b_snapshot(action))))
        3 => assert_true(host.edit(Move(host.editor_at(1).unwrap().tag, 0)))
        18 =>
          assert_false(
            host.edit(Snapshot(old.val, { ..b_snapshot(4), text: "旧", })),
          )
        _ => assert_true(editor_fixture_action(app, action))
      }
      if path >= 5 && (step == 6 || step == 8) {
        assert_true(host.edit(Snapshot(old.val, b_snapshot(4))))
      }
      let calls = Ref(0)
      let applied = app.flush(host, bytes => {
        calls.val += 1
        host.apply(bytes, accept=() => action != 3)
      })
      assert_eq(applied, action != 3 && action != 14)
      assert_true(calls.val <= 1)
      if step == 0 && (path == 0 || path >= 5) {
        old.val = host.editor_at(if branch { 3 } else { 1 }).unwrap().tag
      }
      for row in list.rows {
        if rows.get(row.key) is Some(prior) {
          assert_true(physical_equal(row, prior))
        }
        rows[row.key] = row
        assert_true(row.owner.is_alive() && app.tree.is_alive(row.node))
        assert_true(row.bound.val == row.value.peek())
      }
      for key in rows.keys().to_array() {
        let row = rows[key]
        if !list.rows.iter().any(r => r.tag == row.tag) {
          assert_false(row.owner.is_alive() || app.tree.is_alive(row.node))
          assert_false(host.editors.contains(row.tag))
          rows.remove(key)
          controls.remove(key)
        }
      }
      let shown : Array[String] = []
      for i in 0..<host.order.length() {
        let c = host.editor_at(i).unwrap()
        if controls.get(c.key) is Some(prior) {
          assert_true(physical_equal(prior, c))
        }
        controls[c.key] = c
        let row = rows[c.key]
        assert_eq(row.tag, c.tag)
        assert_true(row.bound.val == c.edit)
        assert_true(
          c.rect() == @layout.Rect::new(0, i.to_double() * 48, 320, 48),
        )
        let v = c.edit
        let focus = if v.focused { 1 } else { 0 }
        let units = Array::makei(v.text.length(), i => {
          v.text[i].to_int().to_string()
        }).join(",")
        shown.push(
          "\{c.key}:\{c.tag}:\{units}:\{v.version},\{v.start},\{v.end},\{v.marked_start},\{v.marked_end},\{focus}",
        )
      }
      assert_eq(host.editors.length(), list.rows.length())
      let root = host.column.unwrap()
      assert_true(root.rect == @layout.Rect::new(0, 0, 320, 120))
      let size = root.content
      assert_true(
        size.width().to_int().to_double() == size.width() &&
        size.height().to_int().to_double() == size.height(),
      )
      let stats = Array::makei(33, i => app.stat(i).to_string()).join(",")
      let keys = list.rows.map(r => r.key.to_string()).join(",")
      println(
        "\{track} path=\{path} step=\{step} action=\{action} keys=\{keys} shown=\{shown.join("/")} content=\{size.width().to_int()},\{size.height().to_int()} work=\{calls.val},\{host.measured},\{host.editor_layouts},\{host.editor_writes} stats=\{stats}",
      )
    }
    if path == 3 {
      assert_true(editor_fixture_action(app, 17))
      assert_eq(list.mounts, 1)
      assert_eq(list.batches, 0)
    }
    if path == 4 {
      assert_true(editor_fixture_action(app, 20))
    }
    assert_true(host.close() && host.is_drained())
    assert_eq(list.mounts, list.disposals.val)
    for field in [11, 12, 13, 14, 15, 16, 20, 21, 22, 23, 31, 32] {
      assert_eq(app.stat(field), 0)
    }
    for _, row in rows {
      assert_false(row.owner.is_alive() || app.tree.is_alive(row.node))
    }
    if path == 3 {
      assert_eq(list.mounts, 1)
      assert_eq(list.batches, 0)
    }
    println(
      "\{track}Close path=\{path} mounts=\{list.mounts} batches=\{list.batches} clean=1",
    )
  }
  let runtime : Ref[@delta.Runtime?] = Ref(None)
  assert_true(
    mount(
      rt => {
        runtime.val = Some(rt)
        editor_fixture_root(rt, 2)
      },
      17,
      320,
      120,
      2,
    )
    is None,
  )
  assert_true(runtime.val.unwrap().diagnostics().is_clean())
  println("E2Duplicate refused=1")
}

///|
test "editor drops stale callbacks across rejected deletion and key reuse" {
  let app = mount(rt => editor_fixture_root(rt, 3), 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let list = app.editors.unwrap()
  assert_true(host.tick())
  let baseline = app.rt.diagnostics()
  for _ in 0..<2 {
    list.source.push({ key: 66, text: "", })
    assert_true(host.tick())
    let old = host.editor_at(0).unwrap()
    assert_true(host.edit(Snapshot(old.tag, b_snapshot(2))))
    assert_true(host.tick())
    list.source.clear()
    assert_false(
      app.flush(host, bytes => host.apply(bytes, accept=() => false)),
    )
    assert_true(physical_equal(old, host.editor_at(0).unwrap()))
    assert_true(app.rt.is_scope_empty(list.parent.id()))
    assert_eq(app.rt.diagnostics().active_scopes, baseline.active_scopes)
    assert_true(host.edit(Snapshot(old.tag, b_snapshot(4))))
    list.source.push({ key: 66, text: "", })
    assert_true(host.tick())
    let fresh = host.editor_at(0).unwrap()
    assert_false(physical_equal(old, fresh))
    assert_true(old.tag != fresh.tag)
    assert_eq(fresh.edit.text, "")
    assert_false(fresh.edit.focused)
    assert_false(host.edit(Snapshot(old.tag, b_snapshot(4))))
    list.source.clear()
    assert_true(host.tick())
    assert_true(
      list.parent.is_alive() && app.rt.is_scope_empty(list.parent.id()),
    )
    let after = app.rt.diagnostics()
    assert_eq(after.active_scopes, baseline.active_scopes)
    assert_eq(after.total_active_signals(), baseline.total_active_signals())
    assert_eq(after.active_effects, baseline.active_effects)
    assert_eq(after.active_edges, baseline.active_edges)
    assert_eq(app.stat(14), 1)
    assert_eq(app.stat(15), 0)
    assert_eq(list.shown.length(), 1)
  }
  assert_true(host.close() && host.is_drained())
}

///|
/// Compare complete native snapshots, not just the text of one commit.
/// A lower or equal version at the tail cannot undo the chosen result.
test "editor resolves each surviving tag once across interleaved native snapshots" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let b = host.editor_at(1).unwrap()
  let list = app.editors.unwrap()
  let reads = app.stat(2)
  let composed : Editing = {
    text: "xiao",
    start: 1,
    end: 4,
    marked_start: 0,
    marked_end: 4,
    version: 5,
    focused: true,
  }
  let latest : Editing = {
    text: "小😀",
    start: 1,
    end: 3,
    marked_start: -1,
    marked_end: -1,
    version: 6,
    focused: true,
  }
  for
    index, edit in [
      composed,
      latest,
      { ..latest, version: 7, text: "", start: 0, end: 0, focused: false, },
    ] {
    list.source.set(1, { key: 66, text: "old\{index}", })
    assert_true(host.edit(Snapshot(b.tag, edit)))
    assert_true(
      host.edit(Snapshot(b.tag, { ..b_snapshot(4), version: edit.version, })),
    )
    assert_true(host.edit(Snapshot(b.tag, b_snapshot(2))))
    assert_true(host.tick())
    assert_true(physical_equal(b, host.editor_at(1).unwrap()))
    assert_true(b.edit == edit && list.rows[1].bound.val == edit)
    assert_eq(host.base, 1)
    assert_eq(app.stat(2), reads + index + 1)
  }
  list.source.reposition(1, 0)
  assert_true(host.tick())
  assert_true(physical_equal(b, host.editor_at(0).unwrap()))
  assert_eq(b.edit.text, "")
  assert_false(b.edit.focused)
  assert_eq(host.editor_writes, 3)
  assert_true(host.close() && host.is_drained())
}

///|
test "source value in flight cannot overwrite a newer submit callback" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let b = host.editor_at(1).unwrap()
  assert_true(host.edit(Snapshot(b.tag, b_snapshot(1))))
  assert_true(host.edit(Move(b.tag, 0)))
  assert_true(host.tick())
  assert_true(editor_fixture_action(app, 6))
  let before = host.editor_writes
  assert_true(
    app.flush(host, bytes => {
      host.apply(bytes, accept=() => {
        host.edit(Snapshot(b.tag, b_snapshot(4))) && !host.tick()
      })
    }),
  )
  assert_eq(app.stat(16), 1)
  assert_eq(b.edit.text, "你")
  assert_true(host.tick())
  assert_eq(app.stat(16), 0)
  assert_true(b.edit == b_snapshot(4))
  assert_true(physical_equal(b, host.editor_at(0).unwrap()))
  assert_true(app.editors.unwrap().rows[0].bound.val == b.edit)
  assert_eq(host.editor_writes, before)
  assert_true(host.close() && host.is_drained())
  println("KE2Submit late=1 writes=0 clean=1")
}
