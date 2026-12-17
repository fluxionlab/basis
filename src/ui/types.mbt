///|
fn clamp_byte(v : Int32) -> UInt32 {
  if v <= 0 {
    0U
  } else if v >= 255 {
    255U
  } else {
    v.reinterpret_as_uint()
  }
}

///|
fn is_finite_f64(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn sanitize_non_neg(v : Double) -> Double {
  if is_finite_f64(v) && v > 0.0 {
    v
  } else {
    0.0
  }
}

///|
fn sanitize_finite(v : Double) -> Double {
  if is_finite_f64(v) {
    if v == 0.0 {
      0.0
    } else {
      v
    }
  } else {
    0.0
  }
}

///|
fn sanitize_opacity(v : Double) -> Double {
  if !is_finite_f64(v) {
    1.0
  } else if v <= 0.0 {
    0.0
  } else if v >= 1.0 {
    1.0
  } else {
    v
  }
}

///|
/// Packed 32-bit RGBA color (`0xRRGGBBAA`).
#derive(Eq, Hash, @debug.Debug)
pub struct Color {
  priv rgba : UInt32
}

///|
pub fn Color::rgba(r : Int32, g : Int32, b : Int32, a : Int32) -> Color {
  let packed = (clamp_byte(r) << 24) |
    (clamp_byte(g) << 16) |
    (clamp_byte(b) << 8) |
    clamp_byte(a)
  { rgba: packed }
}

///|
pub fn Color::rgb(r : Int32, g : Int32, b : Int32) -> Color {
  Color::rgba(r, g, b, 255)
}

///|
pub fn Color::from_rgba_u32(rgba : UInt32) -> Color {
  { rgba, }
}

///|
pub fn Color::to_rgba_u32(self : Color) -> UInt32 {
  self.rgba
}

///|
pub fn Color::transparent() -> Color {
  { rgba: 0U }
}

///|
pub fn Color::white() -> Color {
  Color::rgb(255, 255, 255)
}

///|
pub fn Color::black() -> Color {
  Color::rgb(0, 0, 0)
}

///|
/// Non-negative logical safe-area insets (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct SafeAreaInsets {
  priv top : Double
  priv left : Double
  priv bottom : Double
  priv right : Double
}

///|
pub fn SafeAreaInsets::zero() -> SafeAreaInsets {
  { top: 0.0, left: 0.0, bottom: 0.0, right: 0.0 }
}

///|
pub fn SafeAreaInsets::new(
  top~ : Double = 0.0,
  left~ : Double = 0.0,
  bottom~ : Double = 0.0,
  right~ : Double = 0.0,
) -> SafeAreaInsets {
  {
    top: sanitize_non_neg(top),
    left: sanitize_non_neg(left),
    bottom: sanitize_non_neg(bottom),
    right: sanitize_non_neg(right),
  }
}

///|
pub fn SafeAreaInsets::top(self : SafeAreaInsets) -> Double {
  self.top
}

///|
pub fn SafeAreaInsets::left(self : SafeAreaInsets) -> Double {
  self.left
}

///|
pub fn SafeAreaInsets::bottom(self : SafeAreaInsets) -> Double {
  self.bottom
}

///|
pub fn SafeAreaInsets::right(self : SafeAreaInsets) -> Double {
  self.right
}

///|
/// Lightweight value-type handle identifying a mounted view (`0` = invalid).
/// Holds no strong references to coordinator or `OwnerScope`.
#derive(Eq, Hash, @debug.Debug)
pub struct ViewHandle {
  priv id : Int32
}

///|
pub fn ViewHandle::invalid() -> ViewHandle {
  { id: 0 }
}

///|
/// Reconstructs a `ViewHandle` from a raw view ID (`<= 0` normalizes to `invalid()`).
pub fn ViewHandle::from_id(id : Int32) -> ViewHandle {
  if id > 0 {
    { id, }
  } else {
    { id: 0 }
  }
}

///|
pub fn ViewHandle::is_valid(self : ViewHandle) -> Bool {
  self.id > 0
}

///|
pub fn ViewHandle::view_id(self : ViewHandle) -> Int32 {
  self.id
}

///|
/// Lightweight value-type handle identifying a MoonBit-registered memory image
/// (`0` = invalid). Bridges both `ctx.image(handle.uri())` and `@locus` canvas
/// `DrawImage` via `handle.locus_image_id()`.
#derive(Eq, Hash, @debug.Debug)
pub struct ImageHandle {
  priv id : Int32
}

///|
pub fn ImageHandle::invalid() -> ImageHandle {
  { id: 0 }
}

///|
pub fn ImageHandle::is_valid(self : ImageHandle) -> Bool {
  self.id > 0
}

///|
pub fn ImageHandle::image_id(self : ImageHandle) -> Int32 {
  self.id
}

///|
pub fn ImageHandle::uri(self : ImageHandle) -> String {
  if self.id > 0 {
    "memory://\{self.id}"
  } else {
    ""
  }
}

///|
pub fn ImageHandle::locus_image_id(self : ImageHandle) -> @locus.ImageId {
  if self.id > 0 {
    @locus.ImageId::from_raw(self.id)
  } else {
    @locus.ImageId::none()
  }
}

///|
/// In-memory image payload accepted by `ViewCtx::register_image` / `UiApp::register_image`.
#derive(Eq, @debug.Debug)
pub(all) enum ImageData {
  Png(Bytes)
  Rgba8(width~ : Int32, height~ : Int32, pixels~ : Bytes)
}

///|
/// Font weight preset for `TextBuilder::font_weight` / `bind_font_weight`.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum FontWeight {
  Regular
  Medium
  Semibold
  Bold
}

///|
pub fn FontWeight::to_code(self : FontWeight) -> Int32 {
  match self {
    Regular => 400
    Medium => 500
    Semibold => 600
    Bold => 700
  }
}

///|
pub fn FontWeight::from_code(code : Int32) -> FontWeight? {
  match code {
    400 => Some(Regular)
    500 => Some(Medium)
    600 => Some(Semibold)
    700 => Some(Bold)
    _ => None
  }
}

///|
/// Horizontal text alignment for `TextBuilder::text_align`.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum TextAlign {
  Start
  Center
  End
}

///|
pub fn TextAlign::to_code(self : TextAlign) -> Int32 {
  match self {
    Start => 0
    Center => 1
    End => 2
  }
}

///|
pub fn TextAlign::from_code(code : Int32) -> TextAlign? {
  match code {
    0 => Some(Start)
    1 => Some(Center)
    2 => Some(End)
    _ => None
  }
}

///|
/// Pointer event phases dispatched to container and button handlers.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum PointerKind {
  Down
  Up
  Cancel
}

///|
/// Validated finite pointer event payload (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct PointerEvent {
  priv kind : PointerKind
  priv x : Double
  priv y : Double
}

///|
pub fn PointerEvent::new(
  kind : PointerKind,
  x : Double,
  y : Double,
) -> PointerEvent {
  { kind, x: sanitize_finite(x), y: sanitize_finite(y) }
}

///|
pub fn PointerEvent::kind(self : PointerEvent) -> PointerKind {
  self.kind
}

///|
pub fn PointerEvent::x(self : PointerEvent) -> Double {
  self.x
}

///|
pub fn PointerEvent::y(self : PointerEvent) -> Double {
  self.y
}

///|
/// Cumulative and per-last-frame incremental telemetry exposed by `UiApp`.
#derive(Eq, @debug.Debug)
pub struct UiStats {
  layout_solves : Int32
  text_measures : Int32
  layout_cache_hits : Int32
  submitted_frames : Int32
  rejected_frames : Int32
  emitted_ops : Int32
  emitted_bytes : Int32
  last_frame_ops : Int32
  last_frame_layout_solves : Int32
  last_frame_text_measures : Int32
  stale_image_events_ignored : Int32
  reconnect_count : Int32
}

///|
/// Validated finite scroll event payload dispatched to `scroll_view` / `virtual_list` handlers.
#derive(Eq, @debug.Debug)
pub struct ScrollEvent {
  priv offset_x : Double
  priv offset_y : Double
  priv viewport_w : Double
  priv viewport_h : Double
  priv dragging : Bool
  priv decelerating : Bool
}

///|
pub fn ScrollEvent::new(
  offset_x~ : Double = 0.0,
  offset_y~ : Double = 0.0,
  viewport_w~ : Double = 0.0,
  viewport_h~ : Double = 0.0,
  dragging~ : Bool = false,
  decelerating~ : Bool = false,
) -> ScrollEvent {
  {
    offset_x: sanitize_non_neg(offset_x),
    offset_y: sanitize_non_neg(offset_y),
    viewport_w: sanitize_non_neg(viewport_w),
    viewport_h: sanitize_non_neg(viewport_h),
    dragging,
    decelerating,
  }
}

///|
pub fn ScrollEvent::offset_x(self : ScrollEvent) -> Double {
  self.offset_x
}

///|
pub fn ScrollEvent::offset_y(self : ScrollEvent) -> Double {
  self.offset_y
}

///|
pub fn ScrollEvent::viewport_w(self : ScrollEvent) -> Double {
  self.viewport_w
}

///|
pub fn ScrollEvent::viewport_h(self : ScrollEvent) -> Double {
  self.viewport_h
}

///|
pub fn ScrollEvent::dragging(self : ScrollEvent) -> Bool {
  self.dragging
}

///|
pub fn ScrollEvent::decelerating(self : ScrollEvent) -> Bool {
  self.decelerating
}

///|
/// Snapshot of a composable `text_field` / `multiline_text_field` version-fenced editing state.
#derive(Eq, @debug.Debug)
pub struct TextInputState {
  text : String
  version : Int32
  sel_start : Int32
  sel_end : Int32
  marked_start : Int32
  marked_end : Int32
  focused : Bool
}

///|
pub fn TextInputState::is_composing(self : TextInputState) -> Bool {
  self.marked_start >= 0 && self.marked_end >= self.marked_start
}

///|
/// Layered telemetry snapshot for a mounted `virtual_list` instance (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct VirtualListStats {
  total_items : Int32
  mounted_rows : Int32
  pinned_rows : Int32
  departing_rows : Int32
  peak_mounted_rows : Int32
  peak_layout_nodes : Int32
  window_start : Int32
  window_end : Int32
  scroll_offset_y : Double
  content_width : Double
  content_height : Double
  patch_batches : Int32
  refused_batches : Int32
  fenwick_updates : Int32
  max_width_queries : Int32
  offset_corrections : Int32
}

///|
/// Synchronous pointer event phases routed directly to a mounted `canvas_view`.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum CanvasPointerKind {
  Down
  Move
  Up
  Cancel
}

///|
pub fn CanvasPointerKind::to_code(self : CanvasPointerKind) -> Int32 {
  match self {
    Down => @ui_wire.CANVAS_POINTER_DOWN
    Move => @ui_wire.CANVAS_POINTER_MOVE
    Up => @ui_wire.CANVAS_POINTER_UP
    Cancel => @ui_wire.CANVAS_POINTER_CANCEL
  }
}

///|
pub fn CanvasPointerKind::from_code(code : Int32) -> CanvasPointerKind? {
  match code {
    1 => Some(Down)
    2 => Some(Move)
    3 => Some(Up)
    4 => Some(Cancel)
    _ => None
  }
}

///|
/// Telemetry snapshot for a mounted `navigation_stack` or `bottom_sheet`.
#derive(Eq, @debug.Debug)
pub struct NavOverlayStats {
  depth : Int32
  sheet_open : Bool
  active_page_view_id : Int32
  active_transaction_id : Int32
  last_transaction_id : Int32
  progress : Double
  departing_count : Int32
  disposal_count : Int32
  commit_count : Int32
  cancel_count : Int32
}

///|
/// Telemetry snapshot for a mounted `canvas_view` instance.
#derive(Eq, @debug.Debug)
pub struct CanvasStats {
  frames_emitted : Int32
  noop_skips : Int32
  empty_ops_clears : Int32
  full_redraws : Int32
  backing_lost_count : Int32
  pointer_calls : Int32
  active_pointers : Int32
  active_captures : Int32
  prevent_parent_pointers : Int32
  active_scene_nodes : Int32
  active_shaped_texts : Int32
  pending_retired_shaped_texts : Int32
  canvas_layout_held_texts : Int32
  a11y_node_count : Int32
}
