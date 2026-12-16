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
    { host_gen: 1, event_seq: 1, view_id: 6, kind: @ui_wire.UplinkKind::Press },
    {
      host_gen: 1,
      event_seq: 2,
      view_id: 6,
      kind: @ui_wire.UplinkKind::PointerDown(@ui_wire.WirePoint::new(12.5, 34.0)),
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
    ops: [@ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Box)],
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

