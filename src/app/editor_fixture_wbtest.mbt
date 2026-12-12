///|
/// Also compiled into the native test entry, never into the public app.
/// These are application writes to the actual RxList, not wire opcodes.
fn editor_fixture_root(rt : @delta.Runtime, mode : Int32) -> Column {
  let a : EditorItem = { key: 65, text: "A", }
  let b : EditorItem = { key: 66, text: "", }
  match mode {
    0 => editor(rt)
    1 => column()..editors(@delta.rx_list(rt, [a]))
    2 => column()..editors(@delta.rx_list(rt, [a, b, b]))
    3 => column()..editors(@delta.rx_list(rt, []))
    _ => abort("unknown editor fixture")
  }
}

///|
fn editor_fixture_action(app : App, action : Int32) -> Bool {
  let list = app.editors.unwrap()
  let items = list.source
  let b : EditorItem = { key: 66, text: "ni", }
  let e : EditorItem = { key: 69, text: "E", }
  let z : EditorItem = { key: 90, text: "Z", }
  match action {
    5 => items.set(1, { key: 65, text: "甲", })
    6 => items.set(0, b)
    7 => return app.editor_branch(Some(z))
    8 => return app.editor_branch(None)
    9 => items.unshift({ key: 68, text: "D", })
    10 => items.set(2, e)
    11 => ignore(items.pop())
    12 => items.replace_data([e, b, { key: 70, text: "F", }])
    13 =>
      app.rt.batch(() => {
        items.unshift({ key: 71, text: "G", })
        items.set(1, { key: 69, text: "乙", })
        items.reposition(2, 0)
      })
    14 =>
      app.rt.batch(() => {
        items.set(1, { key: 71, text: "错", })
        items.set(3, b)
      })
    15 =>
      items.replace_data([
        b,
        { key: 71, text: "正", },
        { key: 69, text: "乙", },
        { key: 72, text: "H", },
      ])
    16 => items.clear()
    17 => {
      items.push({ key: 66, text: "", })
      return app.scheduler.pending_count() == 1
    }
    19 => ignore(items.shift())
    20 => {
      // Invoke both production mount paths while the parent is disposing.
      guard list.parent.is_alive() && app.rt.is_scope_empty(list.parent.id()) else {
        return false
      }
      let before = app.rt.diagnostics()
      let rejected = Ref(0)
      list.parent.on_cleanup(() => {
        let supply = list.supplier()
        list.cursor = [supply({ key: 65, text: "A", })]
        if !list.project(app) {
          rejected.val += 1
        }
        list.cursor.clear()
        list.branch = Some(supply(z))
        if !list.project(app) {
          rejected.val += 1
        }
      })
      list.parent.dispose()
      let after = app.rt.diagnostics()
      return rejected.val == 2 &&
        before.created_scopes == after.created_scopes &&
        before.total_created_signals() == after.total_created_signals() &&
        before.created_effects == after.created_effects &&
        before.created_edges == after.created_edges &&
        app.tree.node_count() == 1 &&
        list.mounts == 0 &&
        list.source.patch_channel().subscriber_count() == 1
    }
    41..<=45 => {
      let all = items.peek_array()
      match action {
        41 => items.set(1, b)
        42 => items.replace_data([all[0], b, all[2]])
        43 => ignore(items.splice(1, 1, inserted=[b]))
        44 =>
          if !app.editor_branch(Some({ key: 90, text: "ni", })) {
            return false
          }
        _ => {
          items.clear()
          items.push_all([all[0], b, all[2]])
        }
      }
      items.set(2, all[0])
    }
    46 => items.set(2, { key: 65, text: "又", })
    47..<=49 => {
      items.set(2, { key: 67, text: "C", })
      if action == 48 {
        items.set(1, { key: 66, text: "新", })
      }
      if action == 49 {
        return app.editor_branch(Some({ key: 90, text: "新", }))
      }
    }
    70..<=78 => {
      guard app.editor_snapshot(66) is Some((generation, tag, _)) else {
        return false
      }
      let (version, text, start, end) = match action {
        70 => (3, "中😀文", 3, 3)
        71 => (3, "新😀", 3, 3)
        72 => (2, "旧", 1, 1)
        73 => (3, "新😀", 0, 4)
        74 => (2, "拟", 1, 1)
        75 => (2, "迟", 1, 1)
        76 => (3, "好", 1, 1)
        77 => (3, "正", 1, 1)
        _ => (3, "准", 1, 1)
      }
      return app.write_editor(generation, tag, version, text, start, end)
    }
    50 => return editor_fixture_action(app, 6) && editor_fixture_action(app, 17)
    26 => return app.editor_branch(Some({ key: 90, text: "", }))
    21..<=25 | 31..<=35 => {
      let current : EditorItem = {
        key: 66,
        text: if action > 30 {
          "新"
        } else {
          "ni"
        },
      }
      let all = items.peek_array()
      match action % 10 {
        1 => items.set(0, current)
        2 => items.replace_data([current, all[1], all[2]])
        3 => ignore(items.splice(0, 1, inserted=[current]))
        4 => return app.editor_branch(Some({ key: 90, text: current.text, }))
        5 => {
          items.clear()
          items.push_all([
            { ..current, text: if action > 30 { "新" } else { "早" }, },
            all[1],
            { key: 67, text: "丙", },
          ])
        }
        _ => return false
      }
    }
    _ => return false
  }
  true
}
