///|
/// Magic header for downlink view-tree mutation frames (`'B','A','S','U'` LE).
pub const DOWNLINK_MAGIC : Int32 = 0x55534142

///|
/// Magic header for uplink host events (`'B','A','U','E'` LE).
pub const UPLINK_MAGIC : Int32 = 0x45554142

///|
/// Current wire protocol version.
pub const PROTOCOL_VERSION : Int32 = 1

///|
/// Fixed byte size of downlink and uplink frame headers (32 bytes, 8-byte aligned).
pub const HEADER_BYTES : Int32 = 32

///|
/// Fixed byte size of each downlink record header (8 bytes).
pub const RECORD_HEADER_BYTES : Int32 = 8

///|
/// Downlink frame header flag indicating full view-tree re-materialization.
pub const FLAG_FULL_SYNC : Int32 = 1

///|
/// Maximum valid shared `ShapedTextId` handle (`INT32_MAX`).
pub const MAX_SHAPED_TEXT_ID : Int32 = 2147483647

///|
/// Wire encoding and decoding error variants.
#derive(Eq, @debug.Debug)
pub(all) suberror WireError {
  TooShort(Int32)
  BadAlignment(Int32)
  BadMagic(Int32)
  UnsupportedVersion(Int32)
  LengthMismatch(expected~ : Int32, actual~ : Int32)
  InvalidHeaderField(String)
  UnknownOpcode(Int32)
  NonZeroReserved(Int32)
  RecordTruncated(Int32)
  InvalidPayload(String)
  InvalidUtf16(Int32)
  OpCountMismatch(expected~ : Int32, actual~ : Int32)
  InvalidOpOrder(Int32)
}

///|
fn is_finite(value : Double) -> Bool {
  !value.is_nan() && !value.is_inf()
}

///|
fn normalize_zero(value : Double) -> Double {
  if value == 0.0 {
    0.0
  } else {
    value
  }
}

///|
fn sanitize_finite_double(value : Double) -> Double {
  if is_finite(value) {
    normalize_zero(value)
  } else {
    0.0
  }
}

///|
fn sanitize_non_negative_double(value : Double) -> Double {
  if is_finite(value) && value > 0.0 {
    value
  } else {
    0.0
  }
}

///|
fn sanitize_positive_double(value : Double, fallback : Double) -> Double {
  if is_finite(value) && value > 0.0 {
    value
  } else {
    fallback
  }
}

///|
fn sanitize_unit_interval(value : Double) -> Double {
  if !is_finite(value) {
    1.0
  } else if value <= 0.0 {
    0.0
  } else if value >= 1.0 {
    1.0
  } else {
    value
  }
}

///|
/// Native view kinds supported by the Phase 2 composable `ViewCtx` spine.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ViewKind {
  Column
  Row
  Stack
  Box
  Text
  Button
  Image
}

///|
pub fn ViewKind::to_code(self : ViewKind) -> Int32 {
  match self {
    Column => 1
    Row => 2
    Stack => 3
    Box => 4
    Text => 5
    Button => 6
    Image => 7
  }
}

///|
pub fn ViewKind::from_code(code : Int32) -> ViewKind? {
  match code {
    1 => Some(Column)
    2 => Some(Row)
    3 => Some(Stack)
    4 => Some(Box)
    5 => Some(Text)
    6 => Some(Button)
    7 => Some(Image)
    _ => None
  }
}

///|
/// Accessibility role transmitted on box styles for VoiceOver / TalkBack mapping.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum A11yRole {
  None
  Group
  Text
  Button
  Image
  Header
}

///|
pub fn A11yRole::to_code(self : A11yRole) -> Int32 {
  match self {
    None => 0
    Group => 1
    Text => 2
    Button => 3
    Image => 4
    Header => 5
  }
}

///|
pub fn A11yRole::from_code(code : Int32) -> A11yRole? {
  match code {
    0 => Some(None)
    1 => Some(Group)
    2 => Some(Text)
    3 => Some(Button)
    4 => Some(Image)
    5 => Some(Header)
    _ => Option::None
  }
}

///|
/// Validated finite non-negative logical rectangle (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireRect {
  priv x : Double
  priv y : Double
  priv width : Double
  priv height : Double
}

///|
pub fn WireRect::try_new(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> WireRect? {
  if is_finite(x) &&
    is_finite(y) &&
    is_finite(width) &&
    width >= 0.0 &&
    is_finite(height) &&
    height >= 0.0 {
    Some({
      x: normalize_zero(x),
      y: normalize_zero(y),
      width: normalize_zero(width),
      height: normalize_zero(height),
    })
  } else {
    None
  }
}

///|
pub fn WireRect::new(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> WireRect {
  {
    x: sanitize_finite_double(x),
    y: sanitize_finite_double(y),
    width: sanitize_non_negative_double(width),
    height: sanitize_non_negative_double(height),
  }
}

///|
pub fn WireRect::zero() -> WireRect {
  { x: 0.0, y: 0.0, width: 0.0, height: 0.0 }
}

///|
pub fn WireRect::x(self : WireRect) -> Double {
  self.x
}

///|
pub fn WireRect::y(self : WireRect) -> Double {
  self.y
}

///|
pub fn WireRect::width(self : WireRect) -> Double {
  self.width
}

///|
pub fn WireRect::height(self : WireRect) -> Double {
  self.height
}

///|
/// Validated finite 2D point (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WirePoint {
  priv x : Double
  priv y : Double
}

///|
pub fn WirePoint::try_new(x : Double, y : Double) -> WirePoint? {
  if is_finite(x) && is_finite(y) {
    Some({ x: normalize_zero(x), y: normalize_zero(y) })
  } else {
    None
  }
}

///|
pub fn WirePoint::new(x : Double, y : Double) -> WirePoint {
  { x: sanitize_finite_double(x), y: sanitize_finite_double(y) }
}

///|
pub fn WirePoint::x(self : WirePoint) -> Double {
  self.x
}

///|
pub fn WirePoint::y(self : WirePoint) -> Double {
  self.y
}

///|
/// Validated finite non-negative 2D size (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireSize {
  priv width : Double
  priv height : Double
}

///|
pub fn WireSize::try_new(width : Double, height : Double) -> WireSize? {
  if is_finite(width) && width >= 0.0 && is_finite(height) && height >= 0.0 {
    Some({ width: normalize_zero(width), height: normalize_zero(height) })
  } else {
    None
  }
}

///|
pub fn WireSize::new(width : Double, height : Double) -> WireSize {
  {
    width: sanitize_non_negative_double(width),
    height: sanitize_non_negative_double(height),
  }
}

///|
pub fn WireSize::width(self : WireSize) -> Double {
  self.width
}

///|
pub fn WireSize::height(self : WireSize) -> Double {
  self.height
}

///|
/// Validated visual box style payload (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireBoxStyle {
  priv bg_rgba : UInt32
  priv border_rgba : UInt32
  priv border_width : Double
  priv corner_radius : Double
  priv opacity : Double
  priv a11y_role : A11yRole
  priv a11y_label : String
}

///|
pub fn WireBoxStyle::try_new(
  bg_rgba~ : UInt32 = 0U,
  border_rgba~ : UInt32 = 0U,
  border_width~ : Double = 0.0,
  corner_radius~ : Double = 0.0,
  opacity~ : Double = 1.0,
  a11y_role~ : A11yRole = A11yRole::None,
  a11y_label~ : String = "",
) -> WireBoxStyle? {
  if is_finite(border_width) &&
    border_width >= 0.0 &&
    is_finite(corner_radius) &&
    corner_radius >= 0.0 &&
    is_finite(opacity) &&
    opacity >= 0.0 &&
    opacity <= 1.0 {
    Some({
      bg_rgba,
      border_rgba,
      border_width: normalize_zero(border_width),
      corner_radius: normalize_zero(corner_radius),
      opacity: normalize_zero(opacity),
      a11y_role,
      a11y_label,
    })
  } else {
    None
  }
}

///|
pub fn WireBoxStyle::new(
  bg_rgba~ : UInt32 = 0U,
  border_rgba~ : UInt32 = 0U,
  border_width~ : Double = 0.0,
  corner_radius~ : Double = 0.0,
  opacity~ : Double = 1.0,
  a11y_role~ : A11yRole = A11yRole::None,
  a11y_label~ : String = "",
) -> WireBoxStyle {
  {
    bg_rgba,
    border_rgba,
    border_width: sanitize_non_negative_double(border_width),
    corner_radius: sanitize_non_negative_double(corner_radius),
    opacity: sanitize_unit_interval(opacity),
    a11y_role,
    a11y_label,
  }
}

///|
pub fn WireBoxStyle::bg_rgba(self : WireBoxStyle) -> UInt32 {
  self.bg_rgba
}

///|
pub fn WireBoxStyle::border_rgba(self : WireBoxStyle) -> UInt32 {
  self.border_rgba
}

///|
pub fn WireBoxStyle::border_width(self : WireBoxStyle) -> Double {
  self.border_width
}

///|
pub fn WireBoxStyle::corner_radius(self : WireBoxStyle) -> Double {
  self.corner_radius
}

///|
pub fn WireBoxStyle::opacity(self : WireBoxStyle) -> Double {
  self.opacity
}

///|
pub fn WireBoxStyle::a11y_role(self : WireBoxStyle) -> A11yRole {
  self.a11y_role
}

///|
pub fn WireBoxStyle::a11y_label(self : WireBoxStyle) -> String {
  self.a11y_label
}

///|
/// Validated shaped text payload (guaranteed NaN-free and handle within `0..2147483647`).
#derive(Eq, @debug.Debug)
pub struct WireShapedText {
  priv shaped_text_id : Int32
  priv text_rgba : UInt32
  priv font_size : Double
  priv text : String
}

///|
pub fn WireShapedText::try_new(
  shaped_text_id~ : Int32,
  text_rgba~ : UInt32,
  font_size~ : Double,
  text~ : String,
) -> WireShapedText? {
  if shaped_text_id >= 0 &&
    shaped_text_id <= MAX_SHAPED_TEXT_ID &&
    is_finite(font_size) &&
    font_size > 0.0 {
    Some({ shaped_text_id, text_rgba, font_size, text })
  } else {
    None
  }
}

///|
pub fn WireShapedText::new(
  shaped_text_id~ : Int32,
  text_rgba~ : UInt32,
  font_size~ : Double,
  text~ : String,
) -> WireShapedText {
  let clamped_id = if shaped_text_id < 0 { 0 } else { shaped_text_id }
  {
    shaped_text_id: clamped_id,
    text_rgba,
    font_size: sanitize_positive_double(font_size, 14.0),
    text,
  }
}

///|
pub fn WireShapedText::shaped_text_id(self : WireShapedText) -> Int32 {
  self.shaped_text_id
}

///|
pub fn WireShapedText::text_rgba(self : WireShapedText) -> UInt32 {
  self.text_rgba
}

///|
pub fn WireShapedText::font_size(self : WireShapedText) -> Double {
  self.font_size
}

///|
pub fn WireShapedText::text(self : WireShapedText) -> String {
  self.text
}

///|
/// Validated viewport, scale, safe-area, and dark-mode environment payload (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireEnvironment {
  priv dark_mode : Bool
  priv width : Double
  priv height : Double
  priv scale : Double
  priv safe_top : Double
  priv safe_left : Double
  priv safe_bottom : Double
  priv safe_right : Double
}

///|
pub fn WireEnvironment::try_new(
  dark_mode~ : Bool,
  width~ : Double,
  height~ : Double,
  scale~ : Double,
  safe_top~ : Double,
  safe_left~ : Double,
  safe_bottom~ : Double,
  safe_right~ : Double,
) -> WireEnvironment? {
  if is_finite(width) &&
    width > 0.0 &&
    is_finite(height) &&
    height > 0.0 &&
    is_finite(scale) &&
    scale > 0.0 &&
    is_finite(safe_top) &&
    safe_top >= 0.0 &&
    is_finite(safe_left) &&
    safe_left >= 0.0 &&
    is_finite(safe_bottom) &&
    safe_bottom >= 0.0 &&
    is_finite(safe_right) &&
    safe_right >= 0.0 {
    Some({
      dark_mode,
      width,
      height,
      scale,
      safe_top: normalize_zero(safe_top),
      safe_left: normalize_zero(safe_left),
      safe_bottom: normalize_zero(safe_bottom),
      safe_right: normalize_zero(safe_right),
    })
  } else {
    None
  }
}

///|
pub fn WireEnvironment::new(
  dark_mode~ : Bool = false,
  width~ : Double = 390.0,
  height~ : Double = 844.0,
  scale~ : Double = 2.0,
  safe_top~ : Double = 0.0,
  safe_left~ : Double = 0.0,
  safe_bottom~ : Double = 0.0,
  safe_right~ : Double = 0.0,
) -> WireEnvironment {
  {
    dark_mode,
    width: sanitize_positive_double(width, 390.0),
    height: sanitize_positive_double(height, 844.0),
    scale: sanitize_positive_double(scale, 2.0),
    safe_top: sanitize_non_negative_double(safe_top),
    safe_left: sanitize_non_negative_double(safe_left),
    safe_bottom: sanitize_non_negative_double(safe_bottom),
    safe_right: sanitize_non_negative_double(safe_right),
  }
}

///|
pub fn WireEnvironment::dark_mode(self : WireEnvironment) -> Bool {
  self.dark_mode
}

///|
pub fn WireEnvironment::width(self : WireEnvironment) -> Double {
  self.width
}

///|
pub fn WireEnvironment::height(self : WireEnvironment) -> Double {
  self.height
}

///|
pub fn WireEnvironment::scale(self : WireEnvironment) -> Double {
  self.scale
}

///|
pub fn WireEnvironment::safe_top(self : WireEnvironment) -> Double {
  self.safe_top
}

///|
pub fn WireEnvironment::safe_left(self : WireEnvironment) -> Double {
  self.safe_left
}

///|
pub fn WireEnvironment::safe_bottom(self : WireEnvironment) -> Double {
  self.safe_bottom
}

///|
pub fn WireEnvironment::safe_right(self : WireEnvironment) -> Double {
  self.safe_right
}

///|
/// The 9 downlink view-tree mutation opcodes (`D-02`).
#derive(Eq, @debug.Debug)
pub(all) enum DownlinkOp {
  CreateView(view_id~ : Int32, kind~ : ViewKind)
  InsertChild(parent_id~ : Int32, child_id~ : Int32, index~ : Int32)
  RemoveChild(parent_id~ : Int32, child_id~ : Int32)
  ReorderChildren(parent_id~ : Int32, child_ids~ : Array[Int32])
  SetLayoutFrame(view_id~ : Int32, rect~ : WireRect)
  SetBoxStyle(view_id~ : Int32, style~ : WireBoxStyle)
  SetShapedText(view_id~ : Int32, text~ : WireShapedText)
  SetImage(
    view_id~ : Int32,
    request_id~ : Int32,
    tint_rgba~ : UInt32,
    source~ : String
  )
  DestroyView(view_id~ : Int32)
}

///|
pub fn DownlinkOp::opcode(self : DownlinkOp) -> Int32 {
  match self {
    CreateView(..) => 1
    InsertChild(..) => 2
    RemoveChild(..) => 3
    ReorderChildren(..) => 4
    SetLayoutFrame(..) => 5
    SetBoxStyle(..) => 6
    SetShapedText(..) => 7
    SetImage(..) => 8
    DestroyView(..) => 9
  }
}

///|
/// Returns the required intra-frame execution phase (`0..3`) per `D-02`:
/// 0=CreateView, 1=Insert/Remove/Reorder, 2=Set*, 3=DestroyView.
pub fn DownlinkOp::phase(self : DownlinkOp) -> Int32 {
  match self {
    CreateView(..) => 0
    InsertChild(..) | RemoveChild(..) | ReorderChildren(..) => 1
    SetLayoutFrame(..) | SetBoxStyle(..) | SetShapedText(..) | SetImage(..) => 2
    DestroyView(..) => 3
  }
}

///|
/// Complete downlink mutation batch emitted for a single UI frame.
#derive(Eq, @debug.Debug)
pub(all) struct DownlinkFrame {
  host_gen : Int32
  frame_seq : Int32
  base_seq : Int32
  flags : Int32
  ops : Array[DownlinkOp]
}

///|
pub fn DownlinkFrame::is_full_sync(self : DownlinkFrame) -> Bool {
  (self.flags & FLAG_FULL_SYNC) != 0
}

///|
/// The 7 uplink event kinds (`D-02`).
#derive(Eq, @debug.Debug)
pub(all) enum UplinkKind {
  Press
  PointerDown(WirePoint)
  PointerUp(WirePoint)
  PointerCancel(WirePoint)
  ImageLoaded(request_id~ : Int32, size~ : WireSize)
  ImageFailed(request_id~ : Int32)
  EnvironmentChanged(WireEnvironment)
}

///|
pub fn UplinkKind::code(self : UplinkKind) -> Int32 {
  match self {
    Press => 1
    PointerDown(_) => 2
    PointerUp(_) => 3
    PointerCancel(_) => 4
    ImageLoaded(..) => 5
    ImageFailed(..) => 6
    EnvironmentChanged(_) => 7
  }
}

///|
/// Complete uplink host event envelope.
#derive(Eq, @debug.Debug)
pub(all) struct UplinkEvent {
  host_gen : Int32
  event_seq : Int32
  view_id : Int32
  kind : UplinkKind
}
