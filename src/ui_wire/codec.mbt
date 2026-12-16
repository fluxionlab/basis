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
        buf.write_int_le(0)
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
        write_u32_le(buf, 0U)
        buf.write_double_le(props.font_size())
        buf.write_int_le(u1)
        buf.write_int_le(u2)
        buf.write_string_utf16le(text)
        buf.write_string_utf16le(placeholder)
        let raw_len = 64 + (u1 + u2) * 2
        write_zero_pad(buf, rec_len - raw_len)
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
        if read_i32_le(bytes, offset + 52) != 0 {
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
        if read_u32_le(bytes, offset + 44) != 0U {
          raise WireError::NonZeroReserved(offset + 44)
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
            autofill_kind~,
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
      (88, if env.dark_mode() { 1 } else { 0 })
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
      if len != 88 {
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
    _ => raise WireError::UnknownOpcode(kind_code)
  }
  { host_gen, event_seq, view_id, kind }
}
