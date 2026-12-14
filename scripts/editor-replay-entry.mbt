///|
/// Test-only export compiled alongside the final application entry. Install
/// a different initial list for just the next open, or change a mounted
/// application's source through the same business writes as the memory test.
let editor_mode : Ref[Int32] = Ref(0)

///|
#export_name("basis_editor_fixture")
pub fn editor_fixture(instance : Int32, action : Int32) -> Int32 {
  // Negative row counts select the narrow-width variant of W2.
  if instance == 0 && ((action >= 0 && action <= 3) ||
      action == 5 || action == 6 || action == 7 || action == 32 || action == 1000 || action == 10000 ||
      action == -32 || action == -1000 || action == -10000) {
    editor_mode.val = action
    return 1
  }
  guard instances.get(instance) is Some(app) else { return 0 }
  if @app.editor_fixture_action(app, action) { 1 } else { 0 }
}
