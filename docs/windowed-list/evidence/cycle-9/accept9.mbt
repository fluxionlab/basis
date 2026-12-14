///|
/// The first rejected input is a blur or a focus. Before retry the old
/// confirmed control can legitimately report another edit. Test a newer
/// snapshot, a stale snapshot and a second scroll, then repair the data
/// either before retry or only after the row returns to the viewport.
test "accepted focus and scroll revisions across two invalid source callbacks" {
  let mut total = 0
  let mut mismatch = 0
  let mut released = 0
  for n in [32, 1000, 10000] {
    for scale in [2.0,3.0] {
      for active in [false,true] {
        for mode in 0..<3 {
          for scroll in [false,true] {
            for repair in [false,true] {
              let app = mount(rt => editor_fixture_root(rt,n),17,320,120,scale).unwrap()
              let host = Memory::new(app, (_,_) => abort("measure"))
              let list = app.editors.unwrap()
              let source = list.source
              assert_true(host.tick() && editor_fixture_action(app,90))
              let row = list.rows[1]
              let tag = row.tag
              let original = host.editors[tag]
              assert_true(host.edit(Snapshot(tag,b_snapshot(2))) && host.tick())
              if !active { assert_true(host.edit(Scroll(483)) && host.tick()) }
              let event = { ..b_snapshot(4), focused:active, }
              source.set(3,{key:2,text:"",})
              assert_true(host.edit(Snapshot(tag,event)))
              if active { assert_true(host.edit(Scroll(483))) }
              assert_false(host.tick())
              let revision = { ..event, text:"新", focused:!active, version:4, }
              if mode == 1 { assert_true(host.edit(Snapshot(tag,revision))) }
              if mode == 2 { assert_true(host.edit(Snapshot(tag,b_snapshot(2)))) }
              if scroll { assert_true(host.edit(Scroll(965))) }
              source.set(3,{key:1,text:"",})
              assert_false(host.tick())
              if repair { source.set(3,{key:4,text:"",}) }
              assert_true(host.tick())
              let edit = if mode == 1 { revision } else { event }
              let first = if scroll { 21 } else { 11 }
              let expected = [first-1,first,first+1,first+2,first+3]
              if edit.focused { expected.insert(0,2) } else { released+=1 }
              let actual = host.order.map(t => host.editors[t].key)
              let mut pass = actual == expected && app.stat(40) == first &&
                host.editor_offset() == Some(if scroll { 965.0 } else { 483.0 }) &&
                row.owner.is_alive() == edit.focused && app.tree.is_alive(row.node) == edit.focused &&
                list.rows.map(r=>r.key) == expected && !list.retry &&
                host.editors.contains(tag) == edit.focused &&
                app.tree.node_count() == (if edit.focused { 10 } else { 8 })
              if pass && edit.focused {
                pass = physical_equal(host.editors[tag],original) && original.edit == edit
              } else if pass {
                pass = !host.edit(Snapshot(tag,{..revision,version:99,}))
              }
              if pass {
                let stable = host.base
                assert_true(host.tick() && host.base == stable && editor_fixture_action(app,90))
                assert_true(host.edit(Scroll(0)) && host.tick())
                let current = host.editor_at(1).unwrap()
                pass = current.key == 2 && current.edit == edit && (current.tag == tag) == edit.focused
                if !repair { source.set(3,{key:4,text:"",}) }
                assert_true(host.tick() && editor_fixture_action(app,90))
                pass = pass && current.edit == edit
              }
              if !pass {
                mismatch+=1
                println("mismatch n=\{n} scale=\{scale} focus=\{active} mode=\{mode} scroll=\{scroll} repair=\{repair} actual=\{actual.map(k=>k.to_string()).join(",")}")
              }
              assert_true(host.measured == 0 && host.close() && host.is_drained())
              total+=1
            }
          }
        }
      }
    }
  }
  println("rejected input cases=\{total} blur=\{released} failed=\{mismatch}")
  assert_eq(total,144)
  assert_eq(mismatch,0)
}
