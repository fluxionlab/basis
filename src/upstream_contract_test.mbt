///|
/// Both identical rows refer to a single paragraph in the host's resource pool.
/// Recording a tree's release must leave the paragraph available to the scene.
priv struct SharedParagraph {
  releases : Array[UInt64]
}

///|
impl @layout.TextMeasurer for SharedParagraph with fn measure(
  _self,
  _text,
  _style,
  _width,
  _height,
) {
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(12.0, 12.0),
    first_baseline=10.0,
    last_baseline=10.0,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(42UL),
  )
}

///|
impl @layout.TextMeasurer for SharedParagraph with fn release(self, id) {
  self.releases.push(id.to_u64())
}

///|
/// The fixture maps only tagged leaf nodes. Untagged containers stay in layout.
fn apply_text_rows(
  tree : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  wire : Bytes,
) -> Unit raise {
  for patch in @layout.decode_patches(wire) {
    if patch.user_tag() == 0UL {
      continue
    }
    match patch {
      Upsert(user_tag~, frame~, ..) => {
        let rect = frame.rect()
        let raw = frame.shaped_text_id().to_u64()
        assert_true(
          scene.set_visible(@locus.SceneNodeId::from_u64(user_tag), true),
        )
        assert_true(raw > 0UL && raw <= 2147483647UL)
        assert_true(
          scene.apply_layout_by_user_tag(
            user_tag,
            @locus.Rect::new(rect.x(), rect.y(), rect.width(), rect.height()),
            first_baseline=frame.first_baseline(),
            shaped_text=@locus.ShapedTextId::from_raw(raw.to_int()),
          ),
        )
      }
      Remove(node_id~, user_tag~) => {
        let target = @locus.SceneNodeId::from_u64(user_tag)
        if tree.is_alive(node_id) {
          // A hidden row keeps its identity. Explicitly clear the old paragraph.
          assert_true(scene.set_visible(target, false))
          assert_true(
            scene.set_shaped_text(target, @locus.ShapedTextId::none()),
          )
        } else {
          assert_true(scene.remove_node(target))
        }
      }
    }
  }
}

///|
test "wire handoff keeps a shared paragraph alive through the last scene update" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let root = tree.create_node(style=@layout.flex_column())
  let visual = @locus.NodeVisual::from_text_run(
    @locus.TextRunVisual::new(@locus.Color::black()),
  )
  let a = scene.create_node(visual~)
  let b = scene.create_node(visual~)
  assert_true(scene.append_child(scene.root(), a))
  assert_true(scene.append_child(scene.root(), b))
  let first = tree.create_text_node("x", user_tag=a.to_u64())
  let last = tree.create_text_node("x", user_tag=b.to_u64())
  assert_true(tree.set_children(root, [first, last]))
  let measurer = SharedParagraph::{ releases: [], }
  let id = @locus.ShapedTextId::from_raw(42)
  let space = @layout.AvailableSpace::definite(100.0)
  let viewport = @locus.Rect::new(0.0, 0.0, 100.0, 100.0)
  let (_, mount) = tree.compute_wire(root, space, space, measurer)
  apply_text_rows(tree, scene, mount)
  assert_eq(scene.shaped_text(a), Some(id))
  assert_eq(scene.shaped_text(b), Some(id))
  assert_eq(scene.diagnostics().active_shaped_texts, 1)
  ignore(@locus.render_frame_wire(scene, viewport~))

  assert_true(tree.remove_node(first))
  let (_, partial) = tree.compute_wire(root, space, space, measurer)
  apply_text_rows(tree, scene, partial)
  assert_eq(measurer.releases, [])
  assert_eq(scene.drain_retired_shaped_texts(), [])
  let live = @locus.decode_frame(@locus.render_frame_wire(scene, viewport~)).unwrap()
  assert_true(
    live
    .ops()
    .any(op => {
      match op {
        DrawTextRun(shaped_text~, ..) => shaped_text == id
        _ => false
      }
    }),
  )

  assert_true(tree.remove_node(last))
  let (_, finish) = tree.compute_wire(root, space, space, measurer)
  assert_eq(measurer.releases, [42UL])
  assert_eq(scene.shaped_text(b), Some(id))
  apply_text_rows(tree, scene, finish)
  let clear = @locus.decode_frame(@locus.render_frame_wire(scene, viewport~)).unwrap()
  assert_false(clear.has_ops())
  assert_true(clear.has_damage())
  assert_false(clear.is_noop())
  assert_eq(scene.diagnostics().active_shaped_texts, 0)
  assert_eq(scene.diagnostics().pending_retired_shaped_texts, 1)
  assert_eq(scene.drain_retired_shaped_texts(), [id])
  assert_eq(scene.drain_retired_shaped_texts(), [])
  assert_true(tree.remove_node(root))
  assert_eq(tree.release_retired_shaped_texts(measurer), 0)
  scene.dispose()
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
}

///|
test "changing only the scene generation rebinds a cached layout frame" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let stale = scene.create_node()
  let root = tree.create_node(style=@layout.flex_column())
  let leaf = tree.create_text_node("x", user_tag=stale.to_u64())
  assert_true(tree.append_child(root, leaf))
  let measurer = SharedParagraph::{ releases: [], }
  let space = @layout.AvailableSpace::definite(100.0)
  let (_, mount) = tree.compute_wire(root, space, space, measurer)
  apply_text_rows(tree, scene, mount)
  assert_true(scene.remove_node(stale))
  let target = scene.create_node()
  assert_eq(stale.index(), target.index())
  assert_true(stale.gen() != target.gen())
  assert_false(
    scene.apply_layout_by_user_tag(stale.to_u64(), @locus.Rect::empty()),
  )
  assert_true(tree.set_user_tag(leaf, target.to_u64()))
  assert_false(tree.is_dirty(leaf))
  let (change, wire) = tree.compute_wire(root, space, space, measurer)
  assert_eq(change.stats.emitted_upserts, 1)
  assert_eq(change.stats.text_measure_calls, 0)
  apply_text_rows(tree, scene, wire)
  assert_eq(scene.shaped_text(target), Some(@locus.ShapedTextId::from_raw(42)))
  assert_eq(scene.drain_retired_shaped_texts(), [])
  assert_true(tree.remove_node(leaf))
  let (_, gone) = tree.compute_wire(root, space, space, measurer)
  apply_text_rows(tree, scene, gone)
  assert_false(scene.contains(target))
  assert_eq(scene.drain_retired_shaped_texts(), [
    @locus.ShapedTextId::from_raw(42),
  ])
  assert_eq(measurer.releases, [42UL])
  assert_true(tree.remove_node(root))
  scene.dispose()
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
}

///|
test "layout, scene and input reject an owner being disposed by a common parent" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let parent = rt.create_scope()
  let owner = parent.with_scope(() => rt.create_scope())
  let sibling = parent.with_scope(() => rt.create_scope())
  let accepted : Array[Bool] = []
  sibling.on_cleanup(() => {
    accepted.push(tree.create_node(owner~).is_valid())
    accepted.push(scene.create_node(scope=owner).is_valid())
    accepted.push(scene.bind_visible(scene.root(), () => true, scope=owner))
    accepted.push(
      router.on(scene.root(), Down, _ => (), scope=owner).is_valid(),
    )
  })
  let before = rt.diagnostics().created_scopes
  parent.dispose()
  assert_eq(accepted, [false, false, false, false])
  assert_eq(rt.diagnostics().created_scopes, before)
  assert_true(rt.diagnostics().is_clean() && tree.diagnostics().is_clean())
  assert_true(
    scene.diagnostics().is_strictly_clean() &&
    router.diagnostics().is_strictly_clean(),
  )
  router.dispose()
  scene.dispose()
}

///|
test "hiding and showing an owned row keeps its identity and rearms its text" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let owner = rt.create_scope()
  let row = scene.create_node(scope=owner)
  let root = tree.create_node(style=@layout.flex_column(), owner~)
  let leaf = tree.create_text_node("x", user_tag=row.to_u64(), owner~)
  assert_true(tree.append_child(root, leaf))
  let m = SharedParagraph::{ releases: [], }
  let space = @layout.AvailableSpace::definite(100.0)
  let update = fn() raise {
    let (_, wire) = tree.compute_wire(root, space, space, m)
    apply_text_rows(tree, scene, wire)
  }
  update()
  let id = @locus.ShapedTextId::from_raw(42)
  // A font refresh can resolve to the same paragraph in the same pool.
  assert_true(tree.invalidate_text_measurement(leaf))
  let (refresh, wire) = tree.compute_wire(root, space, space, m)
  assert_true(refresh.stats.text_measure_calls > 0)
  apply_text_rows(tree, scene, wire)
  assert_eq(scene.shaped_text(row), Some(id))
  assert_eq(m.releases, [])
  assert_eq(scene.drain_retired_shaped_texts(), [])
  let style = tree.style(leaf).unwrap()
  assert_true(tree.set_style(leaf, style.with_display(@layout.Display::None)))
  update()
  assert_true(tree.is_alive(leaf))
  assert_eq(scene.visible(row), Some(false))
  assert_eq(scene.drain_retired_shaped_texts(), [id])
  assert_eq(m.releases, [42UL])
  assert_true(tree.set_style(leaf, style))
  update()
  assert_eq(scene.visible(row), Some(true))
  assert_eq(scene.shaped_text(row), Some(id))
  owner.dispose()
  // The host may shut down without another compute or render.
  assert_eq(tree.release_retired_shaped_texts(m), 1)
  assert_eq(m.releases, [42UL, 42UL])
  assert_eq(scene.drain_retired_shaped_texts(), [id])
  assert_false(scene.contains(row))
  scene.dispose()
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
}

///|
test "queued list insertions attach layout, scene and input to the row owner" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let parent = rt.create_scope()
  let scheduler = @delta.QueueScheduler::new()
  let items = parent.with_scope(() => @delta.rx_list_empty(rt))
  let rows : Array[@delta.OwnerScope] = []
  parent.with_scope(() => {
    ignore(
      items.on_change(scheduler~, _ => {
        if rt.try_create_child_scope(owner=parent) is Some(row) {
          rows.push(row)
          let node = scene.create_node(scope=row)
          ignore(tree.create_node(owner=row, user_tag=node.to_u64()))
          ignore(router.on(node, Down, _ => (), scope=row))
        }
      }),
    )
  })
  for key in [1, 2] {
    items.push(key)
    scheduler.flush()
  }
  assert_eq(rows.length(), 2)
  assert_eq(tree.node_count(), 2)
  assert_eq(scene.diagnostics().active_nodes, 2)
  assert_eq(router.diagnostics().active_listeners, 2)
  rows[0].dispose()
  assert_eq(tree.node_count(), 1)
  assert_eq(scene.diagnostics().active_nodes, 1)
  assert_eq(router.diagnostics().active_listeners, 1)
  items.push(3)
  parent.dispose()
  scheduler.flush()
  assert_eq(rows.length(), 2)
  assert_true(tree.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
  router.dispose()
  scene.dispose()
}

///|
test "A to B to A cancels the first pending scene retirement before drain" {
  let rt = @delta.Runtime::new()
  let scene = @locus.scene_graph(rt)
  let node = scene.create_node()
  let a = @locus.ShapedTextId::from_raw(1)
  let b = @locus.ShapedTextId::from_raw(2147483647)
  assert_true(scene.set_shaped_text(node, a))
  assert_true(scene.set_shaped_text(node, b))
  assert_eq(scene.diagnostics().pending_retired_shaped_texts, 1)
  assert_true(scene.set_shaped_text(node, a))
  assert_eq(scene.shaped_text(node), Some(a))
  assert_eq(scene.drain_retired_shaped_texts(), [b])
  scene.dispose()
  assert_eq(scene.drain_retired_shaped_texts(), [a])
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
