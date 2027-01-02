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
  mut pointer_events : Bool
  mut clips_to_bounds : Bool
  mut blocks_pointer_events : Bool
  mut disabled : Bool
  mut hidden : Bool
  mut hit_slop_top : Double
  mut hit_slop_left : Double
  mut hit_slop_bottom : Double
  mut hit_slop_right : Double
  mut pressed_opacity : Double
  mut test_id : String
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
    pointer_events: false,
    clips_to_bounds: false,
    blocks_pointer_events: false,
    disabled: false,
    hidden: false,
    hit_slop_top: 0.0,
    hit_slop_left: 0.0,
    hit_slop_bottom: 0.0,
    hit_slop_right: 0.0,
    pressed_opacity: 1.0,
    test_id: "",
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
    pointer_events=self.pointer_events,
    clips_to_bounds=self.clips_to_bounds,
    blocks_pointer_events=self.blocks_pointer_events,
    disabled=self.disabled,
    hidden=self.hidden,
    hit_slop_top=self.hit_slop_top,
    hit_slop_left=self.hit_slop_left,
    hit_slop_bottom=self.hit_slop_bottom,
    hit_slop_right=self.hit_slop_right,
    pressed_opacity=self.pressed_opacity,
    test_id=self.test_id,
  )
}

///|
priv struct ScrollState {
  mut horizontal_enabled : Bool
  mut vertical_enabled : Bool
  mut content_width : Double
  mut content_height : Double
  mut offset_x : Double
  mut offset_y : Double
  mut pending_offset_correction : Bool
  mut has_custom_content_size : Bool
  mut align_items_start : Bool
  mut on_scroll_slot : @delta.ScopedCallback[ScrollEvent, Unit]?
  mut on_scroll_internal : ((ScrollEvent) -> Unit)?
}

///|
fn ScrollState::new() -> ScrollState {
  {
    horizontal_enabled: false,
    vertical_enabled: true,
    content_width: 0.0,
    content_height: 0.0,
    offset_x: 0.0,
    offset_y: 0.0,
    pending_offset_correction: false,
    has_custom_content_size: false,
    align_items_start: false,
    on_scroll_slot: None,
    on_scroll_internal: None,
  }
}

///|
fn ScrollState::to_wire(
  self : ScrollState,
  force_offset_correction~ : Bool = false,
) -> @ui_wire.WireScrollProps {
  let apply_corr = self.pending_offset_correction ||
    (force_offset_correction && (self.offset_x > 0.0 || self.offset_y > 0.0))
  @ui_wire.WireScrollProps::new(
    apply_offset_correction=apply_corr,
    horizontal_enabled=self.horizontal_enabled,
    vertical_enabled=self.vertical_enabled,
    content_width=self.content_width,
    content_height=self.content_height,
    offset_x=self.offset_x,
    offset_y=self.offset_y,
  )
}

///|
priv struct TextInputRecord {
  multiline : Bool
  mut editable : Bool
  mut secure : Bool
  mut autocorrect : Bool
  mut autofill_kind : @ui_wire.AutofillKind
  mut keyboard_type : @ui_wire.KeyboardType
  mut return_key_type : @ui_wire.ReturnKeyType
  mut text_rgba : UInt32
  mut font_size : Double
  mut placeholder : String
  mut native_version : Int32
  mut live_text : String
  mut sel_start : Int32
  mut sel_end : Int32
  mut marked_start : Int32
  mut marked_end : Int32
  mut focused : Bool
  mut pending_write : (String, Int32)?
  mut apply_text_selection : Bool
  mut props_basis_version : Int32
  mut initialized_value : Bool
  mut value_effect : @delta.EffectHandle?
  mut placeholder_effect : @delta.EffectHandle?
  mut text_color_effect : @delta.EffectHandle?
  mut on_change_slot : @delta.ScopedCallback[String, Unit]?
  mut on_state_change_slot : @delta.ScopedCallback[TextInputState, Unit]?
  mut on_focus_slot : @delta.ScopedCallback[Bool, Unit]?
  mut on_submit_slot : @delta.ScopedAction?
}

///|
fn TextInputRecord::new(multiline : Bool) -> TextInputRecord {
  {
    multiline,
    editable: true,
    secure: false,
    autocorrect: false,
    autofill_kind: @ui_wire.AutofillKind::None,
    keyboard_type: @ui_wire.KeyboardType::Default,
    return_key_type: @ui_wire.ReturnKeyType::Default,
    text_rgba: Color::rgb(24, 28, 36).to_rgba_u32(),
    font_size: 15.0,
    placeholder: "",
    native_version: 0,
    live_text: "",
    sel_start: 0,
    sel_end: 0,
    marked_start: -1,
    marked_end: -1,
    focused: false,
    pending_write: None,
    apply_text_selection: true,
    props_basis_version: 0,
    initialized_value: false,
    value_effect: None,
    placeholder_effect: None,
    text_color_effect: None,
    on_change_slot: None,
    on_state_change_slot: None,
    on_focus_slot: None,
    on_submit_slot: None,
  }
}

///|
fn TextInputRecord::to_state(self : TextInputRecord) -> TextInputState {
  {
    text: self.live_text,
    version: self.native_version,
    sel_start: self.sel_start,
    sel_end: self.sel_end,
    marked_start: self.marked_start,
    marked_end: self.marked_end,
    focused: self.focused,
  }
}

///|
fn TextInputRecord::to_wire(
  self : TextInputRecord,
  font_scale~ : Double = 1.0,
  force_apply~ : Bool = false,
) -> @ui_wire.WireTextInputProps {
  let bv = if force_apply {
    self.native_version.max(self.props_basis_version)
  } else {
    self.props_basis_version
  }
  @ui_wire.WireTextInputProps::new(
    basis_version=bv,
    sel_start=self.sel_start,
    sel_end=self.sel_end,
    marked_start=self.marked_start,
    marked_end=self.marked_end,
    focused=self.focused,
    multiline=self.multiline,
    apply_text_selection=force_apply || self.apply_text_selection,
    editable=self.editable,
    secure=self.secure,
    autocorrect=self.autocorrect,
    autofill_kind=self.autofill_kind,
    keyboard_type=self.keyboard_type,
    return_key_type=self.return_key_type,
    text_rgba=self.text_rgba,
    font_size=self.font_size * font_scale,
    text=self.live_text,
    placeholder=self.placeholder,
  )
}

///|
priv struct VirtualListHook {
  prepare_pass : () -> Bool
  measure_and_reconcile_pass : () -> Bool
  finalize_scroll_props : () -> Unit
  on_frame_accepted : () -> Unit
  dispose_departing_for_reconnect : () -> Unit
  get_stats : () -> VirtualListStats
  on_scroll_to : (Double, Double) -> Unit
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
  mut text_fn : @delta.ScopedCell[() -> String]?
  text_style : Ref[@layout.TextStyle]
  mut text_align : TextAlign
  mut text_ellipsis : Bool
  mut base_font_family : String
  mut text_rgba : UInt32
  mut image_source : String
  mut image_request_id : Int32
  mut image_tint : UInt32
  intrinsic_size : Ref[(Double, Double)?]
  mut bg_effect : @delta.EffectHandle?
  mut border_effect : @delta.EffectHandle?
  mut opacity_effect : @delta.EffectHandle?
  mut a11y_effect : @delta.EffectHandle?
  mut disabled_effect : @delta.EffectHandle?
  mut hidden_effect : @delta.EffectHandle?
  mut text_color_effect : @delta.EffectHandle?
  mut font_weight_effect : @delta.EffectHandle?
  mut image_tint_effect : @delta.EffectHandle?
  mut press_slot : @delta.ScopedAction?
  mut press_state_slot : @delta.ScopedCallback[Bool, Unit]?
  mut is_pressed : Bool
  mut pointer_slot : @delta.ScopedCallback[PointerEvent, Unit]?
  mut image_loaded_slot : @delta.ScopedCallback[(Double, Double), Unit]?
  mut image_failed_slot : @delta.ScopedAction?
  mut scroll_state : ScrollState?
  mut text_input : TextInputRecord?
}

///|
priv struct ConfirmedView {
  children : Array[Int32]
  rect : @ui_wire.WireRect?
  box_style : @ui_wire.WireBoxStyle?
  shaped_text : @ui_wire.WireShapedText?
  image : (Int32, UInt32, String)?
  scroll_props : @ui_wire.WireScrollProps?
  text_input_props : @ui_wire.WireTextInputProps?
  nav_overlay_props : @ui_wire.WireNavOverlayProps?
  canvas_active_text_ids : Array[Int32]
  canvas_a11y_nodes : Array[@ui_wire.WireCanvasA11yNode]
}

///|
priv struct RegisteredImageRecord {
  id : Int32
  format : @ui_wire.WireImageFormat
  width : Int32
  height : Int32
  payload : Bytes
}

///|
priv struct ConfirmedHostState {
  mut base_seq : Int32
  views : Map[Int32, ConfirmedView]
  mut root_children : Array[Int32]
  registered_images : Map[Int32, Unit]
}

///|
fn ConfirmedHostState::new() -> ConfirmedHostState {
  { base_seq: 0, views: {}, root_children: [], registered_images: {}, }
}

///|
fn ConfirmedHostState::clear(self : ConfirmedHostState) -> Unit {
  self.base_seq = 0
  self.views.clear()
  self.root_children = []
  self.registered_images.clear()
}

///|
/// Internal scheduler wrapper that coalesces out-of-frame reactive dirty edges
/// into a single `wake_handler` invocation while suppressing wakes during
/// `mount`, `reconnect`, `flush`, and `dispose` (`D-03`, `REQ-02`).
priv struct WakingQueueScheduler {
  inner : @delta.QueueScheduler
  suppress_auto_wake : Ref[Bool]
  wake_pending : Ref[Bool]
  missed_wake : Ref[Bool]
  on_wake : Ref[(() -> Unit)?]
}

///|
fn WakingQueueScheduler::new(
  on_wake : Ref[(() -> Unit)?],
) -> WakingQueueScheduler {
  {
    inner: @delta.QueueScheduler::new(),
    suppress_auto_wake: Ref(true),
    wake_pending: Ref(false),
    missed_wake: Ref(false),
    on_wake,
  }
}

///|
fn WakingQueueScheduler::notify_dirty_outside_flush(
  self : WakingQueueScheduler,
) -> Unit {
  if !self.suppress_auto_wake.val && !self.wake_pending.val {
    match self.on_wake.val {
      Some(f) => {
        self.wake_pending.val = true
        self.missed_wake.val = false
        f()
      }
      None => self.missed_wake.val = true
    }
  }
}

///|
fn WakingQueueScheduler::flush(self : WakingQueueScheduler) -> Unit {
  self.inner.flush()
}

///|
fn WakingQueueScheduler::clear(self : WakingQueueScheduler) -> Unit {
  self.inner.clear()
}

///|
impl @delta.Scheduler for WakingQueueScheduler with fn schedule(self, task) {
  @delta.Scheduler::schedule(self.inner, task)
  self.notify_dirty_outside_flush()
}

///|
impl @delta.Scheduler for WakingQueueScheduler with fn epoch(self) {
  @delta.Scheduler::epoch(self.inner)
}

///|
priv struct UiCore {
  rt : @delta.Runtime
  scheduler : WakingQueueScheduler
  engine : @layout.LayoutEngine
  root_scope : @delta.OwnerScope
  host_root_layout : @layout.LayoutNodeId
  mut host_gen : Int32
  mut last_submitted_seq : Int32
  mut last_event_seq : Int32
  mut viewport_w_val : Double
  mut viewport_h_val : Double
  mut scale_val : Double
  mut keyboard_inset_val : Double
  mut font_scale_val : Double
  viewport_w : @delta.Atom[Double]
  viewport_h : @delta.Atom[Double]
  scale_factor : @delta.Atom[Double]
  dark_mode : @delta.Atom[Bool]
  safe_area : @delta.Atom[SafeAreaInsets]
  keyboard_inset : @delta.Atom[Double]
  font_scale : @delta.Atom[Double]
  mut next_view_id : Int32
  mut next_slot_id : Int32
  mut next_image_request_id : Int32
  mut next_image_id : Int32
  mut next_haptic_seq : Int32
  pending_haptics : Array[(Int32, @ui_wire.HapticKind, Int32)]
  registered_images : Map[Int32, RegisteredImageRecord]
  mut images_dirty : Bool
  views : Map[Int32, ViewRecord]
  root_slots : Array[ChildSlot]
  press_handlers : Map[Int32, @delta.ScopedAction]
  press_state_handlers : Map[Int32, @delta.ScopedCallback[Bool, Unit]]
  pointer_handlers : Map[Int32, @delta.ScopedCallback[PointerEvent, Unit]]
  image_loaded_handlers : Map[
    Int32,
    @delta.ScopedCallback[(Double, Double), Unit],
  ]
  image_failed_handlers : Map[Int32, @delta.ScopedAction]
  scroll_handlers : Map[Int32, @delta.ScopedCallback[ScrollEvent, Unit]]
  text_input_change_handlers : Map[Int32, @delta.ScopedCallback[String, Unit]]
  text_input_state_handlers : Map[
    Int32,
    @delta.ScopedCallback[TextInputState, Unit],
  ]
  text_input_focus_handlers : Map[Int32, @delta.ScopedCallback[Bool, Unit]]
  text_input_submit_handlers : Map[Int32, @delta.ScopedAction]
  virtual_lists : Map[Int32, VirtualListHook]
  nav_overlays : Map[Int32, NavOverlayRecord]
  canvases : Map[Int32, CanvasRecord]
  dirty_box_styles : Map[Int32, Unit]
  dirty_text_visuals : Map[Int32, Unit]
  dirty_images : Map[Int32, Unit]
  dirty_scroll_props : Map[Int32, Unit]
  dirty_text_inputs : Map[Int32, Unit]
  dirty_nav_overlays : Map[Int32, Unit]
  dirty_canvases : Map[Int32, Unit]
  pending_canvas_layout_releases : Array[Int32]
  mut canvas_teardown_clean_ok : Bool
  mut virtual_list_dirty : Bool
  mut plain_scroll_kb_dirty : Bool
  mut stale_text_writes_ignored : Int32
  mut topology_dirty : Bool
  mut viewport_dirty : Bool
  mut needs_full_sync : Bool
  mut has_computed_layout_once : Bool
  mut in_departing_cleanup : Bool
  mut disposed : Bool
  wake_handler : Ref[(() -> Unit)?]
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
fn remove_direct_from_slots(
  slots : Array[ChildSlot],
  target_id : Int32,
) -> Bool {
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
fn index_of_direct_in_slots(
  slots : Array[ChildSlot],
  target_id : Int32,
) -> Int32 {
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
fn UiCore::parent_layout(
  self : UiCore,
  parent_id : Int32,
) -> @layout.LayoutNodeId {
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
  } else if record.kind == @ui_wire.ViewKind::ScrollView {
    match record.scroll_state {
      Some(ss) => {
        if ss.horizontal_enabled {
          style = style.with_overflow_x(@layout.Overflow::Scroll)
        }
        if ss.vertical_enabled {
          style = style.with_overflow_y(@layout.Overflow::Scroll)
          if style.height().is_auto() &&
            style.flex_grow() > 0.0 &&
            style.flex_basis().is_auto() {
            style = style
              .with_flex_basis(@layout.px(0.0))
              .with_min_height(@layout.px(0.0))
          }
        }
        if ss.align_items_start {
          style = style.with_align_items(@layout.AlignItems::FlexStart)
        }
      }
      None => style = style.with_overflow_y(@layout.Overflow::Scroll)
    }
  }
  if record.visual.hidden {
    style = style.with_display(@layout.Display::None)
  }
  style
}

///|
fn UiCore::apply_view_layout_style(self : UiCore, record : ViewRecord) -> Unit {
  guard record.layout_node.is_valid() else { return }
  self.rt.untrack(() => {
    match record.style_source.val {
      Static(s) =>
        ignore(
          self.engine.set_style(
            record.layout_node,
            UiCore::resolve_box_style(record, s),
          ),
        )
      Reactive(getter) =>
        record.owner.with_scope(() => {
          ignore(
            self.engine.bind_style(
              record.layout_node,
              scheduler=self.scheduler,
              () => {
                let s = getter()
                record.base_style.val = s
                UiCore::resolve_box_style(record, s)
              },
            ),
          )
        })
    }
  })
}

///|
fn UiCore::collect_effectively_hidden(self : UiCore) -> Map[Int32, Unit] {
  let hidden : Map[Int32, Unit] = Map([])
  fn walk(parent_id : Int32, anc_hidden : Bool) -> Unit {
    let kids = self.flattened_children(parent_id)
    for cid in kids {
      match self.views.get(cid) {
        Some(v) => {
          let is_hidden = anc_hidden || v.visual.hidden
          if is_hidden {
            hidden[cid] = ()
          }
          walk(cid, is_hidden)
        }
        None => ()
      }
    }
  }
  walk(0, false)
  hidden
}

///|
fn UiCore::is_view_effectively_hidden(self : UiCore, target_id : Int32) -> Bool {
  fn walk(parent_id : Int32, anc_hidden : Bool) -> Bool? {
    let kids = self.flattened_children(parent_id)
    for cid in kids {
      match self.views.get(cid) {
        Some(v) => {
          let is_hidden = anc_hidden || v.visual.hidden
          if cid == target_id {
            return Some(is_hidden)
          }
          match walk(cid, is_hidden) {
            Some(res) => return Some(res)
            None => ()
          }
        }
        None => ()
      }
    }
    None
  }
  walk(0, false).unwrap_or(false)
}

///|
fn has_nonzero_scroll_state(record : ViewRecord) -> Bool {
  match record.scroll_state {
    Some(ss) =>
      ss.content_width > 0.0 ||
      ss.content_height > 0.0 ||
      ss.offset_x > 0.0 ||
      ss.offset_y > 0.0
    None => false
  }
}

///|
fn UiCore::apply_image_layout_style(self : UiCore, record : ViewRecord) -> Unit {
  if record.layout_node.is_valid() {
    let resolved = UiCore::resolve_box_style(record, record.base_style.val)
    ignore(self.engine.set_style(record.layout_node, resolved))
  }
}

///|
fn scaled_text_style(
  core : UiCore,
  ts : @layout.TextStyle,
) -> @layout.TextStyle {
  let fs = core.font_scale.get()
  if fs == 1.0 {
    ts
  } else {
    ts.with_font_size(ts.font_size() * fs)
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
  let init_ts = if self.font_scale_val == 1.0 {
    record.text_style.val
  } else {
    record.text_style.val.with_font_size(
      record.text_style.val.font_size() * self.font_scale_val,
    )
  }
  let node = self.engine.create_text_node(
    "",
    text_style=init_ts,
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
  let text_fn_cell = record.text_fn
  let ts_ref = record.text_style
  ignore(
    self.engine.bind_text(node, scheduler=self.scheduler, () => {
      let s = match text_fn_cell {
        Some(cell) =>
          match cell.get() {
            Some(f) => f()
            None => ""
          }
        None => ""
      }
      (s, scaled_text_style(self, ts_ref.val))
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
  let init_ts = if self.font_scale_val == 1.0 {
    record.text_style.val
  } else {
    record.text_style.val.with_font_size(
      record.text_style.val.font_size() * self.font_scale_val,
    )
  }
  let node = self.engine.create_text_node(
    "",
    text_style=init_ts,
    user_tag=0UL,
    owner=tscope,
  )
  record.text_layout_node = node
  ignore(self.engine.insert_child_at(record.layout_node, 0, node))
  let text_fn_cell = record.text_fn
  let ts_ref = record.text_style
  ignore(
    self.engine.bind_text(node, scheduler=self.scheduler, () => {
      let s = match text_fn_cell {
        Some(cell) =>
          match cell.get() {
            Some(f) => f()
            None => ""
          }
        None => ""
      }
      (s, scaled_text_style(self, ts_ref.val))
    }),
  )
}

///|
fn bind_scoped_action(
  rt : @delta.Runtime,
  owner : @delta.OwnerScope,
  existing : @delta.ScopedAction?,
  handler : () -> Unit,
) -> @delta.ScopedAction? {
  match existing {
    Some(slot) => {
      ignore(slot.set(handler))
      if slot.is_alive() {
        Some(slot)
      } else {
        None
      }
    }
    None => {
      let slot = @delta.ScopedAction::new(rt, handler, owner~)
      if slot.is_alive() {
        Some(slot)
      } else {
        None
      }
    }
  }
}

///|
fn[A] bind_scoped_callback(
  rt : @delta.Runtime,
  owner : @delta.OwnerScope,
  existing : @delta.ScopedCallback[A, Unit]?,
  handler : (A) -> Unit,
) -> @delta.ScopedCallback[A, Unit]? {
  match existing {
    Some(slot) => {
      ignore(slot.set(handler))
      if slot.is_alive() {
        Some(slot)
      } else {
        None
      }
    }
    None => {
      let slot = @delta.ScopedCallback::new(rt, handler, owner~)
      if slot.is_alive() {
        Some(slot)
      } else {
        None
      }
    }
  }
}

///|
fn[T] bind_scoped_cell(
  rt : @delta.Runtime,
  owner : @delta.OwnerScope,
  existing : @delta.ScopedCell[T]?,
  value : T,
) -> @delta.ScopedCell[T]? {
  match existing {
    Some(cell) => {
      ignore(cell.set(value))
      if cell.is_alive() {
        Some(cell)
      } else {
        None
      }
    }
    None => {
      let cell = @delta.ScopedCell::new(rt, value, owner~)
      if cell.is_alive() {
        Some(cell)
      } else {
        None
      }
    }
  }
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
    self.dirty_scroll_props.remove(vid)
    self.dirty_text_inputs.remove(vid)
    // Explicitly clear every closure slot and effect handle to break Perceus RC cycles.
    record.style_effect = None
    record.bg_effect = None
    record.border_effect = None
    record.opacity_effect = None
    record.a11y_effect = None
    record.disabled_effect = None
    record.hidden_effect = None
    record.text_color_effect = None
    record.font_weight_effect = None
    record.image_tint_effect = None
    match record.text_fn {
      Some(c) => c.clear()
      None => ()
    }
    record.text_fn = None
    record.style_source.val = StyleSource::Static(@layout.flex_column())
    match record.press_slot {
      Some(s) => s.clear()
      None => ()
    }
    record.press_slot = None
    match record.press_state_slot {
      Some(s) => s.clear()
      None => ()
    }
    record.press_state_slot = None
    record.is_pressed = false
    match record.pointer_slot {
      Some(s) => s.clear()
      None => ()
    }
    record.pointer_slot = None
    match record.image_loaded_slot {
      Some(s) => s.clear()
      None => ()
    }
    record.image_loaded_slot = None
    match record.image_failed_slot {
      Some(s) => s.clear()
      None => ()
    }
    record.image_failed_slot = None
    match record.scroll_state {
      Some(ss) => {
        match ss.on_scroll_slot {
          Some(s) => s.clear()
          None => ()
        }
        ss.on_scroll_slot = None
        ss.on_scroll_internal = None
      }
      None => ()
    }
    match record.text_input {
      Some(ti) => {
        if ti.focused {
          self.plain_scroll_kb_dirty = true
        }
        match ti.on_change_slot {
          Some(s) => s.clear()
          None => ()
        }
        match ti.on_state_change_slot {
          Some(s) => s.clear()
          None => ()
        }
        match ti.on_focus_slot {
          Some(s) => s.clear()
          None => ()
        }
        match ti.on_submit_slot {
          Some(s) => s.clear()
          None => ()
        }
        ti.on_change_slot = None
        ti.on_state_change_slot = None
        ti.on_focus_slot = None
        ti.on_submit_slot = None
        ti.value_effect = None
        ti.placeholder_effect = None
        ti.text_color_effect = None
      }
      None => ()
    }
    self.press_handlers.remove(vid)
    self.press_state_handlers.remove(vid)
    self.pointer_handlers.remove(vid)
    self.image_loaded_handlers.remove(vid)
    self.image_failed_handlers.remove(vid)
    self.scroll_handlers.remove(vid)
    self.text_input_change_handlers.remove(vid)
    self.text_input_state_handlers.remove(vid)
    self.text_input_focus_handlers.remove(vid)
    self.text_input_submit_handlers.remove(vid)
    self.virtual_lists.remove(vid)
    record.text_layout_scope = None
    record.layout_node = @layout.LayoutNodeId::invalid()
    record.text_layout_node = @layout.LayoutNodeId::invalid()
    if !self.in_departing_cleanup {
      self.topology_dirty = true
    }
  })
}

///|
fn UiCore::notify_dirty_outside_flush(self : UiCore) -> Unit {
  if !self.disposed {
    self.scheduler.notify_dirty_outside_flush()
  }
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
fn UiCore::allocate_image_id(self : UiCore) -> Int32 {
  let mut id = self.next_image_id
  if id <= 0 {
    id = 1
  }
  while self.registered_images.contains(id) {
    id = if id == @ui_wire.MAX_IMAGE_ID { 1 } else { id + 1 }
  }
  self.next_image_id = if id == @ui_wire.MAX_IMAGE_ID { 1 } else { id + 1 }
  id
}

///|
fn UiCore::register_image_internal(
  self : UiCore,
  data : ImageData,
  owner : @delta.OwnerScope,
) -> ImageHandle {
  if self.disposed || !owner.is_alive() {
    return ImageHandle::invalid()
  }
  let (format, width, height, payload) = match data {
    ImageData::Png(bytes) => {
      if bytes.length() < 8 || bytes.length() > @ui_wire.MAX_IMAGE_ID - 64 {
        return ImageHandle::invalid()
      }
      (@ui_wire.WireImageFormat::Png, 0, 0, bytes)
    }
    ImageData::Rgba8(width~, height~, pixels~) => {
      if width <= 0 ||
        width > @ui_wire.MAX_IMAGE_DIM ||
        height <= 0 ||
        height > @ui_wire.MAX_IMAGE_DIM {
        return ImageHandle::invalid()
      }
      let expected = width.to_int64() * height.to_int64() * 4L
      if pixels.length().to_int64() != expected {
        return ImageHandle::invalid()
      }
      (@ui_wire.WireImageFormat::Rgba8, width, height, pixels)
    }
  }
  let id = self.allocate_image_id()
  self.registered_images[id] = { id, format, width, height, payload, }
  self.images_dirty = true
  self.notify_dirty_outside_flush()
  owner.on_cleanup(() => ignore(self.unregister_image_internal(id)))
  { id, }
}

///|
fn UiCore::unregister_image_internal(self : UiCore, id : Int32) -> Bool {
  if id <= 0 || !self.registered_images.contains(id) {
    return false
  }
  self.registered_images.remove(id)
  self.images_dirty = true
  self.notify_dirty_outside_flush()
  true
}

///|
fn UiCore::sorted_registered_image_ids(self : UiCore) -> Array[Int32] {
  let ids : Array[Int32] = []
  for id, _ in self.registered_images {
    ids.push(id)
  }
  ids.sort()
  ids
}

///|
fn UiCore::sync_confirmed_registered_images(self : UiCore) -> Unit {
  self.confirmed.registered_images.clear()
  for id, _ in self.registered_images {
    self.confirmed.registered_images[id] = ()
  }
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
    Some(frame) => frame.shaped_text_id().to_pool_index().unwrap_or(0)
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
fn UiCore::current_view_image(record : ViewRecord) -> (Int32, UInt32, String)? {
  if record.kind != @ui_wire.ViewKind::Image {
    return None
  }
  Some((record.image_request_id, record.image_tint, record.image_source))
}

///|
fn UiCore::current_view_scroll_props(
  record : ViewRecord,
  force_offset_correction~ : Bool = false,
) -> @ui_wire.WireScrollProps? {
  if record.kind != @ui_wire.ViewKind::ScrollView {
    return None
  }
  match record.scroll_state {
    Some(ss) => Some(ss.to_wire(force_offset_correction~))
    None => None
  }
}

///|
fn UiCore::current_view_text_input_props(
  self : UiCore,
  record : ViewRecord,
  force_apply~ : Bool = false,
) -> @ui_wire.WireTextInputProps? {
  if record.kind != @ui_wire.ViewKind::TextField &&
    record.kind != @ui_wire.ViewKind::MultilineTextField {
    return None
  }
  match record.text_input {
    Some(ti) => Some(ti.to_wire(font_scale=self.font_scale_val, force_apply~))
    None => None
  }
}

///|
fn UiCore::current_view_nav_overlay_props(
  self : UiCore,
  record : ViewRecord,
  include_restore_focus~ : Bool = true,
) -> @ui_wire.WireNavOverlayProps? {
  if record.kind != @ui_wire.ViewKind::NavigationStack &&
    record.kind != @ui_wire.ViewKind::BottomSheet &&
    record.kind != @ui_wire.ViewKind::ModalDialog {
    return None
  }
  match self.nav_overlays.get(record.id) {
    Some(o) => Some(o.to_wire(include_restore_focus~))
    None => None
  }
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
  hidden_set : Map[Int32, Unit],
  full_sync : Bool,
  canvas_active_texts : Map[Int32, Array[Int32]],
  canvas_a11y : Map[Int32, Array[@ui_wire.WireCanvasA11yNode]],
) -> Unit {
  let prev_views = self.confirmed.views.copy()
  self.confirmed.views.clear()
  self.confirmed.base_seq = frame_seq
  self.confirmed.root_children = self.flattened_children(0)
  for vid in preorder {
    match self.views.get(vid) {
      Some(v) => {
        let freeze_scroll_view = hidden_set.contains(vid) &&
          v.kind == @ui_wire.ViewKind::ScrollView
        let emit_frozen_scroll_sync = freeze_scroll_view &&
          full_sync &&
          has_nonzero_scroll_state(v)
        if !freeze_scroll_view || emit_frozen_scroll_sync {
          match v.scroll_state {
            Some(ss) => ss.pending_offset_correction = false
            None => ()
          }
        }
        match v.text_input {
          Some(ti) => ti.apply_text_selection = false
          None => ()
        }
        let prev_cv = prev_views.get(vid)
        let active_texts = match canvas_active_texts.get(vid) {
          Some(ids) => ids
          None =>
            match prev_cv {
              Some(p) => p.canvas_active_text_ids
              None => []
            }
        }
        let a11y_nodes = match canvas_a11y.get(vid) {
          Some(nodes) => nodes
          None =>
            match prev_cv {
              Some(p) => p.canvas_a11y_nodes
              None => []
            }
        }
        let rect_opt = if freeze_scroll_view {
          match prev_cv {
            Some(p) => p.rect
            None => None
          }
        } else {
          Some(self.current_view_rect(v))
        }
        let scroll_props_opt = if freeze_scroll_view && !emit_frozen_scroll_sync {
          match prev_cv {
            Some(p) => p.scroll_props
            None => None
          }
        } else {
          UiCore::current_view_scroll_props(v)
        }
        self.confirmed.views[vid] = {
          children: self.flattened_children(vid),
          rect: rect_opt,
          box_style: Some(v.visual.to_wire()),
          shaped_text: self.current_view_shaped_text(v),
          image: UiCore::current_view_image(v),
          scroll_props: scroll_props_opt,
          text_input_props: self.current_view_text_input_props(v),
          nav_overlay_props: self.current_view_nav_overlay_props(
            v,
            include_restore_focus=false,
          ),
          canvas_active_text_ids: active_texts,
          canvas_a11y_nodes: a11y_nodes,
        }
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
  let kb = env.keyboard_inset()
  let fs = env.font_scale()
  let dims_changed = w != self.viewport_w_val ||
    h != self.viewport_h_val ||
    s != self.scale_val
  let scale_changed = s != self.scale_val
  let kb_changed = kb != self.keyboard_inset_val
  let font_scale_changed = fs != self.font_scale_val
  self.viewport_w_val = w
  self.viewport_h_val = h
  self.scale_val = s
  self.keyboard_inset_val = kb
  self.font_scale_val = fs
  if kb_changed {
    self.plain_scroll_kb_dirty = true
  }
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
    self.keyboard_inset.set(kb)
    self.font_scale.set(fs)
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
  if scale_changed || font_scale_changed {
    for vid, v in self.views {
      if v.text_layout_node.is_valid() {
        ignore(self.engine.invalidate_text_measurement(v.text_layout_node))
      }
      if font_scale_changed && v.text_input is Some(_) {
        self.dirty_text_inputs[vid] = ()
      }
    }
  }
  if scale_changed || font_scale_changed {
    for vid, canvas in self.canvases {
      if !canvas.detached {
        if scale_changed {
          canvas.pending_full_redraw = true
        }
        canvas.dirty = true
        self.dirty_canvases[vid] = ()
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
      match self.views.get(event.view_id) {
        Some(v) if v.visual.disabled => false
        _ =>
          match self.press_handlers.get(event.view_id) {
            Some(slot) => slot.run()
            None => false
          }
      }
    PointerDown(pt) => {
      let view_opt = self.views.get(event.view_id)
      match view_opt {
        Some(v) if v.visual.disabled => return false
        _ => ()
      }
      let mut handled = false
      match view_opt {
        Some(v) if !v.is_pressed =>
          match self.press_state_handlers.get(event.view_id) {
            Some(slot) => {
              v.is_pressed = true
              if slot.call(true) is Some(_) {
                handled = true
              }
            }
            None => ()
          }
        _ => ()
      }
      match self.pointer_handlers.get(event.view_id) {
        Some(slot) =>
          if slot.call(PointerEvent::new(PointerKind::Down, pt.x(), pt.y()))
            is Some(_) {
            handled = true
          }
        None => ()
      }
      handled
    }
    PointerUp(pt) => {
      let view_opt = self.views.get(event.view_id)
      match view_opt {
        Some(v) if v.visual.disabled => return false
        _ => ()
      }
      let mut handled = false
      match view_opt {
        Some(v) if v.is_pressed => {
          v.is_pressed = false
          match self.press_state_handlers.get(event.view_id) {
            Some(slot) => if slot.call(false) is Some(_) { handled = true }
            None => ()
          }
        }
        _ => ()
      }
      match self.pointer_handlers.get(event.view_id) {
        Some(slot) =>
          if slot.call(PointerEvent::new(PointerKind::Up, pt.x(), pt.y()))
            is Some(_) {
            handled = true
          }
        None => ()
      }
      handled
    }
    PointerCancel(pt) => {
      let view_opt = self.views.get(event.view_id)
      match view_opt {
        Some(v) if v.visual.disabled => return false
        _ => ()
      }
      let mut handled = false
      match view_opt {
        Some(v) if v.is_pressed => {
          v.is_pressed = false
          match self.press_state_handlers.get(event.view_id) {
            Some(slot) => if slot.call(false) is Some(_) { handled = true }
            None => ()
          }
        }
        _ => ()
      }
      match self.pointer_handlers.get(event.view_id) {
        Some(slot) =>
          if slot.call(PointerEvent::new(PointerKind::Cancel, pt.x(), pt.y()))
            is Some(_) {
            handled = true
          }
        None => ()
      }
      handled
    }
    ImageLoaded(request_id~, size~) =>
      match self.views.get(event.view_id) {
        Some(v) if v.kind == @ui_wire.ViewKind::Image &&
          v.image_request_id == request_id => {
          v.intrinsic_size.val = Some((size.width(), size.height()))
          self.apply_image_layout_style(v)
          match self.image_loaded_handlers.get(event.view_id) {
            Some(slot) => ignore(slot.call((size.width(), size.height())))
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
            Some(slot) => ignore(slot.run())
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
    ScrollChanged(ev) =>
      match self.views.get(event.view_id) {
        Some(v) if v.kind == @ui_wire.ViewKind::ScrollView =>
          match v.scroll_state {
            Some(ss) => {
              ss.offset_x = ev.offset_x()
              ss.offset_y = ev.offset_y()
              ss.pending_offset_correction = false
              // Sync host-confirmed offset so user scroll never echoes back SetScrollProps.
              match self.confirmed.views.get(event.view_id) {
                Some(cv) =>
                  match cv.scroll_props {
                    Some(prev_sp) =>
                      self.confirmed.views[event.view_id] = {
                        ..cv,
                        scroll_props: Some(
                          @ui_wire.WireScrollProps::new(
                            apply_offset_correction=false,
                            horizontal_enabled=prev_sp.horizontal_enabled(),
                            vertical_enabled=prev_sp.vertical_enabled(),
                            content_width=prev_sp.content_width(),
                            content_height=prev_sp.content_height(),
                            offset_x=ss.offset_x,
                            offset_y=ss.offset_y,
                          ),
                        ),
                      }
                    None => ()
                  }
                None => ()
              }
              let scroll_ev = ScrollEvent::new(
                offset_x=ev.offset_x(),
                offset_y=ev.offset_y(),
                viewport_w=ev.viewport_w(),
                viewport_h=ev.viewport_h(),
                dragging=ev.dragging(),
                decelerating=ev.decelerating(),
              )
              match ss.on_scroll_internal {
                Some(cb) => cb(scroll_ev)
                None => ()
              }
              match ss.on_scroll_slot {
                Some(slot) => ignore(slot.call(scroll_ev))
                None => ()
              }
              true
            }
            None => false
          }
        _ => false
      }
    TextInputSnapshot(snap) =>
      match self.views.get(event.view_id) {
        Some(v) if v.kind == @ui_wire.ViewKind::TextField ||
          v.kind == @ui_wire.ViewKind::MultilineTextField =>
          self.apply_native_text_snapshot(v, snap)
        _ => false
      }
    TextInputFocus(focused~) =>
      match self.views.get(event.view_id) {
        Some(v) if v.kind == @ui_wire.ViewKind::TextField ||
          v.kind == @ui_wire.ViewKind::MultilineTextField =>
          self.apply_native_text_focus(v, focused)
        _ => false
      }
    NavTransaction(tx) =>
      match self.nav_overlays.get(event.view_id) {
        Some(overlay) => overlay.handle_transaction(tx)
        None => false
      }
    CanvasA11yAction(action~, item_id~) =>
      match self.canvases.get(event.view_id) {
        Some(canvas) if !canvas.detached =>
          match canvas.on_a11y_action_slot {
            Some(slot) =>
              match slot.call((item_id, action)) {
                Some(_) => {
                  canvas.dirty = true
                  self.dirty_canvases[event.view_id] = ()
                  true
                }
                None => false
              }
            None => false
          }
        _ => false
      }
    CanvasBackingLost =>
      match self.canvases.get(event.view_id) {
        Some(canvas) if !canvas.detached => {
          canvas.pending_full_redraw = true
          canvas.dirty = true
          canvas.backing_lost_count = canvas.backing_lost_count + 1
          canvas.scene.mark_full_viewport_dirty()
          self.dirty_canvases[event.view_id] = ()
          true
        }
        _ => false
      }
    TextInputSubmit =>
      match self.views.get(event.view_id) {
        Some(v) if v.kind == @ui_wire.ViewKind::TextField =>
          match self.text_input_submit_handlers.get(event.view_id) {
            Some(slot) => slot.run()
            None => false
          }
        _ => false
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
    Column | Row | Stack | Box | Pressable => ()
    ScrollView => if self.virtual_lists.contains(parent_id) { return false }
    Text
    | Button
    | Image
    | TextField
    | MultilineTextField
    | NavigationStack
    | BottomSheet
    | ModalDialog
    | CanvasView => return false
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
  self.notify_dirty_outside_flush()
  true
}

///|
fn UiCore::reconnect_rebuild_subtree(self : UiCore, parent_id : Int32) -> Unit {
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
  keyboard_inset~ : Double = 0.0,
  font_scale~ : Double = 1.0,
) -> UiApp? {
  guard host_gen > 0 &&
    is_finite_f64(width) &&
    width > 0.0 &&
    is_finite_f64(height) &&
    height > 0.0 &&
    is_finite_f64(scale) &&
    scale > 0.0 &&
    is_finite_f64(keyboard_inset) &&
    keyboard_inset >= 0.0 &&
    is_finite_f64(font_scale) &&
    font_scale > 0.0 &&
    font_scale <= @ui_wire.MAX_FONT_SCALE else {
    return None
  }
  let rt = @delta.Runtime::new()
  let wake_handler : Ref[(() -> Unit)?] = Ref(None)
  let scheduler = WakingQueueScheduler::new(wake_handler)
  let engine = @layout.LayoutEngine::new(rt)
  let root_scope = rt.create_scope()
  let host_root_layout = engine.create_node(
    style=@layout.flex_column().with_size(@layout.px(width), @layout.px(height)),
    owner=root_scope,
  )
  let (
    viewport_w,
    viewport_h,
    scale_factor,
    dark_atom,
    safe_atom,
    kb_atom,
    fs_atom,
  ) = root_scope.with_scope(() => {
    (
      @delta.atom(rt, width),
      @delta.atom(rt, height),
      @delta.atom(rt, scale),
      @delta.atom(rt, dark_mode),
      @delta.atom(rt, safe_area),
      @delta.atom(rt, keyboard_inset),
      @delta.atom(rt, font_scale),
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
    keyboard_inset_val: keyboard_inset,
    font_scale_val: font_scale,
    viewport_w,
    viewport_h,
    scale_factor,
    dark_mode: dark_atom,
    safe_area: safe_atom,
    keyboard_inset: kb_atom,
    font_scale: fs_atom,
    next_view_id: 1,
    next_slot_id: 1,
    next_image_request_id: 1,
    next_image_id: 1,
    next_haptic_seq: 1,
    pending_haptics: [],
    registered_images: {},
    images_dirty: false,
    views: {},
    root_slots: [],
    press_handlers: {},
    press_state_handlers: {},
    pointer_handlers: {},
    image_loaded_handlers: {},
    image_failed_handlers: {},
    scroll_handlers: {},
    text_input_change_handlers: {},
    text_input_state_handlers: {},
    text_input_focus_handlers: {},
    text_input_submit_handlers: {},
    virtual_lists: {},
    nav_overlays: {},
    canvases: {},
    dirty_box_styles: {},
    dirty_text_visuals: {},
    dirty_images: {},
    dirty_scroll_props: {},
    dirty_text_inputs: {},
    dirty_nav_overlays: {},
    dirty_canvases: {},
    pending_canvas_layout_releases: [],
    canvas_teardown_clean_ok: true,
    virtual_list_dirty: false,
    plain_scroll_kb_dirty: false,
    stale_text_writes_ignored: 0,
    topology_dirty: true,
    viewport_dirty: true,
    needs_full_sync: true,
    has_computed_layout_once: false,
    in_departing_cleanup: false,
    disposed: false,
    wake_handler,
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
  scheduler.wake_pending.val = false
  scheduler.missed_wake.val = false
  scheduler.suppress_auto_wake.val = false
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
/// Reorders direct children of `parent` (must be an exact permutation).
pub fn UiApp::reorder_children(
  self : UiApp,
  parent : ViewHandle,
  new_order : Array[Int32],
) -> Bool {
  self.core.reorder_children_internal(parent.view_id(), new_order)
}

///|
fn UiCore::sorted_virtual_list_ids(self : UiCore) -> Array[Int32] {
  let ids : Array[Int32] = []
  for vid, _ in self.virtual_lists {
    ids.push(vid)
  }
  ids.sort()
  ids
}

///|
fn clamp_plain_scroll_offset_with_viewport(
  ss : ScrollState,
  viewport_w : Double,
  viewport_h : Double,
  x : Double,
  y : Double,
) -> (Double, Double) {
  let vw = sanitize_non_neg(viewport_w)
  let vh = sanitize_non_neg(viewport_h)
  let cw = sanitize_non_neg(ss.content_width.max(vw))
  let ch = sanitize_non_neg(ss.content_height.max(vh))
  let max_x = sanitize_non_neg(cw - vw)
  let max_y = sanitize_non_neg(ch - vh)
  let nx = if ss.horizontal_enabled {
    sanitize_non_neg(x).min(max_x)
  } else {
    0.0
  }
  let ny = if ss.vertical_enabled {
    sanitize_non_neg(y).min(max_y)
  } else {
    0.0
  }
  (nx, ny)
}

///|
fn UiCore::clamp_plain_scroll_offset(
  self : UiCore,
  v : ViewRecord,
  ss : ScrollState,
  x : Double,
  y : Double,
) -> (Double, Double) {
  match self.engine.committed_frame(v.layout_node) {
    Some(frame) => {
      let r = frame.rect()
      clamp_plain_scroll_offset_with_viewport(ss, r.width(), r.height(), x, y)
    }
    None =>
      (
        if ss.horizontal_enabled {
          sanitize_non_neg(x)
        } else {
          0.0
        },
        if ss.vertical_enabled {
          sanitize_non_neg(y)
        } else {
          0.0
        },
      )
  }
}

///|
fn UiCore::sync_plain_scroll_views(
  self : UiCore,
  hidden_set : Map[Int32, Unit],
) -> Unit {
  // Single preorder traversal to locate the first focused text input inside each
  // nearest ancestor plain vertical `scroll_view` (excluding `virtual_list`, D-08).
  let focused_by_sv : Map[Int32, (Double, Double, Double, Double)] = Map([])
  fn walk(
    parent_id : Int32,
    parent_abs_y : Double,
    anc_sv_id : Int32,
    anc_sv_abs_y : Double,
    anc_sv_h : Double,
    parent_rel_y_in_sv : Double,
  ) -> Unit {
    let kids = self.flattened_children(parent_id)
    for cid in kids {
      if hidden_set.contains(cid) {
        continue
      }
      match self.views.get(cid) {
        Some(v) =>
          match self.engine.committed_frame(v.layout_node) {
            Some(frame) => {
              let r = frame.rect()
              let abs_y = parent_abs_y + r.y()
              let rel_y = parent_rel_y_in_sv + r.y()
              if v.kind == @ui_wire.ViewKind::TextField ||
                v.kind == @ui_wire.ViewKind::MultilineTextField {
                match v.text_input {
                  Some(ti) if ti.focused && anc_sv_id > 0 =>
                    if !focused_by_sv.contains(anc_sv_id) {
                      focused_by_sv[anc_sv_id] = (
                        anc_sv_abs_y,
                        anc_sv_h,
                        rel_y,
                        r.height(),
                      )
                    }
                  _ => ()
                }
              }
              if v.kind == @ui_wire.ViewKind::ScrollView {
                match v.scroll_state {
                  Some(ss) => {
                    let child_abs_base = abs_y - ss.offset_y
                    if !ss.has_custom_content_size && ss.vertical_enabled {
                      walk(cid, child_abs_base, cid, abs_y, r.height(), 0.0)
                    } else {
                      walk(cid, child_abs_base, 0, 0.0, 0.0, 0.0)
                    }
                  }
                  None => walk(cid, abs_y, 0, 0.0, 0.0, 0.0)
                }
              } else {
                walk(cid, abs_y, anc_sv_id, anc_sv_abs_y, anc_sv_h, rel_y)
              }
            }
            None => ()
          }
        None => ()
      }
    }
  }
  let kb_inset = self.keyboard_inset_val
  let vp_h = self.viewport_h_val
  if kb_inset > 0.0 {
    walk(0, 0.0, 0, 0.0, 0.0, 0.0)
  }
  for vid, v in self.views {
    if hidden_set.contains(vid) {
      continue
    }
    if v.kind == @ui_wire.ViewKind::ScrollView {
      match v.scroll_state {
        Some(ss) if !ss.has_custom_content_size =>
          match self.engine.committed_frame(v.layout_node) {
            Some(frame) => {
              let r = frame.rect()
              let cs = frame.content_size()
              let cw = sanitize_non_neg(cs.width().max(r.width()))
              let base_ch = sanitize_non_neg(cs.height().max(r.height()))
              let mut ch = base_ch
              let mut desired_y = ss.offset_y
              if kb_inset > 0.0 && ss.vertical_enabled {
                match focused_by_sv.get(vid) {
                  Some((sv_abs_y, sv_h, tf_rel_y, tf_h)) => {
                    let kb_top = vp_h - kb_inset
                    let sv_bottom = sv_abs_y + sv_h
                    let overlap = sanitize_non_neg(sv_bottom - kb_top)
                    if overlap > 0.0 {
                      ch = sanitize_non_neg(base_ch + overlap)
                    }
                    let visible_bottom = sv_bottom.min(kb_top)
                    let tf_screen_bottom = sv_abs_y +
                      tf_rel_y -
                      ss.offset_y +
                      tf_h
                    if tf_screen_bottom > visible_bottom {
                      let needed_y = sv_abs_y + tf_rel_y + tf_h - visible_bottom
                      let max_keep_top = sanitize_non_neg(tf_rel_y)
                      let next_y = sanitize_non_neg(needed_y).min(max_keep_top)
                      if next_y > desired_y {
                        desired_y = next_y
                      }
                    }
                  }
                  None => ()
                }
              }
              if ss.content_width != cw || ss.content_height != ch {
                ss.content_width = cw
                ss.content_height = ch
                self.dirty_scroll_props[vid] = ()
              }
              let (cx, cy) = clamp_plain_scroll_offset_with_viewport(
                ss,
                r.width(),
                r.height(),
                ss.offset_x,
                desired_y,
              )
              if ss.offset_x != cx || ss.offset_y != cy {
                ss.offset_x = cx
                ss.offset_y = cy
                ss.pending_offset_correction = true
                self.dirty_scroll_props[vid] = ()
              }
            }
            None => ()
          }
        _ => ()
      }
    }
  }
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
  c.scheduler.suppress_auto_wake.val = true
  if !c.queued_events.is_empty() {
    let batch = c.queued_events.copy()
    c.queued_events.clear()
    for ev in batch {
      ignore(c.dispatch_single_event(ev))
    }
  }
  c.scheduler.flush()
  // Prepare virtual lists (consume RxList patches, update windows if viewport known).
  // Skip any `virtual_list` inside an effectively hidden subtree to freeze state (`REQ-04`, `D-05`).
  let mut hidden_set = c.collect_effectively_hidden()
  let vl_ids = c.sorted_virtual_list_ids()
  let mut vl_changed_before = false
  for vid in vl_ids {
    if hidden_set.contains(vid) {
      continue
    }
    match c.virtual_lists.get(vid) {
      Some(hook) => if (hook.prepare_pass)() { vl_changed_before = true }
      None => ()
    }
  }
  if vl_changed_before {
    c.topology_dirty = true
    c.scheduler.flush()
    hidden_set = c.collect_effectively_hidden()
  }
  let need_layout = c.viewport_dirty ||
    c.topology_dirty ||
    c.virtual_list_dirty ||
    c.engine.is_dirty(c.host_root_layout) ||
    (c.needs_full_sync && !c.has_computed_layout_once)
  let mut unresolved_vl_pass = false
  if need_layout {
    let max_passes = if vl_ids.is_empty() { 1 } else { 3 }
    for pass = 0; pass < max_passes; pass = pass + 1 {
      let res = c.engine.compute(
        c.host_root_layout,
        c.viewport_w_val,
        c.viewport_h_val,
        measurer,
        scale_factor=c.scale_val,
      )
      c.layout_solves = c.layout_solves + 1
      c.last_frame_layout_solves = c.last_frame_layout_solves + 1
      c.text_measures = c.text_measures + res.stats.text_measure_calls
      c.last_frame_text_measures = c.last_frame_text_measures +
        res.stats.text_measure_calls
      c.layout_cache_hits = c.layout_cache_hits + res.stats.layout_cache_hits
      c.has_computed_layout_once = true
      if vl_ids.is_empty() {
        break
      }
      let mut any_reconciled = false
      let current_vl_ids = c.sorted_virtual_list_ids()
      for vid in current_vl_ids {
        if hidden_set.contains(vid) {
          continue
        }
        match c.virtual_lists.get(vid) {
          Some(hook) =>
            if (hook.measure_and_reconcile_pass)() {
              any_reconciled = true
            }
          None => ()
        }
      }
      if !any_reconciled {
        break
      }
      if pass + 1 >= max_passes {
        unresolved_vl_pass = true
        break
      }
      c.scheduler.flush()
      hidden_set = c.collect_effectively_hidden()
    }
    c.sync_plain_scroll_views(hidden_set)
    c.plain_scroll_kb_dirty = false
    for vid in c.sorted_virtual_list_ids() {
      if hidden_set.contains(vid) {
        continue
      }
      match c.virtual_lists.get(vid) {
        Some(hook) => (hook.finalize_scroll_props)()
        None => ()
      }
    }
  } else if c.plain_scroll_kb_dirty && c.has_computed_layout_once {
    c.sync_plain_scroll_views(hidden_set)
    c.plain_scroll_kb_dirty = false
  }
  let ops : Array[@ui_wire.DownlinkOp] = []
  let preorder : Array[Int32] = []
  let emitted_canvas_texts : Map[Int32, Array[Int32]] = Map([])
  let emitted_canvas_a11y : Map[Int32, Array[@ui_wire.WireCanvasA11yNode]] = Map([],
  )
  // Auto-detect any canvas whose SceneGraph was dirtied directly via controller.
  for vid, cv in c.canvases {
    if !cv.detached &&
      (cv.dirty || cv.pending_full_redraw || cv.scene.is_dirty()) {
      c.dirty_canvases[vid] = ()
    }
  }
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
    // Phase 1: RegisterImage (ascending image_id before SetImage / SetCanvasFrame)
    for img_id in c.sorted_registered_image_ids() {
      match c.registered_images.get(img_id) {
        Some(img) =>
          ops.push(
            @ui_wire.DownlinkOp::RegisterImage(
              image_id=img.id,
              format=img.format,
              width=img.width,
              height=img.height,
              payload=img.payload,
            ),
          )
        None => ()
      }
    }
    // Phase 2: SetBoxStyle, SetShapedText, SetImage, SetScrollProps, SetTextInputProps, SetNavOverlayProps, SetCanvasFrame, SetCanvasA11yNodes, SetLayoutFrame, TriggerHaptic
    for vid in preorder {
      match c.views.get(vid) {
        Some(v) => {
          let freeze_scroll_view = hidden_set.contains(vid) &&
            v.kind == @ui_wire.ViewKind::ScrollView
          let rect = c.current_view_rect(v)
          ops.push(
            @ui_wire.DownlinkOp::SetBoxStyle(
              view_id=vid,
              style=v.visual.to_wire(),
            ),
          )
          match c.current_view_shaped_text(v) {
            Some(st) =>
              ops.push(@ui_wire.DownlinkOp::SetShapedText(view_id=vid, text=st))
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
          if !freeze_scroll_view || has_nonzero_scroll_state(v) {
            match
              UiCore::current_view_scroll_props(v, force_offset_correction=true) {
              Some(sp) =>
                ops.push(
                  @ui_wire.DownlinkOp::SetScrollProps(view_id=vid, props=sp),
                )
              None => ()
            }
          }
          match c.current_view_text_input_props(v, force_apply=true) {
            Some(tip) =>
              ops.push(
                @ui_wire.DownlinkOp::SetTextInputProps(view_id=vid, props=tip),
              )
            None => ()
          }
          match
            c.current_view_nav_overlay_props(v, include_restore_focus=true) {
            Some(nop) =>
              ops.push(
                @ui_wire.DownlinkOp::SetNavOverlayProps(view_id=vid, props=nop),
              )
            None => ()
          }
          match c.canvases.get(vid) {
            Some(canvas) =>
              c.emit_canvas_ops_for_view(
                vid, canvas, rect, measurer, true, true, ops, emitted_canvas_texts,
                emitted_canvas_a11y,
              )
            None => ()
          }
          if !freeze_scroll_view {
            ops.push(@ui_wire.DownlinkOp::SetLayoutFrame(view_id=vid, rect~))
          }
        }
        None => ()
      }
    }
    for hap in c.pending_haptics {
      ops.push(
        @ui_wire.DownlinkOp::TriggerHaptic(
          view_id=hap.0,
          kind=hap.1,
          haptic_seq=hap.2,
        ),
      )
    }
  } else if !need_layout {
    // Pure visual/overlay/canvas/haptic/image-registry fast path: zero layout computation.
    if !c.images_dirty &&
      c.dirty_box_styles.is_empty() &&
      c.dirty_text_visuals.is_empty() &&
      c.dirty_images.is_empty() &&
      c.dirty_scroll_props.is_empty() &&
      c.dirty_text_inputs.is_empty() &&
      c.dirty_nav_overlays.is_empty() &&
      c.dirty_canvases.is_empty() &&
      c.pending_haptics.is_empty() {
      ignore(c.engine.release_retired_shaped_texts(measurer))
      c.drain_pending_canvas_layout_releases(measurer)
      c.scheduler.wake_pending.val = false
      c.scheduler.missed_wake.val = false
      c.scheduler.suppress_auto_wake.val = false
      return true
    }
    // Phase 1: newly registered memory images
    if c.images_dirty {
      for img_id in c.sorted_registered_image_ids() {
        if !c.confirmed.registered_images.contains(img_id) {
          match c.registered_images.get(img_id) {
            Some(img) =>
              ops.push(
                @ui_wire.DownlinkOp::RegisterImage(
                  image_id=img.id,
                  format=img.format,
                  width=img.width,
                  height=img.height,
                  payload=img.payload,
                ),
              )
            None => ()
          }
        }
      }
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
    for vid, _ in c.dirty_scroll_props {
      if !seen.contains(vid) {
        seen[vid] = ()
        visual_ids.push(vid)
      }
    }
    for vid, _ in c.dirty_text_inputs {
      if !seen.contains(vid) {
        seen[vid] = ()
        visual_ids.push(vid)
      }
    }
    for vid, _ in c.dirty_nav_overlays {
      if !seen.contains(vid) {
        seen[vid] = ()
        visual_ids.push(vid)
      }
    }
    for vid, _ in c.dirty_canvases {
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
          if c.dirty_scroll_props.contains(vid) && !hidden_set.contains(vid) {
            match UiCore::current_view_scroll_props(v) {
              Some(next_sp) if conf.scroll_props != Some(next_sp) =>
                ops.push(
                  @ui_wire.DownlinkOp::SetScrollProps(
                    view_id=vid,
                    props=next_sp,
                  ),
                )
              _ => ()
            }
          }
          if c.dirty_text_inputs.contains(vid) {
            match c.current_view_text_input_props(v) {
              Some(next_tip) if conf.text_input_props != Some(next_tip) =>
                ops.push(
                  @ui_wire.DownlinkOp::SetTextInputProps(
                    view_id=vid,
                    props=next_tip,
                  ),
                )
              _ => ()
            }
          }
          if c.dirty_nav_overlays.contains(vid) {
            match
              c.current_view_nav_overlay_props(v, include_restore_focus=true) {
              Some(next_nop) if conf.nav_overlay_props != Some(next_nop) =>
                ops.push(
                  @ui_wire.DownlinkOp::SetNavOverlayProps(
                    view_id=vid,
                    props=next_nop,
                  ),
                )
              _ => ()
            }
          }
          if c.dirty_canvases.contains(vid) {
            match c.canvases.get(vid) {
              Some(canvas) =>
                c.emit_canvas_ops_for_view(
                  vid,
                  canvas,
                  c.current_view_rect(v),
                  measurer,
                  false,
                  false,
                  ops,
                  emitted_canvas_texts,
                  emitted_canvas_a11y,
                )
              None => ()
            }
          }
        }
        _ => ()
      }
    }
    for hap in c.pending_haptics {
      ops.push(
        @ui_wire.DownlinkOp::TriggerHaptic(
          view_id=hap.0,
          kind=hap.1,
          haptic_seq=hap.2,
        ),
      )
    }
    // Phase 3: unregistered memory images
    if c.images_dirty {
      let removed_imgs : Array[Int32] = []
      for img_id, _ in c.confirmed.registered_images {
        if !c.registered_images.contains(img_id) {
          removed_imgs.push(img_id)
        }
      }
      removed_imgs.sort()
      for img_id in removed_imgs {
        ops.push(@ui_wire.DownlinkOp::UnregisterImage(image_id=img_id))
      }
    }
  } else {
    c.collect_preorder(0, preorder)
    let live_preorder : Map[Int32, Unit] = Map([])
    for vid in preorder {
      live_preorder[vid] = ()
    }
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
    // Phase 1: newly registered memory images
    for img_id in c.sorted_registered_image_ids() {
      if !c.confirmed.registered_images.contains(img_id) {
        match c.registered_images.get(img_id) {
          Some(img) =>
            ops.push(
              @ui_wire.DownlinkOp::RegisterImage(
                image_id=img.id,
                format=img.format,
                width=img.width,
                height=img.height,
                payload=img.payload,
              ),
            )
          None => ()
        }
      }
    }
    // Phase 2: Diff SetBoxStyle, SetShapedText, SetImage, SetScrollProps, SetTextInputProps, SetNavOverlayProps, SetCanvasFrame, SetCanvasA11yNodes, SetLayoutFrame, TriggerHaptic.
    for vid in preorder {
      match c.views.get(vid) {
        Some(v) => {
          let conf = c.confirmed.views.get(vid)
          let is_new_view = conf is None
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
          let freeze_scroll_view = hidden_set.contains(vid) &&
            v.kind == @ui_wire.ViewKind::ScrollView
          if !freeze_scroll_view {
            match UiCore::current_view_scroll_props(v) {
              Some(next_sp) => {
                let sp_changed = match conf {
                  Some(cv) => cv.scroll_props != Some(next_sp)
                  None => true
                }
                if sp_changed {
                  ops.push(
                    @ui_wire.DownlinkOp::SetScrollProps(
                      view_id=vid,
                      props=next_sp,
                    ),
                  )
                }
              }
              None => ()
            }
          }
          match c.current_view_text_input_props(v, force_apply=is_new_view) {
            Some(next_tip) => {
              let tip_changed = match conf {
                Some(cv) => cv.text_input_props != Some(next_tip)
                None => true
              }
              if tip_changed {
                ops.push(
                  @ui_wire.DownlinkOp::SetTextInputProps(
                    view_id=vid,
                    props=next_tip,
                  ),
                )
              }
            }
            None => ()
          }
          match
            c.current_view_nav_overlay_props(v, include_restore_focus=true) {
            Some(next_nop) => {
              let nop_changed = match conf {
                Some(cv) => cv.nav_overlay_props != Some(next_nop)
                None => true
              }
              if nop_changed {
                ops.push(
                  @ui_wire.DownlinkOp::SetNavOverlayProps(
                    view_id=vid,
                    props=next_nop,
                  ),
                )
              }
            }
            None => ()
          }
          let next_rect = c.current_view_rect(v)
          match c.canvases.get(vid) {
            Some(canvas) =>
              if is_new_view ||
                c.dirty_canvases.contains(vid) ||
                next_rect.width() != canvas.last_logical_w ||
                next_rect.height() != canvas.last_logical_h ||
                c.scale_val != canvas.last_scale {
                c.emit_canvas_ops_for_view(
                  vid, canvas, next_rect, measurer, false, is_new_view, ops, emitted_canvas_texts,
                  emitted_canvas_a11y,
                )
              }
            None => ()
          }
          if !freeze_scroll_view {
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
        }
        None => ()
      }
    }
    for hap in c.pending_haptics {
      ops.push(
        @ui_wire.DownlinkOp::TriggerHaptic(
          view_id=hap.0,
          kind=hap.1,
          haptic_seq=hap.2,
        ),
      )
    }
    // Phase 3: DestroyView for views removed from the live preorder set (supports departing!).
    let dead_ids : Array[Int32] = []
    for vid, _ in c.confirmed.views {
      if !live_preorder.contains(vid) {
        dead_ids.push(vid)
      }
    }
    dead_ids.sort()
    for i = dead_ids.length() - 1; i >= 0; i = i - 1 {
      ops.push(@ui_wire.DownlinkOp::DestroyView(view_id=dead_ids[i]))
    }
    // Phase 3 (after DestroyView): unregistered memory images
    let removed_imgs : Array[Int32] = []
    for img_id, _ in c.confirmed.registered_images {
      if !c.registered_images.contains(img_id) {
        removed_imgs.push(img_id)
      }
    }
    removed_imgs.sort()
    for img_id in removed_imgs {
      ops.push(@ui_wire.DownlinkOp::UnregisterImage(image_id=img_id))
    }
  }
  if ops.is_empty() && !c.needs_full_sync {
    ignore(c.engine.release_retired_shaped_texts(measurer))
    c.drain_pending_canvas_layout_releases(measurer)
    c.viewport_dirty = false
    c.topology_dirty = unresolved_vl_pass
    c.virtual_list_dirty = false
    c.images_dirty = false
    c.dirty_box_styles.clear()
    c.dirty_text_visuals.clear()
    c.dirty_images.clear()
    c.dirty_scroll_props.clear()
    c.dirty_text_inputs.clear()
    c.dirty_nav_overlays.clear()
    c.dirty_canvases.clear()
    for _, cv in c.canvases {
      cv.dirty = false
    }
    c.scheduler.wake_pending.val = false
    c.scheduler.missed_wake.val = false
    c.scheduler.suppress_auto_wake.val = false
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
  let encoded = @ui_wire.encode_frame(frame) catch {
    _ => {
      c.scheduler.wake_pending.val = false
      c.scheduler.suppress_auto_wake.val = false
      return false
    }
  }
  c.last_submitted_seq = frame_seq
  let accepted = submit(encoded)
  if accepted {
    if !c.needs_full_sync && !need_layout {
      // Update only visual/prop fields on confirmed snapshot without traversing whole tree.
      c.confirmed.base_seq = frame_seq
      for op in ops {
        match op {
          SetBoxStyle(view_id~, style~) =>
            match c.confirmed.views.get(view_id) {
              Some(cv) =>
                c.confirmed.views[view_id] = { ..cv, box_style: Some(style), }
              None => ()
            }
          SetShapedText(view_id~, text~) =>
            match c.confirmed.views.get(view_id) {
              Some(cv) =>
                c.confirmed.views[view_id] = { ..cv, shaped_text: Some(text), }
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
          SetScrollProps(view_id~, ..) =>
            match c.views.get(view_id) {
              Some(v) =>
                match v.scroll_state {
                  Some(ss) => {
                    ss.pending_offset_correction = false
                    match c.confirmed.views.get(view_id) {
                      Some(cv) =>
                        c.confirmed.views[view_id] = {
                          ..cv,
                          scroll_props: Some(ss.to_wire()),
                        }
                      None => ()
                    }
                  }
                  None => ()
                }
              None => ()
            }
          SetTextInputProps(view_id~, ..) =>
            match c.views.get(view_id) {
              Some(v) =>
                match v.text_input {
                  Some(ti) => {
                    ti.apply_text_selection = false
                    match c.confirmed.views.get(view_id) {
                      Some(cv) =>
                        c.confirmed.views[view_id] = {
                          ..cv,
                          text_input_props: Some(
                            ti.to_wire(font_scale=c.font_scale_val),
                          ),
                        }
                      None => ()
                    }
                  }
                  None => ()
                }
              None => ()
            }
          SetNavOverlayProps(view_id~, ..) =>
            match c.nav_overlays.get(view_id) {
              Some(o) =>
                match c.confirmed.views.get(view_id) {
                  Some(cv) =>
                    c.confirmed.views[view_id] = {
                      ..cv,
                      nav_overlay_props: Some(
                        o.to_wire(include_restore_focus=false),
                      ),
                    }
                  None => ()
                }
              None => ()
            }
          SetCanvasFrame(view_id~, frame~) =>
            match c.confirmed.views.get(view_id) {
              Some(cv) =>
                c.confirmed.views[view_id] = {
                  ..cv,
                  canvas_active_text_ids: frame.active_text_ids(),
                }
              None => ()
            }
          SetCanvasA11yNodes(view_id~, nodes~) =>
            match c.confirmed.views.get(view_id) {
              Some(cv) =>
                c.confirmed.views[view_id] = {
                  ..cv,
                  canvas_a11y_nodes: nodes.copy(),
                }
              None => ()
            }
          _ => ()
        }
      }
    } else {
      c.rebuild_confirmed_snapshot(
        frame_seq,
        preorder,
        hidden_set,
        c.needs_full_sync,
        emitted_canvas_texts,
        emitted_canvas_a11y,
      )
    }
    c.sync_confirmed_registered_images()
    for _, cv in c.canvases {
      cv.pending_full_redraw = false
      cv.needs_resync_text = false
      cv.dirty = false
    }
    c.pending_haptics.clear()
    c.needs_full_sync = false
    c.viewport_dirty = false
    c.topology_dirty = unresolved_vl_pass
    c.virtual_list_dirty = false
    c.images_dirty = false
    c.dirty_box_styles.clear()
    c.dirty_text_visuals.clear()
    c.dirty_images.clear()
    c.dirty_scroll_props.clear()
    c.dirty_text_inputs.clear()
    c.dirty_nav_overlays.clear()
    c.dirty_canvases.clear()
    c.submitted_frames = c.submitted_frames + 1
    c.emitted_ops = c.emitted_ops + ops.length()
    c.emitted_bytes = c.emitted_bytes + encoded.length()
    c.last_frame_ops = ops.length()
    // Reset wake suppression BEFORE disposing departing scopes so user `on_cleanup`
    // writes to Atoms/controllers schedule a follow-up frame (`D-03`, `L-03`),
    // while `in_departing_cleanup` suppresses spurious `topology_dirty = true` from
    // `register_view_cleanup` on already-removed views (`L-08`).
    c.scheduler.wake_pending.val = false
    c.scheduler.missed_wake.val = false
    c.scheduler.suppress_auto_wake.val = false
    c.in_departing_cleanup = true
    for vid in c.sorted_virtual_list_ids() {
      match c.virtual_lists.get(vid) {
        Some(hook) => (hook.on_frame_accepted)()
        None => ()
      }
    }
    let nav_ids : Array[Int32] = []
    for vid, _ in c.nav_overlays {
      nav_ids.push(vid)
    }
    nav_ids.sort()
    for vid in nav_ids {
      match c.nav_overlays.get(vid) {
        Some(o) => o.on_frame_accepted()
        None => ()
      }
    }
    c.in_departing_cleanup = false
    ignore(c.engine.release_retired_shaped_texts(measurer))
    c.drain_pending_canvas_layout_releases(measurer)
    true
  } else {
    // Reject: keep confirmed snapshot, departing rows/overlays, pending haptics, and pending text releases untouched;
    // mark all canvases for full redraw so consumed damage is never lost on retry.
    for _, cv in c.canvases {
      cv.pending_full_redraw = true
    }
    c.needs_full_sync = true
    c.rejected_frames = c.rejected_frames + 1
    c.scheduler.wake_pending.val = false
    c.scheduler.suppress_auto_wake.val = false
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
  keyboard_inset? : Double,
  font_scale? : Double,
) -> Bool {
  let c = self.core
  let kb_ok = match keyboard_inset {
    Some(kb) => is_finite_f64(kb) && kb >= 0.0
    None => true
  }
  let fs_ok = match font_scale {
    Some(fs) => is_finite_f64(fs) && fs > 0.0 && fs <= @ui_wire.MAX_FONT_SCALE
    None => true
  }
  guard !c.disposed &&
    new_host_gen > 0 &&
    is_finite_f64(width) &&
    width > 0.0 &&
    is_finite_f64(height) &&
    height > 0.0 &&
    is_finite_f64(scale) &&
    scale > 0.0 &&
    kb_ok &&
    fs_ok else {
    return false
  }
  c.scheduler.suppress_auto_wake.val = true
  // Pre-pass 0 (D-02 / B-02): dispose ONLY departing virtual_list rows & departing nav/sheet overlays,
  // 100% preserving active pushed pages and open bottom sheet.
  for vid in c.sorted_virtual_list_ids() {
    match c.virtual_lists.get(vid) {
      Some(hook) => (hook.dispose_departing_for_reconnect)()
      None => ()
    }
  }
  let nav_ids : Array[Int32] = []
  for vid, _ in c.nav_overlays {
    nav_ids.push(vid)
  }
  nav_ids.sort()
  for vid in nav_ids {
    match c.nav_overlays.get(vid) {
      Some(overlay) => overlay.prepare_for_reconnect()
      None => ()
    }
  }
  // Pass 1: dispose every active text_layout_scope, reset text inputs, and prepare surviving canvases
  // (cancel old pointers + unbind old ShapedTextIds).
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
    // D-03 / B-01: reset native_version = 0 and clear old pending_write while preserving live_state.
    if v.is_pressed {
      v.is_pressed = false
      match c.press_state_handlers.get(v.id) {
        Some(slot) => ignore(slot.call(false))
        None => ()
      }
    }
    match v.text_input {
      Some(ti) => {
        ti.native_version = 0
        ti.pending_write = None
        ti.props_basis_version = 0
        ti.apply_text_selection = true
      }
      None => ()
    }
  }
  let canvas_ids : Array[Int32] = []
  for vid, _ in c.canvases {
    canvas_ids.push(vid)
  }
  canvas_ids.sort()
  for vid in canvas_ids {
    match c.canvases.get(vid) {
      Some(canvas) => canvas.prepare_for_reconnect(c)
      None => ()
    }
  }
  // Pass 2: synchronously drain old pool (both @layout and canvas-owned Party 1) before touching any new pool.
  ignore(c.engine.release_retired_shaped_texts(old_measurer))
  c.drain_pending_canvas_layout_releases(old_measurer)
  // Pass 3: rebuild text layout nodes in ascending sibling order per parent container.
  c.reconnect_rebuild_subtree(0)
  // Pass 4: switch host generation, update environment, and reset confirmed baseline.
  c.host_gen = new_host_gen
  c.last_submitted_seq = 0
  c.last_event_seq = 0
  c.queued_events.clear()
  c.pending_haptics.clear()
  c.confirmed.clear()
  c.viewport_w_val = width
  c.viewport_h_val = height
  c.scale_val = scale
  match keyboard_inset {
    Some(kb) => c.keyboard_inset_val = kb
    None => ()
  }
  match font_scale {
    Some(fs) => c.font_scale_val = fs
    None => ()
  }
  for _, v in c.views {
    match v.scroll_state {
      Some(sc) => {
        sc.offset_x = snap_edge_logical(sc.offset_x, scale)
        sc.offset_y = snap_edge_logical(sc.offset_y, scale)
      }
      None => ()
    }
  }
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
    match keyboard_inset {
      Some(kb) => c.keyboard_inset.set(kb)
      None => ()
    }
    match font_scale {
      Some(fs) => c.font_scale.set(fs)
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
  c.scheduler.wake_pending.val = false
  c.scheduler.missed_wake.val = false
  c.scheduler.suppress_auto_wake.val = false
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
  c.scheduler.suppress_auto_wake.val = true
  c.scheduler.wake_pending.val = false
  c.scheduler.missed_wake.val = false
  c.wake_handler.val = None
  c.queued_events.clear()
  c.pending_haptics.clear()
  // Cancel all active canvas pointers BEFORE scope disposal so listeners receive Cancel cleanly.
  let canvas_ids : Array[Int32] = []
  for vid, _ in c.canvases {
    canvas_ids.push(vid)
  }
  canvas_ids.sort()
  for vid in canvas_ids {
    match c.canvases.get(vid) {
      Some(canvas) => {
        canvas.detached = true
        canvas.cancel_all_pointers()
      }
      None => ()
    }
  }
  c.root_scope.dispose()
  c.scheduler.clear()
  ignore(c.engine.release_retired_shaped_texts(measurer))
  c.drain_pending_canvas_layout_releases(measurer)
  c.confirmed.clear()
  c.root_slots.clear()
  // Do NOT `.clear()` views, handler maps, virtual_lists, nav_overlays, or canvases here:
  // every entry must be drained by `OwnerScope::on_cleanup` during `c.root_scope.dispose()`
  // so `active_view_count()`, `active_callback_slot_count()`, `is_clean()`, and RSS checks
  // never mask a missing cleanup or Perceus RC cycle.
  c.dirty_box_styles.clear()
  c.dirty_text_visuals.clear()
  c.dirty_images.clear()
  c.dirty_scroll_props.clear()
  c.dirty_text_inputs.clear()
  c.dirty_nav_overlays.clear()
  c.dirty_canvases.clear()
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
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.press_state_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.pointer_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.image_loaded_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.image_failed_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.scroll_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.text_input_change_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.text_input_state_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.text_input_focus_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, s in self.core.text_input_submit_handlers {
    if s.is_alive() {
      count = count + 1
    }
  }
  for _, o in self.core.nav_overlays {
    match o.on_dismiss_slot {
      Some(s) if s.is_alive() => count = count + 1
      _ => ()
    }
    match o.on_tx_cancel_slot {
      Some(s) if s.is_alive() => count = count + 1
      _ => ()
    }
    match o.on_tx_commit_slot {
      Some(s) if s.is_alive() => count = count + 1
      _ => ()
    }
  }
  for _, cv in self.core.canvases {
    match cv.on_prepare_slot {
      Some(s) if s.is_alive() => count = count + 1
      _ => ()
    }
    match cv.on_pointer_slot {
      Some(s) if s.is_alive() => count = count + 1
      _ => ()
    }
    match cv.on_a11y_action_slot {
      Some(s) if s.is_alive() => count = count + 1
      _ => ()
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
  self.active_callback_slot_count() == 0 &&
  self.core.virtual_lists.is_empty() &&
  self.core.press_handlers.is_empty() &&
  self.core.press_state_handlers.is_empty() &&
  self.core.pointer_handlers.is_empty() &&
  self.core.image_loaded_handlers.is_empty() &&
  self.core.image_failed_handlers.is_empty() &&
  self.core.scroll_handlers.is_empty() &&
  self.core.text_input_change_handlers.is_empty() &&
  self.core.text_input_state_handlers.is_empty() &&
  self.core.text_input_focus_handlers.is_empty() &&
  self.core.text_input_submit_handlers.is_empty() &&
  self.core.registered_images.is_empty() &&
  self.core.nav_overlays.is_empty() &&
  self.core.canvases.is_empty() &&
  self.core.pending_canvas_layout_releases.is_empty() &&
  self.core.canvas_teardown_clean_ok &&
  self.core.wake_handler.val is None
}

///|
/// Registers or clears the host wake callback invoked by `request_frame()` (`D-05`).
/// Cleared automatically on `UiApp::dispose`; ignored when already disposed.
pub fn UiApp::set_wake_handler(self : UiApp, handler : (() -> Unit)?) -> Unit {
  if self.core.disposed {
    self.core.wake_handler.val = None
    return
  }
  self.core.scheduler.wake_pending.val = false
  self.core.wake_handler.val = handler
  match handler {
    Some(_) =>
      if self.core.scheduler.missed_wake.val ||
        self.core.scheduler.inner.pending_count() > 0 {
        self.core.notify_dirty_outside_flush()
      }
    None => ()
  }
}

///|
/// Requests the host to schedule a UI-thread flush without polling (`D-05`).
pub fn UiApp::request_frame(self : UiApp) -> Unit {
  if self.core.disposed {
    return
  }
  match self.core.wake_handler.val {
    Some(f) => f()
    None => ()
  }
}

///|
/// Strict cleanliness check confirming `@delta` & `@layout` `is_clean()`,
/// every disposed `canvas_view` passed `@locus` `SceneGraph` & `PointerRouter`
/// `is_strictly_clean()`, and all overlays, canvases, callbacks, and pending text
/// releases are zero.
pub fn UiApp::is_strictly_clean(self : UiApp) -> Bool {
  self.is_clean() && self.core.canvas_teardown_clean_ok
}

///|
/// Synchronous canvas pointer arbitration returning `-1` on invalid/stale input
/// or the 3-bit mask `CONSUMED(1) | CAPTURED(2) | PREVENT_PARENT(4)` (`D-01`, `D-04`).
fn UiApp::canvas_pointer_raw(
  self : UiApp,
  host_gen : Int32,
  view_id : Int32,
  pointer_id : Int32,
  kind_code : Int32,
  x : Double,
  y : Double,
) -> Int32 {
  let c = self.core
  guard !c.disposed && host_gen == c.host_gen && view_id > 0 else { return -1 }
  guard CanvasPointerKind::from_code(kind_code) is Some(kind) else { return -1 }
  match c.canvases.get(view_id) {
    Some(canvas) => {
      // Synchronous host-driven pointer arbitration: the host controls whether
      // to flush (e.g. `scheduleAutoFlushIfNeeded` vs manual replay), so suppress
      // out-of-frame auto-wake here to avoid spurious flushes or latching
      // `wake_pending = true` across the host boundary (`DEF-05`).
      // Flush reactive scheduler tasks immediately while suppressed so no
      // shared `Effect` stays stuck in `@delta`'s `scheduled == true` state,
      // ensuring any subsequent out-of-frame `Atom` write on the same or any
      // other effect reliably triggers `on_wake` without requiring a manual tick.
      let prev_suppress = c.scheduler.suppress_auto_wake.val
      c.scheduler.suppress_auto_wake.val = true
      let result = canvas.route_pointer(c, pointer_id, kind, x, y)
      if !c.disposed {
        c.scheduler.flush()
      }
      c.scheduler.suppress_auto_wake.val = prev_suppress
      result
    }
    None => -1
  }
}

///|
/// Typed synchronous canvas pointer arbitration for a mounted `canvas_view` handle.
pub fn UiApp::canvas_pointer(
  self : UiApp,
  host_gen : Int32,
  handle : ViewHandle,
  pointer_id : Int32,
  kind : CanvasPointerKind,
  x : Double,
  y : Double,
) -> Int32 {
  self.canvas_pointer_raw(
    host_gen,
    handle.view_id(),
    pointer_id,
    kind.to_code(),
    x,
    y,
  )
}

///|
/// Registers an in-memory image (`ImageData::Png` or `ImageData::Rgba8`) bound
/// to the app's root lifecycle and automatically released on `UiApp::dispose()`.
pub fn UiApp::register_image(self : UiApp, data : ImageData) -> ImageHandle {
  self.core.register_image_internal(data, self.core.root_scope)
}

///|
/// Registers PNG-encoded bytes as an in-memory image bound to the root lifecycle.
pub fn UiApp::register_png_image(self : UiApp, bytes : Bytes) -> ImageHandle {
  self.register_image(ImageData::Png(bytes))
}

///|
/// Registers straight RGBA8 pixels (`width * height * 4` bytes) as an in-memory
/// image bound to the root lifecycle.
pub fn UiApp::register_rgba8_image(
  self : UiApp,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> ImageHandle {
  self.register_image(ImageData::Rgba8(width~, height~, pixels~))
}

///|
/// Explicitly unregisters a previously registered memory image (idempotent).
pub fn UiApp::unregister_image(self : UiApp, handle : ImageHandle) -> Bool {
  self.core.unregister_image_internal(handle.image_id())
}

///|
/// Returns the number of currently active registered in-memory images.
pub fn UiApp::active_registered_image_count(self : UiApp) -> Int32 {
  self.core.registered_images.length()
}

///|
pub fn UiApp::active_canvas_count(self : UiApp) -> Int32 {
  self.core.canvases.length()
}

///|
pub fn UiApp::active_nav_overlay_count(self : UiApp) -> Int32 {
  self.core.nav_overlays.length()
}

///|
pub fn UiApp::canvas_stats(self : UiApp, handle : ViewHandle) -> CanvasStats? {
  let vid = handle.view_id()
  if self.core.disposed || vid <= 0 {
    return None
  }
  match self.core.canvases.get(vid) {
    Some(cv) => Some(cv.to_stats())
    None => None
  }
}

///|
pub fn UiApp::nav_overlay_stats(
  self : UiApp,
  handle : ViewHandle,
) -> NavOverlayStats? {
  let vid = handle.view_id()
  if self.core.disposed || vid <= 0 {
    return None
  }
  match self.core.nav_overlays.get(vid) {
    Some(o) => Some(o.to_stats())
    None => None
  }
}

///|
pub fn UiApp::keyboard_inset(self : UiApp) -> Double {
  self.core.keyboard_inset_val
}

///|
pub fn UiApp::font_scale(self : UiApp) -> Double {
  self.core.font_scale_val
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

///|
/// Programmatically scrolls a mounted `scroll_view` or `virtual_list` handle.
pub fn UiApp::scroll_to(
  self : UiApp,
  handle : ViewHandle,
  x : Double,
  y : Double,
) -> Bool {
  let c = self.core
  let vid = handle.view_id()
  if c.disposed || vid <= 0 {
    return false
  }
  match c.views.get(vid) {
    Some(v) if v.kind == @ui_wire.ViewKind::ScrollView =>
      match v.scroll_state {
        Some(ss) => {
          match c.virtual_lists.get(vid) {
            Some(hook) => {
              let nx = sanitize_non_neg(x)
              let ny = sanitize_non_neg(y)
              ss.offset_x = nx
              ss.offset_y = ny
              ss.pending_offset_correction = true
              c.dirty_scroll_props[vid] = ()
              (hook.on_scroll_to)(nx, ny)
              c.virtual_list_dirty = true
              c.notify_dirty_outside_flush()
            }
            None => {
              let (nx, ny) = if c.is_view_effectively_hidden(vid) {
                (
                  if ss.horizontal_enabled {
                    sanitize_non_neg(x)
                  } else {
                    0.0
                  },
                  if ss.vertical_enabled {
                    sanitize_non_neg(y)
                  } else {
                    0.0
                  },
                )
              } else {
                c.clamp_plain_scroll_offset(v, ss, x, y)
              }
              ss.offset_x = nx
              ss.offset_y = ny
              ss.pending_offset_correction = true
              c.dirty_scroll_props[vid] = ()
              c.notify_dirty_outside_flush()
            }
          }
          true
        }
        None => false
      }
    _ => false
  }
}

///|
/// Applies an external version-fenced value write to a `text_field` or
/// `multiline_text_field`. Stale `basis_version < native_version` writes are
/// discarded; writes during active IME composition are stashed in `pending_write`.
pub fn UiApp::set_text_input_value(
  self : UiApp,
  handle : ViewHandle,
  text : String,
  basis_version? : Int32,
) -> Bool {
  let c = self.core
  let vid = handle.view_id()
  if c.disposed || vid <= 0 {
    return false
  }
  match c.views.get(vid) {
    Some(v) if v.kind == @ui_wire.ViewKind::TextField ||
      v.kind == @ui_wire.ViewKind::MultilineTextField =>
      c.apply_external_text_write(v, text, basis_version)
      |> applied => {
        if applied {
          c.notify_dirty_outside_flush()
        }
        applied
      }
    _ => false
  }
}

///|
fn UiCore::focus_text_input_internal(
  self : UiCore,
  handle : ViewHandle,
  focused : Bool,
) -> Bool {
  let vid = handle.view_id()
  if self.disposed || vid <= 0 {
    return false
  }
  match self.views.get(vid) {
    Some(v) if v.kind == @ui_wire.ViewKind::TextField ||
      v.kind == @ui_wire.ViewKind::MultilineTextField =>
      match v.text_input {
        Some(ti) => {
          let was_pinned = ti.focused || ti.marked_start >= 0
          if ti.focused != focused {
            ti.focused = focused
            if ti.props_basis_version < ti.native_version {
              ti.props_basis_version = ti.native_version
            }
            self.dirty_text_inputs[vid] = ()
            self.plain_scroll_kb_dirty = true
            self.notify_dirty_outside_flush()
          }
          let now_pinned = ti.focused || ti.marked_start >= 0
          if now_pinned != was_pinned {
            self.virtual_list_dirty = true
          }
          true
        }
        None => false
      }
    _ => false
  }
}

///|
fn UiCore::dismiss_keyboard_internal(self : UiCore) -> Bool {
  if self.disposed {
    return false
  }
  let mut blurred_any = false
  for vid, v in self.views {
    if v.kind == @ui_wire.ViewKind::TextField ||
      v.kind == @ui_wire.ViewKind::MultilineTextField {
      match v.text_input {
        Some(ti) if ti.focused => {
          let was_pinned = ti.focused || ti.marked_start >= 0
          ti.focused = false
          if ti.props_basis_version < ti.native_version {
            ti.props_basis_version = ti.native_version
          }
          self.dirty_text_inputs[vid] = ()
          self.plain_scroll_kb_dirty = true
          let now_pinned = ti.focused || ti.marked_start >= 0
          if now_pinned != was_pinned {
            self.virtual_list_dirty = true
          }
          blurred_any = true
        }
        _ => ()
      }
    }
  }
  if blurred_any {
    self.notify_dirty_outside_flush()
  }
  blurred_any
}

///|
/// Programmatically focuses or blurs a `text_field` or `multiline_text_field`.
pub fn UiApp::focus_text_input(
  self : UiApp,
  handle : ViewHandle,
  focused : Bool,
) -> Bool {
  self.core.focus_text_input_internal(handle, focused)
}

///|
/// Programmatically focuses or blurs a mounted `text_field` or `multiline_text_field`
/// from component code (`ViewCtx`).
pub fn ViewCtx::focus_text_input(
  self : ViewCtx,
  handle : ViewHandle,
  focused : Bool,
) -> Bool {
  self.core.focus_text_input_internal(handle, focused)
}

///|
/// Blurs any currently focused `text_field` or `multiline_text_field` in this app,
/// requesting the host to dismiss the virtual keyboard. Returns `true` if at least
/// one input was blurred, or `false` if none was focused.
pub fn ViewCtx::dismiss_keyboard(self : ViewCtx) -> Bool {
  self.core.dismiss_keyboard_internal()
}

///|
/// Returns the current version-fenced editing state of a `text_field` / `multiline_text_field`.
pub fn UiApp::text_input_state(
  self : UiApp,
  handle : ViewHandle,
) -> TextInputState? {
  let vid = handle.view_id()
  if self.core.disposed || vid <= 0 {
    return None
  }
  match self.core.views.get(vid) {
    Some(v) if v.kind == @ui_wire.ViewKind::TextField ||
      v.kind == @ui_wire.ViewKind::MultilineTextField =>
      match v.text_input {
        Some(ti) => Some(ti.to_state())
        None => None
      }
    _ => None
  }
}

///|
/// Returns telemetry statistics for a mounted `virtual_list` handle.
pub fn UiApp::virtual_list_stats(
  self : UiApp,
  handle : ViewHandle,
) -> VirtualListStats? {
  let vid = handle.view_id()
  if self.core.disposed || vid <= 0 {
    return None
  }
  match self.core.virtual_lists.get(vid) {
    Some(hook) => Some((hook.get_stats)())
    None => None
  }
}

///|
/// Total number of stale or expired external text writes discarded by version fencing.
pub fn UiApp::stale_text_writes_ignored(self : UiApp) -> Int32 {
  self.core.stale_text_writes_ignored
}

///|
/// Total number of currently mounted rows across all active `virtual_list` instances.
pub fn UiApp::active_virtual_list_mounted_rows(self : UiApp) -> Int32 {
  let mut total = 0
  for _, hook in self.core.virtual_lists {
    total = total + (hook.get_stats)().mounted_rows
  }
  total
}

///|
/// Total number of currently pinned rows across all active `virtual_list` instances.
pub fn UiApp::active_virtual_list_pinned_rows(self : UiApp) -> Int32 {
  let mut total = 0
  for _, hook in self.core.virtual_lists {
    total = total + (hook.get_stats)().pinned_rows
  }
  total
}

///|
/// Total number of currently departing rows across all active `virtual_list` instances.
pub fn UiApp::active_virtual_list_departing_rows(self : UiApp) -> Int32 {
  let mut total = 0
  for _, hook in self.core.virtual_lists {
    total = total + (hook.get_stats)().departing_rows
  }
  total
}

///|
/// Peak mounted row count observed across all active `virtual_list` instances.
pub fn UiApp::peak_virtual_list_mounted_rows(self : UiApp) -> Int32 {
  let mut peak = 0
  for _, hook in self.core.virtual_lists {
    let p = (hook.get_stats)().peak_mounted_rows
    if p > peak {
      peak = p
    }
  }
  peak
}

///|
/// Peak layout node count observed across all active `virtual_list` instances.
pub fn UiApp::peak_virtual_list_layout_nodes(self : UiApp) -> Int32 {
  let mut peak = 0
  for _, hook in self.core.virtual_lists {
    let p = (hook.get_stats)().peak_layout_nodes
    if p > peak {
      peak = p
    }
  }
  peak
}
