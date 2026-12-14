///|
/// A column of editors or a read-only label and system action.
pub struct Column {
  priv mut chart : Chart?
  priv mut preview_detail : Bool
  priv mut toolbar : Bool
  priv mut rich : RichTitle?
  priv mut window : ((Int32) -> (Double, Double), Int32, Bool)?
  priv mut editors : @delta.RxList[EditorItem]?
  priv mut read : () -> String
  priv mut press : () -> Unit
}

///|
pub fn column() -> Column {
  {
    chart: None,
    preview_detail: false,
    toolbar: false,
    rich: None,
    window: None,
    editors: None,
    read: () => "",
    press: () => (),
  }
}

///|
pub fn Column::text(self : Column, read : () -> String) -> Unit {
  self.read = read
}

///|
pub fn Column::button(self : Column, press : () -> Unit) -> Unit {
  self.press = press
}

///|
/// Invoked once, inside the mounted component's scope.
pub fn counter(rt : @delta.Runtime) -> Column {
  let count = @delta.atom(rt, 0)
  column()
  ..text(() => count.get().to_string())
  ..button(() => count.update(n => n + 1))
}

///|
/// A second business root. Host code and the widget tree are unchanged.
pub fn pairs(rt : @delta.Runtime) -> Column {
  let count = @delta.atom(rt, 10)
  column()
  ..text(() => count.get().to_string())
  ..button(() => count.update(n => n + 2))
}
