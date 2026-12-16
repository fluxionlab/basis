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
/// Downlink `SetScrollProps` flag bit 0: apply programmatic scroll offset correction.
pub const SCROLL_FLAG_APPLY_OFFSET_CORRECTION : Int32 = 1

///|
/// Downlink `SetScrollProps` flag bit 1: horizontal scrolling enabled.
pub const SCROLL_FLAG_HORIZONTAL_ENABLED : Int32 = 2

///|
/// Downlink `SetScrollProps` flag bit 2: vertical scrolling enabled.
pub const SCROLL_FLAG_VERTICAL_ENABLED : Int32 = 4

///|
/// Valid bitmask for downlink `SetScrollProps` flags.
pub const SCROLL_FLAGS_VALID_MASK : Int32 = 7

///|
/// Uplink `ScrollChanged` flag bit 0: user drag active.
pub const SCROLL_EVENT_FLAG_DRAGGING : Int32 = 1

///|
/// Uplink `ScrollChanged` flag bit 1: inertial deceleration active.
pub const SCROLL_EVENT_FLAG_DECELERATING : Int32 = 2

///|
/// Valid bitmask for uplink `ScrollChanged` flags.
pub const SCROLL_EVENT_FLAGS_VALID_MASK : Int32 = 3

///|
/// Downlink `SetTextInputProps` flag bit 0: focused.
pub const TEXT_INPUT_FLAG_FOCUSED : Int32 = 1

///|
/// Downlink `SetTextInputProps` flag bit 1: multiline.
pub const TEXT_INPUT_FLAG_MULTILINE : Int32 = 2

///|
/// Downlink `SetTextInputProps` flag bit 2: apply text & selection payload on host.
pub const TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION : Int32 = 4

///|
/// Downlink `SetTextInputProps` flag bit 3: editable.
pub const TEXT_INPUT_FLAG_EDITABLE : Int32 = 8

///|
/// Valid bitmask for downlink `SetTextInputProps` flags.
pub const TEXT_INPUT_FLAGS_VALID_MASK : Int32 = 15

///|
/// Uplink `TextInputSnapshot` flag bit 0: focused.
pub const TEXT_INPUT_EVENT_FLAG_FOCUSED : Int32 = 1

///|
/// Valid bitmask for uplink `TextInputSnapshot` flags.
pub const TEXT_INPUT_EVENT_FLAGS_VALID_MASK : Int32 = 1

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
  ScrollView
  TextField
  MultilineTextField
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
    ScrollView => 8
    TextField => 9
    MultilineTextField => 10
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
    8 => Some(ScrollView)
    9 => Some(TextField)
    10 => Some(MultilineTextField)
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
  TextField
  ScrollArea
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
    TextField => 6
    ScrollArea => 7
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
    6 => Some(TextField)
    7 => Some(ScrollArea)
    _ => Option::None
  }
}

///|
/// Platform autofill hint transmitted on native text inputs (`D-01`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum AutofillKind {
  None
  OneTimeCode
}

///|
pub fn AutofillKind::to_code(self : AutofillKind) -> Int32 {
  match self {
    None => 0
    OneTimeCode => 1
  }
}

///|
pub fn AutofillKind::from_code(code : Int32) -> AutofillKind? {
  match code {
    0 => Some(None)
    1 => Some(OneTimeCode)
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
/// Validated finite non-negative scroll container properties (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireScrollProps {
  priv apply_offset_correction : Bool
  priv horizontal_enabled : Bool
  priv vertical_enabled : Bool
  priv content_width : Double
  priv content_height : Double
  priv offset_x : Double
  priv offset_y : Double
}

///|
pub fn WireScrollProps::try_new(
  apply_offset_correction~ : Bool = false,
  horizontal_enabled~ : Bool = false,
  vertical_enabled~ : Bool = true,
  content_width~ : Double,
  content_height~ : Double,
  offset_x~ : Double = 0.0,
  offset_y~ : Double = 0.0,
) -> WireScrollProps? {
  if is_finite(content_width) &&
    content_width >= 0.0 &&
    is_finite(content_height) &&
    content_height >= 0.0 &&
    is_finite(offset_x) &&
    offset_x >= 0.0 &&
    is_finite(offset_y) &&
    offset_y >= 0.0 {
    Some({
      apply_offset_correction,
      horizontal_enabled,
      vertical_enabled,
      content_width: normalize_zero(content_width),
      content_height: normalize_zero(content_height),
      offset_x: normalize_zero(offset_x),
      offset_y: normalize_zero(offset_y),
    })
  } else {
    None
  }
}

///|
pub fn WireScrollProps::new(
  apply_offset_correction~ : Bool = false,
  horizontal_enabled~ : Bool = false,
  vertical_enabled~ : Bool = true,
  content_width~ : Double = 0.0,
  content_height~ : Double = 0.0,
  offset_x~ : Double = 0.0,
  offset_y~ : Double = 0.0,
) -> WireScrollProps {
  {
    apply_offset_correction,
    horizontal_enabled,
    vertical_enabled,
    content_width: sanitize_non_negative_double(content_width),
    content_height: sanitize_non_negative_double(content_height),
    offset_x: sanitize_non_negative_double(offset_x),
    offset_y: sanitize_non_negative_double(offset_y),
  }
}

///|
pub fn WireScrollProps::apply_offset_correction(self : WireScrollProps) -> Bool {
  self.apply_offset_correction
}

///|
pub fn WireScrollProps::horizontal_enabled(self : WireScrollProps) -> Bool {
  self.horizontal_enabled
}

///|
pub fn WireScrollProps::vertical_enabled(self : WireScrollProps) -> Bool {
  self.vertical_enabled
}

///|
pub fn WireScrollProps::content_width(self : WireScrollProps) -> Double {
  self.content_width
}

///|
pub fn WireScrollProps::content_height(self : WireScrollProps) -> Double {
  self.content_height
}

///|
pub fn WireScrollProps::offset_x(self : WireScrollProps) -> Double {
  self.offset_x
}

///|
pub fn WireScrollProps::offset_y(self : WireScrollProps) -> Double {
  self.offset_y
}

///|
pub fn WireScrollProps::flags(self : WireScrollProps) -> Int32 {
  let mut f = 0
  if self.apply_offset_correction {
    f = f | SCROLL_FLAG_APPLY_OFFSET_CORRECTION
  }
  if self.horizontal_enabled {
    f = f | SCROLL_FLAG_HORIZONTAL_ENABLED
  }
  if self.vertical_enabled {
    f = f | SCROLL_FLAG_VERTICAL_ENABLED
  }
  f
}

///|
fn valid_selection_and_marked(
  text_units : Int32,
  sel_start : Int32,
  sel_end : Int32,
  marked_start : Int32,
  marked_end : Int32,
) -> Bool {
  if text_units < 0 {
    return false
  }
  if sel_start < 0 || sel_end < sel_start || sel_end > text_units {
    return false
  }
  let marked_none = marked_start == -1 && marked_end == -1
  let marked_valid = marked_start >= 0 &&
    marked_end >= marked_start &&
    marked_end <= text_units
  marked_none || marked_valid
}

///|
/// Validated version-fenced native text input properties (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireTextInputProps {
  priv basis_version : Int32
  priv sel_start : Int32
  priv sel_end : Int32
  priv marked_start : Int32
  priv marked_end : Int32
  priv focused : Bool
  priv multiline : Bool
  priv apply_text_selection : Bool
  priv editable : Bool
  priv autofill_kind : AutofillKind
  priv text_rgba : UInt32
  priv font_size : Double
  priv text : String
  priv placeholder : String
}

///|
pub fn WireTextInputProps::try_new(
  basis_version~ : Int32 = 0,
  sel_start~ : Int32 = 0,
  sel_end~ : Int32 = 0,
  marked_start~ : Int32 = -1,
  marked_end~ : Int32 = -1,
  focused~ : Bool = false,
  multiline~ : Bool = false,
  apply_text_selection~ : Bool = true,
  editable~ : Bool = true,
  autofill_kind~ : AutofillKind = AutofillKind::None,
  text_rgba~ : UInt32 = 0x181c24ffU,
  font_size~ : Double = 15.0,
  text~ : String = "",
  placeholder~ : String = "",
) -> WireTextInputProps? {
  let units = text.length()
  if basis_version >= 0 &&
    is_finite(font_size) &&
    font_size > 0.0 &&
    valid_selection_and_marked(
      units, sel_start, sel_end, marked_start, marked_end,
    ) {
    Some({
      basis_version,
      sel_start,
      sel_end,
      marked_start,
      marked_end,
      focused,
      multiline,
      apply_text_selection,
      editable,
      autofill_kind,
      text_rgba,
      font_size,
      text,
      placeholder,
    })
  } else {
    None
  }
}

///|
pub fn WireTextInputProps::new(
  basis_version~ : Int32 = 0,
  sel_start~ : Int32 = 0,
  sel_end~ : Int32 = 0,
  marked_start~ : Int32 = -1,
  marked_end~ : Int32 = -1,
  focused~ : Bool = false,
  multiline~ : Bool = false,
  apply_text_selection~ : Bool = true,
  editable~ : Bool = true,
  autofill_kind~ : AutofillKind = AutofillKind::None,
  text_rgba~ : UInt32 = 0x181c24ffU,
  font_size~ : Double = 15.0,
  text~ : String = "",
  placeholder~ : String = "",
) -> WireTextInputProps {
  let units = text.length()
  let bv = if basis_version < 0 { 0 } else { basis_version }
  let ss = if sel_start < 0 {
    0
  } else if sel_start > units {
    units
  } else {
    sel_start
  }
  let se = if sel_end < ss {
    ss
  } else if sel_end > units {
    units
  } else {
    sel_end
  }
  let (ms, me) = if marked_start >= 0 &&
    marked_end >= marked_start &&
    marked_end <= units {
    (marked_start, marked_end)
  } else {
    (-1, -1)
  }
  {
    basis_version: bv,
    sel_start: ss,
    sel_end: se,
    marked_start: ms,
    marked_end: me,
    focused,
    multiline,
    apply_text_selection,
    editable,
    autofill_kind,
    text_rgba,
    font_size: sanitize_positive_double(font_size, 15.0),
    text,
    placeholder,
  }
}

///|
pub fn WireTextInputProps::basis_version(self : WireTextInputProps) -> Int32 {
  self.basis_version
}

///|
pub fn WireTextInputProps::sel_start(self : WireTextInputProps) -> Int32 {
  self.sel_start
}

///|
pub fn WireTextInputProps::sel_end(self : WireTextInputProps) -> Int32 {
  self.sel_end
}

///|
pub fn WireTextInputProps::marked_start(self : WireTextInputProps) -> Int32 {
  self.marked_start
}

///|
pub fn WireTextInputProps::marked_end(self : WireTextInputProps) -> Int32 {
  self.marked_end
}

///|
pub fn WireTextInputProps::focused(self : WireTextInputProps) -> Bool {
  self.focused
}

///|
pub fn WireTextInputProps::multiline(self : WireTextInputProps) -> Bool {
  self.multiline
}

///|
pub fn WireTextInputProps::apply_text_selection(
  self : WireTextInputProps,
) -> Bool {
  self.apply_text_selection
}

///|
pub fn WireTextInputProps::editable(self : WireTextInputProps) -> Bool {
  self.editable
}

///|
pub fn WireTextInputProps::autofill_kind(
  self : WireTextInputProps,
) -> AutofillKind {
  self.autofill_kind
}

///|
pub fn WireTextInputProps::text_rgba(self : WireTextInputProps) -> UInt32 {
  self.text_rgba
}

///|
pub fn WireTextInputProps::font_size(self : WireTextInputProps) -> Double {
  self.font_size
}

///|
pub fn WireTextInputProps::text(self : WireTextInputProps) -> String {
  self.text
}

///|
pub fn WireTextInputProps::placeholder(self : WireTextInputProps) -> String {
  self.placeholder
}

///|
pub fn WireTextInputProps::flags(self : WireTextInputProps) -> Int32 {
  let mut f = 0
  if self.focused {
    f = f | TEXT_INPUT_FLAG_FOCUSED
  }
  if self.multiline {
    f = f | TEXT_INPUT_FLAG_MULTILINE
  }
  if self.apply_text_selection {
    f = f | TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
  }
  if self.editable {
    f = f | TEXT_INPUT_FLAG_EDITABLE
  }
  f
}

///|
/// Validated uplink scroll event payload (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireScrollEvent {
  priv offset_x : Double
  priv offset_y : Double
  priv viewport_w : Double
  priv viewport_h : Double
  priv dragging : Bool
  priv decelerating : Bool
}

///|
pub fn WireScrollEvent::try_new(
  offset_x~ : Double,
  offset_y~ : Double,
  viewport_w~ : Double,
  viewport_h~ : Double,
  dragging~ : Bool = false,
  decelerating~ : Bool = false,
) -> WireScrollEvent? {
  if is_finite(offset_x) &&
    offset_x >= 0.0 &&
    is_finite(offset_y) &&
    offset_y >= 0.0 &&
    is_finite(viewport_w) &&
    viewport_w >= 0.0 &&
    is_finite(viewport_h) &&
    viewport_h >= 0.0 {
    Some({
      offset_x: normalize_zero(offset_x),
      offset_y: normalize_zero(offset_y),
      viewport_w: normalize_zero(viewport_w),
      viewport_h: normalize_zero(viewport_h),
      dragging,
      decelerating,
    })
  } else {
    None
  }
}

///|
pub fn WireScrollEvent::new(
  offset_x~ : Double = 0.0,
  offset_y~ : Double = 0.0,
  viewport_w~ : Double = 0.0,
  viewport_h~ : Double = 0.0,
  dragging~ : Bool = false,
  decelerating~ : Bool = false,
) -> WireScrollEvent {
  {
    offset_x: sanitize_non_negative_double(offset_x),
    offset_y: sanitize_non_negative_double(offset_y),
    viewport_w: sanitize_non_negative_double(viewport_w),
    viewport_h: sanitize_non_negative_double(viewport_h),
    dragging,
    decelerating,
  }
}

///|
pub fn WireScrollEvent::offset_x(self : WireScrollEvent) -> Double {
  self.offset_x
}

///|
pub fn WireScrollEvent::offset_y(self : WireScrollEvent) -> Double {
  self.offset_y
}

///|
pub fn WireScrollEvent::viewport_w(self : WireScrollEvent) -> Double {
  self.viewport_w
}

///|
pub fn WireScrollEvent::viewport_h(self : WireScrollEvent) -> Double {
  self.viewport_h
}

///|
pub fn WireScrollEvent::dragging(self : WireScrollEvent) -> Bool {
  self.dragging
}

///|
pub fn WireScrollEvent::decelerating(self : WireScrollEvent) -> Bool {
  self.decelerating
}

///|
pub fn WireScrollEvent::flags(self : WireScrollEvent) -> Int32 {
  let mut f = 0
  if self.dragging {
    f = f | SCROLL_EVENT_FLAG_DRAGGING
  }
  if self.decelerating {
    f = f | SCROLL_EVENT_FLAG_DECELERATING
  }
  f
}

///|
/// Validated uplink versioned text input snapshot (`version > 0`).
#derive(Eq, @debug.Debug)
pub struct WireTextInputSnapshot {
  priv version : Int32
  priv sel_start : Int32
  priv sel_end : Int32
  priv marked_start : Int32
  priv marked_end : Int32
  priv focused : Bool
  priv text : String
}

///|
pub fn WireTextInputSnapshot::try_new(
  version~ : Int32,
  sel_start~ : Int32,
  sel_end~ : Int32,
  marked_start~ : Int32 = -1,
  marked_end~ : Int32 = -1,
  focused~ : Bool = true,
  text~ : String,
) -> WireTextInputSnapshot? {
  let units = text.length()
  if version > 0 &&
    valid_selection_and_marked(
      units, sel_start, sel_end, marked_start, marked_end,
    ) {
    Some({
      version,
      sel_start,
      sel_end,
      marked_start,
      marked_end,
      focused,
      text,
    })
  } else {
    None
  }
}

///|
pub fn WireTextInputSnapshot::new(
  version~ : Int32,
  sel_start~ : Int32 = 0,
  sel_end~ : Int32 = 0,
  marked_start~ : Int32 = -1,
  marked_end~ : Int32 = -1,
  focused~ : Bool = true,
  text~ : String = "",
) -> WireTextInputSnapshot {
  let units = text.length()
  let v = if version <= 0 { 1 } else { version }
  let ss = if sel_start < 0 {
    0
  } else if sel_start > units {
    units
  } else {
    sel_start
  }
  let se = if sel_end < ss {
    ss
  } else if sel_end > units {
    units
  } else {
    sel_end
  }
  let (ms, me) = if marked_start >= 0 &&
    marked_end >= marked_start &&
    marked_end <= units {
    (marked_start, marked_end)
  } else {
    (-1, -1)
  }
  {
    version: v,
    sel_start: ss,
    sel_end: se,
    marked_start: ms,
    marked_end: me,
    focused,
    text,
  }
}

///|
pub fn WireTextInputSnapshot::version(self : WireTextInputSnapshot) -> Int32 {
  self.version
}

///|
pub fn WireTextInputSnapshot::sel_start(self : WireTextInputSnapshot) -> Int32 {
  self.sel_start
}

///|
pub fn WireTextInputSnapshot::sel_end(self : WireTextInputSnapshot) -> Int32 {
  self.sel_end
}

///|
pub fn WireTextInputSnapshot::marked_start(
  self : WireTextInputSnapshot,
) -> Int32 {
  self.marked_start
}

///|
pub fn WireTextInputSnapshot::marked_end(self : WireTextInputSnapshot) -> Int32 {
  self.marked_end
}

///|
pub fn WireTextInputSnapshot::focused(self : WireTextInputSnapshot) -> Bool {
  self.focused
}

///|
pub fn WireTextInputSnapshot::text(self : WireTextInputSnapshot) -> String {
  self.text
}

///|
pub fn WireTextInputSnapshot::flags(self : WireTextInputSnapshot) -> Int32 {
  if self.focused {
    TEXT_INPUT_EVENT_FLAG_FOCUSED
  } else {
    0
  }
}

///|
/// The 11 downlink view-tree mutation opcodes (`D-01` / Q-01 `D-02`).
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
  SetScrollProps(view_id~ : Int32, props~ : WireScrollProps)
  SetTextInputProps(view_id~ : Int32, props~ : WireTextInputProps)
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
    SetScrollProps(..) => 10
    SetTextInputProps(..) => 11
  }
}

///|
/// Returns the required intra-frame execution phase (`0..3`):
/// 0=CreateView, 1=Insert/Remove/Reorder, 2=Set*, 3=DestroyView.
pub fn DownlinkOp::phase(self : DownlinkOp) -> Int32 {
  match self {
    CreateView(..) => 0
    InsertChild(..) | RemoveChild(..) | ReorderChildren(..) => 1
    SetLayoutFrame(..)
    | SetBoxStyle(..)
    | SetShapedText(..)
    | SetImage(..)
    | SetScrollProps(..)
    | SetTextInputProps(..) => 2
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
/// The 10 uplink event kinds (`D-01` / Q-01 `D-02`).
#derive(Eq, @debug.Debug)
pub(all) enum UplinkKind {
  Press
  PointerDown(WirePoint)
  PointerUp(WirePoint)
  PointerCancel(WirePoint)
  ImageLoaded(request_id~ : Int32, size~ : WireSize)
  ImageFailed(request_id~ : Int32)
  EnvironmentChanged(WireEnvironment)
  ScrollChanged(WireScrollEvent)
  TextInputSnapshot(WireTextInputSnapshot)
  TextInputFocus(focused~ : Bool)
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
    ScrollChanged(_) => 8
    TextInputSnapshot(_) => 9
    TextInputFocus(..) => 10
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
