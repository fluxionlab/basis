///|
priv struct CanvasControllerBinding {
  core : UiCore
  record : CanvasRecord
}

///|
/// Lightweight controller handle for reading/mutating a mounted `canvas_view`.
/// Automatically unlinks in `OwnerScope::on_cleanup` to prevent Perceus RC cycles.
pub struct CanvasController {
  priv binding : Ref[CanvasControllerBinding?]
}

///|
pub fn CanvasController::new() -> CanvasController {
  { binding: Ref(None), }
}

///|
pub fn CanvasController::is_mounted(self : CanvasController) -> Bool {
  self.binding.val is Some(_)
}

///|
pub fn CanvasController::view_handle(self : CanvasController) -> ViewHandle {
  match self.binding.val {
    Some(b) => { id: b.record.view_id, }
    None => ViewHandle::invalid()
  }
}

///|
pub fn CanvasController::scene(self : CanvasController) -> @locus.SceneGraph? {
  match self.binding.val {
    Some(b) => Some(b.record.scene)
    None => None
  }
}

///|
pub fn CanvasController::router(
  self : CanvasController,
) -> @locus.PointerRouter? {
  match self.binding.val {
    Some(b) => Some(b.record.router)
    None => None
  }
}

///|
pub fn CanvasController::mark_dirty(self : CanvasController) -> Unit {
  match self.binding.val {
    Some(b) if !b.record.detached && !b.core.disposed => {
      b.record.dirty = true
      b.core.dirty_canvases[b.record.view_id] = ()
      b.core.notify_dirty_outside_flush()
    }
    _ => ()
  }
}

///|
pub fn CanvasController::request_full_redraw(self : CanvasController) -> Unit {
  match self.binding.val {
    Some(b) if !b.record.detached && !b.core.disposed => {
      b.record.pending_full_redraw = true
      b.record.dirty = true
      b.record.scene.mark_full_viewport_dirty()
      b.core.dirty_canvases[b.record.view_id] = ()
      b.core.notify_dirty_outside_flush()
    }
    _ => ()
  }
}

///|
pub fn CanvasController::set_a11y_nodes(
  self : CanvasController,
  nodes : Array[@ui_wire.WireCanvasA11yNode],
) -> Unit {
  match self.binding.val {
    Some(b) if !b.record.detached && !b.core.disposed => {
      b.record.a11y_nodes = nodes.copy()
      b.record.dirty = true
      b.core.dirty_canvases[b.record.view_id] = ()
      b.core.notify_dirty_outside_flush()
    }
    _ => ()
  }
}

///|
pub fn CanvasController::stats(self : CanvasController) -> CanvasStats? {
  match self.binding.val {
    Some(b) => Some(b.record.to_stats())
    None => None
  }
}

///|
/// Synchronous pointer arbitration context passed to `canvas_view(..).on_pointer(...)`.
pub struct CanvasPointerContext {
  priv core : UiCore
  priv canvas : CanvasRecord
  priv pointer_id : Int32
  priv kind : CanvasPointerKind
  priv x : Double
  priv y : Double
  priv dispatch : @locus.DispatchResult
  priv mut consumed : Bool
}

///|
pub fn CanvasPointerContext::scene(
  self : CanvasPointerContext,
) -> @locus.SceneGraph {
  self.canvas.scene
}

///|
pub fn CanvasPointerContext::router(
  self : CanvasPointerContext,
) -> @locus.PointerRouter {
  self.canvas.router
}

///|
pub fn CanvasPointerContext::pointer_id(self : CanvasPointerContext) -> Int32 {
  self.pointer_id
}

///|
pub fn CanvasPointerContext::kind(
  self : CanvasPointerContext,
) -> CanvasPointerKind {
  self.kind
}

///|
pub fn CanvasPointerContext::x(self : CanvasPointerContext) -> Double {
  self.x
}

///|
pub fn CanvasPointerContext::y(self : CanvasPointerContext) -> Double {
  self.y
}

///|
pub fn CanvasPointerContext::dispatch(
  self : CanvasPointerContext,
) -> @locus.DispatchResult {
  self.dispatch
}

///|
pub fn CanvasPointerContext::captured_node(
  self : CanvasPointerContext,
) -> @locus.SceneNodeId? {
  self.canvas.router.captured_node(self.pointer_id)
}

///|
pub fn CanvasPointerContext::set_pointer_capture(
  self : CanvasPointerContext,
  node : @locus.SceneNodeId,
) -> Bool {
  let ok = self.canvas.router.set_pointer_capture(self.pointer_id, node)
  if ok {
    self.consumed = true
    self.canvas.prevent_parent_pointers[self.pointer_id] = ()
  }
  ok
}

///|
pub fn CanvasPointerContext::release_pointer_capture(
  self : CanvasPointerContext,
) -> Bool {
  self.canvas.router.release_pointer_capture(self.pointer_id)
}

///|
pub fn CanvasPointerContext::consume(self : CanvasPointerContext) -> Unit {
  self.consumed = true
}

///|
pub fn CanvasPointerContext::prevent_parent_scroll(
  self : CanvasPointerContext,
) -> Unit {
  self.consumed = true
  self.canvas.prevent_parent_pointers[self.pointer_id] = ()
}

///|
pub fn CanvasPointerContext::allow_parent_scroll(
  self : CanvasPointerContext,
) -> Unit {
  self.canvas.prevent_parent_pointers.remove(self.pointer_id)
}

///|
pub fn CanvasPointerContext::mark_dirty(self : CanvasPointerContext) -> Unit {
  self.canvas.dirty = true
  self.core.dirty_canvases[self.canvas.view_id] = ()
  self.core.notify_dirty_outside_flush()
}

///|
pub fn CanvasPointerContext::set_a11y_nodes(
  self : CanvasPointerContext,
  nodes : Array[@ui_wire.WireCanvasA11yNode],
) -> Unit {
  self.canvas.a11y_nodes = nodes.copy()
  self.canvas.dirty = true
  self.core.dirty_canvases[self.canvas.view_id] = ()
  self.core.notify_dirty_outside_flush()
}

///|
/// Context passed to `canvas_view(..).on_prepare(...)` during `UiApp::flush`
/// immediately before `@locus` display list encoding.
pub struct CanvasPrepareContext {
  priv core : UiCore
  priv canvas : CanvasRecord
  priv measurer : &@layout.TextMeasurer
  priv logical_width : Double
  priv logical_height : Double
  priv scale : Double
  priv is_reconnect_resync : Bool
  priv is_full_redraw : Bool
}

///|
pub fn CanvasPrepareContext::scene(
  self : CanvasPrepareContext,
) -> @locus.SceneGraph {
  self.canvas.scene
}

///|
pub fn CanvasPrepareContext::router(
  self : CanvasPrepareContext,
) -> @locus.PointerRouter {
  self.canvas.router
}

///|
pub fn CanvasPrepareContext::logical_width(
  self : CanvasPrepareContext,
) -> Double {
  self.logical_width
}

///|
pub fn CanvasPrepareContext::logical_height(
  self : CanvasPrepareContext,
) -> Double {
  self.logical_height
}

///|
pub fn CanvasPrepareContext::scale(self : CanvasPrepareContext) -> Double {
  self.scale
}

///|
pub fn CanvasPrepareContext::font_scale(self : CanvasPrepareContext) -> Double {
  self.core.font_scale_val
}

///|
pub fn CanvasPrepareContext::is_reconnect_resync(
  self : CanvasPrepareContext,
) -> Bool {
  self.is_reconnect_resync
}

///|
pub fn CanvasPrepareContext::is_full_redraw(
  self : CanvasPrepareContext,
) -> Bool {
  self.is_full_redraw
}

///|
/// Measures `text` via the host `TextMeasurer` (creating a Party 1 `canvas_layout_held`
/// handle owned by this canvas) and attaches the resulting `ShapedTextId` to `node`.
pub fn CanvasPrepareContext::measure_and_attach_text(
  self : CanvasPrepareContext,
  node : @locus.SceneNodeId,
  text : String,
  style~ : @layout.TextStyle = @layout.TextStyle::default(),
  max_width? : Double,
) -> Int32 {
  guard self.canvas.scene.contains(node) else { return 0 }
  let avail_w = match max_width {
    Some(w) if is_finite_f64(w) && w > 0.0 =>
      @layout.AvailableSpace::definite(w)
    _ => @layout.AvailableSpace::max_content()
  }
  let res = self.measurer.measure(
    text,
    style,
    avail_w,
    @layout.AvailableSpace::max_content(),
  )
  guard res.shaped_text_id().to_pool_index() is Some(raw) else { return 0 }
  self.canvas.canvas_layout_held[raw] = ()
  self.canvas.tracked_text_nodes[node] = ()
  ignore(
    self.canvas.scene.set_shaped_text(node, @locus.ShapedTextId::from_raw(raw)),
  )
  raw
}

///|
/// Attaches a `@layout`-owned `ShapedTextId` from `text_view` to `node` WITHOUT
/// claiming Party 1 ownership (Party 1 remains exclusively owned by `@layout`).
pub fn CanvasPrepareContext::attach_shared_layout_text(
  self : CanvasPrepareContext,
  node : @locus.SceneNodeId,
  text_view : ViewHandle,
) -> Int32 {
  guard self.canvas.scene.contains(node) else { return 0 }
  let vid = text_view.view_id()
  guard vid > 0 else { return 0 }
  match self.core.views.get(vid) {
    Some(v) if v.text_layout_node.is_valid() =>
      match self.core.engine.committed_frame(v.text_layout_node) {
        Some(frame) => {
          guard frame.shaped_text_id().to_pool_index() is Some(raw) else {
            return 0
          }
          self.canvas.tracked_text_nodes[node] = ()
          ignore(
            self.canvas.scene.set_shaped_text(
              node,
              @locus.ShapedTextId::from_raw(raw),
            ),
          )
          raw
        }
        None => 0
      }
    _ => 0
  }
}

///|
/// Clears any `ShapedTextId` bound to `node`.
pub fn CanvasPrepareContext::clear_node_text(
  self : CanvasPrepareContext,
  node : @locus.SceneNodeId,
) -> Unit {
  ignore(self.canvas.scene.set_shaped_text(node, @locus.ShapedTextId::none()))
}

///|
pub fn CanvasPrepareContext::set_a11y_nodes(
  self : CanvasPrepareContext,
  nodes : Array[@ui_wire.WireCanvasA11yNode],
) -> Unit {
  self.canvas.a11y_nodes = nodes.copy()
}

///|
priv struct CanvasRecord {
  view_id : Int32
  owner : @delta.OwnerScope
  scene : @locus.SceneGraph
  router : @locus.PointerRouter
  encoder : @locus.WireEncoder
  active_pointers : Map[Int32, @locus.Vec2]
  prevent_parent_pointers : Map[Int32, Unit]
  canvas_layout_held : Map[Int32, Unit]
  tracked_text_nodes : Map[@locus.SceneNodeId, Unit]
  mut a11y_nodes : Array[@ui_wire.WireCanvasA11yNode]
  mut a11y_effect : @delta.EffectHandle?
  mut on_prepare_slot : @delta.ScopedCallback[CanvasPrepareContext, Unit]?
  mut on_pointer_slot : @delta.ScopedCallback[CanvasPointerContext, Unit]?
  mut on_a11y_action_slot : @delta.ScopedCallback[
    (Int32, @ui_wire.CanvasA11yActionKind),
    Unit,
  ]?
  mut controller_binding_ref : Ref[CanvasControllerBinding?]?
  mut last_logical_w : Double
  mut last_logical_h : Double
  mut last_scale : Double
  mut pending_full_redraw : Bool
  mut needs_resync_text : Bool
  mut dirty : Bool
  mut detached : Bool
  mut frames_emitted : Int32
  mut noop_skips : Int32
  mut empty_ops_clears : Int32
  mut full_redraws : Int32
  mut backing_lost_count : Int32
  mut pointer_calls : Int32
}

///|
fn CanvasRecord::to_stats(self : CanvasRecord) -> CanvasStats {
  let sd = self.scene.diagnostics()
  let rd = self.router.diagnostics()
  {
    frames_emitted: self.frames_emitted,
    noop_skips: self.noop_skips,
    empty_ops_clears: self.empty_ops_clears,
    full_redraws: self.full_redraws,
    backing_lost_count: self.backing_lost_count,
    pointer_calls: self.pointer_calls,
    active_pointers: rd.active_pointers,
    active_captures: rd.active_captures,
    prevent_parent_pointers: self.prevent_parent_pointers.length(),
    active_scene_nodes: sd.active_nodes,
    active_shaped_texts: sd.active_shaped_texts,
    pending_retired_shaped_texts: sd.pending_retired_shaped_texts,
    canvas_layout_held_texts: self.canvas_layout_held.length(),
    a11y_node_count: self.a11y_nodes.length(),
  }
}

///|
fn collect_scene_active_text_ids_rec(
  scene : @locus.SceneGraph,
  node : @locus.SceneNodeId,
  seen : Map[Int32, Unit],
  out : Array[Int32],
) -> Unit {
  match scene.shaped_text(node) {
    Some(st) => {
      let raw = st.to_raw()
      if raw > 0 && raw <= @ui_wire.MAX_SHAPED_TEXT_ID && !seen.contains(raw) {
        seen[raw] = ()
        out.push(raw)
      }
    }
    None => ()
  }
  for child in scene.children(node) {
    collect_scene_active_text_ids_rec(scene, child, seen, out)
  }
}

///|
fn CanvasRecord::collect_active_text_ids(self : CanvasRecord) -> Array[Int32] {
  let seen : Map[Int32, Unit] = Map([])
  let out : Array[Int32] = []
  collect_scene_active_text_ids_rec(self.scene, self.scene.root(), seen, out)
  out.sort()
  out
}

///|
fn clear_scene_texts_rec(
  scene : @locus.SceneGraph,
  node : @locus.SceneNodeId,
) -> Unit {
  match scene.shaped_text(node) {
    Some(st) if st.to_raw() > 0 =>
      ignore(scene.set_shaped_text(node, @locus.ShapedTextId::none()))
    _ => ()
  }
  for child in scene.children(node) {
    clear_scene_texts_rec(scene, child)
  }
}

///|
fn CanvasRecord::drain_retired_into_core(
  self : CanvasRecord,
  core : UiCore,
) -> Unit {
  for st in self.scene.drain_retired_shaped_texts() {
    let raw = st.to_raw()
    if self.canvas_layout_held.contains(raw) {
      self.canvas_layout_held.remove(raw)
      core.pending_canvas_layout_releases.push(raw)
    }
  }
}

///|
fn CanvasRecord::cancel_all_pointers(self : CanvasRecord) -> Unit {
  let pids : Array[Int32] = []
  for pid, _ in self.active_pointers {
    pids.push(pid)
  }
  pids.sort()
  for pid in pids {
    let pos = self.active_pointers.get(pid).unwrap_or(@locus.Vec2::zero())
    ignore(
      self.router.dispatch(
        self.scene,
        @locus.PointerInput::new(
          @locus.PointerEventKind::Cancel,
          pos,
          pointer_id=pid,
        ),
      ),
    )
    ignore(self.router.release_pointer_capture(pid))
    ignore(self.router.pointer_leave_viewport(self.scene, pid))
    ignore(self.router.remove_pointer(pid))
    self.active_pointers.remove(pid)
    self.prevent_parent_pointers.remove(pid)
  }
  self.active_pointers.clear()
  self.prevent_parent_pointers.clear()
}

///|
/// Reconnect preparation for a surviving `canvas_view` (`D-04`, `B-02`):
/// 1. Cancel and remove all active pointers from the old host generation.
/// 2. Unbind all `ShapedTextId`s on scene nodes and drain retired IDs into `core.pending_canvas_layout_releases`.
/// 3. Mark canvas for text resync and full-viewport redraw on the new host.
fn CanvasRecord::prepare_for_reconnect(
  self : CanvasRecord,
  core : UiCore,
) -> Unit {
  self.cancel_all_pointers()
  clear_scene_texts_rec(self.scene, self.scene.root())
  for node, _ in self.tracked_text_nodes {
    if self.scene.contains(node) {
      ignore(self.scene.set_shaped_text(node, @locus.ShapedTextId::none()))
    }
  }
  self.tracked_text_nodes.clear()
  self.drain_retired_into_core(core)
  // Release any remaining canvas-owned Party 1 IDs (e.g. from detached nodes) against old_measurer.
  for raw, _ in self.canvas_layout_held {
    core.pending_canvas_layout_releases.push(raw)
  }
  self.canvas_layout_held.clear()
  self.needs_resync_text = true
  self.pending_full_redraw = true
  self.dirty = true
  self.scene.mark_full_viewport_dirty()
}

///|
fn CanvasRecord::route_pointer(
  self : CanvasRecord,
  core : UiCore,
  pointer_id : Int32,
  kind : CanvasPointerKind,
  x : Double,
  y : Double,
) -> Int32 {
  if self.detached || pointer_id < 0 || !is_finite_f64(x) || !is_finite_f64(y) {
    return -1
  }
  let locus_kind : @locus.PointerEventKind = match kind {
    Down => @locus.PointerEventKind::Down
    Move => @locus.PointerEventKind::Move
    Up => @locus.PointerEventKind::Up
    Cancel => @locus.PointerEventKind::Cancel
  }
  let is_down = kind == CanvasPointerKind::Down
  if is_down == self.active_pointers.contains(pointer_id) {
    return -1
  }
  let pos = @locus.Vec2::new(x, y)
  let had_capture = self.router.captured_node(pointer_id) is Some(_)
  let dispatch = self.router.dispatch(
    self.scene,
    @locus.PointerInput::new(locus_kind, pos, pointer_id~),
  )
  self.pointer_calls = self.pointer_calls + 1
  self.active_pointers[pointer_id] = pos
  let pctx : CanvasPointerContext = {
    core,
    canvas: self,
    pointer_id,
    kind,
    x,
    y,
    dispatch,
    consumed: had_capture || dispatch.propagation_stopped(),
  }
  match self.on_pointer_slot {
    Some(slot) => ignore(slot.call(pctx))
    None => ()
  }
  let is_captured_before_end = self.router.captured_node(pointer_id) is Some(_)
  if is_captured_before_end {
    pctx.consumed = true
    self.prevent_parent_pointers[pointer_id] = ()
  }
  match kind {
    Up | Cancel => {
      ignore(self.router.release_pointer_capture(pointer_id))
      ignore(self.router.pointer_leave_viewport(self.scene, pointer_id))
      ignore(self.router.remove_pointer(pointer_id))
      self.active_pointers.remove(pointer_id)
      self.prevent_parent_pointers.remove(pointer_id)
    }
    Down | Move => ()
  }
  let captured_now = self.router.captured_node(pointer_id) is Some(_)
  let prevent_parent = self.router.diagnostics().active_captures > 0 ||
    !self.prevent_parent_pointers.is_empty()
  if self.scene.is_dirty() {
    self.dirty = true
    core.dirty_canvases[self.view_id] = ()
  }
  (if pctx.consumed { @ui_wire.CANVAS_ARBITRATION_CONSUMED } else { 0 }) |
  (if captured_now { @ui_wire.CANVAS_ARBITRATION_CAPTURED } else { 0 }) |
  (if prevent_parent { @ui_wire.CANVAS_ARBITRATION_PREVENT_PARENT } else { 0 })
}

///|
fn UiCore::drain_pending_canvas_layout_releases(
  self : UiCore,
  measurer : &@layout.TextMeasurer,
) -> Unit {
  if self.pending_canvas_layout_releases.is_empty() {
    return
  }
  let batch = self.pending_canvas_layout_releases.copy()
  self.pending_canvas_layout_releases.clear()
  for raw in batch {
    if raw > 0 && raw <= @ui_wire.MAX_SHAPED_TEXT_ID {
      measurer.release(@layout.ShapedTextId::from_pool_index(raw))
    }
  }
}

///|
fn UiCore::detach_departing_subtree(
  self : UiCore,
  root_view_id : Int32,
) -> Unit {
  let ids : Array[Int32] = [root_view_id]
  self.collect_preorder(root_view_id, ids)
  for vid in ids {
    match self.canvases.get(vid) {
      Some(canvas) => {
        canvas.detached = true
        canvas.cancel_all_pointers()
        self.dirty_canvases.remove(vid)
      }
      None => ()
    }
    match self.nav_overlays.get(vid) {
      Some(overlay) => {
        overlay.detached = true
        overlay.active_tx = 0
        overlay.progress = 0.0
        self.dirty_nav_overlays.remove(vid)
      }
      None => ()
    }
  }
}

///|
fn UiCore::emit_canvas_ops_for_view(
  self : UiCore,
  vid : Int32,
  canvas : CanvasRecord,
  rect : @ui_wire.WireRect,
  measurer : &@layout.TextMeasurer,
  force_full : Bool,
  is_new_view : Bool,
  ops : Array[@ui_wire.DownlinkOp],
  out_active_texts : Map[Int32, Array[Int32]],
  out_a11y_nodes : Map[Int32, Array[@ui_wire.WireCanvasA11yNode]],
) -> Unit {
  let w = rect.width()
  let h = rect.height()
  let s = self.scale_val
  if w <= 0.0 || h <= 0.0 || s <= 0.0 {
    return
  }
  let geom_changed = w != canvas.last_logical_w ||
    h != canvas.last_logical_h ||
    s != canvas.last_scale
  let full_redraw = force_full ||
    is_new_view ||
    canvas.pending_full_redraw ||
    geom_changed
  if geom_changed {
    canvas.last_logical_w = w
    canvas.last_logical_h = h
    canvas.last_scale = s
  }
  match canvas.on_prepare_slot {
    Some(slot) if slot.is_alive() => {
      let pctx : CanvasPrepareContext = {
        core: self,
        canvas,
        measurer,
        logical_width: w,
        logical_height: h,
        scale: s,
        is_reconnect_resync: canvas.needs_resync_text,
        is_full_redraw: full_redraw,
      }
      ignore(slot.call(pctx))
    }
    _ => ()
  }
  // Collect any canvas-owned Party 1 texts retired during prepare (released only on frame accept!).
  canvas.drain_retired_into_core(self)
  if full_redraw {
    canvas.scene.mark_full_viewport_dirty()
  }
  let viewport = @locus.Rect::new(0.0, 0.0, w, h)
  let config = @locus.DisplayListConfig::with_pixel_snap(s)
  let df = @locus.render_frame(canvas.scene, viewport~, config~)
  let active_text_ids = canvas.collect_active_text_ids()
  let prev_text_ids = match self.confirmed.views.get(vid) {
    Some(cv) => cv.canvas_active_text_ids
    None => []
  }
  let texts_changed = is_new_view ||
    force_full ||
    active_text_ids != prev_text_ids
  if df.is_noop() && !full_redraw && !texts_changed {
    canvas.noop_skips = canvas.noop_skips + 1
  } else if df.is_noop() && !full_redraw && texts_changed {
    // Sync active_text_ids only (wire_len == 0).
    let wf = @ui_wire.WireCanvasFrame::new(
      full_redraw=false,
      logical_width=w,
      logical_height=h,
      scale=s,
      active_text_ids~,
      wire_bytes=Bytes::make(0, b'\x00'),
    )
    ops.push(@ui_wire.DownlinkOp::SetCanvasFrame(view_id=vid, frame=wf))
    canvas.frames_emitted = canvas.frames_emitted + 1
    out_active_texts[vid] = active_text_ids
  } else {
    let wire_bytes = canvas.encoder.encode(df)
    if df.has_damage() && !df.has_ops() {
      canvas.empty_ops_clears = canvas.empty_ops_clears + 1
    }
    if full_redraw {
      canvas.full_redraws = canvas.full_redraws + 1
    }
    let wf = @ui_wire.WireCanvasFrame::new(
      full_redraw~,
      logical_width=w,
      logical_height=h,
      scale=s,
      active_text_ids~,
      wire_bytes~,
    )
    ops.push(@ui_wire.DownlinkOp::SetCanvasFrame(view_id=vid, frame=wf))
    canvas.frames_emitted = canvas.frames_emitted + 1
    out_active_texts[vid] = active_text_ids
  }
  let prev_a11y = match self.confirmed.views.get(vid) {
    Some(cv) => cv.canvas_a11y_nodes
    None => []
  }
  let a11y_changed = is_new_view || force_full || canvas.a11y_nodes != prev_a11y
  if a11y_changed && (!canvas.a11y_nodes.is_empty() || !prev_a11y.is_empty()) {
    let copy = canvas.a11y_nodes.copy()
    ops.push(@ui_wire.DownlinkOp::SetCanvasA11yNodes(view_id=vid, nodes=copy))
    out_a11y_nodes[vid] = copy
  }
}

///|
/// Cascade (`..`) builder for arbitrarily nestable multi-instance `@locus` 2D vector canvases (`D-04`).
pub struct CanvasViewBuilder {
  priv core : UiCore
  priv record : ViewRecord?
  priv canvas : CanvasRecord?
}

///|
/// Creates a Run-Once embeddable `@locus` 2D vector canvas view with its own
/// isolated `@locus.SceneGraph`, `@locus.PointerRouter`, and `@locus.WireEncoder`.
pub fn canvas_view(ctx : ViewCtx) -> CanvasViewBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.BoxStyle::default()
        .with_size(@layout.px(256.0), @layout.px(160.0))
        .with_flex_shrink(0.0)
      let initial_style = if ctx.in_stack {
        default_style.with_position(@layout.Position::Absolute)
      } else {
        default_style
      }
      let layout_node = ctx.core.engine.create_node(
        style=initial_style,
        user_tag=vid.to_uint64(),
        owner=scope,
      )
      ctx.slot_list.push(ChildSlot::Direct(vid))
      let sibling_idx = index_of_direct_in_slots(
        ctx.core.parent_slots(ctx.parent_view_id),
        vid,
      )
      ignore(
        ctx.core.engine.insert_child_at(
          ctx.parent_layout,
          sibling_idx,
          layout_node,
        ),
      )
      let record = make_base_record(
        vid,
        @ui_wire.ViewKind::CanvasView,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::Canvas,
      )
      let scene = @locus.scene_graph(ctx.core.rt)
      let router = @locus.pointer_router(ctx.core.rt)
      let encoder = @locus.wire_encoder()
      let canvas : CanvasRecord = {
        view_id: vid,
        owner: scope,
        scene,
        router,
        encoder,
        active_pointers: {},
        prevent_parent_pointers: {},
        canvas_layout_held: {},
        tracked_text_nodes: {},
        a11y_nodes: [],
        a11y_effect: None,
        on_prepare_slot: None,
        on_pointer_slot: None,
        on_a11y_action_slot: None,
        controller_binding_ref: None,
        last_logical_w: 0.0,
        last_logical_h: 0.0,
        last_scale: 0.0,
        pending_full_redraw: true,
        needs_resync_text: false,
        dirty: true,
        detached: false,
        frames_emitted: 0,
        noop_skips: 0,
        empty_ops_clears: 0,
        full_redraws: 0,
        backing_lost_count: 0,
        pointer_calls: 0,
      }
      ctx.core.views[vid] = record
      ctx.core.canvases[vid] = canvas
      ctx.core.dirty_canvases[vid] = ()
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      let core = ctx.core
      scope.on_cleanup(() => {
        canvas.detached = true
        match canvas.on_prepare_slot {
          Some(s) => s.clear()
          None => ()
        }
        match canvas.on_pointer_slot {
          Some(s) => s.clear()
          None => ()
        }
        match canvas.on_a11y_action_slot {
          Some(s) => s.clear()
          None => ()
        }
        canvas.on_prepare_slot = None
        canvas.on_pointer_slot = None
        canvas.on_a11y_action_slot = None
        match canvas.a11y_effect {
          Some(eff) => {
            eff.dispose()
            canvas.a11y_effect = None
          }
          None => ()
        }
        match canvas.controller_binding_ref {
          Some(r) => {
            match r.val {
              Some(b) if physical_equal(b.record, canvas) => r.val = None
              _ => ()
            }
            canvas.controller_binding_ref = None
          }
          None => ()
        }
        canvas.cancel_all_pointers()
        let pointers_cancelled_clean = canvas.router.diagnostics().active_pointers ==
          0 &&
          canvas.router.diagnostics().active_captures == 0
        canvas.router.dispose()
        canvas.scene.dispose()
        canvas.drain_retired_into_core(core)
        for raw, _ in canvas.canvas_layout_held {
          core.pending_canvas_layout_releases.push(raw)
        }
        canvas.canvas_layout_held.clear()
        canvas.tracked_text_nodes.clear()
        let strictly_clean = pointers_cancelled_clean &&
          canvas.router.diagnostics().is_strictly_clean() &&
          canvas.scene.diagnostics().is_strictly_clean()
        if !strictly_clean {
          core.canvas_teardown_clean_ok = false
        }
        core.canvases.remove(vid)
        core.dirty_canvases.remove(vid)
      })
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), canvas: Some(canvas), }
    }
    None => { core: ctx.core, record: None, canvas: None, }
  }
}

///|
pub fn CanvasViewBuilder::style(
  self : CanvasViewBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::bind_style(
  self : CanvasViewBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::position(
  self : CanvasViewBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::background(
  self : CanvasViewBuilder,
  color : Color,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.bg_effect {
        Some(h) => {
          h.dispose()
          rec.bg_effect = None
        }
        None => ()
      }
      set_box_bg(self.core, rec, color)
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::bind_background(
  self : CanvasViewBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::border(
  self : CanvasViewBuilder,
  color : Color,
  width : Double,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.border_effect {
        Some(h) => {
          h.dispose()
          rec.border_effect = None
        }
        None => ()
      }
      set_box_border(self.core, rec, color, width)
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::bind_border(
  self : CanvasViewBuilder,
  getter : () -> (Color, Double),
) -> Unit {
  match self.record {
    Some(rec) => bind_box_border(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::corner_radius(
  self : CanvasViewBuilder,
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::opacity(
  self : CanvasViewBuilder,
  value : Double,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.opacity_effect {
        Some(h) => {
          h.dispose()
          rec.opacity_effect = None
        }
        None => ()
      }
      set_box_opacity(self.core, rec, value)
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::bind_opacity(
  self : CanvasViewBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::a11y(
  self : CanvasViewBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Canvas,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::bind_a11y_label(
  self : CanvasViewBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
/// Runs `f` once inside the canvas's dedicated `@delta.OwnerScope` to build
/// initial `@locus.SceneGraph` nodes and `@locus.PointerRouter` listeners.
pub fn CanvasViewBuilder::setup(
  self : CanvasViewBuilder,
  f : (@locus.SceneGraph, @locus.PointerRouter, @delta.OwnerScope) -> Unit,
) -> Unit {
  match self.canvas {
    Some(c) => {
      self.core.rt.untrack(() => {
        c.owner.with_scope(() => f(c.scene, c.router, c.owner))
      })
      // Register pointer cancellation AFTER user listeners so LIFO scope cleanup
      // delivers Cancel events BEFORE listeners are unsubscribed.
      c.owner.on_cleanup(() => c.cancel_all_pointers())
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::on_prepare(
  self : CanvasViewBuilder,
  handler : (CanvasPrepareContext) -> Unit,
) -> Unit {
  match self.canvas {
    Some(c) => {
      match c.on_prepare_slot {
        Some(slot) => ignore(slot.set(handler))
        None => {
          let slot = @delta.ScopedCallback::new(
            self.core.rt,
            handler,
            owner=c.owner,
          )
          if slot.is_alive() {
            c.on_prepare_slot = Some(slot)
          }
        }
      }
      c.dirty = true
      self.core.dirty_canvases[c.view_id] = ()
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::on_pointer(
  self : CanvasViewBuilder,
  handler : (CanvasPointerContext) -> Unit,
) -> Unit {
  match self.canvas {
    Some(c) =>
      match c.on_pointer_slot {
        Some(slot) => ignore(slot.set(handler))
        None => {
          let slot = @delta.ScopedCallback::new(
            self.core.rt,
            handler,
            owner=c.owner,
          )
          if slot.is_alive() {
            c.on_pointer_slot = Some(slot)
          }
        }
      }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::on_a11y_action(
  self : CanvasViewBuilder,
  handler : (Int32, @ui_wire.CanvasA11yActionKind) -> Unit,
) -> Unit {
  match self.canvas {
    Some(c) => {
      let wrapped = (pair : (Int32, @ui_wire.CanvasA11yActionKind)) => {
        handler(pair.0, pair.1)
      }
      match c.on_a11y_action_slot {
        Some(slot) => ignore(slot.set(wrapped))
        None => {
          let slot = @delta.ScopedCallback::new(
            self.core.rt,
            wrapped,
            owner=c.owner,
          )
          if slot.is_alive() {
            c.on_a11y_action_slot = Some(slot)
          }
        }
      }
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::a11y_nodes(
  self : CanvasViewBuilder,
  nodes : Array[@ui_wire.WireCanvasA11yNode],
) -> Unit {
  match self.canvas {
    Some(c) => {
      match c.a11y_effect {
        Some(eff) => {
          eff.dispose()
          c.a11y_effect = None
        }
        None => ()
      }
      c.a11y_nodes = nodes.copy()
      c.dirty = true
      self.core.dirty_canvases[c.view_id] = ()
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::bind_a11y_nodes(
  self : CanvasViewBuilder,
  getter : () -> Array[@ui_wire.WireCanvasA11yNode],
) -> Unit {
  match self.canvas {
    Some(c) => {
      match c.a11y_effect {
        Some(eff) => {
          eff.dispose()
          c.a11y_effect = None
        }
        None => ()
      }
      let core = self.core
      let eff = c.owner.with_scope(() => {
        @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
          let next = getter()
          if next != c.a11y_nodes {
            c.a11y_nodes = next.copy()
            c.dirty = true
            core.dirty_canvases[c.view_id] = ()
          }
        })
      })
      c.a11y_effect = Some(eff)
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::controller(
  self : CanvasViewBuilder,
  ctrl : CanvasController,
) -> Unit {
  match self.canvas {
    Some(c) => {
      match c.controller_binding_ref {
        Some(old_ref) if !physical_equal(old_ref, ctrl.binding) =>
          match old_ref.val {
            Some(b) if physical_equal(b.record, c) => old_ref.val = None
            _ => ()
          }
        _ => ()
      }
      ctrl.binding.val = Some({ core: self.core, record: c, })
      c.controller_binding_ref = Some(ctrl.binding)
    }
    None => ()
  }
}

///|
pub fn CanvasViewBuilder::test_id(
  self : CanvasViewBuilder,
  id : String,
) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
/// Terminates a `canvas_view` cascade with `Unit` (zero `ignore(...)` warnings).
pub fn CanvasViewBuilder::mount(self : CanvasViewBuilder) -> Unit {
  ignore(self)
}

///|
/// Terminates a `canvas_view` cascade and returns its lightweight `ViewHandle`.
pub fn CanvasViewBuilder::handle(self : CanvasViewBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}
