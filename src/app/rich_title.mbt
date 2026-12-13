///|
/// One contiguous run in a single-line title. Offsets are UTF-16 code
/// units. Sizes are logical points before the system font scale.
pub(all) struct TitleRun {
  start : Int32
  end : Int32
  size : Int32
  bold : Bool
}

///|
/// Immutable style descriptors. Compact byte fields are expanded to
/// Int32 in the synchronous measurement adapter, never borrowed by a view.
pub struct RichTitle {
  priv text : String
  priv runs : Bytes
}

///|
/// Up to 32 runs covering 1..255 units exactly, with sizes 1..255.
/// Reject gaps, overlaps and boundaries inside a surrogate pair.
pub fn RichTitle::new(text : String, runs : Array[TitleRun]) -> RichTitle? {
  guard text.length() <= 255 &&
    !runs.is_empty() &&
    runs.length() <= 32 &&
    !text.contains("\n") &&
    !text.contains("\r") else {
    return None
  }
  let buf = @buffer.Buffer()
  let mut next = 0
  for run in runs {
    guard run.start == next &&
      run.end > next &&
      run.end <= text.length() &&
      run.size > 0 &&
      run.size <= 255 &&
      !(text[next] >= 0xDC00 && text[next] <= 0xDFFF) else {
      return None
    }
    let _ = buf
      ..write_byte(next.to_byte())
      ..write_byte(run.end.to_byte())
      ..write_byte(run.size.to_byte())
      ..write_byte(if run.bold { 1 } else { 0 })
    next = run.end
  }
  guard next == text.length() else { return None }
  Some({ text, runs: buf.to_bytes(), })
}

///|
/// Synchronous measurement metadata for an editor root. Its only layout
/// text is the title. Native edit controls lay out their own text.
pub fn App::title_runs(self : App) -> Bytes {
  guard self.editors is Some(list) && list.toolbar is Some(_) else {
    return b""
  }
  match self.component.rich {
    Some(title) => title.runs
    None => b""
  }
}

///|
pub fn article(rt : @delta.Runtime) -> Column {
  let title = RichTitle::new("A中文🙂", [
    { start: 0, end: 1, size: 16, bold: false, },
    { start: 1, end: 3, size: 18, bold: true, },
    { start: 3, end: 5, size: 16, bold: false, },
  ]).unwrap()
  let page = adaptive(rt)..document_toolbar(title~, () => ())
  page.preview_detail = true
  page
}

///|
fn title_style(permille : Int32) -> @layout.TextStyle {
  @layout.TextStyle::new(font_size=16.0 * permille.to_double() / 1000.0)
}

///|
fn create_title(
  app : App,
  owner : @delta.OwnerScope,
  permille : Int32,
) -> @layout.LayoutNodeId {
  let style = @layout.block_style().with_flex_grow(1)
  match app.component.rich {
    None => app.tree.create_node(owner~, style~)
    Some(title) =>
      app.tree.create_text_node(
        title.text,
        owner~,
        style=style.with_flex_basis(@layout.px(0)),
        text_style=title_style(permille),
      )
  }
}

///|
/// Dispose the text node against the previous pool. Invalidating alone
/// retains the adopted handle until the next compute in the *new* pool.
fn Toolbar::replace_title(self : Toolbar, app : App) -> Bool {
  guard app.component.rich is Some(_) else { return true }
  let previous = self.title
  let next = create_title(app, self.owner, self.permille)
  guard app.tree.set_children(self.bar, [next, self.preview]) &&
    app.tree.remove_node(previous) else {
    return false
  }
  self.title = next
  true
}
