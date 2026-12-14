///|
#derive(Eq)
pub(all) struct EditorItem {
  key : Int32
  text : String
}

///|
/// Install a fully mounted editor list in this column. Keys are unique,
/// positive business identifiers. Tags are allocated independently.
pub fn Column::editors(
  self : Column,
  items : @delta.RxList[EditorItem],
) -> Unit {
  self.window = None
  self.editors = Some(items)
}

///|
pub fn editor(rt : @delta.Runtime) -> Column {
  column()..editors(
    @delta.rx_list(rt, [
      { key: 65, text: "A", },
      { key: 66, text: "", },
      { key: 67, text: "C", },
    ]),
  )
}

///|
priv struct EditorRow {
  key : Int32
  mut input : String
  mut refresh_basis : Int32?
  mut pending : Editing?
  tag : Int32
  owner : @delta.OwnerScope
  node : @layout.LayoutNodeId
  value : @delta.Atom[Editing]
  bound : Ref[Editing]
  mut shown : Editing?
}

///|
/// A source can outlive a refused projection. Its basis belongs to the
/// supplied value itself, not to the later batch that restores uniqueness.
priv struct EditorSupply {
  item : EditorItem
  basis : Int32
}

///|
priv struct EditorList {
  navigation : Navigation
  mut toolbar : Toolbar?
  mut shown_toolbar : ToolbarFrame?
  mut before_toolbar : Bool
  mut available : Double
  window : EditorWindow?
  source : @delta.RxList[EditorItem]
  parent : @delta.OwnerScope
  // Delta patches refer to the producer's array, even after rejecting
  // a duplicate. Only rows reflect the last accepted keyed projection.
  mut cursor : Array[EditorSupply]
  mut branch : EditorSupply?
  mut branch_dirty : Bool
  mut write_queued : Bool
  mut splices : Int32
  mut sets : Int32
  mut replaces : Int32
  mut clears : Int32
  mut refused : Int32
  disposals : Ref[Int32]
  patches : Array[Array[@delta.ListPatch[EditorItem]]]
  events : Array[EditorEvent]
  mut rows : Array[EditorRow]
  mut confirmed : Array[(Int32, Int32)]
  mut before : Array[(Int32, Int32)]
  frames : Map[Int32, EditorBox]
  shown : Map[Int32, EditorBox]
  mut origin : @layout.Point
  mut shown_scale : Double
  mut retry : Bool
  mut mounts : Int32
  mut batches : Int32
  mut reorders : Int32
}

///|
fn editor_style(width : Double, height : Double) -> @layout.BoxStyle {
  @layout.flex_column().with_size(@layout.px(width), @layout.px(height))
}

///|
fn EditorList::mount_row(
  self : EditorList,
  app : App,
  item : EditorItem,
  style : @layout.BoxStyle,
) -> EditorRow? {
  guard self.mounts < 2147483647 &&
    app.rt.try_create_child_scope(owner=self.parent) is Some(owner) else {
    return None
  }
  let returning = if self.window is Some(window) {
    let previous = window.departing.get(item.key)
    window.departing.remove(item.key)
    if previous is Some(old) && !old.detached {
      previous
    } else {
      None
    }
  } else {
    None
  }
  let tag = if returning is Some(old) { old.tag } else { self.mounts + 1 }
  let node = app.tree.create_node(owner~, style~, user_tag=tag.to_uint64())
  guard app.tree.is_alive(node) else {
    owner.dispose()
    return None
  }
  let saved = if self.window is Some(window) {
    let entry = window.index[window.positions[item.key]]
    let saved = entry.saved
    entry.saved = None
    saved
  } else {
    None
  }
  let edit : Editing = saved.unwrap_or({
    text: item.text,
    version: 0,
    start: 0,
    end: 0,
    marked_start: -1,
    marked_end: -1,
    focused: false,
  })
  let counts = app.counts
  let bound = Ref(edit)
  let scheduler = app.scheduler
  let rt = app.rt
  let value = owner.with_scope(() => {
    let value = @delta.atom(rt, edit)
    ignore(
      @delta.autorun_with_options(rt, scheduler~, _ => {
        counts.text_reads += 1
        bound.val = value.get()
      }),
    )
    value
  })
  let disposals = self.disposals
  owner.on_cleanup(() => disposals.val += 1)
  self.mounts += 1
  if self.window is Some(window) {
    window.peak_rows = window.peak_rows.max(self.mounts - self.disposals.val)
    window.peak_nodes = window.peak_nodes.max(app.tree.node_count())
  }
  Some({
    key: item.key,
    input: item.text,
    refresh_basis: None,
    pending: None,
    tag,
    owner,
    node,
    value,
    bound,
    shown: if app.base > 0 && returning is Some(old) {
      old.shown
    } else {
      None
    },
  })
}

///|
/// Sample the last consumed native revision before considering snapshots
/// in this tick. Only a patch carrying a new item can renew its basis.
/// Reorders and repairs of other items move the original supply unchanged.
fn EditorList::supplier(self : EditorList) -> (EditorItem) -> EditorSupply {
  let versions : Map[Int32, Int32] = Map([])
  for row in self.rows {
    versions[row.key] = row.bound.val.version
  }
  item => {
    let basis = if versions.get(item.key) is Some(version) {
      version
    } else if self.window is Some(window) &&
      window.positions.get(item.key) is Some(i) &&
      window.index[i].saved is Some(edit) {
      edit.version
    } else {
      0
    }
    { item, basis, }
  }
}

///|
fn EditorList::attach(self : EditorList, app : App) -> Bool {
  guard self.source.is_alive() &&
    !self.source.is_readonly() &&
    physical_equal(self.source.runtime(), app.rt) &&
    (self.window is Some(_) || self.source.peek_length() <= MAX_ROWS) else {
    return false
  }
  self.cursor = self.source.peek_array().map(self.supplier())
  let root = app.tree.create_node(
    owner=app.owner,
    style=editor_style(app.width, app.height),
  )
  guard app.tree.is_alive(root) else { return false }
  app.nodes.push(root)
  guard !app.component.toolbar || self.attach_toolbar(app) else { return false }
  guard self.project(app) else { return false }
  // Capture only the inbox. The subscription must not retain its owner.
  let patches = self.patches
  app.owner
  .with_scope(() => {
    self.source.on_change(scheduler=app.scheduler, batch => patches.push(batch))
  })
  .is_alive()
}

///|
fn EditorList::order(self : EditorList) -> Array[(Int32, Int32)] {
  self.rows.map(r => (r.key, r.tag))
}

///|
fn EditorList::enqueue(
  self : EditorList,
  app : App,
  bytes : Bytes,
  deferred : Bool,
) -> Bool {
  guard editor_event(bytes, app.generation, app.sequence + 1) is Some(event) else {
    return false
  }
  let source = if deferred { self.before } else { self.confirmed }
  // C has already reserved a sequence for a submit-time callback. Validate
  // against the same published stack, even when its opener has since left.
  let stack = if deferred {
    self.navigation.before
  } else {
    self.navigation.shown(app)
  }
  let visible = stack.map(f => f.top()).unwrap_or(0)
  let tag = match event {
    OpenDrawer(page) => {
      guard stack is Some(frame) && page == frame.page &&
        frame.drawer == 0 && frame.transaction == 0 else {
        return false
      }
      0
    }
    BackStart(page, _)
    | BackProgress(page, _, _)
    | BackCancel(page, _)
    | BackCommit(page, _) => {
      guard page == visible else { return false }
      0
    }
    Request(tag, _) | Decoded(tag, _, _, _) => {
      guard !deferred &&
        !app.busy &&
        app.component.rich is Some(_) &&
        self.toolbar is Some(_) &&
        self.window is Some(window) &&
        source.contains((1, tag)) &&
        window.positions.contains(1) &&
        // A refused frame leaves the old control visible. Only a surviving
        // row or a reversible viewport departure still owns this slot.
        (
          self.rows.iter().any(row => row.key == 1 && row.tag == tag) ||
          (
            window.departing.get(1) is Some(old) &&
            !old.detached &&
            old.tag == tag
          )
        ) &&
        window.picture.accept(event) else {
        return false
      }
      tag
    }
    Scroll(_) => {
      guard self.window is Some(_) && app.base > 0 else { return false }
      0
    }
    Down
    | Cancel
    | Release
    | Background
    | Foreground
    | Accent
    | Dark
    | Light
    | Activate
    | FontScale(_) => {
      if visible != 0 &&
        (
          event is Down ||
          event is Release ||
          event is Cancel ||
          event is Activate
        ) {
        return false
      }
      // Route callbacks by the visible header. The logical title may
      // already be gone when a submit-time callback is drained.
      guard !(event is FontScale(_)) || app.component.rich is Some(_) else {
        return false
      }
      guard (if deferred {
        self.before_toolbar
      } else {
        self.shown_toolbar is Some(_)
      }) else {
        return false
      }
      0
    }
    Snapshot(tag, _) => tag
    Move(tag, to) => {
      guard to >= 0 && to < source.length() else { return false }
      tag
    }
  }
  guard !(event is Snapshot(_, _) || event is Move(_, _)) ||
    source.iter().any(pair => pair.1 == tag) else {
    return false
  }
  if deferred {
    app.copied -= 1
  }
  app.sequence += 1
  self.events.push(event)
  true
}

///|
fn EditorList::consume(self : EditorList, app : App) -> Bool {
  // An event names an incarnation, not a key or an array position. Keep
  // the highest native revision per tag until membership is final.
  let document_input = Ref(false)
  let snapshots : Map[Int32, Editing] = Map([])
  let font = Ref(0)
  let preview = Ref(false)
  app.rt.batch(() => {
    for event in self.events {
      match event {
        OpenDrawer(page) => {
          self.navigation.open_drawer(app, page)
          document_input.val = true
        }
        BackStart(_, _)
        | BackProgress(_, _, _)
        | BackCancel(_, _)
        | BackCommit(_, _) =>
          // Before the first publication any queued gestures belong to the
          // disconnected generation. Keep accepted edits in this same batch.
          if self.navigation.shown(app) is Some(_) {
            self.navigation.input(event)
            document_input.val = true
          }
        Down
        | Cancel
        | Release
        | Background
        | Foreground
        | Accent
        | Dark
        | Light
        | Activate =>
          if self.toolbar is Some(toolbar) {
            if event is Background {
              self.navigation.input(event)
            }
            if (
                event is Down ||
                event is Release ||
                event is Activate ||
                event is Cancel
              ) &&
              (self.navigation.detail is Some(_) || preview.val) {
              continue
            }
            if toolbar.input(app, event) &&
              app.component.preview_detail &&
              app.base > 0 {
              preview.val = true
            }
            document_input.val = true
          }
        Request(_, _) | Decoded(_, _, _, _) => document_input.val = true
        FontScale(value) => font.val = value
        Scroll(offset) => {
          let window = self.window.unwrap()
          window.reported = offset
          window.offset = offset
          window.pending_scroll = true
        }
        Move(tag, to) =>
          for i in 0..<self.source.peek_length() {
            if self.source.peek_at(i) is Some(item) &&
              (
                self.rows.iter().any(r => r.key == item.key && r.tag == tag) ||
                (
                  self.window is Some(window) &&
                  window.departing.get(item.key) is Some(old) &&
                  old.tag == tag
                )
              ) &&
              to < self.source.peek_length() {
              self.source.reposition(i, to)
              break
            }
          }
        Snapshot(tag, edit) =>
          if snapshots.get(tag) is None || edit.version > snapshots[tag].version {
            snapshots[tag] = edit
          }
      }
    }
    // No event can originate in an unconfirmed host. Finish already queued
    // actions from its predecessor in order, then end any incomplete gesture.
    if app.base == 0 && self.toolbar is Some(toolbar) {
      toolbar.pressed.set(false)
      toolbar.active = true
    }
  })
  self.events.clear()
  if font.val > 0 &&
    self.toolbar is Some(toolbar) &&
    app.component.rich is Some(title) &&
    toolbar.permille != font.val {
    guard app.tree.invalidate_text_measurement(toolbar.title) &&
      app.tree.set_text(
        toolbar.title,
        title.text,
        text_style=title_style(font.val),
      ) else {
      return false
    }
    toolbar.permille = font.val
    // Keep 48-point rows unchanged at the normal text sizes. Beyond
    // that, reproject the supplied heights, preserving the scroll anchor.
    let window = self.window.unwrap()
    let minimum = font.val.to_double() * 32 / 1000
    let height = if minimum > 48 { minimum } else { 0.0 }
    if window.font_height != height {
      window.font_height = height
      window.viewport = -1
      guard self.size_page(app, app.width, app.height, app.scale) else {
        return false
      }
    }
    app.dirty = true
  }
  // Before moving the anchor, preserve a visible focus across picture
  // changes. A clipped field should be revealed on new focus (the IME
  // may already be open), but not followed after a deliberate drag.
  if self.window is Some(window) &&
    self.toolbar is Some(_) &&
    !window.pending_scroll &&
    (window.picture.changed || !snapshots.is_empty()) &&
    self.rows
    .iter()
    .any(row => {
      let current = row.bound.val
      guard current.native_edit(snapshots.get(row.tag)).focused else {
        return false
      }
      if self.fully_visible(row.tag, window) {
        window.picture.changed
      } else {
        !current.focused
      }
    }) {
    window.viewport = -1
  }
  let scroll = self.window is Some(window) && window.pending_scroll
  app.scheduler.flush()
  let mut ok = true
  for batch in self.patches {
    self.batches += 1
    let supply = self.supplier()
    for patch in batch {
      match patch {
        Reorder(info) => {
          self.reorders += 1
          if self.window is Some(window) && info.affected_range is Some((a, b)) {
            window.touch(a, b + 1)
          }
          info.apply_to_array(self.cursor)
        }
        Splice(start~, delete_count~, inserted~, ..) => {
          self.splices += 1
          let tail = start + delete_count
          let after = start + inserted.length()
          if self.window is Some(window) {
            window.touch(start, if tail == after { after } else { 2147483647 })
          }
          if tail != after {
            let suffix = self.cursor[tail:].to_owned()
            self.cursor.truncate(start)
            self.cursor.append(inserted.map(supply))
            self.cursor.append(suffix)
          } else {
            for i, item in inserted {
              self.cursor[start + i] = supply(item)
            }
          }
        }
        SetAt(index~, new_value~, ..) => {
          self.sets += 1
          if self.window is Some(window) {
            window.touch(index, index + 1)
          }
          self.cursor[index] = supply(new_value)
        }
        ReplaceAll(new_items~, ..) => {
          self.replaces += 1
          if self.window is Some(window) {
            window.touch(0, 2147483647)
          }
          self.cursor = new_items.map(supply)
        }
        Clear(..) => {
          self.clears += 1
          if self.window is Some(window) {
            window.touch(0, 2147483647)
          }
          self.cursor.clear()
        }
      }
    }
    if !self.project(app, scroll~, snapshots~) {
      ok = false
    }
  }
  if self.patches.is_empty() && self.branch_dirty {
    ok = self.project(app, scroll~, snapshots~)
  }
  // A rejected source cannot roll back native input. Leave the published
  // rows intact for that failed tick, but keep any unprojected viewport
  // work pending, including a blur of an off-screen retained control.
  // A successful source projection already consumed the scroll in slide.
  if self.window is Some(window) &&
    (
      !window.departing_focus(snapshots).is_empty() ||
      window.pending_scroll ||
      window.picture.changed ||
      window.viewport != self.available ||
      window.width != app.width ||
      window.scale != app.scale ||
      self.rows
      .iter()
      .any(row => {
        window.positions.get(row.key) is Some(i) &&
        (i < window.start || i >= window.limit) &&
        !row.bound.val.native_edit(snapshots.get(row.tag)).focused
      })
    ) {
    if ok {
      ok = (
          (
            window.scale == app.scale &&
            window.font_height == window.indexed_height &&
            !window.picture.changed
          ) ||
          window.index_items(None, app.scale, scroll)
        ) &&
        self.slide(app, window, snapshots)
    } else {
      self.retry = true
    }
  }
  // Document input is consumed once, independently of source validation.
  // Retry its effects even without geometry work (same-size picture,
  // press or palette). Native snapshots already displayed on the control
  // need projection only in the focus and viewport cases above.
  if !ok &&
    (document_input.val || self.patches.length() > 1 || self.write_queued) {
    self.retry = true
  }
  if ok && self.window is Some(window) {
    window.picture.changed = false
  }
  self.patches.clear()
  self.branch_dirty = false
  self.write_queued = false
  app.rt.batch(() => {
    for row in self.rows {
      ignore(row.resolve(snapshots.get(row.tag), app.base > 0))
    }
  })
  app.scheduler.flush()
  if preview.val && !self.navigation.preview(app, self.rows) {
    return false
  }
  ok
}

///|
/// Show or remove one conditional editor after the list. Its key must be
/// distinct from all list keys. Membership is checked at the next flush.
pub fn App::editor_branch(self : App, item : EditorItem?) -> Bool {
  guard !self.busy && !self.stopped && self.editors is Some(list) else {
    return false
  }
  list.branch = item.map(list.supplier())
  list.branch_dirty = true
  true
}

///|
fn valid_items(items : Array[EditorSupply]) -> Bool {
  let keys : Map[Int32, Bool] = Map([])
  for supply in items {
    let item = supply.item
    guard item.key > 0 &&
      !keys.contains(item.key) &&
      item.text.length() <= MAX_UNITS else {
      return false
    }
    keys[item.key] = true
  }
  true
}

///|
fn EditorList::project(
  self : EditorList,
  app : App,
  scroll~ : Bool = false,
  snapshots~ : Map[Int32, Editing] = {},
) -> Bool {
  let items = if self.branch is Some(_) {
    self.cursor.copy()
  } else {
    self.cursor
  }
  if self.branch is Some(item) {
    items.push(item)
  }
  if self.window is Some(window) {
    if self.branch_dirty {
      window.touch(self.cursor.length(), items.length())
    }
    if window.picture.changed && window.positions.get(1) is Some(i) {
      window.touch(i, i + 1)
    }
    guard window.index_items(Some(items), app.scale, scroll) else {
      self.refused += 1
      return false
    }
    // Each accepted batch can end the slot, even if another batch adds
    // the same key before submission. Retain the confirmed frame for retry.
    if !window.positions.contains(1) {
      window.picture.clear()
    }
    guard self.slide(app, window, snapshots) else { return false }
    window.picture.changed = false
    return true
  }
  guard items.length() <= MAX_ROWS && valid_items(items) else {
    self.refused += 1
    return false
  }
  self.reconcile(app, items)
}

///|
/// Validate the whole batch before allocating, updating or disposing any
/// row. Retain children by key even when a splice deletes and reinserts a
/// key, or the batch passes through a transient duplicate.
fn EditorList::reconcile(
  self : EditorList,
  app : App,
  items : Array[EditorSupply],
) -> Bool {
  let existing : Map[Int32, EditorRow] = Map([])
  for row in self.rows {
    if row.owner.is_alive() {
      existing[row.key] = row
    }
  }
  let next : Array[EditorRow] = []
  let fresh : Array[EditorRow] = []
  let mut installed = false
  defer (if !installed {
    for row in fresh {
      row.owner.dispose()
    }
  })
  for supply in items {
    let item = supply.item
    let style = match self.window {
      None =>
        @layout.block_style()
        .with_height(@layout.px(48.0))
        .with_flex_shrink(0.0)
      Some(window) => window.style(item.key)
    }
    if existing.get(item.key) is Some(row) {
      if self.window is Some(_) && app.tree.style(row.node) != Some(style) {
        guard app.tree.set_style(row.node, style) else { return false }
        app.dirty = true
      }
      next.push(row)
      existing.remove(item.key)
    } else {
      guard self.mount_row(app, item, style) is Some(row) else { return false }
      next.push(row)
      fresh.push(row)
    }
  }
  if next.map(r => r.tag) != self.rows.map(r => r.tag) || self.window is Some(_) {
    let nodes = match self.window {
      None => next.map(r => r.node)
      Some(window) => {
        guard window.children(app, next) is Some(nodes) else { return false }
        nodes
      }
    }
    guard app.tree.children(app.nodes[0]) == nodes ||
      app.tree.set_children(app.nodes[0], nodes) else {
      return false
    }
    self.rows = next
    app.dirty = app.dirty ||
      self.window is None ||
      app.tree.is_dirty(app.nodes[0])
  }
  installed = true
  for _, row in existing {
    row.owner.dispose()
    self.frames.remove(row.tag)
  }
  for i, row in next {
    row.refresh(items[i])
  }
  true
}

///|
/// Read the last consumed snapshot by business key. Keep its generation,
/// incarnation tag and native version together for a later write.
pub fn App::editor_snapshot(
  self : App,
  key : Int32,
) -> (Int32, Int32, Editing)? {
  guard !self.stopped && !self.busy && self.editors is Some(list) else {
    return None
  }
  for row in list.rows {
    if row.key == key {
      return Some((self.generation, row.tag, row.bound.val))
    }
  }
  None
}

///|
/// Queue a text and UTF-16 selection update for this incarnation. The last
/// valid write wins over a list refresh in the same tick. Acceptance does
/// not guarantee application: composition delays the write, and a newer
/// native revision, replacement host or unmount invalidates it.
pub fn App::write_editor(
  self : App,
  generation : Int32,
  tag : Int32,
  version : Int32,
  text : String,
  start : Int32,
  end : Int32,
) -> Bool {
  guard !self.stopped &&
    !self.busy &&
    generation == self.generation &&
    self.editors is Some(list) else {
    return false
  }
  for row in list.rows {
    if row.tag == tag {
      let current = row.bound.val
      let update : Editing = {
        ..current,
        text,
        start,
        end,
        marked_start: -1,
        marked_end: -1,
      }
      guard version == current.version && update.valid() else { return false }
      row.pending = Some(update)
      list.write_queued = true
      return true
    }
  }
  false
}

///|
fn EditorRow::refresh(self : EditorRow, supply : EditorSupply) -> Unit {
  if self.input != supply.item.text {
    self.input = supply.item.text
    self.refresh_basis = Some(supply.basis)
  }
}

///|
/// Focus used to choose the next sparse window and input used to resolve
/// the edit must refer to the same revision, including a scroll in this tick.
fn Editing::native_edit(self : Editing, snapshot : Editing?) -> Editing {
  if snapshot is Some(edit) && edit.version > self.version {
    edit
  } else {
    self
  }
}

///|
fn Editing::refreshed(self : Editing, text : String) -> Editing {
  {
    ..self,
    text,
    start: self.start.min(text.length()),
    end: self.end.min(text.length()),
    marked_start: -1,
    marked_end: -1,
  }
}

///|
/// Resolve once per incarnation. A native snapshot always includes the
/// composition ranges. Ending composition advances its version even if the
/// spelling stays unchanged, so revalidate the retained update before use.
fn EditorRow::resolve(
  self : EditorRow,
  snapshot : Editing?,
  attached : Bool,
) -> Editing {
  let current = self.value.peek()
  guard self.refresh_basis is Some(_) ||
    snapshot is Some(_) ||
    self.pending is Some(_) else {
    return current
  }
  let native = current.native_edit(snapshot)
  if attached && native.version > current.version {
    self.shown = Some(native)
  }
  if self.pending is None &&
    self.refresh_basis == Some(current.version) &&
    self.input != current.text {
    self.pending = Some(current.refreshed(self.input))
  }
  self.refresh_basis = None
  let next = match self.pending {
    Some(update) if update.version == native.version =>
      if native.marked_start >= 0 {
        native
      } else {
        self.pending = None
        update
      }
    _ => {
      self.pending = None
      native
    }
  }
  if next != current {
    self.value.set(next)
  }
  next
}

///|
fn EditorList::flush(
  self : EditorList,
  app : App,
  measure : &@layout.TextMeasurer,
  submit : (Bytes) -> Bool,
  copied : () -> Int32,
) -> Bool {
  // An idle tick must not walk the rows or rebuild the order. A rejected
  // batch still needs a retry even when layout has consumed every patch.
  if !app.dirty &&
    !self.retry &&
    !self.branch_dirty &&
    !self.write_queued &&
    self.events.is_empty() &&
    self.patches.is_empty() &&
    app.scheduler.pending_count() == 0 {
    return true
  }
  guard self.consume(app) else { return false }
  let counts = app.counts
  if app.dirty {
    let result = app.tree.compute(
      if self.toolbar is Some(toolbar) {
        toolbar.page
      } else {
        app.nodes[0]
      },
      app.width,
      app.height,
      measure,
      scale_factor=app.scale,
    )
    counts.solves += 1
    counts.hits += result.stats.layout_cache_hits
    counts.misses += result.stats.visited_nodes
    for patch in result.patches {
      if patch is Remove(node_id~, ..) && !app.tree.is_alive(node_id) {
        continue
      }
      if patch is Upsert(node_id~, user_tag=0UL, ..) &&
        self.toolbar is Some(toolbar) &&
        toolbar.contains(node_id) {
        continue
      }
      if patch is Upsert(node_id~, user_tag=0UL, ..) &&
        self.window is Some(window) &&
        (window.gaps.contains(node_id) || window.picture.node == Some(node_id)) {
        continue
      }
      guard patch is Upsert(node_id~, user_tag~, frame~) &&
        (
          (user_tag == 0UL && node_id == app.nodes[0]) ||
          self.rows
          .iter()
          .any(row => row.node == node_id && row.tag.to_uint64() == user_tag)
        ) else {
        return false
      }
      self.frames[user_tag.to_int()] = {
        rect: frame.rect(),
        content: frame.content_size(),
      }
    }
    // Layout rounds the rect but retains logical content_size. Align the
    // scroll extent with the absolute end edge, including density changes
    // that do not emit a new root patch.
    if self.window is Some(_) {
      guard app.tree.committed_frame(app.nodes[0]) is Some(root) else {
        return false
      }
      let content = root.content_size()
      self.frames[0] = {
        rect: root.rect(),
        content: @layout.Size::new(
          editor_pixels(content.width(), app.scale) / app.scale,
          editor_pixels(content.height(), app.scale) / app.scale,
        ),
      }
    }
    // Only the scroll container lives in window coordinates. Its children
    // keep their unscrolled content coordinates, even after a refused frame.
    let box = self.frames[0]
    self.frames[0] = {
      ..box,
      rect: @layout.Rect::new(
        self.origin.x(),
        self.origin.y() +
        (if self.toolbar is Some(_) { box.rect.y() } else { 0 }),
        box.rect.width(),
        box.rect.height(),
      ),
    }
    app.dirty = false
  }
  let order = self.order()
  let commands : Array[EditorCommand] = []
  if app.base == 0 || order != self.confirmed {
    commands.push(Order(order))
  }
  // Android retains physical pixels. A scale change can leave logical
  // rectangles and offset identical while changing every physical edge.
  let rescale = self.shown_scale != app.scale
  let header = if self.toolbar is Some(toolbar) {
    guard toolbar.frame(app, self.origin) is Some(frame) else {
      if app.component.rich is Some(_) {
        app.dirty = true
        ignore(app.tree.invalidate_text_measurement(toolbar.title))
      }
      return false
    }
    Some(frame)
  } else {
    None
  }
  if header != self.shown_toolbar || (rescale && header is Some(_)) {
    commands.push(Toolbar(header))
  }
  if self.window is Some(window) {
    let picture = window.picture.frame(app, order)
    if picture != window.picture.shown || (rescale && picture is Some(_)) {
      commands.push(Illustration(picture))
    }
  }
  let nav = self.navigation
  let presented = nav.shown(app)
  if nav.wanted is Some(frame) && nav.wanted != presented {
    commands.push(
      Navigation(
        frame,
        if presented is None {
          Some(nav.detail.unwrap().text)
        } else {
          None
        },
      ),
    )
  }
  for tag, box in self.frames {
    if rescale || self.shown.get(tag) != Some(box) {
      commands.push(Box(tag, box))
    }
  }
  for row in self.rows {
    if row.shown != Some(row.bound.val) {
      commands.push(Value(row.tag, row.bound.val))
    }
  }
  if self.window is Some(window) &&
    (app.base == 0 || rescale || window.reported != window.offset) {
    commands.push(Window(app.sequence, window.offset))
  }
  self.retry = false
  if commands.is_empty() {
    return true
  }
  let bytes = editor_frame(app.generation, app.base, commands)
  counts.commands += commands.length()
  counts.bytes += bytes.length()
  nav.before = presented
  self.before = self.confirmed
  self.before_toolbar = self.shown_toolbar is Some(_)
  guard app.submit_frame(bytes, submit, copied) else {
    self.retry = true
    return false
  }
  for pair in self.confirmed {
    if !self.frames.contains(pair.1) {
      self.shown.remove(pair.1)
    }
  }
  self.confirmed = order
  self.shown_scale = app.scale
  if self.window is Some(window) {
    if !order.iter().any(pair => pair.0 == 1) {
      window.picture.pending = 0
    }
    if self.events.is_empty() && app.copied == 0 {
      window.departing.clear()
    } else {
      // In-process callbacks are queued now. Native copies reach enqueue
      // after flush returns. Neither may resurrect a released control.
      for key, old in window.departing {
        window.departing[key] = { ..old, detached: true, }
      }
    }
  }
  for command in commands {
    match command {
      Box(tag, box) => {
        self.shown[tag] = box
        counts.boxes += 1
      }
      Value(tag, edit) =>
        for row in self.rows {
          if row.tag == tag {
            row.shown = Some(edit)
          }
        }
      Navigation(frame, _) => nav.confirm(frame)
      Illustration(next) => {
        let picture = self.window.unwrap().picture
        if next is Some(frame) &&
          frame.tag != 0 &&
          (
            rescale ||
            picture.shown.map(old => PictureFrame::{
              ..old,
              token: frame.token,
            }) !=
            next
          ) {
          counts.boxes += 1
        }
        picture.shown = next
      }
      Toolbar(next) => {
        if next is Some(frame) &&
          (
            rescale ||
            self.shown_toolbar.map(old => ToolbarFrame::{
              ..old,
              flags: frame.flags,
              paragraph: frame.paragraph,
              permille: frame.permille,
            }) !=
            next
          ) {
          counts.boxes += 3
        }
        self.shown_toolbar = next
      }
      Window(_, offset) => self.window.unwrap().reported = offset
      Order(_) => ()
    }
  }
  app.base += 1
  true
}

///|
/// Per-row diagnostics are indexed by current business order, not host order.
/// The same counters are available through the existing C stat entry.
fn EditorList::stat(self : EditorList, app : App, field : Int32) -> Int32 {
  match field {
    57 | 58 => self.navigation.stat(app, field)
    _ if field >= 48 && field <= 54 => self.navigation.stat(app, field)
    55 => self.parent.id().index()
    56 => self.parent.id().gen()
    43 => app.counts.actions
    44 => app.counts.background_reads
    45 => app.counts.press_reads
    17 => self.mounts
    18 => self.batches
    19 => self.reorders
    20 => self.source.patch_channel().subscriber_count()
    21 => self.rows.length()
    22 => self.patches.length()
    23 => if self.retry { 1 } else { 0 }
    24 => self.splices
    25 => self.sets
    26 => self.replaces
    27 => self.clears
    28 => self.refused
    29 => self.disposals.val
    30 =>
      if self.parent.is_alive() && app.rt.is_scope_empty(self.parent.id()) {
        1
      } else {
        0
      }
    31 => self.frames.length()
    32 => self.shown.length()
    33 => self.rows.filter(r => r.pending is Some(_)).length()
    _ if field < 1000 && self.window is Some(window) => window.stat(field)
    _ if field >= 1000 => {
      let index = (field - 1000) / 512
      guard index < self.rows.length() else { return -1 }
      let row = self.rows[index]
      let edit = row.bound.val
      match (field - 1000) % 512 {
        0 => row.key
        1 => row.tag
        2 => row.owner.id().index()
        3 => row.owner.id().gen()
        4 => row.node.index()
        5 => row.node.generation()
        6 => edit.version
        7 => edit.start
        8 => edit.end
        9 => edit.marked_start
        10 => edit.marked_end
        11 => if edit.focused { 1 } else { 0 }
        12 => edit.text.length()
        offset if offset >= 13 && offset < 13 + edit.text.length() =>
          edit.text[offset - 13].to_int()
        _ => -1
      }
    }
    _ => -1
  }
}
