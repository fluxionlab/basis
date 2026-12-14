///|
test "editor physical boxes on density-only change" {
  let app = mount(rt => editor_fixture_root(rt, 0), 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let layouts = host.editor_layouts
  assert_true(host.resize(320, 120, 3) && host.tick())
  let diff = host.editor_layouts - layouts
  assert_true(host.close() && host.is_drained())
  assert_eq(diff, 4)
}
