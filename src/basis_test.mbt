///|
test "workspace smoke check linking @delta, @layout, and @locus" {
  let rt = @delta.Runtime::new()
  let engine = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let root = engine.create_node(style=@layout.flex_column(), user_tag=1UL)
    assert_true(engine.is_alive(root))
    let canvas_node = scene.create_node()
    assert_true(scene.contains(canvas_node))
  })
  scope.dispose()
  scene.dispose()
  assert_eq(@basis.version(), "0.1.0")
  assert_true(engine.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
