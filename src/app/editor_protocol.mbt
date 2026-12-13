///|
/// Editor roots use the same generation, sequence and confirmation headers as
/// buttons. Version 2 carries dynamic tags and UTF-16 snapshots. The small
/// fully mounted list supports up to 64 controls, each with 256 code units.
const MAX_ROWS : Int32 = 64

///|
const MAX_UNITS : Int32 = 256

///|
#derive(Eq)
pub(all) struct Editing {
  text : String
  version : Int32
  start : Int32
  end : Int32
  marked_start : Int32
  marked_end : Int32
  focused : Bool
}

///|
fn Editing::valid(self : Editing) -> Bool {
  let size = self.text.length()
  size <= MAX_UNITS &&
  self.version >= 0 &&
  self.start >= 0 &&
  self.start <= self.end &&
  self.end <= size &&
  (
    (self.marked_start == -1 && self.marked_end == -1) ||
    (
      self.marked_start >= 0 &&
      self.marked_start <= self.marked_end &&
      self.marked_end <= size
    )
  )
}

///|
pub(all) enum EditorEvent {
  Snapshot(Int32, Editing)
  Move(Int32, Int32)
  Scroll(Double)
  Down
  Cancel
  Release
  Background
  Foreground
  Accent
  Dark
  Light
  Activate
  FontScale(Int32)
  // Image requests belong to the illustration in article row 1. Request
  // numbers increase within one host. Decoded dimensions are pixel units
  // at 1:1 logical scale. A pair of zeroes reports decode failure.
  Request(Int32, Int32)
  Decoded(Int32, Int32, Int32, Int32)
  // Target incarnation and gesture transaction, both strictly positive.
  BackStart(Int32, Int32)
  BackProgress(Int32, Int32, Double)
  BackCancel(Int32, Int32)
  BackCommit(Int32, Int32)
  OpenDrawer(Int32)
}

///|
/// A tag identifies one row incarnation, even when its key is later reused.
pub fn EditorEvent::encode(
  self : EditorEvent,
  generation : Int32,
  sequence : Int32,
) -> Bytes {
  let out = @buffer.Buffer()
  let (op, tag, arg, length) = match self {
    Snapshot(tag, edit) =>
      (1, tag, edit.text.length(), 56 + 2 * edit.text.length())
    Move(tag, to) => (2, tag, to, 32)
    Scroll(_) => (3, 0, 0, 40)
    Down => (4, 0, 0, 32)
    Cancel => (5, 0, 0, 32)
    Release => (6, 0, 0, 32)
    Background => (7, 0, 0, 32)
    Foreground => (8, 0, 0, 32)
    Accent => (9, 0, 0, 32)
    Dark => (10, 0, 0, 32)
    Light => (11, 0, 0, 32)
    Activate => (12, 0, 0, 32)
    Request(tag, id) => (14, tag, id, 32)
    Decoded(tag, id, _, _) => (15, tag, id, 40)
    FontScale(permille) => (13, 0, permille, 32)
    BackStart(page, id) => (16, page, id, 32)
    BackProgress(page, id, _) => (17, page, id, 40)
    BackCancel(page, id) => (18, page, id, 32)
    BackCommit(page, id) => (19, page, id, 32)
    OpenDrawer(page) => (20, page, 0, 32)
  }
  let _ = out
    ..write_int_le(0x45534142)
    ..write_int_le(2)
    ..write_int_le(length)
    ..write_int_le(generation)
    ..write_int_le(sequence)
    ..write_int_le(tag)
    ..write_int_le(op)
    ..write_int_le(arg)
  if self is Snapshot(_, edit) {
    write_edit(out, edit)
  }
  if self is Decoded(_, _, width, height) {
    let _ = out..write_int_le(width)..write_int_le(height)
  }
  if self is BackProgress(_, _, value) {
    out.write_double_le(value)
  }
  if self is Scroll(offset) {
    out.write_double_le(offset)
  }
  out.to_bytes()
}

///|
fn write_edit(out : @buffer.Buffer, edit : Editing) -> Unit {
  let _ = out
    ..write_int_le(edit.version)
    ..write_int_le(edit.start)
    ..write_int_le(edit.end)
    ..write_int_le(edit.marked_start)
    ..write_int_le(edit.marked_end)
    ..write_int_le(if edit.focused { 1 } else { 0 })
    ..write_string_utf16le(edit.text)
}

///|
fn read_edit(bytes : Bytes, pos : Int32, units : Int32) -> Editing? {
  guard units >= 0 &&
    units <= MAX_UNITS &&
    bytes.length() - pos >= 24 + units * 2 &&
    (word(bytes, pos + 20) == 0 || word(bytes, pos + 20) == 1) else {
    return None
  }
  let text = @utf16.decode(
    bytes[pos + 24:pos + 24 + units * 2],
    endianness=Little,
  ) catch {
    _ => return None
  }
  let edit : Editing = {
    text,
    version: word(bytes, pos),
    start: word(bytes, pos + 4),
    end: word(bytes, pos + 8),
    marked_start: word(bytes, pos + 12),
    marked_end: word(bytes, pos + 16),
    focused: word(bytes, pos + 20) == 1,
  }
  if edit.valid() {
    Some(edit)
  } else {
    None
  }
}

///|
fn editor_event(
  bytes : Bytes,
  generation : Int32,
  sequence : Int32,
) -> EditorEvent? {
  guard bytes.length() >= 32 &&
    bytes.length() <= 56 + MAX_UNITS * 2 &&
    word(bytes, 0) == 0x45534142 &&
    word(bytes, 4) == 2 &&
    word(bytes, 8) == bytes.length() &&
    word(bytes, 12) == generation &&
    word(bytes, 16) == sequence else {
    return None
  }
  let tag = word(bytes, 20)
  let arg = word(bytes, 28)
  match word(bytes, 24) {
    1 if bytes.length() == 56 + arg * 2 &&
      read_edit(bytes, 32, arg) is Some(edit) &&
      edit.version > 0 => Some(Snapshot(tag, edit))
    2 if bytes.length() == 32 => Some(Move(tag, arg))
    3 if bytes.length() == 40 && tag == 0 && arg == 0 => {
      let offset = number(bytes, 32)
      guard offset >= 0 && offset.is_finite() else { return None }
      Some(Scroll(offset))
    }
    20 if bytes.length() == 32 && tag > 0 && arg == 0 => Some(OpenDrawer(tag))
    16 if bytes.length() == 32 && tag > 0 && arg > 0 =>
      Some(BackStart(tag, arg))
    17 if bytes.length() == 40 && tag > 0 && arg > 0 => {
      let value = number(bytes, 32)
      guard value >= 0 && value <= 1 else { return None }
      Some(BackProgress(tag, arg, value))
    }
    18 if bytes.length() == 32 && tag > 0 && arg > 0 =>
      Some(BackCancel(tag, arg))
    19 if bytes.length() == 32 && tag > 0 && arg > 0 =>
      Some(BackCommit(tag, arg))
    14 if bytes.length() == 32 && tag > 0 && arg > 0 => Some(Request(tag, arg))
    15 if bytes.length() == 40 && tag > 0 && arg > 0 => {
      let width = word(bytes, 32)
      let height = word(bytes, 36)
      guard (width == 0 && height == 0) ||
        (width > 0 && width <= 16384 && height > 0 && height <= 16384) else {
        return None
      }
      Some(Decoded(tag, arg, width, height))
    }
    13 if bytes.length() == 32 && tag == 0 && arg >= 500 && arg <= 4000 =>
      Some(FontScale(arg))
    op if bytes.length() == 32 && tag == 0 && arg == 0 =>
      match op {
        4 => Some(Down)
        5 => Some(Cancel)
        6 => Some(Release)
        7 => Some(Background)
        8 => Some(Foreground)
        9 => Some(Accent)
        10 => Some(Dark)
        11 => Some(Light)
        12 => Some(Activate)
        _ => None
      }
    _ => None
  }
}

///|
#derive(Eq)
priv struct EditorBox {
  rect : @layout.Rect
  content : @layout.Size
}

///|
priv enum EditorCommand {
  Order(Array[(Int32, Int32)])
  Box(Int32, EditorBox)
  Value(Int32, Editing)
  Window(Int32, Double)
  Toolbar(ToolbarFrame?)
  Illustration(PictureFrame?)
  Navigation(NavigationFrame, String?)
}

///|
/// Each command starts on an eight-byte boundary with opcode and byte length.
/// Order contains (key, tag) pairs. Tag 0 identifies the column's own box.
fn editor_frame(
  generation : Int32,
  base : Int32,
  commands : Array[EditorCommand],
) -> Bytes {
  let body = @buffer.Buffer()
  for command in commands {
    match command {
      Order(order) => {
        let _ = body..write_int_le(1)..write_int_le(8 + 8 * order.length())
        for pair in order {
          let _ = body..write_int_le(pair.0)..write_int_le(pair.1)
        }
      }
      Navigation(frame, text) => {
        let units = text.map(t => t.length()).unwrap_or(-1)
        let length = 32 + 2 * units.max(0)
        let padded = (length + 7) & -8
        let _ = body
          ..write_int_le(7)
          ..write_int_le(padded)
          ..write_int_le(frame.page)
          ..write_int_le(frame.transaction)
          ..write_double_le(frame.progress)
          ..write_int_le(units)
          ..write_int_le(frame.drawer)
        if text is Some(value) {
          body.write_string_utf16le(value)
        }
        for _ in length..<padded {
          body.write_byte(0)
        }
      }
      Illustration(frame) => {
        let _ = body..write_int_le(6)
        match frame {
          None => {
            let _ = body..write_int_le(16)..write_int_le(0)..write_int_le(0)
          }
          Some(p) => {
            let _ = body
              ..write_int_le(40)
              ..write_int_le(p.tag)
              ..write_int_le(p.token)
              ..write_double_le(p.y)
              ..write_double_le(p.width)
              ..write_double_le(p.height)
          }
        }
      }
      Toolbar(header) => {
        let _ = body..write_int_le(5)
        match header {
          None => {
            let _ = body..write_int_le(16)..write_int_le(0)..write_int_le(0)
          }
          Some(frame) => {
            let _ = body
              ..write_int_le(if frame.paragraph == 0 { 56 } else { 64 })
              ..write_int_le(frame.flags)
              ..write_int_le(0)
              ..write_double_le(frame.x)
              ..write_double_le(frame.y)
              ..write_double_le(frame.split)
              ..write_double_le(frame.right)
              ..write_double_le(frame.bottom)
            if frame.paragraph > 0 {
              let _ = body
                ..write_int_le(frame.paragraph)
                ..write_int_le(frame.permille)
            }
          }
        }
      }
      Box(tag, box) => {
        let _ = body
          ..write_int_le(2)
          ..write_int_le(64)
          ..write_int_le(tag)
          ..write_int_le(0)
          ..write_double_le(box.rect.x())
          ..write_double_le(box.rect.y())
          ..write_double_le(box.rect.width())
          ..write_double_le(box.rect.height())
          ..write_double_le(box.content.width())
          ..write_double_le(box.content.height())
      }
      // An explicit correction carries the last consumed event sequence.
      // Ordinary scrolling never writes an offset back into the host.
      Window(sequence, offset) => {
        let _ = body
          ..write_int_le(4)
          ..write_int_le(24)
          ..write_int_le(sequence)
          ..write_int_le(0)
          ..write_double_le(offset)
      }
      Value(tag, edit) => {
        let units = edit.text.length()
        let length = 40 + units * 2
        let padded = (length + 7) & -8
        let _ = body
          ..write_int_le(3)
          ..write_int_le(padded)
          ..write_int_le(tag)
          ..write_int_le(units)
        write_edit(body, edit)
        for _ in length..<padded {
          body.write_byte(0)
        }
      }
    }
  }
  let data = body.to_bytes()
  let out = @buffer.Buffer()
  let _ = out
    ..write_int_le(0x46534142)
    ..write_int_le(2)
    ..write_int_le(32 + data.length())
    ..write_int_le(generation)
    ..write_int_le(base + 1)
    ..write_int_le(base)
    ..write_int_le(commands.length())
    ..write_int_le(32)
    ..write_bytesview(data)
  out.to_bytes()
}
