///|
#borrow(web_ui_dir, assets_dir, initial_bundle)
extern "C" fn c_web_server_init(
  port : Int32,
  web_ui_dir : Bytes,
  assets_dir : Bytes,
  initial_bundle : Bytes,
) -> Int32 = "basis_tool_web_server_init"

///|
extern "C" fn c_web_server_is_running() -> Int32 = "basis_tool_web_server_is_running"

///|
extern "C" fn c_web_server_poll(timeout_ms : Int32) -> Unit = "basis_tool_web_server_poll"

///|
#borrow(bundle)
extern "C" fn c_web_server_set_bundle_and_reload(bundle : Bytes) -> Unit = "basis_tool_web_server_set_bundle_and_reload"

///|
#borrow(kind)
extern "C" fn c_web_server_notify_reload_kind(kind : Bytes) -> Unit = "basis_tool_web_server_notify_reload_kind"

///|
#borrow(err_json)
extern "C" fn c_web_server_set_build_error(err_json : Bytes) -> Unit = "basis_tool_web_server_set_build_error"

///|
extern "C" fn c_web_server_shutdown() -> Unit = "basis_tool_web_server_shutdown"

///|
#borrow(msg)
extern "C" fn c_print_stdout_line(msg : Bytes) -> Unit = "basis_tool_print_stdout_line"

///|
extern "C" fn c_monotonic_ms() -> Int64 = "basis_tool_monotonic_ms"

///|
#borrow(wrapper_dir)
extern "C" fn c_spawn_moon_js_build(wrapper_dir : Bytes) -> Int32 = "basis_tool_spawn_moon_js_build"

///|
extern "C" fn c_poll_moon_js_build() -> Int32 = "basis_tool_poll_moon_js_build"

///|
#borrow(wrapper_dir)
extern "C" fn c_run_moon_js_build_sync(wrapper_dir : Bytes) -> Int32 = "basis_tool_run_moon_js_build_sync"

///|
extern "C" fn c_moon_js_build_exit_code() -> Int32 = "basis_tool_moon_js_build_exit_code"

///|
extern "C" fn c_moon_js_build_output() -> Bytes = "basis_tool_moon_js_build_output"

///|
#borrow(url)
extern "C" fn c_open_url_best_effort(url : Bytes) -> Unit = "basis_tool_open_url_best_effort"

///|
#borrow(prefix)
extern "C" fn c_mkdtemp(prefix : Bytes) -> Bytes = "basis_tool_mkdtemp"

///|
#borrow(path)
extern "C" fn c_rm_rf(path : Bytes) -> Int32 = "basis_tool_rm_rf"

///|
#borrow(path)
extern "C" fn c_fingerprint_path(path : Bytes, filter_kind : Int32) -> Bytes = "basis_tool_fingerprint_path"

///|
fn println_stdout(msg : String) -> Unit {
  c_print_stdout_line(@utf8.encode(msg))
}

///|
fn is_dir(path : String) -> Bool {
  c_path_kind(@utf8.encode(path)) == 2
}

///|
fn read_bytes_file_opt(path : String) -> Bytes? {
  let bytes = c_read_file(@utf8.encode(path))
  if c_last_errno() != 0 {
    None
  } else {
    Some(bytes)
  }
}

///|
fn fingerprint_path_str(path : String, filter_kind : Int32) -> String {
  @utf8.decode_lossy(c_fingerprint_path(@utf8.encode(path), filter_kind))
}

///|
fn fingerprint_paths_str(paths : Array[String], filter_kind : Int32) -> String {
  let buf = StringBuilder()
  for i = 0; i < paths.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(';')
    }
    buf.write_string(fingerprint_path_str(paths[i], filter_kind))
  }
  buf.to_string()
}

///|
fn mkdtemp_opt(prefix : String) -> String? {
  let raw = c_mkdtemp(@utf8.encode(prefix))
  if raw.length() == 0 {
    None
  } else {
    Some(@utf8.decode_lossy(raw))
  }
}

///|
fn rm_rf_quiet(path : String) -> Unit {
  if path.length() > 0 && path != "/" {
    let _ = c_rm_rf(@utf8.encode(path))
  }
}

///|
priv enum WebWrapperMode {
  Builtin
  Custom(custom_file~ : String, custom_fn~ : String)
  ExternalMod(ext_dir~ : String, entry_pkg~ : String, entry_fn~ : String)
}

///|
priv struct BuildDiagItem {
  file : String
  line : Int32
  column : Int32
  code : String
  message : String
}

///|
fn basename_of(path : String) -> String {
  let chars = path.to_array()
  let mut end = chars.length()
  while end > 1 && chars[end - 1] == '/' {
    end -= 1
  }
  let mut last_slash = -1
  for i = 0; i < end; i = i + 1 {
    if chars[i] == '/' {
      last_slash = i
    }
  }
  if last_slash < 0 {
    String::from_array(chars[0:end])
  } else {
    String::from_array(chars[last_slash + 1:end])
  }
}

///|
fn json_quote_single_line(s : String) -> String {
  let hex = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let out = StringBuilder()
  out.write_char('"')
  for c in s.to_array() {
    let code = c.to_int()
    if c == '"' {
      out.write_string("\\\"")
    } else if c == '\\' {
      out.write_string("\\\\")
    } else if c == '\n' {
      out.write_string("\\n")
    } else if c == '\r' {
      out.write_string("\\r")
    } else if c == '\t' {
      out.write_string("\\t")
    } else if code == 8 {
      out.write_string("\\b")
    } else if code == 12 {
      out.write_string("\\f")
    } else if code >= 0 && code < 0x20 {
      out.write_string("\\u00")
      out.write_char(hex[(code >> 4) & 15])
      out.write_char(hex[code & 15])
    } else {
      out.write_char(c)
    }
  }
  out.write_char('"')
  out.to_string()
}

///|
fn format_build_error_json(
  primary : BuildDiagItem,
  items : Array[BuildDiagItem],
  raw : String,
) -> String {
  let out = StringBuilder()
  out.write_char('{')
  out.write_string("\"file\":")
  out.write_string(json_quote_single_line(primary.file))
  out.write_string(",\"line\":")
  out.write_string(primary.line.to_string())
  out.write_string(",\"column\":")
  out.write_string(primary.column.to_string())
  out.write_string(",\"code\":")
  out.write_string(json_quote_single_line(primary.code))
  out.write_string(",\"message\":")
  out.write_string(json_quote_single_line(primary.message))
  out.write_string(",\"raw\":")
  out.write_string(json_quote_single_line(raw))
  out.write_string(",\"errors\":[")
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      out.write_char(',')
    }
    let it = items[i]
    out.write_string("{\"file\":")
    out.write_string(json_quote_single_line(it.file))
    out.write_string(",\"line\":")
    out.write_string(it.line.to_string())
    out.write_string(",\"column\":")
    out.write_string(it.column.to_string())
    out.write_string(",\"code\":")
    out.write_string(json_quote_single_line(it.code))
    out.write_string(",\"message\":")
    out.write_string(json_quote_single_line(it.message))
    out.write_char('}')
  }
  out.write_string("]}")
  out.to_string()
}

///|
fn validate_and_sync_custom_root_nonfatal(
  custom_file : String,
  fn_name : String,
  wrapper_dir : String,
) -> Result[Unit, String] {
  let display_file = basename_of(custom_file)
  if !is_valid_ident(fn_name) {
    let msg = "Invalid MoonBit function identifier: \{fn_name}"
    let item = BuildDiagItem::{
      file: display_file,
      line: 1,
      column: 1,
      code: "custom_ident",
      message: msg,
    }
    return Err(format_build_error_json(item, [item], msg))
  }
  let raw_bytes = match read_bytes_file_opt(custom_file) {
    Some(b) => b
    None => {
      let msg = "Failed to read custom root file: \{custom_file}"
      let item = BuildDiagItem::{
        file: display_file,
        line: 1,
        column: 1,
        code: "io_error",
        message: msg,
      }
      return Err(format_build_error_json(item, [item], msg))
    }
  }
  let src = @utf8.decode(raw_bytes) catch {
    _ => {
      let msg = "Invalid UTF-8 in custom root file: \{custom_file}"
      let item = BuildDiagItem::{
        file: display_file,
        line: 1,
        column: 1,
        code: "utf8_error",
        message: msg,
      }
      return Err(format_build_error_json(item, [item], msg))
    }
  }
  let lines = split_lines(src)
  let ignore_lines : Array[Int32] = []
  let cleaned_buf = StringBuilder()
  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let cleaned = strip_comments_and_strings_line(lines[idx])
    if cleaned.contains("ignore(") {
      ignore_lines.push(idx + 1)
    }
    cleaned_buf.write_string(cleaned)
    cleaned_buf.write_char('\n')
  }
  if ignore_lines.length() > 0 {
    let joined = ignore_lines.map(n => n.to_string()).join(", ")
    let msg = "Custom business root \{display_file} must have 0 non-comment ignore(: found on lines [\{joined}]"
    let items : Array[BuildDiagItem] = []
    for ln in ignore_lines {
      items.push(BuildDiagItem::{
        file: display_file,
        line: ln,
        column: 1,
        code: "forbidden_ignore",
        message: msg,
      })
    }
    return Err(format_build_error_json(items[0], items, msg))
  }
  let cleaned_src = cleaned_buf.to_string()
  if !has_pub_fn_def(cleaned_src, fn_name) {
    let msg = "Custom business root \{display_file} does not define `pub fn \{fn_name}(...)`"
    let item = BuildDiagItem::{
      file: display_file,
      line: 1,
      column: 1,
      code: "missing_entry_fn",
      message: msg,
    }
    return Err(format_build_error_json(item, [item], msg))
  }

  let custom_dir = join_path(join_path(wrapper_dir, "src"), "custom_root")
  mkdir_p(custom_dir)
  let dst_root_mbt = join_path(custom_dir, "root.mbt")
  let dst_pkg = join_path(custom_dir, "moon.pkg")
  write_text_file(dst_root_mbt, src)
  cmd_gen_custom_root_pkg(dst_root_mbt, dst_pkg)
  Ok(())
}

///|
fn render_web_entry_mbt(mode : WebWrapperMode) -> String {
  let (active_init, select_body) = match mode {
    Builtin =>
      (
        "@ui_demos.showcase_card_root",
        (
          $|  match root_kind {
          $|    0 => {
          $|      active_root.val = @ui_demos.showcase_card_root
          $|      1
          $|    }
          $|    1 => {
          $|      active_root.val = @ui_demos.list_editor_golden_root
          $|      1
          $|    }
          $|    2 => {
          $|      active_root.val = @ui_demos.list_editor_scale_50k_root
          $|      1
          $|    }
          $|    3 => {
          $|      active_root.val = @ui_demos.nav_canvas_golden_root
          $|      1
          $|    }
          $|    4 => {
          $|      active_root.val = @ui_demos.endurance_composite_root
          $|      1
          $|    }
          $|    5 => {
          $|      active_root.val = @ui_demos.media_forms_root
          $|      1
          $|    }
          $|    6 => {
          $|      active_root.val = @ui_demos.modal_sheet_interactive_root
          $|      1
          $|    }
          $|    _ => 0
          $|  }
        ),
      )
    Custom(custom_fn~, ..) =>
      (
        "@custom_root.\{custom_fn}",
        (
          $|  if root_kind == 0 {
          $|    active_root.val = @custom_root.\{custom_fn}
          $|    1
          $|  } else {
          $|    0
          $|  }
        ),
      )
    ExternalMod(entry_fn~, ..) =>
      (
        "@app_entry_pkg.\{entry_fn}",
        (
          $|  if root_kind == 0 {
          $|    active_root.val = @app_entry_pkg.\{entry_fn}
          $|    1
          $|  } else {
          $|    0
          $|  }
        ),
      )
  }
  (
    $|///|
    $|extern "js" fn js_shape(
    $|  text : String,
    $|  font_size : Double,
    $|  has_max_width : Int32,
    $|  max_width : Double,
    $|  font_weight : Int32,
    $|  text_align : Int32,
    $|  max_lines : Int32,
    $|  ellipsis : Int32,
    $|) -> Int32 =
    $|  #|(text, fontSize, hasMaxWidth, maxWidth, fontWeight, textAlign, maxLines, ellipsis) => {
    $|  #|  const h = globalThis.__BASIS_WEB_HOST__;
    $|  #|  if (!h || typeof h.shape !== "function") return 0;
    $|  #|  return h.shape(text, fontSize, hasMaxWidth, maxWidth, fontWeight, textAlign, maxLines, ellipsis) | 0;
    $|  #|}
    $|
    $|///|
    $|extern "js" fn js_metric(field : Int32) -> Double =
    $|  #|(field) => {
    $|  #|  const h = globalThis.__BASIS_WEB_HOST__;
    $|  #|  if (!h || typeof h.metric !== "function") return 0.0;
    $|  #|  return +h.metric(field);
    $|  #|}
    $|
    $|///|
    $|extern "js" fn js_line_count() -> Int32 =
    $|  #|() => {
    $|  #|  const h = globalThis.__BASIS_WEB_HOST__;
    $|  #|  if (!h || typeof h.lineCount !== "function") return 0;
    $|  #|  return h.lineCount() | 0;
    $|  #|}
    $|
    $|///|
    $|extern "js" fn js_retire(shaped_text_id : Int32) -> Unit =
    $|  #|(shapedTextId) => {
    $|  #|  const h = globalThis.__BASIS_WEB_HOST__;
    $|  #|  if (h && typeof h.retire === "function") {
    $|  #|    h.retire(shapedTextId | 0);
    $|  #|  }
    $|  #|}
    $|
    $|///|
    $|extern "js" fn js_submit_frame(frame : Bytes, length : Int32) -> Int32 =
    $|  #|(frame, length) => {
    $|  #|  const h = globalThis.__BASIS_WEB_HOST__;
    $|  #|  if (!h || typeof h.submit !== "function") return 0;
    $|  #|  const u8 = frame instanceof Uint8Array
    $|  #|    ? frame
    $|  #|    : new Uint8Array(frame.buffer, frame.byteOffset, frame.byteLength);
    $|  #|  return h.submit(u8, length | 0) ? 1 : 0;
    $|  #|}
    $|
    $|///|
    $|extern "js" fn js_request_frame(instance : Int32) -> Unit =
    $|  #|(instance) => {
    $|  #|  const fn = globalThis.__BASIS_INTERNAL_SCHEDULE_WAKE__;
    $|  #|  if (typeof fn === "function") {
    $|  #|    fn(instance | 0);
    $|  #|  }
    $|  #|}
    $|
    $|///|
    $|extern "js" fn js_unregister_wake(instance : Int32) -> Unit =
    $|  #|(instance) => {
    $|  #|  const fn = globalThis.__BASIS_INTERNAL_CANCEL_WAKE__;
    $|  #|  if (typeof fn === "function") {
    $|  #|    fn(instance | 0);
    $|  #|  }
    $|  #|}
    $|
    $|///|
    $|extern "js" fn js_install_bridge(
    $|  select_root_fn : (Int32) -> Int32,
    $|  mount_fn : (
    $|    Int32,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Int32,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Double,
    $|  ) -> Int32,
    $|  flush_fn : (Int32) -> Int32,
    $|  enqueue_event_fn : (Int32, Bytes, Int32) -> Int32,
    $|  canvas_pointer_fn : (Int32, Int32, Int32, Int32, Int32, Double, Double) -> Int32,
    $|  reconnect_fn : (
    $|    Int32,
    $|    Int32,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Int32,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Double,
    $|    Double,
    $|  ) -> Int32,
    $|  dispose_fn : (Int32) -> Int32,
    $|  stat_fn : (Int32, Int32) -> Int32,
    $|) -> Unit =
    $|  #|(selectRootFn, mountFn, flushFn, enqueueEventFn, canvasPointerFn, reconnectFn, disposeFn, statFn) => {
    $|  #|  const wakeState = new Map();
    $|  #|  const normalizeDarkMode = (v) => {
    $|  #|    if (typeof v === "boolean") return v ? 1 : 0;
    $|  #|    if (typeof v === "number" && Number.isInteger(v) && (v === 0 || v === 1)) return v;
    $|  #|    return -1;
    $|  #|  };
    $|  #|  const toInt32Strict = (v) => {
    $|  #|    if (typeof v !== "number" || !Number.isInteger(v) || v < -2147483648 || v > 2147483647) {
    $|  #|      return null;
    $|  #|    }
    $|  #|    return v | 0;
    $|  #|  };
    $|  #|  const bridge = {
    $|  #|    selectRoot(rootKind) {
    $|  #|      const k = toInt32Strict(rootKind);
    $|  #|      if (k === null) return 0;
    $|  #|      return selectRootFn(k) | 0;
    $|  #|    },
    $|  #|    mount(
    $|  #|      hostGen,
    $|  #|      width,
    $|  #|      height,
    $|  #|      scale,
    $|  #|      darkMode,
    $|  #|      safeTop = 0.0,
    $|  #|      safeLeft = 0.0,
    $|  #|      safeBottom = 0.0,
    $|  #|      safeRight = 0.0,
    $|  #|      keyboardInset = 0.0,
    $|  #|      fontScale = 1.0
    $|  #|    ) {
    $|  #|      const gen = toInt32Strict(hostGen);
    $|  #|      const dm = normalizeDarkMode(darkMode);
    $|  #|      if (gen === null || dm < 0) return 0;
    $|  #|      return mountFn(
    $|  #|        gen,
    $|  #|        +width,
    $|  #|        +height,
    $|  #|        +scale,
    $|  #|        dm,
    $|  #|        +safeTop,
    $|  #|        +safeLeft,
    $|  #|        +safeBottom,
    $|  #|        +safeRight,
    $|  #|        +keyboardInset,
    $|  #|        +fontScale
    $|  #|      ) | 0;
    $|  #|    },
    $|  #|    flush(instance) {
    $|  #|      const inst = toInt32Strict(instance);
    $|  #|      if (inst === null) return 0;
    $|  #|      const st = wakeState.get(inst);
    $|  #|      if (st && st.scheduled) {
    $|  #|        st.scheduled = false;
    $|  #|        if (st.useTimeout) {
    $|  #|          clearTimeout(st.id);
    $|  #|        } else if (typeof globalThis.cancelAnimationFrame === "function") {
    $|  #|          globalThis.cancelAnimationFrame(st.id);
    $|  #|        }
    $|  #|        st.id = 0;
    $|  #|      }
    $|  #|      return flushFn(inst) | 0;
    $|  #|    },
    $|  #|    enqueueEvent(instance, eventBuf, length) {
    $|  #|      const inst = toInt32Strict(instance);
    $|  #|      if (inst === null) return 0;
    $|  #|      let u8 = null;
    $|  #|      if (eventBuf instanceof Uint8Array) {
    $|  #|        u8 = eventBuf.constructor === Uint8Array
    $|  #|          ? eventBuf
    $|  #|          : new Uint8Array(eventBuf.buffer, eventBuf.byteOffset, eventBuf.byteLength);
    $|  #|      } else if (ArrayBuffer.isView(eventBuf)) {
    $|  #|        u8 = new Uint8Array(eventBuf.buffer, eventBuf.byteOffset, eventBuf.byteLength);
    $|  #|      } else if (eventBuf instanceof ArrayBuffer) {
    $|  #|        u8 = new Uint8Array(eventBuf);
    $|  #|      } else {
    $|  #|        return 0;
    $|  #|      }
    $|  #|      const expectedLen = length === undefined ? u8.byteLength : toInt32Strict(length);
    $|  #|      if (expectedLen === null || expectedLen !== u8.byteLength) {
    $|  #|        return 0;
    $|  #|      }
    $|  #|      return enqueueEventFn(inst, u8, expectedLen) | 0;
    $|  #|    },
    $|  #|    canvasPointer(instance, hostGen, viewId, pointerId, kind, x, y) {
    $|  #|      const inst = toInt32Strict(instance);
    $|  #|      const gen = toInt32Strict(hostGen);
    $|  #|      const vid = toInt32Strict(viewId);
    $|  #|      const pid = toInt32Strict(pointerId);
    $|  #|      const k = toInt32Strict(kind);
    $|  #|      if (inst === null || gen === null || vid === null || pid === null || k === null) {
    $|  #|        return -1;
    $|  #|      }
    $|  #|      return canvasPointerFn(inst, gen, vid, pid, k, +x, +y) | 0;
    $|  #|    },
    $|  #|    reconnect(
    $|  #|      instance,
    $|  #|      newHostGen,
    $|  #|      width,
    $|  #|      height,
    $|  #|      scale,
    $|  #|      darkMode,
    $|  #|      safeTop = 0.0,
    $|  #|      safeLeft = 0.0,
    $|  #|      safeBottom = 0.0,
    $|  #|      safeRight = 0.0,
    $|  #|      keyboardInset = 0.0,
    $|  #|      fontScale = 1.0
    $|  #|    ) {
    $|  #|      const inst = toInt32Strict(instance);
    $|  #|      const gen = toInt32Strict(newHostGen);
    $|  #|      const dm = normalizeDarkMode(darkMode);
    $|  #|      if (inst === null || gen === null || dm < 0) return 0;
    $|  #|      return reconnectFn(
    $|  #|        inst,
    $|  #|        gen,
    $|  #|        +width,
    $|  #|        +height,
    $|  #|        +scale,
    $|  #|        dm,
    $|  #|        +safeTop,
    $|  #|        +safeLeft,
    $|  #|        +safeBottom,
    $|  #|        +safeRight,
    $|  #|        +keyboardInset,
    $|  #|        +fontScale
    $|  #|      ) | 0;
    $|  #|    },
    $|  #|    dispose(instance) {
    $|  #|      const inst = toInt32Strict(instance);
    $|  #|      if (inst === null) return 0;
    $|  #|      return disposeFn(inst) | 0;
    $|  #|    },
    $|  #|    stat(instance, field) {
    $|  #|      const inst = toInt32Strict(instance);
    $|  #|      const f = toInt32Strict(field);
    $|  #|      if (inst === null || f === null) return -1;
    $|  #|      return statFn(inst, f) | 0;
    $|  #|    }
    $|  #|  };
    $|  #|  globalThis.__BASIS_INTERNAL_SCHEDULE_WAKE__ = (instance) => {
    $|  #|    const h = globalThis.__BASIS_WEB_HOST__;
    $|  #|    if (h && typeof h.requestFrame === "function") {
    $|  #|      return h.requestFrame(instance) | 0;
    $|  #|    }
    $|  #|    let st = wakeState.get(instance);
    $|  #|    if (!st) {
    $|  #|      st = { scheduled: false, id: 0, useTimeout: false };
    $|  #|      wakeState.set(instance, st);
    $|  #|    }
    $|  #|    if (st.scheduled) return 1;
    $|  #|    st.scheduled = true;
    $|  #|    const raf = typeof globalThis.requestAnimationFrame === "function"
    $|  #|      ? globalThis.requestAnimationFrame
    $|  #|      : null;
    $|  #|    if (raf) {
    $|  #|      st.useTimeout = false;
    $|  #|      st.id = raf(() => {
    $|  #|        if (!st.scheduled) return;
    $|  #|        st.scheduled = false;
    $|  #|        st.id = 0;
    $|  #|        bridge.flush(instance);
    $|  #|      });
    $|  #|    } else {
    $|  #|      st.useTimeout = true;
    $|  #|      st.id = setTimeout(() => {
    $|  #|        if (!st.scheduled) return;
    $|  #|        st.scheduled = false;
    $|  #|        st.id = 0;
    $|  #|        bridge.flush(instance);
    $|  #|      }, 0);
    $|  #|    }
    $|  #|    return 1;
    $|  #|  };
    $|  #|  globalThis.__BASIS_INTERNAL_CANCEL_WAKE__ = (instance) => {
    $|  #|    const st = wakeState.get(instance);
    $|  #|    if (st) {
    $|  #|      if (st.scheduled) {
    $|  #|        st.scheduled = false;
    $|  #|        if (st.useTimeout) {
    $|  #|          clearTimeout(st.id);
    $|  #|        } else if (typeof globalThis.cancelAnimationFrame === "function") {
    $|  #|          globalThis.cancelAnimationFrame(st.id);
    $|  #|        }
    $|  #|      }
    $|  #|      wakeState.delete(instance);
    $|  #|    }
    $|  #|    const h = globalThis.__BASIS_WEB_HOST__;
    $|  #|    if (h && typeof h.unregisterWake === "function") {
    $|  #|      h.unregisterWake(instance);
    $|  #|    }
    $|  #|  };
    $|  #|  globalThis.__BASIS_UI_BRIDGE__ = bridge;
    $|  #|  globalThis.selectRoot = bridge.selectRoot;
    $|  #|  globalThis.mount = bridge.mount;
    $|  #|  globalThis.flush = bridge.flush;
    $|  #|  globalThis.enqueueEvent = bridge.enqueueEvent;
    $|  #|  globalThis.canvasPointer = bridge.canvasPointer;
    $|  #|  globalThis.reconnect = bridge.reconnect;
    $|  #|  globalThis.dispose = bridge.dispose;
    $|  #|  globalThis.stat = bridge.stat;
    $|  #|}
    $|
    $|///|
    $|priv struct WebTextMeasurer {
    $|  mut failed : Bool
    $|}
    $|
    $|///|
    $|impl @layout.TextMeasurer for WebTextMeasurer with fn measure(
    $|  self,
    $|  text,
    $|  style,
    $|  avail_w,
    $|  _,
    $|) {
    $|  let (has_max_w, max_w) = match avail_w.into_option() {
    $|    Some(w) => (1, w)
    $|    None => (0, 0.0)
    $|  }
    $|  let font_weight = style.font_weight().value()
    $|  let max_lines = match style.max_lines() {
    $|    Some(m) if m > 0 => m
    $|    _ => 0
    $|  }
    $|  let (_, text_align, ell_bool) = @ui_wire.decode_text_layout_meta(
    $|    style.font_family(),
    $|  )
    $|  let ellipsis = if ell_bool { 1 } else { 0 }
    $|  let id = js_shape(
    $|    text,
    $|    style.font_size(),
    $|    has_max_w,
    $|    max_w,
    $|    font_weight,
    $|    text_align,
    $|    max_lines,
    $|    ellipsis,
    $|  )
    $|  if id <= 0 {
    $|    self.failed = true
    $|  }
    $|  @layout.TextMeasureResult::new(
    $|    size=@layout.Size::new(js_metric(0), js_metric(1)),
    $|    first_baseline=js_metric(2),
    $|    last_baseline=js_metric(3),
    $|    line_count=js_line_count(),
    $|    shaped_text_id=if id > 0 {
    $|      @layout.ShapedTextId::from_pool_index(id)
    $|    } else {
    $|      @layout.ShapedTextId::none()
    $|    },
    $|  )
    $|}
    $|
    $|///|
    $|impl @layout.TextMeasurer for WebTextMeasurer with fn release(_, id) {
    $|  match id.to_pool_index() {
    $|    Some(pool_id) => js_retire(pool_id)
    $|    None => js_retire(0)
    $|  }
    $|}
    $|
    $|///|
    $|fn is_valid_non_neg_double(v : Double) -> Bool {
    $|  !v.is_nan() && !v.is_inf() && v >= 0.0
    $|}
    $|
    $|///|
    $|fn is_valid_pos_double(v : Double) -> Bool {
    $|  !v.is_nan() && !v.is_inf() && v > 0.0
    $|}
    $|
    $|///|
    $|let active_root : Ref[(@ui.ViewCtx) -> Unit] = Ref(\{active_init})
    $|
    $|///|
    $|let instances : Map[Int32, @ui.UiApp] = Map([])
    $|
    $|///|
    $|let next_instance_id : Ref[Int32] = Ref(1)
    $|
    $|///|
    $|fn bridge_select_root(root_kind : Int32) -> Int32 {
    $|\{select_body}
    $|}
    $|
    $|///|
    $|fn bridge_mount(
    $|  host_gen : Int32,
    $|  width : Double,
    $|  height : Double,
    $|  scale : Double,
    $|  dark_mode : Int32,
    $|  safe_top : Double,
    $|  safe_left : Double,
    $|  safe_bottom : Double,
    $|  safe_right : Double,
    $|  keyboard_inset : Double,
    $|  font_scale : Double,
    $|) -> Int32 {
    $|  guard (dark_mode == 0 || dark_mode == 1) &&
    $|    is_valid_non_neg_double(safe_top) &&
    $|    is_valid_non_neg_double(safe_left) &&
    $|    is_valid_non_neg_double(safe_bottom) &&
    $|    is_valid_non_neg_double(safe_right) &&
    $|    is_valid_non_neg_double(keyboard_inset) &&
    $|    is_valid_pos_double(font_scale) else {
    $|    return 0
    $|  }
    $|  let safe_area = @ui.SafeAreaInsets::new(
    $|    top=safe_top,
    $|    left=safe_left,
    $|    bottom=safe_bottom,
    $|    right=safe_right,
    $|  )
    $|  guard @ui.UiApp::mount(
    $|      active_root.val,
    $|      host_gen~,
    $|      width~,
    $|      height~,
    $|      scale~,
    $|      dark_mode=dark_mode == 1,
    $|      safe_area~,
    $|      keyboard_inset~,
    $|      font_scale~,
    $|    )
    $|    is Some(app) else {
    $|    return 0
    $|  }
    $|  let mut id = next_instance_id.val
    $|  if id <= 0 {
    $|    id = 1
    $|  }
    $|  while instances.contains(id) {
    $|    id = if id == 2147483647 { 1 } else { id + 1 }
    $|  }
    $|  next_instance_id.val = if id == 2147483647 { 1 } else { id + 1 }
    $|  instances[id] = app
    $|  app.set_wake_handler(Some(() => js_request_frame(id)))
    $|  id
    $|}
    $|
    $|///|
    $|fn bridge_enqueue_event(
    $|  instance : Int32,
    $|  event : Bytes,
    $|  length : Int32,
    $|) -> Int32 {
    $|  guard instances.get(instance) is Some(app) else { return 0 }
    $|  if length == event.length() && app.enqueue_event_bytes(event) {
    $|    1
    $|  } else {
    $|    0
    $|  }
    $|}
    $|
    $|///|
    $|fn bridge_canvas_pointer(
    $|  instance : Int32,
    $|  host_gen : Int32,
    $|  view_id : Int32,
    $|  pointer_id : Int32,
    $|  kind : Int32,
    $|  x : Double,
    $|  y : Double,
    $|) -> Int32 {
    $|  guard instances.get(instance) is Some(app) else { return -1 }
    $|  guard @ui.CanvasPointerKind::from_code(kind) is Some(pointer_kind) else {
    $|    return -1
    $|  }
    $|  app.canvas_pointer(
    $|    host_gen,
    $|    @ui.ViewHandle::from_id(view_id),
    $|    pointer_id,
    $|    pointer_kind,
    $|    x,
    $|    y,
    $|  )
    $|}
    $|
    $|///|
    $|fn bridge_flush(instance : Int32) -> Int32 {
    $|  guard instances.get(instance) is Some(app) else { return 0 }
    $|  let measurer = WebTextMeasurer::{ failed: false }
    $|  let ok = app.flush(measurer, bytes => {
    $|    !measurer.failed && js_submit_frame(bytes, bytes.length()) == 1
    $|  })
    $|  if ok && !measurer.failed {
    $|    1
    $|  } else {
    $|    0
    $|  }
    $|}
    $|
    $|///|
    $|fn bridge_reconnect(
    $|  instance : Int32,
    $|  new_host_gen : Int32,
    $|  width : Double,
    $|  height : Double,
    $|  scale : Double,
    $|  dark_mode : Int32,
    $|  safe_top : Double,
    $|  safe_left : Double,
    $|  safe_bottom : Double,
    $|  safe_right : Double,
    $|  keyboard_inset : Double,
    $|  font_scale : Double,
    $|) -> Int32 {
    $|  guard instances.get(instance) is Some(app) else { return 0 }
    $|  guard (dark_mode == 0 || dark_mode == 1) &&
    $|    is_valid_non_neg_double(safe_top) &&
    $|    is_valid_non_neg_double(safe_left) &&
    $|    is_valid_non_neg_double(safe_bottom) &&
    $|    is_valid_non_neg_double(safe_right) &&
    $|    is_valid_non_neg_double(keyboard_inset) &&
    $|    is_valid_pos_double(font_scale) else {
    $|    return 0
    $|  }
    $|  let safe_area = @ui.SafeAreaInsets::new(
    $|    top=safe_top,
    $|    left=safe_left,
    $|    bottom=safe_bottom,
    $|    right=safe_right,
    $|  )
    $|  let measurer = WebTextMeasurer::{ failed: false }
    $|  if app.reconnect(
    $|      new_host_gen,
    $|      width,
    $|      height,
    $|      scale,
    $|      measurer,
    $|      dark_mode=dark_mode == 1,
    $|      safe_area~,
    $|      keyboard_inset~,
    $|      font_scale~,
    $|    ) &&
    $|    !measurer.failed {
    $|    1
    $|  } else {
    $|    0
    $|  }
    $|}
    $|
    $|///|
    $|fn bridge_dispose(instance : Int32) -> Int32 {
    $|  guard instances.get(instance) is Some(app) else { return 0 }
    $|  instances.remove(instance)
    $|  app.set_wake_handler(None)
    $|  js_unregister_wake(instance)
    $|  let measurer = WebTextMeasurer::{ failed: false }
    $|  let ok = app.dispose(measurer) &&
    $|    !measurer.failed &&
    $|    app.is_clean() &&
    $|    app.is_strictly_clean() &&
    $|    app.active_view_count() == 0 &&
    $|    app.active_canvas_count() == 0 &&
    $|    app.active_nav_overlay_count() == 0 &&
    $|    app.active_callback_slot_count() == 0 &&
    $|    app.active_registered_image_count() == 0
    $|  if ok {
    $|    1
    $|  } else {
    $|    0
    $|  }
    $|}
    $|
    $|///|
    $|fn bridge_stat(instance : Int32, field : Int32) -> Int32 {
    $|  guard instances.get(instance) is Some(app) else { return -1 }
    $|  let s = app.stats()
    $|  match field {
    $|    0 => s.layout_solves
    $|    1 => s.text_measures
    $|    2 => s.layout_cache_hits
    $|    3 => s.submitted_frames
    $|    4 => s.rejected_frames
    $|    5 => s.emitted_ops
    $|    6 => s.emitted_bytes
    $|    7 => s.last_frame_ops
    $|    8 => s.last_frame_layout_solves
    $|    9 => s.last_frame_text_measures
    $|    10 => s.stale_image_events_ignored
    $|    11 => s.reconnect_count
    $|    12 => app.active_view_count()
    $|    13 => app.active_callback_slot_count()
    $|    14 => app.host_gen()
    $|    15 => app.confirmed_base_seq()
    $|    16 => if app.is_clean() { 1 } else { 0 }
    $|    17 => app.runtime_diagnostics().active_scopes
    $|    18 => app.layout_diagnostics().active_nodes
    $|    19 => app.active_virtual_list_mounted_rows()
    $|    20 => app.active_virtual_list_pinned_rows()
    $|    21 => app.active_virtual_list_departing_rows()
    $|    22 => app.peak_virtual_list_mounted_rows()
    $|    23 => app.peak_virtual_list_layout_nodes()
    $|    24 => app.stale_text_writes_ignored()
    $|    25 => if app.is_strictly_clean() { 1 } else { 0 }
    $|    26 => app.active_canvas_count()
    $|    27 => app.active_nav_overlay_count()
    $|    28 => app.active_registered_image_count()
    $|    _ => -1
    $|  }
    $|}
    $|
    $|///|
    $|fn main {
    $|  js_install_bridge(
    $|    bridge_select_root,
    $|    bridge_mount,
    $|    bridge_flush,
    $|    bridge_enqueue_event,
    $|    bridge_canvas_pointer,
    $|    bridge_reconnect,
    $|    bridge_dispose,
    $|    bridge_stat,
    $|  )
    $|}
    $|
  )
}

///|
fn resolve_four_upstream_deps(basis_root : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for dep_name in ["delta", "layout", "locus", "headless"] {
    let dep_raw = join_path(join_path(basis_root, ".deps"), dep_name)
    let dep = realpath_opt(dep_raw).unwrap_or(dep_raw)
    let dep_mod_path = join_path(dep, "moon.mod")
    if !is_file(dep_mod_path) {
      die(
        "Missing upstream dependency \{dep_name} at \{dep}; run bash scripts/ensure-deps.sh",
      )
    }
    let dep_mod_text = read_text_file_strict(dep_mod_path)
    let mod_name = read_mod_field(dep_mod_text, "name").unwrap_or(
      "fluxionlab/\{dep_name}",
    )
    let mod_ver = read_mod_field(dep_mod_text, "version").unwrap_or("0.1.0")
    out.push((dep, "\{mod_name}@\{mod_ver}"))
  }
  out
}

///|
fn generate_web_wrapper(
  basis_root_raw : String,
  wrapper_dir_raw : String,
  mode : WebWrapperMode,
) -> (String, Array[String]) {
  let basis_root = match realpath_opt(basis_root_raw) {
    Some(p) => p
    None => die("Missing basis root: \{basis_root_raw}")
  }
  mkdir_p(wrapper_dir_raw)
  let wrapper_dir = match realpath_opt(wrapper_dir_raw) {
    Some(p) => p
    None => die("Missing wrapper dir: \{wrapper_dir_raw}")
  }
  if is_path_within(wrapper_dir, join_path(basis_root, "src")) {
    die("Wrapper dir must not lie inside basis/src: \{wrapper_dir}")
  }

  let basis_mod_text = read_text_file_strict(join_path(basis_root, "moon.mod"))
  let basis_name = read_mod_field(basis_mod_text, "name").unwrap_or(
    "fluxionlab/basis",
  )
  let basis_version = read_mod_field(basis_mod_text, "version").unwrap_or(
    "0.1.0",
  )
  let deps = resolve_four_upstream_deps(basis_root)
  let dep_paths : Array[String] = []
  let dep_specs : Array[String] = []
  for pair in deps {
    dep_paths.push(pair.0)
    dep_specs.push(pair.1)
  }

  let ordered_members : Array[String] = ["."]
  let seen_paths : @hashset.HashSet[String] = @hashset.HashSet([])
  seen_paths.insert(wrapper_dir)

  let mod_imports : Array[String] = ["\{basis_name}@\{basis_version}"]
  let entry_imports : Array[String] = [
    moon_quote("\{basis_name}/ui"),
    moon_quote("\{basis_name}/ui_wire"),
    "\"fluxionlab/layout\"",
  ]

  let watch_source_roots : Array[String] = []

  match mode {
    Builtin => {
      for spec in dep_specs {
        if spec.has_prefix("fluxionlab/layout@") {
          mod_imports.push(spec)
        }
      }
      entry_imports.push(moon_quote("\{basis_name}/ui_demos"))
      if !seen_paths.contains(basis_root) {
        seen_paths.insert(basis_root)
        ordered_members.push(basis_root)
      }
      for d in dep_paths {
        if !seen_paths.contains(d) {
          seen_paths.insert(d)
          ordered_members.push(d)
        }
      }
      watch_source_roots.push(join_path(basis_root, "src"))
    }
    Custom(custom_file~, custom_fn~) => {
      let resolved_custom = match realpath_opt(custom_file) {
        Some(p) => p
        None => die("Missing custom root source: \{custom_file}")
      }
      cmd_validate_custom_root(resolved_custom, custom_fn)
      for spec in dep_specs {
        mod_imports.push(spec)
      }
      let custom_dir = join_path(join_path(wrapper_dir, "src"), "custom_root")
      mkdir_p(custom_dir)
      let dst_root_mbt = join_path(custom_dir, "root.mbt")
      let dst_pkg = join_path(custom_dir, "moon.pkg")
      write_text_file(dst_root_mbt, read_text_file_strict(resolved_custom))
      cmd_gen_custom_root_pkg(dst_root_mbt, dst_pkg)
      entry_imports.push("\"basis_bridge/web_entry/custom_root\"")
      if !seen_paths.contains(basis_root) {
        seen_paths.insert(basis_root)
        ordered_members.push(basis_root)
      }
      for d in dep_paths {
        if !seen_paths.contains(d) {
          seen_paths.insert(d)
          ordered_members.push(d)
        }
      }
      watch_source_roots.push(resolved_custom)
    }
    ExternalMod(ext_dir~, entry_pkg~, entry_fn~) => {
      let resolved_ext = match realpath_opt(ext_dir) {
        Some(p) => p
        None => die("Missing external module dir: \{ext_dir}")
      }
      if is_path_within(wrapper_dir, resolved_ext) {
        die(
          "Wrapper dir must lie outside external module directory: \{wrapper_dir}",
        )
      }
      let clean_entry_pkg = trim_ascii(entry_pkg)
      let clean_entry_fn = trim_ascii(entry_fn)
      if !is_valid_ident(clean_entry_fn) {
        die("Invalid MoonBit entry function identifier: \{clean_entry_fn}")
      }
      if !is_valid_entry_pkg(clean_entry_pkg) {
        die("Invalid --entry-pkg value: '\{clean_entry_pkg}'")
      }
      let ext_mod_path = join_path(resolved_ext, "moon.mod")
      if !is_file(ext_mod_path) {
        die("External module directory must contain moon.mod: \{resolved_ext}")
      }
      let ext_mod_text = read_text_file_strict(ext_mod_path)
      let ext_name = match read_mod_field(ext_mod_text, "name") {
        Some(n) => n
        None => die("Missing `name = \"...\"` in \{ext_mod_path}")
      }
      let ext_version = read_mod_field(ext_mod_text, "version").unwrap_or(
        "0.1.0",
      )
      let ext_source = read_mod_field(ext_mod_text, "source").unwrap_or(".")
      let src_root = match realpath_opt(join_path(resolved_ext, ext_source)) {
        Some(p) => p
        None => die("Missing external module source directory: \{ext_source}")
      }
      let (full_entry_pkg, pkg_dir_cand) = if clean_entry_pkg == ext_name {
        (ext_name, src_root)
      } else if clean_entry_pkg.has_prefix(ext_name + "/") {
        let rel = clean_entry_pkg[ext_name.length() + 1:].to_owned()
        (clean_entry_pkg, join_path(src_root, rel))
      } else {
        let cand = join_path(src_root, clean_entry_pkg)
        if is_file(join_path(cand, "moon.pkg")) ||
          is_file(join_path(cand, "moon.pkg.json")) {
          (ext_name + "/" + clean_entry_pkg, cand)
        } else {
          die(
            "Entry package '\{clean_entry_pkg}' not found under module '\{ext_name}' (checked \{cand})",
          )
        }
      }
      let pkg_dir = match realpath_opt(pkg_dir_cand) {
        Some(p) => p
        None => die("Entry package directory does not exist: \{pkg_dir_cand}")
      }
      if !is_path_within(pkg_dir, resolved_ext) {
        die("Entry package path escapes external module root: \{pkg_dir}")
      }
      if !is_file(join_path(pkg_dir, "moon.pkg")) &&
        !is_file(join_path(pkg_dir, "moon.pkg.json")) {
        die("Missing moon.pkg in resolved entry package directory: \{pkg_dir}")
      }

      for spec in dep_specs {
        if spec.has_prefix("fluxionlab/layout@") {
          mod_imports.push(spec)
        }
      }
      mod_imports.push("\{ext_name}@\{ext_version}")
      entry_imports.push("\{moon_quote(full_entry_pkg)} @app_entry_pkg")

      let extra_members : Array[String] = []
      let ext_work_path = join_path(resolved_ext, "moon.work")
      if is_file(ext_work_path) {
        let work_text = read_text_file_strict(ext_work_path)
        for item in parse_work_members(work_text) {
          match realpath_opt(join_path(resolved_ext, item)) {
            Some(resolved_member) =>
              if is_file(join_path(resolved_member, "moon.mod")) {
                extra_members.push(resolved_member)
              }
            None => ()
          }
        }
      }
      let all_candidates : Array[String] = [resolved_ext]
      for m in extra_members {
        all_candidates.push(m)
      }
      all_candidates.push(basis_root)
      for d in dep_paths {
        all_candidates.push(d)
      }
      for cand in all_candidates {
        if !seen_paths.contains(cand) {
          seen_paths.insert(cand)
          ordered_members.push(cand)
        }
      }
      watch_source_roots.push(resolved_ext)
      for m in extra_members {
        if !is_path_within(m, resolved_ext) {
          watch_source_roots.push(m)
        }
      }
    }
  }

  let mod_buf = StringBuilder()
  mod_buf.write_string("name = \"basis_bridge/web_entry\"\n")
  mod_buf.write_string("version = \"0.1.0\"\n")
  mod_buf.write_string("source = \"src\"\n")
  mod_buf.write_string("preferred_target = \"js\"\n\n")
  mod_buf.write_string("import {\n")
  for spec in mod_imports {
    mod_buf.write_string("  \{moon_quote(spec)},\n")
  }
  mod_buf.write_string("}\n")
  write_text_file(join_path(wrapper_dir, "moon.mod"), mod_buf.to_string())

  let work_buf = StringBuilder()
  work_buf.write_string("members = [\n")
  for m in ordered_members {
    work_buf.write_string("  \{moon_quote(m)},\n")
  }
  work_buf.write_string("]\n")
  write_text_file(join_path(wrapper_dir, "moon.work"), work_buf.to_string())

  let entry_dir = join_path(join_path(wrapper_dir, "src"), "entry")
  mkdir_p(entry_dir)
  entry_imports.sort()
  let pkg_buf = StringBuilder()
  pkg_buf.write_string("import {\n")
  for imp in entry_imports {
    pkg_buf.write_string("  \{imp},\n")
  }
  pkg_buf.write_string("}\n\n")
  pkg_buf.write_string("supported_targets = \"js\"\n\n")
  pkg_buf.write_string("pkgtype(kind: \"executable\")\n")
  write_text_file(join_path(entry_dir, "moon.pkg"), pkg_buf.to_string())

  write_text_file(join_path(entry_dir, "entry.mbt"), render_web_entry_mbt(mode))
  (wrapper_dir, watch_source_roots)
}

///|
fn gen_web_wrapper_usage() -> String {
  "Usage:\n" +
  "  basis_tool gen-web-wrapper <basis_root> <wrapper_dir>\n" +
  "  basis_tool gen-web-wrapper <basis_root> <wrapper_dir> --custom <mbt-file> <fn-name>\n" +
  "  basis_tool gen-web-wrapper <basis_root> <wrapper_dir> --external-mod <dir> --entry-pkg <pkg> --entry-fn <fn>"
}

///|
fn cmd_gen_web_wrapper_cli(args : Array[String]) -> Unit {
  let mut basis_root = ""
  let mut wrapper_dir = ""
  let mut custom_file = ""
  let mut custom_fn = ""
  let mut external_mod = ""
  let mut entry_pkg = ""
  let mut entry_fn = ""
  let positionals : Array[String] = []

  let mut i = 2
  while i < args.length() {
    let arg = args[i]
    match arg {
      "--basis-root" => {
        if i + 1 >= args.length() {
          die(gen_web_wrapper_usage(), code=2)
        }
        basis_root = args[i + 1]
        i += 2
      }
      "--out" | "--wrapper-dir" => {
        if i + 1 >= args.length() {
          die(gen_web_wrapper_usage(), code=2)
        }
        wrapper_dir = args[i + 1]
        i += 2
      }
      "--custom" => {
        if i + 2 >= args.length() {
          die(gen_web_wrapper_usage(), code=2)
        }
        custom_file = args[i + 1]
        custom_fn = args[i + 2]
        i += 3
      }
      "--external-mod" => {
        if i + 1 >= args.length() {
          die(gen_web_wrapper_usage(), code=2)
        }
        external_mod = args[i + 1]
        i += 2
      }
      "--entry-pkg" => {
        if i + 1 >= args.length() {
          die(gen_web_wrapper_usage(), code=2)
        }
        entry_pkg = args[i + 1]
        i += 2
      }
      "--entry-fn" => {
        if i + 1 >= args.length() {
          die(gen_web_wrapper_usage(), code=2)
        }
        entry_fn = args[i + 1]
        i += 2
      }
      _ =>
        if arg.has_prefix("--") {
          die(gen_web_wrapper_usage(), code=2)
        } else {
          positionals.push(arg)
          i += 1
        }
    }
  }

  if basis_root.length() == 0 && positionals.length() >= 1 {
    basis_root = positionals[0]
  }
  if wrapper_dir.length() == 0 && positionals.length() >= 2 {
    wrapper_dir = positionals[1]
  }
  if positionals.length() > 2 ||
    basis_root.length() == 0 ||
    wrapper_dir.length() == 0 {
    die(gen_web_wrapper_usage(), code=2)
  }

  if custom_file.length() > 0 &&
    (
      external_mod.length() > 0 ||
      entry_pkg.length() > 0 ||
      entry_fn.length() > 0
    ) {
    die(
      "Cannot combine --custom with --external-mod/--entry-pkg/--entry-fn",
      code=2,
    )
  }
  let mode = if custom_file.length() > 0 {
    if custom_fn.length() == 0 {
      die(gen_web_wrapper_usage(), code=2)
    }
    WebWrapperMode::Custom(custom_file~, custom_fn~)
  } else if external_mod.length() > 0 {
    if entry_pkg.length() == 0 || entry_fn.length() == 0 {
      die(
        "--external-mod requires both --entry-pkg <pkg> and --entry-fn <fn>",
        code=2,
      )
    }
    WebWrapperMode::ExternalMod(ext_dir=external_mod, entry_pkg~, entry_fn~)
  } else if entry_pkg.length() > 0 || entry_fn.length() > 0 {
    die("--entry-pkg and --entry-fn require --external-mod <dir>", code=2)
  } else {
    WebWrapperMode::Builtin
  }

  let _ = generate_web_wrapper(basis_root, wrapper_dir, mode)
}

///|
/// Wraps a compiled MoonBit JS bundle in an IIFE so repeated same-realm
/// script evaluations never collide on top-level declarations (`$PanicError`).
fn wrap_bundle_iife(raw : Bytes) -> Bytes {
  let prefix = @utf8.encode("(() => {\n")
  let suffix = @utf8.encode("\n})();\n")
  let mut already_wrapped = raw.length() >= prefix.length() + suffix.length()
  if already_wrapped {
    for i = 0; i < prefix.length(); i = i + 1 {
      if raw[i] != prefix[i] {
        already_wrapped = false
        break
      }
    }
  }
  if already_wrapped {
    let tail_start = raw.length() - suffix.length()
    for i = 0; i < suffix.length(); i = i + 1 {
      if raw[tail_start + i] != suffix[i] {
        already_wrapped = false
        break
      }
    }
  }
  if already_wrapped {
    return raw
  }
  let total = prefix.length() + raw.length() + suffix.length()
  let out = FixedArray::make(total, b'\x00')
  for i = 0; i < prefix.length(); i = i + 1 {
    out[i] = prefix[i]
  }
  let base = prefix.length()
  for i = 0; i < raw.length(); i = i + 1 {
    out[base + i] = raw[i]
  }
  let tail = base + raw.length()
  for i = 0; i < suffix.length(); i = i + 1 {
    out[tail + i] = suffix[i]
  }
  Bytes::from_array(out)
}

///|
fn find_built_web_bundle_path(wrapper_dir : String) -> String? {
  let cand1 = join_path(
    wrapper_dir, "_build/js/release/build/basis_bridge/web_entry/entry/entry.js",
  )
  if is_file(cand1) {
    return Some(cand1)
  }
  let cand2 = join_path(wrapper_dir, "_build/js/release/build/entry/entry.js")
  if is_file(cand2) {
    return Some(cand2)
  }
  None
}

///|
fn strip_ansi_escapes(s : String) -> String {
  let chars = s.to_array()
  let n = chars.length()
  let out = StringBuilder()
  let mut i = 0
  while i < n {
    if chars[i].to_int() == 0x1b && i + 1 < n && chars[i + 1] == '[' {
      i += 2
      while i < n {
        let c = chars[i]
        i += 1
        if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') {
          break
        }
      }
      continue
    }
    out.write_char(chars[i])
    i += 1
  }
  out.to_string()
}

///|
fn normalize_diag_file(
  raw_file : String,
  wrapper_dir : String,
  mode : WebWrapperMode,
  basis_root : String,
) -> String {
  let custom_copy = join_path(
    join_path(join_path(wrapper_dir, "src"), "custom_root"),
    "root.mbt",
  )
  match mode {
    Custom(custom_file~, ..) => {
      let resolved_custom = realpath_opt(custom_file).unwrap_or(custom_file)
      if raw_file == custom_copy || raw_file.has_suffix("/custom_root/root.mbt") {
        return basename_of(resolved_custom)
      }
    }
    ExternalMod(ext_dir~, ..) => {
      let resolved_ext = realpath_opt(ext_dir).unwrap_or(ext_dir)
      let prefix = resolved_ext + "/"
      if raw_file.has_prefix(prefix) {
        return raw_file[prefix.length():].to_owned()
      }
    }
    Builtin => ()
  }
  let basis_prefix = basis_root + "/"
  if raw_file.has_prefix(basis_prefix) {
    return raw_file[basis_prefix.length():].to_owned()
  }
  let wrap_prefix = wrapper_dir + "/"
  if raw_file.has_prefix(wrap_prefix) {
    return raw_file[wrap_prefix.length():].to_owned()
  }
  raw_file
}

///|
fn parse_bracket_location(line : String) -> (String, Int32, Int32)? {
  let lb = match line.find("[") {
    Some(i) => i
    None => return None
  }
  let rb = match line.find("]") {
    Some(i) => i
    None => return None
  }
  if rb <= lb + 1 {
    return None
  }
  let inside = trim_ascii(line[lb + 1:rb].to_owned())
  let chars = inside.to_array()
  let mut c2 = -1
  let mut c1 = -1
  for i = chars.length() - 1; i >= 0; i = i - 1 {
    if chars[i] == ':' {
      if c2 < 0 {
        c2 = i
      } else {
        c1 = i
        break
      }
    }
  }
  if c1 <= 0 || c2 <= c1 + 1 || c2 + 1 >= chars.length() {
    return None
  }
  let file_part = String::from_array(chars[0:c1])
  let line_part = String::from_array(chars[c1 + 1:c2])
  let col_part = String::from_array(chars[c2 + 1:])
  match (parse_nonneg_int(line_part), parse_nonneg_int(col_part)) {
    (Some(ln), Some(col)) if ln > 0 => Some((file_part, ln, col))
    _ => None
  }
}

///|
fn parse_moon_build_error_json(
  raw_output : String,
  wrapper_dir : String,
  mode : WebWrapperMode,
  basis_root : String,
) -> String {
  let clean = strip_ansi_escapes(raw_output)
  let lines = split_lines(clean)
  let items : Array[BuildDiagItem] = []
  let mut current_code = ""

  let mut i = 0
  while i < lines.length() {
    let line = trim_ascii(lines[i])
    if line.has_prefix("Error: [") || line.has_prefix("Warning: [") {
      match (line.find("["), line.find("]")) {
        (Some(a), Some(b)) if b > a + 1 =>
          current_code = line[a + 1:b].to_owned()
        _ => ()
      }
    }
    if lines[i].contains("[") && lines[i].contains("]") {
      match parse_bracket_location(lines[i]) {
        Some((raw_file, ln, col)) => {
          let file = normalize_diag_file(
            raw_file, wrapper_dir, mode, basis_root,
          )
          let mut msg = "Build failed"
          let mut j = i + 1
          while j < lines.length() && j <= i + 12 {
            let sub = trim_ascii(lines[j])
            if sub.has_prefix("Error: [") || sub.has_prefix("Warning: [") {
              break
            }
            match sub.find("── ") {
              Some(k) => {
                let cand = trim_ascii(sub[k + 3:].to_owned())
                if cand.length() > 0 {
                  msg = cand
                }
              }
              None => ()
            }
            j += 1
          }
          items.push(BuildDiagItem::{
            file,
            line: ln,
            column: col,
            code: current_code,
            message: msg,
          })
          i = j
          continue
        }
        None => ()
      }
    }
    i += 1
  }

  if items.length() == 0 {
    let fallback_file = match mode {
      Custom(custom_file~, ..) => basename_of(custom_file)
      ExternalMod(..) => "moon.mod"
      Builtin => "src/entry/entry.mbt"
    }
    let fallback = BuildDiagItem::{
      file: fallback_file,
      line: 1,
      column: 1,
      code: "build_error",
      message: trim_ascii(clean),
    }
    return format_build_error_json(fallback, [fallback], clean)
  }

  // Prefer real syntax/type errors (non-0xxx codes, not --deny-warn promoted warnings)
  // over cascading unused-import [0001] / unused-variable [0002] warnings.
  let mut primary = items[0]
  let mut found_hard_err = false
  for it in items {
    let is_promoted_warn = it.code.has_prefix("0") ||
      it.message.has_prefix("Error Warning")
    if !is_promoted_warn {
      primary = it
      found_hard_err = true
      if it.file.has_suffix(".mbt") {
        break
      }
    }
  }
  if !found_hard_err {
    for it in items {
      if it.file.has_suffix(".mbt") {
        primary = it
        break
      }
    }
  }
  format_build_error_json(primary, items, clean)
}

///|
fn serve_web_usage() -> String {
  "Usage:\n" +
  "  basis_tool serve-web [--basis-root <dir>] [--custom <mbt-file> <fn-name> | --external-mod <dir> --entry-pkg <pkg> --entry-fn <fn>] [--assets-dir <dir>] [--port <port>] [--watch] [--open] [--build-only] [--out <dir>]"
}

///|
fn detect_default_basis_root() -> String {
  match realpath_opt(".") {
    Some(cwd) =>
      if is_file(join_path(cwd, "moon.mod")) &&
        is_dir(join_path(cwd, "platforms")) {
        cwd
      } else {
        die(
          "Could not infer --basis-root from current directory; pass --basis-root <dir>",
          code=2,
        )
      }
    None => die("Failed to resolve current working directory", code=2)
  }
}

///|
fn create_temp_wrapper_dir(basis_root : String, out_dir : String) -> String {
  if out_dir.length() > 0 {
    mkdir_p(out_dir)
    match mkdtemp_opt(join_path(out_dir, ".web-wrapper")) {
      Some(d) => return d
      None => ()
    }
  }
  let build_tmp_parent = join_path(join_path(basis_root, "_build"), "web_ui")
  if c_mkdir_p(@utf8.encode(build_tmp_parent)) == 0 {
    match mkdtemp_opt(join_path(build_tmp_parent, "wrapper")) {
      Some(d) => return d
      None => ()
    }
  }
  let env_tmp = @env.get_env_var("TMPDIR").unwrap_or("/tmp")
  let clean_tmp = if env_tmp.has_suffix("/") && env_tmp.length() > 1 {
    env_tmp[0:env_tmp.length() - 1].to_owned()
  } else {
    env_tmp
  }
  match mkdtemp_opt(join_path(clean_tmp, "basis-web-wrapper")) {
    Some(d) => d
    None => die("Failed to create temporary web wrapper directory")
  }
}

///|
fn cmd_serve_web_cli(args : Array[String]) -> Unit {
  let mut basis_root_arg = ""
  let mut custom_file = ""
  let mut custom_fn = ""
  let mut external_mod = ""
  let mut entry_pkg = ""
  let mut entry_fn = ""
  let mut assets_dir_arg = ""
  let mut web_ui_dir_arg = ""
  let mut wrapper_dir_arg = ""
  let mut out_dir_arg = ""
  let mut port : Int32 = 8080
  let mut watch_mode = false
  let mut open_browser = false
  let mut build_only = false

  let mut i = 2
  while i < args.length() {
    let arg = args[i]
    match arg {
      "--basis-root" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        basis_root_arg = args[i + 1]
        i += 2
      }
      "--custom" => {
        if i + 2 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        custom_file = args[i + 1]
        custom_fn = args[i + 2]
        i += 3
      }
      "--external-mod" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        external_mod = args[i + 1]
        i += 2
      }
      "--entry-pkg" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        entry_pkg = args[i + 1]
        i += 2
      }
      "--entry-fn" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        entry_fn = args[i + 1]
        i += 2
      }
      "--assets-dir" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        assets_dir_arg = args[i + 1]
        i += 2
      }
      "--web-ui-dir" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        web_ui_dir_arg = args[i + 1]
        i += 2
      }
      "--wrapper-dir" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        wrapper_dir_arg = args[i + 1]
        i += 2
      }
      "--out" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        out_dir_arg = args[i + 1]
        i += 2
      }
      "--port" => {
        if i + 1 >= args.length() {
          die(serve_web_usage(), code=2)
        }
        match parse_nonneg_int(args[i + 1]) {
          Some(p) if p >= 0 && p <= 65535 => port = p
          _ =>
            die(
              "Invalid --port value '\{args[i + 1]}' (expected 0..65535)",
              code=2,
            )
        }
        i += 2
      }
      "--watch" => {
        watch_mode = true
        i += 1
      }
      "--open" => {
        open_browser = true
        i += 1
      }
      "--build-only" => {
        build_only = true
        i += 1
      }
      _ => die(serve_web_usage(), code=2)
    }
  }

  if custom_file.length() > 0 &&
    (
      external_mod.length() > 0 ||
      entry_pkg.length() > 0 ||
      entry_fn.length() > 0
    ) {
    die(
      "Cannot combine --custom with --external-mod/--entry-pkg/--entry-fn",
      code=2,
    )
  }

  let mode = if custom_file.length() > 0 {
    if custom_fn.length() == 0 {
      die(serve_web_usage(), code=2)
    }
    WebWrapperMode::Custom(custom_file~, custom_fn~)
  } else if external_mod.length() > 0 {
    if entry_pkg.length() == 0 || entry_fn.length() == 0 {
      die(
        "--external-mod requires both --entry-pkg <pkg> and --entry-fn <fn>",
        code=2,
      )
    }
    WebWrapperMode::ExternalMod(ext_dir=external_mod, entry_pkg~, entry_fn~)
  } else if entry_pkg.length() > 0 || entry_fn.length() > 0 {
    die("--entry-pkg and --entry-fn require --external-mod <dir>", code=2)
  } else {
    WebWrapperMode::Builtin
  }

  let basis_root = if basis_root_arg.length() > 0 {
    match realpath_opt(basis_root_arg) {
      Some(p) => p
      None => die("Missing --basis-root directory: \{basis_root_arg}")
    }
  } else {
    detect_default_basis_root()
  }

  let web_ui_dir = if web_ui_dir_arg.length() > 0 {
    match realpath_opt(web_ui_dir_arg) {
      Some(p) => p
      None => die("Missing --web-ui-dir directory: \{web_ui_dir_arg}")
    }
  } else {
    let def_ui = join_path(join_path(basis_root, "platforms"), "web_ui")
    match realpath_opt(def_ui) {
      Some(p) => p
      None => die("Missing frontend directory: \{def_ui}")
    }
  }

  let assets_dir = if assets_dir_arg.length() > 0 {
    match realpath_opt(assets_dir_arg) {
      Some(p) =>
        if is_dir(p) {
          p
        } else {
          die("--assets-dir is not a directory: \{assets_dir_arg}")
        }
      None => die("Missing --assets-dir directory: \{assets_dir_arg}")
    }
  } else {
    let def_assets = join_path(
      join_path(join_path(basis_root, "platforms"), "shared"),
      "assets",
    )
    realpath_opt(def_assets).unwrap_or("")
  }

  let out_dir = if out_dir_arg.length() > 0 {
    mkdir_p(out_dir_arg)
    realpath_opt(out_dir_arg).unwrap_or(out_dir_arg)
  } else if build_only {
    let def_out = join_path(join_path(basis_root, "_build"), "web_ui")
    if c_mkdir_p(@utf8.encode(def_out)) == 0 {
      realpath_opt(def_out).unwrap_or(def_out)
    } else {
      let tmp_base = @env.get_env_var("TMPDIR").unwrap_or("/tmp")
      let fb = join_path(tmp_base, "fluxionlab-basis-web-ui")
      mkdir_p(fb)
      realpath_opt(fb).unwrap_or(fb)
    }
  } else {
    ""
  }

  let (wrapper_dir, owns_wrapper) = if wrapper_dir_arg.length() > 0 {
    mkdir_p(wrapper_dir_arg)
    (realpath_opt(wrapper_dir_arg).unwrap_or(wrapper_dir_arg), false)
  } else {
    (create_temp_wrapper_dir(basis_root, out_dir), true)
  }

  let (_, watch_src_roots) = generate_web_wrapper(basis_root, wrapper_dir, mode)

  let rc = c_run_moon_js_build_sync(@utf8.encode(wrapper_dir))
  if rc != 0 {
    let out_text = @utf8.decode_lossy(c_moon_js_build_output())
    if owns_wrapper {
      rm_rf_quiet(wrapper_dir)
    }
    die("moon build --target js failed (exit \{rc}):\n\{out_text}")
  }

  let bundle_path = match find_built_web_bundle_path(wrapper_dir) {
    Some(p) => p
    None => {
      if owns_wrapper {
        rm_rf_quiet(wrapper_dir)
      }
      die("Missing compiled JS bundle in \{wrapper_dir}/_build/js/release")
    }
  }
  let initial_bundle = match read_bytes_file_opt(bundle_path) {
    Some(b) => wrap_bundle_iife(b)
    None => {
      if owns_wrapper {
        rm_rf_quiet(wrapper_dir)
      }
      die("Failed to read compiled JS bundle: \{bundle_path}")
    }
  }

  if out_dir.length() > 0 {
    let dst_bundle = join_path(out_dir, "bundle.js")
    write_bytes_file(dst_bundle, initial_bundle)
  }

  if build_only {
    let dst_bundle = join_path(out_dir, "bundle.js")
    if owns_wrapper {
      rm_rf_quiet(wrapper_dir)
    }
    println_stdout(
      "Built Web UI preview bundle: out=\{out_dir} bundle=\{dst_bundle} bytes=\{initial_bundle.length()}",
    )
    return
  }

  let bound_port = c_web_server_init(
    port,
    @utf8.encode(web_ui_dir),
    @utf8.encode(assets_dir),
    initial_bundle,
  )
  if bound_port <= 0 {
    if owns_wrapper {
      rm_rf_quiet(wrapper_dir)
    }
    die("Failed to bind web preview HTTP server on 127.0.0.1:\{port}")
  }

  let listen_url = "http://127.0.0.1:\{bound_port}/"
  println_stdout("==> [web_ui] Listening on \{listen_url}")
  if open_browser {
    c_open_url_best_effort(@utf8.encode(listen_url))
  }

  let mut committed_src_fp = if watch_mode {
    fingerprint_paths_str(watch_src_roots, 0)
  } else {
    ""
  }
  let mut committed_assets_fp = if watch_mode {
    fingerprint_path_str(assets_dir, 1)
  } else {
    ""
  }
  let mut committed_web_ui_fp = if watch_mode {
    fingerprint_path_str(web_ui_dir, 0)
  } else {
    ""
  }
  let mut candidate_src_fp = committed_src_fp
  let mut candidate_assets_fp = committed_assets_fp
  let mut candidate_web_ui_fp = committed_web_ui_fp
  let mut candidate_since_ms : Int64 = 0L
  let mut build_in_flight = false
  let mut last_scan_ms = c_monotonic_ms()

  while c_web_server_is_running() == 1 {
    let poll_ms = if build_in_flight {
      20
    } else if watch_mode {
      40
    } else {
      200
    }
    c_web_server_poll(poll_ms)
    if !watch_mode || c_web_server_is_running() != 1 {
      continue
    }

    if build_in_flight {
      if c_poll_moon_js_build() == 1 {
        build_in_flight = false
        let exit_code = c_moon_js_build_exit_code()
        if exit_code == 0 {
          match find_built_web_bundle_path(wrapper_dir) {
            Some(bp) =>
              match read_bytes_file_opt(bp) {
                Some(raw_bundle) => {
                  let new_bundle = wrap_bundle_iife(raw_bundle)
                  if out_dir.length() > 0 {
                    write_bytes_file(
                      join_path(out_dir, "bundle.js"),
                      new_bundle,
                    )
                  }
                  c_web_server_set_bundle_and_reload(new_bundle)
                }
                None => ()
              }
            None => ()
          }
        } else {
          let raw_out = @utf8.decode_lossy(c_moon_js_build_output())
          let err_json = parse_moon_build_error_json(
            raw_out, wrapper_dir, mode, basis_root,
          )
          c_web_server_set_build_error(@utf8.encode(err_json))
        }
      }
      continue
    }

    let now_ms = c_monotonic_ms()
    if now_ms - last_scan_ms < 35L {
      continue
    }
    last_scan_ms = now_ms

    let cur_src_fp = fingerprint_paths_str(watch_src_roots, 0)
    let cur_assets_fp = fingerprint_path_str(assets_dir, 1)
    let cur_web_ui_fp = fingerprint_path_str(web_ui_dir, 0)

    if cur_src_fp == committed_src_fp &&
      cur_assets_fp == committed_assets_fp &&
      cur_web_ui_fp == committed_web_ui_fp {
      candidate_src_fp = committed_src_fp
      candidate_assets_fp = committed_assets_fp
      candidate_web_ui_fp = committed_web_ui_fp
      candidate_since_ms = 0L
      continue
    }

    if cur_src_fp != candidate_src_fp ||
      cur_assets_fp != candidate_assets_fp ||
      cur_web_ui_fp != candidate_web_ui_fp {
      candidate_src_fp = cur_src_fp
      candidate_assets_fp = cur_assets_fp
      candidate_web_ui_fp = cur_web_ui_fp
      candidate_since_ms = now_ms
      continue
    }

    // Editor save debounce: wait >= 50ms of stable file fingerprint before rebuilding.
    if now_ms - candidate_since_ms < 50L {
      continue
    }

    let src_changed = candidate_src_fp != committed_src_fp
    let assets_changed = candidate_assets_fp != committed_assets_fp
    let web_ui_changed = candidate_web_ui_fp != committed_web_ui_fp
    candidate_since_ms = 0L

    if src_changed {
      committed_src_fp = candidate_src_fp
      let mut pre_check_ok = true
      match mode {
        Custom(custom_file~, custom_fn~) => {
          let resolved_custom = realpath_opt(custom_file).unwrap_or(custom_file)
          match
            validate_and_sync_custom_root_nonfatal(
              resolved_custom, custom_fn, wrapper_dir,
            ) {
            Ok(_) => ()
            Err(err_json) => {
              c_web_server_set_build_error(@utf8.encode(err_json))
              pre_check_ok = false
            }
          }
        }
        _ => ()
      }
      if pre_check_ok {
        if c_spawn_moon_js_build(@utf8.encode(wrapper_dir)) == 0 {
          build_in_flight = true
        }
      }
    } else if web_ui_changed {
      committed_web_ui_fp = candidate_web_ui_fp
      committed_assets_fp = candidate_assets_fp
      c_web_server_notify_reload_kind(@utf8.encode("shell"))
    } else if assets_changed {
      committed_assets_fp = candidate_assets_fp
      c_web_server_notify_reload_kind(@utf8.encode("assets"))
    }
  }

  c_web_server_shutdown()
  if owns_wrapper {
    rm_rf_quiet(wrapper_dir)
  }
}
