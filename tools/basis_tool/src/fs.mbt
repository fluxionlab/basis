///|
extern "C" fn c_last_errno() -> Int32 = "basis_tool_last_errno"

///|
#borrow(path)
extern "C" fn c_read_file(path : Bytes) -> Bytes = "basis_tool_read_file"

///|
extern "C" fn c_read_stdin() -> Bytes = "basis_tool_read_stdin"

///|
#borrow(path, data)
extern "C" fn c_write_file(path : Bytes, data : Bytes) -> Int32 = "basis_tool_write_file"

///|
#borrow(path)
extern "C" fn c_path_kind(path : Bytes) -> Int32 = "basis_tool_path_kind"

///|
#borrow(path)
extern "C" fn c_list_dir(path : Bytes) -> Bytes = "basis_tool_list_dir"

///|
#borrow(path)
extern "C" fn c_mkdir_p(path : Bytes) -> Int32 = "basis_tool_mkdir_p"

///|
#borrow(path)
extern "C" fn c_realpath(path : Bytes) -> Bytes = "basis_tool_realpath"

///|
#borrow(msg)
extern "C" fn c_print_stderr(msg : Bytes) -> Unit = "basis_tool_print_stderr"

///|
extern "C" fn c_now_ms() -> Int64 = "basis_tool_now_ms"

///|
#borrow(path)
extern "C" fn c_stat_entry(path : Bytes) -> Bytes = "basis_tool_stat_entry"

///|
fn eprintln(msg : String) -> Unit {
  c_print_stderr(@utf8.encode(msg))
}

///|
fn[T] die(msg : String, code~ : Int32 = 1) -> T {
  eprintln(msg)
  @env.exit(code)
}

///|
fn read_text_file_strict(path : String) -> String {
  let bytes = c_read_file(@utf8.encode(path))
  let err = c_last_errno()
  if err != 0 {
    die("error: failed to read file '\{path}' (errno=\{err})")
  }
  @utf8.decode(bytes) catch {
    _ => die("error: invalid UTF-8 in file '\{path}'")
  }
}

///|
fn read_stdin_text() -> String {
  let bytes = c_read_stdin()
  let err = c_last_errno()
  if err != 0 {
    die("error: failed to read stdin (errno=\{err})")
  }
  @utf8.decode_lossy(bytes)
}

///|
fn write_bytes_file(path : String, data : Bytes) -> Unit {
  if c_write_file(@utf8.encode(path), data) != 0 {
    let err = c_last_errno()
    die("error: failed to write file '\{path}' (errno=\{err})")
  }
}

///|
fn write_text_file(path : String, text : String) -> Unit {
  write_bytes_file(path, @utf8.encode(text))
}

///|
fn is_file(path : String) -> Bool {
  c_path_kind(@utf8.encode(path)) == 1
}

///|
fn mkdir_p(path : String) -> Unit {
  if c_mkdir_p(@utf8.encode(path)) != 0 {
    let err = c_last_errno()
    die("error: failed to create directory '\{path}' (errno=\{err})")
  }
}

///|
fn realpath_opt(path : String) -> String? {
  let bytes = c_realpath(@utf8.encode(path))
  if c_last_errno() != 0 {
    return None
  }
  Some(@utf8.decode_lossy(bytes))
}

///|
fn list_dir_sorted(path : String) -> Array[String] {
  let raw = c_list_dir(@utf8.encode(path))
  if c_last_errno() != 0 {
    die("error: failed to list directory '\{path}'")
  }
  let out : Array[String] = []
  let mut start = 0
  let n = raw.length()
  for i = 0; i < n; i = i + 1 {
    if raw[i] == b'\x00' {
      if i > start {
        out.push(@utf8.decode_lossy(raw[start:i]))
      }
      start = i + 1
    }
  }
  out.sort()
  out
}

///|
fn join_path(a : String, b : String) -> String {
  if a.length() == 0 {
    return b
  }
  if b.length() == 0 {
    return a
  }
  if b.has_prefix("/") {
    return b
  }
  if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn read_text_arg_or_stdin(path : String) -> String {
  if path == "-" {
    read_stdin_text()
  } else {
    read_text_file_strict(path)
  }
}

///|
fn read_bytes_arg_or_stdin(path : String) -> Bytes {
  if path == "-" {
    let bytes = c_read_stdin()
    let err = c_last_errno()
    if err != 0 {
      die("error: failed to read stdin (errno=\{err})")
    }
    bytes
  } else {
    let bytes = c_read_file(@utf8.encode(path))
    let err = c_last_errno()
    if err != 0 {
      die("error: failed to read file '\{path}' (errno=\{err})")
    }
    bytes
  }
}

///|
fn now_ms() -> Int64 {
  c_now_ms()
}

///|
struct EntryStat {
  kind : Int32
  size : Int64
  mtime_sec : Int64
  mtime_nsec : Int64
  ino : UInt64
}

///|
fn parse_i64_decimal(s : String) -> Int64? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut neg = false
  let mut i = 0
  if chars[0] == '-' {
    neg = true
    i = 1
    if i >= chars.length() {
      return None
    }
  }
  let mut acc : Int64 = 0L
  while i < chars.length() {
    let c = chars[i]
    if c < '0' || c > '9' {
      return None
    }
    let d = (c.to_int() - '0'.to_int()).to_int64()
    acc = acc * 10L + d
    i += 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn parse_u64_decimal(s : String) -> UInt64? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc : UInt64 = 0UL
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    let d = (c.to_int() - '0'.to_int()).to_uint64()
    acc = acc * 10UL + d
  }
  Some(acc)
}

///|
fn stat_entry_opt(path : String) -> EntryStat? {
  let raw = c_stat_entry(@utf8.encode(path))
  if c_last_errno() != 0 {
    return None
  }
  let line = @utf8.decode_lossy(raw)
  let parts = split_ws_tokens(line)
  if parts.length() != 5 {
    return None
  }
  let kind = match parse_nonneg_int(parts[0]) {
    Some(v) => v
    None => return None
  }
  let size = match parse_i64_decimal(parts[1]) {
    Some(v) => v
    None => return None
  }
  let mtime_sec = match parse_i64_decimal(parts[2]) {
    Some(v) => v
    None => return None
  }
  let mtime_nsec = match parse_i64_decimal(parts[3]) {
    Some(v) => v
    None => return None
  }
  let ino = match parse_u64_decimal(parts[4]) {
    Some(v) => v
    None => return None
  }
  Some({ kind, size, mtime_sec, mtime_nsec, ino })
}
