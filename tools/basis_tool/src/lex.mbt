///|
fn is_ascii_alpha(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_ident_start(c : Char) -> Bool {
  is_ascii_alpha(c) || c == '_'
}

///|
fn is_ident_char(c : Char) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == '_'
}

///|
fn is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn is_valid_ident(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 || !is_ident_start(chars[0]) {
    return false
  }
  for i = 1; i < chars.length(); i = i + 1 {
    if !is_ident_char(chars[i]) {
      return false
    }
  }
  true
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let chars = text.to_array()
  let mut start = 0
  let n = chars.length()
  let mut i = 0
  while i < n {
    if chars[i] == '\n' {
      let end = if i > start && chars[i - 1] == '\r' { i - 1 } else { i }
      out.push(String::from_array(chars[start:end]))
      start = i + 1
    } else if chars[i] == '\r' {
      out.push(String::from_array(chars[start:i]))
      start = i + 1
    }
    i += 1
  }
  if start < n {
    out.push(String::from_array(chars[start:n]))
  }
  out
}

///|
fn trim_ascii(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && is_ws(chars[start]) {
    start += 1
  }
  while end > start && is_ws(chars[end - 1]) {
    end -= 1
  }
  String::from_array(chars[start:end])
}

///|
fn trim_left_ascii(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  while start < chars.length() && is_ws(chars[start]) {
    start += 1
  }
  String::from_array(chars[start:])
}

///|
fn parse_nonneg_int(s : String) -> Int32? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc : Int64 = 0L
  for c in chars {
    if !is_ascii_digit(c) {
      return None
    }
    acc = acc * 10L + (c.to_int() - '0'.to_int()).to_int64()
    if acc > 2147483647L {
      return None
    }
  }
  Some(acc.to_int())
}

///|
fn strip_line_comment(line : String) -> String {
  let chars = line.to_array()
  let n = chars.length()
  for i = 0; i < n; i = i + 1 {
    if i + 1 < n && chars[i] == '/' && chars[i + 1] == '/' {
      return String::from_array(chars[0:i])
    }
  }
  line
}

///|
fn strip_comments_and_strings_line(line : String) -> String {
  if trim_left_ascii(line).has_prefix("#|") {
    return ""
  }
  let chars = line.to_array()
  let n = chars.length()
  let out = StringBuilder()
  // Stack entries: (is_str, brace_depth)
  let stack : Array[(Bool, Int32)] = [(false, 0)]
  let mut i = 0
  while i < n {
    let top_idx = stack.length() - 1
    let (is_str, depth) = stack[top_idx]
    let ch = chars[i]
    if is_str {
      if ch == '\\' {
        if i + 1 < n && chars[i + 1] == '{' {
          out.write_char(' ')
          stack.push((false, 1))
          i += 2
          continue
        }
        i += 2
        continue
      }
      if ch == '"' {
        out.write_string("\"\"")
        let _popped = stack.pop()
        i += 1
        continue
      }
      i += 1
      continue
    }
    if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
      break
    }
    if ch == '"' {
      stack.push((true, 0))
      i += 1
      continue
    }
    if ch == '\'' {
      out.write_string("''")
      i += 1
      let mut escaped = false
      while i < n {
        let c = chars[i]
        if escaped {
          escaped = false
        } else if c == '\\' {
          escaped = true
        } else if c == '\'' {
          i += 1
          break
        }
        i += 1
      }
      continue
    }
    if ch == '{' && stack.length() > 1 {
      stack[top_idx] = (false, depth + 1)
      out.write_char(ch)
      i += 1
      continue
    }
    if ch == '}' && stack.length() > 1 {
      let next_depth = depth - 1
      if next_depth == 0 {
        out.write_char(' ')
        let _popped = stack.pop()
      } else {
        stack[top_idx] = (false, next_depth)
        out.write_char(ch)
      }
      i += 1
      continue
    }
    out.write_char(ch)
    i += 1
  }
  out.to_string()
}

///|
fn replace_first(
  haystack : String,
  needle : String,
  replacement : String,
) -> (String, Bool) {
  match haystack.find(needle) {
    None => (haystack, false)
    Some(idx) => {
      let h = haystack
      let prefix = h[0:idx].to_owned()
      let suffix = h[idx + needle.length():].to_owned()
      (prefix + replacement + suffix, true)
    }
  }
}

///|
fn contains_word_prefix(text : String, prefix : String) -> Bool {
  let chars = text.to_array()
  let pat = prefix.to_array()
  let n = chars.length()
  let m = pat.length()
  if m == 0 || m > n {
    return false
  }
  for i = 0; i <= n - m; i = i + 1 {
    if i > 0 && is_ident_char(chars[i - 1]) {
      continue
    }
    let mut ok = true
    for j = 0; j < m; j = j + 1 {
      if chars[i + j] != pat[j] {
        ok = false
        break
      }
    }
    if ok {
      return true
    }
  }
  false
}

///|
fn has_pub_fn_def(cleaned_src : String, fn_name : String) -> Bool {
  let pat = fn_name.to_array()
  for raw_line in split_lines(cleaned_src) {
    let chars = trim_left_ascii(raw_line).to_array()
    let mut i = 0
    if chars.length() < 6 {
      continue
    }
    if !(chars[0] == 'p' &&
      chars[1] == 'u' &&
      chars[2] == 'b' &&
      is_ws(chars[3])) {
      continue
    }
    i = 3
    while i < chars.length() && is_ws(chars[i]) {
      i += 1
    }
    if i + 2 >= chars.length() ||
      !(chars[i] == 'f' && chars[i + 1] == 'n' && is_ws(chars[i + 2])) {
      continue
    }
    i += 2
    while i < chars.length() && is_ws(chars[i]) {
      i += 1
    }
    if i + pat.length() > chars.length() {
      continue
    }
    let mut matched = true
    for j = 0; j < pat.length(); j = j + 1 {
      if chars[i + j] != pat[j] {
        matched = false
        break
      }
    }
    if !matched {
      continue
    }
    i += pat.length()
    while i < chars.length() && is_ws(chars[i]) {
      i += 1
    }
    if i < chars.length() && chars[i] == '(' {
      return true
    }
  }
  false
}
