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

///|
test "four-upstream contract: delta Scoped*, layout ShapedTextId pool seam, locus validate_frame_view, headless FenwickSizes/SpanMaxTree" {
  // 1. @delta ScopedAction / ScopedCallback / ScopedCell lifecycle & DISPOSING rejection
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let hits : Array[Int32] = []
  let action = @delta.ScopedAction::new(rt, () => hits.push(1), owner=scope)
  let cb : @delta.ScopedCallback[Int32, Int32] = @delta.ScopedCallback::new(
    rt,
    x => x + 10,
    owner=scope,
  )
  let cell = @delta.ScopedCell::new(rt, "hello", owner=scope)
  assert_true(action.is_alive())
  assert_true(cb.is_alive())
  assert_true(cell.is_alive())
  assert_true(action.run())
  assert_eq(hits, [1])
  assert_eq(cb.call(5), Some(15))
  assert_eq(cell.get(), Some("hello"))
  assert_true(cell.set("world"))
  assert_eq(cell.get(), Some("world"))

  let child = rt.try_create_child_scope(owner=scope).unwrap()
  let rejected_during_dispose : Array[Bool] = []
  child.on_cleanup(() => {
    let late = @delta.ScopedAction::new(rt, () => hits.push(99), owner=scope)
    rejected_during_dispose.push(late.is_alive())
  })
  scope.dispose()
  assert_eq(rejected_during_dispose, [false])
  assert_false(action.is_alive())
  assert_false(cb.is_alive())
  assert_false(cell.is_alive())
  assert_false(action.run())
  assert_eq(cb.call(5), None)
  assert_eq(cell.get(), None)
  assert_false(cell.set("after-dispose"))
  assert_eq(hits, [1])
  assert_true(rt.diagnostics().is_clean())

  // 2. @layout.ShapedTextId::{from_pool_index, to_pool_index} -> @locus seam
  let min_id = @layout.ShapedTextId::from_pool_index(1)
  let max_id = @layout.ShapedTextId::from_pool_index(2147483647)
  let zero_id = @layout.ShapedTextId::from_pool_index(0)
  let neg_id = @layout.ShapedTextId::from_pool_index(-7)
  let over_id = @layout.ShapedTextId::from_u64(2147483648UL)
  assert_eq(min_id.to_pool_index(), Some(1))
  assert_eq(max_id.to_pool_index(), Some(2147483647))
  assert_eq(zero_id.to_pool_index(), None)
  assert_eq(neg_id.to_pool_index(), None)
  assert_eq(over_id.to_pool_index(), None)
  assert_true(min_id.is_locus_compatible())
  assert_true(max_id.is_locus_compatible())
  assert_true(zero_id.is_locus_compatible())
  assert_false(over_id.is_locus_compatible())

  // 3. @locus.validate_frame_view zero-allocation validation (positive & negative mutations)
  let scene = @locus.scene_graph(rt)
  let node = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  assert_true(scene.append_child(scene.root(), node))
  assert_true(scene.set_rect(node, @locus.Rect::new(0.0, 0.0, 80.0, 20.0)))
  assert_true(
    scene.set_shaped_text(
      node,
      @locus.ShapedTextId::from_raw(min_id.to_pool_index().unwrap()),
    ),
  )
  let wire = @locus.render_frame_wire(
    scene,
    viewport=@locus.Rect::new(0.0, 0.0, 100.0, 100.0),
  )
  let decoded = @locus.decode_frame(wire).unwrap()
  assert_eq(@locus.validate_frame_view(wire[:]), Ok(decoded.ops().length()))
  assert_true(
    @locus.validate_frame_view(wire[:8])
    is Err(@locus.WireError::TruncatedHeader),
  )
  // Corrupt header byte_length (bytes 16..19) while keeping 8-byte alignment.
  let bad_len = FixedArray::makei(wire.length(), i => wire[i])
  bad_len[16] = b'\x18'
  bad_len[17] = b'\x00'
  bad_len[18] = b'\x00'
  bad_len[19] = b'\x00'
  let bad_len_bytes = Bytes::from_array(bad_len)
  assert_true(
    @locus.validate_frame_view(bad_len_bytes[:])
    is Err(@locus.WireError::LengthMismatch(expected=24, actual=_)),
  )
  // Corrupt magic (byte 0).
  let bad_magic = FixedArray::makei(wire.length(), i => wire[i])
  bad_magic[0] = b'\x00'
  let bad_magic_bytes = Bytes::from_array(bad_magic)
  assert_true(
    @locus.validate_frame_view(bad_magic_bytes[:])
    is Err(@locus.WireError::InvalidMagic(_)),
  )
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())

  // 4. @headless.FenwickSizes, SpanMaxTree & validate_reorder_info
  let fenwick = @headless.FenwickSizes::from_sizes([40.0, 80.0, 60.0])
  assert_eq(fenwick.total_size(), 180.0)
  assert_eq(fenwick.offset_of(0), 0.0)
  assert_eq(fenwick.offset_of(1), 40.0)
  assert_eq(fenwick.offset_of(2), 120.0)
  assert_eq(fenwick.index_at_offset(0.0), 0)
  assert_eq(fenwick.index_at_offset(39.9), 0)
  assert_eq(fenwick.index_at_offset(40.0), 1)
  assert_eq(fenwick.index_at_offset(120.0), 2)
  assert_true(fenwick.set_size(1, 100.0))
  assert_false(fenwick.set_size(1, 100.0))
  assert_eq(fenwick.size_at(1), Some(100.0))
  assert_eq(fenwick.total_size(), 200.0)

  let max_tree = @headless.SpanMaxTree::from_spans([120.0, 640.0, 300.0, 200.0])
  assert_eq(max_tree.query_max(0, 4), 640.0)
  assert_eq(max_tree.query_max(2, 4), 300.0)
  assert_true(max_tree.set_span(1, 180.0))
  assert_eq(max_tree.query_max(0, 4), 300.0)

  assert_eq(
    @headless.validate_reorder_info(@delta.ReorderInfo::from_swap(0, 2, 1), 4),
    Ok(()),
  )
  assert_true(
    @headless.validate_reorder_info(@delta.ReorderInfo::from_swap(0, 3, 2), 4)
    is Err(_),
  )
  assert_true(
    @headless.validate_reorder_info(
      @delta.ReorderInfo::from_moves(
        Swap,
        [(0, 1), (1, 0)],
        start=0,
        new_start=1,
        limit=2,
      ),
      4,
    )
    is Err(_),
  )
  assert_true(
    @headless.validate_reorder_info(
      @delta.ReorderInfo::from_moves(Reorder, [(0, 2), (1, 2)]),
      4,
    )
    is Err(_),
  )
}
