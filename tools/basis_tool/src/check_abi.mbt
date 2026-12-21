///|
fn split_ws_tokens(line : String) -> Array[String] {
  let out : Array[String] = []
  let chars = line.to_array()
  let mut i = 0
  let n = chars.length()
  while i < n {
    while i < n && is_ws(chars[i]) {
      i += 1
    }
    let start = i
    while i < n && !is_ws(chars[i]) {
      i += 1
    }
    if i > start {
      out.push(String::from_array(chars[start:i]))
    }
  }
  out
}

///|
fn parse_nm_symbols(
  text : String,
  kind : String,
  is_darwin : Bool,
) -> Array[String] {
  let out : Array[String] = []
  for line in split_lines(text) {
    let parts = split_ws_tokens(line)
    if parts.length() >= 2 && parts[parts.length() - 2] == kind {
      let raw_name = parts[parts.length() - 1]
      let name = if is_darwin && raw_name.has_prefix("_") {
        raw_name[1:].to_owned()
      } else {
        raw_name
      }
      out.push(name)
    }
  }
  out
}

///|
fn extract_quoted_symbol_after(s : String, marker : String) -> String? {
  match s.find(marker) {
    None => None
    Some(idx) => {
      let chars = s[idx + marker.length():].to_owned().to_array()
      let mut i = 0
      let buf = StringBuilder()
      while i < chars.length() && is_ident_char(chars[i]) {
        buf.write_char(chars[i])
        i += 1
      }
      if i < chars.length() && chars[i] == '"' && !buf.is_empty() {
        Some(buf.to_string())
      } else {
        None
      }
    }
  }
}

///|
fn extract_extern_symbol(block : String) -> String? {
  let chars = block.to_array()
  let n = chars.length()
  for i = 0; i < n; i = i + 1 {
    if chars[i] == '=' {
      let mut j = i + 1
      while j < n && is_ws(chars[j]) {
        j += 1
      }
      if j < n && chars[j] == '"' {
        j += 1
        let buf = StringBuilder()
        while j < n && is_ident_char(chars[j]) {
          buf.write_char(chars[j])
          j += 1
        }
        if j < n && chars[j] == '"' && !buf.is_empty() {
          return Some(buf.to_string())
        }
      }
    }
  }
  None
}

///|
fn extract_abi_decl(block : String) -> (String, Bool)? {
  if block.contains("#export_name") {
    match extract_quoted_symbol_after(block, "#export_name(\"") {
      Some(sym) => Some((sym, true))
      None => None
    }
  } else if block.contains("extern \"C\"") {
    match extract_extern_symbol(block) {
      Some(sym) => Some((sym, false))
      None => None
    }
  } else {
    None
  }
}

///|
fn extract_fn_sig(block : String) -> (String, String)? {
  let chars = block.to_array()
  let n = chars.length()
  let mut idx = -1
  for i = 0; i + 2 < n; i = i + 1 {
    if chars[i] == 'f' &&
      chars[i + 1] == 'n' &&
      is_ws(chars[i + 2]) &&
      (i == 0 || !is_ident_char(chars[i - 1])) {
      idx = i + 2
      break
    }
  }
  if idx < 0 {
    return None
  }
  while idx < n && is_ws(chars[idx]) {
    idx += 1
  }
  while idx < n && is_ident_char(chars[idx]) {
    idx += 1
  }
  if idx >= n || chars[idx] != '(' {
    return None
  }
  let p_start = idx + 1
  let mut p_end = p_start
  while p_end < n && chars[p_end] != ')' {
    p_end += 1
  }
  if p_end >= n {
    return None
  }
  let params = String::from_array(chars[p_start:p_end])
  let mut r = p_end + 1
  while r < n && is_ws(chars[r]) {
    r += 1
  }
  if r + 1 >= n || chars[r] != '-' || chars[r + 1] != '>' {
    return None
  }
  r += 2
  while r < n && is_ws(chars[r]) {
    r += 1
  }
  let r_start = r
  while r < n && is_ident_char(chars[r]) {
    r += 1
  }
  if r == r_start {
    return None
  }
  let ret_ty = String::from_array(chars[r_start:r])
  Some((params, ret_ty))
}

///|
fn extract_borrowed_params(block : String) -> Array[String] {
  let header = match block.find("fn ") {
    Some(idx) => block[0:idx].to_owned()
    None => block
  }
  let out : Array[String] = []
  for raw_line in split_lines(header) {
    let line = trim_ascii(raw_line)
    if line.has_prefix("#borrow(") && line.has_suffix(")") {
      let inner = line[8:line.length() - 1].to_owned()
      for part in inner.split(",") {
        let name = trim_ascii(part.to_owned())
        if name.length() > 0 {
          out.push(name)
        }
      }
    }
  }
  out
}

///|
fn count_in_array(items : Array[String], target : String) -> Int32 {
  let mut c = 0
  for x in items {
    if x == target {
      c += 1
    }
  }
  c
}

///|
fn add_count(map : @hashmap.HashMap[String, Int32], key : String) -> Unit {
  let cur = map.get(key).unwrap_or(0)
  map.set(key, cur + 1)
}

///|
fn sorted_diff(
  a : @hashset.HashSet[String],
  b : @hashset.HashSet[String],
) -> Array[String] {
  let out : Array[String] = []
  for x in a {
    if !b.contains(x) {
      out.push(x)
    }
  }
  out.sort()
  out
}

///|
fn format_counter_diff(
  a : @hashmap.HashMap[String, Int32],
  b : @hashmap.HashMap[String, Int32],
) -> String {
  let parts : Array[String] = []
  let keys : Array[String] = []
  for entry in a {
    keys.push(entry.0)
  }
  keys.sort()
  for k in keys {
    let diff = a.get(k).unwrap_or(0) - b.get(k).unwrap_or(0)
    if diff > 0 {
      parts.push("\{k}:\{diff}")
    }
  }
  "{" + parts.join(", ") + "}"
}

///|
fn maps_equal(
  a : @hashmap.HashMap[String, Int32],
  b : @hashmap.HashMap[String, Int32],
) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for entry in a {
    if b.get(entry.0).unwrap_or(0) != entry.1 {
      return false
    }
  }
  true
}

///|
fn all_counts_one(m : @hashmap.HashMap[String, Int32]) -> Bool {
  if m.length() == 0 {
    return false
  }
  for entry in m {
    if entry.1 != 1 {
      return false
    }
  }
  true
}

///|
fn cmd_check_ui_abi(
  ui_native_dir : String,
  platform : String,
  archive_nm_path : String,
  generated_nm_path : String,
  host_nm_path : String,
  roundtrip_nm_path : String,
) -> Unit {
  let is_darwin = platform == "darwin"
  let mbt_files : Array[String] = []
  for entry in list_dir_sorted(ui_native_dir) {
    if entry.has_suffix(".mbt") {
      mbt_files.push(join_path(ui_native_dir, entry))
    }
  }

  let decls : Array[(String, String, String, Bool)] = []
  for path in mbt_files {
    let text = read_text_file_strict(path)
    for raw_block in text.split("///|") {
      let block = raw_block.to_owned()
      if !block.contains("#export_name") && !block.contains("extern \"C\"") {
        continue
      }
      match extract_abi_decl(block) {
        Some((sym, is_export)) => decls.push((path, block, sym, is_export))
        None => die("unknown ABI declaration in \{path}: \{block}")
      }
    }
  }

  let archive_counts : @hashmap.HashMap[String, Int32] = @hashmap.HashMap([])
  for
    sym in parse_nm_symbols(
      read_text_file_strict(archive_nm_path),
      "T",
      is_darwin,
    ) {
    add_count(archive_counts, sym)
  }

  let expected : @hashmap.HashMap[String, Int32] = @hashmap.HashMap([])
  add_count(expected, "moonbit_init")
  add_count(expected, "basis_ui_install")
  add_count(expected, "basis_ui_register_wake")
  add_count(expected, "basis_ui_unregister_wake")
  for d in decls {
    add_count(expected, d.2)
  }

  let actual : @hashmap.HashMap[String, Int32] = @hashmap.HashMap([])
  for entry in archive_counts {
    let (name, count) = entry
    if name.has_prefix("basis_ui_") || name == "moonbit_init" {
      actual.set(name, count)
    }
  }

  if !maps_equal(actual, expected) || !all_counts_one(actual) {
    let missing = format_counter_diff(expected, actual)
    let extra = format_counter_diff(actual, expected)
    die("ui_native.a symbol mismatch: missing=\{missing}, extra=\{extra}")
  }
  let init_count = actual.get("moonbit_init").unwrap_or(0)
  if init_count != 1 {
    die("expected exactly 1 moonbit_init, got \{init_count}")
  }

  let gen_nm = read_text_file_strict(generated_nm_path)
  let exports : @hashset.HashSet[String] = @hashset.HashSet([])
  for sym in parse_nm_symbols(gen_nm, "T", is_darwin) {
    exports.insert(sym)
  }
  let callbacks : @hashset.HashSet[String] = @hashset.HashSet([])
  for sym in parse_nm_symbols(gen_nm, "U", is_darwin) {
    if sym.has_prefix("basis_ui_") {
      callbacks.insert(sym)
    }
  }
  let called : @hashset.HashSet[String] = @hashset.HashSet([])
  for
    sym in parse_nm_symbols(read_text_file_strict(host_nm_path), "U", is_darwin) {
    called.insert(sym)
  }
  for
    sym in parse_nm_symbols(
      read_text_file_strict(roundtrip_nm_path),
      "U",
      is_darwin,
    ) {
    called.insert(sym)
  }

  if !exports.contains("moonbit_init") {
    die("generated.o missing moonbit_init")
  }
  let req_exports : @hashset.HashSet[String] = @hashset.HashSet([])
  for
    s in [
      "moonbit_init", "basis_ui_select_root", "basis_ui_mount", "basis_ui_enqueue_event",
      "basis_ui_canvas_pointer", "basis_ui_flush", "basis_ui_reconnect", "basis_ui_reconnect_ext",
      "basis_ui_dispose", "basis_ui_stat",
    ] {
    req_exports.insert(s)
  }
  let missing_exports = sorted_diff(req_exports, exports)
  if missing_exports.length() > 0 {
    let joined = missing_exports.join(", ")
    die("generated.o missing required exports: [\{joined}]")
  }
  let uncalled_exports = sorted_diff(exports, called)
  if uncalled_exports.length() > 0 {
    let joined = uncalled_exports.join(", ")
    die("uncalled generated exports: [\{joined}]")
  }
  let req_wake : @hashset.HashSet[String] = @hashset.HashSet([])
  for
    s in [
      "basis_ui_register_wake", "basis_ui_unregister_wake", "basis_ui_request_frame",
    ] {
    req_wake.insert(s)
  }
  let missing_wake = sorted_diff(req_wake, called)
  if missing_wake.length() > 0 {
    let joined = missing_wake.join(", ")
    die("uncalled wake C-ABI symbols: [\{joined}]")
  }

  let seen : @hashset.HashSet[String] = @hashset.HashSet([])
  for d in decls {
    let (path, block, symbol, is_export) = d
    let (params, ret_ty) = match extract_fn_sig(block) {
      Some(sig) => sig
      None => die("unexpected ABI signature in \{path}: \{block}")
    }
    if ret_ty != "Unit" && ret_ty != "Int32" && ret_ty != "Double" {
      die("unexpected ABI return type in \{path}: \{block}")
    }
    let valid_set = if is_export { exports } else { callbacks }
    if seen.contains(symbol) || !valid_set.contains(symbol) {
      die("unexpected ABI declaration \{symbol}")
    }
    seen.insert(symbol)
    let borrowed = extract_borrowed_params(block)
    for raw_field in params.split(",") {
      let field = trim_ascii(raw_field.to_owned())
      if field.length() == 0 {
        continue
      }
      let colon = match field.find(":") {
        Some(idx) => idx
        None => die("invalid ABI parameter in \{symbol}: \{field}")
      }
      let param = trim_ascii(field[0:colon].to_owned())
      let ty = trim_ascii(field[colon + 1:].to_owned())
      if ty == "Int32" || ty == "Double" {
        continue
      }
      if (ty != "String" && ty != "Bytes") ||
        count_in_array(borrowed, param) != 1 {
        die("missing or duplicate #borrow for \{symbol} (\{field})")
      }
      println("UI ABI \{symbol} borrows \{param}: \{ty}")
    }
  }

  let seen_plus : @hashset.HashSet[String] = @hashset.HashSet([])
  for s in seen {
    seen_plus.insert(s)
  }
  seen_plus.insert("moonbit_init")
  let sym_union : @hashset.HashSet[String] = @hashset.HashSet([])
  for s in exports {
    sym_union.insert(s)
  }
  for s in callbacks {
    sym_union.insert(s)
  }
  if sorted_diff(seen_plus, sym_union).length() > 0 ||
    sorted_diff(sym_union, seen_plus).length() > 0 {
    die("generated ABI and source boundaries disagree")
  }

  println(
    "ui_native ABI passed: moonbit_init=1 exports=\{exports.length()} callbacks=\{callbacks.length()} failed=0 unknown=0",
  )
}
