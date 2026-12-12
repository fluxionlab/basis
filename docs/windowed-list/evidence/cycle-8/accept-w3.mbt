///|
test "released focus on a refused duplicate must not retain a nonfocused editor on the next idle tick" {
  let mut leaks = 0
  for n in [32,1000,10000] {
    for duplicate in [false,true] {
      let app = mount(rt => editor_fixture_root(rt,n),17,320,120,2).unwrap()
      let host = Memory::new(app, (_,_) => abort("measure"))
      let list = app.editors.unwrap()
      let source = list.source
      assert_true(host.tick() && editor_fixture_action(app,90))
      let row = list.rows[1]
      let tag = row.tag
      assert_eq(row.key,2)
      assert_true(host.edit(Snapshot(tag,b_snapshot(2))) && host.tick())
      assert_true(host.edit(Scroll(482.5)) && host.tick() && editor_fixture_action(app,90))
      assert_true(host.editors.contains(tag))
      let blur = { ..b_snapshot(4), focused: false, }
      assert_true(host.edit(Snapshot(tag,blur)))
      if duplicate { source.set(3,{key:2,text:"",}) }
      assert_eq(host.tick(),!duplicate)
      assert_true(host.tick())
      let stale = host.editors.contains(tag)
      let keys = list.rows.map(r => r.key)
      let focused = list.rows.filter(r => r.bound.val.focused).length()
      let oracle = editor_fixture_action(app,90)
      let pending = app.stat(15)
      let nodes = app.stat(14)
      let retry = app.stat(23)
      println("release n=\{n} duplicate=\{duplicate} cold=\{oracle} nodes=\{nodes} retry=\{retry} pending=\{pending} activeFocus=\{focused} keys=\{keys.map(k=>k.to_string()).join(",")} retained=\{stale}")
      if stale || keys != [10,11,12,13,14] || row.owner.is_alive() || app.tree.is_alive(row.node) { leaks+=1 }
      if duplicate { source.set(3,{key:4,text:"",}) }
      assert_true(host.tick())
      assert_true(host.edit(Scroll(0)) && host.tick())
      let resumed = host.editor_at(1).unwrap()
      assert_true(resumed.key == 2 && resumed.tag != tag && resumed.edit == blur)
      assert_true(host.close() && host.is_drained())
    }
  }
  assert_eq(leaks,0)
}

///|
test "window following a refused source and an accepted event" {
  let mut failures = 0
  for mode in [0,1,2,3] {
    for action in [0,1,2,3,4,5,6,7,8] {
      let app = mount(rt => editor_fixture_root(rt,32),17,320,120,2).unwrap()
      let host = Memory::new(app, (_,_) => abort("measure"))
      let list = app.editors.unwrap()
      let source = list.source
      assert_true(host.tick() && editor_fixture_action(app,90))
      let tag = list.rows[1].tag
      let event = EditorEvent::Snapshot(tag,b_snapshot(2))
      if mode < 2 {
        assert_true(host.edit(event) && host.tick())
        assert_true(host.edit(Scroll(482.5)) && host.tick() && editor_fixture_action(app,90))
      }
      let duplicate = EditorItem::{key:2,text:"",}
      let all = source.peek_array()
      all[3] = duplicate
      match action {
        0 => ()
        1 => source.set(3,duplicate)
        2 => ignore(source.splice(3,1,inserted=[duplicate]))
        3 => source.replace_data(all)
        4 => app.rt.batch(() => { source.clear(); source.push_all(all) })
        5 => assert_true(app.editor_branch(Some(duplicate)))
        6 => source.set(3,{key:0,text:"",})
        7 => source.set(3,{key:4,text:Array::make(257,"a").join(""),})
        _ => {
          window_fixture(list).sizes[4] = (0,48.5)
          source.set(3,{key:4,text:"",})
        }
      }
      match mode {
        0 => assert_true(host.edit(Snapshot(tag,{..b_snapshot(4),focused:false,})))
        1 => assert_true(host.edit(Snapshot(tag,{..b_snapshot(4),focused:true,})))
        2 => assert_true(host.edit(Scroll(482.5)))
        _ => assert_true(host.edit(event) && host.edit(Scroll(482.5)))
      }
      assert_eq(host.tick(), action==0)
      for _ in 0..<3 { assert_true(host.tick()) }
      let keys = list.rows.map(r => r.key)
      let active = mode==1 || mode==3
      let expected = if active { [2,10,11,12,13,14] } else { [10,11,12,13,14] }
      let actual = host.order.map(t => host.editors[t].key)
      let first = app.stat(40)
      let live = host.editors.contains(tag)
      let late = host.edit(Snapshot(tag,{..b_snapshot(4),text:"旧",version:99,}))
      let pass = keys==expected && actual==expected && first==11 && live==active && late==active
      println("matrix mode=\{mode} action=\{action} keys=\{keys.map(k=>k.to_string()).join(",")} actual=\{actual.map(k=>k.to_string()).join(",")} first=\{first} late=\{late} pass=\{pass}")
      if !pass { failures+=1 }
      assert_true(host.close() && host.is_drained())
    }
  }
  assert_eq(failures,0)
}
