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
  tag : Int32
  owner : @delta.OwnerScope
  node : @layout.LayoutNodeId
  value : @delta.Atom[Editing]
  bound : Ref[Editing]
  mut shown : Editing?
}

///|
priv struct EditorList {
  source : @delta.RxList[EditorItem]
  patches : Array[Array[@delta.ListPatch[EditorItem]]]
  events : Array[EditorEvent]
  mut rows : Array[EditorRow]
  mut confirmed : Array[(Int32, Int32)]
  mut before : Array[(Int32, Int32)]
  frames : Map[Int32, EditorBox]
  shown : Map[Int32, EditorBox]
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
) -> EditorRow? {
  guard self.mounts < 2147483647 &&
    app.rt.try_create_child_scope(owner=app.owner) is Some(owner) else {
    return None
  }
  let tag = self.mounts + 1
  let style = @layout.block_style()
    .with_height(@layout.px(48.0))
    .with_flex_shrink(0.0)
  let node = app.tree.create_node(owner~, style~, user_tag=tag.to_uint64())
  guard app.tree.is_alive(node) else {
    owner.dispose()
    return None
  }
  let edit : Editing = {
    text: item.text,
    version: 0,
    start: 0,
    end: 0,
    marked_start: -1,
    marked_end: -1,
    focused: false,
  }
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
  self.mounts = tag
  Some({ key: item.key, tag, owner, node, value, bound, shown: None, })
}

///|
fn EditorList::attach(self : EditorList, app : App) -> Bool {
  guard self.source.is_alive() &&
    !self.source.is_readonly() &&
    physical_equal(self.source.runtime(), app.rt) &&
    self.source.peek_length() <= MAX_ROWS else {
    return false
  }
  let items = self.source.peek_array()
  let keys : Map[Int32, Bool] = Map([])
  for item in items {
    guard item.key > 0 &&
      !keys.contains(item.key) &&
      item.text.length() <= MAX_UNITS else {
      return false
    }
    keys[item.key] = true
  }
  let root = app.tree.create_node(
    owner=app.owner,
    style=editor_style(app.width, app.height),
  )
  guard app.tree.is_alive(root) else { return false }
  app.nodes.push(root)
  for item in items {
    guard self.mount_row(app, item) is Some(row) else { return false }
    self.rows.push(row)
  }
  guard app.tree.set_children(root, self.rows.map(r => r.node)) else {
    return false
  }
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
  let tag = match event {
    Snapshot(tag, _) => tag
    Move(tag, to) => {
      guard to >= 0 && to < source.length() else { return false }
      tag
    }
  }
  guard source.iter().any(pair => pair.1 == tag) else { return false }
  if deferred {
    app.copied -= 1
  }
  app.sequence += 1
  self.events.push(event)
  true
}

///|
fn EditorList::consume(self : EditorList, app : App) -> Bool {
  app.rt.batch(() => {
    for event in self.events {
      match event {
        Move(tag, to) =>
          for i in 0..<self.source.peek_length() {
            if self.source.peek_at(i) is Some(item) &&
              self.rows.iter().any(r => r.key == item.key && r.tag == tag) &&
              to < self.source.peek_length() {
              self.source.reposition(i, to)
              break
            }
          }
        Snapshot(tag, edit) =>
          for row in self.rows {
            if row.tag == tag && edit.version > row.value.peek().version {
              // The native control already owns this edit, independently
              // of any pending reorder or geometry confirmation.
              if app.base > 0 {
                row.shown = Some(edit)
              }
              row.value.set(edit)
            }
          }
      }
    }
  })
  self.events.clear()
  app.scheduler.flush()
  for batch in self.patches {
    self.batches += 1
    let keys = self.rows.map(r => r.key)
    for patch in batch {
      match patch {
        Reorder(info) => {
          self.reorders += 1
          info.apply_to_array(keys)
        }
        _ => return false
      }
    }
    let existing : Map[Int32, EditorRow] = Map([])
    for row in self.rows {
      existing[row.key] = row
    }
    let next = keys.map(key => existing[key])
    if keys != self.rows.map(r => r.key) {
      guard app.tree.set_children(app.nodes[0], next.map(r => r.node)) else {
        return false
      }
      self.rows = next
      app.dirty = true
    }
  }
  self.patches.clear()
  true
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
    self.events.is_empty() &&
    self.patches.is_empty() &&
    app.scheduler.pending_count() == 0 {
    return true
  }
  guard self.consume(app) else { return false }
  let counts = app.counts
  if app.dirty {
    let result = app.tree.compute(
      app.nodes[0],
      app.width,
      app.height,
      measure,
      scale_factor=app.scale,
    )
    counts.solves += 1
    counts.hits += result.stats.layout_cache_hits
    counts.misses += result.stats.visited_nodes
    for patch in result.patches {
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
    app.dirty = false
  }
  let order = self.order()
  let commands : Array[EditorCommand] = []
  if app.base == 0 || order != self.confirmed {
    commands.push(Order(order))
  }
  for tag, box in self.frames {
    if self.shown.get(tag) != Some(box) {
      commands.push(Box(tag, box))
    }
  }
  for row in self.rows {
    if row.shown != Some(row.bound.val) {
      commands.push(Value(row.tag, row.bound.val))
    }
  }
  self.retry = false
  if commands.is_empty() {
    return true
  }
  let bytes = editor_frame(app.generation, app.base, commands)
  counts.commands += commands.length()
  counts.bytes += bytes.length()
  self.before = self.confirmed
  guard app.submit_frame(bytes, submit, copied) else {
    self.retry = true
    return false
  }
  self.confirmed = order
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
      Order(_) => ()
    }
  }
  app.base += 1
  true
}

///|
/// Per-row diagnostics are indexed by current business order, not host order.
/// The same counters are available through the existing C stat entry.
fn EditorList::stat(self : EditorList, field : Int32) -> Int32 {
  match field {
    17 => self.mounts
    18 => self.batches
    19 => self.reorders
    20 => self.source.patch_channel().subscriber_count()
    21 => self.rows.length()
    22 => self.patches.length()
    23 => if self.retry { 1 } else { 0 }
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
