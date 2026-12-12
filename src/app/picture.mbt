///|
/// The decoded pixels never cross the wire. A zero token represents a
/// placeholder. A zero tag keeps the business image without a mounted view.
#derive(Eq)
priv struct PictureFrame {
  tag : Int32
  token : Int32
  y : Double
  width : Double
  height : Double
}

///|
priv struct Picture {
  mut request : Int32
  mut pending : Int32
  mut wanted : PictureFrame?
  mut shown : PictureFrame?
  mut node : @layout.LayoutNodeId?
  mut changed : Bool
}

///|
fn Picture::new() -> Picture {
  {
    request: 0,
    pending: 0,
    wanted: None,
    shown: None,
    node: None,
    changed: false,
  }
}

///|
fn Picture::placeholder() -> PictureFrame {
  { tag: 0, token: 0, y: 0, width: 80, height: 40, }
}

///|
/// Reserve at enqueue, so two completions cannot both claim the same
/// pending request, even when they arrive before the next UI tick.
fn Picture::accept(self : Picture, event : EditorEvent) -> Bool {
  let next = match event {
    Request(_, request) if request > self.request => {
      self.request = request
      self.pending = request
      Picture::placeholder()
    }
    Decoded(_, request, width, height) if request == self.pending => {
      self.pending = 0
      if width == 0 {
        Picture::placeholder()
      } else {
        PictureFrame::{
          tag: 0,
          token: request,
          y: 0,
          width: width.to_double(),
          height: height.to_double(),
        }
      }
    }
    _ => return false
  }
  self.changed = self.changed ||
    self.wanted.map(p => (p.width, p.height)) != Some((next.width, next.height))
  self.wanted = Some(next)
  true
}

///|
fn Picture::reset(self : Picture) -> Unit {
  self.request = 0
  self.pending = 0
  self.shown = None
  if self.wanted is Some(_) {
    self.wanted = Some(Picture::placeholder())
    self.changed = true
  }
}

///|
fn Picture::extra(self : Picture, key : Int32, scale : Double) -> Double {
  if key == 1 && self.wanted is Some(image) {
    image.height.max(1.0 / scale)
  } else {
    0
  }
}

///|
fn Picture::frame(
  self : Picture,
  app : App,
  order : Array[(Int32, Int32)],
) -> PictureFrame? {
  guard self.wanted is Some(image) else { return None }
  for pair in order {
    if pair.0 == 1 {
      let rect = app.tree.committed_frame(self.node.unwrap()).unwrap().rect()
      return Some({
        tag: pair.1,
        token: image.token,
        y: rect.y(),
        width: rect.width(),
        height: rect.height(),
      })
    }
  }
  Some(image)
}

///|
/// Discard the logical slot, leaving the last confirmed frame intact until
/// the host accepts removal. The header can leave without removing row 1.
fn Picture::clear(self : Picture) -> Unit {
  self.changed = self.wanted is Some(_)
  self.wanted = None
  self.pending = 0
  self.node = None
}
