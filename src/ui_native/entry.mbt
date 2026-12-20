///|
#borrow(text)
extern "C" fn shape(
  text : String,
  font_size : Double,
  has_max_width : Int32,
  max_width : Double,
  font_weight : Int32,
  text_align : Int32,
  max_lines : Int32,
  ellipsis : Int32,
) -> Int32 = "basis_ui_shape"

///|
extern "C" fn metric(field : Int32) -> Double = "basis_ui_metric"

///|
extern "C" fn line_count() -> Int32 = "basis_ui_line_count"

///|
extern "C" fn retire(shaped_text_id : Int32) -> Unit = "basis_ui_retire"

///|
#borrow(frame)
extern "C" fn submit_frame(frame : Bytes, length : Int32) -> Int32 = "basis_ui_submit"

///|
extern "C" fn request_frame_native(instance : Int32) -> Int32 = "basis_ui_request_frame"

///|
extern "C" fn unregister_wake_all(instance : Int32) -> Unit = "basis_ui_unregister_wake_all"

///|
priv struct NativeTextMeasurer {
  mut failed : Bool
}

///|
impl @layout.TextMeasurer for NativeTextMeasurer with fn measure(
  self,
  text,
  style,
  avail_w,
  _,
) {
  let (has_max_w, max_w) = match avail_w.into_option() {
    Some(w) => (1, w)
    None => (0, 0.0)
  }
  let font_weight = style.font_weight().value()
  let max_lines = match style.max_lines() {
    Some(m) if m > 0 => m
    _ => 0
  }
  let (_, text_align, ell_bool) = @ui_wire.decode_text_layout_meta(
    style.font_family(),
  )
  let ellipsis = if ell_bool { 1 } else { 0 }
  let id = shape(
    text,
    style.font_size(),
    has_max_w,
    max_w,
    font_weight,
    text_align,
    max_lines,
    ellipsis,
  )
  if id <= 0 {
    self.failed = true
  }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(metric(0), metric(1)),
    first_baseline=metric(2),
    last_baseline=metric(3),
    line_count=line_count(),
    shaped_text_id=@layout.ShapedTextId::from_u64(
      if id > 0 {
        id.to_uint64()
      } else {
        0UL
      },
    ),
  )
}

///|
impl @layout.TextMeasurer for NativeTextMeasurer with fn release(_, id) {
  let raw = id.to_u64()
  if raw > 0UL && raw <= 2147483647UL {
    retire(raw.to_int())
  } else {
    retire(0)
  }
}

///|
fn is_valid_non_neg_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v >= 0.0
}

///|
fn is_valid_pos_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v > 0.0
}

///|
/// Single replaceable business root entry (`R-04`, `D-06`).
let active_root : Ref[(@ui.ViewCtx) -> Unit] = Ref(@ui_demos.showcase_card_root)

///|
/// Registers the application's composable root blueprint mounted by `basis_ui_mount`.
/// Intended as the public entry point for external multi-package MoonBit applications.
pub fn register_app_root(root : (@ui.ViewCtx) -> Unit) -> Unit {
  active_root.val = root
}

///|
/// Replaces the business root blueprint mounted by `basis_ui_mount`.
/// Compatibility alias delegating to `register_app_root`.
pub fn set_root(root : (@ui.ViewCtx) -> Unit) -> Unit {
  register_app_root(root)
}

///|
/// Selects one of the built-in deterministic roots mounted by subsequent `basis_ui_mount` calls:
/// `0 = showcase_card_root` (default), `1 = list_editor_golden_root`,
/// `2 = list_editor_scale_50k_root`, `3 = nav_canvas_golden_root`,
/// `4 = endurance_composite_root`.
/// Returns `1` on success, `0` on invalid `root_kind` without mutating the current root.
#export_name("basis_ui_select_root")
pub fn select_root(root_kind : Int32) -> Int32 {
  match root_kind {
    0 => {
      active_root.val = @ui_demos.showcase_card_root
      1
    }
    1 => {
      active_root.val = @ui_demos.list_editor_golden_root
      1
    }
    2 => {
      active_root.val = @ui_demos.list_editor_scale_50k_root
      1
    }
    3 => {
      active_root.val = @ui_demos.nav_canvas_golden_root
      1
    }
    4 => {
      active_root.val = @ui_demos.endurance_composite_root
      1
    }
    5 => {
      active_root.val = @ui_demos.media_forms_root
      1
    }
    6 => {
      active_root.val = @ui_demos.modal_sheet_interactive_root
      1
    }
    _ => 0
  }
}

///|
let instances : Map[Int32, @ui.UiApp] = Map([])

///|
let next_instance_id : Ref[Int32] = Ref(1)

///|
/// Mounts the active composable `ViewCtx` root and returns a positive instance ID (`0` on failure).
#export_name("basis_ui_mount")
pub fn mount(
  host_gen : Int32,
  width : Double,
  height : Double,
  scale : Double,
  dark_mode : Int32,
  safe_top : Double,
  safe_left : Double,
  safe_bottom : Double,
  safe_right : Double,
) -> Int32 {
  guard (dark_mode == 0 || dark_mode == 1) &&
    is_valid_non_neg_double(safe_top) &&
    is_valid_non_neg_double(safe_left) &&
    is_valid_non_neg_double(safe_bottom) &&
    is_valid_non_neg_double(safe_right) else {
    return 0
  }
  let safe_area = @ui.SafeAreaInsets::new(
    top=safe_top,
    left=safe_left,
    bottom=safe_bottom,
    right=safe_right,
  )
  guard @ui.UiApp::mount(
      active_root.val,
      host_gen~,
      width~,
      height~,
      scale~,
      dark_mode=dark_mode == 1,
      safe_area~,
    )
    is Some(app) else {
    return 0
  }
  let mut id = next_instance_id.val
  if id <= 0 {
    id = 1
  }
  while instances.contains(id) {
    id = if id == 2147483647 { 1 } else { id + 1 }
  }
  next_instance_id.val = if id == 2147483647 { 1 } else { id + 1 }
  instances[id] = app
  app.set_wake_handler(Some(() => ignore(request_frame_native(id))))
  id
}

///|
/// Decodes and enqueues a borrowed binary uplink event packet.
#borrow(event)
#export_name("basis_ui_enqueue_event")
pub fn enqueue_event(instance : Int32, event : Bytes, length : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  if length == event.length() && app.enqueue_event_bytes(event) {
    1
  } else {
    0
  }
}

///|
/// Synchronous canvas pointer arbitration invoked before native touch callback returns (`D-01`).
/// Returns `-1` on stale/invalid input, or the 3-bit mask `CONSUMED(1) | CAPTURED(2) | PREVENT_PARENT(4)`.
#export_name("basis_ui_canvas_pointer")
pub fn canvas_pointer(
  instance : Int32,
  host_gen : Int32,
  view_id : Int32,
  pointer_id : Int32,
  kind : Int32,
  x : Double,
  y : Double,
) -> Int32 {
  guard instances.get(instance) is Some(app) else { return -1 }
  guard @ui.CanvasPointerKind::from_code(kind) is Some(pointer_kind) else {
    return -1
  }
  app.canvas_pointer(
    host_gen,
    @ui.ViewHandle::from_id(view_id),
    pointer_id,
    pointer_kind,
    x,
    y,
  )
}

///|
/// Flushes reactive state, incremental layout, and emits at most one downlink frame.
#export_name("basis_ui_flush")
pub fn flush(instance : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  let measurer = NativeTextMeasurer::{ failed: false, }
  let ok = app.flush(measurer, bytes => {
    !measurer.failed && submit_frame(bytes, bytes.length()) == 1
  })
  if ok && !measurer.failed {
    1
  } else {
    0
  }
}

///|
/// Reconnects an active instance to a new host generation with extended environment
/// metrics (`keyboard_inset`, `font_scale`) after draining the old text pool.
#export_name("basis_ui_reconnect_ext")
pub fn reconnect_ext(
  instance : Int32,
  new_host_gen : Int32,
  width : Double,
  height : Double,
  scale : Double,
  dark_mode : Int32,
  safe_top : Double,
  safe_left : Double,
  safe_bottom : Double,
  safe_right : Double,
  keyboard_inset : Double,
  font_scale : Double,
) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  guard (dark_mode == 0 || dark_mode == 1) &&
    is_valid_non_neg_double(safe_top) &&
    is_valid_non_neg_double(safe_left) &&
    is_valid_non_neg_double(safe_bottom) &&
    is_valid_non_neg_double(safe_right) &&
    is_valid_non_neg_double(keyboard_inset) &&
    is_valid_pos_double(font_scale) else {
    return 0
  }
  let safe_area = @ui.SafeAreaInsets::new(
    top=safe_top,
    left=safe_left,
    bottom=safe_bottom,
    right=safe_right,
  )
  let measurer = NativeTextMeasurer::{ failed: false, }
  if app.reconnect(
      new_host_gen,
      width,
      height,
      scale,
      measurer,
      dark_mode=dark_mode == 1,
      safe_area~,
      keyboard_inset~,
      font_scale~,
    ) {
    1
  } else {
    0
  }
}

///|
/// Reconnects an active instance to a new host generation after draining the old text pool
/// (compatibility wrapper delegating to `basis_ui_reconnect_ext` with `keyboard_inset=0.0, font_scale=1.0`).
#export_name("basis_ui_reconnect")
pub fn reconnect(
  instance : Int32,
  new_host_gen : Int32,
  width : Double,
  height : Double,
  scale : Double,
  dark_mode : Int32,
  safe_top : Double,
  safe_left : Double,
  safe_bottom : Double,
  safe_right : Double,
) -> Int32 {
  reconnect_ext(
    instance, new_host_gen, width, height, scale, dark_mode, safe_top, safe_left,
    safe_bottom, safe_right, 0.0, 1.0,
  )
}

///|
/// Directly disposes the root scope, drains retired text handles, and verifies strict cleanliness.
#export_name("basis_ui_dispose")
pub fn dispose(instance : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  instances.remove(instance)
  app.set_wake_handler(None)
  unregister_wake_all(instance)
  let measurer = NativeTextMeasurer::{ failed: false, }
  let ok = app.dispose(measurer) &&
    app.is_clean() &&
    app.is_strictly_clean() &&
    app.active_view_count() == 0 &&
    app.active_canvas_count() == 0 &&
    app.active_nav_overlay_count() == 0 &&
    app.active_callback_slot_count() == 0 &&
    app.active_registered_image_count() == 0
  if ok {
    1
  } else {
    0
  }
}

///|
/// Queries layered incremental counters and diagnostics for an active instance.
#export_name("basis_ui_stat")
pub fn stat(instance : Int32, field : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return -1 }
  let s = app.stats()
  match field {
    0 => s.layout_solves
    1 => s.text_measures
    2 => s.layout_cache_hits
    3 => s.submitted_frames
    4 => s.rejected_frames
    5 => s.emitted_ops
    6 => s.emitted_bytes
    7 => s.last_frame_ops
    8 => s.last_frame_layout_solves
    9 => s.last_frame_text_measures
    10 => s.stale_image_events_ignored
    11 => s.reconnect_count
    12 => app.active_view_count()
    13 => app.active_callback_slot_count()
    14 => app.host_gen()
    15 => app.confirmed_base_seq()
    16 => if app.is_clean() { 1 } else { 0 }
    17 => app.runtime_diagnostics().active_scopes
    18 => app.layout_diagnostics().active_nodes
    19 => app.active_virtual_list_mounted_rows()
    20 => app.active_virtual_list_pinned_rows()
    21 => app.active_virtual_list_departing_rows()
    22 => app.peak_virtual_list_mounted_rows()
    23 => app.peak_virtual_list_layout_nodes()
    24 => app.stale_text_writes_ignored()
    25 => if app.is_strictly_clean() { 1 } else { 0 }
    26 => app.active_canvas_count()
    27 => app.active_nav_overlay_count()
    28 => app.active_registered_image_count()
    _ => -1
  }
}
