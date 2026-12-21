///|
fn cmd_validate_custom_root(custom_file : String, fn_name : String) -> Unit {
  if !is_valid_ident(fn_name) {
    die("Invalid MoonBit function identifier: \{fn_name}")
  }
  let src = read_text_file_strict(custom_file)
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
    die(
      "Custom business root \{custom_file} must have 0 non-comment ignore(: found on lines [\{joined}]",
    )
  }
  if !has_pub_fn_def(cleaned_buf.to_string(), fn_name) {
    die(
      "Custom business root \{custom_file} does not define `pub fn \{fn_name}(...)`",
    )
  }
}

///|
fn cmd_gen_custom_root_pkg(root_mbt : String, out_pkg : String) -> Unit {
  let raw_src = read_text_file_strict(root_mbt)
  let cleaned_buf = StringBuilder()
  for line in split_lines(raw_src) {
    cleaned_buf.write_string(strip_comments_and_strings_line(line))
    cleaned_buf.write_char('\n')
  }
  let cleaned_src = cleaned_buf.to_string()
  let imports_set : @hashset.HashSet[String] = @hashset.HashSet([])
  imports_set.insert("\"fluxionlab/basis/ui\"")
  let optional_pkgs : Array[(String, String)] = [
    ("@ui_wire.", "\"fluxionlab/basis/ui_wire\""),
    ("@delta.", "\"fluxionlab/delta\""),
    ("@core.", "\"fluxionlab/delta/core\""),
    ("@list.", "\"fluxionlab/delta/list\""),
    ("@layout.", "\"fluxionlab/layout\""),
    ("@style.", "\"fluxionlab/layout/style\""),
    ("@text.", "\"fluxionlab/layout/text\""),
    ("@geom.", "\"fluxionlab/layout/geom\""),
    ("@locus.", "\"fluxionlab/locus\""),
    ("@scene.", "\"fluxionlab/locus/scene\""),
    ("@input.", "\"fluxionlab/locus/input\""),
    ("@math.", "\"fluxionlab/locus/math\""),
    ("@headless.", "\"fluxionlab/headless\""),
  ]
  for entry in optional_pkgs {
    let (prefix, pkg) = entry
    if contains_word_prefix(cleaned_src, prefix) {
      imports_set.insert(pkg)
    }
  }
  let imports : Array[String] = []
  for pkg in imports_set {
    imports.push(pkg)
  }
  imports.sort()
  let body = StringBuilder()
  body.write_string("import {\n")
  for pkg in imports {
    body.write_string("  \{pkg},\n")
  }
  body.write_string("}\n")
  write_text_file(out_pkg, body.to_string())
}

///|
fn cmd_patch_custom_root_host(
  pkg_path : String,
  entry_path : String,
  fn_name : String,
) -> Unit {
  let pkg_text = read_text_file_strict(pkg_path)
  if !pkg_text.contains("\"fluxionlab/basis/custom_root\"") {
    let (updated, ok) = replace_first(
      pkg_text, "\"fluxionlab/basis/ui\",", "\"fluxionlab/basis/custom_root\",\n  \"fluxionlab/basis/ui\",",
    )
    if !ok {
      die(
        "Failed to inject fluxionlab/basis/custom_root into src/ui_native/moon.pkg",
      )
    }
    write_text_file(pkg_path, updated)
  }
  let entry_text = read_text_file_strict(entry_path)
  let needle = "Ref(@ui_demos.showcase_card_root)"
  let (updated_entry, ok) = replace_first(
    entry_text,
    needle,
    "Ref(@custom_root.\{fn_name})",
  )
  if !ok {
    die(
      "Expected default root anchor `Ref(@ui_demos.showcase_card_root)` in src/ui_native/entry.mbt",
    )
  }
  write_text_file(entry_path, updated_entry)
}

///|
fn read_mod_field(text : String, key : String) -> String? {
  let key_chars = key.to_array()
  for raw_line in split_lines(text) {
    let line = trim_left_ascii(strip_line_comment(raw_line))
    let chars = line.to_array()
    if chars.length() < key_chars.length() + 3 {
      continue
    }
    let mut ok = true
    for j = 0; j < key_chars.length(); j = j + 1 {
      if chars[j] != key_chars[j] {
        ok = false
        break
      }
    }
    if !ok {
      continue
    }
    let mut i = key_chars.length()
    while i < chars.length() && is_ws(chars[i]) {
      i += 1
    }
    if i >= chars.length() || chars[i] != '=' {
      continue
    }
    i += 1
    while i < chars.length() && is_ws(chars[i]) {
      i += 1
    }
    if i >= chars.length() || chars[i] != '"' {
      continue
    }
    i += 1
    let val = StringBuilder()
    while i < chars.length() && chars[i] != '"' {
      val.write_char(chars[i])
      i += 1
    }
    if i < chars.length() && chars[i] == '"' && !val.is_empty() {
      return Some(val.to_string())
    }
  }
  None
}

///|
fn is_valid_entry_pkg(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 {
    return false
  }
  let c0 = chars[0]
  if !(is_ascii_alpha(c0) || is_ascii_digit(c0) || c0 == '_') {
    return false
  }
  if s.has_prefix("/") || s.has_suffix("/") {
    return false
  }
  for c in chars {
    if !(is_ascii_alpha(c) ||
      is_ascii_digit(c) ||
      c == '_' ||
      c == '.' ||
      c == '/' ||
      c == '-') {
      return false
    }
  }
  for seg in s.split("/") {
    if seg == ".." {
      return false
    }
  }
  true
}

///|
fn moon_quote(s : String) -> String {
  let out = StringBuilder()
  out.write_char('"')
  for c in s.to_array() {
    if c == '\\' {
      out.write_string("\\\\")
    } else if c == '"' {
      out.write_string("\\\"")
    } else {
      out.write_char(c)
    }
  }
  out.write_char('"')
  out.to_string()
}

///|
fn parse_work_members(text : String) -> Array[String] {
  let cleaned_buf = StringBuilder()
  for line in split_lines(text) {
    cleaned_buf.write_string(strip_line_comment(line))
    cleaned_buf.write_char('\n')
  }
  let cleaned = cleaned_buf.to_string()
  let out : Array[String] = []
  let idx_opt = cleaned.find("members")
  let idx = match idx_opt {
    Some(i) => i
    None => return out
  }
  let chars = cleaned[idx:].to_owned().to_array()
  let mut i = 7
  while i < chars.length() && is_ws(chars[i]) {
    i += 1
  }
  if i >= chars.length() || chars[i] != '=' {
    return out
  }
  i += 1
  while i < chars.length() && is_ws(chars[i]) {
    i += 1
  }
  if i >= chars.length() || chars[i] != '[' {
    return out
  }
  i += 1
  while i < chars.length() && chars[i] != ']' {
    if chars[i] == '"' {
      i += 1
      let item = StringBuilder()
      while i < chars.length() && chars[i] != '"' {
        item.write_char(chars[i])
        i += 1
      }
      if i < chars.length() && chars[i] == '"' {
        let s = item.to_string()
        if s.length() > 0 {
          out.push(s)
        }
        i += 1
      }
    } else {
      i += 1
    }
  }
  out
}

///|
fn is_path_within(child : String, parent : String) -> Bool {
  child == parent ||
  (if parent == "/" {
    child.has_prefix("/")
  } else {
    child.has_prefix(parent + "/")
  })
}

///|
fn cmd_gen_external_wrapper(
  basis_root_raw : String,
  ext_dir_raw : String,
  raw_entry_pkg_in : String,
  entry_fn_in : String,
  wrapper_dir_raw : String,
) -> Unit {
  let basis_root = match realpath_opt(basis_root_raw) {
    Some(p) => p
    None => die("Missing basis root: \{basis_root_raw}")
  }
  let ext_dir = match realpath_opt(ext_dir_raw) {
    Some(p) => p
    None => die("Missing external module dir: \{ext_dir_raw}")
  }
  let wrapper_dir = match realpath_opt(wrapper_dir_raw) {
    Some(p) => p
    None => die("Missing wrapper dir: \{wrapper_dir_raw}")
  }
  let raw_entry_pkg = trim_ascii(raw_entry_pkg_in)
  let entry_fn = trim_ascii(entry_fn_in)

  let ext_mod_path = join_path(ext_dir, "moon.mod")
  let ext_mod_text = read_text_file_strict(ext_mod_path)
  let ext_name = match read_mod_field(ext_mod_text, "name") {
    Some(n) => n
    None => die("Missing `name = \"...\"` in \{ext_mod_path}")
  }
  let ext_version = read_mod_field(ext_mod_text, "version").unwrap_or("0.1.0")
  let ext_source = read_mod_field(ext_mod_text, "source").unwrap_or(".")

  let basis_mod_text = read_text_file_strict(join_path(basis_root, "moon.mod"))
  let basis_name = read_mod_field(basis_mod_text, "name").unwrap_or(
    "fluxionlab/basis",
  )
  let basis_version = read_mod_field(basis_mod_text, "version").unwrap_or(
    "0.1.0",
  )

  if !is_valid_entry_pkg(raw_entry_pkg) {
    die("Invalid --entry-pkg value: '\{raw_entry_pkg}'")
  }

  let src_root = match realpath_opt(join_path(ext_dir, ext_source)) {
    Some(p) => p
    None => die("Missing external module source directory: \{ext_source}")
  }
  let (full_entry_pkg, pkg_dir_cand) = if raw_entry_pkg == ext_name {
    (ext_name, src_root)
  } else if raw_entry_pkg.has_prefix(ext_name + "/") {
    let rel = raw_entry_pkg[ext_name.length() + 1:].to_owned()
    (raw_entry_pkg, join_path(src_root, rel))
  } else {
    let cand = join_path(src_root, raw_entry_pkg)
    if is_file(join_path(cand, "moon.pkg")) ||
      is_file(join_path(cand, "moon.pkg.json")) {
      (ext_name + "/" + raw_entry_pkg, cand)
    } else {
      die(
        "Entry package '\{raw_entry_pkg}' not found under module '\{ext_name}' (checked \{cand})",
      )
    }
  }
  let pkg_dir = match realpath_opt(pkg_dir_cand) {
    Some(p) => p
    None => die("Entry package directory does not exist: \{pkg_dir_cand}")
  }
  if !is_path_within(pkg_dir, ext_dir) {
    die("Entry package path escapes external module root: \{pkg_dir}")
  }
  if !is_file(join_path(pkg_dir, "moon.pkg")) &&
    !is_file(join_path(pkg_dir, "moon.pkg.json")) {
    die("Missing moon.pkg in resolved entry package directory: \{pkg_dir}")
  }

  let dep_paths : Array[String] = []
  for dep_name in ["delta", "layout", "locus", "headless"] {
    let dep_raw = join_path(join_path(basis_root, ".deps"), dep_name)
    let dep = realpath_opt(dep_raw).unwrap_or(dep_raw)
    if !is_file(join_path(dep, "moon.mod")) {
      die(
        "Missing upstream dependency \{dep_name} at \{dep}; run bash scripts/ensure-deps.sh",
      )
    }
    dep_paths.push(dep)
  }

  let extra_members : Array[String] = []
  let ext_work_path = join_path(ext_dir, "moon.work")
  if is_file(ext_work_path) {
    let work_text = read_text_file_strict(ext_work_path)
    for item in parse_work_members(work_text) {
      match realpath_opt(join_path(ext_dir, item)) {
        Some(resolved) =>
          if is_file(join_path(resolved, "moon.mod")) {
            extra_members.push(resolved)
          }
        None => ()
      }
    }
  }

  let ordered_members : Array[String] = ["."]
  let seen_paths : @hashset.HashSet[String] = @hashset.HashSet([])
  seen_paths.insert(wrapper_dir)
  let all_candidates : Array[String] = [ext_dir]
  for m in extra_members {
    all_candidates.push(m)
  }
  all_candidates.push(basis_root)
  for d in dep_paths {
    all_candidates.push(d)
  }
  for item_path in all_candidates {
    if !seen_paths.contains(item_path) {
      seen_paths.insert(item_path)
      ordered_members.push(item_path)
    }
  }

  let q_basis = moon_quote("\{basis_name}@\{basis_version}")
  let q_ext = moon_quote("\{ext_name}@\{ext_version}")
  let wrapper_mod = "name = \"basis_bridge/app_entry\"\n" +
    "version = \"0.1.0\"\n" +
    "source = \"src\"\n" +
    "preferred_target = \"native\"\n" +
    "\n" +
    "import {\n" +
    "  \{q_basis},\n" +
    "  \{q_ext},\n" +
    "}\n"
  write_text_file(join_path(wrapper_dir, "moon.mod"), wrapper_mod)

  let work_buf = StringBuilder()
  work_buf.write_string("members = [\n")
  for m in ordered_members {
    work_buf.write_string("  \{moon_quote(m)},\n")
  }
  work_buf.write_string("]\n")
  write_text_file(join_path(wrapper_dir, "moon.work"), work_buf.to_string())

  let entry_dir = join_path(join_path(wrapper_dir, "src"), "entry")
  mkdir_p(entry_dir)
  let q_ui_native = moon_quote("\{basis_name}/ui_native")
  let q_entry = moon_quote(full_entry_pkg)
  let entry_pkg_text = "import {\n" +
    "  \{q_ui_native},\n" +
    "  \{q_entry} @app_entry_pkg,\n" +
    "}\n\n" +
    "supported_targets = \"native\"\n\n" +
    "pkgtype(kind: \"foreign_library\")\n"
  write_text_file(join_path(entry_dir, "moon.pkg"), entry_pkg_text)

  let entry_mbt =
    $|///|
    $|fn init {
    $|  @ui_native.register_app_root(@app_entry_pkg.\{entry_fn})
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_select_root")
    $|pub fn select_root(root_kind : Int32) -> Int32 {
    $|  @ui_native.select_root(root_kind)
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_mount")
    $|pub fn mount(
    $|  host_gen : Int32,
    $|  width : Double,
    $|  height : Double,
    $|  scale : Double,
    $|  dark_mode : Int32,
    $|  safe_top : Double,
    $|  safe_left : Double,
    $|  safe_bottom : Double,
    $|  safe_right : Double,
    $|) -> Int32 {
    $|  @ui_native.mount(
    $|    host_gen, width, height, scale, dark_mode, safe_top, safe_left, safe_bottom,
    $|    safe_right,
    $|  )
    $|}
    $|
    $|///|
    $|#borrow(event)
    $|#export_name("basis_ui_enqueue_event")
    $|pub fn enqueue_event(instance : Int32, event : Bytes, length : Int32) -> Int32 {
    $|  @ui_native.enqueue_event(instance, event, length)
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_canvas_pointer")
    $|pub fn canvas_pointer(
    $|  instance : Int32,
    $|  host_gen : Int32,
    $|  view_id : Int32,
    $|  pointer_id : Int32,
    $|  kind : Int32,
    $|  x : Double,
    $|  y : Double,
    $|) -> Int32 {
    $|  @ui_native.canvas_pointer(
    $|    instance, host_gen, view_id, pointer_id, kind, x, y,
    $|  )
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_flush")
    $|pub fn flush(instance : Int32) -> Int32 {
    $|  @ui_native.flush(instance)
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_reconnect_ext")
    $|pub fn reconnect_ext(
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
    $|  @ui_native.reconnect_ext(
    $|    instance, new_host_gen, width, height, scale, dark_mode, safe_top, safe_left,
    $|    safe_bottom, safe_right, keyboard_inset, font_scale,
    $|  )
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_reconnect")
    $|pub fn reconnect(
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
    $|) -> Int32 {
    $|  @ui_native.reconnect(
    $|    instance, new_host_gen, width, height, scale, dark_mode, safe_top, safe_left,
    $|    safe_bottom, safe_right,
    $|  )
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_dispose")
    $|pub fn dispose(instance : Int32) -> Int32 {
    $|  @ui_native.dispose(instance)
    $|}
    $|
    $|///|
    $|#export_name("basis_ui_stat")
    $|pub fn stat(instance : Int32, field : Int32) -> Int32 {
    $|  @ui_native.stat(instance, field)
    $|}
    $|
  write_text_file(join_path(entry_dir, "entry.mbt"), entry_mbt)
}
