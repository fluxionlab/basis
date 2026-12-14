///|
/// One persistent column. The label and button may be removed independently.
/// A hidden button stays mounted. Its layout tag packs a generation above the
/// two low slot bits. Zero denotes a deleted button and is never routable.
#derive(Eq)
priv struct Topology {
  tag : Int32
  label : Bool
  hidden : Bool
  reverse : Bool
  shared : Bool
}

///|
let initial : Topology = {
  tag: 3,
  label: true,
  hidden: false,
  reverse: false,
  shared: false,
}

///|
fn Topology::flags(self : Topology) -> Int32 {
  (if self.label { 1 } else { 0 }) |
  (if self.hidden { 2 } else { 0 }) |
  (if self.reverse { 4 } else { 0 }) |
  (if self.shared { 8 } else { 0 })
}

///|
fn Topology::decode(self : Topology, tag : Int32, flags : Int32) -> Topology? {
  let next : Topology = {
    tag,
    label: (flags & 1) != 0,
    hidden: (flags & 2) != 0,
    reverse: (flags & 4) != 0,
    shared: (flags & 8) != 0,
  }
  guard next.flags() == flags &&
    next != self &&
    (!next.label || self.label) &&
    (tag == 0 || (self.tag != 0 && tag >= self.tag && (tag & 3) == 3)) &&
    (!next.hidden || tag != 0) &&
    (!(next.shared || next.reverse) || (tag != 0 && next.label)) else {
    return None
  }
  Some(next)
}

///|
fn Topology::routes(self : Topology, event : Event, tag : Int32) -> Bool {
  match event {
    Press | Cancel => self.tag != 0 && !self.hidden && self.tag == tag
    Tint | Caption(_) => self.label
    _ => true
  }
}

///|
fn Topology::change(self : Topology, event : Event) -> Topology {
  match event {
    Rebind if self.tag != 0 && self.tag <= 2147483643 =>
      { ..self, tag: self.tag + 4, }
    Hide if self.tag != 0 => { ..self, hidden: true, }
    Show => { ..self, hidden: false, }
    Reorder if self.tag != 0 && self.label =>
      { ..self, reverse: !self.reverse, }
    RemoveButton =>
      { ..self, tag: 0, hidden: false, reverse: false, shared: false, }
    Share if self.tag != 0 && self.label => { ..self, shared: true, }
    RemoveLabel => { ..self, label: false, reverse: false, shared: false, }
    _ => self
  }
}

///|
fn button_style(hidden : Bool) -> @layout.BoxStyle {
  let style = @layout.block_style().with_size(
    @layout.px(160.0),
    @layout.px(56.0),
  )
  if hidden {
    style.with_display(@layout.Display::None)
  } else {
    style
  }
}

///|
/// Apply the coalesced changes once, also when mounting a replacement tree.
fn Topology::install(
  self : Topology,
  was : Topology,
  tree : @layout.LayoutEngine,
  nodes : Array[@layout.LayoutNodeId],
) -> Bool {
  let button = nodes[2]
  let label = nodes[1]
  if !self.label && was.label && !tree.remove_node(label) {
    return false
  }
  if self.tag == 0 {
    if was.tag != 0 && !tree.remove_node(button) {
      return false
    }
  } else {
    if self.tag != was.tag && !tree.set_user_tag(button, self.tag.to_uint64()) {
      return false
    }
    if self.hidden != was.hidden &&
      !tree.set_style(button, button_style(self.hidden)) {
      return false
    }
    if self.label && self.reverse != was.reverse {
      return tree.set_children(
        nodes[0],
        if self.reverse {
          [button, label]
        } else {
          [label, button]
        },
      )
    }
  }
  true
}
