///|
test "downlink frame roundtrip covers all 9 opcodes and 8-byte alignment" {
  let frame : @ui_wire.DownlinkFrame = {
    host_gen: 3,
    frame_seq: 2,
    base_seq: 1,
    flags: @ui_wire.FLAG_FULL_SYNC,
    ops: [
      @ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Column),
      @ui_wire.DownlinkOp::CreateView(view_id=2, kind=@ui_wire.ViewKind::Row),
      @ui_wire.DownlinkOp::CreateView(view_id=3, kind=@ui_wire.ViewKind::Stack),
      @ui_wire.DownlinkOp::CreateView(view_id=4, kind=@ui_wire.ViewKind::Box),
      @ui_wire.DownlinkOp::CreateView(view_id=5, kind=@ui_wire.ViewKind::Text),
      @ui_wire.DownlinkOp::CreateView(view_id=6, kind=@ui_wire.ViewKind::Button),
      @ui_wire.DownlinkOp::CreateView(view_id=7, kind=@ui_wire.ViewKind::Image),
      @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=1, index=0),
      @ui_wire.DownlinkOp::InsertChild(parent_id=1, child_id=2, index=0),
      @ui_wire.DownlinkOp::RemoveChild(parent_id=1, child_id=4),
      @ui_wire.DownlinkOp::ReorderChildren(parent_id=1, child_ids=[3, 2, 5]),
      @ui_wire.DownlinkOp::SetLayoutFrame(
        view_id=1,
        rect=@ui_wire.WireRect::new(0.0, 44.0, 390.0, 766.0),
      ),
      @ui_wire.DownlinkOp::SetBoxStyle(
        view_id=4,
        style=@ui_wire.WireBoxStyle::new(
          bg_rgba=0x1e293bffU,
          border_rgba=0x334155ffU,
          border_width=1.5,
          corner_radius=12.0,
          opacity=0.95,
          a11y_role=@ui_wire.A11yRole::Group,
          a11y_label="Card 卡片",
        ),
      ),
      @ui_wire.DownlinkOp::SetShapedText(
        view_id=5,
        text=@ui_wire.WireShapedText::new(
          shaped_text_id=2147483647,
          text_rgba=0xffffffffU,
          font_size=18.0,
          text="Count: 42 🚀",
        ),
      ),
      @ui_wire.DownlinkOp::SetImage(
        view_id=7,
        request_id=9,
        tint_rgba=0x00000000U,
        source="avatar://user-1",
      ),
      @ui_wire.DownlinkOp::DestroyView(view_id=4),
    ],
  }
  let encoded = @ui_wire.encode_frame(frame)
  assert_eq(encoded.length() & 7, 0)
  let decoded = @ui_wire.decode_frame(encoded)
  assert_eq(decoded, frame)
  assert_true(decoded.is_full_sync())
}

///|
test "uplink events roundtrip covers all 7 event kinds" {
  let events : Array[@ui_wire.UplinkEvent] = [
    { host_gen: 1, event_seq: 1, view_id: 6, kind: @ui_wire.UplinkKind::Press, },
    {
      host_gen: 1,
      event_seq: 2,
      view_id: 6,
      kind: @ui_wire.UplinkKind::PointerDown(
        @ui_wire.WirePoint::new(12.5, 34.0),
      ),
    },
    {
      host_gen: 1,
      event_seq: 3,
      view_id: 6,
      kind: @ui_wire.UplinkKind::PointerUp(@ui_wire.WirePoint::new(13.0, 35.5)),
    },
    {
      host_gen: 1,
      event_seq: 4,
      view_id: 6,
      kind: @ui_wire.UplinkKind::PointerCancel(
        @ui_wire.WirePoint::new(-1.0, 0.0),
      ),
    },
    {
      host_gen: 1,
      event_seq: 5,
      view_id: 7,
      kind: @ui_wire.UplinkKind::ImageLoaded(
        request_id=3,
        size=@ui_wire.WireSize::new(48.0, 48.0),
      ),
    },
    {
      host_gen: 1,
      event_seq: 6,
      view_id: 7,
      kind: @ui_wire.UplinkKind::ImageFailed(request_id=4),
    },
    {
      host_gen: 1,
      event_seq: 7,
      view_id: 0,
      kind: @ui_wire.UplinkKind::EnvironmentChanged(
        @ui_wire.WireEnvironment::new(
          dark_mode=true,
          width=390.0,
          height=844.0,
          scale=3.0,
          safe_top=47.0,
          safe_left=0.0,
          safe_bottom=34.0,
          safe_right=0.0,
        ),
      ),
    },
  ]
  for ev in events {
    let bytes = @ui_wire.encode_event(ev)
    assert_eq(bytes.length() & 7, 0)
    let decoded = @ui_wire.decode_event(bytes)
    assert_eq(decoded, ev)
  }
}

///|
test "decoder rejects unknown opcode, bad phase order, truncation, and NaN" {
  // Out-of-order phase (DestroyView before CreateView)
  let bad_order : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::DestroyView(view_id=1),
      @ui_wire.DownlinkOp::CreateView(view_id=2, kind=@ui_wire.ViewKind::Box),
    ],
  }
  let order_rejected = try {
    ignore(@ui_wire.encode_frame(bad_order))
    false
  } catch {
    @ui_wire.WireError::InvalidOpOrder(_) => true
    _ => false
  }
  assert_true(order_rejected)

  // Valid single-op frame then mutate opcode byte to 99
  let ok_frame : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Box),
    ],
  }
  let valid_bytes = @ui_wire.encode_frame(ok_frame)
  let arr = valid_bytes.to_array()
  arr[32] = b'\x63' // opcode 99
  let unknown_op_rejected = try {
    ignore(@ui_wire.decode_frame(Bytes::from_array(arr)))
    false
  } catch {
    @ui_wire.WireError::UnknownOpcode(99) => true
    _ => false
  }
  assert_true(unknown_op_rejected)

  // Truncated frame rejected
  let truncated_rejected = try {
    ignore(@ui_wire.decode_frame(valid_bytes[0:24].to_owned()))
    false
  } catch {
    @ui_wire.WireError::TooShort(24) => true
    _ => false
  }
  assert_true(truncated_rejected)

  // NaN / negative / out-of-range constructors rejected
  let nan = 0.0 / 0.0
  assert_true(@ui_wire.WireRect::try_new(nan, 0.0, 10.0, 10.0) is None)
  assert_true(@ui_wire.WireRect::try_new(0.0, 0.0, -1.0, 10.0) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(opacity=1.5) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(opacity=nan) is None)
  assert_true(
    @ui_wire.WireShapedText::try_new(
      shaped_text_id=-1,
      text_rgba=0U,
      font_size=14.0,
      text="",
    )
    is None,
  )
  assert_true(
    @ui_wire.WireShapedText::try_new(
      shaped_text_id=1,
      text_rgba=0U,
      font_size=0.0,
      text="",
    )
    is None,
  )
}

///|
fn write_i32_le_arr(arr : Array[Byte], offset : Int32, val : Int32) -> Unit {
  arr[offset] = (val & 0xff).to_byte()
  arr[offset + 1] = ((val >> 8) & 0xff).to_byte()
  arr[offset + 2] = ((val >> 16) & 0xff).to_byte()
  arr[offset + 3] = ((val >> 24) & 0xff).to_byte()
}

///|
fn make_malformed_record_frame(
  total_len : Int32,
  opcode : Int32,
  rec_len : Int32,
  payload_words : Array[(Int32, Int32)],
) -> Bytes {
  let arr : Array[Byte] = Array::make(total_len, b'\x00')
  write_i32_le_arr(arr, 0, @ui_wire.DOWNLINK_MAGIC)
  write_i32_le_arr(arr, 4, @ui_wire.PROTOCOL_VERSION)
  write_i32_le_arr(arr, 8, total_len)
  write_i32_le_arr(arr, 12, 1) // host_gen
  write_i32_le_arr(arr, 16, 1) // frame_seq
  write_i32_le_arr(arr, 20, 0) // base_seq
  write_i32_le_arr(arr, 24, 1) // op_count
  write_i32_le_arr(arr, 28, 0) // flags
  arr[32] = (opcode & 0xff).to_byte()
  arr[33] = ((opcode >> 8) & 0xff).to_byte()
  arr[34] = b'\x00'
  arr[35] = b'\x00'
  write_i32_le_arr(arr, 36, rec_len)
  for pair in payload_words {
    write_i32_le_arr(arr, pair.0, pair.1)
  }
  Bytes::from_array(arr)
}

///|
test "DEF-01 regression: decode_frame rejects overflowing rec_len across variable and fixed opcodes without panic" {
  // 1. ReorderChildren with rec_len = 0x7ffffff8 and count = 0x1ffffffa (overflows offset + rec_len)
  let reorder_overflow = make_malformed_record_frame(48, 4, 0x7ffffff8, [
    (40, 1),
    (44, 0x1ffffffa),
  ])
  let r1 = try {
    ignore(@ui_wire.decode_frame(reorder_overflow))
    false
  } catch {
    @ui_wire.WireError::RecordTruncated(_) => true
    _ => false
  }
  assert_true(r1)

  // 2. SetImage with rec_len = 0x7ffffff8 and units = 0x3ffffff0
  let image_overflow = make_malformed_record_frame(56, 8, 0x7ffffff8, [
    (40, 1),
    (44, 1),
    (48, 0),
    (52, 0x3ffffff0),
  ])
  let r2 = try {
    ignore(@ui_wire.decode_frame(image_overflow))
    false
  } catch {
    @ui_wire.WireError::RecordTruncated(_) => true
    _ => false
  }
  assert_true(r2)

  // 3. SetBoxStyle with rec_len = 0x7ffffff8
  let box_overflow = make_malformed_record_frame(88, 6, 0x7ffffff8, [(40, 1)])
  let r3 = try {
    ignore(@ui_wire.decode_frame(box_overflow))
    false
  } catch {
    @ui_wire.WireError::RecordTruncated(_) => true
    _ => false
  }
  assert_true(r3)

  // 4. SetShapedText with rec_len = 0x7ffffff8
  let text_overflow = make_malformed_record_frame(64, 7, 0x7ffffff8, [
    (40, 1),
    (44, 1),
  ])
  let r4 = try {
    ignore(@ui_wire.decode_frame(text_overflow))
    false
  } catch {
    @ui_wire.WireError::RecordTruncated(_) => true
    _ => false
  }
  assert_true(r4)

  // 5. Fixed opcode (CreateView) with rec_len = 0x7ffffff8 and INT32_MAX (unaligned)
  let fixed_overflow = make_malformed_record_frame(48, 1, 0x7ffffff8, [
    (40, 1),
    (44, 1),
  ])
  let r5 = try {
    ignore(@ui_wire.decode_frame(fixed_overflow))
    false
  } catch {
    @ui_wire.WireError::RecordTruncated(_) => true
    _ => false
  }
  assert_true(r5)

  let unaligned_max = make_malformed_record_frame(48, 1, 0x7fffffff, [
    (40, 1),
    (44, 1),
  ])
  let r6 = try {
    ignore(@ui_wire.decode_frame(unaligned_max))
    false
  } catch {
    @ui_wire.WireError::BadAlignment(_) => true
    _ => false
  }
  assert_true(r6)
}

///|
fn write_f64_le_arr(arr : Array[Byte], offset : Int32, val : Double) -> Unit {
  let bits = val.reinterpret_as_uint64()
  for i = 0; i < 8; i = i + 1 {
    arr[offset + i] = ((bits >> (i * 8)) & 0xffUL).to_byte()
  }
}

///|
fn expect_decode_frame_err(bytes : Bytes) -> @ui_wire.WireError? {
  try {
    ignore(@ui_wire.decode_frame(bytes))
    None
  } catch {
    err => Some(err)
  }
}

///|
fn expect_encode_frame_err(
  frame : @ui_wire.DownlinkFrame,
) -> @ui_wire.WireError? {
  try {
    ignore(@ui_wire.encode_frame(frame))
    None
  } catch {
    err => Some(err)
  }
}

///|
fn expect_decode_event_err(bytes : Bytes) -> @ui_wire.WireError? {
  try {
    ignore(@ui_wire.decode_event(bytes))
    None
  } catch {
    err => Some(err)
  }
}

///|
fn expect_encode_event_err(ev : @ui_wire.UplinkEvent) -> @ui_wire.WireError? {
  try {
    ignore(@ui_wire.encode_event(ev))
    None
  } catch {
    err => Some(err)
  }
}

///|
fn single_op_bytes(
  op : @ui_wire.DownlinkOp,
) -> Array[Byte] raise @ui_wire.WireError {
  let f : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 2,
    base_seq: 1,
    flags: 0,
    ops: [op],
  }
  @ui_wire.encode_frame(f).to_array()
}

///|
test "downlink header negative boundaries: magic, version, alignment, length, seq, flags, op_count" {
  let base = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 2,
    base_seq: 1,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Box),
    ],
  })
  // TooShort (< 32 bytes)
  for n in [0, 1, 8, 16, 24, 31] {
    assert_true(
      expect_decode_frame_err(base[0:n].to_owned())
      is Some(@ui_wire.WireError::TooShort(_)),
    )
  }
  // BadAlignment (>= 32 bytes, not multiple of 8)
  for n in [33, 36, 39, 44, 47] {
    let buf = Array::make(n, b'\x00')
    assert_true(
      expect_decode_frame_err(Bytes::from_array(buf))
      is Some(@ui_wire.WireError::BadAlignment(_)),
    )
  }
  // BadMagic (0 and UPLINK_MAGIC)
  for bad_magic in [0, @ui_wire.UPLINK_MAGIC, -1] {
    let a = base.to_array()
    write_i32_le_arr(a, 0, bad_magic)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::BadMagic(_)),
    )
  }
  // UnsupportedVersion
  for bad_ver in [0, 2, -1, 99] {
    let a = base.to_array()
    write_i32_le_arr(a, 4, bad_ver)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::UnsupportedVersion(_)),
    )
  }
  // total_bytes mismatch
  for bad_len in [0, 32, 40, 56, -8] {
    let a = base.to_array()
    write_i32_le_arr(a, 8, bad_len)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::LengthMismatch(..)),
    )
  }
  // host_gen <= 0
  for bad_gen in [0, -1, -2147483648] {
    let a = base.to_array()
    write_i32_le_arr(a, 12, bad_gen)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidHeaderField(_)),
    )
  }
  // frame_seq <= 0
  for bad_seq in [0, -1, -2147483648] {
    let a = base.to_array()
    write_i32_le_arr(a, 16, bad_seq)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidHeaderField(_)),
    )
  }
  // base_seq < 0 or frame_seq <= base_seq
  for bad_base in [-1, 2, 3, 2147483647] {
    let a = base.to_array()
    write_i32_le_arr(a, 20, bad_base)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidHeaderField(_)),
    )
  }
  // op_count < 0
  let neg_cnt = base.to_array()
  write_i32_le_arr(neg_cnt, 24, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(neg_cnt))
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )
  // op_count mismatch (0 or 2 for 1 actual op)
  for bad_cnt in [0, 2, 2147483647] {
    let a = base.to_array()
    write_i32_le_arr(a, 24, bad_cnt)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::OpCountMismatch(..)),
    )
  }
  // Unknown flags
  for bad_flags in [2, 3, -1, 0x100] {
    let a = base.to_array()
    write_i32_le_arr(a, 28, bad_flags)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidHeaderField(_)),
    )
  }
}

///|
test "downlink per-opcode negative boundaries cover all 9 opcodes, reserved bytes, padding, NaN/Inf, UTF-16, and phase order" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // Record header checks across ALL 9 opcodes: rec_flags != 0, bad rec_len, overflowing rec_len
  for op_code = 1; op_code <= 9; op_code = op_code + 1 {
    let bad_rec_flags = make_malformed_record_frame(48, op_code, 16, [])
    let arr_f = bad_rec_flags.to_array()
    arr_f[34] = b'\x01'
    assert_true(
      expect_decode_frame_err(Bytes::from_array(arr_f))
      is Some(@ui_wire.WireError::NonZeroReserved(34)),
    )
    for bad_rl in [0, 4, 7, -8, -2147483648, 0x7fffffff] {
      let m = make_malformed_record_frame(48, op_code, bad_rl, [])
      assert_true(
        expect_decode_frame_err(m) is Some(@ui_wire.WireError::BadAlignment(_)),
      )
    }
    for trunc_rl in [24, 0x7ffffff8] {
      let m = make_malformed_record_frame(48, op_code, trunc_rl, [])
      assert_true(
        expect_decode_frame_err(m)
        is Some(@ui_wire.WireError::RecordTruncated(_)),
      )
    }
  }
  // Unknown opcodes (0, 18, 99, 65535)
  for bad_op in [0, 18, 99, 65535] {
    let m = make_malformed_record_frame(48, bad_op, 16, [])
    assert_true(
      expect_decode_frame_err(m) is Some(@ui_wire.WireError::UnknownOpcode(_)),
    )
  }

  // Opcode 1 (CreateView): bad rec_len, view_id <= 0, unknown ViewKind
  assert_true(
    expect_decode_frame_err(
      make_malformed_record_frame(56, 1, 24, [(40, 1), (44, 1)]),
    )
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let cv_bad_id = single_op_bytes(
    @ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Column),
  )
  write_i32_le_arr(cv_bad_id, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cv_bad_id))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  for bad_kind in [-1, 0, 16, 99] {
    let a = single_op_bytes(
      @ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Column),
    )
    write_i32_le_arr(a, 44, bad_kind)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // Opcode 2 (InsertChild): bad rec_len, reserved != 0, parent_id < 0, child_id <= 0, index < 0
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(48, 2, 16, []))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let ic_res = single_op_bytes(
    @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=1, index=0),
  )
  write_i32_le_arr(ic_res, 52, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ic_res))
    is Some(@ui_wire.WireError::NonZeroReserved(52)),
  )
  for bad_field in [(40, -1), (44, 0), (44, -2), (48, -1)] {
    let a = single_op_bytes(
      @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=1, index=0),
    )
    write_i32_le_arr(a, bad_field.0, bad_field.1)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // Opcode 3 (RemoveChild): bad rec_len, parent_id < 0, child_id <= 0
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(56, 3, 24, []))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  for bad_field in [(40, -1), (44, 0), (44, -5)] {
    let a = single_op_bytes(
      @ui_wire.DownlinkOp::RemoveChild(parent_id=1, child_id=2),
    )
    write_i32_le_arr(a, bad_field.0, bad_field.1)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // Opcode 4 (ReorderChildren): rec_len < 16, parent_id < 0, count < 0, count overflow, extra slack, child_id <= 0, non-zero tail pad
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(40, 4, 8, []))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  assert_true(
    expect_decode_frame_err(
      make_malformed_record_frame(48, 4, 16, [(40, -1), (44, 0)]),
    )
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  assert_true(
    expect_decode_frame_err(
      make_malformed_record_frame(48, 4, 16, [(40, 1), (44, -1)]),
    )
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  assert_true(
    expect_decode_frame_err(
      make_malformed_record_frame(48, 4, 16, [(40, 1), (44, 1)]),
    )
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  // Extra 8-byte slack for count = 0 (rec_len=24 instead of 16)
  assert_true(
    expect_decode_frame_err(
      make_malformed_record_frame(56, 4, 24, [(40, 1), (44, 0)]),
    )
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  // Non-zero tail pad on odd count=1 (bytes 52..55 must be zero)
  let rc_pad = single_op_bytes(
    @ui_wire.DownlinkOp::ReorderChildren(parent_id=1, child_ids=[7]),
  )
  rc_pad[55] = b'\x01'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(rc_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(55)),
  )
  let rc_cid = single_op_bytes(
    @ui_wire.DownlinkOp::ReorderChildren(parent_id=1, child_ids=[7]),
  )
  write_i32_le_arr(rc_cid, 48, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(rc_cid))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  // Opcode 5 (SetLayoutFrame): bad rec_len, reserved != 0, view_id <= 0, NaN/±Inf/negative w,h
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(72, 5, 40, []))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let lf_res = single_op_bytes(
    @ui_wire.DownlinkOp::SetLayoutFrame(
      view_id=1,
      rect=@ui_wire.WireRect::new(1.0, 2.0, 3.0, 4.0),
    ),
  )
  write_i32_le_arr(lf_res, 44, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(lf_res))
    is Some(@ui_wire.WireError::NonZeroReserved(44)),
  )
  let lf_id = single_op_bytes(
    @ui_wire.DownlinkOp::SetLayoutFrame(
      view_id=1,
      rect=@ui_wire.WireRect::new(1.0, 2.0, 3.0, 4.0),
    ),
  )
  write_i32_le_arr(lf_id, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(lf_id))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  for
    bad_pair in [
      (48, nan),
      (48, pos_inf),
      (56, neg_inf),
      (64, -0.1),
      (64, nan),
      (72, -1.0),
      (72, pos_inf),
    ] {
    let a = single_op_bytes(
      @ui_wire.DownlinkOp::SetLayoutFrame(
        view_id=1,
        rect=@ui_wire.WireRect::new(1.0, 2.0, 3.0, 4.0),
      ),
    )
    write_f64_le_arr(a, bad_pair.0, bad_pair.1)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // Opcode 6 (SetBoxStyle): rec_len < 56, view_id <= 0, bad role, reserved != 0, bad doubles, bad UTF-16 & tail pad & slack
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(80, 6, 48, []))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  let bs_base = single_op_bytes(
    @ui_wire.DownlinkOp::SetBoxStyle(
      view_id=1,
      style=@ui_wire.WireBoxStyle::new(a11y_label="A"),
    ),
  )
  // view_id <= 0
  let bs_id = bs_base.copy()
  write_i32_le_arr(bs_id, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bs_id))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // unknown a11y_role
  for bad_role in [-1, 13, 99] {
    let a = bs_base.copy()
    write_i32_le_arr(a, 52, bad_role)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  // non-zero reserved flag bit at offset+52 (frame offset 84, bit 6 outside VALID_MASK=63)
  let bs_res = bs_base.copy()
  write_i32_le_arr(bs_res, 84, 64)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bs_res))
    is Some(@ui_wire.WireError::NonZeroReserved(84)),
  )
  // non-zero UTF-16 tail padding ("A" = 2 bytes at 88..89, pad at 90..95)
  let bs_pad = bs_base.copy()
  bs_pad[95] = b'\xff'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bs_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(95)),
  )
  // unpaired high surrogate (0xD800) and lone low surrogate (0xDC00)
  for bad_surr in [0xd800, 0xdc00, 0xdfff] {
    let a = bs_base.copy()
    a[88] = (bad_surr & 0xff).to_byte()
    a[89] = ((bad_surr >> 8) & 0xff).to_byte()
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidUtf16(_)),
    )
  }
  // negative units & overflowing units
  let bs_neg_u = bs_base.copy()
  write_i32_le_arr(bs_neg_u, 80, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bs_neg_u))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let bs_big_u = bs_base.copy()
  write_i32_le_arr(bs_big_u, 80, 10)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bs_big_u))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  // extra slack (units = 0 inside 64-byte record)
  let bs_slack = bs_base.copy()
  write_i32_le_arr(bs_slack, 80, 0)
  bs_slack[88] = b'\x00'
  bs_slack[89] = b'\x00'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bs_slack))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  // border_width / corner_radius / opacity NaN, Inf, out-of-range
  for
    bad_f in [
      (56, -1.0),
      (56, nan),
      (64, -0.5),
      (64, pos_inf),
      (72, -0.01),
      (72, 1.01),
      (72, nan),
      (72, neg_inf),
    ] {
    let a = bs_base.copy()
    write_f64_le_arr(a, bad_f.0, bad_f.1)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // Opcode 7 (SetShapedText): rec_len < 32, view_id <= 0, shaped_text_id < 0, bad font_size, bad UTF-16, tail pad
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(56, 7, 24, []))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  let st_base = single_op_bytes(
    @ui_wire.DownlinkOp::SetShapedText(
      view_id=1,
      text=@ui_wire.WireShapedText::new(
        shaped_text_id=1,
        text_rgba=0xffffffffU,
        font_size=14.0,
        text="Hi",
      ),
    ),
  )
  let st_vid = st_base.copy()
  write_i32_le_arr(st_vid, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(st_vid))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  for bad_tid in [-1, -2147483648] {
    let a = st_base.copy()
    write_i32_le_arr(a, 44, bad_tid)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  for bad_fs in [0.0, -1.0, nan, pos_inf, neg_inf] {
    let a = st_base.copy()
    write_f64_le_arr(a, 56, bad_fs)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  // non-zero tail pad ("Hi" = 4 bytes at 64..67, pad at 68..71)
  let st_pad = st_base.copy()
  st_pad[68] = b'\x01'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(st_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(68)),
  )
  // unpaired high surrogate followed by ASCII 'i'
  let st_surr = st_base.copy()
  st_surr[64] = b'\x00'
  st_surr[65] = b'\xd8'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(st_surr))
    is Some(@ui_wire.WireError::InvalidUtf16(64)),
  )

  // Opcode 8 (SetImage): rec_len < 24, view_id <= 0, request_id < 0, bad UTF-16, tail pad
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(48, 8, 16, []))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  let im_base = single_op_bytes(
    @ui_wire.DownlinkOp::SetImage(
      view_id=1,
      request_id=2,
      tint_rgba=0U,
      source="x",
    ),
  )
  let im_vid = im_base.copy()
  write_i32_le_arr(im_vid, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(im_vid))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let im_req = im_base.copy()
  write_i32_le_arr(im_req, 44, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(im_req))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let im_pad = im_base.copy()
  im_pad[63] = b'\xaa'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(im_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(63)),
  )
  let im_surr = im_base.copy()
  im_surr[56] = b'\x00'
  im_surr[57] = b'\xdc'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(im_surr))
    is Some(@ui_wire.WireError::InvalidUtf16(56)),
  )

  // Opcode 9 (DestroyView): bad rec_len, reserved != 0, view_id <= 0
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(56, 9, 24, []))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let dv_res = single_op_bytes(@ui_wire.DownlinkOp::DestroyView(view_id=1))
  write_i32_le_arr(dv_res, 44, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(dv_res))
    is Some(@ui_wire.WireError::NonZeroReserved(44)),
  )
  let dv_id = single_op_bytes(@ui_wire.DownlinkOp::DestroyView(view_id=1))
  write_i32_le_arr(dv_id, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(dv_id))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  // All backward phase transitions rejected by both encode_frame and decode_frame:
  // (1->0, 2->1, 2->0, 3->2, 3->1, 3->0)
  let p0 = @ui_wire.DownlinkOp::CreateView(
    view_id=1,
    kind=@ui_wire.ViewKind::Box,
  )
  let p1 = @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=1, index=0)
  let p2 = @ui_wire.DownlinkOp::SetLayoutFrame(
    view_id=1,
    rect=@ui_wire.WireRect::zero(),
  )
  let p3 = @ui_wire.DownlinkOp::DestroyView(view_id=1)
  let bad_pairs : Array[(@ui_wire.DownlinkOp, @ui_wire.DownlinkOp)] = [
    (p1, p0),
    (p2, p1),
    (p2, p0),
    (p3, p2),
    (p3, p1),
    (p3, p0),
  ]
  for pair in bad_pairs {
    assert_true(
      expect_encode_frame_err({
        host_gen: 1,
        frame_seq: 1,
        base_seq: 0,
        flags: 0,
        ops: [pair.0, pair.1],
      })
      is Some(@ui_wire.WireError::InvalidOpOrder(1)),
    )
    // Also synthesize raw out-of-order bytes by splicing two encoded single-op records
    let b0 = single_op_bytes(pair.0)
    let b1 = single_op_bytes(pair.1)
    let total = b0.length() + (b1.length() - 32)
    let combined : Array[Byte] = []
    for x in b0 {
      combined.push(x)
    }
    for i = 32; i < b1.length(); i = i + 1 {
      combined.push(b1[i])
    }
    write_i32_le_arr(combined, 8, total)
    write_i32_le_arr(combined, 24, 2)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(combined))
      is Some(@ui_wire.WireError::InvalidOpOrder(1)),
    )
  }
}

///|
test "encode_frame and encode_event reject all invalid header and payload arguments" {
  let ok_op = @ui_wire.DownlinkOp::CreateView(
    view_id=1,
    kind=@ui_wire.ViewKind::Box,
  )
  // encode_frame header rejections
  assert_true(
    expect_encode_frame_err({
      host_gen: 0,
      frame_seq: 1,
      base_seq: 0,
      flags: 0,
      ops: [],
    })
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )
  assert_true(
    expect_encode_frame_err({
      host_gen: 1,
      frame_seq: 0,
      base_seq: 0,
      flags: 0,
      ops: [],
    })
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )
  assert_true(
    expect_encode_frame_err({
      host_gen: 1,
      frame_seq: 2,
      base_seq: -1,
      flags: 0,
      ops: [],
    })
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )
  assert_true(
    expect_encode_frame_err({
      host_gen: 1,
      frame_seq: 2,
      base_seq: 2,
      flags: 0,
      ops: [],
    })
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )
  assert_true(
    expect_encode_frame_err({
      host_gen: 1,
      frame_seq: 1,
      base_seq: 0,
      flags: 2,
      ops: [ok_op],
    })
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )

  // encode_frame per-op invalid payload rejections across all 9 opcodes
  let invalid_ops : Array[@ui_wire.DownlinkOp] = [
    @ui_wire.DownlinkOp::CreateView(view_id=0, kind=@ui_wire.ViewKind::Box),
    @ui_wire.DownlinkOp::InsertChild(parent_id=-1, child_id=1, index=0),
    @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=0, index=0),
    @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=1, index=-1),
    @ui_wire.DownlinkOp::RemoveChild(parent_id=-1, child_id=1),
    @ui_wire.DownlinkOp::RemoveChild(parent_id=0, child_id=0),
    @ui_wire.DownlinkOp::ReorderChildren(parent_id=-1, child_ids=[1]),
    @ui_wire.DownlinkOp::ReorderChildren(parent_id=0, child_ids=[1, 0]),
    @ui_wire.DownlinkOp::SetLayoutFrame(
      view_id=0,
      rect=@ui_wire.WireRect::zero(),
    ),
    @ui_wire.DownlinkOp::SetBoxStyle(
      view_id=0,
      style=@ui_wire.WireBoxStyle::new(),
    ),
    @ui_wire.DownlinkOp::SetShapedText(
      view_id=0,
      text=@ui_wire.WireShapedText::new(
        shaped_text_id=1,
        text_rgba=0U,
        font_size=14.0,
        text="x",
      ),
    ),
    @ui_wire.DownlinkOp::SetImage(
      view_id=0,
      request_id=1,
      tint_rgba=0U,
      source="x",
    ),
    @ui_wire.DownlinkOp::SetImage(
      view_id=1,
      request_id=-1,
      tint_rgba=0U,
      source="x",
    ),
    @ui_wire.DownlinkOp::DestroyView(view_id=0),
  ]
  for op in invalid_ops {
    assert_true(
      expect_encode_frame_err({
        host_gen: 1,
        frame_seq: 1,
        base_seq: 0,
        flags: 0,
        ops: [op],
      })
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // encode_event rejections across all 7 uplink event kinds
  let invalid_events : Array[@ui_wire.UplinkEvent] = [
    { host_gen: 0, event_seq: 1, view_id: 1, kind: @ui_wire.UplinkKind::Press, },
    { host_gen: 1, event_seq: 0, view_id: 1, kind: @ui_wire.UplinkKind::Press, },
    { host_gen: 1, event_seq: 1, view_id: 0, kind: @ui_wire.UplinkKind::Press, },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 0,
      kind: @ui_wire.UplinkKind::PointerDown(@ui_wire.WirePoint::new(0.0, 0.0)),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 0,
      kind: @ui_wire.UplinkKind::PointerUp(@ui_wire.WirePoint::new(0.0, 0.0)),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 0,
      kind: @ui_wire.UplinkKind::PointerCancel(
        @ui_wire.WirePoint::new(0.0, 0.0),
      ),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 0,
      kind: @ui_wire.UplinkKind::ImageLoaded(
        request_id=1,
        size=@ui_wire.WireSize::new(10.0, 10.0),
      ),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 1,
      kind: @ui_wire.UplinkKind::ImageLoaded(
        request_id=0,
        size=@ui_wire.WireSize::new(10.0, 10.0),
      ),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 0,
      kind: @ui_wire.UplinkKind::ImageFailed(request_id=1),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 1,
      kind: @ui_wire.UplinkKind::ImageFailed(request_id=0),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 1,
      kind: @ui_wire.UplinkKind::EnvironmentChanged(
        @ui_wire.WireEnvironment::new(),
      ),
    },
  ]
  for ev in invalid_events {
    assert_true(expect_encode_event_err(ev) is Some(_))
  }
}

///|
test "uplink decode_event negative boundaries cover all 7 event kinds, header errors, and NaN/Inf" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  let press_bytes = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 1,
    view_id: 5,
    kind: @ui_wire.UplinkKind::Press,
  })
  // TooShort / BadAlignment / BadMagic / UnsupportedVersion / LengthMismatch / host_gen<=0 / event_seq<=0 / UnknownOpcode
  assert_true(
    expect_decode_event_err(press_bytes[0:24].to_owned())
    is Some(@ui_wire.WireError::TooShort(24)),
  )
  assert_true(
    expect_decode_event_err(Bytes::from_array(Array::make(36, b'\x00')))
    is Some(@ui_wire.WireError::BadAlignment(36)),
  )
  let bad_magic = press_bytes.to_array()
  write_i32_le_arr(bad_magic, 0, @ui_wire.DOWNLINK_MAGIC)
  assert_true(
    expect_decode_event_err(Bytes::from_array(bad_magic))
    is Some(@ui_wire.WireError::BadMagic(_)),
  )
  let bad_ver = press_bytes.to_array()
  write_i32_le_arr(bad_ver, 4, 2)
  assert_true(
    expect_decode_event_err(Bytes::from_array(bad_ver))
    is Some(@ui_wire.WireError::UnsupportedVersion(2)),
  )
  let bad_tot = press_bytes.to_array()
  write_i32_le_arr(bad_tot, 8, 40)
  assert_true(
    expect_decode_event_err(Bytes::from_array(bad_tot))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let bad_gen = press_bytes.to_array()
  write_i32_le_arr(bad_gen, 12, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(bad_gen))
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )
  let bad_seq = press_bytes.to_array()
  write_i32_le_arr(bad_seq, 16, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(bad_seq))
    is Some(@ui_wire.WireError::InvalidHeaderField(_)),
  )
  for bad_kind in [0, 15, -1, 99] {
    let a = press_bytes.to_array()
    write_i32_le_arr(a, 24, bad_kind)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::UnknownOpcode(_)),
    )
  }

  // Kind 1 (Press): view_id <= 0, aux != 0, wrong length (48)
  let pr_vid = press_bytes.to_array()
  write_i32_le_arr(pr_vid, 20, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(pr_vid))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let pr_aux = press_bytes.to_array()
  write_i32_le_arr(pr_aux, 28, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(pr_aux))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let pr_long = Array::make(48, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    pr_long[i] = press_bytes[i]
  }
  write_i32_le_arr(pr_long, 8, 48)
  assert_true(
    expect_decode_event_err(Bytes::from_array(pr_long))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )

  // Kinds 2/3/4 (PointerDown/Up/Cancel): wrong length (32), view_id <= 0, aux != 0, NaN/±Inf x,y
  for
    kind_ev in [
      @ui_wire.UplinkKind::PointerDown(@ui_wire.WirePoint::new(1.0, 2.0)),
      @ui_wire.UplinkKind::PointerUp(@ui_wire.WirePoint::new(1.0, 2.0)),
      @ui_wire.UplinkKind::PointerCancel(@ui_wire.WirePoint::new(1.0, 2.0)),
    ] {
    let ptr_b = @ui_wire.encode_event({
      host_gen: 1,
      event_seq: 2,
      view_id: 3,
      kind: kind_ev,
    })
    let short_p = ptr_b[0:32].to_owned().to_array()
    write_i32_le_arr(short_p, 8, 32)
    assert_true(
      expect_decode_event_err(Bytes::from_array(short_p))
      is Some(@ui_wire.WireError::LengthMismatch(..)),
    )
    let bad_v = ptr_b.to_array()
    write_i32_le_arr(bad_v, 20, 0)
    assert_true(
      expect_decode_event_err(Bytes::from_array(bad_v))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
    let bad_a = ptr_b.to_array()
    write_i32_le_arr(bad_a, 28, 1)
    assert_true(
      expect_decode_event_err(Bytes::from_array(bad_a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
    for bad_xy in [(32, nan), (32, pos_inf), (40, neg_inf), (40, nan)] {
      let a = ptr_b.to_array()
      write_f64_le_arr(a, bad_xy.0, bad_xy.1)
      assert_true(
        expect_decode_event_err(Bytes::from_array(a))
        is Some(@ui_wire.WireError::InvalidPayload(_)),
      )
    }
  }

  // Kind 5 (ImageLoaded): wrong length, view_id <= 0, aux <= 0, NaN/Inf/negative size
  let il_b = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 3,
    view_id: 7,
    kind: @ui_wire.UplinkKind::ImageLoaded(
      request_id=4,
      size=@ui_wire.WireSize::new(32.0, 32.0),
    ),
  })
  let il_short = il_b[0:32].to_owned().to_array()
  write_i32_le_arr(il_short, 8, 32)
  assert_true(
    expect_decode_event_err(Bytes::from_array(il_short))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let il_v = il_b.to_array()
  write_i32_le_arr(il_v, 20, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(il_v))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let il_aux = il_b.to_array()
  write_i32_le_arr(il_aux, 28, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(il_aux))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  for bad_wh in [(32, -1.0), (32, nan), (40, -0.5), (40, pos_inf)] {
    let a = il_b.to_array()
    write_f64_le_arr(a, bad_wh.0, bad_wh.1)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // Kind 6 (ImageFailed): wrong length, view_id <= 0, aux <= 0
  let if_b = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 4,
    view_id: 7,
    kind: @ui_wire.UplinkKind::ImageFailed(request_id=4),
  })
  let if_long = Array::make(48, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    if_long[i] = if_b[i]
  }
  write_i32_le_arr(if_long, 8, 48)
  assert_true(
    expect_decode_event_err(Bytes::from_array(if_long))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let if_v = if_b.to_array()
  write_i32_le_arr(if_v, 20, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(if_v))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let if_aux = if_b.to_array()
  write_i32_le_arr(if_aux, 28, -1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(if_aux))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  // Kind 7 (EnvironmentChanged): wrong length, view_id != 0, aux not in {0,1}, bad dims/scale/safe areas
  let env_b = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 5,
    view_id: 0,
    kind: @ui_wire.UplinkKind::EnvironmentChanged(
      @ui_wire.WireEnvironment::new(),
    ),
  })
  let env_short = env_b[0:48].to_owned().to_array()
  write_i32_le_arr(env_short, 8, 48)
  assert_true(
    expect_decode_event_err(Bytes::from_array(env_short))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  let env_vid = env_b.to_array()
  write_i32_le_arr(env_vid, 20, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(env_vid))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  for bad_dm in [-1, 2, 255] {
    let a = env_b.to_array()
    write_i32_le_arr(a, 28, bad_dm)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  for
    bad_env_f in [
      (32, 0.0),
      (32, -10.0),
      (32, nan),
      (40, 0.0),
      (40, pos_inf),
      (48, 0.0),
      (48, -1.0),
      (48, neg_inf),
      (56, -1.0),
      (56, nan),
      (64, -1.0),
      (72, -1.0),
      (80, pos_inf),
    ] {
    let a = env_b.to_array()
    write_f64_le_arr(a, bad_env_f.0, bad_env_f.1)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
}

///|
test "Wire* constructors sanitize NaN/Inf/negative values and preserve Eq reflexivity" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // WireRect::new never stores NaN/Inf/negative width or height
  let r = @ui_wire.WireRect::new(nan, pos_inf, -5.0, neg_inf)
  assert_eq(r, @ui_wire.WireRect::zero())
  assert_eq(
    @ui_wire.WireRect::new(-0.0, -0.0, -0.0, -0.0),
    @ui_wire.WireRect::zero(),
  )

  // WirePoint / WireSize
  assert_true(@ui_wire.WirePoint::try_new(nan, 0.0) is None)
  assert_true(@ui_wire.WirePoint::try_new(0.0, pos_inf) is None)
  assert_eq(
    @ui_wire.WirePoint::new(nan, neg_inf),
    @ui_wire.WirePoint::new(0.0, 0.0),
  )
  assert_true(@ui_wire.WireSize::try_new(-1.0, 1.0) is None)
  assert_true(@ui_wire.WireSize::try_new(1.0, nan) is None)
  assert_eq(@ui_wire.WireSize::new(nan, -2.0), @ui_wire.WireSize::new(0.0, 0.0))

  // WireBoxStyle / WireShapedText / WireEnvironment
  let bs = @ui_wire.WireBoxStyle::new(
    border_width=nan,
    corner_radius=-3.0,
    opacity=nan,
  )
  assert_eq(bs.border_width(), 0.0)
  assert_eq(bs.corner_radius(), 0.0)
  assert_eq(bs.opacity(), 1.0)
  assert_eq(@ui_wire.WireBoxStyle::new(opacity=-0.5).opacity(), 0.0)
  assert_eq(@ui_wire.WireBoxStyle::new(opacity=2.5).opacity(), 1.0)
  let st = @ui_wire.WireShapedText::new(
    shaped_text_id=-9,
    text_rgba=0U,
    font_size=nan,
    text="ok",
  )
  assert_eq(st.shaped_text_id(), 0)
  assert_eq(st.font_size(), 14.0)
  let env = @ui_wire.WireEnvironment::new(
    width=nan,
    height=-1.0,
    scale=pos_inf,
    safe_top=nan,
    safe_left=-2.0,
    safe_bottom=neg_inf,
    safe_right=-0.0,
  )
  assert_eq(env.width(), 390.0)
  assert_eq(env.height(), 844.0)
  assert_eq(env.scale(), 2.0)
  assert_eq(env.safe_top(), 0.0)
  assert_eq(env.safe_left(), 0.0)
  assert_eq(env.safe_bottom(), 0.0)
  assert_eq(env.safe_right(), 0.0)
}

///|
test "Q-02 downlink SetScrollProps and SetTextInputProps roundtrip with UTF-16LE CJK/emoji and empty sizes" {
  let frame : @ui_wire.DownlinkFrame = {
    host_gen: 2,
    frame_seq: 5,
    base_seq: 4,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::CreateView(
        view_id=10,
        kind=@ui_wire.ViewKind::ScrollView,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=11,
        kind=@ui_wire.ViewKind::TextField,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=12,
        kind=@ui_wire.ViewKind::MultilineTextField,
      ),
      @ui_wire.DownlinkOp::SetBoxStyle(
        view_id=10,
        style=@ui_wire.WireBoxStyle::new(
          a11y_role=@ui_wire.A11yRole::ScrollArea,
          a11y_label="Main List",
        ),
      ),
      @ui_wire.DownlinkOp::SetBoxStyle(
        view_id=11,
        style=@ui_wire.WireBoxStyle::new(
          a11y_role=@ui_wire.A11yRole::TextField,
          a11y_label="OTP Input",
        ),
      ),
      @ui_wire.DownlinkOp::SetScrollProps(
        view_id=10,
        props=@ui_wire.WireScrollProps::new(
          apply_offset_correction=true,
          horizontal_enabled=false,
          vertical_enabled=true,
          content_width=0.0,
          content_height=0.0,
          offset_x=0.0,
          offset_y=0.0,
        ),
      ),
      @ui_wire.DownlinkOp::SetScrollProps(
        view_id=10,
        props=@ui_wire.WireScrollProps::new(
          apply_offset_correction=false,
          horizontal_enabled=true,
          vertical_enabled=true,
          content_width=420.5,
          content_height=2500000.25,
          offset_x=12.0,
          offset_y=8450.5,
        ),
      ),
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=11,
        props=@ui_wire.WireTextInputProps::new(
          basis_version=0,
          sel_start=0,
          sel_end=6,
          marked_start=-1,
          marked_end=-1,
          focused=true,
          multiline=false,
          apply_text_selection=true,
          editable=true,
          autofill_kind=@ui_wire.AutofillKind::OneTimeCode,
          text_rgba=0x112233ffU,
          font_size=16.0,
          text="123456",
          placeholder="验证码",
        ),
      ),
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=12,
        props=@ui_wire.WireTextInputProps::new(
          basis_version=7,
          sel_start=2,
          sel_end=8,
          marked_start=2,
          marked_end=8,
          focused=true,
          multiline=true,
          apply_text_selection=false,
          editable=true,
          autofill_kind=@ui_wire.AutofillKind::None,
          text_rgba=0x223344ffU,
          font_size=14.5,
          text="你好ni'hao🚀",
          placeholder="请输入备注...",
        ),
      ),
      @ui_wire.DownlinkOp::DestroyView(view_id=99),
    ],
  }
  let encoded = @ui_wire.encode_frame(frame)
  assert_eq(encoded.length() & 7, 0)
  let decoded = @ui_wire.decode_frame(encoded)
  assert_eq(decoded, frame)
}

///|
test "Q-02 uplink ScrollChanged, TextInputSnapshot, and TextInputFocus roundtrip" {
  let ev1 : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 10,
    view_id: 4,
    kind: @ui_wire.UplinkKind::ScrollChanged(
      @ui_wire.WireScrollEvent::new(
        offset_x=0.0,
        offset_y=1234.5,
        viewport_w=0.0,
        viewport_h=640.0,
        dragging=true,
        decelerating=false,
      ),
    ),
  }
  let b1 = @ui_wire.encode_event(ev1)
  assert_eq(b1.length(), 64)
  assert_eq(@ui_wire.decode_event(b1), ev1)

  let ev2 : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 11,
    view_id: 5,
    kind: @ui_wire.UplinkKind::TextInputSnapshot(
      @ui_wire.WireTextInputSnapshot::new(
        version=3,
        sel_start=2,
        sel_end=7,
        marked_start=2,
        marked_end=7,
        focused=true,
        text="中文nihao🎉",
      ),
    ),
  }
  let b2 = @ui_wire.encode_event(ev2)
  assert_eq(b2.length() & 7, 0)
  assert_eq(@ui_wire.decode_event(b2), ev2)

  let ev3 : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 12,
    view_id: 5,
    kind: @ui_wire.UplinkKind::TextInputFocus(focused=false),
  }
  let b3 = @ui_wire.encode_event(ev3)
  assert_eq(b3.length(), 40)
  assert_eq(@ui_wire.decode_event(b3), ev3)
}

///|
test "Q-02 negative wire validation: flags, reserved, floats, selection/marked, UTF-16, overflow" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0

  // SetScrollProps negative cases
  let sp_frame : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetScrollProps(
        view_id=1,
        props=@ui_wire.WireScrollProps::new(
          content_width=100.0,
          content_height=200.0,
        ),
      ),
    ],
  }
  let sp_bytes = @ui_wire.encode_frame(sp_frame)
  // Undefined scroll flag bit 3
  let sp_bad_flag = sp_bytes.to_array()
  write_i32_le_arr(sp_bad_flag, 44, 8)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(sp_bad_flag))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Negative / NaN / Inf content or offset
  for bad_f in [(48, -1.0), (56, nan), (64, -0.5), (72, pos_inf)] {
    let a = sp_bytes.to_array()
    write_f64_le_arr(a, bad_f.0, bad_f.1)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // SetTextInputProps negative cases
  let ti_frame : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=2,
        props=@ui_wire.WireTextInputProps::new(
          basis_version=1,
          sel_start=1,
          sel_end=2,
          marked_start=-1,
          marked_end=-1,
          text="ab",
          placeholder="p",
        ),
      ),
    ],
  }
  let ti_bytes = @ui_wire.encode_frame(ti_frame)
  // Non-zero upper reserved bits in keyboard/return_key word at offset 32+44 = 76
  let ti_res = ti_bytes.to_array()
  write_i32_le_arr(ti_res, 76, 0x00010000)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_res))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Unknown input flag bit 6 at offset 32+32 = 64
  let ti_flag = ti_bytes.to_array()
  write_i32_le_arr(ti_flag, 64, 64)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_flag))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Unknown autofill_kind=5 at offset 32+36 = 68
  let ti_af = ti_bytes.to_array()
  write_i32_le_arr(ti_af, 68, 5)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_af))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // font_size <= 0 or NaN at offset 32+48 = 80
  for bad_fs in [0.0, -12.0, nan, pos_inf] {
    let a = ti_bytes.to_array()
    write_f64_le_arr(a, 80, bad_fs)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  // 32-bit overflow attack on text_units + placeholder_units (DEF-01)
  let ti_ovf = ti_bytes.to_array()
  write_i32_le_arr(ti_ovf, 88, 0x40000001)
  write_i32_le_arr(ti_ovf, 92, 0x40000001)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_ovf))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  // Out-of-range selection sel_end > text_units (at offset 32+20 = 52)
  let ti_sel = ti_bytes.to_array()
  write_i32_le_arr(ti_sel, 52, 5)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_sel))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Invalid marked (-1, 0) at offset 32+28 = 60
  let ti_mk = ti_bytes.to_array()
  write_i32_le_arr(ti_mk, 60, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_mk))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Non-zero trailing padding byte
  let ti_pad = ti_bytes.to_array()
  ti_pad[ti_pad.length() - 1] = b'\xff'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )

  // Uplink ScrollChanged negative cases
  let sc_bytes = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 1,
    view_id: 3,
    kind: @ui_wire.UplinkKind::ScrollChanged(
      @ui_wire.WireScrollEvent::new(
        offset_y=10.0,
        viewport_w=320.0,
        viewport_h=480.0,
      ),
    ),
  })
  let sc_flag = sc_bytes.to_array()
  write_i32_le_arr(sc_flag, 28, 4)
  assert_true(
    expect_decode_event_err(Bytes::from_array(sc_flag))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  let sc_neg = sc_bytes.to_array()
  write_f64_le_arr(sc_neg, 40, -1.0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(sc_neg))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  // Uplink TextInputSnapshot negative cases: version <= 0, non-zero reserved, bad flags, lone surrogate
  let ts_bytes = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 2,
    view_id: 3,
    kind: @ui_wire.UplinkKind::TextInputSnapshot(
      @ui_wire.WireTextInputSnapshot::new(
        version=1,
        sel_start=0,
        sel_end=2,
        text="ab",
      ),
    ),
  })
  let ts_ver0 = ts_bytes.to_array()
  write_i32_le_arr(ts_ver0, 32, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_ver0))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let ts_flag = ts_bytes.to_array()
  write_i32_le_arr(ts_flag, 52, 2)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_flag))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  let ts_res = ts_bytes.to_array()
  write_i32_le_arr(ts_res, 60, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_res))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Lone high surrogate 0xD800 in UTF-16LE payload at offset 64
  let ts_sur = ts_bytes.to_array()
  ts_sur[64] = b'\x00'
  ts_sur[65] = b'\xd8'
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_sur))
    is Some(@ui_wire.WireError::InvalidUtf16(_)),
  )

  // Uplink TextInputFocus negative cases
  let tf_bytes = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 3,
    view_id: 3,
    kind: @ui_wire.UplinkKind::TextInputFocus(focused=true),
  })
  let tf_bad = tf_bytes.to_array()
  write_i32_le_arr(tf_bad, 32, 2)
  assert_true(
    expect_decode_event_err(Bytes::from_array(tf_bad))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let tf_res = tf_bytes.to_array()
  write_i32_le_arr(tf_res, 36, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(tf_res))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )

  // Phase order violation: DestroyView (phase 3) followed by SetScrollProps / SetTextInputProps (phase 2)
  assert_true(
    expect_encode_frame_err({
      host_gen: 1,
      frame_seq: 1,
      base_seq: 0,
      flags: 0,
      ops: [
        @ui_wire.DownlinkOp::DestroyView(view_id=1),
        @ui_wire.DownlinkOp::SetScrollProps(
          view_id=2,
          props=@ui_wire.WireScrollProps::new(),
        ),
      ],
    })
    is Some(@ui_wire.WireError::InvalidOpOrder(1)),
  )
  assert_true(
    expect_encode_frame_err({
      host_gen: 1,
      frame_seq: 1,
      base_seq: 0,
      flags: 0,
      ops: [
        @ui_wire.DownlinkOp::DestroyView(view_id=1),
        @ui_wire.DownlinkOp::SetTextInputProps(
          view_id=2,
          props=@ui_wire.WireTextInputProps::new(),
        ),
      ],
    })
    is Some(@ui_wire.WireError::InvalidOpOrder(1)),
  )

  // Cross-field surrogate boundary in SetTextInputProps: high surrogate at end of text,
  // low surrogate at start of placeholder -> MUST be rejected as InvalidUtf16!
  let pair_frame : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=2,
        props=@ui_wire.WireTextInputProps::new(text="a", placeholder="b"),
      ),
    ],
  }
  let pair_bytes = @ui_wire.encode_frame(pair_frame).to_array()
  // Header(32) + record fixed(64) = offset 96 for text[0], offset 98 for placeholder[0]
  pair_bytes[96] = b'\x00'
  pair_bytes[97] = b'\xd8'
  pair_bytes[98] = b'\x00'
  pair_bytes[99] = b'\xdc'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(pair_bytes))
    is Some(@ui_wire.WireError::InvalidUtf16(_)),
  )

  // Q-02 Wire* constructors sanitize NaN/Inf/negative values and preserve Eq reflexivity
  let sp_san = @ui_wire.WireScrollProps::new(
    content_width=nan,
    content_height=-5.0,
    offset_x=pos_inf,
    offset_y=-0.0,
  )
  assert_eq(sp_san, @ui_wire.WireScrollProps::new())
  let tip_san = @ui_wire.WireTextInputProps::new(
    basis_version=-3,
    sel_start=-1,
    sel_end=99,
    marked_start=-1,
    marked_end=2,
    font_size=nan,
    text="ok",
  )
  assert_eq(tip_san.basis_version(), 0)
  assert_eq(tip_san.sel_start(), 0)
  assert_eq(tip_san.sel_end(), 2)
  assert_eq(tip_san.marked_start(), -1)
  assert_eq(tip_san.marked_end(), -1)
  assert_eq(tip_san.font_size(), 15.0)
  assert_eq(tip_san, tip_san)
  let se_san = @ui_wire.WireScrollEvent::new(
    offset_x=nan,
    offset_y=-1.0,
    viewport_w=pos_inf,
    viewport_h=-0.0,
  )
  assert_eq(se_san, @ui_wire.WireScrollEvent::new())
}

///|
test "Q-02 exhaustive negative boundaries: views, SetScrollProps, SetTextInputProps, ScrollChanged, TextInputSnapshot, TextInputFocus" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // 1. ViewKind (8..10) & A11yRole (6..7) & AutofillKind (0..1) boundary codes
  assert_eq(
    @ui_wire.ViewKind::from_code(8),
    Some(@ui_wire.ViewKind::ScrollView),
  )
  assert_eq(@ui_wire.ViewKind::from_code(9), Some(@ui_wire.ViewKind::TextField))
  assert_eq(
    @ui_wire.ViewKind::from_code(10),
    Some(@ui_wire.ViewKind::MultilineTextField),
  )
  for bad_vk in [-1, 0, 16, 99] {
    assert_true(@ui_wire.ViewKind::from_code(bad_vk) is None)
    let cv = single_op_bytes(
      @ui_wire.DownlinkOp::CreateView(
        view_id=1,
        kind=@ui_wire.ViewKind::ScrollView,
      ),
    )
    write_i32_le_arr(cv, 44, bad_vk)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(cv))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  assert_eq(@ui_wire.A11yRole::from_code(6), Some(@ui_wire.A11yRole::TextField))
  assert_eq(
    @ui_wire.A11yRole::from_code(7),
    Some(@ui_wire.A11yRole::ScrollArea),
  )
  for bad_role in [-1, 13, 255] {
    assert_true(@ui_wire.A11yRole::from_code(bad_role) is None)
  }
  assert_eq(
    @ui_wire.AutofillKind::from_code(0),
    Some(@ui_wire.AutofillKind::None),
  )
  assert_eq(
    @ui_wire.AutofillKind::from_code(1),
    Some(@ui_wire.AutofillKind::OneTimeCode),
  )
  assert_eq(
    @ui_wire.AutofillKind::from_code(2),
    Some(@ui_wire.AutofillKind::Username),
  )
  assert_eq(
    @ui_wire.AutofillKind::from_code(3),
    Some(@ui_wire.AutofillKind::Password),
  )
  assert_eq(
    @ui_wire.AutofillKind::from_code(4),
    Some(@ui_wire.AutofillKind::Email),
  )
  for bad_af in [-1, 5, 100] {
    assert_true(@ui_wire.AutofillKind::from_code(bad_af) is None)
  }

  // 2. encode_frame rejections for Q-02 downlink ops
  for
    bad_op in [
      @ui_wire.DownlinkOp::CreateView(
        view_id=0,
        kind=@ui_wire.ViewKind::ScrollView,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=-1,
        kind=@ui_wire.ViewKind::TextField,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=0,
        kind=@ui_wire.ViewKind::MultilineTextField,
      ),
      @ui_wire.DownlinkOp::SetScrollProps(
        view_id=0,
        props=@ui_wire.WireScrollProps::new(),
      ),
      @ui_wire.DownlinkOp::SetScrollProps(
        view_id=-5,
        props=@ui_wire.WireScrollProps::new(),
      ),
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=0,
        props=@ui_wire.WireTextInputProps::new(),
      ),
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=-2,
        props=@ui_wire.WireTextInputProps::new(),
      ),
    ] {
    assert_true(
      expect_encode_frame_err({
        host_gen: 1,
        frame_seq: 1,
        base_seq: 0,
        flags: 0,
        ops: [bad_op],
      })
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // 3. encode_event rejections for Q-02 uplink events
  let bad_q02_events : Array[@ui_wire.UplinkEvent] = [
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 0,
      kind: @ui_wire.UplinkKind::ScrollChanged(@ui_wire.WireScrollEvent::new()),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: -1,
      kind: @ui_wire.UplinkKind::TextInputSnapshot(
        @ui_wire.WireTextInputSnapshot::new(
          version=1,
          sel_start=0,
          sel_end=0,
          text="",
        ),
      ),
    },
    {
      host_gen: 1,
      event_seq: 1,
      view_id: 0,
      kind: @ui_wire.UplinkKind::TextInputFocus(focused=true),
    },
  ]
  for bad_ev in bad_q02_events {
    assert_true(
      expect_encode_event_err(bad_ev)
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // 4. Downlink SetScrollProps (opcode 10) exhaustive decode rejections
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(72, 10, 40, []))
    is Some(@ui_wire.WireError::LengthMismatch(expected=48, actual=40)),
  )
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(88, 10, 56, []))
    is Some(@ui_wire.WireError::LengthMismatch(expected=48, actual=56)),
  )
  let sp_base = single_op_bytes(
    @ui_wire.DownlinkOp::SetScrollProps(
      view_id=4,
      props=@ui_wire.WireScrollProps::new(
        apply_offset_correction=true,
        horizontal_enabled=true,
        vertical_enabled=true,
        content_width=320.0,
        content_height=1000.0,
        offset_x=10.0,
        offset_y=20.0,
      ),
    ),
  )
  let sp_vid0 = sp_base.copy()
  write_i32_le_arr(sp_vid0, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(sp_vid0))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  for bad_flag in [8, 16, -1, 0x7ffffff8] {
    let a = sp_base.copy()
    write_i32_le_arr(a, 44, bad_flag)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::NonZeroReserved(44)),
    )
  }
  for off in [48, 56, 64, 72] {
    for bad_val in [-0.001, -100.0, nan, pos_inf, neg_inf] {
      let a = sp_base.copy()
      write_f64_le_arr(a, off, bad_val)
      assert_true(
        expect_decode_frame_err(Bytes::from_array(a))
        is Some(@ui_wire.WireError::InvalidPayload(_)),
      )
    }
  }

  // 5. Downlink SetTextInputProps (opcode 11) exhaustive decode rejections
  assert_true(
    expect_decode_frame_err(make_malformed_record_frame(88, 11, 56, []))
    is Some(@ui_wire.WireError::RecordTruncated(32)),
  )
  let ti_base = single_op_bytes(
    @ui_wire.DownlinkOp::SetTextInputProps(
      view_id=5,
      props=@ui_wire.WireTextInputProps::new(
        basis_version=2,
        sel_start=1,
        sel_end=2,
        marked_start=0,
        marked_end=2,
        focused=true,
        multiline=false,
        apply_text_selection=true,
        editable=true,
        autofill_kind=@ui_wire.AutofillKind::OneTimeCode,
        text_rgba=0x112233ffU,
        font_size=14.0,
        text="ab",
        placeholder="cd",
      ),
    ),
  )
  // view_id <= 0
  let ti_vid0 = ti_base.copy()
  write_i32_le_arr(ti_vid0, 40, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_vid0))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // basis_version < 0 (offset 32+12 = 44)
  let ti_bv = ti_base.copy()
  write_i32_le_arr(ti_bv, 44, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_bv))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Invalid selection combinations: sel_start < 0, sel_start > sel_end, sel_end > text_units
  for bad_sel in [(-1, 1), (2, 1), (0, 3)] {
    let a = ti_base.copy()
    write_i32_le_arr(a, 48, bad_sel.0)
    write_i32_le_arr(a, 52, bad_sel.1)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  // Invalid marked combinations: (-1, 0), (0, -1), (-2, -2), (2, 1), (0, 3)
  for bad_mk in [(-1, 0), (0, -1), (-2, -2), (2, 1), (0, 3)] {
    let a = ti_base.copy()
    write_i32_le_arr(a, 56, bad_mk.0)
    write_i32_le_arr(a, 60, bad_mk.1)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  // Negative text_units / placeholder_units & 32-bit overflow & trailing extra bytes
  let ti_neg_tu = ti_base.copy()
  write_i32_le_arr(ti_neg_tu, 88, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_neg_tu))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let ti_neg_pu = ti_base.copy()
  write_i32_le_arr(ti_neg_pu, 92, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_neg_pu))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let ti_ovf2 = ti_base.copy()
  write_i32_le_arr(ti_ovf2, 88, 0x7fffffff)
  write_i32_le_arr(ti_ovf2, 92, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_ovf2))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  // Extra 8 bytes appended to record (rec_len mismatch vs payload)
  let ti_extra = ti_base.copy()
  for _i = 0; _i < 8; _i = _i + 1 {
    ti_extra.push(b'\x00')
  }
  write_i32_le_arr(ti_extra, 8, ti_extra.length())
  write_i32_le_arr(ti_extra, 36, ti_extra.length() - 32)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(ti_extra))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  // Lone low surrogate in text (offset 96) and lone high/low surrogate in placeholder (offset 100)
  for
    bad_utf in [
      (96, b'\x00', b'\xd8'),
      (96, b'\x00', b'\xdc'),
      (100, b'\x00', b'\xd8'),
      (100, b'\x00', b'\xdc'),
    ] {
    let a = ti_base.copy()
    a[bad_utf.0] = bad_utf.1
    a[bad_utf.0 + 1] = bad_utf.2
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidUtf16(_)),
    )
  }

  // 6. Phase-order violations involving SetScrollProps & SetTextInputProps on BOTH encode & decode
  let cv_op = @ui_wire.DownlinkOp::CreateView(
    view_id=1,
    kind=@ui_wire.ViewKind::ScrollView,
  )
  let ins_op = @ui_wire.DownlinkOp::InsertChild(
    parent_id=0,
    child_id=1,
    index=0,
  )
  let sp_op = @ui_wire.DownlinkOp::SetScrollProps(
    view_id=1,
    props=@ui_wire.WireScrollProps::new(),
  )
  let ti_op = @ui_wire.DownlinkOp::SetTextInputProps(
    view_id=1,
    props=@ui_wire.WireTextInputProps::new(),
  )
  let dv_op = @ui_wire.DownlinkOp::DestroyView(view_id=1)
  for
    pair in [
      (sp_op, cv_op),
      (sp_op, ins_op),
      (dv_op, sp_op),
      (ti_op, cv_op),
      (ti_op, ins_op),
      (dv_op, ti_op),
    ] {
    assert_true(
      expect_encode_frame_err({
        host_gen: 1,
        frame_seq: 1,
        base_seq: 0,
        flags: 0,
        ops: [pair.0, pair.1],
      })
      is Some(@ui_wire.WireError::InvalidOpOrder(1)),
    )
    let b0 = single_op_bytes(pair.0)
    let b1 = single_op_bytes(pair.1)
    let total = b0.length() + (b1.length() - 32)
    let combined : Array[Byte] = []
    for x in b0 {
      combined.push(x)
    }
    for i = 32; i < b1.length(); i = i + 1 {
      combined.push(b1[i])
    }
    write_i32_le_arr(combined, 8, total)
    write_i32_le_arr(combined, 24, 2)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(combined))
      is Some(@ui_wire.WireError::InvalidOpOrder(1)),
    )
  }

  // 7. Uplink ScrollChanged (kind 8) exhaustive decode rejections
  let sc_base = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 1,
    view_id: 3,
    kind: @ui_wire.UplinkKind::ScrollChanged(
      @ui_wire.WireScrollEvent::new(
        offset_x=1.0,
        offset_y=2.0,
        viewport_w=320.0,
        viewport_h=480.0,
        dragging=true,
        decelerating=true,
      ),
    ),
  }).to_array()
  let sc_short = sc_base[0:56].to_owned()
  write_i32_le_arr(sc_short, 8, 56)
  assert_true(
    expect_decode_event_err(Bytes::from_array(sc_short))
    is Some(@ui_wire.WireError::LengthMismatch(expected=64, actual=56)),
  )
  let sc_long = sc_base.copy()
  for _i = 0; _i < 8; _i = _i + 1 {
    sc_long.push(b'\x00')
  }
  write_i32_le_arr(sc_long, 8, 72)
  assert_true(
    expect_decode_event_err(Bytes::from_array(sc_long))
    is Some(@ui_wire.WireError::LengthMismatch(expected=64, actual=72)),
  )
  let sc_vid0 = sc_base.copy()
  write_i32_le_arr(sc_vid0, 20, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(sc_vid0))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  for bad_aux in [4, 8, -1] {
    let a = sc_base.copy()
    write_i32_le_arr(a, 28, bad_aux)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::NonZeroReserved(28)),
    )
  }
  for off in [32, 40, 48, 56] {
    for bad_val in [-0.1, nan, pos_inf, neg_inf] {
      let a = sc_base.copy()
      write_f64_le_arr(a, off, bad_val)
      assert_true(
        expect_decode_event_err(Bytes::from_array(a))
        is Some(@ui_wire.WireError::InvalidPayload(_)),
      )
    }
  }

  // 8. Uplink TextInputSnapshot (kind 9) exhaustive decode rejections
  let ts_base = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 2,
    view_id: 4,
    kind: @ui_wire.UplinkKind::TextInputSnapshot(
      @ui_wire.WireTextInputSnapshot::new(
        version=2,
        sel_start=1,
        sel_end=2,
        marked_start=0,
        marked_end=2,
        focused=true,
        text="abc",
      ),
    ),
  }).to_array()
  let ts_short = ts_base[0:56].to_owned()
  write_i32_le_arr(ts_short, 8, 56)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_short))
    is Some(@ui_wire.WireError::RecordTruncated(32)),
  )
  let ts_vid0 = ts_base.copy()
  write_i32_le_arr(ts_vid0, 20, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_vid0))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let ts_aux = ts_base.copy()
  write_i32_le_arr(ts_aux, 28, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_aux))
    is Some(@ui_wire.WireError::NonZeroReserved(28)),
  )
  for bad_ver in [0, -1, -99] {
    let a = ts_base.copy()
    write_i32_le_arr(a, 32, bad_ver)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  for bad_sel in [(-1, 1), (2, 1), (0, 4)] {
    let a = ts_base.copy()
    write_i32_le_arr(a, 36, bad_sel.0)
    write_i32_le_arr(a, 40, bad_sel.1)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  for bad_mk in [(-1, 0), (0, -1), (2, 1), (0, 4)] {
    let a = ts_base.copy()
    write_i32_le_arr(a, 44, bad_mk.0)
    write_i32_le_arr(a, 48, bad_mk.1)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  // Negative text_units, 32-bit overflow text_units, trailing extra 8 bytes, non-zero padding byte
  let ts_neg_tu = ts_base.copy()
  write_i32_le_arr(ts_neg_tu, 56, -1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_neg_tu))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let ts_ovf = ts_base.copy()
  write_i32_le_arr(ts_ovf, 56, 0x40000001)
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_ovf))
    is Some(@ui_wire.WireError::RecordTruncated(_)),
  )
  let ts_extra = ts_base.copy()
  for _i = 0; _i < 8; _i = _i + 1 {
    ts_extra.push(b'\x00')
  }
  write_i32_le_arr(ts_extra, 8, ts_extra.length())
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_extra))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  // "abc" = 3 units = 6 bytes -> 2 padding bytes at [70..72)
  let ts_pad = ts_base.copy()
  ts_pad[71] = b'\x55'
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(71)),
  )
  // Lone low surrogate 0xDC00 in text
  let ts_low = ts_base.copy()
  ts_low[64] = b'\x00'
  ts_low[65] = b'\xdc'
  assert_true(
    expect_decode_event_err(Bytes::from_array(ts_low))
    is Some(@ui_wire.WireError::InvalidUtf16(_)),
  )

  // 9. Uplink TextInputFocus (kind 10) exhaustive decode rejections
  let tf_base = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 3,
    view_id: 4,
    kind: @ui_wire.UplinkKind::TextInputFocus(focused=false),
  }).to_array()
  let tf_short = tf_base[0:32].to_owned()
  write_i32_le_arr(tf_short, 8, 32)
  assert_true(
    expect_decode_event_err(Bytes::from_array(tf_short))
    is Some(@ui_wire.WireError::LengthMismatch(expected=40, actual=32)),
  )
  let tf_long = tf_base.copy()
  for _i = 0; _i < 8; _i = _i + 1 {
    tf_long.push(b'\x00')
  }
  write_i32_le_arr(tf_long, 8, 48)
  assert_true(
    expect_decode_event_err(Bytes::from_array(tf_long))
    is Some(@ui_wire.WireError::LengthMismatch(expected=40, actual=48)),
  )
  let tf_vid0 = tf_base.copy()
  write_i32_le_arr(tf_vid0, 20, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(tf_vid0))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let tf_aux = tf_base.copy()
  write_i32_le_arr(tf_aux, 28, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(tf_aux))
    is Some(@ui_wire.WireError::NonZeroReserved(28)),
  )
  for bad_f in [-1, 2, 255] {
    let a = tf_base.copy()
    write_i32_le_arr(a, 32, bad_f)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // 10. WireTextInputSnapshot::new sanitization & Eq reflexivity
  let snap_san = @ui_wire.WireTextInputSnapshot::new(
    version=0,
    sel_start=-5,
    sel_end=99,
    marked_start=2,
    marked_end=1,
    focused=true,
    text="xy",
  )
  assert_eq(snap_san.version(), 1)
  assert_eq(snap_san.sel_start(), 0)
  assert_eq(snap_san.sel_end(), 2)
  assert_eq(snap_san.marked_start(), -1)
  assert_eq(snap_san.marked_end(), -1)
  assert_eq(snap_san, snap_san)
}

///|
fn make_test_locus_wire_v1(
  flags~ : Int32 = 1,
  include_text_id~ : Int32 = 0,
  empty_ops~ : Bool = false,
) -> Bytes {
  let buf : Array[Byte] = []
  fn push_i32(v : Int32) -> Unit {
    buf.push((v & 0xff).to_byte())
    buf.push(((v >> 8) & 0xff).to_byte())
    buf.push(((v >> 16) & 0xff).to_byte())
    buf.push(((v >> 24) & 0xff).to_byte())
  }
  fn push_u32(v : UInt32) -> Unit {
    push_i32(v.reinterpret_as_int())
  }
  fn push_f64(v : Double) -> Unit {
    let bits = v.reinterpret_as_uint64()
    push_u32((bits & 0xffffffffUL).to_uint())
    push_u32(((bits >> 32) & 0xffffffffUL).to_uint())
  }
  let cmd_count = if empty_ops {
    0
  } else if include_text_id > 0 {
    4
  } else {
    3
  }
  // Header: 24 bytes, 1 damage rect (32 bytes)
  // Ops when !empty_ops: PushTransform(56) + DrawRectFill(80) + [DrawTextRun(136)] + PopTransform(8)
  let total_len = 24 +
    32 +
    (if empty_ops {
      0
    } else {
      56 + 80 + (if include_text_id > 0 { 136 } else { 0 }) + 8
    })
  push_u32(@ui_wire.LOCUS_WIRE_MAGIC)
  push_i32(@ui_wire.LOCUS_WIRE_VERSION)
  push_i32(1) // damage_count
  push_i32(cmd_count) // command_count
  push_i32(total_len)
  push_i32(flags)
  // Damage rect: (0, 0, 256, 160)
  push_f64(0.0)
  push_f64(0.0)
  push_f64(256.0)
  push_f64(160.0)
  if !empty_ops {
    // PushTransform (opcode 1, 56B): identity + translate(4, 6)
    push_i32(1)
    push_i32(56)
    push_f64(1.0)
    push_f64(0.0)
    push_f64(0.0)
    push_f64(1.0)
    push_f64(4.0)
    push_f64(6.0)
    // DrawRectFill (opcode 9, 80B): rect + Solid paint (1, 0, RGBA f64*4)
    push_i32(9)
    push_i32(80)
    push_f64(10.0)
    push_f64(20.0)
    push_f64(40.0)
    push_f64(30.0)
    push_i32(1)
    push_i32(0)
    push_f64(0.2)
    push_f64(0.4)
    push_f64(0.8)
    push_f64(1.0)
    if include_text_id > 0 {
      // DrawTextRun (opcode 16, 136B)
      push_i32(16)
      push_i32(136)
      push_i32(include_text_id)
      push_i32(1) // has_baseline
      push_f64(12.0) // baseline
      // bounds
      push_f64(8.0)
      push_f64(8.0)
      push_f64(64.0)
      push_f64(18.0)
      // text color
      push_f64(0.0)
      push_f64(0.0)
      push_f64(0.0)
      push_f64(1.0)
      // decoration tag + has_deco_color
      push_i32(0)
      push_i32(0)
      // deco color
      push_f64(0.0)
      push_f64(0.0)
      push_f64(0.0)
      push_f64(0.0)
      // deco thickness
      push_f64(1.0)
    }
    // PopTransform (opcode 2, 8B)
    push_i32(2)
    push_i32(8)
  }
  Bytes::from_array(buf)
}

///|
test "Q-03 downlink/uplink wire roundtrip (nav, sheet, canvas, a11y, haptic, env 88B/104B)" {
  // Verify new ViewKind, A11yRole, HapticKind, NavTransactionPhase, CanvasA11yActionKind codes.
  assert_eq(
    @ui_wire.ViewKind::from_code(11),
    Some(@ui_wire.ViewKind::NavigationStack),
  )
  assert_eq(
    @ui_wire.ViewKind::from_code(12),
    Some(@ui_wire.ViewKind::BottomSheet),
  )
  assert_eq(
    @ui_wire.ViewKind::from_code(13),
    Some(@ui_wire.ViewKind::CanvasView),
  )
  assert_eq(
    @ui_wire.ViewKind::from_code(14),
    Some(@ui_wire.ViewKind::ModalDialog),
  )
  assert_eq(
    @ui_wire.ViewKind::from_code(15),
    Some(@ui_wire.ViewKind::Pressable),
  )
  assert_eq(@ui_wire.ViewKind::from_code(16), None)
  assert_eq(@ui_wire.A11yRole::from_code(8), Some(@ui_wire.A11yRole::Canvas))
  assert_eq(
    @ui_wire.A11yRole::from_code(9),
    Some(@ui_wire.A11yRole::Adjustable),
  )
  assert_eq(@ui_wire.A11yRole::from_code(10), Some(@ui_wire.A11yRole::Sheet))
  assert_eq(@ui_wire.A11yRole::from_code(11), Some(@ui_wire.A11yRole::Dialog))
  assert_eq(@ui_wire.A11yRole::from_code(12), Some(@ui_wire.A11yRole::Alert))
  assert_eq(@ui_wire.A11yRole::from_code(13), None)
  for code in [1, 2, 3, 4, 5, 6, 7] {
    assert_eq(@ui_wire.HapticKind::from_code(code).unwrap().to_code(), code)
  }
  assert_eq(@ui_wire.HapticKind::from_code(0), None)
  assert_eq(@ui_wire.HapticKind::from_code(8), None)
  for code in [1, 2, 3, 4] {
    assert_eq(
      @ui_wire.NavTransactionPhase::from_code(code).unwrap().to_code(),
      code,
    )
    assert_eq(
      @ui_wire.CanvasA11yActionKind::from_code(code).unwrap().to_code(),
      code,
    )
  }
  assert_eq(@ui_wire.NavTransactionPhase::from_code(0), None)
  assert_eq(@ui_wire.NavTransactionPhase::from_code(5), None)
  assert_eq(@ui_wire.CanvasA11yActionKind::from_code(0), None)
  assert_eq(@ui_wire.CanvasA11yActionKind::from_code(5), None)

  // Downlink roundtrip with opcodes 12..15 including odd active_text_ids padding & empty-ops clear frame.
  let locus_wire = make_test_locus_wire_v1(flags=1, include_text_id=7)
  let locus_clear = make_test_locus_wire_v1(flags=0, empty_ops=true)
  let frame : @ui_wire.DownlinkFrame = {
    host_gen: 2,
    frame_seq: 5,
    base_seq: 4,
    flags: @ui_wire.FLAG_FULL_SYNC,
    ops: [
      @ui_wire.DownlinkOp::CreateView(
        view_id=10,
        kind=@ui_wire.ViewKind::NavigationStack,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=11,
        kind=@ui_wire.ViewKind::BottomSheet,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=12,
        kind=@ui_wire.ViewKind::CanvasView,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=13,
        kind=@ui_wire.ViewKind::CanvasView,
      ),
      @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=10, index=0),
      @ui_wire.DownlinkOp::SetNavOverlayProps(
        view_id=10,
        props=@ui_wire.WireNavOverlayProps::try_new(
          active_page_view_id=20,
          transaction_id=3,
          modal_a11y_isolate=true,
          restore_focus=false,
          sheet_open=false,
          progress=0.45,
        ).unwrap(),
      ),
      @ui_wire.DownlinkOp::SetNavOverlayProps(
        view_id=11,
        props=@ui_wire.WireNavOverlayProps::try_new(
          active_page_view_id=21,
          transaction_id=0,
          modal_a11y_isolate=true,
          restore_focus=true,
          sheet_open=true,
          progress=0.0,
        ).unwrap(),
      ),
      // Odd active_text_ids count (3) exercises 4-byte zero padding before locus wire bytes.
      @ui_wire.DownlinkOp::SetCanvasFrame(
        view_id=12,
        frame=@ui_wire.WireCanvasFrame::try_new(
          full_redraw=true,
          logical_width=256.0,
          logical_height=160.0,
          scale=2.0,
          active_text_ids=[3, 7, 19],
          wire_bytes=locus_wire,
        ).unwrap(),
      ),
      // Empty-ops clear frame (damage_count=1, command_count=0) + zero active_text_ids.
      @ui_wire.DownlinkOp::SetCanvasFrame(
        view_id=13,
        frame=@ui_wire.WireCanvasFrame::try_new(
          full_redraw=false,
          logical_width=128.0,
          logical_height=64.0,
          scale=2.0,
          active_text_ids=[],
          wire_bytes=locus_clear,
        ).unwrap(),
      ),
      // Sync-only active_text_ids frame (wire_len == 0).
      @ui_wire.DownlinkOp::SetCanvasFrame(
        view_id=12,
        frame=@ui_wire.WireCanvasFrame::try_new(
          full_redraw=false,
          logical_width=256.0,
          logical_height=160.0,
          scale=2.0,
          active_text_ids=[7],
          wire_bytes=Bytes::make(0, b'\x00'),
        ).unwrap(),
      ),
      @ui_wire.DownlinkOp::SetCanvasA11yNodes(view_id=12, nodes=[
        @ui_wire.WireCanvasA11yNode::try_new(
          item_id=1,
          role=@ui_wire.A11yRole::Adjustable,
          actions_mask=@ui_wire.CANVAS_A11Y_ACTION_INCREMENT |
            @ui_wire.CANVAS_A11Y_ACTION_DECREMENT |
            @ui_wire.CANVAS_A11Y_ACTION_DELETE,
          rect=@ui_wire.WireRect::new(40.0, 20.0, 24.0, 24.0),
          label="Series P",
          value="80% 📈",
        ).unwrap(),
        @ui_wire.WireCanvasA11yNode::try_new(
          item_id=2,
          role=@ui_wire.A11yRole::Button,
          actions_mask=@ui_wire.CANVAS_A11Y_ACTION_ACTIVATE,
          rect=@ui_wire.WireRect::new(100.0, 40.0, 32.0, 32.0),
          label="点位 Q",
          value="42",
        ).unwrap(),
      ]),
      @ui_wire.DownlinkOp::SetCanvasA11yNodes(view_id=13, nodes=[]),
      @ui_wire.DownlinkOp::TriggerHaptic(
        view_id=0,
        kind=@ui_wire.HapticKind::Success,
        haptic_seq=1,
      ),
      @ui_wire.DownlinkOp::TriggerHaptic(
        view_id=12,
        kind=@ui_wire.HapticKind::Medium,
        haptic_seq=2,
      ),
      @ui_wire.DownlinkOp::DestroyView(view_id=99),
    ],
  }
  let encoded = @ui_wire.encode_frame(frame)
  assert_eq(encoded.length() % 8, 0)
  let decoded = @ui_wire.decode_frame(encoded)
  assert_eq(decoded, frame)

  // EnvironmentChanged backwards compatibility: 88B for (0.0, 1.0), 104B otherwise.
  let env88 : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 1,
    view_id: 0,
    kind: @ui_wire.UplinkKind::EnvironmentChanged(
      @ui_wire.WireEnvironment::try_new(
        dark_mode=false,
        width=390.0,
        height=844.0,
        scale=3.0,
        safe_top=59.0,
        safe_left=0.0,
        safe_bottom=34.0,
        safe_right=0.0,
      ).unwrap(),
    ),
  }
  let b88 = @ui_wire.encode_event(env88)
  assert_eq(b88.length(), 88)
  assert_eq(@ui_wire.decode_event(b88), env88)

  let env104 : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 2,
    view_id: 0,
    kind: @ui_wire.UplinkKind::EnvironmentChanged(
      @ui_wire.WireEnvironment::try_new(
        dark_mode=true,
        width=844.0,
        height=390.0,
        scale=3.0,
        safe_top=0.0,
        safe_left=59.0,
        safe_bottom=21.0,
        safe_right=59.0,
        keyboard_inset=260.0,
        font_scale=1.5,
      ).unwrap(),
    ),
  }
  let b104 = @ui_wire.encode_event(env104)
  assert_eq(b104.length(), 104)
  assert_eq(@ui_wire.decode_event(b104), env104)

  // Uplink kinds 11..13 roundtrip.
  let nav_ev : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 3,
    view_id: 10,
    kind: @ui_wire.UplinkKind::NavTransaction(
      @ui_wire.WireNavTransaction::try_new(
        phase=@ui_wire.NavTransactionPhase::Progress,
        transaction_id=7,
        progress=0.625,
      ).unwrap(),
    ),
  }
  let b_nav = @ui_wire.encode_event(nav_ev)
  assert_eq(b_nav.length(), 48)
  assert_eq(@ui_wire.decode_event(b_nav), nav_ev)

  let a11y_ev : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 4,
    view_id: 12,
    kind: @ui_wire.UplinkKind::CanvasA11yAction(
      action=@ui_wire.CanvasA11yActionKind::Increment,
      item_id=1,
    ),
  }
  let b_a11y = @ui_wire.encode_event(a11y_ev)
  assert_eq(b_a11y.length(), 40)
  assert_eq(@ui_wire.decode_event(b_a11y), a11y_ev)

  let lost_ev : @ui_wire.UplinkEvent = {
    host_gen: 1,
    event_seq: 5,
    view_id: 12,
    kind: @ui_wire.UplinkKind::CanvasBackingLost,
  }
  let b_lost = @ui_wire.encode_event(lost_ev)
  assert_eq(b_lost.length(), 32)
  assert_eq(@ui_wire.decode_event(b_lost), lost_ev)
}

///|
test "Q-03 wire negative mutations reject unknown flags, bad text IDs, unbalanced locus stack, bad env/nav/a11y" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0

  // 1. SetNavOverlayProps negative mutations
  let nav_frame = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetNavOverlayProps(
        view_id=10,
        props=@ui_wire.WireNavOverlayProps::new(
          active_page_view_id=20,
          transaction_id=1,
          modal_a11y_isolate=true,
          progress=0.5,
        ),
      ),
    ],
  }).to_array()
  // Unknown nav flag bit 3 (8)
  let nav_bad_flag = nav_frame.copy()
  write_i32_le_arr(nav_bad_flag, 32 + 20, 8)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(nav_bad_flag))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Progress > 1.0, < 0.0, NaN
  for bad_p in [-0.1, 1.01, nan, pos_inf] {
    let a = nav_frame.copy()
    write_f64_le_arr(a, 32 + 24, bad_p)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  // Negative active_page_view_id and transaction_id
  let nav_neg_page = nav_frame.copy()
  write_i32_le_arr(nav_neg_page, 32 + 12, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(nav_neg_page))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let nav_neg_tx = nav_frame.copy()
  write_i32_le_arr(nav_neg_tx, 32 + 16, -1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(nav_neg_tx))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  // 2. SetCanvasFrame negative mutations
  let locus_wire = make_test_locus_wire_v1(flags=1, include_text_id=7)
  let cf_base = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetCanvasFrame(
        view_id=12,
        frame=@ui_wire.WireCanvasFrame::try_new(
          full_redraw=true,
          logical_width=256.0,
          logical_height=160.0,
          scale=2.0,
          active_text_ids=[3, 7, 19],
          wire_bytes=locus_wire,
        ).unwrap(),
      ),
    ],
  }).to_array()
  // Unknown canvas_flags bit 1 (2)
  let cf_bad_flag = cf_base.copy()
  write_i32_le_arr(cf_bad_flag, 32 + 12, 2)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_bad_flag))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Non-ascending active_text_ids ([3, 19, 7])
  let cf_unsorted = cf_base.copy()
  write_i32_le_arr(cf_unsorted, 32 + 52, 19)
  write_i32_le_arr(cf_unsorted, 32 + 56, 7)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_unsorted))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Duplicate active_text_ids ([3, 7, 7])
  let cf_dup = cf_base.copy()
  write_i32_le_arr(cf_dup, 32 + 56, 7)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_dup))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Non-zero 4-byte padding after 3 active_text_ids (offset 32 + 60..64)
  let cf_pad = cf_base.copy()
  cf_pad[32 + 60] = b'\x01'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // DrawTextRun shaped_text_id=7 absent from active_text_ids ([3, 8, 19])
  let cf_missing_tid = cf_base.copy()
  write_i32_le_arr(cf_missing_tid, 32 + 52, 8)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_missing_tid))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Bad locus wire flags (2) at wire_start + 20 (wire_start = 32 + 64 = 96)
  let cf_locus_flag = cf_base.copy()
  write_i32_le_arr(cf_locus_flag, 96 + 20, 2)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_locus_flag))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Bad locus wire magic
  let cf_locus_magic = cf_base.copy()
  write_i32_le_arr(cf_locus_magic, 96, 0x12345678)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_locus_magic))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Unbalanced locus stack: replace PopTransform (opcode 2) with PopClip (opcode 6)
  // wire_start=96, header=24, damage=32, PushTransform=56, DrawRectFill=80, DrawTextRun=136 -> PopTransform at 96+24+32+56+80+136 = 424
  let cf_unbalanced = cf_base.copy()
  write_i32_le_arr(cf_unbalanced, 424, 6)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_unbalanced))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Unknown locus opcode 99
  let cf_unknown_op = cf_base.copy()
  write_i32_le_arr(cf_unknown_op, 424, 99)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(cf_unknown_op))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Reject non-positive / NaN logical_width, logical_height, scale
  for off in [32 + 16, 32 + 24, 32 + 32] {
    for bad_v in [0.0, -1.0, nan, pos_inf] {
      let a = cf_base.copy()
      write_f64_le_arr(a, off, bad_v)
      assert_true(
        expect_decode_frame_err(Bytes::from_array(a))
        is Some(@ui_wire.WireError::InvalidPayload(_)),
      )
    }
  }
  // Encode rejects DrawTextRun shaped_text_id absent from active_text_ids
  let bad_cf_encode = try {
    ignore(
      @ui_wire.encode_frame({
        host_gen: 1,
        frame_seq: 1,
        base_seq: 0,
        flags: 0,
        ops: [
          @ui_wire.DownlinkOp::SetCanvasFrame(
            view_id=12,
            frame=@ui_wire.WireCanvasFrame::new(
              logical_width=256.0,
              logical_height=160.0,
              scale=2.0,
              active_text_ids=[3],
              wire_bytes=locus_wire,
            ),
          ),
        ],
      }),
    )
    false
  } catch {
    @ui_wire.WireError::InvalidPayload(_) => true
    _ => false
  }
  assert_true(bad_cf_encode)

  // 3. SetCanvasA11yNodes negative mutations
  let a11y_frame = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetCanvasA11yNodes(view_id=12, nodes=[
        @ui_wire.WireCanvasA11yNode::new(
          item_id=1,
          role=@ui_wire.A11yRole::Adjustable,
          actions_mask=3,
          rect=@ui_wire.WireRect::new(1.0, 2.0, 10.0, 10.0),
          label="A",
          value="1",
        ),
        @ui_wire.WireCanvasA11yNode::new(
          item_id=2,
          role=@ui_wire.A11yRole::Button,
          actions_mask=1,
          rect=@ui_wire.WireRect::new(20.0, 2.0, 10.0, 10.0),
          label="B",
          value="2",
        ),
      ]),
    ],
  }).to_array()
  // Duplicate item_id (set second node's item_id to 1): first node starts at 32+16=48, length=align8(56+4)=64 -> second at 112
  let a11y_dup = a11y_frame.copy()
  write_i32_le_arr(a11y_dup, 112, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(a11y_dup))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  // Unknown actions_mask bit 4 (16)
  let a11y_bad_act = a11y_frame.copy()
  write_i32_le_arr(a11y_bad_act, 48 + 8, 16)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(a11y_bad_act))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Non-zero reserved word at 48 + 12
  let a11y_res = a11y_frame.copy()
  write_i32_le_arr(a11y_res, 48 + 12, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(a11y_res))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Non-zero UTF-16 padding byte at 48 + 60..64
  let a11y_pad = a11y_frame.copy()
  a11y_pad[48 + 60] = b'\xff'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(a11y_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Invalid lone surrogate in label at 48 + 56
  let a11y_utf16 = a11y_frame.copy()
  a11y_utf16[48 + 56] = b'\x00'
  a11y_utf16[48 + 57] = b'\xd8'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(a11y_utf16))
    is Some(@ui_wire.WireError::InvalidUtf16(_)),
  )

  // 4. TriggerHaptic negative mutations
  let hap_frame = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::TriggerHaptic(
        view_id=0,
        kind=@ui_wire.HapticKind::Light,
        haptic_seq=1,
      ),
    ],
  }).to_array()
  let hap_bad_kind = hap_frame.copy()
  write_i32_le_arr(hap_bad_kind, 32 + 12, 99)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(hap_bad_kind))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let hap_bad_seq = hap_frame.copy()
  write_i32_le_arr(hap_bad_seq, 32 + 16, 0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(hap_bad_seq))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let hap_res = hap_frame.copy()
  write_i32_le_arr(hap_res, 32 + 20, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(hap_res))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
  // Phase ordering: TriggerHaptic (phase 2) after DestroyView (phase 3) rejected
  let bad_phase = try {
    ignore(
      @ui_wire.encode_frame({
        host_gen: 1,
        frame_seq: 1,
        base_seq: 0,
        flags: 0,
        ops: [
          @ui_wire.DownlinkOp::DestroyView(view_id=1),
          @ui_wire.DownlinkOp::TriggerHaptic(
            view_id=0,
            kind=@ui_wire.HapticKind::Light,
            haptic_seq=1,
          ),
        ],
      }),
    )
    false
  } catch {
    @ui_wire.WireError::InvalidOpOrder(_) => true
    _ => false
  }
  assert_true(bad_phase)

  // 5. EnvironmentChanged 104B negative mutations
  let env104 = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 1,
    view_id: 0,
    kind: @ui_wire.UplinkKind::EnvironmentChanged(
      @ui_wire.WireEnvironment::new(keyboard_inset=200.0, font_scale=1.25),
    ),
  }).to_array()
  let env96 = env104[0:96].to_owned()
  write_i32_le_arr(env96, 8, 96)
  assert_true(
    expect_decode_event_err(Bytes::from_array(env96))
    is Some(@ui_wire.WireError::LengthMismatch(..)),
  )
  for bad_kb in [-1.0, nan, pos_inf] {
    let a = env104.copy()
    write_f64_le_arr(a, 88, bad_kb)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }
  for bad_fs in [0.0, -0.5, 8.1, nan, pos_inf] {
    let a = env104.copy()
    write_f64_le_arr(a, 96, bad_fs)
    assert_true(
      expect_decode_event_err(Bytes::from_array(a))
      is Some(@ui_wire.WireError::InvalidPayload(_)),
    )
  }

  // 6. Uplink NavTransaction (11), CanvasA11yAction (12), CanvasBackingLost (13) negative mutations
  let nav_ev = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 1,
    view_id: 10,
    kind: @ui_wire.UplinkKind::NavTransaction(
      @ui_wire.WireNavTransaction::new(
        phase=@ui_wire.NavTransactionPhase::Start,
        transaction_id=1,
        progress=0.0,
      ),
    ),
  }).to_array()
  let nav_bad_phase = nav_ev.copy()
  write_i32_le_arr(nav_bad_phase, 28, 5)
  assert_true(
    expect_decode_event_err(Bytes::from_array(nav_bad_phase))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let nav_bad_tx = nav_ev.copy()
  write_i32_le_arr(nav_bad_tx, 32, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(nav_bad_tx))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let nav_res = nav_ev.copy()
  write_i32_le_arr(nav_res, 36, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(nav_res))
    is Some(@ui_wire.WireError::NonZeroReserved(36)),
  )
  let nav_bad_prog = nav_ev.copy()
  write_f64_le_arr(nav_bad_prog, 40, 1.5)
  assert_true(
    expect_decode_event_err(Bytes::from_array(nav_bad_prog))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  let a11y_ev = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 2,
    view_id: 12,
    kind: @ui_wire.UplinkKind::CanvasA11yAction(
      action=@ui_wire.CanvasA11yActionKind::Delete,
      item_id=3,
    ),
  }).to_array()
  let a11y_bad_act_ev = a11y_ev.copy()
  write_i32_le_arr(a11y_bad_act_ev, 28, 9)
  assert_true(
    expect_decode_event_err(Bytes::from_array(a11y_bad_act_ev))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let a11y_bad_item = a11y_ev.copy()
  write_i32_le_arr(a11y_bad_item, 32, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(a11y_bad_item))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let a11y_ev_res = a11y_ev.copy()
  write_i32_le_arr(a11y_ev_res, 36, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(a11y_ev_res))
    is Some(@ui_wire.WireError::NonZeroReserved(36)),
  )

  let lost_ev = @ui_wire.encode_event({
    host_gen: 1,
    event_seq: 3,
    view_id: 12,
    kind: @ui_wire.UplinkKind::CanvasBackingLost,
  }).to_array()
  let lost_bad_aux = lost_ev.copy()
  write_i32_le_arr(lost_bad_aux, 28, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(lost_bad_aux))
    is Some(@ui_wire.WireError::NonZeroReserved(28)),
  )
  let lost_bad_vid = lost_ev.copy()
  write_i32_le_arr(lost_bad_vid, 20, 0)
  assert_true(
    expect_decode_event_err(Bytes::from_array(lost_bad_vid))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
}

///|
test "SetBoxStyle pointer_events flag bit 0 roundtrip, zero-compat default, and unknown bit rejection" {
  // Default pointer_events=false encodes 0 at record offset +52 (frame offset 32+52=84).
  let default_style = @ui_wire.WireBoxStyle::new(a11y_label="Plain")
  assert_false(default_style.pointer_events())
  let default_bytes = single_op_bytes(
    @ui_wire.DownlinkOp::SetBoxStyle(view_id=4, style=default_style),
  )
  assert_eq(default_bytes[84], b'\x00')
  assert_eq(default_bytes[85], b'\x00')
  assert_eq(default_bytes[86], b'\x00')
  assert_eq(default_bytes[87], b'\x00')
  let dec_default = @ui_wire.decode_frame(Bytes::from_array(default_bytes))
  assert_eq(dec_default.ops.length(), 1)
  match dec_default.ops[0] {
    SetBoxStyle(view_id=4, style~) => assert_false(style.pointer_events())
    _ => fail("expected SetBoxStyle")
  }

  // pointer_events=true encodes BOX_STYLE_FLAG_POINTER_EVENTS (1) at offset +52 with identical record length.
  let ptr_style = @ui_wire.WireBoxStyle::try_new(
    bg_rgba=0x112233ffU,
    a11y_role=@ui_wire.A11yRole::Group,
    a11y_label="Plain",
    pointer_events=true,
  ).unwrap()
  assert_true(ptr_style.pointer_events())
  let ptr_bytes = single_op_bytes(
    @ui_wire.DownlinkOp::SetBoxStyle(view_id=4, style=ptr_style),
  )
  assert_eq(ptr_bytes.length(), default_bytes.length())
  assert_eq(ptr_bytes[84], b'\x01')
  assert_eq(ptr_bytes[85], b'\x00')
  assert_eq(ptr_bytes[86], b'\x00')
  assert_eq(ptr_bytes[87], b'\x00')
  let dec_ptr = @ui_wire.decode_frame(Bytes::from_array(ptr_bytes))
  assert_eq(dec_ptr.ops.length(), 1)
  match dec_ptr.ops[0] {
    SetBoxStyle(view_id=4, style~) => {
      assert_true(style.pointer_events())
      assert_eq(style, ptr_style)
    }
    _ => fail("expected SetBoxStyle")
  }

  // Any unknown flag bit outside BOX_STYLE_FLAGS_VALID_MASK (63) MUST be rejected.
  for bad_flags in [64, 127, 128, -1, 0x40000000] {
    let mutated = ptr_bytes.copy()
    write_i32_le_arr(mutated, 84, bad_flags)
    assert_true(
      expect_decode_frame_err(Bytes::from_array(mutated))
      is Some(@ui_wire.WireError::NonZeroReserved(84)),
    )
  }
}

///|
test "SetBoxStyle 6-bit flags & HAS_EXT optional extension roundtrip and negative validation" {
  // 1. ViewKind::Pressable wire code = 15 roundtrips cleanly.
  let create_pressable = single_op_bytes(
    @ui_wire.DownlinkOp::CreateView(
      view_id=9,
      kind=@ui_wire.ViewKind::Pressable,
    ),
  )
  let dec_create = @ui_wire.decode_frame(Bytes::from_array(create_pressable))
  assert_eq(dec_create.ops.length(), 1)
  match dec_create.ops[0] {
    CreateView(view_id=9, kind=@ui_wire.ViewKind::Pressable) => ()
    _ => fail("expected CreateView(Pressable)")
  }

  // 2. Non-ext flags (blocks_pointer_events, disabled, hidden) keep exact base record length (HAS_EXT=0).
  let base_style = @ui_wire.WireBoxStyle::try_new(
    a11y_role=@ui_wire.A11yRole::Button,
    a11y_label="Action",
    blocks_pointer_events=true,
    disabled=true,
    hidden=true,
  ).unwrap()
  assert_false(base_style.has_ext())
  let base_bytes = single_op_bytes(
    @ui_wire.DownlinkOp::SetBoxStyle(view_id=10, style=base_style),
  )
  // Header 32 + base 56 + "Action" (6 units = 12B -> aligned 16B) = 104B
  assert_eq(base_bytes.length(), 104)
  assert_eq(
    base_bytes[84],
    (@ui_wire.BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS |
    @ui_wire.BOX_STYLE_FLAG_DISABLED |
    @ui_wire.BOX_STYLE_FLAG_HIDDEN).to_byte(),
  )
  let dec_base = @ui_wire.decode_frame(Bytes::from_array(base_bytes))
  match dec_base.ops[0] {
    SetBoxStyle(view_id=10, style~) => {
      assert_eq(style, base_style)
      assert_false(style.pointer_events())
      assert_true(style.blocks_pointer_events())
      assert_true(style.disabled())
      assert_true(style.hidden())
      assert_eq(style.hit_slop_top(), 0.0)
      assert_eq(style.pressed_opacity(), 1.0)
      assert_eq(style.test_id(), "")
    }
    _ => fail("expected SetBoxStyle")
  }

  // 3. HAS_EXT=1 with hit_slop, pressed_opacity, and non-ASCII/surrogate test_id roundtrips cleanly.
  let ext_style = @ui_wire.WireBoxStyle::try_new(
    bg_rgba=0x112233ffU,
    border_rgba=0x445566ffU,
    border_width=1.5,
    corner_radius=12.0,
    opacity=0.95,
    a11y_role=@ui_wire.A11yRole::Button,
    a11y_label="Tap Me",
    pointer_events=true,
    clips_to_bounds=true,
    blocks_pointer_events=true,
    disabled=false,
    hidden=false,
    hit_slop_top=8.0,
    hit_slop_left=10.5,
    hit_slop_bottom=12.0,
    hit_slop_right=14.25,
    pressed_opacity=0.65,
    test_id="btn.pay.🚀",
  ).unwrap()
  assert_true(ext_style.has_ext())
  let ext_bytes = single_op_bytes(
    @ui_wire.DownlinkOp::SetBoxStyle(view_id=11, style=ext_style),
  )
  // Header 32 + base 56 + label "Tap Me" (6 units=12B -> 16B) + ext 48 + test_id (10 units=20B -> 24B) = 176B
  assert_eq(ext_bytes.length(), 176)
  let dec_ext = @ui_wire.decode_frame(Bytes::from_array(ext_bytes))
  match dec_ext.ops[0] {
    SetBoxStyle(view_id=11, style~) => {
      assert_eq(style, ext_style)
      assert_eq(style.a11y_label(), "Tap Me")
      assert_eq(style.test_id(), "btn.pay.🚀")
      assert_eq(style.hit_slop_top(), 8.0)
      assert_eq(style.hit_slop_left(), 10.5)
      assert_eq(style.hit_slop_bottom(), 12.0)
      assert_eq(style.hit_slop_right(), 14.25)
      assert_eq(style.pressed_opacity(), 0.65)
    }
    _ => fail("expected SetBoxStyle")
  }

  // 4. Negative checks on try_new
  assert_true(@ui_wire.WireBoxStyle::try_new(hit_slop_top=-1.0) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(hit_slop_left=0.0 / 0.0) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(hit_slop_bottom=-0.5) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(hit_slop_right=1.0 / 0.0) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(pressed_opacity=-0.01) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(pressed_opacity=1.01) is None)
  assert_true(@ui_wire.WireBoxStyle::try_new(pressed_opacity=0.0 / 0.0) is None)

  // 5. Negative checks on wire decode (ext_start = 32 + 56 + 16 = 104)
  // 5a. ext_reserved != 0 (offset 104 + 44 = 148)
  let bad_res = ext_bytes.copy()
  write_i32_le_arr(bad_res, 148, 1)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_res))
    is Some(@ui_wire.WireError::NonZeroReserved(148)),
  )

  // 5b. negative hit_slop_top & NaN hit_slop_right & out-of-range pressed_opacity
  fn write_f64_le_arr(arr : Array[Byte], offset : Int32, v : Double) -> Unit {
    let bits = v.reinterpret_as_uint64()
    write_i32_le_arr(arr, offset, (bits & 0xffffffffUL).to_uint().reinterpret_as_int())
    write_i32_le_arr(arr, offset + 4, ((bits >> 32) & 0xffffffffUL).to_uint().reinterpret_as_int())
  }
  let bad_hs_neg = ext_bytes.copy()
  write_f64_le_arr(bad_hs_neg, 104, -2.0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_hs_neg))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let bad_hs_nan = ext_bytes.copy()
  write_f64_le_arr(bad_hs_nan, 128, 0.0 / 0.0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_hs_nan))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let bad_po_hi = ext_bytes.copy()
  write_f64_le_arr(bad_po_hi, 136, 1.5)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_po_hi))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let bad_po_nan = ext_bytes.copy()
  write_f64_le_arr(bad_po_nan, 136, 0.0 / 0.0)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_po_nan))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  // 5c. Truncated extension segment (HAS_EXT set on base-only 104B packet)
  let trunc_ext = base_bytes.copy()
  write_i32_le_arr(trunc_ext, 84, @ui_wire.BOX_STYLE_FLAG_HAS_EXT)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(trunc_ext))
    is Some(@ui_wire.WireError::RecordTruncated(104)),
  )

  // 5d. Non-zero tail padding in test_id (offset 175)
  let bad_pad = ext_bytes.copy()
  bad_pad[175] = b'\x01'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )

  // 5e. Lone UTF-16 surrogate in test_id (offset 152 = ext_start + 48)
  let bad_utf16 = ext_bytes.copy()
  bad_utf16[152] = b'\x00'
  bad_utf16[153] = b'\xd8' // lone high surrogate followed by ASCII 't'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_utf16))
    is Some(@ui_wire.WireError::InvalidUtf16(_)),
  )

  // 5f. HAS_EXT=1 with odd-unit a11y_label ("A" = 2B + 6B zero pad) and empty test_id ("")
  let empty_tid_style = @ui_wire.WireBoxStyle::try_new(
    a11y_label="A",
    pressed_opacity=0.5,
  ).unwrap()
  assert_true(empty_tid_style.has_ext())
  let empty_tid_bytes = single_op_bytes(
    @ui_wire.DownlinkOp::SetBoxStyle(view_id=12, style=empty_tid_style),
  )
  // Header 32 + base 56 + "A"(2B -> 8B) + ext 48 + ""(0B) = 144B
  assert_eq(empty_tid_bytes.length(), 144)
  let dec_empty_tid = @ui_wire.decode_frame(Bytes::from_array(empty_tid_bytes))
  match dec_empty_tid.ops[0] {
    SetBoxStyle(view_id=12, style~) => assert_eq(style, empty_tid_style)
    _ => fail("expected SetBoxStyle")
  }
  // Non-zero pad byte between a11y_label and ext_start (offset 32+56+2..95) MUST be rejected.
  let bad_mid_pad = empty_tid_bytes.copy()
  bad_mid_pad[95] = b'\x01'
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_mid_pad))
    is Some(@ui_wire.WireError::NonZeroReserved(95)),
  )
}

///|
fn wrap_locus_wire_ops(ops_bytes : Array[Byte], cmd_count : Int32) -> Bytes {
  let buf : Array[Byte] = []
  fn push_i32(v : Int32) -> Unit {
    buf.push((v & 0xff).to_byte())
    buf.push(((v >> 8) & 0xff).to_byte())
    buf.push(((v >> 16) & 0xff).to_byte())
    buf.push(((v >> 24) & 0xff).to_byte())
  }
  fn push_u32(v : UInt32) -> Unit {
    push_i32(v.reinterpret_as_int())
  }
  fn push_f64(v : Double) -> Unit {
    let bits = v.reinterpret_as_uint64()
    push_u32((bits & 0xffffffffUL).to_uint())
    push_u32(((bits >> 32) & 0xffffffffUL).to_uint())
  }
  let total_len = 24 + 32 + ops_bytes.length()
  push_u32(@ui_wire.LOCUS_WIRE_MAGIC)
  push_i32(@ui_wire.LOCUS_WIRE_VERSION)
  push_i32(1)
  push_i32(cmd_count)
  push_i32(total_len)
  push_i32(1)
  // 1 valid damage rect
  push_f64(0.0)
  push_f64(0.0)
  push_f64(100.0)
  push_f64(100.0)
  for b in ops_bytes {
    buf.push(b)
  }
  Bytes::from_array(buf)
}

///|
fn validate_locus_via_canvas_frame(
  locus_wire : Bytes,
  active_text_ids~ : Array[Int32] = [],
) -> Bool {
  let cf = match
    @ui_wire.WireCanvasFrame::try_new(
      full_redraw=true,
      logical_width=100.0,
      logical_height=100.0,
      scale=1.0,
      active_text_ids~,
      wire_bytes=locus_wire,
    ) {
    Some(f) => f
    None => return false
  }
  let frame : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: @ui_wire.FLAG_FULL_SYNC,
    ops: [@ui_wire.DownlinkOp::SetCanvasFrame(view_id=1, frame=cf)],
  }
  let encoded = @ui_wire.encode_frame(frame) catch { _ => return false }
  try {
    ignore(@ui_wire.decode_frame(encoded))
    true
  } catch {
    _ => false
  }
}

///|
test "M-03 R-11: validate_locus_wire_v1 strict opcodes 4, 5, 9..17 parity with C11" {
  fn p_i32(a : Array[Byte], v : Int32) -> Unit {
    a.push((v & 0xff).to_byte())
    a.push(((v >> 8) & 0xff).to_byte())
    a.push(((v >> 16) & 0xff).to_byte())
    a.push(((v >> 24) & 0xff).to_byte())
  }
  fn p_f64(a : Array[Byte], v : Double) -> Unit {
    let bits = v.reinterpret_as_uint64()
    p_i32(a, (bits & 0xffffffffUL).to_uint().reinterpret_as_int())
    p_i32(a, ((bits >> 32) & 0xffffffffUL).to_uint().reinterpret_as_int())
  }
  fn p_rect(
    a : Array[Byte],
    x : Double,
    y : Double,
    w : Double,
    h : Double,
  ) -> Unit {
    p_f64(a, x)
    p_f64(a, y)
    p_f64(a, w)
    p_f64(a, h)
  }
  fn p_radii(a : Array[Byte], rx : Double, ry : Double) -> Unit {
    for _i = 0; _i < 4; _i = _i + 1 {
      p_f64(a, rx)
      p_f64(a, ry)
    }
  }
  fn p_color(
    a : Array[Byte],
    r : Double,
    g : Double,
    b : Double,
    al : Double,
  ) -> Unit {
    p_f64(a, r)
    p_f64(a, g)
    p_f64(a, b)
    p_f64(a, al)
  }
  fn p_solid_paint(
    a : Array[Byte],
    r : Double,
    g : Double,
    b : Double,
    al : Double,
  ) -> Unit {
    p_i32(a, 1)
    p_i32(a, 0)
    p_color(a, r, g, b, al)
  }
  fn p_stroke_solid(
    a : Array[Byte],
    w : Double,
    miter : Double,
    cap : Int32,
    join : Int32,
    align : Int32,
    pad : Int32,
  ) -> Unit {
    p_f64(a, w)
    p_f64(a, miter)
    p_i32(a, cap)
    p_i32(a, join)
    p_i32(a, align)
    p_i32(a, pad)
    p_solid_paint(a, 0.2, 0.4, 0.6, 1.0)
  }
  fn p_simple_path(
    a : Array[Byte],
    fill_rule : Int32,
    tag : Int32,
    pad : Int32,
  ) -> Unit {
    p_i32(a, fill_rule)
    p_i32(a, 1)
    p_i32(a, tag)
    p_i32(a, pad)
    if tag == 0 || tag == 1 {
      p_f64(a, 10.0)
      p_f64(a, 20.0)
    } else if tag == 2 {
      p_f64(a, 10.0)
      p_f64(a, 20.0)
      p_f64(a, 30.0)
      p_f64(a, 40.0)
    } else if tag == 3 {
      p_f64(a, 10.0)
      p_f64(a, 20.0)
      p_f64(a, 30.0)
      p_f64(a, 40.0)
      p_f64(a, 50.0)
      p_f64(a, 60.0)
    }
  }

  // Positive: valid composite wire covering opcodes 4, 5, 6, 9, 10, 11, 12, 13, 14, 15, 16, 17
  let pos : Array[Byte] = []
  // Op 4: PushClipRoundedRect (104B)
  p_i32(pos, 4)
  p_i32(pos, 104)
  p_rect(pos, 0.0, 0.0, 50.0, 50.0)
  p_radii(pos, 4.0, 4.0)
  // Op 5: PushClipPath (8 + 8 + 8 + 16 = 40B)
  p_i32(pos, 5)
  p_i32(pos, 40)
  p_simple_path(pos, 0, 0, 0)
  // Op 9: DrawRectFill with LinearGradient (8 + 32 + 8 + 32 + 40 = 120B)
  p_i32(pos, 9)
  p_i32(pos, 120)
  p_rect(pos, 1.0, 2.0, 20.0, 10.0)
  p_i32(pos, 2) // LinearGradient
  p_i32(pos, 1) // 1 stop
  p_f64(pos, 0.0)
  p_f64(pos, 0.0)
  p_f64(pos, 20.0)
  p_f64(pos, 10.0)
  p_f64(pos, 0.5)
  p_color(pos, 1.0, 0.0, 0.0, 1.0)
  // Op 10: DrawRectStroke (8 + 32 + 32 + 40 = 112B)
  p_i32(pos, 10)
  p_i32(pos, 112)
  p_rect(pos, 1.0, 2.0, 20.0, 10.0)
  p_stroke_solid(pos, 2.0, 4.0, 1, 1, 0, 0)
  // Op 11: DrawRoundedRectFill with RadialGradient (8 + 96 + 8 + 24 + 40 = 176B)
  p_i32(pos, 11)
  p_i32(pos, 176)
  p_rect(pos, 0.0, 0.0, 30.0, 30.0)
  p_radii(pos, 3.0, 3.0)
  p_i32(pos, 3) // RadialGradient
  p_i32(pos, 1) // 1 stop
  p_f64(pos, 15.0)
  p_f64(pos, 15.0)
  p_f64(pos, 12.0)
  p_f64(pos, 1.0)
  p_color(pos, 0.0, 1.0, 0.0, 0.8)
  // Op 12: DrawRoundedRectStroke (8 + 96 + 32 + 40 = 176B)
  p_i32(pos, 12)
  p_i32(pos, 176)
  p_rect(pos, 0.0, 0.0, 30.0, 30.0)
  p_radii(pos, 0.0, 0.0)
  p_stroke_solid(pos, 1.5, 4.0, 0, 2, 2, 0)
  // Op 13: DrawBoxShadow (176B)
  p_i32(pos, 13)
  p_i32(pos, 176)
  p_rect(pos, 4.0, 4.0, 20.0, 20.0)
  p_radii(pos, 2.0, 2.0)
  p_f64(pos, 1.0)
  p_f64(pos, 2.0)
  p_f64(pos, 4.0)
  p_f64(pos, 0.0)
  p_color(pos, 0.0, 0.0, 0.0, 0.25)
  p_i32(pos, 0)
  p_i32(pos, 0)
  // Op 14: DrawPathFill (8 + 32 + 40 = 80B)
  p_i32(pos, 14)
  p_i32(pos, 80)
  p_simple_path(pos, 1, 1, 0)
  p_solid_paint(pos, 0.5, 0.5, 0.5, 1.0)
  // Op 15: DrawPathStroke (8 + 16 + 32 + 8 = 64B, Paint::None)
  p_i32(pos, 15)
  p_i32(pos, 64)
  p_simple_path(pos, 0, 4, 0) // Close (16B)
  p_f64(pos, 1.0)
  p_f64(pos, 2.0)
  p_i32(pos, 0)
  p_i32(pos, 0)
  p_i32(pos, 0)
  p_i32(pos, 0)
  p_i32(pos, 0) // Paint::None
  p_i32(pos, 0)
  // Op 16: DrawTextRun (136B)
  p_i32(pos, 16)
  p_i32(pos, 136)
  p_i32(pos, 7)
  p_i32(pos, 1)
  p_f64(pos, 10.0)
  p_rect(pos, 2.0, 2.0, 40.0, 14.0)
  p_color(pos, 0.1, 0.2, 0.3, 1.0)
  p_i32(pos, 1)
  p_i32(pos, 1)
  p_color(pos, 0.9, 0.1, 0.1, 1.0)
  p_f64(pos, 1.5)
  // Op 17: DrawImage (152B)
  p_i32(pos, 17)
  p_i32(pos, 152)
  p_i32(pos, 3)
  p_i32(pos, 2)
  p_i32(pos, 1)
  p_i32(pos, 0)
  p_rect(pos, 0.0, 0.0, 40.0, 40.0)
  p_rect(pos, 0.0, 0.0, 40.0, 40.0)
  p_radii(pos, 4.0, 4.0)
  // PopClip x2
  p_i32(pos, 6)
  p_i32(pos, 8)
  p_i32(pos, 6)
  p_i32(pos, 8)
  assert_true(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(pos, 13), active_text_ids=[
      7,
    ]),
  )

  // Negative 1: Op 4 mismatched corner radius pair (rx=4.0, ry=0.0) MUST reject
  let bad_op4 : Array[Byte] = []
  p_i32(bad_op4, 4)
  p_i32(bad_op4, 104)
  p_rect(bad_op4, 0.0, 0.0, 20.0, 20.0)
  p_f64(bad_op4, 4.0)
  p_f64(bad_op4, 0.0)
  p_f64(bad_op4, 0.0)
  p_f64(bad_op4, 0.0)
  p_f64(bad_op4, 0.0)
  p_f64(bad_op4, 0.0)
  p_f64(bad_op4, 0.0)
  p_f64(bad_op4, 0.0)
  p_i32(bad_op4, 6)
  p_i32(bad_op4, 8)
  assert_false(validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op4, 2)))

  // Negative 2: Op 5 trailing redundant 8 bytes in PushClipPath MUST reject
  let bad_op5_trail : Array[Byte] = []
  p_i32(bad_op5_trail, 5)
  p_i32(bad_op5_trail, 48) // actual path is 32B -> payload should be 32B (rec 40B), 8 trailing bytes!
  p_simple_path(bad_op5_trail, 0, 0, 0)
  p_i32(bad_op5_trail, 0)
  p_i32(bad_op5_trail, 0)
  p_i32(bad_op5_trail, 6)
  p_i32(bad_op5_trail, 8)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op5_trail, 2)),
  )

  // Negative 3: Op 9 DrawRectFill out-of-range color (> 1.0) MUST reject
  let bad_op9_col : Array[Byte] = []
  p_i32(bad_op9_col, 9)
  p_i32(bad_op9_col, 80)
  p_rect(bad_op9_col, 0.0, 0.0, 10.0, 10.0)
  p_solid_paint(bad_op9_col, 1.5, 0.0, 0.0, 1.0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op9_col, 1)),
  )

  // Negative 4: Op 9 DrawRectFill trailing 8 bytes MUST reject
  let bad_op9_trail : Array[Byte] = []
  p_i32(bad_op9_trail, 9)
  p_i32(bad_op9_trail, 88)
  p_rect(bad_op9_trail, 0.0, 0.0, 10.0, 10.0)
  p_solid_paint(bad_op9_trail, 0.5, 0.5, 0.5, 1.0)
  p_i32(bad_op9_trail, 0)
  p_i32(bad_op9_trail, 0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op9_trail, 1)),
  )

  // Negative 5: Op 10 DrawRectStroke invalid cap=3 & nonzero pad MUST reject
  let bad_op10 : Array[Byte] = []
  p_i32(bad_op10, 10)
  p_i32(bad_op10, 112)
  p_rect(bad_op10, 0.0, 0.0, 10.0, 10.0)
  p_stroke_solid(bad_op10, 2.0, 4.0, 3, 0, 0, 0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op10, 1)),
  )

  // Negative 6: Op 11 DrawRoundedRectFill negative radial radius MUST reject
  let bad_op11 : Array[Byte] = []
  p_i32(bad_op11, 11)
  p_i32(bad_op11, 136)
  p_rect(bad_op11, 0.0, 0.0, 20.0, 20.0)
  p_radii(bad_op11, 2.0, 2.0)
  p_i32(bad_op11, 3)
  p_i32(bad_op11, 0)
  p_f64(bad_op11, 5.0)
  p_f64(bad_op11, 5.0)
  p_f64(bad_op11, -1.0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op11, 1)),
  )

  // Negative 7: Op 12 DrawRoundedRectStroke negative width MUST reject
  let bad_op12 : Array[Byte] = []
  p_i32(bad_op12, 12)
  p_i32(bad_op12, 176)
  p_rect(bad_op12, 0.0, 0.0, 20.0, 20.0)
  p_radii(bad_op12, 2.0, 2.0)
  p_stroke_solid(bad_op12, -1.0, 4.0, 0, 0, 0, 0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op12, 1)),
  )

  // Negative 8: Op 13 DrawBoxShadow negative blur & invalid inset=2 MUST reject
  let bad_op13 : Array[Byte] = []
  p_i32(bad_op13, 13)
  p_i32(bad_op13, 176)
  p_rect(bad_op13, 0.0, 0.0, 20.0, 20.0)
  p_radii(bad_op13, 2.0, 2.0)
  p_f64(bad_op13, 0.0)
  p_f64(bad_op13, 0.0)
  p_f64(bad_op13, -2.0)
  p_f64(bad_op13, 0.0)
  p_color(bad_op13, 0.0, 0.0, 0.0, 0.5)
  p_i32(bad_op13, 0)
  p_i32(bad_op13, 0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op13, 1)),
  )

  // Negative 9: Op 14 DrawPathFill unknown verb tag=5 MUST reject
  let bad_op14 : Array[Byte] = []
  p_i32(bad_op14, 14)
  p_i32(bad_op14, 64)
  p_simple_path(bad_op14, 0, 5, 0)
  p_solid_paint(bad_op14, 0.0, 0.0, 0.0, 1.0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op14, 1)),
  )

  // Negative 10: Op 15 DrawPathStroke invalid fill_rule=2 MUST reject
  let bad_op15 : Array[Byte] = []
  p_i32(bad_op15, 15)
  p_i32(bad_op15, 64)
  p_simple_path(bad_op15, 2, 4, 0)
  p_f64(bad_op15, 1.0)
  p_f64(bad_op15, 2.0)
  p_i32(bad_op15, 0)
  p_i32(bad_op15, 0)
  p_i32(bad_op15, 0)
  p_i32(bad_op15, 0)
  p_i32(bad_op15, 0)
  p_i32(bad_op15, 0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op15, 1)),
  )

  // Negative 11: Op 16 DrawTextRun bad color / deco=4 / negative thickness MUST reject
  let bad_op16 : Array[Byte] = []
  p_i32(bad_op16, 16)
  p_i32(bad_op16, 136)
  p_i32(bad_op16, 0)
  p_i32(bad_op16, 0)
  p_f64(bad_op16, 0.0)
  p_rect(bad_op16, 0.0, 0.0, 20.0, 10.0)
  p_color(bad_op16, 0.0, 0.0, 0.0, 1.0)
  p_i32(bad_op16, 4) // invalid deco
  p_i32(bad_op16, 0)
  p_color(bad_op16, 0.0, 0.0, 0.0, 0.0)
  p_f64(bad_op16, 1.0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op16, 1)),
  )

  // Negative 12: Op 17 DrawImage invalid fit=5 & nonzero pad MUST reject
  let bad_op17 : Array[Byte] = []
  p_i32(bad_op17, 17)
  p_i32(bad_op17, 152)
  p_i32(bad_op17, 1)
  p_i32(bad_op17, 5) // invalid fit
  p_i32(bad_op17, 0)
  p_i32(bad_op17, 0)
  p_rect(bad_op17, 0.0, 0.0, 20.0, 20.0)
  p_rect(bad_op17, 0.0, 0.0, 20.0, 20.0)
  p_radii(bad_op17, 0.0, 0.0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_op17, 1)),
  )

  // Negative 13: Rect x + w overflow to +Inf MUST reject (matching C11 parse_rect)
  let bad_rect_sum : Array[Byte] = []
  p_i32(bad_rect_sum, 9)
  p_i32(bad_rect_sum, 80)
  p_rect(bad_rect_sum, 1.0e308, 0.0, 1.0e308, 10.0)
  p_solid_paint(bad_rect_sum, 0.0, 0.0, 0.0, 1.0)
  assert_false(
    validate_locus_via_canvas_frame(wrap_locus_wire_ops(bad_rect_sum, 1)),
  )
}

///|
test "M-01 wire extensions: RegisterImage/UnregisterImage, clips_to_bounds, form props, TextInputSubmit, text meta" {
  // 1. Text layout meta encode/decode (default untouched, custom family preserved, idempotent)
  assert_eq(@ui_wire.encode_text_layout_meta("", 0, false), "")
  assert_eq(@ui_wire.encode_text_layout_meta("Inter", 0, false), "Inter")
  let enc_center = @ui_wire.encode_text_layout_meta("Inter", 1, true)
  assert_eq(@ui_wire.decode_text_layout_meta(enc_center), ("Inter", 1, true))
  // Re-encoding already encoded string is idempotent (no double prefix)
  assert_eq(
    @ui_wire.encode_text_layout_meta(enc_center, 2, false),
    @ui_wire.encode_text_layout_meta("Inter", 2, false),
  )
  assert_eq(
    @ui_wire.decode_text_layout_meta("PlainFont"),
    ("PlainFont", 0, false),
  )

  // 2. RegisterImage (RGBA8 & PNG, Phase 1) + SetBoxStyle(clips_to_bounds) + SetTextInputProps(all new fields) + UnregisterImage (Phase 3)
  let rgba_pixels = Bytes::from_array([
    b'\xff', b'\x00', b'\x00', b'\xff', b'\x00', b'\xff', b'\x00', b'\xff', b'\x00',
    b'\x00', b'\xff', b'\xff', b'\xff', b'\xff', b'\x00', b'\xff',
  ])
  let png_stub = Bytes::from_array([
    b'\x89', b'\x50', b'\x4e', b'\x47', b'\x0d', b'\x0a', b'\x1a', b'\x0a', b'\x00',
    b'\x01', b'\x02',
  ])
  let frame : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: @ui_wire.FLAG_FULL_SYNC,
    ops: [
      @ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Box),
      @ui_wire.DownlinkOp::CreateView(
        view_id=2,
        kind=@ui_wire.ViewKind::TextField,
      ),
      @ui_wire.DownlinkOp::RegisterImage(
        image_id=1,
        format=@ui_wire.WireImageFormat::Rgba8,
        width=2,
        height=2,
        payload=rgba_pixels,
      ),
      @ui_wire.DownlinkOp::RegisterImage(
        image_id=2,
        format=@ui_wire.WireImageFormat::Png,
        width=0,
        height=0,
        payload=png_stub,
      ),
      @ui_wire.DownlinkOp::SetBoxStyle(
        view_id=1,
        style=@ui_wire.WireBoxStyle::new(
          corner_radius=12.0,
          pointer_events=true,
          clips_to_bounds=true,
        ),
      ),
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=2,
        props=@ui_wire.WireTextInputProps::new(
          secure=true,
          autocorrect=true,
          autofill_kind=@ui_wire.AutofillKind::Password,
          keyboard_type=@ui_wire.KeyboardType::Email,
          return_key_type=@ui_wire.ReturnKeyType::Done,
          text="pw",
          placeholder="Password",
        ),
      ),
      @ui_wire.DownlinkOp::DestroyView(view_id=2),
      @ui_wire.DownlinkOp::UnregisterImage(image_id=1),
    ],
  }
  let encoded = @ui_wire.encode_frame(frame)
  assert_eq(encoded.length() % 8, 0)
  let decoded = @ui_wire.decode_frame(encoded)
  assert_eq(decoded, frame)

  // Negative: RegisterImage RGBA8 byte_len mismatch rejected
  let bad_rgba : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::RegisterImage(
        image_id=1,
        format=@ui_wire.WireImageFormat::Rgba8,
        width=2,
        height=2,
        payload=Bytes::make(12, b'\x00'),
      ),
    ],
  }
  let mut bad_rgba_failed = false
  ignore(@ui_wire.encode_frame(bad_rgba)) catch {
    @ui_wire.WireError::InvalidPayload(_) => bad_rgba_failed = true
    _ => ()
  }
  assert_true(bad_rgba_failed)

  // Negative: RegisterImage in Phase 2 (after SetBoxStyle) rejected as InvalidOpOrder
  let bad_order : @ui_wire.DownlinkFrame = {
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetBoxStyle(
        view_id=1,
        style=@ui_wire.WireBoxStyle::new(),
      ),
      @ui_wire.DownlinkOp::RegisterImage(
        image_id=1,
        format=@ui_wire.WireImageFormat::Rgba8,
        width=1,
        height=1,
        payload=Bytes::make(4, b'\xff'),
      ),
    ],
  }
  let mut bad_order_failed = false
  ignore(@ui_wire.encode_frame(bad_order)) catch {
    @ui_wire.WireError::InvalidOpOrder(_) => bad_order_failed = true
    _ => ()
  }
  assert_true(bad_order_failed)

  // Negative: SetTextInputProps bad keyboard_type (6) & bad return_key_type (6)
  let ti_ok = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::SetTextInputProps(
        view_id=2,
        props=@ui_wire.WireTextInputProps::new(text="a"),
      ),
    ],
  })
  let bad_kb = ti_ok.to_array()
  write_i32_le_arr(bad_kb, 76, 6)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_kb))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )
  let bad_rk = ti_ok.to_array()
  write_i32_le_arr(bad_rk, 76, 6 << 8)
  assert_true(
    expect_decode_frame_err(Bytes::from_array(bad_rk))
    is Some(@ui_wire.WireError::InvalidPayload(_)),
  )

  // 3. TextInputSubmit uplink roundtrip + negative checks
  let submit_ev : @ui_wire.UplinkEvent = {
    host_gen: 2,
    event_seq: 9,
    view_id: 7,
    kind: @ui_wire.UplinkKind::TextInputSubmit,
  }
  let submit_bytes = @ui_wire.encode_event(submit_ev)
  assert_eq(submit_bytes.length(), 32)
  assert_eq(@ui_wire.decode_event(submit_bytes), submit_ev)
  let bad_submit_aux = submit_bytes.to_array()
  write_i32_le_arr(bad_submit_aux, 28, 1)
  assert_true(
    expect_decode_event_err(Bytes::from_array(bad_submit_aux))
    is Some(@ui_wire.WireError::NonZeroReserved(_)),
  )
}
