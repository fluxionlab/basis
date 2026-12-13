///|
/// The list stays mounted. A preview owns a separate scope from allocation
/// through accepted dismissal. Only the opening frame carries the document
/// excerpt, subsequent frames change the transform of the same view.
#derive(Eq)
priv struct NavigationFrame {
  page : Int32
  drawer : Int32
  transaction : Int32
  progress : Double
}

///|
fn NavigationFrame::top(self : NavigationFrame) -> Int32 {
  if self.drawer > 0 {
    self.drawer
  } else {
    self.page
  }
}

///|
priv struct Detail {
  owner : @delta.OwnerScope
  text : String
}

///|
priv struct Navigation {
  // The detail spans the outer window, including both horizontal insets.
  // A docked keyboard limits sheet height, the safe bottom pads its content.
  mut viewport : (Double, Double)
  mut detail : Detail?
  mut drawer : @delta.OwnerScope?
  mut wanted : NavigationFrame?
  // The last accepted stack survives any number of unconfirmed hosts.
  // A new host may route callbacks only after publishing its own first batch.
  mut confirmed : NavigationFrame?
  mut before : NavigationFrame?
  mut last : Int32
  mut mounts : Int32
  disposals : Ref[Int32]
  mut closes : Int32
}

///|
fn Navigation::new(width : Double, height : Double) -> Navigation {
  {
    viewport: (width, height),
    detail: None,
    drawer: None,
    wanted: None,
    confirmed: None,
    before: None,
    last: 0,
    mounts: 0,
    disposals: Ref(0),
    closes: 0,
  }
}

///|
fn Navigation::shown(self : Navigation, app : App) -> NavigationFrame? {
  if app.base > 0 {
    self.confirmed
  } else {
    None
  }
}

///|
fn Navigation::target(self : Navigation, app : App) -> Int32 {
  self.shown(app).map(f => f.top()).unwrap_or(0)
}

///|
fn Navigation::preview(
  self : Navigation,
  app : App,
  rows : Array[EditorRow],
) -> Bool {
  guard self.detail is None &&
    self.mounts < 2147483647 &&
    app.rt.try_create_child_scope(owner=app.owner) is Some(owner) else {
    return false
  }
  let disposals = self.disposals
  owner.on_cleanup(() => disposals.val += 1)
  // Preview an editing snapshot, never a borrowed native control or row.
  let mut text = app.component.rich.unwrap().text
  for i, row in rows {
    if i == 0 || row.bound.val.focused {
      text = row.bound.val.text
    }
  }
  self.mounts += 1
  self.detail = Some({ owner, text, })
  self.wanted = Some({
    page: self.mounts,
    drawer: 0,
    transaction: 0,
    progress: 0,
  })
  true
}

///|
/// Allocate only on the confirmed, idle detail. A refused push/pop retains
/// its original candidate until accepted or discarded on host replacement.
fn Navigation::open_drawer(self : Navigation, app : App, page : Int32) -> Unit {
  guard self.shown(app) is Some(frame) &&
    frame.page == page &&
    self.wanted == Some(frame) &&
    frame.transaction == 0 &&
    self.drawer is None &&
    self.detail is Some(detail) &&
    self.mounts < 2147483647 &&
    app.rt.try_create_child_scope(owner=detail.owner) is Some(owner) else {
    return
  }
  let disposals = self.disposals
  owner.on_cleanup(() => disposals.val += 1)
  self.drawer = Some(owner)
  self.mounts += 1
  self.wanted = Some({ ..frame, drawer: self.mounts, })
}

///|
/// One monotonic transaction space per host generation. A close under
/// retry remains terminal even while the previous page is still on screen.
fn Navigation::input(self : Navigation, event : EditorEvent) -> Unit {
  guard self.wanted is Some(frame) && frame.page > 0 else { return }
  match event {
    BackStart(page, id) if page == frame.top() &&
      frame.transaction == 0 &&
      id > self.last => {
      self.last = id
      self.wanted = Some({ ..frame, transaction: id, })
    }
    BackProgress(page, id, value) if page == frame.top() &&
      id == frame.transaction =>
      self.wanted = Some({ ..frame, progress: value, })
    BackCancel(page, id) if page == frame.top() && id == frame.transaction =>
      self.wanted = Some({ ..frame, transaction: 0, progress: 0, })
    BackCommit(page, id) if page == frame.top() && id == frame.transaction =>
      self.wanted = if frame.drawer > 0 {
        Some({ ..frame, drawer: 0, transaction: 0, progress: 0, })
      } else {
        Some({ page: 0, drawer: 0, transaction: id, progress: 0, })
      }
    Background => self.wanted = Some({ ..frame, transaction: 0, progress: 0, })
    _ => ()
  }
}

///|
fn Navigation::confirm(self : Navigation, frame : NavigationFrame) -> Unit {
  if frame.drawer == 0 && self.drawer is Some(owner) {
    owner.dispose()
    self.drawer = None
    self.closes += 1
  } else if frame.page == 0 {
    self.detail.unwrap().owner.dispose()
    self.detail = None
    self.closes += 1
    self.wanted = None
  }
  self.confirmed = self.wanted
}

///|
fn Navigation::disconnect(self : Navigation) -> Unit {
  if self.confirmed.map(f => f.drawer).unwrap_or(0) == 0 &&
    self.drawer is Some(owner) {
    owner.dispose()
    self.drawer = None
  }
  if self.confirmed is None && self.detail is Some(detail) {
    detail.owner.dispose()
    self.detail = None
  }
  self.wanted = self.confirmed.map(frame => NavigationFrame::{
    ..frame,
    transaction: 0,
    progress: 0,
  })
  self.before = None
  self.last = 0
}

///|
fn Navigation::stat(self : Navigation, app : App, field : Int32) -> Int32 {
  match field {
    48 => self.mounts
    49 => self.disposals.val
    50 => self.closes
    51 => self.detail.map(d => d.owner.id().index()).unwrap_or(-1)
    52 => self.detail.map(d => d.owner.id().gen()).unwrap_or(-1)
    53 => self.target(app)
    54 => self.shown(app).map(f => f.transaction).unwrap_or(0)
    57 => self.drawer.map(d => d.id().index()).unwrap_or(-1)
    58 => self.drawer.map(d => d.id().gen()).unwrap_or(-1)
    _ => -1
  }
}
