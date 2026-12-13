///|
/// One E1 table for memory and native hosts. Columns are actions for the
/// ordinary and interrupted retries. 1 focuses, 2 composes, 3 moves B to
/// position 0 with rejection, 4 commits, 0 ticks. Path 2 exits on rejection.
let e1 : Array[(Int32, Int32)] = [
  (0, 0),
  (1, 1),
  (2, 2),
  (3, 3),
  (0, 4),
  (4, 0),
  (0, 0),
]

///|
fn b_snapshot(action : Int32) -> Editing {
  let n = if action == 1 { 0 } else if action == 2 { 2 } else { 1 }
  {
    text: if action == 1 {
      ""
    } else if action == 2 {
      "ni"
    } else {
      "你"
    },
    version: if action == 4 {
      3
    } else {
      action
    },
    start: n,
    end: n,
    marked_start: if action == 2 {
      0
    } else {
      -1
    },
    marked_end: if action == 2 {
      2
    } else {
      -1
    },
    focused: true,
  }
}

///|
test "E1 composing B survives rejection and retry with either event order" {
  for path in 0..<=2 {
    let app = mount(editor, 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let list = app.editors.unwrap()
    let rows = list.rows.copy()
    let controls : Map[Int32, MemoryEditor] = Map([])
    let events = Ref(0)
    let commands = Ref(0)
    let rejected = Ref(0)
    let invalid = Ref(0)
    for step, pair in e1 {
      let action = if path == 1 { pair.1 } else { pair.0 }
      if step > 0 {
        let tag = rows[1].tag
        let event : EditorEvent = if action == 3 {
          Move(tag, 0)
        } else {
          Snapshot(tag, b_snapshot(action))
        }
        if action != 0 {
          let bytes = event.encode(app.generation, app.sequence + 1)
          let op = word(bytes, 24)
          assert_false(app.enqueue(damage(bytes, 20, 0)))
          assert_false(
            app.enqueue(damage(bytes, if op == 1 { 40 } else { 28 }, -1)),
          )
          invalid.val = invalid.val | (1 << op)
          assert_true(host.edit(event))
          events.val = events.val | (1 << op)
        }
      }
      let calls = Ref(0)
      let layout = Ref(0)
      let writes = Ref(0)
      let ok = app.flush(host, bytes => {
        calls.val += 1
        let mut pos = 32
        for _ in 0..<word(bytes, 24) {
          let op = word(bytes, pos)
          commands.val = commands.val | (1 << op)
          let bad = damage(
            bytes,
            pos + (if op == 1 { 12 } else if op == 2 { 12 } else { 20 }),
            -1,
          )
          if host.apply(bad) {
            abort("accepted malformed editor command")
          }
          rejected.val = rejected.val | (1 << op)
          if op == 2 {
            layout.val += 1
          }
          if op == 3 {
            writes.val += 1
          }
          pos += word(bytes, pos + 4)
        }
        host.apply(bytes, accept=() => action != 3)
      })
      assert_eq(ok, action != 3)
      assert_eq(
        calls.val,
        if step == 0 || step == 3 || step == 4 {
          1
        } else {
          0
        },
      )
      let order = if step >= 4 { [66, 65, 67] } else { [65, 66, 67] }
      let logical = if step >= 3 { [66, 65, 67] } else { [65, 66, 67] }
      let b = if step == 0 {
        rows[1].bound.val
      } else {
        b_snapshot(
          if step == 1 {
            1
          } else if step >= 5 || (step == 4 && path == 1) {
            4
          } else {
            2
          },
        )
      }
      for index, key in order {
        let view = host.editor_at(index).unwrap()
        if step == 0 {
          controls[key] = view
        }
        assert_true(physical_equal(controls[key], view))
        assert_eq(view.key, key)
        assert_eq(view.tag, rows[key - 65].tag)
        assert_true(
          view.rect() == @layout.Rect::new(0, index.to_double() * 48, 320, 48),
        )
        if key == 66 {
          assert_true(view.edit == b)
        } else {
          assert_eq(view.edit.text, if key == 65 { "A" } else { "C" })
          assert_false(view.edit.focused)
        }
        let row = list.rows[index]
        assert_true(physical_equal(row, rows[logical[index] - 65]))
        assert_true(row.owner.is_alive() && app.tree.is_alive(row.node))
        assert_true(
          row.value.peek() ==
          controls.get(row.key).map(v => v.edit).unwrap_or(row.bound.val),
        )
        assert_true(row.bound.val == row.value.peek())
      }
      let root = host.column.unwrap()
      assert_true(root.rect == @layout.Rect::new(0, 0, 320, 120))
      assert_true(root.content == @layout.Size::new(320, 144))
      let stats = Array::makei(24, i => app.stat(i).to_string()).join(",")
      let shown = host.order.map(t => host.editors[t].key.to_string()).join(",")
      let keys = list.rows.map(r => r.key.to_string()).join(",")
      let edit = controls[66].edit
      let focus = if edit.focused { 1 } else { 0 }
      let units = Array::makei(edit.text.length(), i => {
        edit.text[i].to_int().to_string()
      }).join(",")
      println(
        "E1 path=\{path} step=\{step} action=\{action} keys=\{keys} shown=\{shown} base=\{host.base} edit=\{edit.version},\{edit.start},\{edit.end},\{edit.marked_start},\{edit.marked_end},\{focus},\{units} work=\{calls.val},\{layout.val},\{writes.val},\{host.measured},\{host.editor_layouts},\{host.editor_writes} stats=\{stats}",
      )
      if path == 2 && action == 3 {
        break
      }
    }
    assert_true(host.close() && host.is_drained())
    for field in 11..<=16 {
      assert_eq(app.stat(field), 0)
    }
    for field in 20..<=23 {
      assert_eq(app.stat(field), 0)
    }
    for row in rows {
      assert_false(row.owner.is_alive() || app.tree.is_alive(row.node))
    }
    println(
      "E1Close path=\{path} events=\{events.val} invalid=\{invalid.val} commands=\{commands.val} rejected=\{rejected.val} clean=1",
    )
  }
}

///|
/// Two opposite moves arrive in the same list callback. The batch has no
/// net effect, so no layout or write is justified.
test "editor consumes an entire Reorder batch before changing topology" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let list = app.editors.unwrap()
  let rows = list.rows.copy()
  let view = host.editor_at(1).unwrap()
  assert_true(host.edit(Snapshot(view.tag, b_snapshot(2))))
  assert_true(host.edit(Move(view.tag, 0)))
  assert_true(host.edit(Move(view.tag, 1)))
  assert_true(host.tick())
  assert_eq(list.batches, 1)
  assert_eq(list.reorders, 2)
  assert_eq(app.stat(4), 1)
  assert_eq(host.base, 1)
  assert_eq(host.editor_work(), (4, 3))
  for i, row in rows {
    assert_true(physical_equal(row, list.rows[i]))
  }
  assert_true(physical_equal(view, host.editor_at(1).unwrap()))
  assert_true(view.edit == b_snapshot(2))
  assert_true(host.close() && host.is_drained())
}

///|
/// E2 uses the composing retry prefix from E1. E4 runs two independent
/// lifetimes, a pending insert followed by disposal, and a disposing parent.
let e2 : Array[Int32] = [
  0, 1, 2, 3, 0, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,
]

///|
let e4 : Array[Int32] = [0, 17, 7, 8, 19, 19]

///|
/// KE-C2-01. Reuse E2 steps 0..5 and queue each of these source changes
/// before E1's final snapshot. Repeat with a fresh source and a stale snapshot.
let overlap : Array[Int32] = [21, 22, 23, 24, 25]

///|
/// KE-C3-01. Each row specifies the rejected source action and the timing
/// of commit and repair. 1 commits before refusal, 2 after, 3 refuses twice,
/// and 4 explicitly supplies fresh text at repair. The last row pops a
/// duplicate after the E1 reorder.
let repair : Array[(Int32, Int32)] = [
  (41, 1),
  (41, 2),
  (41, 3),
  (41, 4),
  (42, 1),
  (42, 2),
  (42, 3),
  (42, 4),
  (43, 1),
  (43, 2),
  (43, 3),
  (43, 4),
  (44, 1),
  (44, 2),
  (44, 3),
  (44, 4),
  (45, 1),
  (45, 2),
  (45, 3),
  (45, 4),
  (50, 5),
]

///|
/// E3 native action, text, native revision, selection and composing range.
/// Revisions count the initial focus as 1. Program actions 70..78 come
/// from the same business fixture for every replay. 80 replaces the host.
let e3_samples : Array[(Int32, String, Int32, Int32, Int32, Int32, Int32)] = [
  (1, "", 1, 0, 0, -1, -1),
  (2, "ni", 2, 2, 2, 0, 2),
  (4, "你", 3, 1, 1, -1, -1),
  (60, "中😀文", 2, 4, 4, -1, -1),
  (61, "中😀文", 3, 1, 3, -1, -1),
  (62, "", 3, 0, 0, -1, -1),
  (63, "ni", 3, 2, 2, -1, -1),
  (64, "错", 3, 1, 1, -1, -1),
  (65, "错", 2, 1, 1, -1, -1),
  (66, "旧", 4, 1, 1, -1, -1),
]

///|
let e3 : Array[(Int32, Int32)] = [
  (0, 0),
  (0, 1),
  (0, 60),
  (0, 61),
  (0, 70),
  (0, 70),
  (0, 71),
  (0, 72),
  (0, 73),
  (0, 0),
  (1, 0),
  (1, 1),
  (1, 2),
  (1, 74),
  (1, 4),
  (1, 75),
  (1, 76),
  (1, 0),
  (2, 0),
  (2, 1),
  (2, 2),
  (2, 74),
  (2, 62),
  (2, 77),
  (2, 0),
  (3, 0),
  (3, 1),
  (3, 2),
  (3, 74),
  (3, 63),
  (3, 78),
  (3, 0),
  (4, 0),
  (4, 1),
  (4, 60),
  (4, 61),
  (4, 64),
  (4, 65),
  (4, 80),
  (4, 66),
  (4, 0),
  (5, 0),
  (5, 1),
  (5, 2),
  (5, 74),
]

///|
/// KE-C7-01. Actions on either side of host replacement. Start from focused
/// B with marked ni. Before: 74 stages a write, 3 adds rejected reorder,
/// 2 leaves ni unflushed, 0 only flushes ni. Endings 63/62/4 retain,
/// cancel or commit. A pre-handover ending is queued after staging.
let handover : Array[(Int32, Int32)] = [
  (74, 4),
  (3, 62),
  (2, 63),
  (63, 0),
  (62, 0),
  (4, 0),
  (0, 4),
]

///|
/// W1 actions in half-points. -1 ticks without input, -2 delivers a stale
/// callback to the first incarnation of key 1 immediately after it leaves.
let w1 : Array[Int32] = [-1, -1, 96, 122, 965, -2, 122, 0]

///|
let window_sizes : Array[Int32] = [32, 1000, 10000]

///|
/// 3x physical offsets. The fourth row starts at 434 pixels and the
/// viewport ends at 360 + offset. Exercise both directions.
let window_edges : Array[Int32] = [73, 74, 75, 74, 73]

///|
/// Shared window inputs. Nonnegative numbers are half-points, -3 means
/// scroll to the actual bottom, -101 and below are business writes.
let w2 : Array[Int32] = [
  -1, 122, -101, -102, -103, -104, -105, -106, -3, -107, 122, 0,
]

///|
/// Focus key 3 (-13), refuse the head insertion, then deliver an actual
/// scroll to 61 followed by 新 from the confirmed key 3 in one tick (-14).
let w4_head : Array[Int32] = [-1, 240, -13, -101, -14, -1]

///|
/// Replace the host (-15), replay its predecessor's stale input (-16),
/// clear, and replay the removed control (-2). Queue key 1 before close.
let w4_batch : Array[Int32] = [
  -1, 122, -108, -109, -110, -111, -15, -16, -112, -2,
]

///|
/// WL-C4-01. W2 through the off-screen shrink, then widen, create a
/// tie, delete each widest row in turn and reinsert an off-screen maximum.
let w2_width : Array[Int32] = [
  -1, 122, -101, -102, -103, -113, -114, -115, -116, -117,
]

///|
/// WL-C5-01. Move a narrow off-screen editor in front of the anchor,
/// resize both axes, then scroll another subpixel editor into view.
let w2_pixel : Array[Int32] = [
  -1, 122, -101, -102, -118, -104, -1, -119, -120, -121, -3, -1, -122,
]

///|
/// -4 focuses key 2, -5 marks "ni", -6 commits, -7 cancels, -8 blurs.
/// Each -2 targets the tag captured by the preceding focus, even after reuse.
/// Move key 1 to the tail, then delete and reinsert key 2 on separate ticks.
let w3_commit : Array[Int32] = [
  -1, -4, -5, 965, -123, 0, -6, -8, 965, -2, 0, -4, 965, -124, -125, -2, 0,
]

///|
let w3_cancel : Array[Int32] = [
  -1, -4, -5, 965, -123, 0, -7, -8, 965, -2, 0, -4, 965, -124, -125, -2, 0,
]

///|
/// WL-C8-01. A duplicate key coincides with a blur (-9), commit (-10),
/// scroll (-11), or focus and scroll (-12). The next -1 is an idle tick,
/// before any old callback (-2) or repair of the source (-126).
let w3_refusal : Array[Int32] = [
  -1, -4, -5, 965, -10, -1, -126, -9, -1, -2, -126, 0, -11, -1, -2, -126, 0, -12,
  -1, -126, 0,
]

///|
/// Source action (move key 2 to the tail or insert at the head), followed
/// by input from the still bound editor. 1 snapshot, 2 move, 3 scroll,
/// 4 snapshot then scroll, 5 snapshot then move, 6 scroll then snapshot.
let publication : Array[(Int32, Int32)] = [
  (128, 1),
  (128, 2),
  (101, 1),
  (101, 3),
  (101, 4),
  (128, 5),
  (101, 6),
]

///|
/// One-time code F. 81 replaces the field, 82 repeats the notification,
/// 83 attempts a write based on the revision before the replacement.
let otp_fill : Array[Int32] = [0, 1, 81, 82, 0, 3, 83, 19, 18]

///|
test "one-time code F retains only the focused edit and its native version" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let rows = app.editors.unwrap().rows.copy()
  let tag = rows[1].tag
  let fill : Editing = {
    ..b_snapshot(1),
    text: "888888",
    version: 2,
    start: 6,
    end: 6,
  }
  let controls : Map[Int32, MemoryEditor] = Map([])
  for step, action in otp_fill {
    match action {
      0 | 82 => () // The native host coalesces identical snapshots.
      1 => assert_true(host.edit(Snapshot(tag, b_snapshot(1))))
      81 => assert_true(host.edit(Snapshot(tag, fill)))
      3 => assert_true(host.edit(Move(tag, 0)))
      83 => assert_false(editor_fixture_action(app, action))
      19 => assert_true(editor_fixture_action(app, action))
      18 => assert_false(host.edit(Snapshot(tag, { ..fill, version: 3, })))
      _ => abort("unknown code action")
    }
    let calls = Ref(0)
    assert_true(
      app.flush(host, bytes => {
        calls.val += 1
        host.apply(bytes)
      }),
    )
    assert_eq(
      calls.val,
      if step == 0 || action == 3 || action == 19 {
        1
      } else {
        0
      },
    )
    let order = if step < 5 {
      [65, 66, 67]
    } else if step < 7 {
      [66, 65, 67]
    } else {
      [65, 67]
    }
    assert_eq(host.order.length(), order.length())
    let mut selected = 0
    for i, key in order {
      let view = host.editor_at(i).unwrap()
      if step == 0 {
        controls[key] = view
      }
      assert_true(physical_equal(controls[key], view))
      assert_eq(view.key, key)
      assert_eq(view.tag, rows[key - 65].tag)
      assert_true(
        view.rect() == @layout.Rect::new(0, i.to_double() * 48, 320, 48),
      )
      let expected = if key == 66 && step > 0 {
        if step == 1 {
          b_snapshot(1)
        } else {
          fill
        }
      } else {
        rows[key - 65].bound.val
      }
      assert_true(
        view.edit == expected &&
        app.editors.unwrap().rows[i].value.peek() == expected,
      )
      if key == 66 {
        selected = view.tag
      } else {
        assert_eq(view.edit.text, if key == 65 { "A" } else { "C" })
        assert_false(view.edit.focused)
      }
    }
    assert_eq(rows[1].owner.is_alive(), step < 7)
    assert_eq(app.tree.is_alive(rows[1].node), step < 7)
    let stats = Array::makei(34, i => app.stat(i).to_string()).join(",")
    println(
      "Code F step=\{step} action=\{action} tag=\{selected} work=\{calls.val},\{host.measured},\{host.editor_layouts},\{host.editor_writes} stats=\{stats}",
    )
  }
  assert_true(host.close() && host.is_drained())
  println("Code F clean=1")
}
