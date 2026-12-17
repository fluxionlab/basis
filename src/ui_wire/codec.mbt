///|
const MAX_ALIGNED_LEN : Int32 = 0x7ffffff8

///|
fn checked_align8(n : Int32) -> Int32 raise WireError {
  if n < 0 || n > MAX_ALIGNED_LEN {
    raise WireError::InvalidPayload("encoded length overflow")
  }
  let rem = n & 7
  if rem == 0 {
    n
  } else {
    n + (8 - rem)
  }
}

///|
fn write_u16_le(buf : @buffer.Buffer, v : Int32) -> Unit {
  buf.write_byte((v & 0xff).to_byte())
  buf.write_byte(((v >> 8) & 0xff).to_byte())
}

///|
fn write_u32_le(buf : @buffer.Buffer, v : UInt32) -> Unit {
  buf.write_uint_le(v)
}

///|
fn write_zero_pad(buf : @buffer.Buffer, count : Int32) -> Unit {
  for i = 0; i < count; i = i + 1 {
    buf.write_byte(b'\x00')
  }
}

///|
fn read_u16_le(bytes : Bytes, offset : Int32) -> Int32 {
  bytes[offset].to_int() | (bytes[offset + 1].to_int() << 8)
}

///|
fn read_i32_le(bytes : Bytes, offset : Int32) -> Int32 {
  bytes[offset].to_int() |
  (bytes[offset + 1].to_int() << 8) |
  (bytes[offset + 2].to_int() << 16) |
  (bytes[offset + 3].to_int() << 24)
}

///|
fn read_u32_le(bytes : Bytes, offset : Int32) -> UInt32 {
  read_i32_le(bytes, offset).reinterpret_as_uint()
}

///|
fn read_f64_le(bytes : Bytes, offset : Int32) -> Double {
  let lo = read_u32_le(bytes, offset).to_uint64()
  let hi = read_u32_le(bytes, offset + 4).to_uint64()
  let bits = lo | (hi << 32)
  bits.reinterpret_as_double()
}

///|
fn check_zero_pad(
  bytes : Bytes,
  start : Int32,
  end : Int32,
) -> Unit raise WireError {
  for i = start; i < end; i = i + 1 {
    if bytes[i] != b'\x00' {
      raise WireError::NonZeroReserved(i)
    }
  }
}

///|
fn validate_utf16_string(s : String) -> Unit raise WireError {
  let n = s.length()
  let mut i = 0
  while i < n {
    let u = s[i].to_int()
    if u >= 0xd800 && u <= 0xdbff {
      if i + 1 >= n {
        raise WireError::InvalidUtf16(i)
      }
      let next = s[i + 1].to_int()
      if next < 0xdc00 || next > 0xdfff {
        raise WireError::InvalidUtf16(i)
      }
      i = i + 2
    } else if u >= 0xdc00 && u <= 0xdfff {
      raise WireError::InvalidUtf16(i)
    } else {
      i = i + 1
    }
  }
}

///|
fn validate_utf16le_bytes(
  bytes : Bytes,
  start : Int32,
  units : Int32,
) -> Unit raise WireError {
  let mut i = 0
  while i < units {
    let off = start + i * 2
    let u = read_u16_le(bytes, off)
    if u >= 0xd800 && u <= 0xdbff {
      if i + 1 >= units {
        raise WireError::InvalidUtf16(off)
      }
      let next = read_u16_le(bytes, off + 2)
      if next < 0xdc00 || next > 0xdfff {
        raise WireError::InvalidUtf16(off)
      }
      i = i + 2
    } else if u >= 0xdc00 && u <= 0xdfff {
      raise WireError::InvalidUtf16(off)
    } else {
      i = i + 1
    }
  }
}

///|
fn decode_utf16le_slice(
  bytes : Bytes,
  start : Int32,
  units : Int32,
  record_end : Int32,
) -> String raise WireError {
  if units < 0 {
    raise WireError::InvalidPayload("negative utf16 unit count")
  }
  let avail = record_end - start
  if avail < 0 || units > avail / 2 {
    raise WireError::RecordTruncated(start)
  }
  let byte_len = units * 2
  let expected_avail = checked_align8(byte_len)
  if expected_avail != avail {
    raise WireError::LengthMismatch(expected=expected_avail, actual=avail)
  }
  check_zero_pad(bytes, start + byte_len, record_end)
  if units == 0 {
    return ""
  }
  validate_utf16le_bytes(bytes, start, units)
  @utf16.decode(bytes[start:start + byte_len], endianness=Little) catch {
    _ => raise WireError::InvalidUtf16(start)
  }
}

///|
fn decode_utf16le_pair(
  bytes : Bytes,
  start : Int32,
  units_a : Int32,
  units_b : Int32,
  record_end : Int32,
) -> (String, String) raise WireError {
  if units_a < 0 || units_b < 0 {
    raise WireError::InvalidPayload("negative utf16 unit count")
  }
  let avail = record_end - start
  let avail_units = avail / 2
  if avail < 0 || units_a > avail_units || units_b > avail_units - units_a {
    raise WireError::RecordTruncated(start)
  }
  let bytes_a = units_a * 2
  let bytes_b = units_b * 2
  let total_bytes = bytes_a + bytes_b
  let expected_avail = checked_align8(total_bytes)
  if expected_avail != avail {
    raise WireError::LengthMismatch(expected=expected_avail, actual=avail)
  }
  check_zero_pad(bytes, start + total_bytes, record_end)
  let str_a = if units_a == 0 {
    ""
  } else {
    validate_utf16le_bytes(bytes, start, units_a)
    @utf16.decode(bytes[start:start + bytes_a], endianness=Little) catch {
      _ => raise WireError::InvalidUtf16(start)
    }
  }
  let start_b = start + bytes_a
  let str_b = if units_b == 0 {
    ""
  } else {
    validate_utf16le_bytes(bytes, start_b, units_b)
    @utf16.decode(bytes[start_b:start_b + bytes_b], endianness=Little) catch {
      _ => raise WireError::InvalidUtf16(start_b)
    }
  }
  (str_a, str_b)
}

///|
fn write_record_header(
  buf : @buffer.Buffer,
  opcode : Int32,
  record_len : Int32,
) -> Unit {
  write_u16_le(buf, opcode)
  write_u16_le(buf, 0)
  buf.write_int_le(record_len)
}

///|
fn binary_search_i32(sorted : Array[Int32], target : Int32) -> Bool {
  let mut lo = 0
  let mut hi = sorted.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let v = sorted[mid]
    if v == target {
      return true
    } else if v < target {
      lo = mid + 1
    } else {
      hi = mid - 1
    }
  }
  false
}

///|
fn check_locus_finite_rect(
  bytes : Bytes,
  off : Int32,
) -> Unit raise WireError {
  let x = read_f64_le(bytes, off)
  let y = read_f64_le(bytes, off + 8)
  let w = read_f64_le(bytes, off + 16)
  let h = read_f64_le(bytes, off + 24)
  if !is_finite(x) ||
    !is_finite(y) ||
    !is_finite(w) ||
    w < 0.0 ||
    !is_finite(h) ||
    h < 0.0 ||
    !is_finite(x + w) ||
    !is_finite(y + h) {
    raise WireError::InvalidPayload("invalid locus wire rect")
  }
}

///|
fn parse_locus_rect(
  bytes : Bytes,
  off : Int32,
  remaining : Int32,
) -> Int32 raise WireError {
  if remaining < 32 {
    raise WireError::InvalidPayload("truncated locus wire rect")
  }
  check_locus_finite_rect(bytes, off)
  32
}

///|
fn parse_locus_corner_radii(
  bytes : Bytes,
  off : Int32,
  remaining : Int32,
) -> Int32 raise WireError {
  if remaining < 64 {
    raise WireError::InvalidPayload("truncated locus corner radii")
  }
  for i = 0; i < 4; i = i + 1 {
    let rx = read_f64_le(bytes, off + i * 16)
    let ry = read_f64_le(bytes, off + i * 16 + 8)
    if !is_finite(rx) ||
      rx < 0.0 ||
      !is_finite(ry) ||
      ry < 0.0 ||
      (rx == 0.0) != (ry == 0.0) {
      raise WireError::InvalidPayload("invalid locus corner radii")
    }
  }
  64
}

///|
fn parse_locus_rounded_rect(
  bytes : Bytes,
  off : Int32,
  remaining : Int32,
) -> Int32 raise WireError {
  let c1 = parse_locus_rect(bytes, off, remaining)
  let c2 = parse_locus_corner_radii(bytes, off + c1, remaining - c1)
  c1 + c2
}

///|
fn parse_locus_color(
  bytes : Bytes,
  off : Int32,
  remaining : Int32,
) -> Int32 raise WireError {
  if remaining < 32 {
    raise WireError::InvalidPayload("truncated locus color")
  }
  let r = read_f64_le(bytes, off)
  let g = read_f64_le(bytes, off + 8)
  let b = read_f64_le(bytes, off + 16)
  let a = read_f64_le(bytes, off + 24)
  if !is_finite(r) ||
    r < 0.0 ||
    r > 1.0 ||
    !is_finite(g) ||
    g < 0.0 ||
    g > 1.0 ||
    !is_finite(b) ||
    b < 0.0 ||
    b > 1.0 ||
    !is_finite(a) ||
    a < 0.0 ||
    a > 1.0 {
    raise WireError::InvalidPayload("invalid locus color")
  }
  32
}

///|
fn parse_locus_paint(
  bytes : Bytes,
  off : Int32,
  remaining : Int32,
) -> Int32 raise WireError {
  if remaining < 8 {
    raise WireError::InvalidPayload("truncated locus paint")
  }
  let kind = read_i32_le(bytes, off)
  let aux = read_i32_le(bytes, off + 4)
  let mut cur = 8
  match kind {
    0 => {
      if aux != 0 {
        raise WireError::InvalidPayload("non-zero locus Paint::None aux")
      }
      cur
    }
    1 => {
      if aux != 0 {
        raise WireError::InvalidPayload("non-zero locus Paint::Solid aux")
      }
      cur = cur + parse_locus_color(bytes, off + cur, remaining - cur)
      cur
    }
    2 => {
      if aux < 0 || remaining - cur < 32 {
        raise WireError::InvalidPayload("invalid locus LinearGradient")
      }
      for i = 0; i < 4; i = i + 1 {
        if !is_finite(read_f64_le(bytes, off + cur + i * 8)) {
          raise WireError::InvalidPayload("non-finite locus LinearGradient coord")
        }
      }
      cur = cur + 32
      if aux > (remaining - cur) / 40 {
        raise WireError::InvalidPayload("truncated locus LinearGradient stops")
      }
      for _i = 0; _i < aux; _i = _i + 1 {
        let stop_off = read_f64_le(bytes, off + cur)
        if !is_finite(stop_off) || stop_off < 0.0 || stop_off > 1.0 {
          raise WireError::InvalidPayload("invalid locus gradient stop offset")
        }
        cur = cur + 8
        cur = cur + parse_locus_color(bytes, off + cur, remaining - cur)
      }
      cur
    }
    3 => {
      if aux < 0 || remaining - cur < 24 {
        raise WireError::InvalidPayload("invalid locus RadialGradient")
      }
      let cx = read_f64_le(bytes, off + cur)
      let cy = read_f64_le(bytes, off + cur + 8)
      let rad = read_f64_le(bytes, off + cur + 16)
      if !is_finite(cx) || !is_finite(cy) || !is_finite(rad) || rad < 0.0 {
        raise WireError::InvalidPayload("invalid locus RadialGradient params")
      }
      cur = cur + 24
      if aux > (remaining - cur) / 40 {
        raise WireError::InvalidPayload("truncated locus RadialGradient stops")
      }
      for _i = 0; _i < aux; _i = _i + 1 {
        let stop_off = read_f64_le(bytes, off + cur)
        if !is_finite(stop_off) || stop_off < 0.0 || stop_off > 1.0 {
          raise WireError::InvalidPayload("invalid locus gradient stop offset")
        }
        cur = cur + 8
        cur = cur + parse_locus_color(bytes, off + cur, remaining - cur)
      }
      cur
    }
    _ => raise WireError::InvalidPayload("unknown locus paint kind")
  }
}

///|
fn parse_locus_stroke(
  bytes : Bytes,
  off : Int32,
  remaining : Int32,
) -> Int32 raise WireError {
  if remaining < 32 {
    raise WireError::InvalidPayload("truncated locus stroke")
  }
  let width = read_f64_le(bytes, off)
  let miter = read_f64_le(bytes, off + 8)
  let cap = read_i32_le(bytes, off + 16)
  let join = read_i32_le(bytes, off + 20)
  let align = read_i32_le(bytes, off + 24)
  let pad = read_i32_le(bytes, off + 28)
  if !is_finite(width) ||
    width < 0.0 ||
    !is_finite(miter) ||
    miter < 0.0 ||
    cap < 0 ||
    cap > 2 ||
    join < 0 ||
    join > 2 ||
    align < 0 ||
    align > 2 ||
    pad != 0 {
    raise WireError::InvalidPayload("invalid locus stroke fields")
  }
  let pc = parse_locus_paint(bytes, off + 32, remaining - 32)
  32 + pc
}

///|
fn parse_locus_vector_path(
  bytes : Bytes,
  off : Int32,
  remaining : Int32,
) -> Int32 raise WireError {
  if remaining < 8 {
    raise WireError::InvalidPayload("truncated locus vector path")
  }
  let fill_rule = read_i32_le(bytes, off)
  let cmd_count = read_i32_le(bytes, off + 4)
  if (fill_rule != 0 && fill_rule != 1) || cmd_count < 0 {
    raise WireError::InvalidPayload("invalid locus vector path header")
  }
  let mut cur = 8
  for _i = 0; _i < cmd_count; _i = _i + 1 {
    if remaining - cur < 8 {
      raise WireError::InvalidPayload("truncated locus path command")
    }
    let tag = read_i32_le(bytes, off + cur)
    let pad = read_i32_le(bytes, off + cur + 4)
    if pad != 0 {
      raise WireError::InvalidPayload("non-zero locus path command pad")
    }
    cur = cur + 8
    let pts = match tag {
      0 | 1 => 1
      2 => 2
      3 => 3
      4 => 0
      _ => raise WireError::InvalidPayload("unknown locus path command tag")
    }
    let need = pts * 16
    if remaining - cur < need {
      raise WireError::InvalidPayload("truncated locus path coordinates")
    }
    for _j = 0; _j < pts; _j = _j + 1 {
      let px = read_f64_le(bytes, off + cur)
      let py = read_f64_le(bytes, off + cur + 8)
      if !is_finite(px) || !is_finite(py) {
        raise WireError::InvalidPayload("non-finite locus path coordinate")
      }
      cur = cur + 16
    }
  }
  cur
}

///|
fn validate_locus_wire_v1(
  bytes : Bytes,
  start : Int32,
  wire_len : Int32,
  active_text_ids : Array[Int32],
) -> Unit raise WireError {
  if wire_len == 0 {
    return
  }
  if wire_len < 24 || (wire_len & 7) != 0 {
    raise WireError::BadAlignment(wire_len)
  }
  if start < 0 || wire_len > bytes.length() - start {
    raise WireError::RecordTruncated(start)
  }
  let magic = read_u32_le(bytes, start)
  if magic != LOCUS_WIRE_MAGIC {
    raise WireError::InvalidPayload("invalid locus wire magic")
  }
  let version = read_i32_le(bytes, start + 4)
  if version != LOCUS_WIRE_VERSION {
    raise WireError::InvalidPayload("unsupported locus wire version")
  }
  let damage_count = read_i32_le(bytes, start + 8)
  let command_count = read_i32_le(bytes, start + 12)
  let byte_length = read_i32_le(bytes, start + 16)
  let flags = read_i32_le(bytes, start + 20)
  if damage_count < 0 || command_count < 0 {
    raise WireError::InvalidPayload("negative locus wire count")
  }
  if byte_length != wire_len {
    raise WireError::LengthMismatch(expected=wire_len, actual=byte_length)
  }
  if (flags & LOCUS_WIRE_FLAG_PIXEL_SNAPPED.lnot()) != 0 {
    raise WireError::InvalidPayload("unknown locus wire flags")
  }
  let end = start + wire_len
  let mut cursor = start + 24
  if damage_count > (end - cursor) / 32 {
    raise WireError::RecordTruncated(cursor)
  }
  for i = 0; i < damage_count; i = i + 1 {
    check_locus_finite_rect(bytes, cursor)
    cursor = cursor + 32
  }
  // Stack kinds: 1=Transform, 2=Clip, 3=OpacityLayer
  let stack : Array[Int32] = []
  for i = 0; i < command_count; i = i + 1 {
    if end - cursor < 8 {
      raise WireError::RecordTruncated(cursor)
    }
    let op = read_i32_le(bytes, cursor)
    let rec_bytes = read_i32_le(bytes, cursor + 4)
    if rec_bytes < 8 || (rec_bytes & 7) != 0 || rec_bytes > end - cursor {
      raise WireError::InvalidPayload("invalid locus wire record length")
    }
    let payload_off = cursor + 8
    let payload_len = rec_bytes - 8
    match op {
      1 => {
        // PushTransform
        if rec_bytes != 56 {
          raise WireError::LengthMismatch(expected=56, actual=rec_bytes)
        }
        for j = 0; j < 6; j = j + 1 {
          if !is_finite(read_f64_le(bytes, payload_off + j * 8)) {
            raise WireError::InvalidPayload("non-finite locus transform")
          }
        }
        stack.push(1)
      }
      2 => {
        // PopTransform
        if rec_bytes != 8 {
          raise WireError::LengthMismatch(expected=8, actual=rec_bytes)
        }
        match stack.pop() {
          Some(1) => ()
          _ => raise WireError::InvalidPayload("unbalanced locus PopTransform")
        }
      }
      3 => {
        // PushClipRect
        if rec_bytes != 40 {
          raise WireError::LengthMismatch(expected=40, actual=rec_bytes)
        }
        let c = parse_locus_rect(bytes, payload_off, payload_len)
        if c != payload_len {
          raise WireError::InvalidPayload("trailing bytes in PushClipRect")
        }
        stack.push(2)
      }
      4 => {
        // PushClipRoundedRect
        if rec_bytes != 104 {
          raise WireError::LengthMismatch(expected=104, actual=rec_bytes)
        }
        let c = parse_locus_rounded_rect(bytes, payload_off, payload_len)
        if c != payload_len {
          raise WireError::InvalidPayload(
            "trailing bytes in PushClipRoundedRect",
          )
        }
        stack.push(2)
      }
      5 => {
        // PushClipPath
        let c = parse_locus_vector_path(bytes, payload_off, payload_len)
        if c != payload_len {
          raise WireError::InvalidPayload("trailing bytes in PushClipPath")
        }
        stack.push(2)
      }
      6 => {
        // PopClip
        if rec_bytes != 8 {
          raise WireError::LengthMismatch(expected=8, actual=rec_bytes)
        }
        match stack.pop() {
          Some(2) => ()
          _ => raise WireError::InvalidPayload("unbalanced locus PopClip")
        }
      }
      7 => {
        // PushOpacityLayer
        if rec_bytes != 56 {
          raise WireError::LengthMismatch(expected=56, actual=rec_bytes)
        }
        let opacity = read_f64_le(bytes, payload_off)
        if !is_finite(opacity) || opacity < 0.0 || opacity > 1.0 {
          raise WireError::InvalidPayload("invalid locus opacity")
        }
        ignore(parse_locus_rect(bytes, payload_off + 8, payload_len - 8))
        let blend = read_i32_le(bytes, payload_off + 40)
        let pad = read_i32_le(bytes, payload_off + 44)
        if blend < 0 || blend > 9 || pad != 0 {
          raise WireError::InvalidPayload("invalid locus opacity layer fields")
        }
        stack.push(3)
      }
      8 => {
        // PopOpacityLayer
        if rec_bytes != 8 {
          raise WireError::LengthMismatch(expected=8, actual=rec_bytes)
        }
        match stack.pop() {
          Some(3) => ()
          _ =>
            raise WireError::InvalidPayload("unbalanced locus PopOpacityLayer")
        }
      }
      9 => {
        // DrawRectFill
        let c1 = parse_locus_rect(bytes, payload_off, payload_len)
        let c2 = parse_locus_paint(bytes, payload_off + c1, payload_len - c1)
        if c1 + c2 != payload_len {
          raise WireError::InvalidPayload("trailing bytes in DrawRectFill")
        }
      }
      10 => {
        // DrawRectStroke
        let c1 = parse_locus_rect(bytes, payload_off, payload_len)
        let c2 = parse_locus_stroke(bytes, payload_off + c1, payload_len - c1)
        if c1 + c2 != payload_len {
          raise WireError::InvalidPayload("trailing bytes in DrawRectStroke")
        }
      }
      11 => {
        // DrawRoundedRectFill
        let c1 = parse_locus_rounded_rect(bytes, payload_off, payload_len)
        let c2 = parse_locus_paint(bytes, payload_off + c1, payload_len - c1)
        if c1 + c2 != payload_len {
          raise WireError::InvalidPayload(
            "trailing bytes in DrawRoundedRectFill",
          )
        }
      }
      12 => {
        // DrawRoundedRectStroke
        let c1 = parse_locus_rounded_rect(bytes, payload_off, payload_len)
        let c2 = parse_locus_stroke(bytes, payload_off + c1, payload_len - c1)
        if c1 + c2 != payload_len {
          raise WireError::InvalidPayload(
            "trailing bytes in DrawRoundedRectStroke",
          )
        }
      }
      13 => {
        // DrawBoxShadow (176 bytes)
        if rec_bytes != 176 {
          raise WireError::LengthMismatch(expected=176, actual=rec_bytes)
        }
        let c1 = parse_locus_rounded_rect(bytes, payload_off, payload_len)
        let ox = read_f64_le(bytes, payload_off + c1)
        let oy = read_f64_le(bytes, payload_off + c1 + 8)
        let blur = read_f64_le(bytes, payload_off + c1 + 16)
        let spread = read_f64_le(bytes, payload_off + c1 + 24)
        if !is_finite(ox) ||
          !is_finite(oy) ||
          !is_finite(blur) ||
          blur < 0.0 ||
          !is_finite(spread) {
          raise WireError::InvalidPayload("invalid DrawBoxShadow metrics")
        }
        ignore(
          parse_locus_color(bytes, payload_off + c1 + 32, payload_len - c1 - 32),
        )
        let inset = read_i32_le(bytes, payload_off + c1 + 64)
        let pad = read_i32_le(bytes, payload_off + c1 + 68)
        if (inset != 0 && inset != 1) || pad != 0 {
          raise WireError::InvalidPayload("invalid DrawBoxShadow flags")
        }
      }
      14 => {
        // DrawPathFill
        let c1 = parse_locus_vector_path(bytes, payload_off, payload_len)
        let c2 = parse_locus_paint(bytes, payload_off + c1, payload_len - c1)
        if c1 + c2 != payload_len {
          raise WireError::InvalidPayload("trailing bytes in DrawPathFill")
        }
      }
      15 => {
        // DrawPathStroke
        let c1 = parse_locus_vector_path(bytes, payload_off, payload_len)
        let c2 = parse_locus_stroke(bytes, payload_off + c1, payload_len - c1)
        if c1 + c2 != payload_len {
          raise WireError::InvalidPayload("trailing bytes in DrawPathStroke")
        }
      }
      16 => {
        // DrawTextRun (136 bytes)
        if rec_bytes != 136 {
          raise WireError::LengthMismatch(expected=136, actual=rec_bytes)
        }
        let shaped_text = read_i32_le(bytes, payload_off)
        if shaped_text < 0 || shaped_text > MAX_SHAPED_TEXT_ID {
          raise WireError::InvalidPayload("invalid DrawTextRun shaped_text_id")
        }
        if shaped_text > 0 && !binary_search_i32(active_text_ids, shaped_text) {
          raise WireError::InvalidPayload(
            "DrawTextRun shaped_text_id absent from active_text_ids",
          )
        }
        let has_baseline = read_i32_le(bytes, payload_off + 4)
        if has_baseline != 0 && has_baseline != 1 {
          raise WireError::InvalidPayload("invalid DrawTextRun has_baseline")
        }
        let baseline = read_f64_le(bytes, payload_off + 8)
        if !is_finite(baseline) {
          raise WireError::InvalidPayload("non-finite DrawTextRun baseline")
        }
        ignore(parse_locus_rect(bytes, payload_off + 16, payload_len - 16))
        ignore(parse_locus_color(bytes, payload_off + 48, payload_len - 48))
        let deco = read_i32_le(bytes, payload_off + 80)
        let has_deco_col = read_i32_le(bytes, payload_off + 84)
        if deco < 0 || deco > 3 || (has_deco_col != 0 && has_deco_col != 1) {
          raise WireError::InvalidPayload("invalid DrawTextRun decoration")
        }
        ignore(parse_locus_color(bytes, payload_off + 88, payload_len - 88))
        let thickness = read_f64_le(bytes, payload_off + 120)
        if !is_finite(thickness) || thickness < 0.0 {
          raise WireError::InvalidPayload("invalid DrawTextRun thickness")
        }
      }
      17 => {
        // DrawImage (152 bytes)
        if rec_bytes != 152 {
          raise WireError::LengthMismatch(expected=152, actual=rec_bytes)
        }
        let image_id = read_i32_le(bytes, payload_off)
        let fit = read_i32_le(bytes, payload_off + 4)
        let has_src = read_i32_le(bytes, payload_off + 8)
        let pad = read_i32_le(bytes, payload_off + 12)
        if image_id < 0 ||
          fit < 0 ||
          fit > 4 ||
          (has_src != 0 && has_src != 1) ||
          pad != 0 {
          raise WireError::InvalidPayload("invalid DrawImage fields")
        }
        ignore(parse_locus_rect(bytes, payload_off + 16, payload_len - 16))
        ignore(parse_locus_rect(bytes, payload_off + 48, payload_len - 48))
        ignore(
          parse_locus_corner_radii(bytes, payload_off + 80, payload_len - 80),
        )
      }
      _ => raise WireError::InvalidPayload("unknown locus wire opcode")
    }
    cursor = cursor + rec_bytes
  }
  if cursor != end {
    raise WireError::InvalidPayload("trailing bytes in locus wire payload")
  }
  if !stack.is_empty() {
    raise WireError::InvalidPayload("unclosed stack in locus wire payload")
  }
}

///|
fn canvas_a11y_node_encoded_len(
  node : WireCanvasA11yNode,
) -> Int32 raise WireError {
  let u1 = node.label().length()
  let u2 = node.value().length()
  let max_units = (MAX_ALIGNED_LEN - 56) / 2
  if u1 < 0 || u2 < 0 || u1 > max_units || u2 > max_units - u1 {
    raise WireError::InvalidPayload("SetCanvasA11yNodes text length overflow")
  }
  checked_align8(56 + (u1 + u2) * 2)
}

///|
fn op_encoded_len(op : DownlinkOp) -> Int32 raise WireError {
  match op {
    CreateView(..) => 16
    InsertChild(..) => 24
    RemoveChild(..) => 16
    ReorderChildren(child_ids~, ..) => {
      let count = child_ids.length()
      if count < 0 || count > (MAX_ALIGNED_LEN - 16) / 4 {
        raise WireError::InvalidPayload("ReorderChildren length overflow")
      }
      checked_align8(16 + count * 4)
    }
    SetLayoutFrame(..) => 48
    SetBoxStyle(style~, ..) => {
      let units = style.a11y_label().length()
      if units < 0 || units > (MAX_ALIGNED_LEN - 56) / 2 {
        raise WireError::InvalidPayload("SetBoxStyle label length overflow")
      }
      checked_align8(56 + units * 2)
    }
    SetShapedText(text~, ..) => {
      let units = text.text().length()
      if units < 0 || units > (MAX_ALIGNED_LEN - 32) / 2 {
        raise WireError::InvalidPayload("SetShapedText length overflow")
      }
      checked_align8(32 + units * 2)
    }
    SetImage(source~, ..) => {
      let units = source.length()
      if units < 0 || units > (MAX_ALIGNED_LEN - 24) / 2 {
        raise WireError::InvalidPayload("SetImage source length overflow")
      }
      checked_align8(24 + units * 2)
    }
    DestroyView(..) => 16
    SetScrollProps(..) => 48
    SetTextInputProps(props~, ..) => {
      let u1 = props.text().length()
      let u2 = props.placeholder().length()
      let max_units = (MAX_ALIGNED_LEN - 64) / 2
      if u1 < 0 || u2 < 0 || u1 > max_units || u2 > max_units - u1 {
        raise WireError::InvalidPayload("SetTextInputProps length overflow")
      }
      checked_align8(64 + (u1 + u2) * 2)
    }
    SetNavOverlayProps(..) => 32
    SetCanvasFrame(frame~, ..) => {
      let id_count = frame.active_text_ids().length()
      let wire_len = frame.wire_bytes().length()
      if id_count < 0 || id_count > (MAX_ALIGNED_LEN - 48) / 4 {
        raise WireError::InvalidPayload("SetCanvasFrame id count overflow")
      }
      let ids_end = checked_align8(48 + id_count * 4)
      if wire_len < 0 || wire_len > MAX_ALIGNED_LEN - ids_end {
        raise WireError::InvalidPayload("SetCanvasFrame length overflow")
      }
      if wire_len != 0 && (wire_len < 24 || (wire_len & 7) != 0) {
        raise WireError::BadAlignment(wire_len)
      }
      ids_end + wire_len
    }
    SetCanvasA11yNodes(nodes~, ..) => {
      let mut total = 16
      for node in nodes {
        let entry_len = canvas_a11y_node_encoded_len(node)
        if entry_len > MAX_ALIGNED_LEN - total {
          raise WireError::InvalidPayload("SetCanvasA11yNodes length overflow")
        }
        total = total + entry_len
      }
      total
    }
    TriggerHaptic(..) => 24
    RegisterImage(payload~, ..) => {
      let byte_len = payload.length()
      if byte_len <= 0 || byte_len > MAX_ALIGNED_LEN - 32 {
        raise WireError::InvalidPayload("RegisterImage payload length invalid")
      }
      checked_align8(32 + byte_len)
    }
    UnregisterImage(..) => 16
  }
}

///|
fn validate_op_for_encode(op : DownlinkOp) -> Unit raise WireError {
  match op {
    CreateView(view_id~, ..) =>
      if view_id <= 0 {
        raise WireError::InvalidPayload("CreateView view_id must be > 0")
      }
    InsertChild(parent_id~, child_id~, index~) => {
      if parent_id < 0 {
        raise WireError::InvalidPayload("InsertChild parent_id must be >= 0")
      }
      if child_id <= 0 {
        raise WireError::InvalidPayload("InsertChild child_id must be > 0")
      }
      if index < 0 {
        raise WireError::InvalidPayload("InsertChild index must be >= 0")
      }
    }
    RemoveChild(parent_id~, child_id~) => {
      if parent_id < 0 {
        raise WireError::InvalidPayload("RemoveChild parent_id must be >= 0")
      }
      if child_id <= 0 {
        raise WireError::InvalidPayload("RemoveChild child_id must be > 0")
      }
    }
    ReorderChildren(parent_id~, child_ids~) => {
      if parent_id < 0 {
        raise WireError::InvalidPayload(
          "ReorderChildren parent_id must be >= 0",
        )
      }
      for cid in child_ids {
        if cid <= 0 {
          raise WireError::InvalidPayload(
            "ReorderChildren child_id must be > 0",
          )
        }
      }
    }
    SetLayoutFrame(view_id~, ..) =>
      if view_id <= 0 {
        raise WireError::InvalidPayload("SetLayoutFrame view_id must be > 0")
      }
    SetBoxStyle(view_id~, style~) => {
      if view_id <= 0 {
        raise WireError::InvalidPayload("SetBoxStyle view_id must be > 0")
      }
      validate_utf16_string(style.a11y_label())
    }
    SetShapedText(view_id~, text~) => {
      if view_id <= 0 {
        raise WireError::InvalidPayload("SetShapedText view_id must be > 0")
      }
      validate_utf16_string(text.text())
    }
    SetImage(view_id~, request_id~, source~, ..) => {
      if view_id <= 0 {
        raise WireError::InvalidPayload("SetImage view_id must be > 0")
      }
      if request_id < 0 {
        raise WireError::InvalidPayload("SetImage request_id must be >= 0")
      }
      validate_utf16_string(source)
    }
    DestroyView(view_id~) =>
      if view_id <= 0 {
        raise WireError::InvalidPayload("DestroyView view_id must be > 0")
      }
    SetScrollProps(view_id~, ..) =>
      if view_id <= 0 {
        raise WireError::InvalidPayload("SetScrollProps view_id must be > 0")
      }
    SetTextInputProps(view_id~, props~) => {
      if view_id <= 0 {
        raise WireError::InvalidPayload("SetTextInputProps view_id must be > 0")
      }
      validate_utf16_string(props.text())
      validate_utf16_string(props.placeholder())
    }
    SetNavOverlayProps(view_id~, ..) =>
      if view_id <= 0 {
        raise WireError::InvalidPayload(
          "SetNavOverlayProps view_id must be > 0",
        )
      }
    SetCanvasFrame(view_id~, frame~) => {
      if view_id <= 0 {
        raise WireError::InvalidPayload("SetCanvasFrame view_id must be > 0")
      }
      let ids = frame.active_text_ids()
      if !is_strictly_ascending_text_ids(ids) {
        raise WireError::InvalidPayload(
          "SetCanvasFrame active_text_ids must be strictly ascending",
        )
      }
      let wb = frame.wire_bytes()
      validate_locus_wire_v1(wb, 0, wb.length(), ids)
    }
    SetCanvasA11yNodes(view_id~, nodes~) => {
      if view_id <= 0 {
        raise WireError::InvalidPayload(
          "SetCanvasA11yNodes view_id must be > 0",
        )
      }
      let seen : Map[Int32, Unit] = Map([])
      for node in nodes {
        let iid = node.item_id()
        if iid <= 0 || seen.contains(iid) {
          raise WireError::InvalidPayload(
            "SetCanvasA11yNodes item_id must be unique and > 0",
          )
        }
        seen[iid] = ()
        validate_utf16_string(node.label())
        validate_utf16_string(node.value())
      }
    }
    TriggerHaptic(view_id~, haptic_seq~, ..) => {
      if view_id < 0 {
        raise WireError::InvalidPayload("TriggerHaptic view_id must be >= 0")
      }
      if haptic_seq <= 0 {
        raise WireError::InvalidPayload("TriggerHaptic haptic_seq must be > 0")
      }
    }
    RegisterImage(image_id~, format~, width~, height~, payload~) => {
      if image_id <= 0 || image_id > MAX_IMAGE_ID {
        raise WireError::InvalidPayload(
          "RegisterImage image_id must be in 1..MAX_IMAGE_ID",
        )
      }
      let byte_len = payload.length()
      if byte_len <= 0 || byte_len > MAX_ALIGNED_LEN - 32 {
        raise WireError::InvalidPayload("RegisterImage payload length invalid")
      }
      match format {
        Rgba8 => {
          if width <= 0 ||
            width > MAX_IMAGE_DIM ||
            height <= 0 ||
            height > MAX_IMAGE_DIM {
            raise WireError::InvalidPayload("RegisterImage RGBA8 dim invalid")
          }
          let expected = width.to_int64() * height.to_int64() * 4L
          if byte_len.to_int64() != expected {
            raise WireError::InvalidPayload(
              "RegisterImage RGBA8 byte_len != width * height * 4",
            )
          }
        }
        Png =>
          if width < 0 ||
            width > MAX_IMAGE_DIM ||
            height < 0 ||
            height > MAX_IMAGE_DIM ||
            byte_len < 8 {
            raise WireError::InvalidPayload("RegisterImage PNG header invalid")
          }
      }
    }
    UnregisterImage(image_id~) =>
      if image_id <= 0 || image_id > MAX_IMAGE_ID {
        raise WireError::InvalidPayload(
          "UnregisterImage image_id must be in 1..MAX_IMAGE_ID",
        )
      }
  }
}

///|
/// Encodes a `DownlinkFrame` into an 8-byte aligned little-endian binary frame.
pub fn encode_frame(frame : DownlinkFrame) -> Bytes raise WireError {
  if frame.host_gen <= 0 {
    raise WireError::InvalidHeaderField("host_gen must be > 0")
  }
  if frame.frame_seq <= 0 {
    raise WireError::InvalidHeaderField("frame_seq must be > 0")
  }
  if frame.base_seq < 0 || frame.frame_seq <= frame.base_seq {
    raise WireError::InvalidHeaderField(
      "base_seq must be >= 0 and < frame_seq",
    )
  }
  if (frame.flags & FLAG_FULL_SYNC.lnot()) != 0 {
    raise WireError::InvalidHeaderField("unknown downlink flags")
  }
  let mut total_bytes = HEADER_BYTES
  let mut last_phase = 0
  for i = 0; i < frame.ops.length(); i = i + 1 {
    let op = frame.ops[i]
    validate_op_for_encode(op)
    let p = op.phase()
    if p < last_phase {
      raise WireError::InvalidOpOrder(i)
    }
    last_phase = p
    let rec_len = op_encoded_len(op)
    if rec_len > MAX_ALIGNED_LEN - total_bytes {
      raise WireError::InvalidPayload("frame total_bytes overflow")
    }
    total_bytes = total_bytes + rec_len
  }
  let buf = @buffer.Buffer(capacity=total_bytes)
  buf.write_int_le(DOWNLINK_MAGIC)
  buf.write_int_le(PROTOCOL_VERSION)
  buf.write_int_le(total_bytes)
  buf.write_int_le(frame.host_gen)
  buf.write_int_le(frame.frame_seq)
  buf.write_int_le(frame.base_seq)
  buf.write_int_le(frame.ops.length())
  buf.write_int_le(frame.flags)
  for op in frame.ops {
    let rec_len = op_encoded_len(op)
    write_record_header(buf, op.opcode(), rec_len)
    match op {
      CreateView(view_id~, kind~) => {
        buf.write_int_le(view_id)
        buf.write_int_le(kind.to_code())
      }
      InsertChild(parent_id~, child_id~, index~) => {
        buf.write_int_le(parent_id)
        buf.write_int_le(child_id)
        buf.write_int_le(index)
        buf.write_int_le(0)
      }
      RemoveChild(parent_id~, child_id~) => {
        buf.write_int_le(parent_id)
        buf.write_int_le(child_id)
      }
      ReorderChildren(parent_id~, child_ids~) => {
        buf.write_int_le(parent_id)
        buf.write_int_le(child_ids.length())
        for cid in child_ids {
          buf.write_int_le(cid)
        }
        let raw_len = 16 + child_ids.length() * 4
        write_zero_pad(buf, rec_len - raw_len)
      }
      SetLayoutFrame(view_id~, rect~) => {
        buf.write_int_le(view_id)
        buf.write_int_le(0)
        buf.write_double_le(rect.x())
        buf.write_double_le(rect.y())
        buf.write_double_le(rect.width())
        buf.write_double_le(rect.height())
      }
      SetBoxStyle(view_id~, style~) => {
        let label = style.a11y_label()
        let units = label.length()
        buf.write_int_le(view_id)
        write_u32_le(buf, style.bg_rgba())
        write_u32_le(buf, style.border_rgba())
        buf.write_int_le(style.a11y_role().to_code())
        buf.write_double_le(style.border_width())
        buf.write_double_le(style.corner_radius())
        buf.write_double_le(style.opacity())
        buf.write_int_le(units)
        let mut box_flags : Int32 = 0
        if style.pointer_events() {
          box_flags = box_flags | BOX_STYLE_FLAG_POINTER_EVENTS
        }
        if style.clips_to_bounds() {
          box_flags = box_flags | BOX_STYLE_FLAG_CLIPS_TO_BOUNDS
        }
        buf.write_int_le(box_flags)
        buf.write_string_utf16le(label)
        let raw_len = 56 + units * 2
        write_zero_pad(buf, rec_len - raw_len)
      }
      SetShapedText(view_id~, text~) => {
        let str = text.text()
        let units = str.length()
        buf.write_int_le(view_id)
        buf.write_int_le(text.shaped_text_id())
        write_u32_le(buf, text.text_rgba())
        buf.write_int_le(units)
        buf.write_double_le(text.font_size())
        buf.write_string_utf16le(str)
        let raw_len = 32 + units * 2
        write_zero_pad(buf, rec_len - raw_len)
      }
      SetImage(view_id~, request_id~, tint_rgba~, source~) => {
        let units = source.length()
        buf.write_int_le(view_id)
        buf.write_int_le(request_id)
        write_u32_le(buf, tint_rgba)
        buf.write_int_le(units)
        buf.write_string_utf16le(source)
        let raw_len = 24 + units * 2
        write_zero_pad(buf, rec_len - raw_len)
      }
      DestroyView(view_id~) => {
        buf.write_int_le(view_id)
        buf.write_int_le(0)
      }
      SetScrollProps(view_id~, props~) => {
        buf.write_int_le(view_id)
        buf.write_int_le(props.flags())
        buf.write_double_le(props.content_width())
        buf.write_double_le(props.content_height())
        buf.write_double_le(props.offset_x())
        buf.write_double_le(props.offset_y())
      }
      SetTextInputProps(view_id~, props~) => {
        let text = props.text()
        let placeholder = props.placeholder()
        let u1 = text.length()
        let u2 = placeholder.length()
        buf.write_int_le(view_id)
        buf.write_int_le(props.basis_version())
        buf.write_int_le(props.sel_start())
        buf.write_int_le(props.sel_end())
        buf.write_int_le(props.marked_start())
        buf.write_int_le(props.marked_end())
        buf.write_int_le(props.flags())
        buf.write_int_le(props.autofill_kind().to_code())
        write_u32_le(buf, props.text_rgba())
        let kb_ret = (props.keyboard_type().to_code() & 0xff) |
          ((props.return_key_type().to_code() & 0xff) << 8)
        write_u32_le(buf, kb_ret.reinterpret_as_uint())
        buf.write_double_le(props.font_size())
        buf.write_int_le(u1)
        buf.write_int_le(u2)
        buf.write_string_utf16le(text)
        buf.write_string_utf16le(placeholder)
        let raw_len = 64 + (u1 + u2) * 2
        write_zero_pad(buf, rec_len - raw_len)
      }
      SetNavOverlayProps(view_id~, props~) => {
        buf.write_int_le(view_id)
        buf.write_int_le(props.active_page_view_id())
        buf.write_int_le(props.transaction_id())
        buf.write_int_le(props.flags())
        buf.write_double_le(props.progress())
      }
      SetCanvasFrame(view_id~, frame~) => {
        let ids = frame.active_text_ids()
        let wb = frame.wire_bytes()
        let id_count = ids.length()
        let ids_raw_end = 48 + id_count * 4
        let ids_padded_end = checked_align8(ids_raw_end)
        buf.write_int_le(view_id)
        buf.write_int_le(frame.flags())
        buf.write_double_le(frame.logical_width())
        buf.write_double_le(frame.logical_height())
        buf.write_double_le(frame.scale())
        buf.write_int_le(id_count)
        buf.write_int_le(wb.length())
        for tid in ids {
          buf.write_int_le(tid)
        }
        write_zero_pad(buf, ids_padded_end - ids_raw_end)
        if wb.length() > 0 {
          buf.write_bytesview(wb)
        }
      }
      SetCanvasA11yNodes(view_id~, nodes~) => {
        buf.write_int_le(view_id)
        buf.write_int_le(nodes.length())
        for node in nodes {
          let label = node.label()
          let value = node.value()
          let u1 = label.length()
          let u2 = value.length()
          let r = node.rect()
          let entry_len = canvas_a11y_node_encoded_len(node)
          let raw_entry_len = 56 + (u1 + u2) * 2
          buf.write_int_le(node.item_id())
          buf.write_int_le(node.role().to_code())
          buf.write_int_le(node.actions_mask())
          buf.write_int_le(0)
          buf.write_double_le(r.x())
          buf.write_double_le(r.y())
          buf.write_double_le(r.width())
          buf.write_double_le(r.height())
          buf.write_int_le(u1)
          buf.write_int_le(u2)
          buf.write_string_utf16le(label)
          buf.write_string_utf16le(value)
          write_zero_pad(buf, entry_len - raw_entry_len)
        }
      }
      TriggerHaptic(view_id~, kind~, haptic_seq~) => {
        buf.write_int_le(view_id)
        buf.write_int_le(kind.to_code())
        buf.write_int_le(haptic_seq)
        buf.write_int_le(0)
      }
      RegisterImage(image_id~, format~, width~, height~, payload~) => {
        let byte_len = payload.length()
        buf.write_int_le(image_id)
        buf.write_int_le(format.to_code())
        buf.write_int_le(width)
        buf.write_int_le(height)
        buf.write_int_le(byte_len)
        buf.write_int_le(0)
        buf.write_bytesview(payload)
        let raw_len = 32 + byte_len
        write_zero_pad(buf, rec_len - raw_len)
      }
      UnregisterImage(image_id~) => {
        buf.write_int_le(image_id)
        buf.write_int_le(0)
      }
    }
  }
  buf.to_bytes()
}

///|
/// Decodes and strictly validates an 8-byte aligned little-endian downlink frame.
pub fn decode_frame(bytes : Bytes) -> DownlinkFrame raise WireError {
  let len = bytes.length()
  if len < HEADER_BYTES {
    raise WireError::TooShort(len)
  }
  if (len & 7) != 0 {
    raise WireError::BadAlignment(len)
  }
  let magic = read_i32_le(bytes, 0)
  if magic != DOWNLINK_MAGIC {
    raise WireError::BadMagic(magic)
  }
  let version = read_i32_le(bytes, 4)
  if version != PROTOCOL_VERSION {
    raise WireError::UnsupportedVersion(version)
  }
  let total_bytes = read_i32_le(bytes, 8)
  if total_bytes != len {
    raise WireError::LengthMismatch(expected=total_bytes, actual=len)
  }
  let host_gen = read_i32_le(bytes, 12)
  if host_gen <= 0 {
    raise WireError::InvalidHeaderField("host_gen must be > 0")
  }
  let frame_seq = read_i32_le(bytes, 16)
  if frame_seq <= 0 {
    raise WireError::InvalidHeaderField("frame_seq must be > 0")
  }
  let base_seq = read_i32_le(bytes, 20)
  if base_seq < 0 || frame_seq <= base_seq {
    raise WireError::InvalidHeaderField(
      "base_seq must be >= 0 and < frame_seq",
    )
  }
  let op_count = read_i32_le(bytes, 24)
  if op_count < 0 {
    raise WireError::InvalidHeaderField("op_count must be >= 0")
  }
  let flags = read_i32_le(bytes, 28)
  if (flags & FLAG_FULL_SYNC.lnot()) != 0 {
    raise WireError::InvalidHeaderField("unknown downlink flags")
  }
  let ops : Array[DownlinkOp] = []
  let mut offset = HEADER_BYTES
  let mut last_phase = 0
  while offset < len {
    let remaining = len - offset
    if remaining < RECORD_HEADER_BYTES {
      raise WireError::RecordTruncated(offset)
    }
    let opcode = read_u16_le(bytes, offset)
    let rec_flags = read_u16_le(bytes, offset + 2)
    if rec_flags != 0 {
      raise WireError::NonZeroReserved(offset + 2)
    }
    let rec_len = read_i32_le(bytes, offset + 4)
    if rec_len < RECORD_HEADER_BYTES || (rec_len & 7) != 0 {
      raise WireError::BadAlignment(rec_len)
    }
    if rec_len > remaining {
      raise WireError::RecordTruncated(offset)
    }
    let rec_end = offset + rec_len
    let op : DownlinkOp = match opcode {
      1 => {
        if rec_len != 16 {
          raise WireError::LengthMismatch(expected=16, actual=rec_len)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        let kind_code = read_i32_le(bytes, offset + 12)
        if view_id <= 0 {
          raise WireError::InvalidPayload("CreateView view_id must be > 0")
        }
        match ViewKind::from_code(kind_code) {
          Some(kind) => DownlinkOp::CreateView(view_id~, kind~)
          None => raise WireError::InvalidPayload("unknown ViewKind")
        }
      }
      2 => {
        if rec_len != 24 {
          raise WireError::LengthMismatch(expected=24, actual=rec_len)
        }
        let parent_id = read_i32_le(bytes, offset + 8)
        let child_id = read_i32_le(bytes, offset + 12)
        let index = read_i32_le(bytes, offset + 16)
        if read_i32_le(bytes, offset + 20) != 0 {
          raise WireError::NonZeroReserved(offset + 20)
        }
        if parent_id < 0 || child_id <= 0 || index < 0 {
          raise WireError::InvalidPayload("invalid InsertChild fields")
        }
        DownlinkOp::InsertChild(parent_id~, child_id~, index~)
      }
      3 => {
        if rec_len != 16 {
          raise WireError::LengthMismatch(expected=16, actual=rec_len)
        }
        let parent_id = read_i32_le(bytes, offset + 8)
        let child_id = read_i32_le(bytes, offset + 12)
        if parent_id < 0 || child_id <= 0 {
          raise WireError::InvalidPayload("invalid RemoveChild fields")
        }
        DownlinkOp::RemoveChild(parent_id~, child_id~)
      }
      4 => {
        if rec_len < 16 {
          raise WireError::RecordTruncated(offset)
        }
        let parent_id = read_i32_le(bytes, offset + 8)
        let count = read_i32_le(bytes, offset + 12)
        if parent_id < 0 || count < 0 {
          raise WireError::InvalidPayload("invalid ReorderChildren header")
        }
        if count > (rec_len - 16) / 4 {
          raise WireError::RecordTruncated(offset)
        }
        let raw_len = 16 + count * 4
        let expected_len = checked_align8(raw_len)
        if expected_len != rec_len {
          raise WireError::LengthMismatch(
            expected=expected_len,
            actual=rec_len,
          )
        }
        let child_ids : Array[Int32] = []
        for i = 0; i < count; i = i + 1 {
          let cid = read_i32_le(bytes, offset + 16 + i * 4)
          if cid <= 0 {
            raise WireError::InvalidPayload(
              "ReorderChildren child_id must be > 0",
            )
          }
          child_ids.push(cid)
        }
        check_zero_pad(bytes, offset + raw_len, rec_end)
        DownlinkOp::ReorderChildren(parent_id~, child_ids~)
      }
      5 => {
        if rec_len != 48 {
          raise WireError::LengthMismatch(expected=48, actual=rec_len)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if read_i32_le(bytes, offset + 12) != 0 {
          raise WireError::NonZeroReserved(offset + 12)
        }
        if view_id <= 0 {
          raise WireError::InvalidPayload("SetLayoutFrame view_id must be > 0")
        }
        let x = read_f64_le(bytes, offset + 16)
        let y = read_f64_le(bytes, offset + 24)
        let w = read_f64_le(bytes, offset + 32)
        let h = read_f64_le(bytes, offset + 40)
        match WireRect::try_new(x, y, w, h) {
          Some(rect) => DownlinkOp::SetLayoutFrame(view_id~, rect~)
          None => raise WireError::InvalidPayload("invalid SetLayoutFrame rect")
        }
      }
      6 => {
        if rec_len < 56 {
          raise WireError::RecordTruncated(offset)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if view_id <= 0 {
          raise WireError::InvalidPayload("SetBoxStyle view_id must be > 0")
        }
        let bg_rgba = read_u32_le(bytes, offset + 12)
        let border_rgba = read_u32_le(bytes, offset + 16)
        let role_code = read_i32_le(bytes, offset + 20)
        let a11y_role = match A11yRole::from_code(role_code) {
          Some(r) => r
          None => raise WireError::InvalidPayload("unknown A11yRole")
        }
        let border_width = read_f64_le(bytes, offset + 24)
        let corner_radius = read_f64_le(bytes, offset + 32)
        let opacity = read_f64_le(bytes, offset + 40)
        let units = read_i32_le(bytes, offset + 48)
        let box_flags = read_i32_le(bytes, offset + 52)
        if (box_flags & BOX_STYLE_FLAGS_VALID_MASK.lnot()) != 0 {
          raise WireError::NonZeroReserved(offset + 52)
        }
        let a11y_label = decode_utf16le_slice(
          bytes,
          offset + 56,
          units,
          rec_end,
        )
        match
          WireBoxStyle::try_new(
            bg_rgba~,
            border_rgba~,
            border_width~,
            corner_radius~,
            opacity~,
            a11y_role~,
            a11y_label~,
            pointer_events=(box_flags & BOX_STYLE_FLAG_POINTER_EVENTS) != 0,
            clips_to_bounds=(box_flags & BOX_STYLE_FLAG_CLIPS_TO_BOUNDS) != 0,
          ) {
          Some(style) => DownlinkOp::SetBoxStyle(view_id~, style~)
          None => raise WireError::InvalidPayload("invalid SetBoxStyle values")
        }
      }
      7 => {
        if rec_len < 32 {
          raise WireError::RecordTruncated(offset)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if view_id <= 0 {
          raise WireError::InvalidPayload("SetShapedText view_id must be > 0")
        }
        let shaped_text_id = read_i32_le(bytes, offset + 12)
        let text_rgba = read_u32_le(bytes, offset + 16)
        let units = read_i32_le(bytes, offset + 20)
        let font_size = read_f64_le(bytes, offset + 24)
        let text_str = decode_utf16le_slice(bytes, offset + 32, units, rec_end)
        match
          WireShapedText::try_new(
            shaped_text_id~,
            text_rgba~,
            font_size~,
            text=text_str,
          ) {
          Some(text) => DownlinkOp::SetShapedText(view_id~, text~)
          None =>
            raise WireError::InvalidPayload("invalid SetShapedText values")
        }
      }
      8 => {
        if rec_len < 24 {
          raise WireError::RecordTruncated(offset)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        let request_id = read_i32_le(bytes, offset + 12)
        if view_id <= 0 || request_id < 0 {
          raise WireError::InvalidPayload("invalid SetImage header")
        }
        let tint_rgba = read_u32_le(bytes, offset + 16)
        let units = read_i32_le(bytes, offset + 20)
        let source = decode_utf16le_slice(bytes, offset + 24, units, rec_end)
        DownlinkOp::SetImage(view_id~, request_id~, tint_rgba~, source~)
      }
      9 => {
        if rec_len != 16 {
          raise WireError::LengthMismatch(expected=16, actual=rec_len)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if read_i32_le(bytes, offset + 12) != 0 {
          raise WireError::NonZeroReserved(offset + 12)
        }
        if view_id <= 0 {
          raise WireError::InvalidPayload("DestroyView view_id must be > 0")
        }
        DownlinkOp::DestroyView(view_id~)
      }
      10 => {
        if rec_len != 48 {
          raise WireError::LengthMismatch(expected=48, actual=rec_len)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if view_id <= 0 {
          raise WireError::InvalidPayload("SetScrollProps view_id must be > 0")
        }
        let scroll_flags = read_i32_le(bytes, offset + 12)
        if (scroll_flags & SCROLL_FLAGS_VALID_MASK.lnot()) != 0 {
          raise WireError::NonZeroReserved(offset + 12)
        }
        let content_width = read_f64_le(bytes, offset + 16)
        let content_height = read_f64_le(bytes, offset + 24)
        let offset_x = read_f64_le(bytes, offset + 32)
        let offset_y = read_f64_le(bytes, offset + 40)
        match
          WireScrollProps::try_new(
            apply_offset_correction=(scroll_flags &
              SCROLL_FLAG_APPLY_OFFSET_CORRECTION) !=
              0,
            horizontal_enabled=(scroll_flags & SCROLL_FLAG_HORIZONTAL_ENABLED) !=
              0,
            vertical_enabled=(scroll_flags & SCROLL_FLAG_VERTICAL_ENABLED) != 0,
            content_width~,
            content_height~,
            offset_x~,
            offset_y~,
          ) {
          Some(props) => DownlinkOp::SetScrollProps(view_id~, props~)
          None =>
            raise WireError::InvalidPayload("invalid SetScrollProps values")
        }
      }
      11 => {
        if rec_len < 64 {
          raise WireError::RecordTruncated(offset)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if view_id <= 0 {
          raise WireError::InvalidPayload(
            "SetTextInputProps view_id must be > 0",
          )
        }
        let basis_version = read_i32_le(bytes, offset + 12)
        let sel_start = read_i32_le(bytes, offset + 16)
        let sel_end = read_i32_le(bytes, offset + 20)
        let marked_start = read_i32_le(bytes, offset + 24)
        let marked_end = read_i32_le(bytes, offset + 28)
        let input_flags = read_i32_le(bytes, offset + 32)
        if (input_flags & TEXT_INPUT_FLAGS_VALID_MASK.lnot()) != 0 {
          raise WireError::NonZeroReserved(offset + 32)
        }
        let autofill_code = read_i32_le(bytes, offset + 36)
        let autofill_kind = match AutofillKind::from_code(autofill_code) {
          Some(k) => k
          None => raise WireError::InvalidPayload("unknown AutofillKind")
        }
        let text_rgba = read_u32_le(bytes, offset + 40)
        let kb_ret = read_u32_le(bytes, offset + 44)
        if (kb_ret >> 16) != 0U {
          raise WireError::NonZeroReserved(offset + 44)
        }
        let keyboard_type = match
          KeyboardType::from_code((kb_ret & 0xffU).reinterpret_as_int()) {
          Some(k) => k
          None => raise WireError::InvalidPayload("unknown KeyboardType")
        }
        let return_key_type = match
          ReturnKeyType::from_code(((kb_ret >> 8) & 0xffU).reinterpret_as_int()) {
          Some(r) => r
          None => raise WireError::InvalidPayload("unknown ReturnKeyType")
        }
        let font_size = read_f64_le(bytes, offset + 48)
        let text_units = read_i32_le(bytes, offset + 56)
        let placeholder_units = read_i32_le(bytes, offset + 60)
        let (text, placeholder) = decode_utf16le_pair(
          bytes,
          offset + 64,
          text_units,
          placeholder_units,
          rec_end,
        )
        match
          WireTextInputProps::try_new(
            basis_version~,
            sel_start~,
            sel_end~,
            marked_start~,
            marked_end~,
            focused=(input_flags & TEXT_INPUT_FLAG_FOCUSED) != 0,
            multiline=(input_flags & TEXT_INPUT_FLAG_MULTILINE) != 0,
            apply_text_selection=(input_flags &
              TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION) !=
              0,
            editable=(input_flags & TEXT_INPUT_FLAG_EDITABLE) != 0,
            secure=(input_flags & TEXT_INPUT_FLAG_SECURE) != 0,
            autocorrect=(input_flags & TEXT_INPUT_FLAG_AUTOCORRECT) != 0,
            autofill_kind~,
            keyboard_type~,
            return_key_type~,
            text_rgba~,
            font_size~,
            text~,
            placeholder~,
          ) {
          Some(props) => DownlinkOp::SetTextInputProps(view_id~, props~)
          None =>
            raise WireError::InvalidPayload("invalid SetTextInputProps values")
        }
      }
      12 => {
        if rec_len != 32 {
          raise WireError::LengthMismatch(expected=32, actual=rec_len)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if view_id <= 0 {
          raise WireError::InvalidPayload(
            "SetNavOverlayProps view_id must be > 0",
          )
        }
        let active_page_view_id = read_i32_le(bytes, offset + 12)
        let transaction_id = read_i32_le(bytes, offset + 16)
        let nav_flags = read_i32_le(bytes, offset + 20)
        if (nav_flags & NAV_FLAGS_VALID_MASK.lnot()) != 0 {
          raise WireError::NonZeroReserved(offset + 20)
        }
        let progress = read_f64_le(bytes, offset + 24)
        match
          WireNavOverlayProps::try_new(
            active_page_view_id~,
            transaction_id~,
            modal_a11y_isolate=(nav_flags & NAV_FLAG_MODAL_A11Y_ISOLATE) != 0,
            restore_focus=(nav_flags & NAV_FLAG_RESTORE_FOCUS) != 0,
            sheet_open=(nav_flags & NAV_FLAG_SHEET_OPEN) != 0,
            progress~,
          ) {
          Some(props) => DownlinkOp::SetNavOverlayProps(view_id~, props~)
          None =>
            raise WireError::InvalidPayload("invalid SetNavOverlayProps values")
        }
      }
      13 => {
        if rec_len < 48 {
          raise WireError::RecordTruncated(offset)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        if view_id <= 0 {
          raise WireError::InvalidPayload("SetCanvasFrame view_id must be > 0")
        }
        let canvas_flags = read_i32_le(bytes, offset + 12)
        if (canvas_flags & CANVAS_FLAGS_VALID_MASK.lnot()) != 0 {
          raise WireError::NonZeroReserved(offset + 12)
        }
        let logical_width = read_f64_le(bytes, offset + 16)
        let logical_height = read_f64_le(bytes, offset + 24)
        let scale = read_f64_le(bytes, offset + 32)
        let id_count = read_i32_le(bytes, offset + 40)
        let wire_len = read_i32_le(bytes, offset + 44)
        if id_count < 0 || wire_len < 0 {
          raise WireError::InvalidPayload("negative SetCanvasFrame counts")
        }
        if id_count > (rec_len - 48) / 4 {
          raise WireError::RecordTruncated(offset)
        }
        let ids_raw_len = 48 + id_count * 4
        let ids_padded_len = checked_align8(ids_raw_len)
        if wire_len != 0 && (wire_len < 24 || (wire_len & 7) != 0) {
          raise WireError::BadAlignment(wire_len)
        }
        if wire_len > MAX_ALIGNED_LEN - ids_padded_len {
          raise WireError::InvalidPayload("SetCanvasFrame length overflow")
        }
        let expected_len = ids_padded_len + wire_len
        if expected_len != rec_len {
          raise WireError::LengthMismatch(
            expected=expected_len,
            actual=rec_len,
          )
        }
        let active_text_ids : Array[Int32] = []
        let mut prev_id = 0
        for i = 0; i < id_count; i = i + 1 {
          let tid = read_i32_le(bytes, offset + 48 + i * 4)
          if tid <= prev_id || tid > MAX_SHAPED_TEXT_ID {
            raise WireError::InvalidPayload(
              "SetCanvasFrame active_text_ids must be strictly ascending",
            )
          }
          prev_id = tid
          active_text_ids.push(tid)
        }
        check_zero_pad(bytes, offset + ids_raw_len, offset + ids_padded_len)
        let wire_start = offset + ids_padded_len
        validate_locus_wire_v1(bytes, wire_start, wire_len, active_text_ids)
        let wire_bytes = if wire_len == 0 {
          Bytes::make(0, b'\x00')
        } else {
          bytes[wire_start:wire_start + wire_len].to_owned()
        }
        match
          WireCanvasFrame::try_new(
            full_redraw=(canvas_flags & CANVAS_FLAG_FULL_REDRAW) != 0,
            logical_width~,
            logical_height~,
            scale~,
            active_text_ids~,
            wire_bytes~,
          ) {
          Some(frame) => DownlinkOp::SetCanvasFrame(view_id~, frame~)
          None =>
            raise WireError::InvalidPayload("invalid SetCanvasFrame values")
        }
      }
      14 => {
        if rec_len < 16 {
          raise WireError::RecordTruncated(offset)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        let node_count = read_i32_le(bytes, offset + 12)
        if view_id <= 0 || node_count < 0 {
          raise WireError::InvalidPayload("invalid SetCanvasA11yNodes header")
        }
        let nodes : Array[WireCanvasA11yNode] = []
        let seen : Map[Int32, Unit] = Map([])
        let mut cursor = offset + 16
        for i = 0; i < node_count; i = i + 1 {
          if rec_end - cursor < 56 {
            raise WireError::RecordTruncated(cursor)
          }
          let item_id = read_i32_le(bytes, cursor)
          if item_id <= 0 || seen.contains(item_id) {
            raise WireError::InvalidPayload(
              "SetCanvasA11yNodes item_id must be unique and > 0",
            )
          }
          seen[item_id] = ()
          let role_code = read_i32_le(bytes, cursor + 4)
          let role = match A11yRole::from_code(role_code) {
            Some(r) => r
            None => raise WireError::InvalidPayload("unknown A11yRole")
          }
          let actions_mask = read_i32_le(bytes, cursor + 8)
          if (actions_mask & CANVAS_A11Y_ACTIONS_VALID_MASK.lnot()) != 0 {
            raise WireError::NonZeroReserved(cursor + 8)
          }
          if read_i32_le(bytes, cursor + 12) != 0 {
            raise WireError::NonZeroReserved(cursor + 12)
          }
          let x = read_f64_le(bytes, cursor + 16)
          let y = read_f64_le(bytes, cursor + 24)
          let w = read_f64_le(bytes, cursor + 32)
          let h = read_f64_le(bytes, cursor + 40)
          let rect = match WireRect::try_new(x, y, w, h) {
            Some(r) => r
            None =>
              raise WireError::InvalidPayload(
                "invalid SetCanvasA11yNodes rect",
              )
          }
          let label_units = read_i32_le(bytes, cursor + 48)
          let value_units = read_i32_le(bytes, cursor + 52)
          if label_units < 0 || value_units < 0 {
            raise WireError::InvalidPayload(
              "negative SetCanvasA11yNodes utf16 length",
            )
          }
          let max_units = (rec_end - (cursor + 56)) / 2
          if label_units > max_units || value_units > max_units - label_units {
            raise WireError::RecordTruncated(cursor + 56)
          }
          let entry_len = checked_align8(56 + (label_units + value_units) * 2)
          let entry_end = cursor + entry_len
          if entry_end > rec_end {
            raise WireError::RecordTruncated(cursor)
          }
          let (label, value) = decode_utf16le_pair(
            bytes,
            cursor + 56,
            label_units,
            value_units,
            entry_end,
          )
          match
            WireCanvasA11yNode::try_new(
              item_id~,
              role~,
              actions_mask~,
              rect~,
              label~,
              value~,
            ) {
            Some(node) => nodes.push(node)
            None =>
              raise WireError::InvalidPayload(
                "invalid SetCanvasA11yNodes entry",
              )
          }
          cursor = entry_end
        }
        if cursor != rec_end {
          raise WireError::LengthMismatch(
            expected=cursor - offset,
            actual=rec_len,
          )
        }
        DownlinkOp::SetCanvasA11yNodes(view_id~, nodes~)
      }
      15 => {
        if rec_len != 24 {
          raise WireError::LengthMismatch(expected=24, actual=rec_len)
        }
        let view_id = read_i32_le(bytes, offset + 8)
        let kind_code = read_i32_le(bytes, offset + 12)
        let haptic_seq = read_i32_le(bytes, offset + 16)
        if read_i32_le(bytes, offset + 20) != 0 {
          raise WireError::NonZeroReserved(offset + 20)
        }
        if view_id < 0 || haptic_seq <= 0 {
          raise WireError::InvalidPayload("invalid TriggerHaptic fields")
        }
        match HapticKind::from_code(kind_code) {
          Some(kind) => DownlinkOp::TriggerHaptic(view_id~, kind~, haptic_seq~)
          None => raise WireError::InvalidPayload("unknown HapticKind")
        }
      }
      16 => {
        if rec_len < 32 {
          raise WireError::RecordTruncated(offset)
        }
        let image_id = read_i32_le(bytes, offset + 8)
        let fmt_code = read_i32_le(bytes, offset + 12)
        let width = read_i32_le(bytes, offset + 16)
        let height = read_i32_le(bytes, offset + 20)
        let byte_len = read_i32_le(bytes, offset + 24)
        if read_i32_le(bytes, offset + 28) != 0 {
          raise WireError::NonZeroReserved(offset + 28)
        }
        if image_id <= 0 || image_id > MAX_IMAGE_ID {
          raise WireError::InvalidPayload("invalid RegisterImage image_id")
        }
        let format = match WireImageFormat::from_code(fmt_code) {
          Some(f) => f
          None => raise WireError::InvalidPayload("unknown WireImageFormat")
        }
        if byte_len <= 0 || byte_len > rec_len - 32 {
          raise WireError::RecordTruncated(offset + 32)
        }
        let expected_len = checked_align8(32 + byte_len)
        if expected_len != rec_len {
          raise WireError::LengthMismatch(
            expected=expected_len,
            actual=rec_len,
          )
        }
        match format {
          Rgba8 => {
            if width <= 0 ||
              width > MAX_IMAGE_DIM ||
              height <= 0 ||
              height > MAX_IMAGE_DIM {
              raise WireError::InvalidPayload("invalid RegisterImage RGBA8 dim")
            }
            if byte_len.to_int64() != width.to_int64() * height.to_int64() * 4L {
              raise WireError::InvalidPayload(
                "RegisterImage RGBA8 byte_len mismatch",
              )
            }
          }
          Png =>
            if width < 0 ||
              width > MAX_IMAGE_DIM ||
              height < 0 ||
              height > MAX_IMAGE_DIM ||
              byte_len < 8 {
              raise WireError::InvalidPayload("invalid RegisterImage PNG header")
            }
        }
        check_zero_pad(bytes, offset + 32 + byte_len, rec_end)
        let payload = bytes[offset + 32:offset + 32 + byte_len].to_owned()
        DownlinkOp::RegisterImage(image_id~, format~, width~, height~, payload~)
      }
      17 => {
        if rec_len != 16 {
          raise WireError::LengthMismatch(expected=16, actual=rec_len)
        }
        let image_id = read_i32_le(bytes, offset + 8)
        if read_i32_le(bytes, offset + 12) != 0 {
          raise WireError::NonZeroReserved(offset + 12)
        }
        if image_id <= 0 || image_id > MAX_IMAGE_ID {
          raise WireError::InvalidPayload("invalid UnregisterImage image_id")
        }
        DownlinkOp::UnregisterImage(image_id~)
      }
      _ => raise WireError::UnknownOpcode(opcode)
    }
    let phase = op.phase()
    if phase < last_phase {
      raise WireError::InvalidOpOrder(ops.length())
    }
    last_phase = phase
    ops.push(op)
    offset = rec_end
  }
  if ops.length() != op_count {
    raise WireError::OpCountMismatch(expected=op_count, actual=ops.length())
  }
  { host_gen, frame_seq, base_seq, flags, ops }
}

///|
/// Encodes an `UplinkEvent` into an 8-byte aligned little-endian binary packet.
pub fn encode_event(event : UplinkEvent) -> Bytes raise WireError {
  if event.host_gen <= 0 {
    raise WireError::InvalidHeaderField("host_gen must be > 0")
  }
  if event.event_seq <= 0 {
    raise WireError::InvalidHeaderField("event_seq must be > 0")
  }
  let (total_bytes, aux) : (Int32, Int32) = match event.kind {
    Press => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("Press view_id must be > 0")
      }
      (32, 0)
    }
    PointerDown(_) | PointerUp(_) | PointerCancel(_) => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("Pointer view_id must be > 0")
      }
      (48, 0)
    }
    ImageLoaded(request_id~, ..) => {
      if event.view_id <= 0 || request_id <= 0 {
        raise WireError::InvalidPayload(
          "ImageLoaded requires view_id > 0 and request_id > 0",
        )
      }
      (48, request_id)
    }
    ImageFailed(request_id~) => {
      if event.view_id <= 0 || request_id <= 0 {
        raise WireError::InvalidPayload(
          "ImageFailed requires view_id > 0 and request_id > 0",
        )
      }
      (32, request_id)
    }
    EnvironmentChanged(env) => {
      if event.view_id != 0 {
        raise WireError::InvalidPayload("EnvironmentChanged view_id must be 0")
      }
      let len = if env.keyboard_inset() == 0.0 && env.font_scale() == 1.0 {
        88
      } else {
        104
      }
      (len, if env.dark_mode() { 1 } else { 0 })
    }
    ScrollChanged(ev) => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("ScrollChanged view_id must be > 0")
      }
      (64, ev.flags())
    }
    TextInputSnapshot(snap) => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("TextInputSnapshot view_id must be > 0")
      }
      validate_utf16_string(snap.text())
      let units = snap.text().length()
      if units < 0 || units > (MAX_ALIGNED_LEN - 64) / 2 {
        raise WireError::InvalidPayload("TextInputSnapshot text length overflow")
      }
      (checked_align8(64 + units * 2), 0)
    }
    TextInputFocus(..) => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("TextInputFocus view_id must be > 0")
      }
      (40, 0)
    }
    NavTransaction(tx) => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("NavTransaction view_id must be > 0")
      }
      (48, tx.phase().to_code())
    }
    CanvasA11yAction(action~, item_id~) => {
      if event.view_id <= 0 || item_id <= 0 {
        raise WireError::InvalidPayload(
          "CanvasA11yAction requires view_id > 0 and item_id > 0",
        )
      }
      (40, action.to_code())
    }
    CanvasBackingLost => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("CanvasBackingLost view_id must be > 0")
      }
      (32, 0)
    }
    TextInputSubmit => {
      if event.view_id <= 0 {
        raise WireError::InvalidPayload("TextInputSubmit view_id must be > 0")
      }
      (32, 0)
    }
  }
  let buf = @buffer.Buffer(capacity=total_bytes)
  buf.write_int_le(UPLINK_MAGIC)
  buf.write_int_le(PROTOCOL_VERSION)
  buf.write_int_le(total_bytes)
  buf.write_int_le(event.host_gen)
  buf.write_int_le(event.event_seq)
  buf.write_int_le(event.view_id)
  buf.write_int_le(event.kind.code())
  buf.write_int_le(aux)
  match event.kind {
    Press | ImageFailed(..) => ()
    PointerDown(pt) | PointerUp(pt) | PointerCancel(pt) => {
      buf.write_double_le(pt.x())
      buf.write_double_le(pt.y())
    }
    ImageLoaded(size~, ..) => {
      buf.write_double_le(size.width())
      buf.write_double_le(size.height())
    }
    EnvironmentChanged(env) => {
      buf.write_double_le(env.width())
      buf.write_double_le(env.height())
      buf.write_double_le(env.scale())
      buf.write_double_le(env.safe_top())
      buf.write_double_le(env.safe_left())
      buf.write_double_le(env.safe_bottom())
      buf.write_double_le(env.safe_right())
      if total_bytes == 104 {
        buf.write_double_le(env.keyboard_inset())
        buf.write_double_le(env.font_scale())
      }
    }
    ScrollChanged(ev) => {
      buf.write_double_le(ev.offset_x())
      buf.write_double_le(ev.offset_y())
      buf.write_double_le(ev.viewport_w())
      buf.write_double_le(ev.viewport_h())
    }
    TextInputSnapshot(snap) => {
      let text = snap.text()
      let units = text.length()
      buf.write_int_le(snap.version())
      buf.write_int_le(snap.sel_start())
      buf.write_int_le(snap.sel_end())
      buf.write_int_le(snap.marked_start())
      buf.write_int_le(snap.marked_end())
      buf.write_int_le(snap.flags())
      buf.write_int_le(units)
      buf.write_int_le(0)
      buf.write_string_utf16le(text)
      let raw_len = 64 + units * 2
      write_zero_pad(buf, total_bytes - raw_len)
    }
    TextInputFocus(focused~) => {
      buf.write_int_le(if focused { 1 } else { 0 })
      buf.write_int_le(0)
    }
    NavTransaction(tx) => {
      buf.write_int_le(tx.transaction_id())
      buf.write_int_le(0)
      buf.write_double_le(tx.progress())
    }
    CanvasA11yAction(item_id~, ..) => {
      buf.write_int_le(item_id)
      buf.write_int_le(0)
    }
    CanvasBackingLost | TextInputSubmit => ()
  }
  buf.to_bytes()
}

///|
/// Decodes and strictly validates an 8-byte aligned little-endian uplink event.
pub fn decode_event(bytes : Bytes) -> UplinkEvent raise WireError {
  let len = bytes.length()
  if len < HEADER_BYTES {
    raise WireError::TooShort(len)
  }
  if (len & 7) != 0 {
    raise WireError::BadAlignment(len)
  }
  let magic = read_i32_le(bytes, 0)
  if magic != UPLINK_MAGIC {
    raise WireError::BadMagic(magic)
  }
  let version = read_i32_le(bytes, 4)
  if version != PROTOCOL_VERSION {
    raise WireError::UnsupportedVersion(version)
  }
  let total_bytes = read_i32_le(bytes, 8)
  if total_bytes != len {
    raise WireError::LengthMismatch(expected=total_bytes, actual=len)
  }
  let host_gen = read_i32_le(bytes, 12)
  if host_gen <= 0 {
    raise WireError::InvalidHeaderField("host_gen must be > 0")
  }
  let event_seq = read_i32_le(bytes, 16)
  if event_seq <= 0 {
    raise WireError::InvalidHeaderField("event_seq must be > 0")
  }
  let view_id = read_i32_le(bytes, 20)
  let kind_code = read_i32_le(bytes, 24)
  let aux = read_i32_le(bytes, 28)
  let kind : UplinkKind = match kind_code {
    1 => {
      if len != 32 {
        raise WireError::LengthMismatch(expected=32, actual=len)
      }
      if view_id <= 0 || aux != 0 {
        raise WireError::InvalidPayload("invalid Press header")
      }
      UplinkKind::Press
    }
    2 | 3 | 4 => {
      if len != 48 {
        raise WireError::LengthMismatch(expected=48, actual=len)
      }
      if view_id <= 0 || aux != 0 {
        raise WireError::InvalidPayload("invalid Pointer header")
      }
      let x = read_f64_le(bytes, 32)
      let y = read_f64_le(bytes, 40)
      let pt = match WirePoint::try_new(x, y) {
        Some(p) => p
        None => raise WireError::InvalidPayload("non-finite pointer coords")
      }
      if kind_code == 2 {
        UplinkKind::PointerDown(pt)
      } else if kind_code == 3 {
        UplinkKind::PointerUp(pt)
      } else {
        UplinkKind::PointerCancel(pt)
      }
    }
    5 => {
      if len != 48 {
        raise WireError::LengthMismatch(expected=48, actual=len)
      }
      if view_id <= 0 || aux <= 0 {
        raise WireError::InvalidPayload("invalid ImageLoaded header")
      }
      let w = read_f64_le(bytes, 32)
      let h = read_f64_le(bytes, 40)
      match WireSize::try_new(w, h) {
        Some(size) => UplinkKind::ImageLoaded(request_id=aux, size~)
        None => raise WireError::InvalidPayload("invalid ImageLoaded size")
      }
    }
    6 => {
      if len != 32 {
        raise WireError::LengthMismatch(expected=32, actual=len)
      }
      if view_id <= 0 || aux <= 0 {
        raise WireError::InvalidPayload("invalid ImageFailed header")
      }
      UplinkKind::ImageFailed(request_id=aux)
    }
    7 => {
      if len != 88 && len != 104 {
        raise WireError::LengthMismatch(expected=88, actual=len)
      }
      if view_id != 0 || (aux != 0 && aux != 1) {
        raise WireError::InvalidPayload("invalid EnvironmentChanged header")
      }
      let width = read_f64_le(bytes, 32)
      let height = read_f64_le(bytes, 40)
      let scale = read_f64_le(bytes, 48)
      let safe_top = read_f64_le(bytes, 56)
      let safe_left = read_f64_le(bytes, 64)
      let safe_bottom = read_f64_le(bytes, 72)
      let safe_right = read_f64_le(bytes, 80)
      let keyboard_inset = if len == 104 {
        read_f64_le(bytes, 88)
      } else {
        0.0
      }
      let font_scale = if len == 104 { read_f64_le(bytes, 96) } else { 1.0 }
      match
        WireEnvironment::try_new(
          dark_mode=aux == 1,
          width~,
          height~,
          scale~,
          safe_top~,
          safe_left~,
          safe_bottom~,
          safe_right~,
          keyboard_inset~,
          font_scale~,
        ) {
        Some(env) => UplinkKind::EnvironmentChanged(env)
        None =>
          raise WireError::InvalidPayload("invalid EnvironmentChanged payload")
      }
    }
    8 => {
      if len != 64 {
        raise WireError::LengthMismatch(expected=64, actual=len)
      }
      if view_id <= 0 {
        raise WireError::InvalidPayload("ScrollChanged view_id must be > 0")
      }
      if (aux & SCROLL_EVENT_FLAGS_VALID_MASK.lnot()) != 0 {
        raise WireError::NonZeroReserved(28)
      }
      let offset_x = read_f64_le(bytes, 32)
      let offset_y = read_f64_le(bytes, 40)
      let viewport_w = read_f64_le(bytes, 48)
      let viewport_h = read_f64_le(bytes, 56)
      match
        WireScrollEvent::try_new(
          offset_x~,
          offset_y~,
          viewport_w~,
          viewport_h~,
          dragging=(aux & SCROLL_EVENT_FLAG_DRAGGING) != 0,
          decelerating=(aux & SCROLL_EVENT_FLAG_DECELERATING) != 0,
        ) {
        Some(ev) => UplinkKind::ScrollChanged(ev)
        None => raise WireError::InvalidPayload("invalid ScrollChanged payload")
      }
    }
    9 => {
      if len < 64 {
        raise WireError::RecordTruncated(32)
      }
      if view_id <= 0 {
        raise WireError::InvalidPayload("TextInputSnapshot view_id must be > 0")
      }
      if aux != 0 {
        raise WireError::NonZeroReserved(28)
      }
      let version = read_i32_le(bytes, 32)
      let sel_start = read_i32_le(bytes, 36)
      let sel_end = read_i32_le(bytes, 40)
      let marked_start = read_i32_le(bytes, 44)
      let marked_end = read_i32_le(bytes, 48)
      let input_flags = read_i32_le(bytes, 52)
      if (input_flags & TEXT_INPUT_EVENT_FLAGS_VALID_MASK.lnot()) != 0 {
        raise WireError::NonZeroReserved(52)
      }
      let text_units = read_i32_le(bytes, 56)
      if read_i32_le(bytes, 60) != 0 {
        raise WireError::NonZeroReserved(60)
      }
      let text = decode_utf16le_slice(bytes, 64, text_units, len)
      match
        WireTextInputSnapshot::try_new(
          version~,
          sel_start~,
          sel_end~,
          marked_start~,
          marked_end~,
          focused=(input_flags & TEXT_INPUT_EVENT_FLAG_FOCUSED) != 0,
          text~,
        ) {
        Some(snap) => UplinkKind::TextInputSnapshot(snap)
        None =>
          raise WireError::InvalidPayload("invalid TextInputSnapshot payload")
      }
    }
    10 => {
      if len != 40 {
        raise WireError::LengthMismatch(expected=40, actual=len)
      }
      if view_id <= 0 {
        raise WireError::InvalidPayload("TextInputFocus view_id must be > 0")
      }
      if aux != 0 {
        raise WireError::NonZeroReserved(28)
      }
      let focused_raw = read_i32_le(bytes, 32)
      if focused_raw != 0 && focused_raw != 1 {
        raise WireError::InvalidPayload("TextInputFocus focused must be 0 or 1")
      }
      if read_i32_le(bytes, 36) != 0 {
        raise WireError::NonZeroReserved(36)
      }
      UplinkKind::TextInputFocus(focused=focused_raw == 1)
    }
    11 => {
      if len != 48 {
        raise WireError::LengthMismatch(expected=48, actual=len)
      }
      if view_id <= 0 {
        raise WireError::InvalidPayload("NavTransaction view_id must be > 0")
      }
      let phase = match NavTransactionPhase::from_code(aux) {
        Some(p) => p
        None => raise WireError::InvalidPayload("unknown NavTransactionPhase")
      }
      let transaction_id = read_i32_le(bytes, 32)
      if read_i32_le(bytes, 36) != 0 {
        raise WireError::NonZeroReserved(36)
      }
      let progress = read_f64_le(bytes, 40)
      match WireNavTransaction::try_new(phase~, transaction_id~, progress~) {
        Some(tx) => UplinkKind::NavTransaction(tx)
        None =>
          raise WireError::InvalidPayload("invalid NavTransaction payload")
      }
    }
    12 => {
      if len != 40 {
        raise WireError::LengthMismatch(expected=40, actual=len)
      }
      if view_id <= 0 {
        raise WireError::InvalidPayload("CanvasA11yAction view_id must be > 0")
      }
      let action = match CanvasA11yActionKind::from_code(aux) {
        Some(a) => a
        None => raise WireError::InvalidPayload("unknown CanvasA11yActionKind")
      }
      let item_id = read_i32_le(bytes, 32)
      if item_id <= 0 {
        raise WireError::InvalidPayload("CanvasA11yAction item_id must be > 0")
      }
      if read_i32_le(bytes, 36) != 0 {
        raise WireError::NonZeroReserved(36)
      }
      UplinkKind::CanvasA11yAction(action~, item_id~)
    }
    13 => {
      if len != 32 {
        raise WireError::LengthMismatch(expected=32, actual=len)
      }
      if view_id <= 0 {
        raise WireError::InvalidPayload("CanvasBackingLost view_id must be > 0")
      }
      if aux != 0 {
        raise WireError::NonZeroReserved(28)
      }
      UplinkKind::CanvasBackingLost
    }
    14 => {
      if len != 32 {
        raise WireError::LengthMismatch(expected=32, actual=len)
      }
      if view_id <= 0 {
        raise WireError::InvalidPayload("TextInputSubmit view_id must be > 0")
      }
      if aux != 0 {
        raise WireError::NonZeroReserved(28)
      }
      UplinkKind::TextInputSubmit
    }
    _ => raise WireError::UnknownOpcode(kind_code)
  }
  { host_gen, event_seq, view_id, kind }
}
