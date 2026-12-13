///|
/// The list stays mounted. A preview owns a separate scope from allocation
/// through accepted dismissal. Only the opening frame carries the document
/// excerpt, subsequent frames change the transform of the same view.
#derive(Eq)
priv struct NavigationFrame {
  page : Int32
  transaction : Int32
  progress : Double
}

///|
priv struct Detail {
  owner : @delta.OwnerScope
  text : String
}

///|
priv struct Navigation {
  mut detail : Detail?
  mut wanted : NavigationFrame?
  // The last accepted stack survives any number of unconfirmed hosts.
  // A new host may route callbacks only after publishing its own first batch.
  mut confirmed : NavigationFrame?
  mut before : Int32
  mut last : Int32
  mut mounts : Int32
  disposals : Ref[Int32]
  mut closes : Int32
}

///|
fn Navigation::new() -> Navigation {
  {
    detail: None,
    wanted: None,
    confirmed: None,
    before: 0,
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
  self.shown(app).map(f => f.page).unwrap_or(0)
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
  self.wanted = Some({ page: self.mounts, transaction: 0, progress: 0, })
  true
}

///|
/// One monotonic transaction space per host generation. A close under
/// retry remains terminal even while the previous page is still on screen.
fn Navigation::input(self : Navigation, event : EditorEvent) -> Unit {
  guard self.wanted is Some(frame) && frame.page > 0 else { return }
  match event {
    BackStart(page, id) if page == frame.page &&
      frame.transaction == 0 &&
      id > self.last => {
      self.last = id
      self.wanted = Some({ ..frame, transaction: id, })
    }
    BackProgress(page, id, value) if page == frame.page &&
      id == frame.transaction =>
      self.wanted = Some({ ..frame, progress: value, })
    BackCancel(page, id) if page == frame.page && id == frame.transaction =>
      self.wanted = Some({ ..frame, transaction: 0, progress: 0, })
    BackCommit(page, id) if page == frame.page && id == frame.transaction =>
      self.wanted = Some({ page: 0, transaction: id, progress: 0, })
    Background => self.wanted = Some({ ..frame, transaction: 0, progress: 0, })
    _ => ()
  }
}

///|
fn Navigation::confirm(self : Navigation, frame : NavigationFrame) -> Unit {
  if frame.page == 0 {
    self.detail.unwrap().owner.dispose()
    self.detail = None
    self.closes += 1
    self.wanted = None
  }
  self.confirmed = self.wanted
}

///|
fn Navigation::disconnect(self : Navigation) -> Unit {
  if self.confirmed is None && self.detail is Some(detail) {
    detail.owner.dispose()
    self.detail = None
  }
  self.wanted = self.confirmed.map(frame => NavigationFrame::{
    ..frame,
    transaction: 0,
    progress: 0,
  })
  self.before = 0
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
    _ => -1
  }
}
