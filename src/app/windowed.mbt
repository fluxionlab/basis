///|
/// Standalone editor sample. Replace the data source and size callback here
/// without changing the native entry, transport or scroll container.
pub fn windowed(rt : @delta.Runtime) -> Column {
  let items = @delta.rx_list(
    rt,
    Array::makei(10000, i => EditorItem::{ key: i + 1, text: "Row \{i + 1}", }),
  )
  column()..windowed_editors(items, key => {
    (320.0, if key % 2 == 1 { 48.0 } else { 48.5 })
  })
}

///|
/// A replaceable document with full-width, native editable rows.
pub fn adaptive(rt : @delta.Runtime) -> Column {
  let items = @delta.rx_list(
    rt,
    Array::makei(32, i => EditorItem::{ key: i + 1, text: "行\{i + 1}·5", }),
  )
  column()..windowed_editors(items, _ => (1, 48), fill_width=true)
}
