///|
priv struct TextPoolEntry {
  mut layout_held : Bool
  mut view_or_scene_held : Int32
  mut candidate_held : Int32
  mut draw_in_flight : Int32
  text : String
  font_size : Double
  font_weight : Int32
  text_align : Int32
  max_lines : Int32
  ellipsis : Bool
  base_font_family : String
}

///|
/// Isomorphic four-party `ShapedTextId` resource pool (`1..2147483647`, `D-05`),
/// modeling `layout_held`, `view_or_scene_held`, `candidate_held`, and `draw_in_flight`.
pub struct FourPartyTextPool {
  priv mut next_id : Int32
  priv entries : Map[Int32, TextPoolEntry]
  priv freed_ids : Map[Int32, Unit]
  priv mut measure_count : Int32
  priv mut layout_release_count : Int32
  priv mut physical_free_count : Int32
  priv mut violation_count : Int32
  priv mut premature_release_count : Int32
}

///|
pub fn FourPartyTextPool::new(start_id~ : Int32 = 1) -> FourPartyTextPool {
  let clamped = if start_id >= 1 && start_id <= @ui_wire.MAX_SHAPED_TEXT_ID {
    start_id
  } else {
    1
  }
  {
    next_id: clamped,
    entries: {},
    freed_ids: {},
    measure_count: 0,
    layout_release_count: 0,
    physical_free_count: 0,
    violation_count: 0,
    premature_release_count: 0,
  }
}

///|
fn FourPartyTextPool::allocate_id(self : FourPartyTextPool) -> Int32 {
  let mut candidate = self.next_id
  while self.entries.contains(candidate) {
    candidate = if candidate == @ui_wire.MAX_SHAPED_TEXT_ID {
      1
    } else {
      candidate + 1
    }
  }
  self.next_id = if candidate == @ui_wire.MAX_SHAPED_TEXT_ID {
    1
  } else {
    candidate + 1
  }
  candidate
}

///|
fn FourPartyTextPool::maybe_free(self : FourPartyTextPool, id : Int32) -> Unit {
  match self.entries.get(id) {
    Some(e) =>
      if !e.layout_held &&
        e.view_or_scene_held == 0 &&
        e.candidate_held == 0 &&
        e.draw_in_flight == 0 {
        self.entries.remove(id)
        self.freed_ids[id] = ()
        self.physical_free_count = self.physical_free_count + 1
      }
    None => ()
  }
}

///|
pub fn FourPartyTextPool::stage_candidate(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool {
  match self.entries.get(id) {
    Some(e) => {
      e.candidate_held = e.candidate_held + 1
      true
    }
    None => {
      self.violation_count = self.violation_count + 1
      if self.freed_ids.contains(id) {
        self.premature_release_count = self.premature_release_count + 1
      }
      false
    }
  }
}

///|
pub fn FourPartyTextPool::end_candidate(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool {
  match self.entries.get(id) {
    Some(e) if e.candidate_held > 0 => {
      e.candidate_held = e.candidate_held - 1
      self.maybe_free(id)
      true
    }
    _ => {
      self.violation_count = self.violation_count + 1
      false
    }
  }
}

///|
pub fn FourPartyTextPool::cancel_candidate(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool {
  self.end_candidate(id)
}

///|
pub fn FourPartyTextPool::view_acquire(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool {
  match self.entries.get(id) {
    Some(e) => {
      e.view_or_scene_held = e.view_or_scene_held + 1
      true
    }
    None => {
      self.violation_count = self.violation_count + 1
      if self.freed_ids.contains(id) {
        self.premature_release_count = self.premature_release_count + 1
      }
      false
    }
  }
}

///|
pub fn FourPartyTextPool::view_retire(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool {
  match self.entries.get(id) {
    Some(e) if e.view_or_scene_held > 0 => {
      e.view_or_scene_held = e.view_or_scene_held - 1
      self.maybe_free(id)
      true
    }
    _ => {
      self.violation_count = self.violation_count + 1
      false
    }
  }
}

///|
pub fn FourPartyTextPool::begin_draw_flight(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool {
  match self.entries.get(id) {
    Some(e) => {
      e.draw_in_flight = e.draw_in_flight + 1
      true
    }
    None => {
      self.violation_count = self.violation_count + 1
      if self.freed_ids.contains(id) {
        self.premature_release_count = self.premature_release_count + 1
      }
      false
    }
  }
}

///|
pub fn FourPartyTextPool::end_draw_flight(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool {
  match self.entries.get(id) {
    Some(e) if e.draw_in_flight > 0 => {
      e.draw_in_flight = e.draw_in_flight - 1
      self.maybe_free(id)
      true
    }
    _ => {
      self.violation_count = self.violation_count + 1
      false
    }
  }
}

///|
pub fn FourPartyTextPool::is_live(self : FourPartyTextPool, id : Int32) -> Bool {
  self.entries.contains(id)
}

///|
pub fn FourPartyTextPool::active_count(self : FourPartyTextPool) -> Int32 {
  self.entries.length()
}

///|
pub fn FourPartyTextPool::measure_count(self : FourPartyTextPool) -> Int32 {
  self.measure_count
}

///|
pub fn FourPartyTextPool::layout_release_count(
  self : FourPartyTextPool,
) -> Int32 {
  self.layout_release_count
}

///|
pub fn FourPartyTextPool::physical_free_count(
  self : FourPartyTextPool,
) -> Int32 {
  self.physical_free_count
}

///|
pub fn FourPartyTextPool::violation_count(self : FourPartyTextPool) -> Int32 {
  self.violation_count
}

///|
pub fn FourPartyTextPool::premature_release_count(
  self : FourPartyTextPool,
) -> Int32 {
  self.premature_release_count
}

///|
pub fn FourPartyTextPool::text_of(
  self : FourPartyTextPool,
  id : Int32,
) -> String? {
  match self.entries.get(id) {
    Some(e) => Some(e.text)
    None => None
  }
}

///|
pub fn FourPartyTextPool::font_size_of(
  self : FourPartyTextPool,
  id : Int32,
) -> Double? {
  match self.entries.get(id) {
    Some(e) => Some(e.font_size)
    None => None
  }
}

///|
pub fn FourPartyTextPool::font_weight_of(
  self : FourPartyTextPool,
  id : Int32,
) -> Int32? {
  match self.entries.get(id) {
    Some(e) => Some(e.font_weight)
    None => None
  }
}

///|
pub fn FourPartyTextPool::text_align_of(
  self : FourPartyTextPool,
  id : Int32,
) -> Int32? {
  match self.entries.get(id) {
    Some(e) => Some(e.text_align)
    None => None
  }
}

///|
pub fn FourPartyTextPool::max_lines_of(
  self : FourPartyTextPool,
  id : Int32,
) -> Int32? {
  match self.entries.get(id) {
    Some(e) => Some(e.max_lines)
    None => None
  }
}

///|
pub fn FourPartyTextPool::ellipsis_of(
  self : FourPartyTextPool,
  id : Int32,
) -> Bool? {
  match self.entries.get(id) {
    Some(e) => Some(e.ellipsis)
    None => None
  }
}

///|
pub fn FourPartyTextPool::font_family_of(
  self : FourPartyTextPool,
  id : Int32,
) -> String? {
  match self.entries.get(id) {
    Some(e) => Some(e.base_font_family)
    None => None
  }
}

///|
pub fn FourPartyTextPool::is_clean(self : FourPartyTextPool) -> Bool {
  self.entries.is_empty() &&
  self.violation_count == 0 &&
  self.premature_release_count == 0
}

///|
pub fn FourPartyTextPool::measure(
  self : FourPartyTextPool,
  text : String,
  style : @layout.TextStyle,
  avail_w : @layout.AvailableSpace,
  avail_h : @layout.AvailableSpace,
) -> @layout.TextMeasureResult {
  ignore(avail_h)
  let id = self.allocate_id()
  self.freed_ids.remove(id)
  let font_size = style.font_size()
  let font_weight = style.font_weight().value()
  let max_lines = match style.max_lines() {
    Some(m) if m > 0 => m
    _ => 0
  }
  let (base_font_family, text_align, ellipsis) = @ui_wire.decode_text_layout_meta(
    style.font_family(),
  )
  self.entries[id] = {
    layout_held: true,
    view_or_scene_held: 0,
    candidate_held: 0,
    draw_in_flight: 0,
    text,
    font_size,
    font_weight,
    text_align,
    max_lines,
    ellipsis,
    base_font_family,
  }
  self.measure_count = self.measure_count + 1
  let weight_factor = if font_weight >= 700 {
    1.08
  } else if font_weight >= 600 {
    1.05
  } else if font_weight >= 500 {
    1.025
  } else {
    1.0
  }
  let raw_w = text.length().to_double() * font_size * 0.5 * weight_factor
  let line_h = font_size * 1.25
  let (w, raw_lines) = match avail_w.into_option() {
    Some(max_w) if max_w > 0.0 && raw_w > max_w => {
      let mut n = (raw_w / max_w).ceil().to_int()
      if n < 1 {
        n = 1
      }
      (max_w, n)
    }
    _ => (raw_w, 1)
  }
  let lines = if max_lines > 0 && raw_lines > max_lines {
    max_lines
  } else {
    raw_lines
  }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(w, line_h * lines.to_double()),
    first_baseline=font_size,
    last_baseline=font_size + line_h * (lines - 1).to_double(),
    line_count=lines,
    shaped_text_id=@layout.ShapedTextId::from_pool_index(id),
  )
}

///|
pub fn FourPartyTextPool::release(
  self : FourPartyTextPool,
  id : @layout.ShapedTextId,
) -> Unit {
  self.layout_release_count = self.layout_release_count + 1
  guard id.to_pool_index() is Some(raw) else {
    self.violation_count = self.violation_count + 1
    return
  }
  match self.entries.get(raw) {
    Some(e) if e.layout_held => {
      e.layout_held = false
      self.maybe_free(raw)
    }
    _ => self.violation_count = self.violation_count + 1
  }
}

///|
pub impl @layout.TextMeasurer for FourPartyTextPool with fn measure(
  self,
  text,
  style,
  avail_w,
  avail_h,
) {
  self.measure(text, style, avail_w, avail_h)
}

///|
pub impl @layout.TextMeasurer for FourPartyTextPool with fn release(self, id) {
  self.release(id)
}

///|
/// Materialized view node inside `VirtualMobileHost`.
pub struct VirtualView {
  view_id : Int32
  kind : @ui_wire.ViewKind
  mut parent_id : Int32
  children : Array[Int32]
  mut rect : @ui_wire.WireRect
  mut box_style : @ui_wire.WireBoxStyle
  mut shaped_text : @ui_wire.WireShapedText?
  mut image_request_id : Int32
  mut image_tint : UInt32
  mut image_source : String
  mut scroll_props : @ui_wire.WireScrollProps?
  mut scroll_offset_x : Double
  mut scroll_offset_y : Double
  mut scroll_offset_resets : Int32
  mut text_input_props : @ui_wire.WireTextInputProps?
  mut text_input_version : Int32
  mut text_input_text : String
  mut text_input_sel_start : Int32
  mut text_input_sel_end : Int32
  mut text_input_marked_start : Int32
  mut text_input_marked_end : Int32
  mut text_input_focused : Bool
  mut text_input_autofill : @ui_wire.AutofillKind
  mut text_input_placeholder : String
  mut text_input_applied_writes : Int32
  mut text_input_ignored_stale_writes : Int32
  mut nav_overlay_props : @ui_wire.WireNavOverlayProps?
  mut a11y_isolated : Bool
  mut focus_restore_count : Int32
  mut canvas_frame : @ui_wire.WireCanvasFrame?
  mut canvas_held_text_ids : Array[Int32]
  mut canvas_a11y_nodes : Array[@ui_wire.WireCanvasA11yNode]
  priv mut canvas_backing : SoftwareCanvasBacking?
  mut canvas_frame_count : Int32
  mut canvas_redraw_count : Int32
  mut canvas_full_redraw_count : Int32
}

///|
/// Deterministic in-memory mobile host mirroring iOS UIKit and Android Views
/// (`ViewRegistry` + `FourPartyTextPool` + persistent RGBA8 canvas backing + binary frame validation).
pub struct VirtualMobileHost {
  priv host_gen : Int32
  priv pool : FourPartyTextPool
  priv views : Map[Int32, VirtualView]
  priv registered_images : Map[Int32, RasterImage]
  priv mut root_children : Array[Int32]
  priv mut last_seq : Int32
  priv mut next_event_seq : Int32
  priv mut reject_next : Bool
  priv mut accepted_frames : Int32
  priv mut rejected_frames : Int32
  priv mut last_ops : Array[@ui_wire.DownlinkOp]
  priv mut last_haptic_seq : Int32
  priv haptic_log : Array[(Int32, @ui_wire.HapticKind, Int32)]
}

///|
pub fn VirtualMobileHost::new(
  host_gen~ : Int32 = 1,
  pool_start_id~ : Int32 = 1,
) -> VirtualMobileHost {
  {
    host_gen,
    pool: FourPartyTextPool::new(start_id=pool_start_id),
    views: {},
    registered_images: {},
    root_children: [],
    last_seq: 0,
    next_event_seq: 1,
    reject_next: false,
    accepted_frames: 0,
    rejected_frames: 0,
    last_ops: [],
    last_haptic_seq: 0,
    haptic_log: [],
  }
}

///|
pub fn VirtualMobileHost::active_registered_image_count(
  self : VirtualMobileHost,
) -> Int32 {
  self.registered_images.length()
}

///|
pub fn VirtualMobileHost::haptic_log(
  self : VirtualMobileHost,
) -> Array[(Int32, @ui_wire.HapticKind, Int32)] {
  self.haptic_log.copy()
}

///|
pub fn VirtualMobileHost::last_haptic_seq(self : VirtualMobileHost) -> Int32 {
  self.last_haptic_seq
}

///|
pub fn VirtualMobileHost::host_gen(self : VirtualMobileHost) -> Int32 {
  self.host_gen
}

///|
pub fn VirtualMobileHost::text_pool(
  self : VirtualMobileHost,
) -> FourPartyTextPool {
  self.pool
}

///|
pub fn VirtualMobileHost::last_seq(self : VirtualMobileHost) -> Int32 {
  self.last_seq
}

///|
pub fn VirtualMobileHost::accepted_frames(self : VirtualMobileHost) -> Int32 {
  self.accepted_frames
}

///|
pub fn VirtualMobileHost::rejected_frames(self : VirtualMobileHost) -> Int32 {
  self.rejected_frames
}

///|
pub fn VirtualMobileHost::last_ops(
  self : VirtualMobileHost,
) -> Array[@ui_wire.DownlinkOp] {
  self.last_ops
}

///|
pub fn VirtualMobileHost::reject_next_frame(self : VirtualMobileHost) -> Unit {
  self.reject_next = true
}

///|
pub fn VirtualMobileHost::active_view_count(self : VirtualMobileHost) -> Int32 {
  self.views.length()
}

///|
pub fn VirtualMobileHost::root_children(
  self : VirtualMobileHost,
) -> Array[Int32] {
  self.root_children.copy()
}

///|
pub fn VirtualMobileHost::view(
  self : VirtualMobileHost,
  view_id : Int32,
) -> VirtualView? {
  self.views.get(view_id)
}

///|
/// Finds the first live view whose accessibility label equals `label`.
pub fn VirtualMobileHost::find_by_a11y_label(
  self : VirtualMobileHost,
  label : String,
) -> VirtualView? {
  let ids : Array[Int32] = []
  for id, _ in self.views {
    ids.push(id)
  }
  ids.sort()
  for id in ids {
    match self.views.get(id) {
      Some(v) if v.box_style.a11y_label() == label => return Some(v)
      _ => ()
    }
  }
  None
}

///|
/// Finds the first live view (by ascending `view_id`) whose non-empty `test_id`
/// equals `test_id`. Empty queries always return `None`.
pub fn VirtualMobileHost::find_by_test_id(
  self : VirtualMobileHost,
  test_id : String,
) -> VirtualView? {
  if test_id.length() == 0 {
    return None
  }
  let ids : Array[Int32] = []
  for id, _ in self.views {
    ids.push(id)
  }
  ids.sort()
  for id in ids {
    match self.views.get(id) {
      Some(v) if v.box_style.test_id() == test_id => return Some(v)
      _ => ()
    }
  }
  None
}

///|
fn VirtualMobileHost::next_seq(self : VirtualMobileHost) -> Int32 {
  let s = self.next_event_seq
  self.next_event_seq = s + 1
  s
}

///|
/// Encodes a `Press` uplink packet targeting `view_id`.
pub fn VirtualMobileHost::encode_press(
  self : VirtualMobileHost,
  view_id : Int32,
) -> Bytes raise @ui_wire.WireError {
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::Press,
  })
}

///|
/// Encodes a `PointerDown` / `PointerUp` / `PointerCancel` uplink packet.
pub fn VirtualMobileHost::encode_pointer(
  self : VirtualMobileHost,
  view_id : Int32,
  kind : PointerKind,
  x : Double,
  y : Double,
) -> Bytes raise @ui_wire.WireError {
  let pt = @ui_wire.WirePoint::new(x, y)
  let ev_kind = match kind {
    Down => @ui_wire.UplinkKind::PointerDown(pt)
    Up => @ui_wire.UplinkKind::PointerUp(pt)
    Cancel => @ui_wire.UplinkKind::PointerCancel(pt)
  }
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: ev_kind,
  })
}

///|
/// Encodes an `ImageLoaded` uplink packet targeting `view_id` & `request_id`.
pub fn VirtualMobileHost::encode_image_loaded(
  self : VirtualMobileHost,
  view_id : Int32,
  request_id : Int32,
  width : Double,
  height : Double,
) -> Bytes raise @ui_wire.WireError {
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::ImageLoaded(
      request_id~,
      size=@ui_wire.WireSize::new(width, height),
    ),
  })
}

///|
/// Encodes an `ImageFailed` uplink packet targeting `view_id` & `request_id`.
pub fn VirtualMobileHost::encode_image_failed(
  self : VirtualMobileHost,
  view_id : Int32,
  request_id : Int32,
) -> Bytes raise @ui_wire.WireError {
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::ImageFailed(request_id~),
  })
}

///|
/// Encodes an `EnvironmentChanged` uplink packet (`88B` if default keyboard/font_scale, else `104B`).
pub fn VirtualMobileHost::encode_environment(
  self : VirtualMobileHost,
  dark_mode~ : Bool,
  width~ : Double,
  height~ : Double,
  scale~ : Double,
  safe_top~ : Double = 0.0,
  safe_left~ : Double = 0.0,
  safe_bottom~ : Double = 0.0,
  safe_right~ : Double = 0.0,
  keyboard_inset~ : Double = 0.0,
  font_scale~ : Double = 1.0,
) -> Bytes raise @ui_wire.WireError {
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id: 0,
    kind: @ui_wire.UplinkKind::EnvironmentChanged(
      @ui_wire.WireEnvironment::new(
        dark_mode~,
        width~,
        height~,
        scale~,
        safe_top~,
        safe_left~,
        safe_bottom~,
        safe_right~,
        keyboard_inset~,
        font_scale~,
      ),
    ),
  })
}

///|
/// Encodes a `NavTransaction` uplink packet (`Start` / `Progress` / `Cancel` / `Commit`).
pub fn VirtualMobileHost::encode_nav_transaction(
  self : VirtualMobileHost,
  view_id : Int32,
  phase : @ui_wire.NavTransactionPhase,
  transaction_id : Int32,
  progress~ : Double = 0.0,
) -> Bytes raise @ui_wire.WireError {
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::NavTransaction(
      @ui_wire.WireNavTransaction::new(phase~, transaction_id~, progress~),
    ),
  })
}

///|
/// Encodes a `CanvasA11yAction` uplink packet targeting a virtual canvas item.
pub fn VirtualMobileHost::encode_canvas_a11y_action(
  self : VirtualMobileHost,
  view_id : Int32,
  action : @ui_wire.CanvasA11yActionKind,
  item_id : Int32,
) -> Bytes raise @ui_wire.WireError {
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::CanvasA11yAction(action~, item_id~),
  })
}

///|
/// Simulates OS backing-store loss on `view_id` (clearing its persistent pixel buffer)
/// and encodes a `CanvasBackingLost` uplink packet.
pub fn VirtualMobileHost::encode_canvas_backing_lost(
  self : VirtualMobileHost,
  view_id : Int32,
) -> Bytes raise @ui_wire.WireError {
  match self.views.get(view_id) {
    Some(v) => v.canvas_backing = None
    None => ()
  }
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::CanvasBackingLost,
  })
}

///|
/// Simulates a native scroll on `view_id` and encodes a `ScrollChanged` uplink packet.
pub fn VirtualMobileHost::encode_scroll(
  self : VirtualMobileHost,
  view_id : Int32,
  offset_x : Double,
  offset_y : Double,
  viewport_w~ : Double = 0.0,
  viewport_h~ : Double = 0.0,
  dragging~ : Bool = false,
  decelerating~ : Bool = false,
) -> Bytes raise @ui_wire.WireError {
  let ox = sanitize_non_neg(offset_x)
  let oy = sanitize_non_neg(offset_y)
  let mut vw = sanitize_non_neg(viewport_w)
  let mut vh = sanitize_non_neg(viewport_h)
  match self.views.get(view_id) {
    Some(v) => {
      v.scroll_offset_x = ox
      v.scroll_offset_y = oy
      if vw == 0.0 {
        vw = v.rect.width()
      }
      if vh == 0.0 {
        vh = v.rect.height()
      }
    }
    None => ()
  }
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::ScrollChanged(
      @ui_wire.WireScrollEvent::new(
        offset_x=ox,
        offset_y=oy,
        viewport_w=vw,
        viewport_h=vh,
        dragging~,
        decelerating~,
      ),
    ),
  })
}

///|
/// Simulates a native text/IME edit on `view_id`, increments its host-side
/// `text_input_version`, and encodes a `TextInputSnapshot` uplink packet.
pub fn VirtualMobileHost::encode_text_input_snapshot(
  self : VirtualMobileHost,
  view_id : Int32,
  text~ : String,
  sel_start~ : Int32,
  sel_end~ : Int32,
  marked_start~ : Int32 = -1,
  marked_end~ : Int32 = -1,
  focused~ : Bool = true,
) -> Bytes raise @ui_wire.WireError {
  let next_ver = match self.views.get(view_id) {
    Some(v) => {
      v.text_input_version = v.text_input_version + 1
      v.text_input_text = text
      v.text_input_sel_start = sel_start
      v.text_input_sel_end = sel_end
      v.text_input_marked_start = marked_start
      v.text_input_marked_end = marked_end
      v.text_input_focused = focused
      v.text_input_version
    }
    None => 1
  }
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::TextInputSnapshot(
      @ui_wire.WireTextInputSnapshot::new(
        version=next_ver,
        sel_start~,
        sel_end~,
        marked_start~,
        marked_end~,
        focused~,
        text~,
      ),
    ),
  })
}

///|
/// Simulates a native focus transition on `view_id` and encodes a `TextInputFocus` uplink packet.
pub fn VirtualMobileHost::encode_text_input_focus(
  self : VirtualMobileHost,
  view_id : Int32,
  focused~ : Bool,
) -> Bytes raise @ui_wire.WireError {
  match self.views.get(view_id) {
    Some(v) => v.text_input_focused = focused
    None => ()
  }
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::TextInputFocus(focused~),
  })
}

///|
/// Simulates a single-line return/submit key press on `view_id` and encodes a `TextInputSubmit` uplink packet.
pub fn VirtualMobileHost::encode_text_input_submit(
  self : VirtualMobileHost,
  view_id : Int32,
) -> Bytes raise @ui_wire.WireError {
  @ui_wire.encode_event({
    host_gen: self.host_gen,
    event_seq: self.next_seq(),
    view_id,
    kind: @ui_wire.UplinkKind::TextInputSubmit,
  })
}

///|
fn is_actively_isolating_modal_dialog(v : VirtualView) -> Bool {
  if v.kind != @ui_wire.ViewKind::ModalDialog {
    return false
  }
  match v.nav_overlay_props {
    Some(props) => props.active_page_view_id() > 0 && props.modal_a11y_isolate()
    None => false
  }
}

///|
fn is_actively_isolating_bottom_sheet(v : VirtualView) -> Bool {
  if v.kind != @ui_wire.ViewKind::BottomSheet {
    return false
  }
  match v.nav_overlay_props {
    Some(props) => props.sheet_open() && props.modal_a11y_isolate()
    None => false
  }
}

///|
fn VirtualMobileHost::sync_overlay_children_isolation(
  self : VirtualMobileHost,
  parent : VirtualView,
) -> Unit {
  match parent.nav_overlay_props {
    Some(props) => {
      let active = props.active_page_view_id()
      let isolate = props.modal_a11y_isolate()
      for cid in parent.children {
        match self.views.get(cid) {
          Some(child) => child.a11y_isolated = isolate && cid != active
          None => ()
        }
      }
    }
    None => ()
  }
}

///|
/// Recomputes direct-child `a11y_isolated` with two-level priority (`D-01`, `D-02`):
/// 1. Topmost active isolating `ModalDialog` isolates ALL siblings (including open `BottomSheet`s).
/// 2. Otherwise, any open isolating `BottomSheet` isolates non-sheet siblings.
/// For overlay containers (`NavigationStack`, `BottomSheet`, `ModalDialog`), isolates non-active pages.
fn VirtualMobileHost::sync_parent_bottom_sheet_isolation(
  self : VirtualMobileHost,
  parent_id : Int32,
) -> Unit {
  if parent_id < 0 {
    return
  }
  let children = if parent_id == 0 {
    self.root_children
  } else {
    match self.views.get(parent_id) {
      Some(p) => {
        if p.kind == @ui_wire.ViewKind::NavigationStack ||
          p.kind == @ui_wire.ViewKind::BottomSheet ||
          p.kind == @ui_wire.ViewKind::ModalDialog {
          self.sync_overlay_children_isolation(p)
          return
        }
        p.children
      }
      None => return
    }
  }
  let mut topmost_modal_id : Int32 = 0
  for cid in children {
    match self.views.get(cid) {
      Some(c) if is_actively_isolating_modal_dialog(c) => topmost_modal_id = cid
      _ => ()
    }
  }
  if topmost_modal_id > 0 {
    for cid in children {
      match self.views.get(cid) {
        Some(c) => c.a11y_isolated = cid != topmost_modal_id
        None => ()
      }
    }
    return
  }
  let mut has_isolating_sheet = false
  for cid in children {
    match self.views.get(cid) {
      Some(c) if is_actively_isolating_bottom_sheet(c) => {
        has_isolating_sheet = true
        break
      }
      _ => ()
    }
  }
  for cid in children {
    match self.views.get(cid) {
      Some(c) =>
        c.a11y_isolated = if is_actively_isolating_bottom_sheet(c) {
          false
        } else {
          has_isolating_sheet
        }
      None => ()
    }
  }
}

///|
/// Decodes, validates, and atomically applies an encoded downlink mutation frame
/// following the `D-05` four-party staging/acquire-before-retire protocol.
pub fn VirtualMobileHost::submit(
  self : VirtualMobileHost,
  bytes : Bytes,
) -> Bool {
  let frame = @ui_wire.decode_frame(bytes) catch { _ => return false }
  if frame.host_gen != self.host_gen || frame.frame_seq <= self.last_seq {
    return false
  }
  if !frame.is_full_sync() && frame.base_seq != self.last_seq {
    return false
  }
  // Phase A: Stage all candidate ShapedTextIds (SetShapedText + SetCanvasFrame.active_text_ids)
  // before validation/rejection; atomically roll back on any failure.
  let staged : Array[Int32] = []
  for op in frame.ops {
    match op {
      SetShapedText(text~, ..) => {
        let tid = text.shaped_text_id()
        if tid > 0 {
          if !self.pool.stage_candidate(tid) {
            for s in staged {
              ignore(self.pool.cancel_candidate(s))
            }
            return false
          }
          staged.push(tid)
        }
      }
      SetCanvasFrame(frame=cf, ..) =>
        for tid in cf.active_text_ids() {
          if !self.pool.stage_candidate(tid) {
            for s in staged {
              ignore(self.pool.cancel_candidate(s))
            }
            return false
          }
          staged.push(tid)
        }
      _ => ()
    }
  }
  if self.reject_next {
    self.reject_next = false
    self.rejected_frames = self.rejected_frames + 1
    for s in staged {
      ignore(self.pool.cancel_candidate(s))
    }
    return false
  }
  let retired_text_ids : Array[Int32] = []
  if frame.is_full_sync() {
    for _, v in self.views {
      match v.shaped_text {
        Some(st) if st.shaped_text_id() > 0 =>
          retired_text_ids.push(st.shaped_text_id())
        _ => ()
      }
      for tid in v.canvas_held_text_ids {
        retired_text_ids.push(tid)
      }
    }
    self.views.clear()
    self.registered_images.clear()
    self.root_children = []
  }
  for op in frame.ops {
    match op {
      CreateView(view_id~, kind~) =>
        self.views[view_id] = {
          view_id,
          kind,
          parent_id: -1,
          children: [],
          rect: @ui_wire.WireRect::zero(),
          box_style: @ui_wire.WireBoxStyle::new(),
          shaped_text: None,
          image_request_id: 0,
          image_tint: 0U,
          image_source: "",
          scroll_props: None,
          scroll_offset_x: 0.0,
          scroll_offset_y: 0.0,
          scroll_offset_resets: 0,
          text_input_props: None,
          text_input_version: 0,
          text_input_text: "",
          text_input_sel_start: 0,
          text_input_sel_end: 0,
          text_input_marked_start: -1,
          text_input_marked_end: -1,
          text_input_focused: false,
          text_input_autofill: @ui_wire.AutofillKind::None,
          text_input_placeholder: "",
          text_input_applied_writes: 0,
          text_input_ignored_stale_writes: 0,
          nav_overlay_props: None,
          a11y_isolated: false,
          focus_restore_count: 0,
          canvas_frame: None,
          canvas_held_text_ids: [],
          canvas_a11y_nodes: [],
          canvas_backing: None,
          canvas_frame_count: 0,
          canvas_redraw_count: 0,
          canvas_full_redraw_count: 0,
        }
      InsertChild(parent_id~, child_id~, index~) => {
        let target_list = if parent_id == 0 {
          self.root_children
        } else {
          match self.views.get(parent_id) {
            Some(p) => p.children
            None => []
          }
        }
        let clamped = if index < 0 {
          0
        } else if index > target_list.length() {
          target_list.length()
        } else {
          index
        }
        target_list.insert(clamped, child_id)
        match self.views.get(child_id) {
          Some(c) => c.parent_id = parent_id
          None => ()
        }
        self.sync_parent_bottom_sheet_isolation(parent_id)
      }
      RemoveChild(parent_id~, child_id~) => {
        let target_list = if parent_id == 0 {
          self.root_children
        } else {
          match self.views.get(parent_id) {
            Some(p) => p.children
            None => []
          }
        }
        for i = 0; i < target_list.length(); i = i + 1 {
          if target_list[i] == child_id {
            ignore(target_list.remove(i))
            break
          }
        }
        match self.views.get(child_id) {
          Some(c) if c.parent_id == parent_id => {
            c.parent_id = -1
            c.a11y_isolated = false
          }
          _ => ()
        }
        self.sync_parent_bottom_sheet_isolation(parent_id)
      }
      ReorderChildren(parent_id~, child_ids~) => {
        if parent_id == 0 {
          self.root_children = child_ids.copy()
        } else {
          match self.views.get(parent_id) {
            Some(p) => {
              p.children.clear()
              for cid in child_ids {
                p.children.push(cid)
              }
            }
            None => ()
          }
        }
        for cid in child_ids {
          match self.views.get(cid) {
            Some(c) => c.parent_id = parent_id
            None => ()
          }
        }
        self.sync_parent_bottom_sheet_isolation(parent_id)
      }
      SetLayoutFrame(view_id~, rect~) =>
        match self.views.get(view_id) {
          Some(v) => v.rect = rect
          None => ()
        }
      SetBoxStyle(view_id~, style~) =>
        match self.views.get(view_id) {
          Some(v) => v.box_style = style
          None => ()
        }
      SetShapedText(view_id~, text~) =>
        match self.views.get(view_id) {
          Some(v) => {
            // Acquire new ID before retiring old ID (A -> B -> A zero premature release).
            let new_id = text.shaped_text_id()
            if new_id > 0 {
              ignore(self.pool.view_acquire(new_id))
            }
            match v.shaped_text {
              Some(old) if old.shaped_text_id() > 0 =>
                retired_text_ids.push(old.shaped_text_id())
              _ => ()
            }
            v.shaped_text = Some(text)
          }
          None => ()
        }
      SetImage(view_id~, request_id~, tint_rgba~, source~) =>
        match self.views.get(view_id) {
          Some(v) => {
            v.image_request_id = request_id
            v.image_tint = tint_rgba
            v.image_source = source
          }
          None => ()
        }
      SetScrollProps(view_id~, props~) =>
        match self.views.get(view_id) {
          Some(v) => {
            v.scroll_props = Some(props)
            if props.apply_offset_correction() {
              if (v.scroll_offset_x - props.offset_x()).abs() > 0.001 ||
                (v.scroll_offset_y - props.offset_y()).abs() > 0.001 {
                v.scroll_offset_resets = v.scroll_offset_resets + 1
              }
              v.scroll_offset_x = props.offset_x()
              v.scroll_offset_y = props.offset_y()
            }
          }
          None => ()
        }
      SetTextInputProps(view_id~, props~) =>
        match self.views.get(view_id) {
          Some(v) => {
            v.text_input_props = Some(props)
            v.text_input_autofill = props.autofill_kind()
            v.text_input_placeholder = props.placeholder()
            if frame.is_full_sync() {
              // Synchronize host local version to coordinator's basis_version
              // (0 after reconnect, N after same-host reject recovery).
              v.text_input_version = props.basis_version()
            }
            if frame.is_full_sync() ||
              props.basis_version() >= v.text_input_version {
              v.text_input_focused = props.focused()
            }
            if props.apply_text_selection() {
              if frame.is_full_sync() ||
                (
                  props.basis_version() >= v.text_input_version &&
                  v.text_input_marked_start < 0
                ) {
                if v.text_input_text != props.text() {
                  v.text_input_text = props.text()
                  v.text_input_applied_writes = v.text_input_applied_writes + 1
                }
                v.text_input_sel_start = props.sel_start()
                v.text_input_sel_end = props.sel_end()
                v.text_input_marked_start = props.marked_start()
                v.text_input_marked_end = props.marked_end()
              } else {
                v.text_input_ignored_stale_writes = v.text_input_ignored_stale_writes +
                  1
              }
            }
          }
          None => ()
        }
      SetNavOverlayProps(view_id~, props~) =>
        match self.views.get(view_id) {
          Some(v) => {
            v.nav_overlay_props = Some(props)
            if props.restore_focus() {
              v.focus_restore_count = v.focus_restore_count + 1
            }
            if v.kind == @ui_wire.ViewKind::NavigationStack {
              self.sync_overlay_children_isolation(v)
            } else if v.kind == @ui_wire.ViewKind::BottomSheet ||
              v.kind == @ui_wire.ViewKind::ModalDialog {
              self.sync_overlay_children_isolation(v)
              if v.parent_id >= 0 {
                self.sync_parent_bottom_sheet_isolation(v.parent_id)
              } else {
                v.a11y_isolated = false
              }
            }
          }
          None => ()
        }
      SetCanvasFrame(view_id~, frame=cf) =>
        match self.views.get(view_id) {
          Some(v) => {
            // Phase B (D-01 / B-01): acquire ALL new active_text_ids FIRST, then retire ALL old held IDs.
            let new_ids = cf.active_text_ids()
            for tid in new_ids {
              ignore(self.pool.view_acquire(tid))
            }
            for old_tid in v.canvas_held_text_ids {
              retired_text_ids.push(old_tid)
            }
            v.canvas_held_text_ids = new_ids
            v.canvas_frame = Some(cf)
            v.canvas_frame_count = v.canvas_frame_count + 1
            let wire = cf.wire_bytes()
            if wire.length() > 0 {
              let target_s = sanitize_canvas_scale(cf.scale())
              let target_w = compute_canvas_backing_dim_px(
                cf.logical_width(),
                target_s,
              )
              let target_h = compute_canvas_backing_dim_px(
                cf.logical_height(),
                target_s,
              )
              let mut need_new_backing = cf.full_redraw()
              let backing = match v.canvas_backing {
                Some(b) if b.width() == target_w &&
                  b.height() == target_h &&
                  b.scale() == target_s => b
                _ => {
                  need_new_backing = true
                  let b = SoftwareCanvasBacking::new(
                    cf.logical_width(),
                    cf.logical_height(),
                    cf.scale(),
                  )
                  v.canvas_backing = Some(b)
                  b
                }
              }
              ignore(
                backing.apply_wire(
                  wire,
                  full_redraw=need_new_backing,
                  pool=self.pool,
                  images=self.registered_images,
                ),
              )
              v.canvas_redraw_count = v.canvas_redraw_count + 1
              if need_new_backing {
                v.canvas_full_redraw_count = v.canvas_full_redraw_count + 1
              }
            }
          }
          None => ()
        }
      SetCanvasA11yNodes(view_id~, nodes~) =>
        match self.views.get(view_id) {
          Some(v) => v.canvas_a11y_nodes = nodes.copy()
          None => ()
        }
      TriggerHaptic(view_id~, kind~, haptic_seq~) =>
        if haptic_seq > self.last_haptic_seq {
          self.last_haptic_seq = haptic_seq
          self.haptic_log.push((view_id, kind, haptic_seq))
        }
      RegisterImage(image_id~, format~, width~, height~, payload~) =>
        match format {
          @ui_wire.WireImageFormat::Rgba8 =>
            self.registered_images[image_id] = {
              width,
              height,
              pixels: payload,
            }
          @ui_wire.WireImageFormat::Png =>
            match decode_png_rgba8(payload) {
              Some((w, h, px)) =>
                self.registered_images[image_id] = {
                  width: w,
                  height: h,
                  pixels: px,
                }
              None => self.registered_images.remove(image_id)
            }
        }
      UnregisterImage(image_id~) => self.registered_images.remove(image_id)
      DestroyView(view_id~) =>
        match self.views.get(view_id) {
          Some(v) => {
            let old_parent_id = v.parent_id
            match v.shaped_text {
              Some(old) if old.shaped_text_id() > 0 =>
                retired_text_ids.push(old.shaped_text_id())
              _ => ()
            }
            for old_tid in v.canvas_held_text_ids {
              retired_text_ids.push(old_tid)
            }
            v.canvas_held_text_ids = []
            v.canvas_backing = None
            if old_parent_id == 0 {
              for i = 0; i < self.root_children.length(); i = i + 1 {
                if self.root_children[i] == view_id {
                  ignore(self.root_children.remove(i))
                  break
                }
              }
            } else if old_parent_id > 0 {
              match self.views.get(old_parent_id) {
                Some(p) =>
                  for i = 0; i < p.children.length(); i = i + 1 {
                    if p.children[i] == view_id {
                      ignore(p.children.remove(i))
                      break
                    }
                  }
                None => ()
              }
            }
            self.views.remove(view_id)
            if old_parent_id >= 0 {
              self.sync_parent_bottom_sheet_isolation(old_parent_id)
            }
          }
          None => ()
        }
    }
  }
  for tid in retired_text_ids {
    ignore(self.pool.view_retire(tid))
  }
  for s in staged {
    ignore(self.pool.end_candidate(s))
  }
  self.last_seq = frame.frame_seq
  self.accepted_frames = self.accepted_frames + 1
  self.last_ops = frame.ops
  true
}

///|
/// Destroys all materialized host views and retires their `view_or_scene_held` handles.
pub fn VirtualMobileHost::destroy(self : VirtualMobileHost) -> Unit {
  let to_retire : Array[Int32] = []
  for _, v in self.views {
    match v.shaped_text {
      Some(st) if st.shaped_text_id() > 0 => to_retire.push(st.shaped_text_id())
      _ => ()
    }
    for tid in v.canvas_held_text_ids {
      to_retire.push(tid)
    }
    v.canvas_held_text_ids = []
    v.canvas_backing = None
  }
  self.views.clear()
  self.registered_images.clear()
  self.root_children = []
  for tid in to_retire {
    ignore(self.pool.view_retire(tid))
  }
}

///|
/// Returns the physical `(width_px, height_px)` of the persistent canvas backing,
/// or `(0, 0)` when no canvas backing is currently allocated.
pub fn VirtualView::canvas_pixel_size(self : VirtualView) -> (Int32, Int32) {
  match self.canvas_backing {
    Some(b) => (b.width(), b.height())
    None => (0, 0)
  }
}

///|
/// Samples the packed RGBA8 color (`0xRRGGBBAA`) at logical coordinates `(lx, ly)`
/// from the canvas backing (`0U` if absent or out of bounds).
pub fn VirtualView::sample_canvas_rgba(
  self : VirtualView,
  lx : Double,
  ly : Double,
) -> UInt32 {
  match self.canvas_backing {
    Some(b) => b.sample_logical_rgba(lx, ly)
    None => 0U
  }
}

///|
/// Compares the host's persistent incremental canvas backing for `view_id`
/// against a fresh full-viewport reference render from `app`'s scene graph.
/// Returns mismatched pixel count (`0` = bit-exact), or `-1` if unavailable.
pub fn VirtualMobileHost::canvas_diff_against_full_redraw(
  self : VirtualMobileHost,
  app : UiApp,
  view_id : Int32,
) -> Int32 {
  match (self.views.get(view_id), app.core.canvases.get(view_id)) {
    (Some(v), Some(crec)) =>
      match (v.canvas_backing, v.canvas_frame) {
        (Some(backing), Some(cf)) => {
          let full_ref = render_canvas_full_reference(
            crec.scene,
            cf.logical_width(),
            cf.logical_height(),
            cf.scale(),
            pool=self.pool,
            images=self.registered_images,
          )
          backing.diff_pixel_count(full_ref)
        }
        _ => -1
      }
    _ => -1
  }
}

///|
/// Convenience helper that flushes `app` directly into this `VirtualMobileHost`.
pub fn VirtualMobileHost::tick(self : VirtualMobileHost, app : UiApp) -> Bool {
  app.flush(self.pool, bytes => self.submit(bytes))
}
