///|
/// Test-only business state. Match a replay to its size callback (multiple
/// hosts may coexist) and drop the registration on owner disposal.
priv struct WindowFixture {
  count : Int32
  base_width : Double
  mut accepted : Array[Int32]
  sizes : Map[Int32, (Double, Double)]
}

///|
let window_fixtures : Array[((Int32) -> (Double, Double), WindowFixture)] = []

///|
fn window_fixture(list : EditorList) -> WindowFixture {
  window_fixtures
  .iter()
  .find_first(f => physical_equal(f.0, list.window.unwrap().size))
  .unwrap().1
}

///|
fn WindowFixture::size(self : WindowFixture, key : Int32) -> (Double, Double) {
  self.sizes
  .get(key)
  .unwrap_or(
    (
      if key == self.count {
        320.0
      } else {
        self.base_width
      },
      if key % 2 == 1 {
        48.0
      } else {
        48.5
      },
    ),
  )
}

///|
/// Also compiled into the native test entry, never into the public app.
/// These are application writes to the actual RxList, not wire opcodes.
fn editor_fixture_root(rt : @delta.Runtime, mode : Int32) -> Column {
  let a : EditorItem = { key: 65, text: "A", }
  let b : EditorItem = { key: 66, text: "", }
  match mode {
    0 => editor(rt)
    5 => adaptive(rt)
    6 => document(rt)
    7 => article(rt)
    1 => column()..editors(@delta.rx_list(rt, [a]))
    2 => column()..editors(@delta.rx_list(rt, [a, b, b]))
    3 => column()..editors(@delta.rx_list(rt, []))
    32 | 1000 | 10000 | -32 | -1000 | -10000 => {
      let count = mode.abs()
      let items = @delta.rx_list(
        rt,
        Array::makei(count, i => EditorItem::{ key: i + 1, text: "", }),
      )
      let fixture = WindowFixture::{
        count,
        base_width: if mode < 0 {
          299
        } else {
          320
        },
        accepted: [],
        sizes: {},
      }
      let size = fn(key) { fixture.size(key) }
      window_fixtures.push((size, fixture))
      rt.on_cleanup(() => {
        for i, f in window_fixtures {
          if physical_equal(f.1, fixture) {
            ignore(window_fixtures.remove(i))
            break
          }
        }
      })
      column()..windowed_editors(items, size)
    }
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
    90 | 91 => return check_window_layout(app, list, action == 91)
    128 => items.reposition(1, items.peek_length() - 1)
    127 => {
      guard items.peek_length() == 0 else { return false }
      items.push({ key: 1, text: "", })
      return app.scheduler.pending_count() == 1 && list.rows.is_empty()
    }
    101..<=126 => {
      let fixture = window_fixture(list)
      let n = fixture.count
      let blank = fn(key) { EditorItem::{ key, text: "", } }
      match action {
        123 => items.reposition(0, n - 1)
        124 => return items.shift() == Some(blank(2))
        125 => items.unshift(blank(2))
        126 => items.set(3, blank(4))
        101 => {
          fixture.sizes[n + 1] = (fixture.base_width, 50)
          items.unshift(blank(n + 1))
        }
        102 | 103 | 107 => {
          let (index, key, size) : (Int32, Int32, (Double, Double)) = match
            action {
            102 => (0, n + 1, (fixture.base_width, 62))
            103 => (n, n, (299, 48.5))
            _ => (n - 1, n - 1, (298, 48))
          }
          guard items.peek_at(index) == Some(blank(key)) else { return false }
          fixture.sizes[key] = size
          items.set(index, blank(key))
        }
        104 => items.reposition(n, 2)
        105 => items.reposition(3, n / 2)
        106 => return items.splice(n / 2, 1) == [blank(2)]
        108 =>
          app.rt.batch(() => {
            items.set(1, { key: 2, text: "甲", })
            items.set(3, blank(n + 1))
            ignore(items.splice(4, 1, inserted=[blank(n + 2)]))
            items.reposition(n - 1, 0)
          })
        109 => items.set(3, blank(2))
        110 => items.set(3, { key: 3, text: "乙", })
        111 =>
          items.replace_data([
            { key: 3, text: "乙", },
            { key: 2, text: "甲", },
            blank(n + 3),
            blank(1),
          ])
        112 => items.clear()
        113 => {
          fixture.sizes[n] = (350, 48.5)
          items.set(n, blank(n))
        }
        114 => {
          fixture.sizes[1] = (350, 48)
          items.set(1, blank(1))
        }
        115 => return items.pop() == Some(blank(n))
        116 => return items.splice(1, 1) == [blank(1)]
        117 => items.push(blank(n))
        118..<=122 => {
          let (index, key, size) : (Int32, Int32, (Double, Double)) = match
            action {
            118 => (n, n, (0.125, 48.5))
            119 => (2, n, (0.125, 0.125))
            120 => (2, n, (0.5, 0.5))
            121 => (n, n - 1, (0.25, 0.25))
            _ => (n, n - 1, (320, 48))
          }
          guard items.peek_at(index) == Some(blank(key)) else { return false }
          fixture.sizes[key] = size
          items.set(index, blank(key))
        }
        _ => return false
      }
    }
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
    130 => items.unshift({ key: 1, text: "行1·5", })
    129 => {
      items.clear()
      return app.dismiss_toolbar()
    }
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
    70..<=78 | 83 => {
      guard app.editor_snapshot(66) is Some((generation, tag, _)) else {
        return false
      }
      let (version, text, start, end) = match action {
        83 => (1, "旧", 1, 1)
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

///|
/// Inspect the authoritative committed layout and both sides of the frame
/// mapping inside either replay. A separate full tree is a small-list oracle.
fn check_window_layout(app : App, list : EditorList, reject : Bool) -> Bool {
  let window = list.window.unwrap()
  let tree = app.tree
  let root = app.nodes[0]
  let children = tree.children(root)
  guard children.length() == window.gaps.length() + list.rows.length() &&
    tree.node_count() == 1 + children.length() &&
    window.departing.is_empty() &&
    list.confirmed == list.order() &&
    list.source.peek_length() == window.index.length() else {
    return false
  }
  // W4Head keeps exactly the same keys in the candidate and the display.
  // The candidate tree moved by 50 while the acknowledged boxes did not.
  if reject {
    guard list.retry &&
      window.reported == 120 &&
      window.offset == 170 &&
      list.frames.length() == list.shown.length() &&
      list.frames[0].content.height() == list.shown[0].content.height() + 50 else {
      return false
    }
    for row in list.rows {
      guard (list.frames[row.tag].rect.y() * app.scale).round() ==
        (list.shown[row.tag].rect.y() * app.scale).round() + 50 * app.scale else {
        return false
      }
    }
  } else if list.frames != list.shown {
    return false
  }
  for gap in window.gaps {
    guard children.contains(gap) &&
      tree.committed_frame(gap) is Some(frame) &&
      frame.rect().height() > 0 else {
      return false
    }
  }
  for row in list.rows {
    guard row.owner.is_alive() &&
      tree.is_alive(row.node) &&
      children.contains(row.node) &&
      row.value.peek() == row.bound.val &&
      row.shown == Some(row.bound.val) else {
      return false
    }
  }
  let check = fn(node, tag) {
    guard tree.committed_frame(node) is Some(frame) &&
      list.frames.get(tag) is Some(box) else {
      return false
    }
    let content = frame.content_size()
    let expected = if tag == 0 {
      @layout.Size::new(
        (content.width() * app.scale).round() / app.scale,
        (content.height() * app.scale).round() / app.scale,
      )
    } else {
      content
    }
    box.rect == frame.rect() && box.content == expected
  }
  guard check(root, 0) && list.rows.iter().all(row => check(row.node, row.tag)) else {
    return false
  }
  let fixture = window_fixture(list)
  guard window.positions.length() == window.index.length() else { return false }
  if fixture.count != 32 {
    return true
  }
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let full = @layout.LayoutEngine::new(rt)
  let column = full.create_node(
    owner~,
    style=@layout.flex_column().with_size(@layout.px(320), @layout.px(120)),
  )
  let items = list.source.peek_array()
  // During a rejected duplicate the live source has advanced but the accepted
  // order is unchanged. Use the last unique keys for the cold layout.
  let incoming = items.map(item => item.key)
  let seen : Map[Int32, Bool] = Map([])
  for key in incoming {
    seen[key] = true
  }
  if seen.length() == incoming.length() {
    fixture.accepted = incoming
  }
  let keys = fixture.accepted
  guard keys == window.index.map(item => item.supply.item.key) else {
    return false
  }
  let nodes = keys.map(key => {
    let (width, height) = fixture.size(key)
    let w = if width * app.scale < 1 { 1.0 / app.scale } else { width }
    let h = if height * app.scale < 1 { 1.0 / app.scale } else { height }
    full.create_node(
      owner~,
      style=@layout.block_style()
        .with_size(@layout.px(w), @layout.px(h))
        .with_flex_shrink(0),
    )
  })
  guard full.set_children(column, nodes) else { return false }
  let measure = @layout.VirtualTextMeasurer::new()
  ignore(full.compute(column, 320, 120, measure, scale_factor=app.scale))
  let same = fn(node, other) {
    let a = tree.committed_frame(node).unwrap()
    let b = full.committed_frame(other).unwrap()
    a.rect() == b.rect() && a.content_size() == b.content_size()
  }
  let equal = same(root, column) &&
    list.rows
    .iter()
    .all(row => {
      guard keys.search(row.key) is Some(i) else { return false }
      same(row.node, nodes[i])
    })
  owner.dispose()
  equal &&
  measure.measure_calls() == 0 &&
  full.diagnostics().is_clean() &&
  rt.diagnostics().is_clean()
}
