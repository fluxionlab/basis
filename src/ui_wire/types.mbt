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
/// Downlink `SetBoxStyle` flag bit 0: view accepts native pointer events (`on_pointer` / `on_press_state`).
pub const BOX_STYLE_FLAG_POINTER_EVENTS : Int32 = 1

///|
/// Downlink `SetBoxStyle` flag bit 1: container clips child views to its bounds / corner radius.
pub const BOX_STYLE_FLAG_CLIPS_TO_BOUNDS : Int32 = 2

///|
/// Downlink `SetBoxStyle` flag bit 2: container blocks hit-testing passthrough without emitting uplink pointer events.
pub const BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS : Int32 = 4

///|
/// Downlink `SetBoxStyle` flag bit 3: interactive view is disabled (blocks press/pointer and exposes disabled accessibility trait).
pub const BOX_STYLE_FLAG_DISABLED : Int32 = 8

///|
/// Downlink `SetBoxStyle` flag bit 4: view is keep-alive hidden (excluded from layout, hidden on host and accessibility tree).
pub const BOX_STYLE_FLAG_HIDDEN : Int32 = 16

///|
/// Downlink `SetBoxStyle` flag bit 5: optional 8-byte-aligned extension payload follows `a11y_label`.
pub const BOX_STYLE_FLAG_HAS_EXT : Int32 = 32

///|
/// Valid bitmask for downlink `SetBoxStyle` flags.
pub const BOX_STYLE_FLAGS_VALID_MASK : Int32 = 63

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
/// Downlink `SetTextInputProps` flag bit 4: secure password entry.
pub const TEXT_INPUT_FLAG_SECURE : Int32 = 16

///|
/// Downlink `SetTextInputProps` flag bit 5: autocorrect enabled (default `false`).
pub const TEXT_INPUT_FLAG_AUTOCORRECT : Int32 = 32

///|
/// Valid bitmask for downlink `SetTextInputProps` flags.
pub const TEXT_INPUT_FLAGS_VALID_MASK : Int32 = 63

///|
/// Maximum valid registered memory image handle (`INT32_MAX`).
pub const MAX_IMAGE_ID : Int32 = 2147483647

///|
/// Maximum supported image dimension in pixels for `RegisterImage`.
pub const MAX_IMAGE_DIM : Int32 = 16384

///|
/// Downlink `RegisterImage` pixel format code: straight RGBA8 (`width * height * 4` bytes).
pub const IMAGE_FORMAT_RGBA8 : Int32 = 1

///|
/// Downlink `RegisterImage` pixel format code: encoded PNG bytes.
pub const IMAGE_FORMAT_PNG : Int32 = 2

///|
/// Uplink `TextInputSnapshot` flag bit 0: focused.
pub const TEXT_INPUT_EVENT_FLAG_FOCUSED : Int32 = 1

///|
/// Valid bitmask for uplink `TextInputSnapshot` flags.
pub const TEXT_INPUT_EVENT_FLAGS_VALID_MASK : Int32 = 1

///|
/// Downlink `SetNavOverlayProps` flag bit 0: isolate lower pages from accessibility/interaction.
pub const NAV_FLAG_MODAL_A11Y_ISOLATE : Int32 = 1

///|
/// Downlink `SetNavOverlayProps` flag bit 1: restore accessibility/input focus to revealed page.
pub const NAV_FLAG_RESTORE_FOCUS : Int32 = 2

///|
/// Downlink `SetNavOverlayProps` flag bit 2: bottom sheet is open/presented.
pub const NAV_FLAG_SHEET_OPEN : Int32 = 4

///|
/// Valid bitmask for downlink `SetNavOverlayProps` flags.
pub const NAV_FLAGS_VALID_MASK : Int32 = 7

///|
/// Downlink `SetCanvasFrame` flag bit 0: clear and fully redraw persistent canvas backing store.
pub const CANVAS_FLAG_FULL_REDRAW : Int32 = 1

///|
/// Valid bitmask for downlink `SetCanvasFrame` flags.
pub const CANVAS_FLAGS_VALID_MASK : Int32 = 1

///|
/// Downlink `SetCanvasA11yNodes` action bit 0: Activate.
pub const CANVAS_A11Y_ACTION_ACTIVATE : Int32 = 1

///|
/// Downlink `SetCanvasA11yNodes` action bit 1: Increment.
pub const CANVAS_A11Y_ACTION_INCREMENT : Int32 = 2

///|
/// Downlink `SetCanvasA11yNodes` action bit 2: Decrement.
pub const CANVAS_A11Y_ACTION_DECREMENT : Int32 = 4

///|
/// Downlink `SetCanvasA11yNodes` action bit 3: Delete.
pub const CANVAS_A11Y_ACTION_DELETE : Int32 = 8

///|
/// Valid bitmask for `SetCanvasA11yNodes` actions_mask.
pub const CANVAS_A11Y_ACTIONS_VALID_MASK : Int32 = 15

///|
/// Synchronous canvas pointer event kind codes (`basis_ui_canvas_pointer`).
pub const CANVAS_POINTER_DOWN : Int32 = 1

///|
/// Synchronous canvas pointer move event kind code.
pub const CANVAS_POINTER_MOVE : Int32 = 2

///|
/// Synchronous canvas pointer up event kind code.
pub const CANVAS_POINTER_UP : Int32 = 3

///|
/// Synchronous canvas pointer cancel event kind code.
pub const CANVAS_POINTER_CANCEL : Int32 = 4

///|
/// Synchronous canvas pointer arbitration bit 0: canvas consumed the event.
pub const CANVAS_ARBITRATION_CONSUMED : Int32 = 1

///|
/// Synchronous canvas pointer arbitration bit 1: canvas holds pointer capture.
pub const CANVAS_ARBITRATION_CAPTURED : Int32 = 2

///|
/// Synchronous canvas pointer arbitration bit 2: prevent ancestor scroll interception.
pub const CANVAS_ARBITRATION_PREVENT_PARENT : Int32 = 4

///|
/// Maximum valid dynamic font scale factor (`(0.0, 8.0]`).
pub const MAX_FONT_SCALE : Double = 8.0

///|
/// Embedded `@locus` wire v1 magic (`"LCDS"` LE).
pub const LOCUS_WIRE_MAGIC : UInt32 = 0x5344434CU

///|
/// Embedded `@locus` wire v1 version.
pub const LOCUS_WIRE_VERSION : Int32 = 1

///|
/// Embedded `@locus` wire v1 pixel-snapped flag bit.
pub const LOCUS_WIRE_FLAG_PIXEL_SNAPPED : Int32 = 1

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
  NavigationStack
  BottomSheet
  CanvasView
  ModalDialog
  Pressable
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
    NavigationStack => 11
    BottomSheet => 12
    CanvasView => 13
    ModalDialog => 14
    Pressable => 15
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
    11 => Some(NavigationStack)
    12 => Some(BottomSheet)
    13 => Some(CanvasView)
    14 => Some(ModalDialog)
    15 => Some(Pressable)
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
  Canvas
  Adjustable
  Sheet
  Dialog
  Alert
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
    Canvas => 8
    Adjustable => 9
    Sheet => 10
    Dialog => 11
    Alert => 12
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
    8 => Some(Canvas)
    9 => Some(Adjustable)
    10 => Some(Sheet)
    11 => Some(Dialog)
    12 => Some(Alert)
    _ => Option::None
  }
}

///|
/// Tactile feedback kinds transmitted via `TriggerHaptic` (`1..7`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum HapticKind {
  Light
  Medium
  Heavy
  Selection
  Success
  Warning
  Error
}

///|
pub fn HapticKind::to_code(self : HapticKind) -> Int32 {
  match self {
    Light => 1
    Medium => 2
    Heavy => 3
    Selection => 4
    Success => 5
    Warning => 6
    Error => 7
  }
}

///|
pub fn HapticKind::from_code(code : Int32) -> HapticKind? {
  match code {
    1 => Some(Light)
    2 => Some(Medium)
    3 => Some(Heavy)
    4 => Some(Selection)
    5 => Some(Success)
    6 => Some(Warning)
    7 => Some(Error)
    _ => None
  }
}

///|
/// Interactive navigation / bottom-sheet gesture transaction phase (`1..4`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum NavTransactionPhase {
  Start
  Progress
  Cancel
  Commit
}

///|
pub fn NavTransactionPhase::to_code(self : NavTransactionPhase) -> Int32 {
  match self {
    Start => 1
    Progress => 2
    Cancel => 3
    Commit => 4
  }
}

///|
pub fn NavTransactionPhase::from_code(code : Int32) -> NavTransactionPhase? {
  match code {
    1 => Some(Start)
    2 => Some(Progress)
    3 => Some(Cancel)
    4 => Some(Commit)
    _ => None
  }
}

///|
/// Virtual accessibility action kind dispatched from VoiceOver / TalkBack on a canvas item (`1..4`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum CanvasA11yActionKind {
  Activate
  Increment
  Decrement
  Delete
}

///|
pub fn CanvasA11yActionKind::to_code(self : CanvasA11yActionKind) -> Int32 {
  match self {
    Activate => 1
    Increment => 2
    Decrement => 3
    Delete => 4
  }
}

///|
pub fn CanvasA11yActionKind::from_code(code : Int32) -> CanvasA11yActionKind? {
  match code {
    1 => Some(Activate)
    2 => Some(Increment)
    3 => Some(Decrement)
    4 => Some(Delete)
    _ => None
  }
}

///|
/// Platform autofill hint transmitted on native text inputs (`D-01`, `D-06`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum AutofillKind {
  None
  OneTimeCode
  Username
  Password
  Email
}

///|
pub fn AutofillKind::to_code(self : AutofillKind) -> Int32 {
  match self {
    None => 0
    OneTimeCode => 1
    Username => 2
    Password => 3
    Email => 4
  }
}

///|
pub fn AutofillKind::from_code(code : Int32) -> AutofillKind? {
  match code {
    0 => Some(None)
    1 => Some(OneTimeCode)
    2 => Some(Username)
    3 => Some(Password)
    4 => Some(Email)
    _ => Option::None
  }
}

///|
/// Soft keyboard layout hint transmitted on native text inputs (`D-06`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum KeyboardType {
  Default
  Email
  Number
  Decimal
  Phone
  Url
}

///|
pub fn KeyboardType::to_code(self : KeyboardType) -> Int32 {
  match self {
    Default => 0
    Email => 1
    Number => 2
    Decimal => 3
    Phone => 4
    Url => 5
  }
}

///|
pub fn KeyboardType::from_code(code : Int32) -> KeyboardType? {
  match code {
    0 => Some(Default)
    1 => Some(Email)
    2 => Some(Number)
    3 => Some(Decimal)
    4 => Some(Phone)
    5 => Some(Url)
    _ => None
  }
}

///|
/// Return/IME action key hint transmitted on native text inputs (`D-06`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum ReturnKeyType {
  Default
  Done
  Go
  Next
  Search
  Send
}

///|
pub fn ReturnKeyType::to_code(self : ReturnKeyType) -> Int32 {
  match self {
    Default => 0
    Done => 1
    Go => 2
    Next => 3
    Search => 4
    Send => 5
  }
}

///|
pub fn ReturnKeyType::from_code(code : Int32) -> ReturnKeyType? {
  match code {
    0 => Some(Default)
    1 => Some(Done)
    2 => Some(Go)
    3 => Some(Next)
    4 => Some(Search)
    5 => Some(Send)
    _ => None
  }
}

///|
/// Payload format for `DownlinkOp::RegisterImage` (`1=RGBA8`, `2=PNG`).
#derive(Eq, Hash, @debug.Debug)
pub(all) enum WireImageFormat {
  Rgba8
  Png
}

///|
pub fn WireImageFormat::to_code(self : WireImageFormat) -> Int32 {
  match self {
    Rgba8 => IMAGE_FORMAT_RGBA8
    Png => IMAGE_FORMAT_PNG
  }
}

///|
pub fn WireImageFormat::from_code(code : Int32) -> WireImageFormat? {
  match code {
    1 => Some(Rgba8)
    2 => Some(Png)
    _ => None
  }
}

///|
/// Encodes `(text_align, ellipsis)` into `@layout.TextStyle::font_family` while
/// leaving the default `(Start=0, ellipsis=false)` completely unchanged so
/// `@layout.MeasureCache` keys stay exact without mutating read-only `.deps/layout`.
pub fn encode_text_layout_meta(
  base_family : String,
  text_align : Int32,
  ellipsis : Bool,
) -> String {
  let (clean_base, _, _) = decode_text_layout_meta(base_family)
  let align = if text_align >= 0 && text_align <= 2 { text_align } else { 0 }
  if align == 0 && !ellipsis {
    clean_base
  } else {
    let ell_str = if ellipsis { "1" } else { "0" }
    "\u{1e}BTP:" + align.to_string() + ":" + ell_str + "\u{1f}" + clean_base
  }
}

///|
/// Decodes `(base_family, text_align_code, ellipsis)` previously encoded by
/// `encode_text_layout_meta`. Unprefixed strings return `(encoded, 0, false)`.
pub fn decode_text_layout_meta(encoded : String) -> (String, Int32, Bool) {
  let len = encoded.length()
  if len >= 9 &&
    encoded.unsafe_get(0) == 0x1e &&
    encoded.unsafe_get(1) == 0x42 &&
    encoded.unsafe_get(2) == 0x54 &&
    encoded.unsafe_get(3) == 0x50 &&
    encoded.unsafe_get(4) == 0x3a &&
    encoded.unsafe_get(6) == 0x3a &&
    encoded.unsafe_get(8) == 0x1f {
    let align_ch = encoded.unsafe_get(5)
    let ell_ch = encoded.unsafe_get(7)
    if align_ch >= 0x30 &&
      align_ch <= 0x32 &&
      (ell_ch == 0x30 || ell_ch == 0x31) {
      let align = align_ch.to_int() - 0x30
      let ellipsis = ell_ch == 0x31
      let rest = if len == 9 {
        ""
      } else {
        encoded.unsafe_substring(start=9, end=len)
      }
      return (rest, align, ellipsis)
    }
  }
  (encoded, 0, false)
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
  { x: 0.0, y: 0.0, width: 0.0, height: 0.0, }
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
    Some({ x: normalize_zero(x), y: normalize_zero(y), })
  } else {
    None
  }
}

///|
pub fn WirePoint::new(x : Double, y : Double) -> WirePoint {
  { x: sanitize_finite_double(x), y: sanitize_finite_double(y), }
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
    Some({ width: normalize_zero(width), height: normalize_zero(height), })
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
  priv pointer_events : Bool
  priv clips_to_bounds : Bool
  priv blocks_pointer_events : Bool
  priv disabled : Bool
  priv hidden : Bool
  priv hit_slop_top : Double
  priv hit_slop_left : Double
  priv hit_slop_bottom : Double
  priv hit_slop_right : Double
  priv pressed_opacity : Double
  priv test_id : String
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
  pointer_events~ : Bool = false,
  clips_to_bounds~ : Bool = false,
  blocks_pointer_events~ : Bool = false,
  disabled~ : Bool = false,
  hidden~ : Bool = false,
  hit_slop_top~ : Double = 0.0,
  hit_slop_left~ : Double = 0.0,
  hit_slop_bottom~ : Double = 0.0,
  hit_slop_right~ : Double = 0.0,
  pressed_opacity~ : Double = 1.0,
  test_id~ : String = "",
) -> WireBoxStyle? {
  if is_finite(border_width) &&
    border_width >= 0.0 &&
    is_finite(corner_radius) &&
    corner_radius >= 0.0 &&
    is_finite(opacity) &&
    opacity >= 0.0 &&
    opacity <= 1.0 &&
    is_finite(hit_slop_top) &&
    hit_slop_top >= 0.0 &&
    is_finite(hit_slop_left) &&
    hit_slop_left >= 0.0 &&
    is_finite(hit_slop_bottom) &&
    hit_slop_bottom >= 0.0 &&
    is_finite(hit_slop_right) &&
    hit_slop_right >= 0.0 &&
    is_finite(pressed_opacity) &&
    pressed_opacity >= 0.0 &&
    pressed_opacity <= 1.0 {
    Some({
      bg_rgba,
      border_rgba,
      border_width: normalize_zero(border_width),
      corner_radius: normalize_zero(corner_radius),
      opacity: normalize_zero(opacity),
      a11y_role,
      a11y_label,
      pointer_events,
      clips_to_bounds,
      blocks_pointer_events,
      disabled,
      hidden,
      hit_slop_top: normalize_zero(hit_slop_top),
      hit_slop_left: normalize_zero(hit_slop_left),
      hit_slop_bottom: normalize_zero(hit_slop_bottom),
      hit_slop_right: normalize_zero(hit_slop_right),
      pressed_opacity: normalize_zero(pressed_opacity),
      test_id,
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
  pointer_events~ : Bool = false,
  clips_to_bounds~ : Bool = false,
  blocks_pointer_events~ : Bool = false,
  disabled~ : Bool = false,
  hidden~ : Bool = false,
  hit_slop_top~ : Double = 0.0,
  hit_slop_left~ : Double = 0.0,
  hit_slop_bottom~ : Double = 0.0,
  hit_slop_right~ : Double = 0.0,
  pressed_opacity~ : Double = 1.0,
  test_id~ : String = "",
) -> WireBoxStyle {
  {
    bg_rgba,
    border_rgba,
    border_width: sanitize_non_negative_double(border_width),
    corner_radius: sanitize_non_negative_double(corner_radius),
    opacity: sanitize_unit_interval(opacity),
    a11y_role,
    a11y_label,
    pointer_events,
    clips_to_bounds,
    blocks_pointer_events,
    disabled,
    hidden,
    hit_slop_top: sanitize_non_negative_double(hit_slop_top),
    hit_slop_left: sanitize_non_negative_double(hit_slop_left),
    hit_slop_bottom: sanitize_non_negative_double(hit_slop_bottom),
    hit_slop_right: sanitize_non_negative_double(hit_slop_right),
    pressed_opacity: sanitize_unit_interval(pressed_opacity),
    test_id,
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
pub fn WireBoxStyle::pointer_events(self : WireBoxStyle) -> Bool {
  self.pointer_events
}

///|
pub fn WireBoxStyle::clips_to_bounds(self : WireBoxStyle) -> Bool {
  self.clips_to_bounds
}

///|
pub fn WireBoxStyle::blocks_pointer_events(self : WireBoxStyle) -> Bool {
  self.blocks_pointer_events
}

///|
pub fn WireBoxStyle::disabled(self : WireBoxStyle) -> Bool {
  self.disabled
}

///|
pub fn WireBoxStyle::hidden(self : WireBoxStyle) -> Bool {
  self.hidden
}

///|
pub fn WireBoxStyle::hit_slop_top(self : WireBoxStyle) -> Double {
  self.hit_slop_top
}

///|
pub fn WireBoxStyle::hit_slop_left(self : WireBoxStyle) -> Double {
  self.hit_slop_left
}

///|
pub fn WireBoxStyle::hit_slop_bottom(self : WireBoxStyle) -> Double {
  self.hit_slop_bottom
}

///|
pub fn WireBoxStyle::hit_slop_right(self : WireBoxStyle) -> Double {
  self.hit_slop_right
}

///|
pub fn WireBoxStyle::pressed_opacity(self : WireBoxStyle) -> Double {
  self.pressed_opacity
}

///|
pub fn WireBoxStyle::test_id(self : WireBoxStyle) -> String {
  self.test_id
}

///|
pub fn WireBoxStyle::has_ext(self : WireBoxStyle) -> Bool {
  self.hit_slop_top > 0.0 ||
  self.hit_slop_left > 0.0 ||
  self.hit_slop_bottom > 0.0 ||
  self.hit_slop_right > 0.0 ||
  self.pressed_opacity != 1.0 ||
  self.test_id.length() > 0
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
    Some({ shaped_text_id, text_rgba, font_size, text, })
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
/// Validated viewport, scale, safe-area, dark-mode, keyboard-inset, and font-scale
/// environment payload (guaranteed NaN-free).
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
  priv keyboard_inset : Double
  priv font_scale : Double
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
  keyboard_inset~ : Double = 0.0,
  font_scale~ : Double = 1.0,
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
    safe_right >= 0.0 &&
    is_finite(keyboard_inset) &&
    keyboard_inset >= 0.0 &&
    is_finite(font_scale) &&
    font_scale > 0.0 &&
    font_scale <= MAX_FONT_SCALE {
    Some({
      dark_mode,
      width,
      height,
      scale,
      safe_top: normalize_zero(safe_top),
      safe_left: normalize_zero(safe_left),
      safe_bottom: normalize_zero(safe_bottom),
      safe_right: normalize_zero(safe_right),
      keyboard_inset: normalize_zero(keyboard_inset),
      font_scale,
    })
  } else {
    None
  }
}

///|
fn sanitize_font_scale(value : Double) -> Double {
  if !is_finite(value) || value <= 0.0 {
    1.0
  } else if value > MAX_FONT_SCALE {
    MAX_FONT_SCALE
  } else {
    value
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
  keyboard_inset~ : Double = 0.0,
  font_scale~ : Double = 1.0,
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
    keyboard_inset: sanitize_non_negative_double(keyboard_inset),
    font_scale: sanitize_font_scale(font_scale),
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
pub fn WireEnvironment::keyboard_inset(self : WireEnvironment) -> Double {
  self.keyboard_inset
}

///|
pub fn WireEnvironment::font_scale(self : WireEnvironment) -> Double {
  self.font_scale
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
  priv secure : Bool
  priv autocorrect : Bool
  priv autofill_kind : AutofillKind
  priv keyboard_type : KeyboardType
  priv return_key_type : ReturnKeyType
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
  secure~ : Bool = false,
  autocorrect~ : Bool = false,
  autofill_kind~ : AutofillKind = AutofillKind::None,
  keyboard_type~ : KeyboardType = KeyboardType::Default,
  return_key_type~ : ReturnKeyType = ReturnKeyType::Default,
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
      secure,
      autocorrect,
      autofill_kind,
      keyboard_type,
      return_key_type,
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
  secure~ : Bool = false,
  autocorrect~ : Bool = false,
  autofill_kind~ : AutofillKind = AutofillKind::None,
  keyboard_type~ : KeyboardType = KeyboardType::Default,
  return_key_type~ : ReturnKeyType = ReturnKeyType::Default,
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
    secure,
    autocorrect,
    autofill_kind,
    keyboard_type,
    return_key_type,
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
pub fn WireTextInputProps::secure(self : WireTextInputProps) -> Bool {
  self.secure
}

///|
pub fn WireTextInputProps::autocorrect(self : WireTextInputProps) -> Bool {
  self.autocorrect
}

///|
pub fn WireTextInputProps::autofill_kind(
  self : WireTextInputProps,
) -> AutofillKind {
  self.autofill_kind
}

///|
pub fn WireTextInputProps::keyboard_type(
  self : WireTextInputProps,
) -> KeyboardType {
  self.keyboard_type
}

///|
pub fn WireTextInputProps::return_key_type(
  self : WireTextInputProps,
) -> ReturnKeyType {
  self.return_key_type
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
  if self.secure {
    f = f | TEXT_INPUT_FLAG_SECURE
  }
  if self.autocorrect {
    f = f | TEXT_INPUT_FLAG_AUTOCORRECT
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
/// Validated navigation-stack / bottom-sheet overlay presentation & transaction properties (NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireNavOverlayProps {
  priv active_page_view_id : Int32
  priv transaction_id : Int32
  priv modal_a11y_isolate : Bool
  priv restore_focus : Bool
  priv sheet_open : Bool
  priv progress : Double
}

///|
pub fn WireNavOverlayProps::try_new(
  active_page_view_id~ : Int32 = 0,
  transaction_id~ : Int32 = 0,
  modal_a11y_isolate~ : Bool = false,
  restore_focus~ : Bool = false,
  sheet_open~ : Bool = false,
  progress~ : Double = 0.0,
) -> WireNavOverlayProps? {
  if active_page_view_id >= 0 &&
    transaction_id >= 0 &&
    is_finite(progress) &&
    progress >= 0.0 &&
    progress <= 1.0 {
    Some({
      active_page_view_id,
      transaction_id,
      modal_a11y_isolate,
      restore_focus,
      sheet_open,
      progress: normalize_zero(progress),
    })
  } else {
    None
  }
}

///|
pub fn WireNavOverlayProps::new(
  active_page_view_id~ : Int32 = 0,
  transaction_id~ : Int32 = 0,
  modal_a11y_isolate~ : Bool = false,
  restore_focus~ : Bool = false,
  sheet_open~ : Bool = false,
  progress~ : Double = 0.0,
) -> WireNavOverlayProps {
  let clamped_progress = if !is_finite(progress) || progress <= 0.0 {
    0.0
  } else if progress >= 1.0 {
    1.0
  } else {
    progress
  }
  {
    active_page_view_id: if active_page_view_id < 0 {
      0
    } else {
      active_page_view_id
    },
    transaction_id: if transaction_id < 0 {
      0
    } else {
      transaction_id
    },
    modal_a11y_isolate,
    restore_focus,
    sheet_open,
    progress: clamped_progress,
  }
}

///|
pub fn WireNavOverlayProps::active_page_view_id(
  self : WireNavOverlayProps,
) -> Int32 {
  self.active_page_view_id
}

///|
pub fn WireNavOverlayProps::transaction_id(self : WireNavOverlayProps) -> Int32 {
  self.transaction_id
}

///|
pub fn WireNavOverlayProps::modal_a11y_isolate(
  self : WireNavOverlayProps,
) -> Bool {
  self.modal_a11y_isolate
}

///|
pub fn WireNavOverlayProps::restore_focus(self : WireNavOverlayProps) -> Bool {
  self.restore_focus
}

///|
pub fn WireNavOverlayProps::sheet_open(self : WireNavOverlayProps) -> Bool {
  self.sheet_open
}

///|
pub fn WireNavOverlayProps::progress(self : WireNavOverlayProps) -> Double {
  self.progress
}

///|
pub fn WireNavOverlayProps::flags(self : WireNavOverlayProps) -> Int32 {
  let mut f = 0
  if self.modal_a11y_isolate {
    f = f | NAV_FLAG_MODAL_A11Y_ISOLATE
  }
  if self.restore_focus {
    f = f | NAV_FLAG_RESTORE_FOCUS
  }
  if self.sheet_open {
    f = f | NAV_FLAG_SHEET_OPEN
  }
  f
}

///|
fn is_strictly_ascending_text_ids(ids : Array[Int32]) -> Bool {
  let mut prev = 0
  for id in ids {
    if id <= prev || id > MAX_SHAPED_TEXT_ID {
      return false
    }
    prev = id
  }
  true
}

///|
fn normalize_active_text_ids(ids : Array[Int32]) -> Array[Int32] {
  let filtered : Array[Int32] = []
  for id in ids {
    if id >= 1 && id <= MAX_SHAPED_TEXT_ID {
      filtered.push(id)
    }
  }
  filtered.sort()
  let unique : Array[Int32] = []
  let mut prev = 0
  for id in filtered {
    if id != prev {
      unique.push(id)
      prev = id
    }
  }
  unique
}

///|
/// Validated canvas frame payload carrying strictly ascending `active_text_ids`
/// and an optional 8-byte aligned `@locus` wire v1 frame (`wire_len == 0` syncs
/// `active_text_ids` without repainting).
#derive(Eq, @debug.Debug)
pub struct WireCanvasFrame {
  priv full_redraw : Bool
  priv logical_width : Double
  priv logical_height : Double
  priv scale : Double
  priv active_text_ids : Array[Int32]
  priv wire_bytes : Bytes
}

///|
pub fn WireCanvasFrame::try_new(
  full_redraw~ : Bool = false,
  logical_width~ : Double,
  logical_height~ : Double,
  scale~ : Double,
  active_text_ids~ : Array[Int32] = [],
  wire_bytes~ : Bytes = Bytes::make(0, b'\x00'),
) -> WireCanvasFrame? {
  let wire_len = wire_bytes.length()
  let wire_ok = wire_len == 0 || (wire_len >= 24 && (wire_len & 7) == 0)
  if is_finite(logical_width) &&
    logical_width > 0.0 &&
    is_finite(logical_height) &&
    logical_height > 0.0 &&
    is_finite(scale) &&
    scale > 0.0 &&
    is_strictly_ascending_text_ids(active_text_ids) &&
    wire_ok {
    Some({
      full_redraw,
      logical_width,
      logical_height,
      scale,
      active_text_ids: active_text_ids.copy(),
      wire_bytes,
    })
  } else {
    None
  }
}

///|
pub fn WireCanvasFrame::new(
  full_redraw~ : Bool = false,
  logical_width~ : Double = 1.0,
  logical_height~ : Double = 1.0,
  scale~ : Double = 1.0,
  active_text_ids~ : Array[Int32] = [],
  wire_bytes~ : Bytes = Bytes::make(0, b'\x00'),
) -> WireCanvasFrame {
  {
    full_redraw,
    logical_width: sanitize_positive_double(logical_width, 1.0),
    logical_height: sanitize_positive_double(logical_height, 1.0),
    scale: sanitize_positive_double(scale, 1.0),
    active_text_ids: normalize_active_text_ids(active_text_ids),
    wire_bytes,
  }
}

///|
pub fn WireCanvasFrame::full_redraw(self : WireCanvasFrame) -> Bool {
  self.full_redraw
}

///|
pub fn WireCanvasFrame::logical_width(self : WireCanvasFrame) -> Double {
  self.logical_width
}

///|
pub fn WireCanvasFrame::logical_height(self : WireCanvasFrame) -> Double {
  self.logical_height
}

///|
pub fn WireCanvasFrame::scale(self : WireCanvasFrame) -> Double {
  self.scale
}

///|
pub fn WireCanvasFrame::active_text_ids(self : WireCanvasFrame) -> Array[Int32] {
  self.active_text_ids.copy()
}

///|
pub fn WireCanvasFrame::wire_bytes(self : WireCanvasFrame) -> Bytes {
  self.wire_bytes
}

///|
pub fn WireCanvasFrame::flags(self : WireCanvasFrame) -> Int32 {
  if self.full_redraw {
    CANVAS_FLAG_FULL_REDRAW
  } else {
    0
  }
}

///|
/// Validated virtual accessibility node inside a `CanvasView` (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireCanvasA11yNode {
  priv item_id : Int32
  priv role : A11yRole
  priv actions_mask : Int32
  priv rect : WireRect
  priv label : String
  priv value : String
}

///|
pub fn WireCanvasA11yNode::try_new(
  item_id~ : Int32,
  role~ : A11yRole = A11yRole::Adjustable,
  actions_mask~ : Int32 = 0,
  rect~ : WireRect,
  label~ : String = "",
  value~ : String = "",
) -> WireCanvasA11yNode? {
  if item_id > 0 && (actions_mask & CANVAS_A11Y_ACTIONS_VALID_MASK.lnot()) == 0 {
    Some({ item_id, role, actions_mask, rect, label, value, })
  } else {
    None
  }
}

///|
pub fn WireCanvasA11yNode::new(
  item_id~ : Int32,
  role~ : A11yRole = A11yRole::Adjustable,
  actions_mask~ : Int32 = 0,
  rect~ : WireRect = WireRect::zero(),
  label~ : String = "",
  value~ : String = "",
) -> WireCanvasA11yNode {
  {
    item_id: if item_id <= 0 {
      1
    } else {
      item_id
    },
    role,
    actions_mask: actions_mask & CANVAS_A11Y_ACTIONS_VALID_MASK,
    rect,
    label,
    value,
  }
}

///|
pub fn WireCanvasA11yNode::item_id(self : WireCanvasA11yNode) -> Int32 {
  self.item_id
}

///|
pub fn WireCanvasA11yNode::role(self : WireCanvasA11yNode) -> A11yRole {
  self.role
}

///|
pub fn WireCanvasA11yNode::actions_mask(self : WireCanvasA11yNode) -> Int32 {
  self.actions_mask
}

///|
pub fn WireCanvasA11yNode::rect(self : WireCanvasA11yNode) -> WireRect {
  self.rect
}

///|
pub fn WireCanvasA11yNode::label(self : WireCanvasA11yNode) -> String {
  self.label
}

///|
pub fn WireCanvasA11yNode::value(self : WireCanvasA11yNode) -> String {
  self.value
}

///|
/// Validated uplink interactive navigation / bottom-sheet transaction event (guaranteed NaN-free).
#derive(Eq, @debug.Debug)
pub struct WireNavTransaction {
  priv phase : NavTransactionPhase
  priv transaction_id : Int32
  priv progress : Double
}

///|
pub fn WireNavTransaction::try_new(
  phase~ : NavTransactionPhase,
  transaction_id~ : Int32,
  progress~ : Double = 0.0,
) -> WireNavTransaction? {
  if transaction_id > 0 &&
    is_finite(progress) &&
    progress >= 0.0 &&
    progress <= 1.0 {
    Some({ phase, transaction_id, progress: normalize_zero(progress), })
  } else {
    None
  }
}

///|
pub fn WireNavTransaction::new(
  phase~ : NavTransactionPhase,
  transaction_id~ : Int32,
  progress~ : Double = 0.0,
) -> WireNavTransaction {
  let p = if !is_finite(progress) || progress <= 0.0 {
    0.0
  } else if progress >= 1.0 {
    1.0
  } else {
    progress
  }
  {
    phase,
    transaction_id: if transaction_id <= 0 {
      1
    } else {
      transaction_id
    },
    progress: p,
  }
}

///|
pub fn WireNavTransaction::phase(
  self : WireNavTransaction,
) -> NavTransactionPhase {
  self.phase
}

///|
pub fn WireNavTransaction::transaction_id(self : WireNavTransaction) -> Int32 {
  self.transaction_id
}

///|
pub fn WireNavTransaction::progress(self : WireNavTransaction) -> Double {
  self.progress
}

///|
/// The 17 downlink view-tree mutation opcodes (`D-01` / Q-01 `D-02` / Q-02 `D-01`).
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
    source~ : String,
  )
  DestroyView(view_id~ : Int32)
  SetScrollProps(view_id~ : Int32, props~ : WireScrollProps)
  SetTextInputProps(view_id~ : Int32, props~ : WireTextInputProps)
  SetNavOverlayProps(view_id~ : Int32, props~ : WireNavOverlayProps)
  SetCanvasFrame(view_id~ : Int32, frame~ : WireCanvasFrame)
  SetCanvasA11yNodes(view_id~ : Int32, nodes~ : Array[WireCanvasA11yNode])
  TriggerHaptic(view_id~ : Int32, kind~ : HapticKind, haptic_seq~ : Int32)
  RegisterImage(
    image_id~ : Int32,
    format~ : WireImageFormat,
    width~ : Int32,
    height~ : Int32,
    payload~ : Bytes,
  )
  UnregisterImage(image_id~ : Int32)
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
    SetNavOverlayProps(..) => 12
    SetCanvasFrame(..) => 13
    SetCanvasA11yNodes(..) => 14
    TriggerHaptic(..) => 15
    RegisterImage(..) => 16
    UnregisterImage(..) => 17
  }
}

///|
/// Returns the required intra-frame execution phase (`0..3`):
/// 0=CreateView, 1=Insert/Remove/Reorder/RegisterImage, 2=Set*/TriggerHaptic, 3=DestroyView/UnregisterImage.
pub fn DownlinkOp::phase(self : DownlinkOp) -> Int32 {
  match self {
    CreateView(..) => 0
    InsertChild(..)
    | RemoveChild(..)
    | ReorderChildren(..)
    | RegisterImage(..) => 1
    SetLayoutFrame(..)
    | SetBoxStyle(..)
    | SetShapedText(..)
    | SetImage(..)
    | SetScrollProps(..)
    | SetTextInputProps(..)
    | SetNavOverlayProps(..)
    | SetCanvasFrame(..)
    | SetCanvasA11yNodes(..)
    | TriggerHaptic(..) => 2
    DestroyView(..) | UnregisterImage(..) => 3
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
/// The 14 uplink event kinds (`D-01` / Q-01 `D-02` / Q-02 `D-06`).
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
  NavTransaction(WireNavTransaction)
  CanvasA11yAction(action~ : CanvasA11yActionKind, item_id~ : Int32)
  CanvasBackingLost
  TextInputSubmit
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
    NavTransaction(_) => 11
    CanvasA11yAction(..) => 12
    CanvasBackingLost => 13
    TextInputSubmit => 14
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
