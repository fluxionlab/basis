///|
/// One host slot, with a fresh generation on every mount. All integer fields
/// are little-endian i32. Caption carries 1..64 UTF-16 code units.
pub(all) enum Event {
  Press
  Cancel
  Tint
  Caption(String)
}

///|
pub fn Event::encode(
  self : Event,
  generation : Int32,
  sequence : Int32,
) -> Bytes {
  let (slot, kind, value) = match self {
    Press => (3, 1, "")
    Cancel => (3, 2, "")
    Tint => (2, 3, "")
    Caption(text) => (2, 4, text)
  }
  let out = @buffer.Buffer()
  let _ = out
    ..write_int_le(0x45534142)
    ..write_int_le(1)
    ..write_int_le(32 + value.length() * 2)
    ..write_int_le(generation)
    ..write_int_le(sequence)
    ..write_int_le(slot)
    ..write_int_le(kind)
    ..write_int_le(value.length())
    ..write_string_utf16le(value)
  out.to_bytes()
}

///|
fn decode_event(bytes : Bytes, generation : Int32, sequence : Int32) -> Event? {
  guard bytes.length() >= 32 &&
    bytes.length() <= 160 &&
    word(bytes, 0) == 0x45534142 &&
    word(bytes, 4) == 1 &&
    word(bytes, 8) == bytes.length() &&
    word(bytes, 12) == generation &&
    word(bytes, 16) == sequence else {
    return None
  }
  let units = word(bytes, 28)
  guard units >= 0 && units <= 64 && bytes.length() == 32 + 2 * units else {
    return None
  }
  match (word(bytes, 20), word(bytes, 24), units) {
    (3, 1, 0) => Some(Press)
    (3, 2, 0) => Some(Cancel)
    (2, 3, 0) => Some(Tint)
    (2, 4, 1..<=64) => {
      let text = @utf16.decode(bytes[32:], endianness=Little) catch {
        _ => return None
      }
      Some(Caption(text))
    }
    _ => None
  }
}

///|
fn word(bytes : Bytes, offset : Int32) -> Int32 {
  bytes[offset].to_int() |
  (bytes[offset + 1].to_int() << 8) |
  (bytes[offset + 2].to_int() << 16) |
  (bytes[offset + 3].to_int() << 24)
}

///|
/// 32-byte header, 48-byte records aligned to 8 bytes. A View carries a slot, adopted
/// paragraph and four binary64 coordinates. Ink touches only the label.
priv enum Command {
  View(Int32, Int32, @layout.Rect)
  Ink(Bool)
}

///|
fn frame_bytes(
  generation : Int32,
  base : Int32,
  commands : Array[Command],
) -> Bytes {
  let out = @buffer.Buffer()
  let _ = out
    ..write_int_le(0x46534142)
    ..write_int_le(1)
    ..write_int_le(32 + 48 * commands.length())
    ..write_int_le(generation)
    ..write_int_le(base + 1)
    ..write_int_le(base)
    ..write_int_le(commands.length())
    ..write_int_le(32)
  for command in commands {
    let (op, slot, arg, rect) = match command {
      View(slot, id, rect) => (1, slot, id, rect)
      Ink(value) => (2, 2, if value { 1 } else { 0 }, @layout.Rect::zero())
    }
    let _ = out
      ..write_int_le(op)
      ..write_int_le(slot)
      ..write_int_le(arg)
      ..write_int_le(0)
      ..write_double_le(rect.x())
      ..write_double_le(rect.y())
      ..write_double_le(rect.width())
      ..write_double_le(rect.height())
  }
  out.to_bytes()
}
