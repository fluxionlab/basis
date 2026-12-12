///|
/// In-process host for deterministic replay. The supplied single-line metric
/// returns (width, height, baseline) in logical units.
pub struct Memory {
  priv app : App
  priv generation : Int32
  priv metric : (String, Double) -> (Double, Double, Double)
  priv pool : Map[Int32, MemoryParagraph]
  priv mut shown : Int32
  priv mut candidate : Int32
  priv mut freed : Int32
  priv views : Map[Int32, MemoryView]
  priv mut base : Int32
  priv mut measured : Int32
  priv mut retired : Int32
  priv mut closed : Bool
  priv mut bad_release : Bool
}

///|
priv struct MemoryParagraph {
  text : String
  mut tree : Bool
}

///|
pub struct MemoryView {
  parent : Int32
  mut rect : @layout.Rect
  mut text : String?
  mut tinted : Bool
}

///|
pub fn Memory::new(
  app : App,
  metric : (String, Double) -> (Double, Double, Double),
) -> Memory {
  {
    app,
    generation: app.generation,
    metric,
    pool: {},
    shown: 0,
    candidate: 0,
    freed: 0,
    views: {},
    base: 0,
    measured: 0,
    retired: 0,
    closed: false,
    bad_release: false,
  }
}

///|
pub fn Memory::view(self : Memory, slot : Int32) -> MemoryView? {
  self.views.get(slot)
}

///|
pub fn Memory::send(self : Memory, event : Event) -> Bool {
  !self.closed && self.app.enqueue(event.encode(self.generation, self.app.sequence + 1))
}

///|
pub fn Memory::tick(self : Memory) -> Bool {
  !self.closed && self.generation == self.app.generation && self.app.flush(self, bytes => self.apply(bytes))
}

///|
pub fn Memory::resize(self : Memory, width : Double, height : Double, scale : Double) -> Bool {
  !self.closed && self.generation == self.app.generation && self.app.resize(width, height, scale)
}

///|
pub fn Memory::reconnect(self : Memory, generation : Int32, width : Double, height : Double, scale : Double) -> Memory? {
  guard !self.closed && self.generation == self.app.generation &&
    self.app.reconnect(self, generation, width, height, scale) else { return None }
  self.detach()
  Some(Memory::new(self.app, self.metric))
}

///|
fn Memory::detach(self : Memory) -> Unit {
  self.closed = true
  self.views.clear()
  let previous = self.shown
  self.shown = 0
  self.collect(previous)
}

///|
pub fn Memory::close(self : Memory) -> Bool {
  guard !self.closed && !self.app.busy && self.generation == self.app.generation else { return false }
  let clean = self.app.dispose(self)
  self.detach()
  clean &&
  self.candidate == 0 &&
  self.freed == self.measured &&
  self.measured == self.retired &&
  self.pool.is_empty() &&
  !self.bad_release
}

///|
impl @layout.TextMeasurer for Memory with fn measure(self, text, style, _, _) {
  let (width, height, baseline) = (self.metric)(text, style.font_size())
  self.measured += 1
  self.pool[self.measured] = {text, tree: true}
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(width, height),
    first_baseline=baseline,
    last_baseline=baseline,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(self.measured.to_uint64()),
  )
}

///|
impl @layout.TextMeasurer for Memory with fn release(self, id) {
  let key = id.to_u64().to_int()
  guard self.pool.get(key) is Some(resource) && resource.tree else {
    self.bad_release = true
    return
  }
  resource.tree = false
  self.retired += 1
  self.collect(key)
}

///|
/// Tree retirement can precede both submission and the last visible use.
fn Memory::collect(self : Memory, key : Int32) -> Unit {
  if key != self.shown && key != self.candidate &&
    self.pool.get(key) is Some(resource) && !resource.tree {
    self.pool.remove(key)
    self.freed += 1
  }
}

///|
fn number(bytes : Bytes, offset : Int32) -> Double {
  let lo = word(bytes, offset).reinterpret_as_uint().to_uint64()
  let hi = word(bytes, offset + 4).reinterpret_as_uint().to_uint64()
  (lo | (hi << 32)).reinterpret_as_double()
}

///|
fn Memory::apply(self : Memory, bytes : Bytes, accept? : () -> Bool = () => true, after_view? : () -> Bool) -> Bool {
  guard !self.closed &&
    bytes.length() >= 32 &&
    word(bytes, 0) == 0x46534142 &&
    word(bytes, 4) == 1 &&
    word(bytes, 8) == bytes.length() &&
    word(bytes, 12) == self.generation &&
    self.generation == self.app.generation &&
    word(bytes, 16) == self.base + 1 &&
    word(bytes, 20) == self.base &&
    word(bytes, 28) == 32 else {
    return false
  }
  let count = word(bytes, 24)
  guard count > 0 && count <= 4 && bytes.length() == 32 + count * 48 else {
    return false
  }
  let commands : Array[Command] = []
  let mut seen = 0
  let mut ink = false
  let mut paragraph = 0
  for index in 0..<count {
    let pos = 32 + index * 48
    let op = word(bytes, pos)
    let slot = word(bytes, pos + 4)
    let arg = word(bytes, pos + 8)
    guard word(bytes, pos + 12) == 0 else { return false }
    match op {
      1 => {
        guard !ink &&
          slot >= 1 &&
          slot <= 3 &&
          (seen & (1 << slot)) == 0 &&
          (if slot == 2 { self.pool.get(arg) is Some(p) && p.tree } else { arg == 0 }) else {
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
          @layout.Rect::try_new(x, y, w, h) is Some(rect) else {
          return false
        }
        if slot == 2 { paragraph = arg }
        commands.push(View(slot, arg, rect))
        seen = seen | (1 << slot)
      }
      2 => {
        guard !ink && slot == 2 && (arg == 0 || arg == 1) else {
          return false
        }
        for i in (pos + 16)..<(pos + 48) {
          guard bytes[i] == 0 else { return false }
        }
        ink = true
        commands.push(Ink(arg == 1))
      }
      _ => return false
    }
  }
  guard self.base > 0 || seen == 14 else { return false }
  // The host may reject even a well-formed batch. Keep the old display
  // and the candidate independently pinned until the decision.
  self.candidate = paragraph
  defer {
    self.candidate = 0
    self.collect(paragraph)
  }
  guard accept() else { return false }
  let previous = self.shown
  // A failing writer must roll back in place before declining confirmation.
  // Save only touched fields and only for fallible writes.
  let undo : Array[() -> Unit] = []
  for command in commands {
    match command {
      View(slot, id, rect) => {
        if self.base == 0 {
          self.views[slot] = {
            parent: if slot == 1 {
              0
            } else {
              1
            },
            rect,
            text: None,
            tinted: false,
          }
        }
        let view = self.views[slot]
        if after_view is Some(_) {
          let old_rect = view.rect
          let old_text = view.text
          undo.push(() => {
            view.rect = old_rect
            view.text = old_text
          })
        }
        view.rect = rect
        if slot == 2 {
          self.views[slot].text = Some(self.pool[id].text)
          self.shown = id
        }
        if after_view is Some(check) && !check() {
          for rollback in undo { rollback() }
          if self.base == 0 { self.views.clear() }
          self.shown = previous
          return false
        }
      }
      Ink(tinted) => self.views[2].tinted = tinted
    }
  }
  self.base += 1
  self.collect(previous)
  true
}
