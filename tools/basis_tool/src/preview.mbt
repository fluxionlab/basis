///|
fn cmd_now_ms() -> Unit {
  println(now_ms().to_string())
}

///|
fn cmd_b64_encode(path : String) -> Unit {
  let bytes = read_bytes_arg_or_stdin(path)
  println(@base64.encode(bytes))
}

///|
fn cmd_ack_get(path : String, field : String) -> Unit {
  let raw = read_text_arg_or_stdin(path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse JSON in '\{path}': \{err}")
  }
  let obj = match root {
    Json::Object(m) => m
    _ => die("Expected top-level JSON object in '\{path}'")
  }
  match obj.get(field) {
    Some(Json::String(s)) => println(s)
    Some(Json::True) => println("true")
    Some(Json::False) => println("false")
    Some(Json::Number(n, repr~)) =>
      match repr {
        Some(r) => println(r)
        None => println(n.to_string())
      }
    Some(Json::Null) => die("JSON field '\{field}' is null in '\{path}'")
    Some(_) => die("JSON field '\{field}' is not a scalar in '\{path}'")
    None => die("Missing JSON field '\{field}' in '\{path}'")
  }
}

///|
fn cmd_ack_node_has(
  path : String,
  label : String,
  field : String,
  expected : String,
) -> Unit {
  let raw = read_text_arg_or_stdin(path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse JSON in '\{path}': \{err}")
  }
  let obj = match root {
    Json::Object(m) => m
    _ => die("Expected top-level JSON object in '\{path}'")
  }
  let nodes = match obj.get("ui_nodes") {
    Some(Json::Array(xs)) => xs
    _ => die("Missing 'ui_nodes' array in '\{path}'")
  }
  for item in nodes {
    let n = match item {
      Json::Object(m) => m
      _ => continue
    }
    let node_label = match n.get("label") {
      Some(Json::String(s)) => s
      _ => ""
    }
    if node_label != label {
      continue
    }
    let actual = match n.get(field) {
      Some(Json::String(s)) => s
      Some(Json::True) => "true"
      Some(Json::False) => "false"
      Some(Json::Number(v, repr~)) =>
        match repr {
          Some(r) => r
          None => v.to_string()
        }
      _ => continue
    }
    if actual == expected {
      println("MATCH")
      return
    }
  }
  die(
    "ui_nodes mismatch: no node with label='\{label}' and \{field}='\{expected}'",
  )
}

///|
fn cmd_ack_node_get(path : String, label : String, field : String) -> Unit {
  let raw = read_text_arg_or_stdin(path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse JSON in '\{path}': \{err}")
  }
  let obj = match root {
    Json::Object(m) => m
    _ => die("Expected top-level JSON object in '\{path}'")
  }
  let nodes = match obj.get("ui_nodes") {
    Some(Json::Array(xs)) => xs
    _ => die("Missing 'ui_nodes' array in '\{path}'")
  }
  for item in nodes {
    let n = match item {
      Json::Object(m) => m
      _ => continue
    }
    let node_label = match n.get("label") {
      Some(Json::String(s)) => s
      _ => ""
    }
    if node_label != label {
      continue
    }
    match n.get(field) {
      Some(Json::String(s)) => {
        println(s)
        return
      }
      Some(Json::True) => {
        println("true")
        return
      }
      Some(Json::False) => {
        println("false")
        return
      }
      Some(Json::Number(v, repr~)) => {
        match repr {
          Some(r) => println(r)
          None => println(v.to_string())
        }
        return
      }
      _ => ()
    }
  }
  die("ui_nodes missing field '\{field}' on label='\{label}'")
}

///|
fn cmd_ack_node_missing(path : String, label : String) -> Unit {
  let raw = read_text_arg_or_stdin(path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse JSON in '\{path}': \{err}")
  }
  let obj = match root {
    Json::Object(m) => m
    _ => die("Expected top-level JSON object in '\{path}'")
  }
  let nodes = match obj.get("ui_nodes") {
    Some(Json::Array(xs)) => xs
    _ => die("Missing 'ui_nodes' array in '\{path}'")
  }
  for item in nodes {
    let n = match item {
      Json::Object(m) => m
      _ => continue
    }
    let node_label = match n.get("label") {
      Some(Json::String(s)) => s
      _ => ""
    }
    if node_label == label {
      die("ui_nodes unexpectedly contains label='\{label}'")
    }
  }
  println("MISSING_OK")
}

///|
fn ascii_lower(s : String) -> String {
  let out = StringBuilder()
  for c in s.to_array() {
    if c >= 'A' && c <= 'Z' {
      out.write_char((c.to_int() + 32).unsafe_to_char())
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
fn is_safe_rel_path(rel : String) -> Bool {
  if rel.length() == 0 {
    return false
  }
  if rel.has_prefix("/") || rel.has_suffix("/") || rel.contains("\\") {
    return false
  }
  for c in rel.to_array() {
    if c.to_int() == 0 {
      return false
    }
  }
  for seg in rel.split("/") {
    let s = seg.to_owned()
    if s.length() == 0 || s == "." || s == ".." {
      return false
    }
  }
  true
}

///|
fn cmd_validate_asset_uri(uri : String) -> Unit {
  if !uri.has_prefix("asset://") {
    die("asset URI must start with asset://, got: '\{uri}'")
  }
  let rel = uri[8:].to_owned()
  if !is_safe_rel_path(rel) {
    die("Unsafe asset:// relative path: '\{uri}'")
  }
}

///|
fn is_ignored_asset_rel(rel : String, is_dir : Bool) -> Bool {
  let parts : Array[String] = []
  for seg in rel.split("/") {
    parts.push(seg.to_owned())
  }
  let total = parts.length()
  if total == 0 {
    return true
  }
  for idx = 0; idx < total; idx = idx + 1 {
    let seg = parts[idx]
    if seg.has_prefix(".") {
      return true
    }
    if is_dir || idx < total - 1 {
      if seg.has_prefix("_") {
        return true
      }
    }
  }
  if !is_dir {
    let base = parts[total - 1]
    let lower = ascii_lower(base)
    if lower == "thumbs.db" || lower == "picasa.ini" || base.has_suffix("~") {
      return true
    }
  }
  false
}

///|
fn is_ignored_src_dir_name(name : String) -> Bool {
  name.has_prefix(".") ||
  name == "_build" ||
  name == "DerivedData" ||
  name == "node_modules"
}

///|
fn is_watched_src_file_name(name : String) -> Bool {
  name == "moon.mod" ||
  name == "moon.work" ||
  name == "moon.pkg" ||
  name == "moon.pkg.json" ||
  name.has_suffix(".mbt")
}

///|
fn collect_watch_entries(
  mode : String,
  root_abs : String,
  rel : String,
  out : Array[String],
) -> Unit {
  let full = if rel.length() == 0 { root_abs } else { join_path(root_abs, rel) }
  let st = match stat_entry_opt(full) {
    Some(s) => s
    None => return
  }
  if st.kind == 2 {
    if rel.length() > 0 {
      if mode == "assets" && is_ignored_asset_rel(rel, true) {
        return
      }
      if mode == "src" {
        let parts = rel.split("/").to_array()
        let base = parts[parts.length() - 1].to_owned()
        if is_ignored_src_dir_name(base) {
          return
        }
      }
    }
    let names = list_dir_sorted(full)
    for name in names {
      if mode == "src" && is_ignored_src_dir_name(name) {
        continue
      }
      let next_rel = if rel.length() == 0 {
        name
      } else {
        join_path(rel, name)
      }
      collect_watch_entries(mode, root_abs, next_rel, out)
    }
    return
  }
  if st.kind == 1 || st.kind == 3 {
    if mode == "assets" {
      if rel.length() > 0 && is_ignored_asset_rel(rel, false) {
        return
      }
    } else if mode == "src" {
      let base = if rel.length() == 0 {
        let parts = root_abs.split("/").to_array()
        parts[parts.length() - 1].to_owned()
      } else {
        let parts = rel.split("/").to_array()
        parts[parts.length() - 1].to_owned()
      }
      if !is_watched_src_file_name(base) {
        return
      }
    }
    let key = if rel.length() == 0 { root_abs } else { "\{root_abs}/\{rel}" }
    out.push(
      "\{st.kind}|\{key}|\{st.size}|\{st.mtime_sec}|\{st.mtime_nsec}|\{st.ino}",
    )
  }
}

///|
fn cmd_watch_snapshot(mode : String, paths : Array[String]) -> Unit {
  if mode != "src" && mode != "assets" && mode != "all" {
    die("Invalid watch-snapshot mode '\{mode}' (expected src|assets|all)", code=2)
  }
  let entries : Array[String] = []
  for p in paths {
    let abs = realpath_opt(p).unwrap_or(p)
    collect_watch_entries(mode, abs, "", entries)
  }
  entries.sort()
  for line in entries {
    println(line)
  }
}

///|
fn stage_assets_walk(
  src_root : String,
  dst_root : String,
  rel : String,
  count : Ref[Int32],
) -> Unit {
  let full = if rel.length() == 0 { src_root } else { join_path(src_root, rel) }
  let st = match stat_entry_opt(full) {
    Some(s) => s
    None => die("Missing asset entry during staging: '\{full}'")
  }
  if rel.length() > 0 {
    if !is_safe_rel_path(rel) {
      die("Unsafe asset relative path during staging: '\{rel}'")
    }
  }
  if st.kind == 3 {
    die("Unsafe symlink rejected in assets directory: '\{full}'")
  }
  if st.kind == 2 {
    if rel.length() > 0 && is_ignored_asset_rel(rel, true) {
      return
    }
    let dst_dir = if rel.length() == 0 {
      dst_root
    } else {
      join_path(dst_root, rel)
    }
    mkdir_p(dst_dir)
    let names = list_dir_sorted(full)
    for name in names {
      let next_rel = if rel.length() == 0 {
        name
      } else {
        join_path(rel, name)
      }
      stage_assets_walk(src_root, dst_root, next_rel, count)
    }
    return
  }
  if st.kind == 1 {
    if rel.length() == 0 {
      die("assets-dir must be a directory: '\{src_root}'")
    }
    if is_ignored_asset_rel(rel, false) {
      return
    }
    let data = read_bytes_arg_or_stdin(full)
    if data.length().to_int64() != st.size {
      die("Asset size mismatch while reading '\{full}'")
    }
    let target = join_path(dst_root, rel)
    write_bytes_file(target, data)
    let dst_st = match stat_entry_opt(target) {
      Some(s) => s
      None => die("Failed to stat staged asset '\{target}'")
    }
    if dst_st.kind != 1 || dst_st.size != st.size {
      die("Staged asset verification failed for '\{rel}'")
    }
    count.val += 1
    return
  }
  die("Unsupported non-regular entry in assets directory: '\{full}'")
}

///|
fn cmd_stage_assets(src_dir : String, dst_dir : String) -> Unit {
  let src_root = match realpath_opt(src_dir) {
    Some(p) => p
    None => die("Missing --assets-dir directory: '\{src_dir}'")
  }
  match stat_entry_opt(src_root) {
    Some(st) =>
      if st.kind != 2 {
        die("--assets-dir is not a directory: '\{src_dir}'")
      }
    None => die("Missing --assets-dir directory: '\{src_dir}'")
  }
  mkdir_p(dst_dir)
  let count : Ref[Int32] = Ref(0)
  stage_assets_walk(src_root, dst_dir, "", count)
  println(count.val.to_string())
}

///|
fn parse_json_obj(path : String) -> Map[String, Json] {
  let raw = read_text_arg_or_stdin(path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse JSON in '\{path}': \{err}")
  }
  match root {
    Json::Object(m) => m
    _ => die("Expected top-level JSON object in '\{path}'")
  }
}

///|
fn json_scalar_string(v : Json) -> String? {
  match v {
    Json::String(s) => Some(s)
    Json::True => Some("true")
    Json::False => Some("false")
    Json::Number(n, repr~) =>
      match repr {
        Some(r) => Some(r)
        None => Some(n.to_string())
      }
    _ => None
  }
}

///|
fn cmd_ack_hud_get(path : String, field : String) -> Unit {
  let obj = parse_json_obj(path)
  let hud = match obj.get("hud") {
    Some(Json::Object(m)) => m
    _ => die("Missing 'hud' object in '\{path}'")
  }
  match hud.get(field) {
    Some(v) =>
      match json_scalar_string(v) {
        Some(s) => println(s)
        None => die("JSON field 'hud.\{field}' is not a scalar in '\{path}'")
      }
    None => die("Missing JSON field 'hud.\{field}' in '\{path}'")
  }
}

///|
fn cmd_ack_hud_selected_get(path : String, field : String) -> Unit {
  let obj = parse_json_obj(path)
  let hud = match obj.get("hud") {
    Some(Json::Object(m)) => m
    _ => die("Missing 'hud' object in '\{path}'")
  }
  let sel = match hud.get("selected") {
    Some(Json::Object(m)) => m
    _ => die("Missing or null 'hud.selected' object in '\{path}'")
  }
  match sel.get(field) {
    Some(v) =>
      match json_scalar_string(v) {
        Some(s) => println(s)
        None =>
          die("JSON field 'hud.selected.\{field}' is not a scalar in '\{path}'")
      }
    None => die("Missing JSON field 'hud.selected.\{field}' in '\{path}'")
  }
}

///|
fn cmd_ack_hud_audit_has(path : String, label : String) -> Unit {
  let obj = parse_json_obj(path)
  let hud = match obj.get("hud") {
    Some(Json::Object(m)) => m
    _ => die("Missing 'hud' object in '\{path}'")
  }
  let list = match hud.get("audit_violations") {
    Some(Json::Array(xs)) => xs
    _ => die("Missing 'hud.audit_violations' array in '\{path}'")
  }
  for item in list {
    let n = match item {
      Json::Object(m) => m
      _ => continue
    }
    match n.get("label") {
      Some(Json::String(s)) =>
        if s == label {
          println("MATCH")
          return
        }
      _ => ()
    }
  }
  die("hud.audit_violations missing label='\{label}'")
}

///|
fn cmd_ack_hud_audit_missing(path : String, label : String) -> Unit {
  let obj = parse_json_obj(path)
  let hud = match obj.get("hud") {
    Some(Json::Object(m)) => m
    _ => die("Missing 'hud' object in '\{path}'")
  }
  let list = match hud.get("audit_violations") {
    Some(Json::Array(xs)) => xs
    _ => die("Missing 'hud.audit_violations' array in '\{path}'")
  }
  for item in list {
    let n = match item {
      Json::Object(m) => m
      _ => continue
    }
    match n.get("label") {
      Some(Json::String(s)) =>
        if s == label {
          die("hud.audit_violations unexpectedly contains label='\{label}'")
        }
      _ => ()
    }
  }
  println("MISSING_OK")
}
