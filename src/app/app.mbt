///|
priv struct Counters {
  mut builds : Int32
  mut text_reads : Int32
  mut actions : Int32
  mut background_reads : Int32
  mut press_reads : Int32
  mut color_reads : Int32
  mut solves : Int32
  mut hits : Int32
  mut misses : Int32
  mut boxes : Int32
  mut commands : Int32
  mut bytes : Int32
}

///|
pub struct App {
  priv rt : @delta.Runtime
  priv scope : @delta.OwnerScope
  priv owner : @delta.OwnerScope
  priv scheduler : @delta.QueueScheduler
  priv mut tree : @layout.LayoutEngine
  priv mut dirty : Bool
  priv mut busy : Bool
  priv mut submitting : Bool
  priv component : Column
  priv editors : EditorList?
  priv mut generation : Int32
  priv mut width : Double
  priv mut height : Double
  priv mut scale : Double
  priv mut sequence : Int32
  priv queued : Array[Event]
  priv mut base : Int32
  priv mut stopped : Bool
  priv color : @delta.Atom[Bool]
  priv caption : @delta.Atom[String?]
  priv ink : Ref[Bool]
  priv mut shown_ink : Bool
  // Layout consumes patches even when the host rejects their submission.
  // Keep the latest unconfirmed changes until they are superseded or accepted.
  priv mut nodes : Array[@layout.LayoutNodeId]
  priv pending : Map[Int32, (Int32, @layout.Rect)]
  priv boxes : Array[@layout.Rect?]
  priv mut paragraph : Int32
  priv mut current : Topology
  priv mut confirmed : Topology
  priv mut before_submit : Topology
  priv mut attached : Topology?
  priv mut copied : Int32
  priv counts : Counters
}

///|
/// Allocate a distinct positive generation for every live host in a routing
/// domain. The native entry allocates these monotonically on the UI thread.
pub fn mount(
  build : (@delta.Runtime) -> Column,
  generation : Int32,
  width : Double,
  height : Double,
  scale : Double,
) -> App? {
  guard generation > 0 && valid_size(width, height, scale) else { return None }
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  guard rt.try_create_child_scope(owner=scope) is Some(owner) else {
    scope.dispose()
    return None
  }
  let scheduler = @delta.QueueScheduler::new()
  let tree = @layout.LayoutEngine::new(rt)
  let counts = Counters::{
    builds: 0,
    text_reads: 0,
    actions: 0,
    background_reads: 0,
    press_reads: 0,
    color_reads: 0,
    solves: 0,
    hits: 0,
    misses: 0,
    boxes: 0,
    commands: 0,
    bytes: 0,
  }
  let ink = Ref(false)
  let (component, color, caption) = owner.with_scope(() => {
    let color = @delta.atom(rt, false)
    let caption : @delta.Atom[String?] = @delta.atom(rt, None)
    let component = build(rt)
    if component.editors is None && component.chart is None {
      ignore(
        @delta.autorun_with_options(rt, scheduler~, _ => {
          counts.color_reads += 1
          ink.val = color.get()
        }),
      )
    }
    counts.builds += 1
    (component, color, caption)
  })
  let editors : EditorList? = if component.editors is Some(source) {
    guard rt.try_create_child_scope(owner~) is Some(parent) else {
      scope.dispose()
      return None
    }
    Some({
      parent,
      navigation: Navigation::new(width, height),
      toolbar: None,
      shown_toolbar: None,
      before_toolbar: false,
      available: height,
      window: component.window.map(EditorWindow::new),
      cursor: [],
      branch: None,
      branch_dirty: false,
      write_queued: false,
      splices: 0,
      sets: 0,
      replaces: 0,
      clears: 0,
      refused: 0,
      disposals: Ref(0),
      source,
      patches: [],
      events: [],
      rows: [],
      confirmed: [],
      before: [],
      frames: {},
      shown: {},
      origin: @layout.Point::zero(),
      shown_scale: 0,
      retry: false,
      mounts: 0,
      batches: 0,
      reorders: 0,
    })
  } else {
    None
  }
  let app : App = {
    editors,
    rt,
    scope,
    owner,
    scheduler,
    tree,
    dirty: true,
    busy: false,
    submitting: false,
    component,
    generation,
    width,
    height,
    scale,
    sequence: 0,
    queued: [],
    base: 0,
    stopped: false,
    color,
    caption,
    ink,
    shown_ink: false,
    nodes: [],
    pending: {},
    boxes: Array::make(5, None),
    paragraph: 0,
    current: initial,
    confirmed: initial,
    before_submit: initial,
    attached: None,
    copied: 0,
    counts,
  }
  if component.chart is Some(chart) {
    guard editors is None && chart.attach(app) else {
      ignore(chart.dispose(_ => ()))
      scope.dispose()
      return None
    }
  } else if editors is Some(list) {
    guard list.attach(app) else {
      scope.dispose()
      return None
    }
  } else {
    guard create_nodes(
        tree, owner, width, height, scale, scheduler, counts, caption, component,
      )
      is Some(nodes) else {
      scope.dispose()
      return None
    }
    app.nodes = nodes
  }
  Some(app)
}

///|
fn valid_size(width : Double, height : Double, scale : Double) -> Bool {
  width > 0 &&
  width <= 65536 &&
  height > 0 &&
  height <= 65536 &&
  scale > 0 &&
  scale <= 64
}

///|
fn root_style(width : Double, height : Double) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_size(@layout.px(width), @layout.px(height))
  .with_align_items(Center)
  .with_justify_content(Center)
}

///|
/// A valid run can have zero advance or round to zero on the pixel grid.
/// Size its view in layout so centering, sibling edges and the committed
/// frame all agree. Keep the paragraph and its actual metrics unchanged.
fn label_style(scale : Double) -> @layout.BoxStyle {
  let pixel = @layout.px(1.0 / scale)
  @layout.BoxStyle::default().with_min_width(pixel).with_min_height(pixel)
}

///|
fn create_nodes(
  tree : @layout.LayoutEngine,
  owner : @delta.OwnerScope,
  width : Double,
  height : Double,
  scale : Double,
  scheduler : @delta.QueueScheduler,
  counts : Counters,
  caption : @delta.Atom[String?],
  component : Column,
) -> Array[@layout.LayoutNodeId]? {
  let root = tree.create_node(
    style=root_style(width, height),
    user_tag=1UL,
    owner~,
  )
  let font = @layout.TextStyle::new(font_size=36.0)
  let label = tree.create_text_node(
    "",
    text_style=font,
    style=label_style(scale),
    user_tag=2UL,
    owner~,
  )
  let button = tree.create_node(style=button_style(false), user_tag=3UL, owner~)
  guard tree.is_alive(root) &&
    tree.is_alive(label) &&
    tree.is_alive(button) &&
    tree.set_children(root, [label, button]) &&
    tree.bind_text(label, scheduler~, () => {
      counts.text_reads += 1
      let value = match caption.get() {
        Some(text) => text
        None => (component.read)()
      }
      (value, font)
    }) else {
    ignore(tree.remove_node(root))
    return None
  }
  Some([root, label, button])
}

///|
/// Coalesce changes to the viewport into the next normal frame.
pub fn App::resize(
  self : App,
  width : Double,
  height : Double,
  scale : Double,
) -> Bool {
  guard !self.stopped && !self.busy && valid_size(width, height, scale) else {
    return false
  }
  self.resize_at(width, height, scale, @layout.Point::zero(), (width, height))
}

///|
/// All distances are logical units relative to the same outer window.
/// The bottom safe area and docked keyboard overlap. Snap their union's
/// edges before layout and publish the origin in the ordinary editor batch.
pub fn App::editor_viewport(
  self : App,
  width : Double,
  height : Double,
  scale : Double,
  left : Double,
  top : Double,
  right : Double,
  bottom : Double,
  keyboard : Double,
) -> Bool {
  guard !self.stopped &&
    !self.busy &&
    self.editors is Some(_) &&
    valid_size(width, height, scale) &&
    left >= 0 &&
    top >= 0 &&
    right >= 0 &&
    bottom >= 0 &&
    keyboard >= 0 &&
    left + right < width &&
    top + bottom.max(keyboard) < height else {
    return false
  }
  let x = editor_pixels(left, scale)
  let y = editor_pixels(top, scale)
  let w = editor_pixels(width - right, scale) - x
  let h = editor_pixels(height - bottom.max(keyboard), scale) - y
  guard w > 0 && h > 0 else { return false }
  self.resize_at(
    w / scale,
    h / scale,
    scale,
    @layout.Point::new(x / scale, y / scale),
    (width, height - top - (if keyboard > bottom { keyboard } else { 0.0 })),
  )
}

///|
fn App::resize_at(
  self : App,
  width : Double,
  height : Double,
  scale : Double,
  origin : @layout.Point,
  viewport : (Double, Double),
) -> Bool {
  let resized = self.width != width ||
    self.height != height ||
    self.scale != scale
  if self.component.chart is Some(chart) {
    guard !resized || chart.resize(self, width, height, scale) else {
      return false
    }
  } else if self.editors is Some(list) {
    guard !resized || list.size_page(self, width, height, scale) else {
      return false
    }
    if self.scale != scale &&
      self.component.rich is Some(_) &&
      list.toolbar is Some(toolbar) &&
      !self.tree.invalidate_text_measurement(toolbar.title) {
      return false
    }
    list.navigation.viewport = viewport
    if list.origin != origin {
      list.origin = origin
      self.dirty = true
    }
  } else if resized &&
    !self.tree.set_style(self.nodes[0], root_style(width, height)) {
    return false
  }
  if !resized {
    return true
  }
  if self.component.chart is None &&
    self.editors is None &&
    self.scale != scale &&
    self.current.label {
    guard self.tree.set_style(self.nodes[1], label_style(scale)) &&
      self.tree.invalidate_text_measurement(self.nodes[1]) else {
      return false
    }
  }
  self.width = width
  self.height = height
  self.scale = scale
  self.dirty = true
  true
}

///|
/// Retire the old layout and all of its measurement caches against the OLD
/// pool. A numeric ID in the replacement pool may denote a different object.
/// Business scope, atoms, ordered input and cumulative counters survive.
/// A caption's canvas_lease must refer to the departing pool.
pub fn App::reconnect(
  self : App,
  old : &@layout.TextMeasurer,
  generation : Int32,
  width : Double,
  height : Double,
  scale : Double,
  canvas_lease? : (Int32) -> Unit,
) -> Bool {
  guard !self.stopped &&
    !self.busy &&
    generation > self.generation &&
    valid_size(width, height, scale) else {
    return false
  }
  self.busy = true
  defer {
    self.busy = false
  }
  if self.component.chart is Some(chart) {
    guard (chart.caption is None || canvas_lease is Some(_)) &&
      chart.resize(self, width, height, scale) &&
      chart.cancel_all() &&
      chart.replace_pool(
        self,
        old,
        caption_style(width, scale),
        canvas_lease.unwrap_or(_ => ()),
      ) else {
      return false
    }
    self.width = width
    self.height = height
    self.scale = scale
    self.dirty = true
    self.base = 0
    self.generation = generation
    self.boxes.fill(None)
    return true
  }
  if self.editors is Some(list) {
    guard list.size_page(self, width, height, scale) else { return false }
    if list.toolbar is Some(toolbar) && !toolbar.replace_title(self) {
      return false
    }
    // A local dismissal may already have disposed the text node, without a
    // subsequent compute to deliver its retirement.
    ignore(self.tree.release_retired_shaped_texts(old))
    self.width = width
    self.height = height
    self.scale = scale
    self.dirty = true
    self.base = 0
    self.generation = generation
    if list.window is Some(window) {
      window.picture.reset()
    }
    list.navigation.disconnect()
    list.navigation.viewport = (width, height)
    list.shown_toolbar = None
    list.before_toolbar = false
    list.origin = @layout.Point::zero()
    list.confirmed = []
    list.before = []
    list.shown.clear()
    list.write_queued = false
    for row in list.rows {
      row.pending = None
      row.shown = None
    }
    return true
  }
  let tree = @layout.LayoutEngine::new(self.rt)
  guard create_nodes(
      tree,
      self.owner,
      width,
      height,
      scale,
      self.scheduler,
      self.counts,
      self.caption,
      self.component,
    )
    is Some(nodes) else {
    return false
  }
  guard self.current.install(initial, tree, nodes) &&
    self.tree.remove_node(self.nodes[0]) else {
    ignore(tree.remove_node(nodes[0]))
    return false
  }
  ignore(self.tree.release_retired_shaped_texts(old))
  guard self.tree.diagnostics().is_clean() else {
    self.stopped = true
    return false
  }
  self.tree = tree
  self.nodes = nodes
  self.generation = generation
  self.width = width
  self.height = height
  self.scale = scale
  self.dirty = true
  self.base = 0
  self.confirmed = initial
  self.before_submit = initial
  self.copied = 0
  self.shown_ink = false
  self.paragraph = 0
  self.pending.clear()
  self.boxes.fill(None)
  true
}

///|
/// A default topology describes the wire baseline only. Until a first apply
/// attaches controls there is no live source. Existing hosts keep routing
/// through their last confirmed controls until apply succeeds.
fn App::callback_source(self : App) -> Topology? {
  if self.submitting && self.attached is Some(source) {
    Some(source)
  } else if self.base > 0 {
    Some(self.confirmed)
  } else {
    None
  }
}

///|
/// Native hosts drain copied submission callbacks after leaving the runtime.
/// They may originate in a first frame that has since rolled back.
pub fn App::enqueue(
  self : App,
  event : Bytes,
  from_submit~ : Bool = false,
) -> Bool {
  guard self.component.chart is None &&
    !self.stopped &&
    (!self.busy || self.submitting) &&
    from_submit == (self.copied > 0) &&
    self.sequence < 2147483647 else {
    return false
  }
  if self.editors is Some(list) {
    return list.enqueue(self, event, from_submit)
  }
  guard decode_event(event, self.generation, self.sequence + 1) is Some(value) else {
    return false
  }
  let source = if from_submit {
    Some(self.before_submit)
  } else {
    self.callback_source()
  }
  guard source is Some(route) && route.routes(value, word(event, 20)) else {
    return false
  }
  if from_submit {
    self.copied -= 1
  }
  self.sequence += 1
  self.queued.push(value)
  true
}

///|
/// Returns false on rejection. Never advance from an unconfirmed baseline.
/// A host that copies callbacks instead of enqueuing during submit reports
/// the count copied during apply and drains those in order before
/// any other call. Only those copies may use enqueue(from_submit=true).
/// For chart captions, supply canvas_lease on flush, reconnect and dispose.
/// The signed ID names a paragraph in the current attachment: positive
/// acquires a graph hold, negative ends it. Layout retires independently.
pub fn App::flush(
  self : App,
  measure : &@layout.TextMeasurer,
  submit : (Bytes) -> Bool,
  copied~ : () -> Int32 = () => 0,
  structured~ : Bool = false,
  canvas_lease? : (Int32) -> Unit,
) -> Bool {
  guard !self.stopped && !self.busy && self.base < 2147483647 else {
    return false
  }
  self.busy = true
  defer {
    self.busy = false
  }
  if self.component.chart is Some(chart) {
    guard chart.caption is None || canvas_lease is Some(_) else { return false }
    return chart.flush(
      self,
      measure,
      submit,
      copied,
      structured,
      canvas_lease.unwrap_or(_ => ()),
    )
  }
  if self.editors is Some(list) {
    return list.flush(self, measure, submit, copied)
  }
  if !self.dirty &&
    self.base != 0 &&
    self.queued.is_empty() &&
    self.pending.is_empty() &&
    self.current == self.confirmed &&
    (!self.current.label || self.shown_ink == self.ink.val) {
    return true
  }
  let counts = self.counts
  let reads = counts.text_reads
  let was = self.current
  self.rt.batch(() => {
    for event in self.queued {
      match event {
        Press => {
          self.caption.set(None)
          (self.component.press)()
        }
        Cancel => ()
        Tint => self.color.update(value => !value)
        Caption(text) => self.caption.set(Some(text))
        _ => self.current = self.current.change(event)
      }
    }
  })
  self.queued.clear()
  if self.current != was {
    guard self.current.install(was, self.tree, self.nodes) else {
      self.stopped = true
      return false
    }
    self.dirty = true
  }
  self.scheduler.flush()
  let commands : Array[Command] = []
  if self.dirty || reads != counts.text_reads {
    self.dirty = false
    let result = self.tree.compute(
      self.nodes[0],
      self.width,
      self.height,
      measure,
      scale_factor=self.scale,
    )
    counts.solves += 1
    counts.hits += result.stats.layout_cache_hits
    counts.misses += result.stats.visited_nodes
    for patch in result.patches {
      // A Remove carries layout's last tag, which need not be the tag
      // accepted by the host. Resolve by node and unbind from confirmed below.
      guard patch is Upsert(node_id~, user_tag~, frame~) else {
        if patch is Remove(node_id~, ..) {
          if node_id == self.nodes[2] {
            self.pending.remove(3)
            self.current = {
              ..self.current,
              hidden: self.tree.is_alive(node_id),
            }
          } else if node_id == self.nodes[1] && !self.current.label {
            self.pending.remove(2)
          } else {
            self.stopped = true
            return false
          }
        }
        continue
      }
      let id = frame.shaped_text_id().to_u64()
      guard user_tag >= 1UL &&
        (
          user_tag == 1UL ||
          user_tag == 2UL ||
          user_tag == self.current.tag.to_uint64()
        ) &&
        self.nodes[(user_tag.to_int() & 3) - 1] == node_id &&
        id <= 2147483647UL &&
        (user_tag == 2UL) == (id != 0UL) else {
        self.stopped = true
        return false
      }
      let slot = user_tag.to_int() & 3
      // Layout also reports content-size and baseline changes. Only forward
      // fields the native view consumes, relative to the last accepted batch.
      if self.boxes[slot] != Some(frame.rect()) ||
        (slot == 2 && self.paragraph != id.to_int()) {
        self.pending[slot] = (id.to_int(), frame.rect())
      } else {
        self.pending.remove(slot)
      }
    }
  }
  if self.current != self.confirmed {
    commands.push(Structure(self.confirmed.tag, self.current))
  }
  for slot, view in self.pending {
    commands.push(
      View(if slot == 3 { self.current.tag } else { slot }, view.0, view.1),
    )
  }
  if self.current.label && self.shown_ink != self.ink.val {
    commands.push(Ink(self.ink.val))
  }
  if commands.is_empty() {
    return self.base != 0
  }
  let bytes = frame_bytes(self.generation, self.base, commands)
  counts.commands += commands.length()
  counts.bytes += bytes.length()
  self.before_submit = if self.base == 0 {
    self.current
  } else {
    self.confirmed
  }
  let accepted = self.submit_frame(bytes, submit, copied)
  guard accepted else { return false }
  self.pending.clear()
  for command in commands {
    match command {
      Structure(_, next) => {
        self.confirmed = next
        if next.tag == 0 {
          self.boxes[3] = None
        }
        if !next.label {
          self.boxes[2] = None
          self.paragraph = 0
          self.shown_ink = false
        }
      }
      View(tag, id, rect) => {
        let slot = tag & 3
        if slot == 2 {
          self.paragraph = id
        }
        if self.boxes[slot] != Some(rect) {
          counts.boxes += 1
          self.boxes[slot] = Some(rect)
        }
      }
      Ink(value) => self.shown_ink = value
    }
  }
  self.base += 1
  true
}

///|
fn App::submit_frame(
  self : App,
  bytes : Bytes,
  submit : (Bytes) -> Bool,
  copied : () -> Int32,
) -> Bool {
  self.submitting = true
  let accepted = submit(bytes)
  self.submitting = false
  self.attached = None
  // Only the bounded prefix copied before the confirmation boundary
  // may replay against that mapping. Late callbacks use confirmed instead.
  self.copied = copied()
  accepted
}

///|
/// Cumulative work followed by live resources. Field numbers match basis.h.
pub fn App::stat(self : App, field : Int32) -> Int32 {
  match field {
    0 => self.counts.builds
    1 => self.sequence
    2 => self.counts.text_reads
    3 => self.counts.color_reads
    4 => self.counts.solves
    5 => self.counts.hits
    6 => self.counts.misses
    7 => self.counts.boxes
    8 => self.counts.commands
    9 => self.counts.bytes
    10 => self.base
    11 => self.rt.diagnostics().active_scopes
    12 => self.rt.diagnostics().active_effects
    13 => self.rt.diagnostics().active_edges
    14 => self.tree.diagnostics().active_nodes
    15 => self.scheduler.pending_count()
    16 =>
      if self.editors is Some(list) {
        list.events.length()
      } else {
        self.queued.length()
      }
    _ if self.component.chart is Some(chart) => chart.stat(field)
    _ if self.editors is Some(list) => list.stat(self, field)
    _ => -1
  }
}

///|
/// A mounted caption requires the current pool's canvas_lease until disposal.
pub fn App::dispose(
  self : App,
  measure : &@layout.TextMeasurer,
  canvas_lease? : (Int32) -> Unit,
) -> Bool {
  guard !self.busy else { return false }
  if self.component.chart is Some(chart) &&
    chart.caption is Some(_) &&
    canvas_lease is None {
    return false
  }
  self.stopped = true
  let canvas_clean = match self.component.chart {
    Some(chart) => chart.dispose(canvas_lease.unwrap_or(_ => ()))
    None => true
  }
  self.pending.clear()
  self.queued.clear()
  if self.editors is Some(list) {
    list.retry = false
    list.navigation.drawer = None
    list.navigation.detail = None
    list.navigation.wanted = None
    list.navigation.confirmed = None
    list.events.clear()
    list.rows.clear()
    list.cursor.clear()
    if list.window is Some(window) {
      window.index.clear()
      window.widths.clear()
      window.positions.clear()
      window.departing.clear()
      window.picture.clear()
      window.picture.reset()
      window.gaps.clear()
    }
    list.branch = None
    list.branch_dirty = false
    list.write_queued = false
    list.shown.clear()
    list.frames.clear()
    list.confirmed.clear()
    list.before.clear()
    list.patches.clear()
  }
  // Drain the component while its parent is still alive. Root teardown
  // must not mask accumulated cleanup records or dangling subscriptions.
  let created = self.rt.diagnostics().created_scopes
  self.owner.dispose()
  ignore(self.tree.release_retired_shaped_texts(measure))
  self.scheduler.flush()
  let snapshot = self.rt.diagnostics()
  let editors_clean = match self.editors {
    None => true
    Some(list) =>
      list.navigation.disposals.val == list.navigation.mounts &&
      list.disposals.val == list.mounts &&
      list.patches.is_empty() &&
      list.source.patch_channel().subscriber_count() == 0 &&
      snapshot.created_scopes == created
  }
  let empty = canvas_clean &&
    editors_clean &&
    snapshot.active_scopes == 1 &&
    self.rt.is_scope_empty(self.scope.id()) &&
    snapshot.total_active_signals() == 0 &&
    snapshot.active_effects == 0 &&
    snapshot.active_edges == 0 &&
    self.tree.diagnostics().is_clean() &&
    self.scheduler.pending_count() == 0
  self.scope.dispose()
  empty &&
  self.rt.diagnostics().is_clean() &&
  self.tree.diagnostics().is_clean() &&
  self.scheduler.pending_count() == 0
}
