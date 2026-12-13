///|
/// In-process host for deterministic replay. The supplied single-line metric
/// returns (width, height, baseline) in logical units.
pub struct Memory {
  priv app : App
  priv mut chart : MemorySurface?
  priv mut caption_tag : Int32
  priv mut chart_reads : Int32
  priv mut chart_drops : Int32
  priv mut board : MemorySurface?
  priv mut chart_scale : Double
  priv mut chart_range : Double
  priv receiver : Ref[Unit]
  priv editors : Map[Int32, MemoryEditor]
  priv mut offset : Double?
  priv mut last_scroll : Int32
  priv mut editor_created : Int32
  priv mut editor_reused : Int32
  priv mut editor_peak : Int32
  priv mut detail : MemoryDetail?
  priv haptics : Bool
  mut feedback : Int32
  priv mut toolbar : ToolbarFrame?
  priv mut picture : PictureFrame?
  priv mut column : EditorBox?
  priv mut editor_layouts : Int32
  priv mut editor_writes : Int32
  priv mut text_changes : Int32
  priv mut selection_changes : Int32
  priv generation : Int32
  priv metric : (String, Double) -> (Double, Double, Double)
  priv pool : Map[Int32, MemoryParagraph]
  priv mut shown : Int32
  priv mut topology : Topology
  priv mut order : Array[Int32]
  priv mut title : Int32
  priv mut candidate : Int32
  priv mut allocated : Int32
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
  size : Double
  text : String
  mut tree : Bool
  mut graph : Bool
  mut draws : Int32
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
  haptics~ : Bool = false,
) -> Memory {
  {
    app,
    chart: None,
    caption_tag: 0,
    chart_reads: 0,
    chart_drops: 0,
    chart_range: 0,
    chart_scale: 0,
    board: None,
    receiver: Ref(()),
    editors: {},
    offset: None,
    last_scroll: 0,
    editor_created: 0,
    editor_reused: 0,
    editor_peak: 0,
    detail: None,
    haptics,
    feedback: 0,
    toolbar: None,
    picture: None,
    column: None,
    editor_layouts: 0,
    editor_writes: 0,
    text_changes: 0,
    selection_changes: 0,
    generation: app.generation,
    metric,
    pool: {},
    shown: 0,
    topology: initial,
    order: [],
    title: 0,
    candidate: 0,
    allocated: 0,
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
  if slot == 3 && self.topology.hidden {
    None
  } else {
    self.views.get(slot)
  }
}

///|
pub fn Memory::send(self : Memory, event : Event) -> Bool {
  guard !self.closed && self.app.callback_source() is Some(source) else {
    return false
  }
  self.app.enqueue(
    event.encode(self.generation, self.app.sequence + 1, button_tag=source.tag),
  )
}

///|
pub fn Memory::tick(self : Memory) -> Bool {
  !self.closed &&
  self.generation == self.app.generation &&
  self.app.flush(self, bytes => self.apply(bytes), structured=true, canvas_lease=v => {
    self.chart_hold(v)
  })
}

///|
pub fn Memory::resize(
  self : Memory,
  width : Double,
  height : Double,
  scale : Double,
) -> Bool {
  !self.closed &&
  self.generation == self.app.generation &&
  self.app.resize(width, height, scale)
}

///|
pub fn Memory::reconnect(
  self : Memory,
  generation : Int32,
  width : Double,
  height : Double,
  scale : Double,
) -> Memory? {
  guard !self.closed &&
    self.generation == self.app.generation &&
    self.app.reconnect(self, generation, width, height, scale, canvas_lease=v => {
      self.chart_hold(v)
    }) else {
    return None
  }
  self.detach()
  Some(Memory::new(self.app, self.metric, haptics=self.haptics))
}

///|
fn Memory::detach(self : Memory) -> Unit {
  self.closed = true
  self.chart = None
  self.board = None
  self.chart_range = 0
  self.views.clear()
  self.editors.clear()
  self.detail = None
  self.toolbar = None
  self.picture = None
  self.column = None
  self.offset = None
  self.order.clear()
  self.title = 0
  let previous = self.shown
  self.shown = 0
  self.collect(previous)
}

///|
/// Dispose the application and detach its display. A draw started before
/// close may finish later. Use is_drained to verify final pool cleanup.
pub fn Memory::close(self : Memory) -> Bool {
  guard !self.closed && !self.app.busy && self.generation == self.app.generation else {
    return false
  }
  let clean = self.app.dispose(self, canvas_lease=v => self.chart_hold(v))
  self.detach()
  clean &&
  self.candidate == 0 &&
  self.measured == self.retired &&
  self.allocated - self.freed == self.pool.length() &&
  self.pool.values().all(p => !p.tree && !p.graph && p.draws > 0) &&
  !self.bad_release
}

///|
impl @layout.TextMeasurer for Memory with fn measure(self, text, style, _, _) {
  guard self.measured < 2147483647 else {
    return @layout.TextMeasureResult::empty()
  }
  let (width, height, baseline) = (self.metric)(text, style.font_size())
  // Match basis_shape before layout can sanitize invalid values to zero.
  guard @layout.Size::try_new(width, height) is Some(size) &&
    height > 0.0 &&
    baseline >= 0.0 &&
    baseline <= height else {
    return @layout.TextMeasureResult::empty()
  }
  self.measured += 1
  // A detached tree entry can still be in the same pool while displayed
  // or drawn. Reacquire that exact object before its last user drains.
  let mut token = self.measured
  for key, item in self.pool {
    if !item.tree && item.text == text && item.size == style.font_size() {
      token = key
      item.tree = true
      break
    }
  }
  if token == self.measured {
    self.allocated += 1
    self.pool[token] = {
      text,
      size: style.font_size(),
      tree: true,
      graph: false,
      draws: 0,
    }
  }
  @layout.TextMeasureResult::new(
    size~,
    first_baseline=baseline,
    last_baseline=baseline,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(token.to_uint64()),
  )
}

///|
impl @layout.TextMeasurer for Memory with fn release(self, id) {
  if id.to_u64() < 1UL || id.to_u64() > 2147483647UL {
    self.bad_release = true
    return
  }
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
  if key != self.shown &&
    key != self.title &&
    key != self.candidate &&
    self.pool.get(key) is Some(resource) &&
    !resource.tree &&
    !resource.graph &&
    resource.draws == 0 {
    self.pool.remove(key)
    self.freed += 1
  }
}

///|
/// The completion belongs to this attachment, even if the application has
/// since moved to a new pool or closed. Each acquisition can finish once.
pub fn Memory::begin_draw(self : Memory, slot : Int32) -> (() -> Bool)? {
  let key = if self.app.component.chart is Some(_) {
    if slot == 4 {
      self.shown
    } else {
      0
    }
  } else if slot == 2 {
    self.shown
  } else if slot == 3 && !self.topology.hidden {
    self.title
  } else {
    0
  }
  guard !self.closed && self.pool.get(key) is Some(p) else { return None }
  p.draws += 1
  let done = Ref(false)
  Some(() => {
    guard !done.val else { return false }
    done.val = true
    self.pool[key].draws -= 1
    self.collect(key)
    true
  })
}

///|
pub fn Memory::is_drained(self : Memory) -> Bool {
  self.closed &&
  self.views.is_empty() &&
  self.chart is None &&
  self.board is None &&
  self.editors.is_empty() &&
  self.detail is None &&
  self.toolbar is None &&
  self.picture is None &&
  self.column is None &&
  self.allocated == self.freed &&
  !self.bad_release &&
  self.pool.is_empty() &&
  self.candidate == 0 &&
  self.shown == 0 &&
  self.title == 0 &&
  self.retired == self.measured &&
  self.chart_reads == self.chart_drops
}

///|
fn number(bytes : Bytes, offset : Int32) -> Double {
  let lo = word(bytes, offset).reinterpret_as_uint().to_uint64()
  let hi = word(bytes, offset + 4).reinterpret_as_uint().to_uint64()
  (lo | (hi << 32)).reinterpret_as_double()
}

///|
fn Memory::apply(
  self : Memory,
  bytes : Bytes,
  accept~ : () -> Bool = () => true,
  after_view? : () -> Bool,
) -> Bool {
  guard !self.closed &&
    self.base < 2147483647 &&
    bytes.length() >= 32 &&
    word(bytes, 0) == 0x46534142 &&
    word(bytes, 8) == bytes.length() &&
    word(bytes, 12) == self.generation &&
    self.generation == self.app.generation &&
    word(bytes, 16) == self.base + 1 &&
    word(bytes, 20) == self.base &&
    word(bytes, 28) == 32 else {
    return false
  }
  if self.app.component.chart is Some(_) {
    return word(bytes, 4) == 3 && self.apply_chart(bytes, accept)
  }
  if self.app.editors is Some(_) {
    return word(bytes, 4) == 2 && self.apply_editors(bytes, accept)
  }
  guard word(bytes, 4) == 1 else { return false }
  let count = word(bytes, 24)
  guard count > 0 && count <= 5 && bytes.length() == 32 + count * 48 else {
    return false
  }
  let commands : Array[Command] = []
  let mut seen = 0
  let mut ink = false
  let mut paragraph = 0
  let mut next = self.topology
  for index in 0..<count {
    let pos = 32 + index * 48
    let op = word(bytes, pos)
    let tag = word(bytes, pos + 4)
    let slot = tag & 3
    let arg = word(bytes, pos + 8)
    guard word(bytes, pos + 12) == 0 else { return false }
    match op {
      1 => {
        guard !ink &&
          slot >= 1 &&
          tag == (if slot == 3 { next.tag } else { slot }) &&
          (slot != 2 || next.label) &&
          (slot != 3 || !next.hidden) &&
          (seen & (1 << slot)) == 0 &&
          (if slot == 2 {
            arg > 0 && self.pool.get(arg) is Some(p) && p.tree
          } else {
            arg == 0
          }) else {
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
        if slot == 2 {
          paragraph = arg
        }
        commands.push(View(slot, arg, rect))
        seen = seen | (1 << slot)
      }
      2 => {
        guard !ink && tag == 2 && next.label && (arg == 0 || arg == 1) else {
          return false
        }
        for i in (pos + 16)..<(pos + 48) {
          guard bytes[i] == 0 else { return false }
        }
        ink = true
        commands.push(Ink(arg == 1))
      }
      3 => {
        guard index == 0 &&
          tag == 1 &&
          word(bytes, pos + 16) == self.topology.tag &&
          self.topology.decode(word(bytes, pos + 20), arg) is Some(target) else {
          return false
        }
        for i in (pos + 24)..<(pos + 48) {
          guard bytes[i] == 0 else { return false }
        }
        next = target
        commands.push(Structure(self.topology.tag, next))
      }
      _ => return false
    }
  }
  let required = 2 |
    (if next.label { 4 } else { 0 }) |
    (if next.tag != 0 && !next.hidden { 8 } else { 0 })
  guard self.base > 0 || seen == required else { return false }
  if !next.hidden &&
    next.tag != 0 &&
    (seen & 8) == 0 &&
    !(self.views.get(3) is Some(previous) && previous.rect.width() > 0) {
    return false
  }
  if next.shared && paragraph == 0 {
    paragraph = self.shown
  }
  // The host may reject even a well-formed batch. Keep the old display
  // and the candidate independently pinned until the decision.
  self.candidate = paragraph
  defer {
    self.candidate = 0
    self.collect(paragraph)
  }
  guard accept() else { return false }
  let previous = self.shown
  let created : Array[Int32] = []
  let old_order = self.order
  // First create and attach. Hidden controls stay mounted but do not
  // participate in visible order, hit testing or event dispatch.
  if self.base == 0 || next != self.topology {
    let order : Array[Int32] = []
    if next.label {
      order.push(2)
    }
    if next.tag != 0 && !next.hidden {
      if next.reverse {
        order.insert(0, 3)
      } else {
        order.push(3)
      }
    }
    self.order = order
    // A replacement can start hidden. Materialize the control and its
    // title now, but require a real frame before it becomes visible.
    let mounted = required | (if next.hidden { 8 } else { 0 })
    for slot in 1..<=3 {
      if (mounted & (1 << slot)) != 0 && !self.views.contains(slot) {
        created.push(slot)
        self.views[slot] = {
          parent: if slot == 1 {
            0
          } else {
            1
          },
          rect: @layout.Rect::zero(),
          text: None,
          tinted: false,
        }
      }
    }
  }
  if self.base == 0 {
    self.app.attached = Some(next)
  }
  let undo : Array[() -> Unit] = []
  for command in commands {
    match command {
      Structure(_, _) => ()
      View(slot, id, rect) => {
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
          view.text = Some(self.pool[id].text)
          self.shown = id
        }
        if after_view is Some(check) && !check() {
          for rollback in undo {
            rollback()
          }
          for slot in created {
            self.views.remove(slot)
          }
          self.app.attached = None
          self.order = old_order
          self.shown = previous
          return false
        }
      }
      Ink(tinted) => self.views[2].tinted = tinted
    }
  }
  let title = if next.shared { self.shown } else { 0 }
  if title != self.title && self.views.get(3) is Some(button) {
    button.text = if next.shared { self.views[2].text } else { None }
  }
  self.title = title
  // Destruction is the last, infallible phase.
  if next.tag == 0 {
    self.views.remove(3)
  }
  if !next.label {
    self.views.remove(2)
    self.shown = 0
  }
  self.topology = next
  self.app.attached = Some(next)
  self.base += 1
  self.collect(previous)
  true
}
