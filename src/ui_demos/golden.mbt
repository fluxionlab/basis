///|
/// Deterministic platform-independent scroll snapshot for cross-host golden
/// trajectory verification (`K-2`, `R-04`). Guaranteed NaN-free.
#derive(Eq, @debug.Debug)
pub struct GoldenScrollSnapshot {
  content_width_centipt : Int64
  content_height_centipt : Int64
  offset_x_centipt : Int64
  offset_y_centipt : Int64
}

///|
/// Deterministic platform-independent text input snapshot for cross-host golden
/// trajectory verification (`K-2`, `R-04`). Guaranteed NaN-free.
#derive(Eq, @debug.Debug)
pub struct GoldenTextInputSnapshot {
  text : String
  placeholder : String
  sel_start : Int32
  sel_end : Int32
  marked_start : Int32
  marked_end : Int32
  focused : Bool
  multiline : Bool
  autofill : @ui_wire.AutofillKind
  version : Int32
}

///|
/// Deterministic platform-independent view snapshot for cross-host golden
/// trajectory verification (`D-06`, `K-1`, `K-2`). Guaranteed NaN-free.
#derive(Eq, @debug.Debug)
pub struct GoldenViewSnapshot {
  view_id : Int32
  kind : @ui_wire.ViewKind
  parent_id : Int32
  children : Array[Int32]
  rect : @ui_wire.WireRect
  box_style : @ui_wire.WireBoxStyle
  has_shaped_text_id : Bool
  text : String?
  text_rgba : UInt32?
  font_size_centipt : Int32?
  image_source : String?
  image_request_id : Int32?
  image_tint_rgba : UInt32?
  scroll : GoldenScrollSnapshot?
  text_input : GoldenTextInputSnapshot?
}

///|
/// Deterministic per-step snapshot capturing topology, frames, visuals, and
/// layered incremental counters (`D-06`, `K-1`, `K-2`).
#derive(Eq, @debug.Debug)
pub struct GoldenStepSnapshot {
  step_name : String
  host_gen : Int32
  accepted : Bool
  layout_solves_delta : Int32
  text_measures_delta : Int32
  frame_ops : Int32
  active_views : Int32
  active_text_pool_entries : Int32
  pool_violations : Int32
  stale_image_events_ignored : Int32
  root_children : Array[Int32]
  views : Array[GoldenViewSnapshot]
}

///|
/// Full deterministic multi-step trajectory produced by `showcase_card_root`.
#derive(Eq, @debug.Debug)
pub struct GoldenTrajectory {
  steps : Array[GoldenStepSnapshot]
  final_app_clean : Bool
  final_old_pool_clean : Bool
  final_new_pool_clean : Bool
}

///|
fn view_kind_name(kind : @ui_wire.ViewKind) -> String {
  match kind {
    Column => "Column"
    Row => "Row"
    Stack => "Stack"
    Box => "Box"
    Text => "Text"
    Button => "Button"
    Image => "Image"
    ScrollView => "ScrollView"
    TextField => "TextField"
    MultilineTextField => "MultilineTextField"
    NavigationStack => "NavigationStack"
    BottomSheet => "BottomSheet"
    CanvasView => "CanvasView"
    ModalDialog => "ModalDialog"
    Pressable => "Pressable"
  }
}

///|
fn a11y_role_name(role : @ui_wire.A11yRole) -> String {
  match role {
    None => "None"
    Group => "Group"
    Text => "Text"
    Button => "Button"
    Image => "Image"
    Header => "Header"
    TextField => "TextField"
    ScrollArea => "ScrollArea"
    Canvas => "Canvas"
    Adjustable => "Adjustable"
    Sheet => "Sheet"
    Dialog => "Dialog"
    Alert => "Alert"
  }
}

///|
fn autofill_kind_name(kind : @ui_wire.AutofillKind) -> String {
  match kind {
    None => "None"
    OneTimeCode => "OneTimeCode"
    Username => "Username"
    Password => "Password"
    Email => "Email"
  }
}

///|
fn to_centipt64(value : Double) -> Int64 {
  let safe = if value.is_nan() || value.is_inf() { 0.0 } else { value }
  (safe * 100.0).round().to_int64()
}

///|
fn format_centipt64(centipt : Int64) -> String {
  let neg = centipt < 0L
  let abs_val = if neg { -centipt } else { centipt }
  let whole = abs_val / 100L
  let frac = (abs_val % 100L).to_int()
  let buf = StringBuilder()
  if neg {
    buf.write_char('-')
  }
  buf.write_string(whole.to_string())
  buf.write_char('.')
  if frac < 10 {
    buf.write_char('0')
  }
  buf.write_string(frac.to_string())
  buf.to_string()
}

///|
fn hex_nibble(v : UInt32) -> Char {
  let d = (v & 0xfU).reinterpret_as_int()
  if d < 10 {
    Int32::unsafe_to_char(48 + d)
  } else {
    Int32::unsafe_to_char(87 + d)
  }
}

///|
fn format_rgba_hex(rgba : UInt32) -> String {
  let buf = StringBuilder()
  buf.write_char('#')
  for shift = 28; shift >= 0; shift = shift - 4 {
    buf.write_char(hex_nibble(rgba >> shift))
  }
  buf.to_string()
}

///|
fn format_fixed2(value : Double) -> String {
  let safe = if value.is_nan() || value.is_inf() { 0.0 } else { value }
  let scaled = (safe * 100.0).round().to_int64()
  let neg = scaled < 0L
  let abs_val = if neg { -scaled } else { scaled }
  let whole = abs_val / 100L
  let frac = (abs_val % 100L).to_int()
  let buf = StringBuilder()
  if neg {
    buf.write_char('-')
  }
  buf.write_string(whole.to_string())
  buf.write_char('.')
  if frac < 10 {
    buf.write_char('0')
  }
  buf.write_string(frac.to_string())
  buf.to_string()
}

///|
fn format_centipt(centipt : Int32) -> String {
  let neg = centipt < 0
  let abs_val = if neg { -centipt } else { centipt }
  let whole = abs_val / 100
  let frac = abs_val % 100
  let buf = StringBuilder()
  if neg {
    buf.write_char('-')
  }
  buf.write_string(whole.to_string())
  buf.write_char('.')
  if frac < 10 {
    buf.write_char('0')
  }
  buf.write_string(frac.to_string())
  buf.to_string()
}

///|
fn write_json_string(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(ch)
    }
  }
  buf.write_char('"')
}

///|
fn write_i32_array_json(buf : StringBuilder, arr : Array[Int32]) -> Unit {
  buf.write_char('[')
  for i = 0; i < arr.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(arr[i].to_string())
  }
  buf.write_char(']')
}

///|
fn write_view_snapshot_json(
  buf : StringBuilder,
  v : GoldenViewSnapshot,
) -> Unit {
  buf.write_string("{\"view_id\":")
  buf.write_string(v.view_id.to_string())
  buf.write_string(",\"kind\":")
  write_json_string(buf, view_kind_name(v.kind))
  buf.write_string(",\"parent_id\":")
  buf.write_string(v.parent_id.to_string())
  buf.write_string(",\"children\":")
  write_i32_array_json(buf, v.children)
  buf.write_string(",\"frame\":{\"x\":")
  buf.write_string(format_fixed2(v.rect.x()))
  buf.write_string(",\"y\":")
  buf.write_string(format_fixed2(v.rect.y()))
  buf.write_string(",\"w\":")
  buf.write_string(format_fixed2(v.rect.width()))
  buf.write_string(",\"h\":")
  buf.write_string(format_fixed2(v.rect.height()))
  buf.write_string("},\"bg\":")
  write_json_string(buf, format_rgba_hex(v.box_style.bg_rgba()))
  buf.write_string(",\"border\":")
  write_json_string(buf, format_rgba_hex(v.box_style.border_rgba()))
  buf.write_string(",\"border_w\":")
  buf.write_string(format_fixed2(v.box_style.border_width()))
  buf.write_string(",\"radius\":")
  buf.write_string(format_fixed2(v.box_style.corner_radius()))
  buf.write_string(",\"opacity\":")
  buf.write_string(format_fixed2(v.box_style.opacity()))
  buf.write_string(",\"a11y_role\":")
  write_json_string(buf, a11y_role_name(v.box_style.a11y_role()))
  buf.write_string(",\"a11y_label\":")
  write_json_string(buf, v.box_style.a11y_label())
  match (v.text, v.text_rgba, v.font_size_centipt) {
    (Some(t), Some(col), Some(fs)) => {
      buf.write_string(",\"has_shaped_text_id\":")
      buf.write_string(if v.has_shaped_text_id { "true" } else { "false" })
      buf.write_string(",\"text\":")
      write_json_string(buf, t)
      buf.write_string(",\"text_rgba\":")
      write_json_string(buf, format_rgba_hex(col))
      buf.write_string(",\"font_size\":")
      buf.write_string(format_centipt(fs))
    }
    _ => ()
  }
  match (v.image_source, v.image_request_id, v.image_tint_rgba) {
    (Some(src), Some(req), Some(tint)) => {
      buf.write_string(",\"image_source\":")
      write_json_string(buf, src)
      buf.write_string(",\"image_request_id\":")
      buf.write_string(req.to_string())
      buf.write_string(",\"image_tint\":")
      write_json_string(buf, format_rgba_hex(tint))
    }
    _ => ()
  }
  match v.scroll {
    Some(sc) => {
      buf.write_string(",\"scroll_content_w\":")
      buf.write_string(format_centipt64(sc.content_width_centipt))
      buf.write_string(",\"scroll_content_h\":")
      buf.write_string(format_centipt64(sc.content_height_centipt))
      buf.write_string(",\"scroll_offset_x\":")
      buf.write_string(format_centipt64(sc.offset_x_centipt))
      buf.write_string(",\"scroll_offset_y\":")
      buf.write_string(format_centipt64(sc.offset_y_centipt))
    }
    None => ()
  }
  match v.text_input {
    Some(ti) => {
      buf.write_string(",\"input_text\":")
      write_json_string(buf, ti.text)
      buf.write_string(",\"input_placeholder\":")
      write_json_string(buf, ti.placeholder)
      buf.write_string(",\"input_sel_start\":")
      buf.write_string(ti.sel_start.to_string())
      buf.write_string(",\"input_sel_end\":")
      buf.write_string(ti.sel_end.to_string())
      buf.write_string(",\"input_marked_start\":")
      buf.write_string(ti.marked_start.to_string())
      buf.write_string(",\"input_marked_end\":")
      buf.write_string(ti.marked_end.to_string())
      buf.write_string(",\"input_focused\":")
      buf.write_string(if ti.focused { "true" } else { "false" })
      buf.write_string(",\"input_multiline\":")
      buf.write_string(if ti.multiline { "true" } else { "false" })
      buf.write_string(",\"input_autofill\":")
      write_json_string(buf, autofill_kind_name(ti.autofill))
      buf.write_string(",\"input_version\":")
      buf.write_string(ti.version.to_string())
    }
    None => ()
  }
  buf.write_char('}')
}

///|
/// Serializes a single `GoldenViewSnapshot` to canonical JSON (identical across native/js/wasm-gc).
pub fn GoldenViewSnapshot::to_canonical_json(
  self : GoldenViewSnapshot,
) -> String {
  let buf = StringBuilder()
  write_view_snapshot_json(buf, self)
  buf.to_string()
}

///|
fn write_step_snapshot_json(
  buf : StringBuilder,
  s : GoldenStepSnapshot,
) -> Unit {
  buf.write_string("{\"step_name\":")
  write_json_string(buf, s.step_name)
  buf.write_string(",\"host_gen\":")
  buf.write_string(s.host_gen.to_string())
  buf.write_string(",\"accepted\":")
  buf.write_string(if s.accepted { "true" } else { "false" })
  buf.write_string(",\"layout_solves_delta\":")
  buf.write_string(s.layout_solves_delta.to_string())
  buf.write_string(",\"text_measures_delta\":")
  buf.write_string(s.text_measures_delta.to_string())
  buf.write_string(",\"frame_ops\":")
  buf.write_string(s.frame_ops.to_string())
  buf.write_string(",\"active_views\":")
  buf.write_string(s.active_views.to_string())
  buf.write_string(",\"active_text_pool_entries\":")
  buf.write_string(s.active_text_pool_entries.to_string())
  buf.write_string(",\"pool_violations\":")
  buf.write_string(s.pool_violations.to_string())
  buf.write_string(",\"stale_image_events_ignored\":")
  buf.write_string(s.stale_image_events_ignored.to_string())
  buf.write_string(",\"root_children\":")
  write_i32_array_json(buf, s.root_children)
  buf.write_string(",\"views\":[")
  for i = 0; i < s.views.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_view_snapshot_json(buf, s.views[i])
  }
  buf.write_string("]}")
}

///|
/// Serializes a single `GoldenStepSnapshot` to canonical JSON (identical across native/js/wasm-gc).
pub fn GoldenStepSnapshot::to_canonical_json(
  self : GoldenStepSnapshot,
) -> String {
  let buf = StringBuilder()
  write_step_snapshot_json(buf, self)
  buf.to_string()
}

///|
/// Serializes a complete `GoldenTrajectory` to deterministic canonical JSON
/// (100% byte-identical across native, js, and wasm-gc targets).
pub fn GoldenTrajectory::to_canonical_json(self : GoldenTrajectory) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"final_app_clean\":")
  buf.write_string(if self.final_app_clean { "true" } else { "false" })
  buf.write_string(",\"final_old_pool_clean\":")
  buf.write_string(if self.final_old_pool_clean { "true" } else { "false" })
  buf.write_string(",\"final_new_pool_clean\":")
  buf.write_string(if self.final_new_pool_clean { "true" } else { "false" })
  buf.write_string(",\"steps\":[\n")
  for i = 0; i < self.steps.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(",\n")
    }
    write_step_snapshot_json(buf, self.steps[i])
  }
  buf.write_string("\n]}")
  buf.to_string()
}

///|
fn collect_host_view_snapshots(
  host : @ui.VirtualMobileHost,
  ids : Array[Int32],
  out : Array[GoldenViewSnapshot],
) -> Unit {
  for id in ids {
    match host.view(id) {
      Some(v) => {
        let (has_st, text, text_rgba, font_size_centipt) = match v.shaped_text {
          Some(st) =>
            (
              st.shaped_text_id() > 0,
              Some(st.text()),
              Some(st.text_rgba()),
              Some((st.font_size() * 100.0).round().to_int()),
            )
          None => (false, None, None, None)
        }
        let (image_source, image_request_id, image_tint_rgba) = if v.kind ==
          @ui_wire.ViewKind::Image {
          (Some(v.image_source), Some(v.image_request_id), Some(v.image_tint))
        } else {
          (None, None, None)
        }
        let scroll : GoldenScrollSnapshot? = if v.kind ==
          @ui_wire.ViewKind::ScrollView {
          let (cw, ch) = match v.scroll_props {
            Some(sp) => (sp.content_width(), sp.content_height())
            None => (0.0, 0.0)
          }
          Some({
            content_width_centipt: to_centipt64(cw),
            content_height_centipt: to_centipt64(ch),
            offset_x_centipt: to_centipt64(v.scroll_offset_x),
            offset_y_centipt: to_centipt64(v.scroll_offset_y),
          })
        } else {
          None
        }
        let text_input : GoldenTextInputSnapshot? = if v.kind ==
          @ui_wire.ViewKind::TextField ||
          v.kind == @ui_wire.ViewKind::MultilineTextField {
          Some({
            text: v.text_input_text,
            placeholder: v.text_input_placeholder,
            sel_start: v.text_input_sel_start,
            sel_end: v.text_input_sel_end,
            marked_start: v.text_input_marked_start,
            marked_end: v.text_input_marked_end,
            focused: v.text_input_focused,
            multiline: v.kind == @ui_wire.ViewKind::MultilineTextField,
            autofill: v.text_input_autofill,
            version: v.text_input_version,
          })
        } else {
          None
        }
        out.push({
          view_id: v.view_id,
          kind: v.kind,
          parent_id: v.parent_id,
          children: v.children.copy(),
          rect: v.rect,
          box_style: v.box_style,
          has_shaped_text_id: has_st,
          text,
          text_rgba,
          font_size_centipt,
          image_source,
          image_request_id,
          image_tint_rgba,
          scroll,
          text_input,
        })
        collect_host_view_snapshots(host, v.children, out)
      }
      None => ()
    }
  }
}

///|
/// Captures all materialized host views in deterministic preorder for cross-host
/// golden trajectory reconciliation.
pub fn capture_view_snapshots(
  host : @ui.VirtualMobileHost,
) -> Array[GoldenViewSnapshot] {
  let out : Array[GoldenViewSnapshot] = []
  collect_host_view_snapshots(host, host.root_children(), out)
  out
}

///|
fn record_golden_step(
  step_name : String,
  host : @ui.VirtualMobileHost,
  app : @ui.UiApp,
  accepted : Bool,
) -> GoldenStepSnapshot {
  let stats = app.stats()
  {
    step_name,
    host_gen: host.host_gen(),
    accepted,
    layout_solves_delta: stats.last_frame_layout_solves,
    text_measures_delta: stats.last_frame_text_measures,
    frame_ops: stats.last_frame_ops,
    active_views: host.active_view_count(),
    active_text_pool_entries: host.text_pool().active_count(),
    pool_violations: host.text_pool().violation_count(),
    stale_image_events_ignored: stats.stale_image_events_ignored,
    root_children: host.root_children(),
    views: capture_view_snapshots(host),
  }
}

///|
/// Executes the canonical 15-step `showcase_card_root` deterministic trajectory
/// (`D-06`) on `VirtualMobileHost` and returns structured per-step snapshots
/// shared across `VirtualMobileHost`, C11, iOS Simulator, and Android API 35.
pub fn run_showcase_golden_trajectory() -> GoldenTrajectory raise @ui_wire.WireError {
  let app = @ui.UiApp::mount(
    showcase_card_root,
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  let steps : Array[GoldenStepSnapshot] = []

  // Step 1: initial_mount
  let ok1 = host.tick(app)
  steps.push(record_golden_step("initial_mount", host, app, ok1))

  // Step 2: idle_frame
  let ok2 = host.tick(app)
  steps.push(record_golden_step("idle_frame", host, app, ok2))

  // Step 3: toggle_color (pure visual: 0 layout solves, 0 text measures, 1 op)
  let btn_color_id = host.find_by_a11y_label("Toggle Color").unwrap().view_id
  ignore(app.enqueue_event_bytes(host.encode_press(btn_color_id)))
  let ok3 = host.tick(app)
  steps.push(record_golden_step("toggle_color", host, app, ok3))

  // Step 4: increment_count ("Count: 0" -> "Count: 1")
  let btn_inc_id = host.find_by_a11y_label("Increment").unwrap().view_id
  ignore(app.enqueue_event_bytes(host.encode_press(btn_inc_id)))
  let ok4 = host.tick(app)
  steps.push(record_golden_step("increment_count", host, app, ok4))

  // Step 5: stale_image_ignored
  let avatar = host.find_by_a11y_label("User Avatar").unwrap()
  let avatar_id = avatar.view_id
  let avatar_req = avatar.image_request_id
  ignore(
    app.enqueue_event_bytes(
      host.encode_image_loaded(avatar_id, avatar_req + 99, 500.0, 500.0),
    ),
  )
  let ok5 = host.tick(app)
  steps.push(record_golden_step("stale_image_ignored", host, app, ok5))

  // Step 6: avatar_image_loaded (48x48 intrinsic size backfill)
  ignore(
    app.enqueue_event_bytes(
      host.encode_image_loaded(avatar_id, avatar_req, 48.0, 48.0),
    ),
  )
  let ok6 = host.tick(app)
  steps.push(record_golden_step("avatar_image_loaded", host, app, ok6))

  // Step 7: show_details (mount_dynamic at index 2 before Footer)
  let btn_details_id = host.find_by_a11y_label("Toggle Details").unwrap().view_id
  ignore(app.enqueue_event_bytes(host.encode_press(btn_details_id)))
  let ok7 = host.tick(app)
  steps.push(record_golden_step("show_details", host, app, ok7))

  // Step 8: ping_details (self-capturing ViewHandle callback)
  let btn_ping_id = host.find_by_a11y_label("Ping Details").unwrap().view_id
  ignore(app.enqueue_event_bytes(host.encode_press(btn_ping_id)))
  let ok8 = host.tick(app)
  steps.push(record_golden_step("ping_details", host, app, ok8))

  // Step 9: hide_details (unmount_dynamic)
  ignore(app.enqueue_event_bytes(host.encode_press(btn_details_id)))
  let ok9 = host.tick(app)
  steps.push(record_golden_step("hide_details", host, app, ok9))

  // Step 10: reshow_details (re-mounted at exact index 2 before Footer)
  ignore(app.enqueue_event_bytes(host.encode_press(btn_details_id)))
  let ok10 = host.tick(app)
  steps.push(record_golden_step("reshow_details", host, app, ok10))

  // Step 11: env_dark_safe_area
  ignore(
    app.enqueue_event_bytes(
      host.encode_environment(
        dark_mode=true,
        width=390.0,
        height=844.0,
        scale=2.0,
        safe_top=47.0,
        safe_left=0.0,
        safe_bottom=34.0,
        safe_right=0.0,
      ),
    ),
  )
  let ok11 = host.tick(app)
  steps.push(record_golden_step("env_dark_safe_area", host, app, ok11))

  // Step 12: reject_increment (host rejects; baseline stays at Count: 1)
  host.reject_next_frame()
  ignore(app.enqueue_event_bytes(host.encode_press(btn_inc_id)))
  let ok12 = host.tick(app)
  steps.push(record_golden_step("reject_increment", host, app, ok12))

  // Step 13: resync_after_reject (FLAG_FULL_SYNC recovers Count: 2)
  let ok13 = host.tick(app)
  steps.push(record_golden_step("resync_after_reject", host, app, ok13))

  // Step 14: reconnect_host2 (fresh host generation + disjoint pool, state preserved)
  host.destroy()
  let reconnected = app.reconnect(
    2,
    430.0,
    932.0,
    3.0,
    host.text_pool(),
    dark_mode=true,
    safe_area=@ui.SafeAreaInsets::new(top=59.0, bottom=34.0),
  )
  let old_pool_clean = host.text_pool().is_clean() &&
    host.active_view_count() == 0
  let host2 = @ui.VirtualMobileHost::new(host_gen=2, pool_start_id=5000)
  let ok14 = reconnected && host2.tick(app)
  steps.push(record_golden_step("reconnect_host2", host2, app, ok14))

  // Step 15: dispose_clean (direct teardown without next frame)
  host2.destroy()
  let disposed = app.dispose(host2.text_pool())
  let new_pool_clean = host2.text_pool().is_clean() &&
    host2.active_view_count() == 0
  let app_clean = disposed && app.is_clean()
  let final_stats = app.stats()
  steps.push({
    step_name: "dispose_clean",
    host_gen: host2.host_gen(),
    accepted: app_clean,
    layout_solves_delta: 0,
    text_measures_delta: 0,
    frame_ops: 0,
    active_views: host2.active_view_count(),
    active_text_pool_entries: host2.text_pool().active_count(),
    pool_violations: host2.text_pool().violation_count(),
    stale_image_events_ignored: final_stats.stale_image_events_ignored,
    root_children: host2.root_children(),
    views: capture_view_snapshots(host2),
  })

  {
    steps,
    final_app_clean: app_clean,
    final_old_pool_clean: old_pool_clean,
    final_new_pool_clean: new_pool_clean,
  }
}

///|
/// Canonical expected JSON string for `run_showcase_golden_trajectory()`,
/// used for cross-backend (`native`/`js`/`wasm-gc`) and cross-platform
/// (C11/iOS/Android) byte-for-byte reconciliation.
pub fn showcase_golden_expected_json() -> String {
  let expected =
    #|{"final_app_clean":true,"final_old_pool_clean":true,"final_new_pool_clean":true,"steps":[
    #|{"step_name":"initial_mount","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":9,"frame_ops":67,"active_views":15,"active_text_pool_entries":9,"pool_violations":0,"stale_image_events_ignored":0,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":150.00},"bg":"#ffffffff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":21.50,"w":0.00,"h":0.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":12.00,"y":0.00,"w":266.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":266.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 0","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":266.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: pending","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":3.50,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":71.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":119.00,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"idle_frame","host_gen":1,"accepted":true,"layout_solves_delta":0,"text_measures_delta":0,"frame_ops":0,"active_views":15,"active_text_pool_entries":9,"pool_violations":0,"stale_image_events_ignored":0,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":150.00},"bg":"#ffffffff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":21.50,"w":0.00,"h":0.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":12.00,"y":0.00,"w":266.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":266.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 0","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":266.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: pending","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":3.50,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":71.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":119.00,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"toggle_color","host_gen":1,"accepted":true,"layout_solves_delta":0,"text_measures_delta":0,"frame_ops":1,"active_views":15,"active_text_pool_entries":9,"pool_violations":0,"stale_image_events_ignored":0,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":150.00},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":21.50,"w":0.00,"h":0.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":12.00,"y":0.00,"w":266.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":266.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 0","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":266.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: pending","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":3.50,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":71.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":119.00,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"increment_count","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":1,"frame_ops":1,"active_views":15,"active_text_pool_entries":9,"pool_violations":0,"stale_image_events_ignored":0,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":150.00},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":21.50,"w":0.00,"h":0.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":12.00,"y":0.00,"w":266.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":266.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":266.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: pending","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":3.50,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":71.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":119.00,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"stale_image_ignored","host_gen":1,"accepted":true,"layout_solves_delta":0,"text_measures_delta":0,"frame_ops":0,"active_views":15,"active_text_pool_entries":9,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":150.00},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":21.50,"w":0.00,"h":0.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":12.00,"y":0.00,"w":266.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":266.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":266.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: pending","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":3.50,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":71.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":119.00,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"avatar_image_loaded","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":1,"frame_ops":10,"active_views":15,"active_text_pool_entries":9,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":155.00},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"show_details","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":2,"frame_ops":16,"active_views":18,"active_text_pool_entries":11,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,16,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":246.50},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":16,"kind":"Box","parent_id":2,"children":[17,18],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":79.50},"bg":"#e2e8f0ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Details Panel"},{"view_id":17,"kind":"Text","parent_id":16,"children":[],"frame":{"x":10.00,"y":10.00,"w":306.00,"h":17.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Details Text","has_shaped_text_id":true,"text":"Details #1 (pings: 0)","text_rgba":"#0f172aff","font_size":14.00},{"view_id":18,"kind":"Button","parent_id":16,"children":[],"frame":{"x":10.00,"y":33.50,"w":306.00,"h":36.00},"bg":"#7c3aedff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Ping Details","has_shaped_text_id":true,"text":"Ping Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":215.50,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"ping_details","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":1,"frame_ops":1,"active_views":18,"active_text_pool_entries":11,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,16,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":246.50},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":16,"kind":"Box","parent_id":2,"children":[17,18],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":79.50},"bg":"#e2e8f0ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Details Panel"},{"view_id":17,"kind":"Text","parent_id":16,"children":[],"frame":{"x":10.00,"y":10.00,"w":306.00,"h":17.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Details Text","has_shaped_text_id":true,"text":"Details #1 (pings: 1)","text_rgba":"#0f172aff","font_size":14.00},{"view_id":18,"kind":"Button","parent_id":16,"children":[],"frame":{"x":10.00,"y":33.50,"w":306.00,"h":36.00},"bg":"#7c3aedff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Ping Details","has_shaped_text_id":true,"text":"Ping Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":215.50,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"hide_details","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":0,"frame_ops":6,"active_views":15,"active_text_pool_entries":9,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":155.00},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"reshow_details","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":2,"frame_ops":16,"active_views":18,"active_text_pool_entries":11,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#f1f5f9ff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,19,15],"frame":{"x":16.00,"y":16.00,"w":358.00,"h":246.50},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#0f172aff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Light | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":19,"kind":"Box","parent_id":2,"children":[20,21],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":79.50},"bg":"#e2e8f0ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Details Panel"},{"view_id":20,"kind":"Text","parent_id":19,"children":[],"frame":{"x":10.00,"y":10.00,"w":306.00,"h":17.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Details Text","has_shaped_text_id":true,"text":"Details #1 (pings: 1)","text_rgba":"#0f172aff","font_size":14.00},{"view_id":21,"kind":"Button","parent_id":19,"children":[],"frame":{"x":10.00,"y":33.50,"w":306.00,"h":36.00},"bg":"#7c3aedff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Ping Details","has_shaped_text_id":true,"text":"Ping Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":215.50,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"env_dark_safe_area","host_gen":1,"accepted":true,"layout_solves_delta":1,"text_measures_delta":1,"frame_ops":4,"active_views":18,"active_text_pool_entries":11,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#0f172aff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,19,15],"frame":{"x":16.00,"y":63.00,"w":358.00,"h":246.50},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#f8fafcff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Dark | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":19,"kind":"Box","parent_id":2,"children":[20,21],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":79.50},"bg":"#e2e8f0ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Details Panel"},{"view_id":20,"kind":"Text","parent_id":19,"children":[],"frame":{"x":10.00,"y":10.00,"w":306.00,"h":17.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Details Text","has_shaped_text_id":true,"text":"Details #1 (pings: 1)","text_rgba":"#0f172aff","font_size":14.00},{"view_id":21,"kind":"Button","parent_id":19,"children":[],"frame":{"x":10.00,"y":33.50,"w":306.00,"h":36.00},"bg":"#7c3aedff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Ping Details","has_shaped_text_id":true,"text":"Ping Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":215.50,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"reject_increment","host_gen":1,"accepted":false,"layout_solves_delta":1,"text_measures_delta":2,"frame_ops":0,"active_views":18,"active_text_pool_entries":13,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#0f172aff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,19,15],"frame":{"x":16.00,"y":63.00,"w":358.00,"h":246.50},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 1","text_rgba":"#f8fafcff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Dark | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":19,"kind":"Box","parent_id":2,"children":[20,21],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":79.50},"bg":"#e2e8f0ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Details Panel"},{"view_id":20,"kind":"Text","parent_id":19,"children":[],"frame":{"x":10.00,"y":10.00,"w":306.00,"h":17.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Details Text","has_shaped_text_id":true,"text":"Details #1 (pings: 1)","text_rgba":"#0f172aff","font_size":14.00},{"view_id":21,"kind":"Button","parent_id":19,"children":[],"frame":{"x":10.00,"y":33.50,"w":306.00,"h":36.00},"bg":"#7c3aedff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Ping Details","has_shaped_text_id":true,"text":"Ping Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":215.50,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"resync_after_reject","host_gen":1,"accepted":true,"layout_solves_delta":0,"text_measures_delta":0,"frame_ops":81,"active_views":18,"active_text_pool_entries":11,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":390.00,"h":844.00},"bg":"#0f172aff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,19,15],"frame":{"x":16.00,"y":63.00,"w":358.00,"h":246.50},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":326.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.50,"w":218.00,"h":43.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":218.00,"h":22.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 2","text_rgba":"#f8fafcff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.50,"w":218.00,"h":16.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Dark | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":290.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":326.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":19,"kind":"Box","parent_id":2,"children":[20,21],"frame":{"x":16.00,"y":124.00,"w":326.00,"h":79.50},"bg":"#e2e8f0ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Details Panel"},{"view_id":20,"kind":"Text","parent_id":19,"children":[],"frame":{"x":10.00,"y":10.00,"w":306.00,"h":17.50},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Details Text","has_shaped_text_id":true,"text":"Details #2 (pings: 1)","text_rgba":"#0f172aff","font_size":14.00},{"view_id":21,"kind":"Button","parent_id":19,"children":[],"frame":{"x":10.00,"y":33.50,"w":306.00,"h":36.00},"bg":"#7c3aedff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Ping Details","has_shaped_text_id":true,"text":"Ping Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":215.50,"w":326.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"reconnect_host2","host_gen":2,"accepted":true,"layout_solves_delta":1,"text_measures_delta":11,"frame_ops":81,"active_views":18,"active_text_pool_entries":11,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[1],"views":[{"view_id":1,"kind":"Column","parent_id":0,"children":[2],"frame":{"x":0.00,"y":0.00,"w":430.00,"h":932.00},"bg":"#0f172aff","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Showcase Root"},{"view_id":2,"kind":"Box","parent_id":1,"children":[3,11,19,15],"frame":{"x":16.00,"y":75.00,"w":398.00,"h":246.67},"bg":"#dbeafeff","border":"#94a3b8ff","border_w":1.00,"radius":12.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Profile Card"},{"view_id":3,"kind":"Row","parent_id":2,"children":[4,5,8],"frame":{"x":16.00,"y":16.00,"w":366.00,"h":48.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Header Row"},{"view_id":4,"kind":"Image","parent_id":3,"children":[],"frame":{"x":0.00,"y":0.00,"w":48.00,"h":48.00},"bg":"#cbd5e1ff","border":"#00000000","border_w":0.00,"radius":24.00,"opacity":1.00,"a11y_role":"Image","a11y_label":"User Avatar","image_source":"avatar://user-1","image_request_id":1,"image_tint":"#00000000"},{"view_id":5,"kind":"Column","parent_id":3,"children":[6,7],"frame":{"x":60.00,"y":2.67,"w":258.00,"h":42.67},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Title Column"},{"view_id":6,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":0.00,"w":258.00,"h":22.33},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Counter Title","has_shaped_text_id":true,"text":"Count: 2","text_rgba":"#f8fafcff","font_size":18.00},{"view_id":7,"kind":"Text","parent_id":5,"children":[],"frame":{"x":0.00,"y":26.33,"w":258.00,"h":16.33},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Status Subtitle","has_shaped_text_id":true,"text":"Theme: Dark | Avatar: 48x48","text_rgba":"#64748bff","font_size":13.00},{"view_id":8,"kind":"Stack","parent_id":3,"children":[9,10],"frame":{"x":330.00,"y":6.00,"w":36.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Stack"},{"view_id":9,"kind":"Box","parent_id":8,"children":[],"frame":{"x":0.00,"y":0.00,"w":36.00,"h":36.00},"bg":"#6366f1ff","border":"#00000000","border_w":0.00,"radius":18.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Badge Base"},{"view_id":10,"kind":"Box","parent_id":8,"children":[],"frame":{"x":22.00,"y":2.00,"w":12.00,"h":12.00},"bg":"#22c55eff","border":"#00000000","border_w":0.00,"radius":6.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Online Dot"},{"view_id":11,"kind":"Row","parent_id":2,"children":[12,13,14],"frame":{"x":16.00,"y":76.00,"w":366.00,"h":36.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Action Bar"},{"view_id":12,"kind":"Button","parent_id":11,"children":[],"frame":{"x":0.00,"y":0.00,"w":100.00,"h":36.00},"bg":"#2563ebff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Increment","has_shaped_text_id":true,"text":"Increment","text_rgba":"#ffffffff","font_size":16.00},{"view_id":13,"kind":"Button","parent_id":11,"children":[],"frame":{"x":108.00,"y":0.00,"w":124.00,"h":36.00},"bg":"#0f766eff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Color","has_shaped_text_id":true,"text":"Toggle Color","text_rgba":"#ffffffff","font_size":16.00},{"view_id":14,"kind":"Button","parent_id":11,"children":[],"frame":{"x":240.00,"y":0.00,"w":140.00,"h":36.00},"bg":"#475569ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Toggle Details","has_shaped_text_id":true,"text":"Toggle Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":19,"kind":"Box","parent_id":2,"children":[20,21],"frame":{"x":16.00,"y":124.00,"w":366.00,"h":79.67},"bg":"#e2e8f0ff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Group","a11y_label":"Details Panel"},{"view_id":20,"kind":"Text","parent_id":19,"children":[],"frame":{"x":10.00,"y":10.00,"w":346.00,"h":17.67},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Details Text","has_shaped_text_id":true,"text":"Details #2 (pings: 1)","text_rgba":"#0f172aff","font_size":14.00},{"view_id":21,"kind":"Button","parent_id":19,"children":[],"frame":{"x":10.00,"y":33.67,"w":346.00,"h":36.00},"bg":"#7c3aedff","border":"#00000000","border_w":0.00,"radius":8.00,"opacity":1.00,"a11y_role":"Button","a11y_label":"Ping Details","has_shaped_text_id":true,"text":"Ping Details","text_rgba":"#ffffffff","font_size":16.00},{"view_id":15,"kind":"Text","parent_id":2,"children":[],"frame":{"x":16.00,"y":215.67,"w":366.00,"h":15.00},"bg":"#00000000","border":"#00000000","border_w":0.00,"radius":0.00,"opacity":1.00,"a11y_role":"Text","a11y_label":"Footer","has_shaped_text_id":true,"text":"Footer Ready","text_rgba":"#64748bff","font_size":12.00}]},
    #|{"step_name":"dispose_clean","host_gen":2,"accepted":true,"layout_solves_delta":0,"text_measures_delta":0,"frame_ops":0,"active_views":0,"active_text_pool_entries":0,"pool_violations":0,"stale_image_events_ignored":1,"root_children":[],"views":[]}
    #|]}
  expected
}
