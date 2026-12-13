///|
pub struct MemoryEditor {
  mut key : Int32
  mut tag : Int32
  mut edit : Editing
  priv mut box : EditorBox
}

///|
pub fn MemoryEditor::rect(self : MemoryEditor) -> @layout.Rect {
  self.box.rect
}

///|
pub fn Memory::editor_at(self : Memory, index : Int32) -> MemoryEditor? {
  if index < 0 || index >= self.order.length() {
    None
  } else {
    self.editors.get(self.order[index])
  }
}

///|
/// A native event reports a change the control has already applied.
pub fn Memory::edit(self : Memory, event : EditorEvent) -> Bool {
  guard !self.closed &&
    self.app.enqueue(event.encode(self.generation, self.app.sequence + 1)) else {
    return false
  }
  if event is Scroll(offset) {
    self.last_scroll = self.app.sequence
    self.offset = Some(offset)
  }
  if event is Snapshot(tag, value) &&
    self.editors.get(tag) is Some(view) &&
    value.version > view.edit.version {
    view.edit = value
  }
  true
}

///|
/// Decode and validate the entire candidate before touching any live control.
/// Confirmed tag/key associations are immutable for the lifetime of a row.
fn Memory::apply_editors(
  self : Memory,
  bytes : Bytes,
  accept : () -> Bool,
) -> Bool {
  let count = word(bytes, 24)
  let mut correction : Double? = None
  let mut navigation : (NavigationFrame, String?)? = None
  let mut picture = self.picture
  let mut picture_changed = false
  let mut toolbar = self.toolbar
  let mut candidate = 0
  guard count > 0 && count <= 2 * MAX_ROWS + 6 else { return false }
  let mut order = self.order
  let keys : Map[Int32, Int32] = Map([])
  let boxes : Map[Int32, EditorBox] = Map([])
  let values : Map[Int32, Editing] = Map([])
  let mut pos = 32
  for i in 0..<count {
    guard bytes.length() - pos >= 8 else { return false }
    let op = word(bytes, pos)
    let size = word(bytes, pos + 4)
    guard size >= 8 && (size & 7) == 0 && size <= bytes.length() - pos else {
      return false
    }
    if op == 1 {
      guard i == 0 && size <= 8 + MAX_ROWS * 8 else { return false }
      order = []
      for j in 1..<(size / 8) {
        let key = word(bytes, pos + 8 * j)
        let tag = word(bytes, pos + 8 * j + 4)
        guard tag > 0 &&
          key > 0 &&
          !keys.contains(tag) &&
          !keys.values().any(k => k == key) else {
          return false
        }
        if self.editors.get(tag) is Some(view) && view.key != key {
          return false
        }
        order.push(tag)
        keys[tag] = key
      }
    } else if op == 5 {
      guard i == (if word(bytes, 32) == 1 { 1 } else { 0 }) &&
        size >= 16 &&
        word(bytes, pos + 12) == 0 else {
        return false
      }
      let flags = word(bytes, pos + 8)
      if flags == 0 {
        guard size == 16 && toolbar is Some(_) else { return false }
        toolbar = None
      } else {
        guard (size == 56 || size == 64) &&
          (size == 64) == (self.app.component.rich is Some(_)) &&
          (flags & -15) == 1 &&
          (self.base == 0 || toolbar is Some(_)) else {
          return false
        }
        let paragraph = if size == 64 { word(bytes, pos + 56) } else { 0 }
        let permille = if size == 64 { word(bytes, pos + 60) } else { 1000 }
        if size == 64 {
          guard permille >= 500 &&
            permille <= 4000 &&
            paragraph > 0 &&
            self.pool.get(paragraph) is Some(resource) &&
            resource.tree &&
            resource.size == title_style(permille).font_size() else {
            return false
          }
        }
        let frame : ToolbarFrame = {
          paragraph,
          permille,
          flags,
          x: number(bytes, pos + 16),
          y: number(bytes, pos + 24),
          split: number(bytes, pos + 32),
          right: number(bytes, pos + 40),
          bottom: number(bytes, pos + 48),
        }
        guard frame.x >= 0 &&
          frame.y >= 0 &&
          frame.split > frame.x &&
          frame.right > frame.split &&
          frame.bottom > frame.y &&
          frame.right.is_finite() &&
          frame.bottom.is_finite() else {
          return false
        }
        candidate = paragraph
        toolbar = Some(frame)
      }
    } else if op == 6 {
      guard navigation is None &&
        !picture_changed &&
        boxes.is_empty() &&
        values.is_empty() &&
        size >= 16 else {
        return false
      }
      picture_changed = true
      let tag = word(bytes, pos + 8)
      let token = word(bytes, pos + 12)
      if size == 16 {
        guard tag == 0 && token == 0 && picture is Some(_) else { return false }
        picture = None
      } else {
        guard size == 40 &&
          tag >= 0 &&
          token >= 0 &&
          toolbar is Some(bar) &&
          bar.paragraph > 0 else {
          return false
        }
        let y = number(bytes, pos + 16)
        let width = number(bytes, pos + 24)
        let height = number(bytes, pos + 32)
        guard y >= 0 &&
          (y + height).is_finite() &&
          width > 0 &&
          width.is_finite() &&
          height > 0 else {
          return false
        }
        picture = Some({ tag, token, y, width, height, })
      }
    } else if op == 7 {
      guard navigation is None &&
        boxes.is_empty() &&
        values.is_empty() &&
        toolbar is Some(bar) &&
        bar.paragraph > 0 &&
        self.decode_navigation(bytes, pos, size) is Some(next) else {
        return false
      }
      navigation = Some(next)
    } else if op == 4 {
      guard size == 24 &&
        i == count - 1 &&
        (self.base == 0 || self.offset is Some(_)) &&
        word(bytes, pos + 8) == self.app.sequence &&
        word(bytes, pos + 12) == 0 else {
        return false
      }
      let offset = number(bytes, pos + 16)
      guard offset.is_finite() && offset >= 0 else { return false }
      correction = Some(offset)
    } else {
      guard size >= 16 else { return false }
      let tag = word(bytes, pos + 8)
      let arg = word(bytes, pos + 12)
      guard (tag == 0 && op == 2) || order.contains(tag) else { return false }
      match op {
        2 => {
          guard size == 64 &&
            arg == 0 &&
            !boxes.contains(tag) &&
            values.is_empty() else {
            return false
          }
          let x = number(bytes, pos + 16)
          let y = number(bytes, pos + 24)
          let w = number(bytes, pos + 32)
          let h = number(bytes, pos + 40)
          guard w > 0 &&
            h > 0 &&
            (x + w).is_finite() &&
            (y + h).is_finite() &&
            @layout.Rect::try_new(x, y, w, h) is Some(rect) &&
            @layout.Size::try_new(
              number(bytes, pos + 48),
              number(bytes, pos + 56),
            )
            is Some(content) else {
            return false
          }
          boxes[tag] = { rect, content, }
        }
        3 => {
          guard !values.contains(tag) &&
            size == ((47 + arg * 2) & -8) &&
            read_edit(bytes, pos + 16, arg) is Some(edit) else {
            return false
          }
          for j in (pos + 40 + arg * 2)..<(pos + size) {
            guard bytes[j] == 0 else { return false }
          }
          values[tag] = edit
        }
        _ => return false
      }
    }
    pos += size
  }
  guard pos == bytes.length() &&
    (self.base != 0 || (boxes.contains(0) && word(bytes, 32) == 1)) else {
    return false
  }
  for tag in order {
    if !self.editors.contains(tag) &&
      !(keys.contains(tag) && boxes.contains(tag) && values.contains(tag)) {
      return false
    }
  }
  if picture is Some(frame) {
    let mut expected = 0
    for tag in order {
      if keys.get(tag).unwrap_or_else(() => self.editors[tag].key) == 1 {
        expected = tag
      }
    }
    guard frame.tag == expected && toolbar is Some(_) else { return false }
  }
  let sequence = self.app.sequence
  guard toolbar is None || self.offset is Some(_) || correction is Some(_) else {
    return false
  }
  // Keep the candidate independent of both the tree and the last
  // presentation until the host has made its decision.
  self.candidate = candidate
  defer {
    self.candidate = 0
    self.collect(candidate)
  }
  guard accept() else { return false }
  let prior = self.shown
  self.shown = toolbar.map(t => t.paragraph).unwrap_or(0)
  self.collect(prior)
  self.toolbar = toolbar
  self.picture = picture
  if correction is Some(_) && self.last_scroll <= sequence {
    self.offset = correction
  }
  let recycled : Array[MemoryEditor] = []
  for tag in self.order {
    if !order.contains(tag) {
      if self.offset is Some(_) {
        recycled.push(self.editors[tag])
      }
      self.editors.remove(tag)
    }
  }
  if boxes.get(0) is Some(box) {
    self.column = Some(box)
    self.editor_layouts += 1
  }
  for tag in order {
    if self.editors.get(tag) is Some(view) {
      if boxes.get(tag) is Some(box) {
        view.box = box
        self.editor_layouts += 1
      }
      // A callback inside accept may already have advanced the control.
      // Keep its queued snapshot authoritative at the actual write site.
      if values.get(tag) is Some(edit) &&
        edit.version == view.edit.version &&
        view.edit.marked_start < 0 &&
        edit != view.edit {
        if view.edit.text != edit.text {
          self.text_changes += 1
        }
        if view.edit.start != edit.start || view.edit.end != edit.end {
          self.selection_changes += 1
        }
        view.edit = edit
        self.editor_writes += 1
      }
    } else {
      if recycled.pop() is Some(view) {
        view.tag = tag
        view.key = keys[tag]
        view.box = boxes[tag]
        view.edit = values[tag]
        self.editors[tag] = view
        self.editor_reused += 1
      } else {
        self.editors[tag] = {
          tag,
          key: keys[tag],
          box: boxes[tag],
          edit: values[tag],
        }
        self.editor_created += 1
        self.editor_peak = self.editor_peak.max(self.editors.length())
      }
      self.editor_layouts += 1
      self.editor_writes += 1
    }
  }
  if navigation is Some((frame, text)) {
    if self.haptics &&
      (
        frame.page == 0 ||
        (self.detail is Some(old) && old.frame.drawer > 0 && frame.drawer == 0)
      ) {
      self.feedback += 1
    }
    if frame.page == 0 {
      self.detail = None
    } else if text is Some(excerpt) {
      self.detail = Some({ text: excerpt, frame, translation: 0, drawer_y: 0, })
    } else {
      self.detail.unwrap().frame = frame
    }
  }
  if self.detail is Some(detail) {
    detail.drawer_y = if detail.frame.drawer > 0 {
      detail.frame.progress * self.app.height.min(320.0)
    } else {
      0
    }
    detail.translation = if detail.frame.drawer == 0 {
      detail.frame.progress * self.column.unwrap().rect.width()
    } else {
      0
    }
  }
  self.order = order
  self.base += 1
  true
}

///|
/// Cumulative applied editor boxes and values, excluding rejected attempts.
pub fn Memory::editor_work(self : Memory) -> (Int32, Int32) {
  (self.editor_layouts, self.editor_writes)
}

///|
/// Applied changes on existing controls, excluding initial installation.
/// Text and selection are counted independently, with no event echo.
pub fn Memory::editor_changes(self : Memory) -> (Int32, Int32) {
  (self.text_changes, self.selection_changes)
}

///|
/// Cumulative control allocations and in-place rebindings.
pub fn Memory::editor_allocations(self : Memory) -> (Int32, Int32) {
  (self.editor_created, self.editor_reused)
}

///|
/// Applied logical scroll position, or None for a fully mounted column.
pub fn Memory::editor_offset(self : Memory) -> Double? {
  self.offset
}

///|
/// Start an illustration request and capture its original receiver. Deliver
/// the result on the UI thread, passing the current host and pixel dimensions
/// (both zero for failure). An old completion cannot target a new session
/// even when two sessions use identical generation, tag and request numbers.
pub fn Memory::request_picture(
  self : Memory,
  tag : Int32,
  request : Int32,
) -> ((Memory, Int32, Int32) -> Bool)? {
  guard self.edit(Request(tag, request)) else { return None }
  // Keeping a pending callback must not keep the app or the old pool alive.
  let receiver = self.receiver
  Some(fn(current, width, height) {
    physical_equal(receiver, current.receiver) &&
    current.edit(Decoded(tag, request, width, height))
  })
}

///|
priv struct MemoryDetail {
  text : String
  mut frame : NavigationFrame
  mut translation : Double
  mut drawer_y : Double
}

///|
fn Memory::decode_navigation(
  self : Memory,
  bytes : Bytes,
  pos : Int32,
  size : Int32,
) -> (NavigationFrame, String?)? {
  guard size >= 32 else { return None }
  let drawer = word(bytes, pos + 28)
  let page = word(bytes, pos + 8)
  let transaction = word(bytes, pos + 12)
  let progress = number(bytes, pos + 16)
  let units = word(bytes, pos + 24)
  guard transaction >= 0 &&
    progress >= 0 &&
    progress <= 1 &&
    (transaction > 0 || progress == 0) else {
    return None
  }
  guard drawer == 0 || (page > 0 && drawer > page) else { return None }
  let frame : NavigationFrame = { page, drawer, transaction, progress, }
  if self.detail is Some(detail) {
    guard units == -1 &&
      size == 32 &&
      (
        (
          page == detail.frame.page &&
          (
            drawer == detail.frame.drawer ||
            (transaction == 0 && (drawer == 0 || detail.frame.drawer == 0))
          )
        ) ||
        (
          page == 0 &&
          detail.frame.drawer == 0 &&
          transaction > 0 &&
          progress == 0
        )
      ) else {
      return None
    }
    return Some((frame, None))
  }
  guard page > 0 &&
    transaction == 0 &&
    units >= 0 &&
    units <= MAX_UNITS &&
    size == ((39 + units * 2) & -8) else {
    return None
  }
  for i in (pos + 32 + units * 2)..<(pos + size) {
    if bytes[i] != 0 {
      return None
    }
  }
  let text = @utf16.decode(
    bytes[pos + 32:pos + 32 + units * 2],
    endianness=Little,
  ) catch {
    _ => return None
  }
  Some((frame, Some(text)))
}

///|
/// Confirmed detail incarnation, back transaction (zero when idle),
/// fractional translation and the immutable document excerpt.
pub fn Memory::preview(self : Memory) -> (Int32, Int32, Double, String)? {
  self.detail.map(d => {
    (d.frame.page, d.frame.transaction, d.frame.progress, d.text)
  })
}

///|
/// Logical horizontal displacement relative to the list viewport.
pub fn Memory::preview_translation(self : Memory) -> Double {
  self.detail.map(d => d.translation).unwrap_or(0)
}

///|
/// Confirmed drawer incarnation and vertical displacement in logical units.
pub fn Memory::drawer(self : Memory) -> (Int32, Double)? {
  guard self.detail is Some(detail) && detail.frame.drawer > 0 else {
    return None
  }
  Some((detail.frame.drawer, detail.drawer_y))
}
