///|
fn parse_ios_runtime_version(runtime_id : String) -> Array[Int32]? {
  let marker = ".iOS-"
  let idx = match runtime_id.find(marker) {
    Some(i) => i
    None => return None
  }
  let tail = runtime_id[idx + marker.length():].to_owned()
  if tail.length() == 0 {
    return None
  }
  let nums : Array[Int32] = []
  for part in tail.split("-") {
    match parse_nonneg_int(part.to_owned()) {
      Some(n) => nums.push(n)
      None => return None
    }
  }
  if nums.length() == 0 {
    None
  } else {
    Some(nums)
  }
}

///|
fn compare_version_desc(a : Array[Int32], b : Array[Int32]) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < n; i = i + 1 {
    if a[i] != b[i] {
      return if a[i] > b[i] { -1 } else { 1 }
    }
  }
  if a.length() == b.length() {
    0
  } else if a.length() > b.length() {
    -1
  } else {
    1
  }
}

///|
fn cmd_select_sim(info_mode : Bool, input_path : String) -> Unit {
  let raw = read_text_arg_or_stdin(input_path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse simctl JSON: \{err}")
  }
  let devices_obj = match root {
    Json::Object(m) =>
      match m.get("devices") {
        Some(Json::Object(d)) => d
        _ => die("Missing 'devices' object in simctl JSON")
      }
    _ => die("Expected top-level JSON object from simctl")
  }
  let entries : Array[(Array[Int32], String, Json)] = []
  for pair in devices_obj {
    let (runtime_id, val) = pair
    match parse_ios_runtime_version(runtime_id) {
      Some(ver) => if ver[0] >= 17 { entries.push((ver, runtime_id, val)) }
      None => ()
    }
  }
  entries.sort_by((a, b) => compare_version_desc(a.0, b.0))

  let mut first_udid = ""
  let mut first_name = ""
  let mut first_runtime = ""
  for entry in entries {
    let (_, runtime_id, val) = entry
    let arr = match val {
      Json::Array(xs) => xs
      _ => continue
    }
    for item in arr {
      let obj = match item {
        Json::Object(o) => o
        _ => continue
      }
      let name = match obj.get("name") {
        Some(Json::String(s)) => s
        _ => continue
      }
      let avail = match obj.get("isAvailable") {
        Some(Json::True) => true
        _ => false
      }
      if !name.has_prefix("iPhone") || !avail {
        continue
      }
      let udid = match obj.get("udid") {
        Some(Json::String(s)) => s
        _ => continue
      }
      let state = match obj.get("state") {
        Some(Json::String(s)) => s
        _ => ""
      }
      if first_udid.length() == 0 {
        first_udid = udid
        first_name = name
        first_runtime = runtime_id
      }
      if state == "Booted" {
        if info_mode {
          println("\{udid}\t\{name}\t\{runtime_id}")
        } else {
          println(udid)
        }
        return
      }
    }
  }
  if first_udid.length() == 0 {
    die("An available iPhone simulator (iOS 17+) is required")
  }
  if info_mode {
    println("\{first_udid}\t\{first_name}\t\{first_runtime}")
  } else {
    println(first_udid)
  }
}

///|
fn json_get_int(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Json::Number(d, ..)) => Some(d.to_int())
    _ => None
  }
}

///|
fn cmd_check_xcresult_summary(input_path : String) -> Unit {
  let raw = read_text_arg_or_stdin(input_path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse xcresult summary JSON: \{err}")
  }
  let obj = match root {
    Json::Object(m) => m
    _ => die("Expected top-level JSON object in xcresult summary")
  }
  let result = match obj.get("result") {
    Some(Json::String(s)) => s
    _ => die("Missing result in xcresult summary")
  }
  let passed = json_get_int(obj, "passedTests").unwrap_or(0)
  let total = json_get_int(obj, "totalTestCount").unwrap_or(0)
  eprintln("BasisUI XCTest summary: \{result} \{passed} of \{total}")
  let has_runtime_warnings = match obj.get("runtimeWarnings") {
    Some(Json::Array(xs)) => xs.length() > 0
    Some(Json::Null) | None => false
    Some(_) => true
  }
  if result != "Passed" ||
    passed <= 0 ||
    passed != total ||
    has_runtime_warnings {
    die("BasisUI XCTest failed or emitted runtime warnings: \{raw}")
  }
  println(passed.to_string())
}

///|
fn walk_test_cases(node : Json, out : Array[(String, String)]) -> Unit {
  match node {
    Json::Object(m) => {
      let node_type = match m.get("nodeType") {
        Some(Json::String(s)) => s
        _ => ""
      }
      if node_type == "Test Case" {
        let id = match m.get("nodeIdentifier") {
          Some(Json::String(s)) => s
          _ => ""
        }
        let res = match m.get("result") {
          Some(Json::String(s)) => s
          _ => ""
        }
        out.push((id, res))
      }
      match m.get("children") {
        Some(Json::Array(children)) =>
          for child in children {
            walk_test_cases(child, out)
          }
        _ => ()
      }
    }
    _ => ()
  }
}

///|
fn parse_objc_test_method(line : String) -> (String, String)? {
  if !line.has_prefix("-[") || !line.has_suffix("]") {
    return None
  }
  let inner = line[2:line.length() - 1].to_owned()
  let space = match inner.find(" ") {
    Some(i) => i
    None => return None
  }
  let cls = inner[0:space].to_owned()
  let name = inner[space + 1:].to_owned()
  if !is_valid_ident(cls) || !is_valid_ident(name) || !name.has_prefix("test") {
    return None
  }
  Some((cls, name))
}

///|
fn compare_pair_str(a : (String, String), b : (String, String)) -> Int32 {
  let c = a.0.compare(b.0)
  if c != 0 {
    c
  } else {
    a.1.compare(b.1)
  }
}

///|
fn cmd_check_xcresult_tests(
  custom_root_flag : String,
  nm_symbols_path : String,
  tests_json_path : String,
) -> Unit {
  let custom_root = custom_root_flag == "1"
  let raw = read_text_arg_or_stdin(tests_json_path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse xcresult tests JSON: \{err}")
  }
  let test_nodes = match root {
    Json::Object(m) =>
      match m.get("testNodes") {
        Some(Json::Array(xs)) => xs
        _ => die("Missing testNodes array in xcresult tests JSON")
      }
    _ => die("Expected top-level JSON object in xcresult tests JSON")
  }
  let cases : Array[(String, String)] = []
  for node in test_nodes {
    walk_test_cases(node, cases)
  }
  let case_strs = cases.map(c => "('\{c.0}', '\{c.1}')").join(", ")
  println("BasisUI XCTest discovered [\{case_strs}]")

  let expected_pairs : Array[(String, String)] = []
  for line in split_lines(read_text_file_strict(nm_symbols_path)) {
    match parse_objc_test_method(trim_ascii(line)) {
      Some((cls, name)) =>
        if !custom_root || cls == "BasisUICustomRootTests" {
          expected_pairs.push((cls + "/" + name, "Passed"))
        }
      None => ()
    }
  }
  let min_cases = if custom_root { 1 } else { 29 }
  cases.sort_by(compare_pair_str)
  expected_pairs.sort_by(compare_pair_str)
  let mut same = cases.length() == expected_pairs.length()
  if same {
    for i = 0; i < cases.length(); i = i + 1 {
      if cases[i].0 != expected_pairs[i].0 || cases[i].1 != expected_pairs[i].1 {
        same = false
        break
      }
    }
  }
  if expected_pairs.length() < min_cases || !same {
    die(
      "Missing, failed, or unknown BasisUIHostTests cases. Compiled=\{expected_pairs.length()} Executed=\{cases.length()}",
    )
  }
}

///|
fn is_valid_kv_digits(s : String, key : String) -> Bool {
  if !s.has_prefix(key + "=") {
    return false
  }
  parse_nonneg_int(s[key.length() + 1:].to_owned()) is Some(_)
}

///|
fn is_valid_custom_root_summary(summary : String) -> Bool {
  let parts = split_ws_tokens(summary)
  parts.length() == 9 &&
  parts[0] == "BASIS_UI_IOS_CUSTOM_ROOT" &&
  is_valid_kv_digits(parts[1], "depth") &&
  is_valid_kv_digits(parts[2], "views") &&
  is_valid_kv_digits(parts[3], "texts") &&
  is_valid_kv_digits(parts[4], "buttons") &&
  is_valid_kv_digits(parts[5], "press_ops") &&
  parts[6] == "reconnect=1" &&
  (parts[7] == "label_matched=0" || parts[7] == "label_matched=1") &&
  parts[8] == "clean=1"
}

///|
fn is_valid_decimal_str(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 {
    return false
  }
  let mut saw_digit = false
  for c in chars {
    if is_ascii_digit(c) {
      saw_digit = true
    } else if c != '.' {
      return false
    }
  }
  saw_digit
}

///|
fn is_valid_endurance_summary(summary : String) -> Bool {
  let parts = split_ws_tokens(summary)
  parts.length() == 7 &&
  parts[0] == "BASIS_UI_IOS_ENDURANCE" &&
  parts[1] == "rounds=200" &&
  parts[2] == "normal=100" &&
  parts[3] == "abrupt=100" &&
  parts[4] == "weak_remaining=0" &&
  parts[5].has_prefix("elapsed_ms=") &&
  is_valid_decimal_str(parts[5][11:].to_owned()) &&
  parts[6] == "clean=1"
}

///|
fn extract_after_marker(line : String, marker : String) -> String? {
  match line.find(marker) {
    Some(idx) => Some(trim_ascii(line[idx:].to_owned()))
    None => None
  }
}

///|
fn extract_payload_after(line : String, marker : String) -> String? {
  match line.find(marker) {
    Some(idx) => Some(trim_ascii(line[idx + marker.length():].to_owned()))
    None => None
  }
}

///|
fn walk_action_log_custom(value : Json, custom_lines : Array[String]) -> Unit {
  match value {
    Json::Object(m) =>
      if m.contains("testName") {
        match m.get("emittedOutput") {
          Some(Json::String(out)) =>
            for line in split_lines(out) {
              match extract_after_marker(line, "BASIS_UI_IOS_CUSTOM_ROOT ") {
                Some(s) => custom_lines.push(s)
                None => ()
              }
            }
          _ => ()
        }
      } else {
        for pair in m {
          walk_action_log_custom(pair.1, custom_lines)
        }
      }
    Json::Array(xs) =>
      for x in xs {
        walk_action_log_custom(x, custom_lines)
      }
    _ => ()
  }
}

///|
fn cmd_extract_xcresult_custom_root(
  require_label_flag : String,
  input_path : String,
) -> Unit {
  let require_label_match = require_label_flag == "1"
  let raw = read_text_arg_or_stdin(input_path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse xcresult action log JSON: \{err}")
  }
  let custom_lines : Array[String] = []
  walk_action_log_custom(root, custom_lines)
  if custom_lines.length() == 0 {
    die("Missing BASIS_UI_IOS_CUSTOM_ROOT summary in xcresult")
  }
  let summary = custom_lines[custom_lines.length() - 1]
  if !is_valid_custom_root_summary(summary) {
    die("Invalid BASIS_UI_IOS_CUSTOM_ROOT summary: \{summary}")
  }
  if require_label_match && !summary.contains("label_matched=1") {
    die("Expected label_matched=1 for custom root check, got: \{summary}")
  }
  println(summary)
}

///|
struct GoldenCollector {
  prefix : String
  out_path : String
  chunks : Array[String]
  mut collecting : Bool
  mut done : Bool
}

///|
fn walk_action_log_goldens(
  value : Json,
  collectors : Array[GoldenCollector],
  endurance_lines : Array[String],
  custom_lines : Array[String],
) -> Unit {
  match value {
    Json::Object(m) =>
      if m.contains("testName") {
        match m.get("emittedOutput") {
          Some(Json::String(out)) =>
            for line in split_lines(out) {
              match extract_after_marker(line, "BASIS_UI_IOS_ENDURANCE ") {
                Some(s) => endurance_lines.push(s)
                None => ()
              }
              match extract_after_marker(line, "BASIS_UI_IOS_CUSTOM_ROOT ") {
                Some(s) => custom_lines.push(s)
                None => ()
              }
              for col in collectors {
                if col.done {
                  continue
                }
                if line.contains("\{col.prefix}_BEGIN") {
                  col.chunks.clear()
                  col.collecting = true
                } else if line.contains("\{col.prefix}_END") && col.collecting {
                  col.collecting = false
                  col.done = true
                } else if col.collecting {
                  match extract_payload_after(line, "\{col.prefix}_B64 ") {
                    Some(chunk) => col.chunks.push(chunk)
                    None => ()
                  }
                }
              }
            }
          _ => ()
        }
      } else {
        for pair in m {
          walk_action_log_goldens(
            pair.1,
            collectors,
            endurance_lines,
            custom_lines,
          )
        }
      }
    Json::Array(xs) =>
      for x in xs {
        walk_action_log_goldens(x, collectors, endurance_lines, custom_lines)
      }
    _ => ()
  }
}

///|
fn cmd_extract_xcresult_goldens(
  out1 : String,
  out2 : String,
  out3 : String,
  input_path : String,
) -> Unit {
  let raw = read_text_arg_or_stdin(input_path)
  let root = @json.parse(raw) catch {
    err => die("Failed to parse xcresult action log JSON: \{err}")
  }
  let collectors : Array[GoldenCollector] = [
    {
      prefix: "BASIS_UI_GOLDEN",
      out_path: out1,
      chunks: [],
      collecting: false,
      done: false,
    },
    {
      prefix: "BASIS_UI_LIST_EDITOR_GOLDEN",
      out_path: out2,
      chunks: [],
      collecting: false,
      done: false,
    },
    {
      prefix: "BASIS_UI_NAV_CANVAS_GOLDEN",
      out_path: out3,
      chunks: [],
      collecting: false,
      done: false,
    },
  ]
  let endurance_lines : Array[String] = []
  let custom_lines : Array[String] = []
  walk_action_log_goldens(root, collectors, endurance_lines, custom_lines)
  for col in collectors {
    if !col.done || col.chunks.length() == 0 {
      die(
        "Failed to extract \{col.prefix}_B64 payload from BasisUIHostTests xcresult",
      )
    }
    let decoded = @base64.decode(col.chunks.join(""), ignore_whitespace=true) catch {
      _ => die("Invalid base64 payload for \{col.prefix}")
    }
    let _utf8 = @utf8.decode(decoded) catch {
      _ => die("Invalid UTF-8 payload for \{col.prefix}")
    }
    write_bytes_file(col.out_path, decoded)
  }
  if endurance_lines.length() == 0 ||
    !is_valid_endurance_summary(endurance_lines[endurance_lines.length() - 1]) {
    die("Missing or invalid BASIS_UI_IOS_ENDURANCE summary in xcresult")
  }
  if custom_lines.length() == 0 ||
    !is_valid_custom_root_summary(custom_lines[custom_lines.length() - 1]) {
    die("Missing or invalid BASIS_UI_IOS_CUSTOM_ROOT summary in xcresult")
  }
  println(endurance_lines[endurance_lines.length() - 1])
  println(custom_lines[custom_lines.length() - 1])
}
