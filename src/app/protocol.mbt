///|
/// Each host attachment gets a unique generation. All integer fields
/// are little-endian i32. Caption carries 1..64 UTF-16 code units.
pub(all) enum Event {
  Press
  Cancel
  Tint
  Caption(String)
  Rebind
  Hide
  Show
  Reorder
  RemoveButton
  Share
  RemoveLabel
}

///|
pub fn Event::encode(
  self : Event,
  generation : Int32,
  sequence : Int32,
  button_tag~ : Int32 = 3,
) -> Bytes {
  let (slot, kind, value) = match self {
    Press => (button_tag, 1, "")
    Cancel => (button_tag, 2, "")
    Tint => (2, 3, "")
    Caption(text) => (2, 4, text)
    Rebind => (1, 5, "")
    Hide => (1, 6, "")
    Show => (1, 7, "")
    Reorder => (1, 8, "")
    RemoveButton => (1, 9, "")
    Share => (1, 10, "")
    RemoveLabel => (1, 11, "")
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
    (tag, 1, 0) if tag > 0 && (tag & 3) == 3 => Some(Press)
    (tag, 2, 0) if tag > 0 && (tag & 3) == 3 => Some(Cancel)
    (2, 3, 0) => Some(Tint)
    (1, 5, 0) => Some(Rebind)
    (1, 6, 0) => Some(Hide)
    (1, 7, 0) => Some(Show)
    (1, 8, 0) => Some(Reorder)
    (1, 9, 0) => Some(RemoveButton)
    (1, 10, 0) => Some(Share)
    (1, 11, 0) => Some(RemoveLabel)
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
/// A changed structure comes first, with column slot 1, topology flags,
/// a reserved zero, then the previous and next button tags and zero padding.
/// On the initial frame the default order is label then button. Share
/// makes the button title a second user of the label’s adopted paragraph.
priv enum Command {
  View(Int32, Int32, @layout.Rect)
  Ink(Bool)
  Structure(Int32, Topology)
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
      Structure(previous, next) => {
        let _ = out
          ..write_int_le(3)
          ..write_int_le(1)
          ..write_int_le(next.flags())
          ..write_int_le(0)
          ..write_int_le(previous)
          ..write_int_le(next.tag)
          ..write_double_le(0)
          ..write_double_le(0)
          ..write_double_le(0)
        continue
      }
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
