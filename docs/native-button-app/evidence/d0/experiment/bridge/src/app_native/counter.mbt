///|
/// Throwaway ABI fixture. Sends layout output to an observer, not to Views.
#borrow(text)
extern "C" fn ask_c(text : String) -> Int32 = "check_measure"

///|
#borrow(data)
extern "C" fn observe_c(data : Bytes, length : Int32) -> Int32 = "check_candidate"

///|
extern "C" fn retire_c(id : Int32) -> Unit = "check_retire"

///|
priv struct Probe {
  mut calls : Int
}

///|
impl @layout.TextMeasurer for Probe with fn measure(self, text, _, _, _) {
  self.calls += 1
  let token = ask_c(text)
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(24.0, 18.0),
    first_baseline=14.0, last_baseline=14.0, line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(token.to_uint64()),
  )
}

///|
impl @layout.TextMeasurer for Probe with fn release(_, id) {
  retire_c(id.to_u64().to_int())
}

///|
#borrow(event)
#export_name("review_bridge")
pub fn trial(event : Bytes, len : Int32) -> Int32 {
  if len != 1 || event.length() != len || event[0].to_int() != 1 { return -1 }
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let owner = rt.try_create_child_scope(owner=scope).unwrap()
  let label = owner.with_scope(() => @delta.atom(rt, "1\u0000🦊"))
  let scheduler = @delta.QueueScheduler::new()
  let tree = @layout.LayoutEngine::new(rt)
  let root = tree.create_node(
    owner~,
    style=@layout.flex_column().with_size(@layout.px(320.0), @layout.px(480.0)),
  )
  let node = tree.create_text_node(label.peek(), user_tag=7UL, owner~)
  guard tree.append_child(root, node) else { return -2 }
  guard tree.bind_text(node, scheduler~, () => (label.get(), @layout.TextStyle::default())) else { return -3 }
  let measure = Probe::{ calls: 0 }
  let w = @layout.AvailableSpace::definite(320.0)
  let h = @layout.AvailableSpace::definite(480.0)
  scheduler.flush()
  let (_, mount) = tree.compute_wire(root, w, h, measure)
  guard observe_c(mount, mount.length()) == 1 else { return -4 }
  rt.batch(() => label.set("2\u0000🦊"))
  scheduler.flush()
  let (_, delta) = tree.compute_wire(root, w, h, measure)
  guard observe_c(delta, delta.length()) == 0 else { return -5 }
  let retry = tree.compute(root, 320.0, 480.0, measure)
  guard retry.patches.is_empty() else { return -6 }
  // Replay retained bytes for a pre-apply rejection with no newer changes.
  guard observe_c(delta, delta.length()) == 1 else { return -7 }
  scope.dispose()
  ignore(tree.release_retired_shaped_texts(measure))
  scheduler.flush()
  if rt.diagnostics().is_clean() && tree.diagnostics().is_clean() && scheduler.pending_count() == 0 {
    measure.calls
  } else { -8 }
}
