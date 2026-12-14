///|
test "untouched B after rejected duplicate then C-only repair" {
  let mut failed = 0
  for kind in 0..<5 {
    let app = mount(editor, 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let list = app.editors.unwrap()
    let source = list.source
    let branch = kind == 3
    if branch { assert_true(app.editor_branch(Some({key:90,text:"",}))) }
    assert_true(host.tick())
    let index = if branch {3} else {1}
    let b = host.editor_at(index).unwrap()
    assert_true(host.edit(Snapshot(b.tag, b_snapshot(1))))
    assert_true(host.tick())
    assert_true(host.edit(Snapshot(b.tag, b_snapshot(2))))
    assert_true(host.tick())
    let all = source.peek_array()
    let same : EditorItem = {key:b.key, text:b.edit.text,}
    match kind {
      0 => source.set(1,same)
      1 => source.replace_data([all[0],same,all[2]])
      2 => ignore(source.splice(1,1,inserted=[same]))
      3 => assert_true(app.editor_branch(Some(same)))
      _ => {source.clear(); source.push_all([all[0],same,all[2]])}
    }
    source.set(2,all[0])
    assert_true(host.edit(Snapshot(b.tag,b_snapshot(4))))
    assert_false(host.tick())
    assert_true(list.rows[index].bound.val == b_snapshot(4) && b.edit == b_snapshot(4))
    let writes = host.editor_writes
    source.set(2,all[2])
    assert_true(host.tick())
    assert_true(host.tick())
    assert_true(physical_equal(b,host.editor_at(index).unwrap()))
    let observed = list.rows[index].bound.val
    println("kind=\{kind} tag=\{b.tag} expected=你 business=\{observed.text} control=\{b.edit.text} version=\{b.edit.version} writes=\{host.editor_writes-writes}")
    if observed != b_snapshot(4) || b.edit != b_snapshot(4) || writes != host.editor_writes { failed += 1 }
    assert_true(host.close() && host.is_drained())
  }
  assert_eq(failed,0)
}
