///|
const BOARD_TAG : Int32 = 65539

///|
/// One reusable node per tool. Hidden tools are outside hit testing and
/// drawing. The order array is also the undo stack.
priv struct Board {
  scene : @locus.SceneGraph
  router : @locus.PointerRouter
  encoder : @locus.WireEncoder
  nodes : Array[@locus.SceneNodeId]
  order : Array[Int32]
  boxes : Array[@locus.Rect]
  pointers : Map[Int32, @locus.Vec2]
  offsets : Map[Int32, @locus.Vec2]
  mut frame : @layout.Rect
  mut lost : Bool
  mut calls : Int32
}

///|
let board_initial : Array[@locus.Rect] = [
  @locus.Rect::new(8, 16, 240, 128),
  @locus.Rect::new(40, 48, 48, 48),
  @locus.Rect::new(64, 64, 48, 48),
]

///|
fn Board::new(rt : @delta.Runtime) -> Board {
  let scene = @locus.scene_graph(rt)
  let colors = [0x808080FFU, 0xFF000080U, 0x0000FF80U]
  let nodes = Array::makei(3, i => {
    scene.create_node(
      visual=chart_box(colors[i], pass=i == 0),
      rect=board_initial[i],
      visible=false,
    )
  })
  {
    scene,
    nodes,
    router: @locus.pointer_router(rt),
    encoder: @locus.wire_encoder(),
    pointers: {},
    offsets: {},
    order: [],
    boxes: board_initial.copy(),
    lost: false,
    calls: 0,
    frame: @layout.Rect::zero(),
  }
}

///|
fn Board::action(self : Board, kind : Int32) -> Bool {
  match kind {
    5..<=7 => {
      let tool = kind - 5
      if !self.order.contains(tool) {
        self.order.push(tool)
        self.boxes[tool] = board_initial[tool]
      }
    }
    8 => if self.order.last() is Some(tool) { return self.erase(tool) }
    9 => self.lost = true
    _ => return false
  }
  true
}

///|
fn Board::erase(self : Board, tool : Int32) -> Bool {
  // A pending erase must not retarget a captured move.
  for id, _ in self.pointers {
    if self.router.captured_node(id) == Some(self.nodes[tool]) {
      return false
    }
  }
  guard self.order.search(tool) is Some(i) else { return false }
  ignore(self.order.remove(i))
  true
}

///|
fn Board::adjust(
  self : Board,
  i : Int32,
  kind : Int32,
  x : Double,
  y : Double,
) -> Bool {
  guard (i == 1 || i == 2) &&
    self.order.contains(i) &&
    self.scene.visible(self.nodes[i]) == Some(true) else {
    return false
  }
  if kind == 11 {
    return x == 0 && y == 0 && self.erase(i)
  }
  guard (x.abs() == 8 && y == 0) || (x == 0 && y.abs() == 8) else {
    return false
  }
  self.place(i, self.boxes[i].x() + x, self.boxes[i].y() + y)
  true
}

///|
fn Board::place(self : Board, i : Int32, x : Double, y : Double) -> Unit {
  self.boxes[i] = @locus.Rect::new(
    x.round().max(0).min(208),
    y.round().max(0).min(112),
    48,
    48,
  )
}

///|
/// Install only during submission. Save the displayed geometry for rollback
/// if the host rejects the entire batch, including either sibling's update.
fn Board::stage(self : Board) -> () -> Unit {
  let graph = self.scene
  let undo : Array[() -> Unit] = []
  for i, node in self.nodes {
    let old = graph.rect(node).unwrap()
    let visible = graph.visible(node).unwrap()
    let z = graph.z_index(node).unwrap()
    let next = self.order.search(i)
    let box = self.boxes[i]
    if visible != (next is Some(_)) ||
      (next is Some(_) && (old != box || next != Some(z))) {
      undo.push(() => {
        ignore(graph.set_rect(node, old))
        ignore(graph.set_z_index(node, z))
        ignore(graph.set_visible(node, visible))
      })
      if next is Some(layer) {
        ignore(graph.set_rect(node, box))
        ignore(graph.set_z_index(node, layer))
      }
      ignore(graph.set_visible(node, next is Some(_)))
    }
  }
  () => {
    for rollback in undo {
      rollback()
    }
  }
}

///|
fn Board::route(
  self : Board,
  id : Int32,
  kind : @locus.PointerEventKind,
  pos : @locus.Vec2,
) -> Int32 {
  let router = self.router
  let scene = self.scene
  let held = router.captured_node(id)
  let result = router.dispatch(
    scene,
    @locus.PointerInput::new(kind, pos, pointer_id=id),
  )
  self.pointers[id] = pos
  self.calls += 1
  let mut consumed = held is Some(_)
  match kind {
    Down =>
      if result.target() is Some(node) &&
        self.nodes.search(node) is Some(i) &&
        i > 0 {
        let r = scene.rect(node).unwrap()
        consumed = router.set_pointer_capture(id, node)
        self.offsets[id] = @locus.Vec2::new(pos.x() - r.x(), pos.y() - r.y())
      }
    Move =>
      if held is Some(node) &&
        self.nodes.search(node) is Some(i) &&
        self.order.contains(i) {
        let offset = self.offsets[id]
        self.place(i, pos.x() - offset.x(), pos.y() - offset.y())
      }
    Up | Cancel => {
      guard finish_contact(router, scene, id, self.pointers) else { return -1 }
      self.offsets.remove(id)
    }
    _ => ()
  }
  (if consumed { 1 } else { 0 }) |
  (if router.captured_node(id) is Some(_) { 2 } else { 0 })
}

///|
fn Board::cancel_all(self : Board) -> Bool {
  for id in self.pointers.keys().to_array() {
    guard self.route(id, Cancel, self.pointers[id]) >= 0 else { return false }
  }
  self.offsets.is_empty() &&
  self.router.diagnostics().active_pointers == 0 &&
  self.router.diagnostics().active_captures == 0
}

///|
fn Board::dispose(self : Board) -> Bool {
  let empty = self.cancel_all()
  self.router.dispose()
  self.scene.dispose()
  let retired = self.scene.drain_retired_shaped_texts()
  empty &&
  retired.is_empty() &&
  self.router.diagnostics().is_strictly_clean() &&
  self.scene.diagnostics().is_strictly_clean()
}
