///|
priv struct DynamicSlot {
  id : Int32
  slots : Array[ChildSlot]
}

///|
priv enum ChildSlot {
  Direct(Int32)
  Dynamic(DynamicSlot)
}

///|
priv enum StyleSource {
  Static(@layout.BoxStyle)
  Reactive(() -> @layout.BoxStyle)
}

///|
priv struct BoxVisualState {
  mut bg_rgba : UInt32
  mut border_rgba : UInt32
  mut border_width : Double
  mut corner_radius : Double
  mut opacity : Double
  mut a11y_role : @ui_wire.A11yRole
  mut a11y_label : String
}

///|
fn BoxVisualState::default(role : @ui_wire.A11yRole) -> BoxVisualState {
  {
    bg_rgba: 0U,
    border_rgba: 0U,
    border_width: 0.0,
    corner_radius: 0.0,
    opacity: 1.0,
    a11y_role: role,
    a11y_label: "",
  }
}

///|
fn BoxVisualState::to_wire(self : BoxVisualState) -> @ui_wire.WireBoxStyle {
  @ui_wire.WireBoxStyle::new(
    bg_rgba=self.bg_rgba,
    border_rgba=self.border_rgba,
    border_width=self.border_width,
    corner_radius=self.corner_radius,
    opacity=self.opacity,
    a11y_role=self.a11y_role,
    a11y_label=self.a11y_label,
  )
}

///|
priv struct ViewRecord {
  id : Int32
  kind : @ui_wire.ViewKind
  in_stack : Bool
  owner : @delta.OwnerScope
  mut layout_node : @layout.LayoutNodeId
  mut text_layout_scope : @delta.OwnerScope?
  mut text_layout_node : @layout.LayoutNodeId
  slots : Array[ChildSlot]
  visual : BoxVisualState
  mut explicit_position : @layout.Position?
  style_source : Ref[StyleSource]
  base_style : Ref[@layout.BoxStyle]
  mut style_effect : @delta.EffectHandle?
  text_fn : Ref[(() -> String)?]
  text_style : Ref[@layout.TextStyle]
  mut text_rgba : UInt32
  mut image_source : String
  mut image_request_id : Int32
  mut image_tint : UInt32
  intrinsic_size : Ref[(Double, Double)?]
  mut bg_effect : @delta.EffectHandle?
  mut border_effect : @delta.EffectHandle?
  mut opacity_effect : @delta.EffectHandle?
  mut a11y_effect : @delta.EffectHandle?
  mut text_color_effect : @delta.EffectHandle?
  mut image_tint_effect : @delta.EffectHandle?
  press_slot : Ref[(() -> Unit)?]
  pointer_slot : Ref[((PointerEvent) -> Unit)?]
  image_loaded_slot : Ref[((Double, Double) -> Unit)?]
  image_failed_slot : Ref[(() -> Unit)?]
}

///|
priv struct ConfirmedView {
  children : Array[Int32]
  rect : @ui_wire.WireRect?
  box_style : @ui_wire.WireBoxStyle?
  shaped_text : @ui_wire.WireShapedText?
  image : (Int32, UInt32, String)?
}

///|
priv struct ConfirmedHostState {
  mut base_seq : Int32
  views : Map[Int32, ConfirmedView]
  mut root_children : Array[Int32]
}

///|
fn ConfirmedHostState::new() -> ConfirmedHostState {
  { base_seq: 0, views: {}, root_children: [] }
}

///|
fn ConfirmedHostState::clear(self : ConfirmedHostState) -> Unit {
  self.base_seq = 0
  self.views.clear()
  self.root_children = []
}

///|
priv struct UiCore {
  rt : @delta.Runtime
  scheduler : @delta.QueueScheduler
  engine : @layout.LayoutEngine
  root_scope : @delta.OwnerScope
  host_root_layout : @layout.LayoutNodeId
  mut host_gen : Int32
  mut last_submitted_seq : Int32
  mut last_event_seq : Int32
  mut viewport_w_val : Double
  mut viewport_h_val : Double
  mut scale_val : Double
  viewport_w : @delta.Atom[Double]
  viewport_h : @delta.Atom[Double]
  scale_factor : @delta.Atom[Double]
  dark_mode : @delta.Atom[Bool]
  safe_area : @delta.Atom[SafeAreaInsets]
  mut next_view_id : Int32
  mut next_slot_id : Int32
  mut next_image_request_id : Int32
  views : Map[Int32, ViewRecord]
  root_slots : Array[ChildSlot]
  press_handlers : Map[Int32, Ref[(() -> Unit)?]]
  pointer_handlers : Map[Int32, Ref[((PointerEvent) -> Unit)?]]
  image_loaded_handlers : Map[Int32, Ref[((Double, Double) -> Unit)?]]
  image_failed_handlers : Map[Int32, Ref[(() -> Unit)?]]
  dirty_box_styles : Map[Int32, Unit]
  dirty_text_visuals : Map[Int32, Unit]
  dirty_images : Map[Int32, Unit]
  mut topology_dirty : Bool
  mut viewport_dirty : Bool
  mut needs_full_sync : Bool
  mut has_computed_layout_once : Bool
  mut disposed : Bool
  confirmed : ConfirmedHostState
  queued_events : Array[@ui_wire.UplinkEvent]
  mut layout_solves : Int32
  mut text_measures : Int32
  mut layout_cache_hits : Int32
  mut submitted_frames : Int32
  mut rejected_frames : Int32
  mut emitted_ops : Int32
  mut emitted_bytes : Int32
  mut last_frame_ops : Int32
  mut last_frame_layout_solves : Int32
  mut last_frame_text_measures : Int32
  mut stale_image_events_ignored : Int32
  mut reconnect_count : Int32
}

///|
fn flatten_slots(slots : Array[ChildSlot], out : Array[Int32]) -> Unit {
  for slot in slots {
    match slot {
      Direct(vid) => out.push(vid)
      Dynamic(ds) => flatten_slots(ds.slots, out)
    }
  }
}

///|
fn remove_direct_from_slots(slots : Array[ChildSlot], target_id : Int32) -> Bool {
  for i = 0; i < slots.length(); i = i + 1 {
    match slots[i] {
      Direct(vid) if vid == target_id => {
        ignore(slots.remove(i))
        return true
      }
      _ => ()
    }
  }
  false
}

///|
fn remove_dynamic_from_slots(slots : Array[ChildSlot], slot_id : Int32) -> Bool {
  for i = 0; i < slots.length(); i = i + 1 {
    match slots[i] {
      Dynamic(ds) if ds.id == slot_id => {
        ignore(slots.remove(i))
        return true
      }
      _ => ()
    }
  }
  false
}

///|
fn index_of_direct_in_slots(slots : Array[ChildSlot], target_id : Int32) -> Int32 {
  let flat : Array[Int32] = []
  flatten_slots(slots, flat)
  for i = 0; i < flat.length(); i = i + 1 {
    if flat[i] == target_id {
      return i
    }
  }
  flat.length()
}

///|
fn UiCore::parent_slots(self : UiCore, parent_id : Int32) -> Array[ChildSlot] {
  if parent_id == 0 {
    self.root_slots
  } else {
    match self.views.get(parent_id) {
      Some(v) => v.slots
      None => []
    }
  }
}

///|
fn UiCore::parent_layout(self : UiCore, parent_id : Int32) -> @layout.LayoutNodeId {
  if parent_id == 0 {
    self.host_root_layout
  } else {
    match self.views.get(parent_id) {
      Some(v) => v.layout_node
      None => @layout.LayoutNodeId::invalid()
    }
  }
}

///|
fn UiCore::flattened_children(self : UiCore, parent_id : Int32) -> Array[Int32] {
  let out : Array[Int32] = []
  flatten_slots(self.parent_slots(parent_id), out)
  out
}

///|
fn UiCore::resolve_box_style(
  record : ViewRecord,
  raw : @layout.BoxStyle,
) -> @layout.BoxStyle {
  let mut style = match record.explicit_position {
    Some(pos) => raw.with_position(pos)
    None =>
      if record.in_stack {
        raw.with_position(@layout.Position::Absolute)
      } else {
        raw
      }
  }
  if record.kind == @ui_wire.ViewKind::Image {
    match record.intrinsic_size.val {
      Some((iw, ih)) => {
        if style.width().is_auto() {
          style = style.with_width(@layout.px(iw))
        }
        if style.height().is_auto() {
          style = style.with_height(@layout.px(ih))
        }
      }
      None => ()
    }
  }
  style
}

///|
fn UiCore::apply_image_layout_style(self : UiCore, record : ViewRecord) -> Unit {
  if record.layout_node.is_valid() {
    let resolved = UiCore::resolve_box_style(record, record.base_style.val)
    ignore(self.engine.set_style(record.layout_node, resolved))
  }
}

///|
fn UiCore::mount_text_layout_for_text_view(
  self : UiCore,
  record : ViewRecord,
  parent_layout : @layout.LayoutNodeId,
  sibling_idx : Int32,
) -> Unit {
  guard self.rt.try_create_child_scope(owner=record.owner) is Some(tscope) else {
    return
  }
  record.text_layout_scope = Some(tscope)
  let init_style = match record.style_source.val {
    Static(s) => UiCore::resolve_box_style(record, s)
    Reactive(_) => UiCore::resolve_box_style(record, record.base_style.val)
  }
  let node = self.engine.create_text_node(
    "",
    text_style=record.text_style.val,
    style=init_style,
    user_tag=record.id.to_uint64(),
    owner=tscope,
  )
  record.layout_node = node
  record.text_layout_node = node
  ignore(self.engine.insert_child_at(parent_layout, sibling_idx, node))
  match record.style_source.val {
    Static(_) => ()
    Reactive(getter) =>
      ignore(
        self.engine.bind_style(node, scheduler=self.scheduler, () => {
          let s = getter()
          record.base_style.val = s
          UiCore::resolve_box_style(record, s)
        }),
      )
  }
  let text_fn_ref = record.text_fn
  let ts_ref = record.text_style
  ignore(
    self.engine.bind_text(node, scheduler=self.scheduler, () => {
      let s = match text_fn_ref.val {
        Some(f) => f()
        None => ""
      }
      (s, ts_ref.val)
    }),
  )
}

///|
fn UiCore::mount_text_layout_for_button_view(
  self : UiCore,
  record : ViewRecord,
) -> Unit {
  guard record.layout_node.is_valid() else { return }
  guard self.rt.try_create_child_scope(owner=record.owner) is Some(tscope) else {
    return
  }
  record.text_layout_scope = Some(tscope)
  let node = self.engine.create_text_node(
    "",
    text_style=record.text_style.val,
    user_tag=0UL,
    owner=tscope,
  )
  record.text_layout_node = node
  ignore(self.engine.insert_child_at(record.layout_node, 0, node))
  let text_fn_ref = record.text_fn
  let ts_ref = record.text_style
  ignore(
    self.engine.bind_text(node, scheduler=self.scheduler, () => {
      let s = match text_fn_ref.val {
        Some(f) => f()
        None => ""
      }
      (s, ts_ref.val)
    }),
  )
}

///|
fn UiCore::register_view_cleanup(
  self : UiCore,
  record : ViewRecord,
  owner_slot_list : Array[ChildSlot],
) -> Unit {
  let vid = record.id
  record.owner.on_cleanup(() => {
    ignore(remove_direct_from_slots(owner_slot_list, vid))
    self.views.remove(vid)
    self.dirty_box_styles.remove(vid)
    self.dirty_text_visuals.remove(vid)
    self.dirty_images.remove(vid)
    // Explicitly null out every closure slot to break Perceus RC cycles.
    record.text_fn.val = None
    record.style_source.val = StyleSource::Static(@layout.flex_column())
    record.press_slot.val = None
    record.pointer_slot.val = None
    record.image_loaded_slot.val = None
    record.image_failed_slot.val = None
    self.press_handlers.remove(vid)
    self.pointer_handlers.remove(vid)
    self.image_loaded_handlers.remove(vid)
    self.image_failed_handlers.remove(vid)
    record.text_layout_scope = None
    record.layout_node = @layout.LayoutNodeId::invalid()
    record.text_layout_node = @layout.LayoutNodeId::invalid()
    self.topology_dirty = true
  })
}

///|
fn UiCore::allocate_view_id(self : UiCore) -> Int32 {
  let id = self.next_view_id
  self.next_view_id = id + 1
  id
}

///|
fn UiCore::allocate_slot_id(self : UiCore) -> Int32 {
  let id = self.next_slot_id
  self.next_slot_id = id + 1
  id
}

///|
fn UiCore::allocate_image_request_id(self : UiCore) -> Int32 {
  let id = self.next_image_request_id
  self.next_image_request_id = id + 1
  id
}

///|
fn UiCore::collect_preorder(
  self : UiCore,
  parent_id : Int32,
  out : Array[Int32],
) -> Unit {
  let children = self.flattened_children(parent_id)
  for cid in children {
    if self.views.contains(cid) {
      out.push(cid)
      self.collect_preorder(cid, out)
    }
  }
}

///|
fn UiCore::current_view_rect(
  self : UiCore,
  record : ViewRecord,
) -> @ui_wire.WireRect {
  match self.engine.committed_frame(record.layout_node) {
    Some(frame) => {
      let r = frame.rect()
      @ui_wire.WireRect::new(r.x(), r.y(), r.width(), r.height())
    }
    None => @ui_wire.WireRect::zero()
  }
}

///|
fn UiCore::current_view_shaped_text(
  self : UiCore,
  record : ViewRecord,
) -> @ui_wire.WireShapedText? {
  if record.kind != @ui_wire.ViewKind::Text &&
    record.kind != @ui_wire.ViewKind::Button {
    return None
  }
  let raw_id = match self.engine.committed_frame(record.text_layout_node) {
    Some(frame) => {
      let u = frame.shaped_text_id().to_u64()
      if u <= @ui_wire.MAX_SHAPED_TEXT_ID.to_uint64() {
        u.to_int()
      } else {
        0
      }
    }
    None => 0
  }
  let text_str = match self.engine.text(record.text_layout_node) {
    Some(s) => s
    None => ""
  }
  let font_size = match self.engine.text_style(record.text_layout_node) {
    Some(ts) => ts.font_size()
    None => record.text_style.val.font_size()
  }
  Some(
    @ui_wire.WireShapedText::new(
      shaped_text_id=raw_id,
      text_rgba=record.text_rgba,
      font_size~,
      text=text_str,
    ),
  )
}

///|
fn UiCore::current_view_image(
  record : ViewRecord,
) -> (Int32, UInt32, String)? {
  if record.kind != @ui_wire.ViewKind::Image {
    return None
  }
  Some((record.image_request_id, record.image_tint, record.image_source))
}

///|
fn is_permutation(a : Array[Int32], b : Array[Int32]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let counts : Map[Int32, Int32] = Map([])
  for x in a {
    counts[x] = counts.get(x).unwrap_or(0) + 1
  }
  for y in b {
    match counts.get(y) {
      Some(c) if c > 0 => counts[y] = c - 1
      _ => return false
    }
  }
  true
}

///|
fn array_contains_i32(arr : Array[Int32], target : Int32) -> Bool {
  for x in arr {
    if x == target {
      return true
    }
  }
  false
}

///|
fn emit_children_diff(
  parent_id : Int32,
  old_children : Array[Int32],
  new_children : Array[Int32],
  ops : Array[@ui_wire.DownlinkOp],
) -> Unit {
  if old_children == new_children {
    return
  }
  if is_permutation(old_children, new_children) {
    ops.push(
      @ui_wire.DownlinkOp::ReorderChildren(parent_id~, child_ids=new_children),
    )
    return
  }
  // Remove children no longer present under this parent.
  let working : Array[Int32] = []
  for cid in old_children {
    if array_contains_i32(new_children, cid) {
      working.push(cid)
    } else {
      ops.push(@ui_wire.DownlinkOp::RemoveChild(parent_id~, child_id=cid))
    }
  }
  // Insert newly added children at their target indices.
  for i = 0; i < new_children.length(); i = i + 1 {
    let cid = new_children[i]
    if !array_contains_i32(working, cid) {
      let insert_at = if i <= working.length() { i } else { working.length() }
      working.insert(insert_at, cid)
      ops.push(
        @ui_wire.DownlinkOp::InsertChild(
          parent_id~,
          child_id=cid,
          index=insert_at,
        ),
      )
    }
  }
  // If relative order still differs (e.g. simultaneous add/remove + reorder), emit ReorderChildren.
  if working != new_children {
    ops.push(
      @ui_wire.DownlinkOp::ReorderChildren(parent_id~, child_ids=new_children),
    )
  }
}

///|
fn UiCore::rebuild_confirmed_snapshot(
  self : UiCore,
  frame_seq : Int32,
  preorder : Array[Int32],
) -> Unit {
  self.confirmed.views.clear()
  self.confirmed.base_seq = frame_seq
  self.confirmed.root_children = self.flattened_children(0)
  for vid in preorder {
    match self.views.get(vid) {
      Some(v) =>
        self.confirmed.views[vid] = {
          children: self.flattened_children(vid),
          rect: Some(self.current_view_rect(v)),
          box_style: Some(v.visual.to_wire()),
          shaped_text: self.current_view_shaped_text(v),
          image: UiCore::current_view_image(v),
        }
      None => ()
    }
  }
}

///|
fn UiCore::apply_environment(
  self : UiCore,
  env : @ui_wire.WireEnvironment,
) -> Unit {
  let w = env.width()
  let h = env.height()
  let s = env.scale()
  let dims_changed = w != self.viewport_w_val ||
    h != self.viewport_h_val ||
    s != self.scale_val
  let scale_changed = s != self.scale_val
  self.viewport_w_val = w
  self.viewport_h_val = h
  self.scale_val = s
  self.rt.batch(() => {
    self.viewport_w.set(w)
    self.viewport_h.set(h)
    self.scale_factor.set(s)
    self.dark_mode.set(env.dark_mode())
    self.safe_area.set(
      SafeAreaInsets::new(
        top=env.safe_top(),
        left=env.safe_left(),
        bottom=env.safe_bottom(),
        right=env.safe_right(),
      ),
    )
  })
  if dims_changed {
    ignore(
      self.engine.set_style(
        self.host_root_layout,
        @layout.flex_column().with_size(@layout.px(w), @layout.px(h)),
      ),
    )
    self.viewport_dirty = true
  }
  if scale_changed {
    for _, v in self.views {
      if v.text_layout_node.is_valid() {
        ignore(self.engine.invalidate_text_measurement(v.text_layout_node))
      }
    }
  }
}

///|
fn UiCore::dispatch_single_event(
  self : UiCore,
  event : @ui_wire.UplinkEvent,
) -> Bool {
  if self.disposed ||
    event.host_gen != self.host_gen ||
    event.event_seq <= self.last_event_seq {
    return false
  }
  self.last_event_seq = event.event_seq
  match event.kind {
    Press =>
      match self.press_handlers.get(event.view_id) {
        Some(slot) =>
          match slot.val {
            Some(cb) => {
              cb()
              true
            }
            None => false
          }
        None => false
      }
    PointerDown(pt) =>
      match self.pointer_handlers.get(event.view_id) {
        Some(slot) =>
          match slot.val {
            Some(cb) => {
              cb(PointerEvent::new(PointerKind::Down, pt.x(), pt.y()))
              true
            }
            None => false
          }
        None => false
      }
    PointerUp(pt) =>
      match self.pointer_handlers.get(event.view_id) {
        Some(slot) =>
          match slot.val {
            Some(cb) => {
              cb(PointerEvent::new(PointerKind::Up, pt.x(), pt.y()))
              true
            }
            None => false
          }
        None => false
      }
    PointerCancel(pt) =>
      match self.pointer_handlers.get(event.view_id) {
        Some(slot) =>
          match slot.val {
            Some(cb) => {
              cb(PointerEvent::new(PointerKind::Cancel, pt.x(), pt.y()))
              true
            }
            None => false
          }
        None => false
      }
    ImageLoaded(request_id~, size~) =>
      match self.views.get(event.view_id) {
        Some(v) if v.kind == @ui_wire.ViewKind::Image &&
          v.image_request_id == request_id => {
          v.intrinsic_size.val = Some((size.width(), size.height()))
          self.apply_image_layout_style(v)
          match self.image_loaded_handlers.get(event.view_id) {
            Some(slot) =>
              match slot.val {
                Some(cb) => cb(size.width(), size.height())
                None => ()
              }
            None => ()
          }
          true
        }
        _ => {
          self.stale_image_events_ignored = self.stale_image_events_ignored + 1
          false
        }
      }
    ImageFailed(request_id~) =>
      match self.views.get(event.view_id) {
        Some(v) if v.kind == @ui_wire.ViewKind::Image &&
          v.image_request_id == request_id => {
          match self.image_failed_handlers.get(event.view_id) {
            Some(slot) =>
              match slot.val {
                Some(cb) => cb()
                None => ()
              }
            None => ()
          }
          true
        }
        _ => {
          self.stale_image_events_ignored = self.stale_image_events_ignored + 1
          false
        }
      }
    EnvironmentChanged(env) => {
      self.apply_environment(env)
      true
    }
  }
}

///|
fn UiCore::reorder_children_internal(
  self : UiCore,
  parent_id : Int32,
  new_order : Array[Int32],
) -> Bool {
  if self.disposed || parent_id <= 0 {
    return false
  }
  let parent = match self.views.get(parent_id) {
    Some(v) => v
    None => return false
  }
  match parent.kind {
    Column | Row | Stack | Box => ()
    Text | Button | Image => return false
  }
  let current = self.flattened_children(parent_id)
  if !is_permutation(current, new_order) {
    return false
  }
  let slots = parent.slots
  // Reordering requires direct child slots on this parent.
  for s in slots {
    match s {
      Dynamic(_) => return false
      Direct(_) => ()
    }
  }
  if current == new_order {
    return true
  }
  let layout_children : Array[@layout.LayoutNodeId] = []
  for cid in new_order {
    match self.views.get(cid) {
      Some(v) => layout_children.push(v.layout_node)
      None => return false
    }
  }
  slots.clear()
  for cid in new_order {
    slots.push(ChildSlot::Direct(cid))
  }
  ignore(self.engine.set_children(parent.layout_node, layout_children))
  self.topology_dirty = true
  true
}

///|
fn UiCore::reconnect_rebuild_subtree(
  self : UiCore,
  parent_id : Int32,
) -> Unit {
  let parent_layout = self.parent_layout(parent_id)
  let children = self.flattened_children(parent_id)
  // Strictly ascending sibling index order per N-04.
  for i = 0; i < children.length(); i = i + 1 {
    let cid = children[i]
    match self.views.get(cid) {
      Some(v) => {
        if v.kind == @ui_wire.ViewKind::Text {
          self.mount_text_layout_for_text_view(v, parent_layout, i)
        } else if v.kind == @ui_wire.ViewKind::Button {
          self.mount_text_layout_for_button_view(v)
        }
        self.reconnect_rebuild_subtree(cid)
      }
      None => ()
    }
  }
}

///|
/// Isomorphic deterministic UI coordinator owning `@delta.Runtime`,
/// `@layout.LayoutEngine`, logical view tree, and confirmed host baseline.
pub struct UiApp {
  priv core : UiCore
}

///|
/// Mounts a Run-Once `ViewCtx` root blueprint for a host attachment.
pub fn UiApp::mount(
  root_build : (ViewCtx) -> Unit,
  host_gen~ : Int32 = 1,
  width~ : Double = 390.0,
  height~ : Double = 844.0,
  scale~ : Double = 2.0,
  dark_mode~ : Bool = false,
  safe_area~ : SafeAreaInsets = SafeAreaInsets::zero(),
) -> UiApp? {
  guard host_gen > 0 &&
    is_finite_f64(width) &&
    width > 0.0 &&
    is_finite_f64(height) &&
    height > 0.0 &&
    is_finite_f64(scale) &&
    scale > 0.0 else {
    return None
  }
  let rt = @delta.Runtime::new()
  let scheduler = @delta.QueueScheduler::new()
  let engine = @layout.LayoutEngine::new(rt)
  let root_scope = rt.create_scope()
  let host_root_layout = engine.create_node(
    style=@layout.flex_column().with_size(@layout.px(width), @layout.px(height)),
    owner=root_scope,
  )
  let (viewport_w, viewport_h, scale_factor, dark_atom, safe_atom) = root_scope.with_scope(() => {
    (
      @delta.atom(rt, width),
      @delta.atom(rt, height),
      @delta.atom(rt, scale),
      @delta.atom(rt, dark_mode),
      @delta.atom(rt, safe_area),
    )
  })
  let core : UiCore = {
    rt,
    scheduler,
    engine,
    root_scope,
    host_root_layout,
    host_gen,
    last_submitted_seq: 0,
    last_event_seq: 0,
    viewport_w_val: width,
    viewport_h_val: height,
    scale_val: scale,
    viewport_w,
    viewport_h,
    scale_factor,
    dark_mode: dark_atom,
    safe_area: safe_atom,
    next_view_id: 1,
    next_slot_id: 1,
    next_image_request_id: 1,
    views: {},
    root_slots: [],
    press_handlers: {},
    pointer_handlers: {},
    image_loaded_handlers: {},
    image_failed_handlers: {},
    dirty_box_styles: {},
    dirty_text_visuals: {},
    dirty_images: {},
    topology_dirty: true,
    viewport_dirty: true,
    needs_full_sync: true,
    has_computed_layout_once: false,
    disposed: false,
    confirmed: ConfirmedHostState::new(),
    queued_events: [],
    layout_solves: 0,
    text_measures: 0,
    layout_cache_hits: 0,
    submitted_frames: 0,
    rejected_frames: 0,
    emitted_ops: 0,
    emitted_bytes: 0,
    last_frame_ops: 0,
    last_frame_layout_solves: 0,
    last_frame_text_measures: 0,
    stale_image_events_ignored: 0,
    reconnect_count: 0,
  }
  let root_ctx : ViewCtx = {
    core,
    owner: root_scope,
    parent_view_id: 0,
    parent_layout: host_root_layout,
    slot_list: core.root_slots,
    in_stack: false,
  }
  rt.untrack(() => root_scope.with_scope(() => root_build(root_ctx)))
  scheduler.flush()
  Some({ core, })
}

///|
/// Decodes an encoded uplink binary packet and queues it for the next `flush`.
pub fn UiApp::enqueue_event_bytes(self : UiApp, bytes : Bytes) -> Bool {
  if self.core.disposed {
    return false
  }
  let ev = @ui_wire.decode_event(bytes) catch { _ => return false }
  if ev.host_gen != self.core.host_gen {
    return false
  }
  self.core.queued_events.push(ev)
  true
}

///|
/// Queues a decoded `UplinkEvent` for execution on the next `flush`.
pub fn UiApp::enqueue_event(self : UiApp, event : @ui_wire.UplinkEvent) -> Bool {
  if self.core.disposed || event.host_gen != self.core.host_gen {
    return false
  }
  self.core.queued_events.push(event)
  true
}

///|
/// Immediately decodes and dispatches an encoded uplink event packet.
pub fn UiApp::dispatch_event_bytes(self : UiApp, bytes : Bytes) -> Bool {
  let ev = @ui_wire.decode_event(bytes) catch { _ => return false }
  self.core.dispatch_single_event(ev)
}

///|
/// Reorders direct children of `parent` (must be an exact permutation).
pub fn UiApp::reorder_children(
  self : UiApp,
  parent : ViewHandle,
  new_order : Array[Int32],
) -> Bool {
  self.core.reorder_children_internal(parent.view_id(), new_order)
}

///|
/// Flushes reactive state, runs incremental layout only when geometry/topology
/// changed, and emits at most one 8-byte aligned downlink mutation frame.
pub fn UiApp::flush(
  self : UiApp,
  measurer : &@layout.TextMeasurer,
  submit : (Bytes) -> Bool,
) -> Bool {
  let c = self.core
  c.last_frame_ops = 0
  c.last_frame_layout_solves = 0
  c.last_frame_text_measures = 0
  if c.disposed {
    return false
  }
  if !c.queued_events.is_empty() {
    let batch = c.queued_events.copy()
    c.queued_events.clear()
    for ev in batch {
      ignore(c.dispatch_single_event(ev))
    }
  }
  c.scheduler.flush()
  let need_layout = c.viewport_dirty ||
    c.topology_dirty ||
    c.engine.is_dirty(c.host_root_layout) ||
    (c.needs_full_sync && !c.has_computed_layout_once)
  if need_layout {
    let res = c.engine.compute(
      c.host_root_layout,
      c.viewport_w_val,
      c.viewport_h_val,
      measurer,
      scale_factor=c.scale_val,
    )
    c.layout_solves = c.layout_solves + 1
    c.last_frame_layout_solves = 1
    c.text_measures = c.text_measures + res.stats.text_measure_calls
    c.last_frame_text_measures = res.stats.text_measure_calls
    c.layout_cache_hits = c.layout_cache_hits + res.stats.layout_cache_hits
    c.has_computed_layout_once = true
  }
  let ops : Array[@ui_wire.DownlinkOp] = []
  let preorder : Array[Int32] = []
  if c.needs_full_sync {
    c.collect_preorder(0, preorder)
    // Phase 0: CreateView
    for vid in preorder {
      match c.views.get(vid) {
        Some(v) =>
          ops.push(@ui_wire.DownlinkOp::CreateView(view_id=vid, kind=v.kind))
        None => ()
      }
    }
    // Phase 1: InsertChild (root first, then each container)
    let root_kids = c.flattened_children(0)
    for i = 0; i < root_kids.length(); i = i + 1 {
      ops.push(
        @ui_wire.DownlinkOp::InsertChild(
          parent_id=0,
          child_id=root_kids[i],
          index=i,
        ),
      )
    }
    for vid in preorder {
      let kids = c.flattened_children(vid)
      for i = 0; i < kids.length(); i = i + 1 {
        ops.push(
          @ui_wire.DownlinkOp::InsertChild(
            parent_id=vid,
            child_id=kids[i],
            index=i,
          ),
        )
      }
    }
    // Phase 2: SetBoxStyle, SetShapedText, SetImage, SetLayoutFrame
    for vid in preorder {
      match c.views.get(vid) {
        Some(v) => {
          ops.push(
            @ui_wire.DownlinkOp::SetBoxStyle(
              view_id=vid,
              style=v.visual.to_wire(),
            ),
          )
          match c.current_view_shaped_text(v) {
            Some(st) =>
              ops.push(
                @ui_wire.DownlinkOp::SetShapedText(view_id=vid, text=st),
              )
            None => ()
          }
          match UiCore::current_view_image(v) {
            Some((req_id, tint, src)) =>
              ops.push(
                @ui_wire.DownlinkOp::SetImage(
                  view_id=vid,
                  request_id=req_id,
                  tint_rgba=tint,
                  source=src,
                ),
              )
            None => ()
          }
          ops.push(
            @ui_wire.DownlinkOp::SetLayoutFrame(
              view_id=vid,
              rect=c.current_view_rect(v),
            ),
          )
        }
        None => ()
      }
    }
  } else if !need_layout {
    // Pure visual-only fast path: zero layout computation, inspect only dirty sets.
    if c.dirty_box_styles.is_empty() &&
      c.dirty_text_visuals.is_empty() &&
      c.dirty_images.is_empty() {
      return true
    }
    let visual_ids : Array[Int32] = []
    let seen : Map[Int32, Unit] = Map([])
    for vid, _ in c.dirty_box_styles {
      if !seen.contains(vid) {
        seen[vid] = ()
        visual_ids.push(vid)
      }
    }
    for vid, _ in c.dirty_text_visuals {
      if !seen.contains(vid) {
        seen[vid] = ()
        visual_ids.push(vid)
      }
    }
    for vid, _ in c.dirty_images {
      if !seen.contains(vid) {
        seen[vid] = ()
        visual_ids.push(vid)
      }
    }
    visual_ids.sort()
    for vid in visual_ids {
      match (c.views.get(vid), c.confirmed.views.get(vid)) {
        (Some(v), Some(conf)) => {
          if c.dirty_box_styles.contains(vid) {
            let next_style = v.visual.to_wire()
            if conf.box_style != Some(next_style) {
              ops.push(
                @ui_wire.DownlinkOp::SetBoxStyle(view_id=vid, style=next_style),
              )
            }
          }
          if c.dirty_text_visuals.contains(vid) {
            match c.current_view_shaped_text(v) {
              Some(next_st) if conf.shaped_text != Some(next_st) =>
                ops.push(
                  @ui_wire.DownlinkOp::SetShapedText(view_id=vid, text=next_st),
                )
              _ => ()
            }
          }
          if c.dirty_images.contains(vid) {
            match UiCore::current_view_image(v) {
              Some((req_id, tint, src)) if conf.image !=
                Some((req_id, tint, src)) =>
                ops.push(
                  @ui_wire.DownlinkOp::SetImage(
                    view_id=vid,
                    request_id=req_id,
                    tint_rgba=tint,
                    source=src,
                  ),
                )
              _ => ()
            }
          }
        }
        _ => ()
      }
    }
  } else {
    c.collect_preorder(0, preorder)
    // Phase 0: CreateView for views absent in confirmed state.
    for vid in preorder {
      if !c.confirmed.views.contains(vid) {
        match c.views.get(vid) {
          Some(v) =>
            ops.push(@ui_wire.DownlinkOp::CreateView(view_id=vid, kind=v.kind))
          None => ()
        }
      }
    }
    // Phase 1: Diff root children and each live container's children.
    emit_children_diff(
      0,
      c.confirmed.root_children,
      c.flattened_children(0),
      ops,
    )
    for vid in preorder {
      let old_kids = match c.confirmed.views.get(vid) {
        Some(conf) => conf.children
        None => []
      }
      emit_children_diff(vid, old_kids, c.flattened_children(vid), ops)
    }
    // Phase 2: Diff SetBoxStyle, SetShapedText, SetImage, SetLayoutFrame.
    for vid in preorder {
      match c.views.get(vid) {
        Some(v) => {
          let conf = c.confirmed.views.get(vid)
          let next_style = v.visual.to_wire()
          let style_changed = match conf {
            Some(cv) => cv.box_style != Some(next_style)
            None => true
          }
          if style_changed {
            ops.push(
              @ui_wire.DownlinkOp::SetBoxStyle(view_id=vid, style=next_style),
            )
          }
          match c.current_view_shaped_text(v) {
            Some(next_st) => {
              let st_changed = match conf {
                Some(cv) => cv.shaped_text != Some(next_st)
                None => true
              }
              if st_changed {
                ops.push(
                  @ui_wire.DownlinkOp::SetShapedText(view_id=vid, text=next_st),
                )
              }
            }
            None => ()
          }
          match UiCore::current_view_image(v) {
            Some((req_id, tint, src)) => {
              let img_changed = match conf {
                Some(cv) => cv.image != Some((req_id, tint, src))
                None => true
              }
              if img_changed {
                ops.push(
                  @ui_wire.DownlinkOp::SetImage(
                    view_id=vid,
                    request_id=req_id,
                    tint_rgba=tint,
                    source=src,
                  ),
                )
              }
            }
            None => ()
          }
          let next_rect = c.current_view_rect(v)
          let rect_changed = match conf {
            Some(cv) => cv.rect != Some(next_rect)
            None => true
          }
          if rect_changed {
            ops.push(
              @ui_wire.DownlinkOp::SetLayoutFrame(view_id=vid, rect=next_rect),
            )
          }
        }
        None => ()
      }
    }
    // Phase 3: DestroyView for removed views (deepest / highest id first).
    let dead_ids : Array[Int32] = []
    for vid, _ in c.confirmed.views {
      if !c.views.contains(vid) {
        dead_ids.push(vid)
      }
    }
    dead_ids.sort()
    for i = dead_ids.length() - 1; i >= 0; i = i - 1 {
      ops.push(@ui_wire.DownlinkOp::DestroyView(view_id=dead_ids[i]))
    }
  }
  if ops.is_empty() && !c.needs_full_sync {
    c.viewport_dirty = false
    c.topology_dirty = false
    c.dirty_box_styles.clear()
    c.dirty_text_visuals.clear()
    c.dirty_images.clear()
    return true
  }
  let base_seq = c.confirmed.base_seq
  let prev_max = if c.last_submitted_seq > base_seq {
    c.last_submitted_seq
  } else {
    base_seq
  }
  let frame_seq = prev_max + 1
  let flags = if c.needs_full_sync { @ui_wire.FLAG_FULL_SYNC } else { 0 }
  let frame : @ui_wire.DownlinkFrame = {
    host_gen: c.host_gen,
    frame_seq,
    base_seq,
    flags,
    ops,
  }
  let encoded = @ui_wire.encode_frame(frame) catch { _ => return false }
  c.last_submitted_seq = frame_seq
  let accepted = submit(encoded)
  if accepted {
    if !c.needs_full_sync && !need_layout {
      // Update only visual fields on confirmed snapshot without traversing whole tree.
      c.confirmed.base_seq = frame_seq
      for op in ops {
        match op {
          SetBoxStyle(view_id~, style~) =>
            match c.confirmed.views.get(view_id) {
              Some(cv) =>
                c.confirmed.views[view_id] = { ..cv, box_style: Some(style) }
              None => ()
            }
          SetShapedText(view_id~, text~) =>
            match c.confirmed.views.get(view_id) {
              Some(cv) =>
                c.confirmed.views[view_id] = { ..cv, shaped_text: Some(text) }
              None => ()
            }
          SetImage(view_id~, request_id~, tint_rgba~, source~) =>
            match c.confirmed.views.get(view_id) {
              Some(cv) =>
                c.confirmed.views[view_id] = {
                  ..cv,
                  image: Some((request_id, tint_rgba, source)),
                }
              None => ()
            }
          _ => ()
        }
      }
    } else {
      c.rebuild_confirmed_snapshot(frame_seq, preorder)
    }
    c.needs_full_sync = false
    c.viewport_dirty = false
    c.topology_dirty = false
    c.dirty_box_styles.clear()
    c.dirty_text_visuals.clear()
    c.dirty_images.clear()
    c.submitted_frames = c.submitted_frames + 1
    c.emitted_ops = c.emitted_ops + ops.length()
    c.emitted_bytes = c.emitted_bytes + encoded.length()
    c.last_frame_ops = ops.length()
    true
  } else {
    // Reject: keep confirmed snapshot untouched and require full resync on retry.
    c.needs_full_sync = true
    c.rejected_frames = c.rejected_frames + 1
    false
  }
}

///|
/// Reconnects the app to a fresh host generation & resource pool (`D-04`):
/// 1. Disposes every active `text_layout_scope` so `@layout` retires all adopted IDs.
/// 2. Synchronously drains `old_measurer` via `release_retired_shaped_texts`.
/// 3. Rebuilds layout text nodes in ascending sibling index order per container (`N-04`)
///    without re-running Run-Once business components (preserving `@delta` state).
/// 4. Resets confirmed baseline and marks `FLAG_FULL_SYNC` for the next `flush`.
pub fn UiApp::reconnect(
  self : UiApp,
  new_host_gen : Int32,
  width : Double,
  height : Double,
  scale : Double,
  old_measurer : &@layout.TextMeasurer,
  dark_mode? : Bool,
  safe_area? : SafeAreaInsets,
) -> Bool {
  let c = self.core
  guard !c.disposed &&
    new_host_gen > 0 &&
    is_finite_f64(width) &&
    width > 0.0 &&
    is_finite_f64(height) &&
    height > 0.0 &&
    is_finite_f64(scale) &&
    scale > 0.0 else {
    return false
  }
  // Pass 1: dispose every active text_layout_scope.
  for _, v in c.views {
    match v.text_layout_scope {
      Some(tscope) => {
        tscope.dispose()
        v.text_layout_scope = None
        v.text_layout_node = @layout.LayoutNodeId::invalid()
        if v.kind == @ui_wire.ViewKind::Text {
          v.layout_node = @layout.LayoutNodeId::invalid()
        }
      }
      None => ()
    }
  }
  // Pass 2: synchronously drain old pool before touching any new pool.
  ignore(c.engine.release_retired_shaped_texts(old_measurer))
  // Pass 3: rebuild text layout nodes in ascending sibling order per parent container.
  c.reconnect_rebuild_subtree(0)
  // Pass 4: switch host generation, update environment, and reset confirmed baseline.
  c.host_gen = new_host_gen
  c.last_submitted_seq = 0
  c.last_event_seq = 0
  c.queued_events.clear()
  c.confirmed.clear()
  c.viewport_w_val = width
  c.viewport_h_val = height
  c.scale_val = scale
  c.rt.batch(() => {
    c.viewport_w.set(width)
    c.viewport_h.set(height)
    c.scale_factor.set(scale)
    match dark_mode {
      Some(d) => c.dark_mode.set(d)
      None => ()
    }
    match safe_area {
      Some(sa) => c.safe_area.set(sa)
      None => ()
    }
  })
  ignore(
    c.engine.set_style(
      c.host_root_layout,
      @layout.flex_column().with_size(@layout.px(width), @layout.px(height)),
    ),
  )
  c.viewport_dirty = true
  c.needs_full_sync = true
  c.has_computed_layout_once = false
  c.reconnect_count = c.reconnect_count + 1
  c.scheduler.flush()
  true
}

///|
/// Disposes the root `OwnerScope` and immediately drains all retired `ShapedTextId`s
/// (supports direct teardown without a subsequent `flush`).
pub fn UiApp::dispose(self : UiApp, measurer : &@layout.TextMeasurer) -> Bool {
  let c = self.core
  if c.disposed {
    return false
  }
  c.disposed = true
  c.queued_events.clear()
  c.root_scope.dispose()
  c.scheduler.clear()
  ignore(c.engine.release_retired_shaped_texts(measurer))
  c.confirmed.clear()
  c.root_slots.clear()
  c.views.clear()
  c.press_handlers.clear()
  c.pointer_handlers.clear()
  c.image_loaded_handlers.clear()
  c.image_failed_handlers.clear()
  c.dirty_box_styles.clear()
  c.dirty_text_visuals.clear()
  c.dirty_images.clear()
  true
}

///|
pub fn UiApp::host_gen(self : UiApp) -> Int32 {
  self.core.host_gen
}

///|
pub fn UiApp::confirmed_base_seq(self : UiApp) -> Int32 {
  self.core.confirmed.base_seq
}

///|
pub fn UiApp::active_view_count(self : UiApp) -> Int32 {
  self.core.views.length()
}

///|
pub fn UiApp::active_callback_slot_count(self : UiApp) -> Int32 {
  let mut count = 0
  for _, s in self.core.press_handlers {
    if s.val is Some(_) {
      count = count + 1
    }
  }
  for _, s in self.core.pointer_handlers {
    if s.val is Some(_) {
      count = count + 1
    }
  }
  for _, s in self.core.image_loaded_handlers {
    if s.val is Some(_) {
      count = count + 1
    }
  }
  for _, s in self.core.image_failed_handlers {
    if s.val is Some(_) {
      count = count + 1
    }
  }
  count
}

///|
pub fn UiApp::runtime_diagnostics(self : UiApp) -> @delta.RetainedDiagnostics {
  self.core.rt.diagnostics()
}

///|
pub fn UiApp::layout_diagnostics(self : UiApp) -> @layout.RetainedDiagnostics {
  self.core.engine.diagnostics()
}

///|
pub fn UiApp::is_clean(self : UiApp) -> Bool {
  self.core.rt.diagnostics().is_clean() &&
  self.core.engine.diagnostics().is_clean() &&
  self.active_view_count() == 0 &&
  self.active_callback_slot_count() == 0
}

///|
pub fn UiApp::stats(self : UiApp) -> UiStats {
  let c = self.core
  {
    layout_solves: c.layout_solves,
    text_measures: c.text_measures,
    layout_cache_hits: c.layout_cache_hits,
    submitted_frames: c.submitted_frames,
    rejected_frames: c.rejected_frames,
    emitted_ops: c.emitted_ops,
    emitted_bytes: c.emitted_bytes,
    last_frame_ops: c.last_frame_ops,
    last_frame_layout_solves: c.last_frame_layout_solves,
    last_frame_text_measures: c.last_frame_text_measures,
    stale_image_events_ignored: c.stale_image_events_ignored,
    reconnect_count: c.reconnect_count,
  }
}
