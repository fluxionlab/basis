///|
#borrow(text)
extern "C" fn shape(text : String, size : Double) -> Int32 = "basis_shape"

///|
#borrow(text, runs)
extern "C" fn rich_shape(text : String, size : Double, runs : Bytes) -> Int32 = "basis_rich_shape"

///|
extern "C" fn metric(field : Int32) -> Double = "basis_metric"

///|
extern "C" fn retire(id : Int32) -> Unit = "basis_retire"

///|
extern "C" fn canvas_hold(change : Int32) -> Unit = "basis_canvas_hold"

///|
#borrow(frame)
extern "C" fn submit(frame : Bytes, length : Int32) -> Int32 = "basis_submit"

///|
extern "C" fn copied() -> Int32 = "basis_copied"

///|
priv struct NativeMeasure {
  runs : Bytes
  mut failed : Bool
}

///|
impl @layout.TextMeasurer for NativeMeasure with fn measure(
  self,
  text,
  style,
  _,
  _,
) {
  // The counter is a single, unwrapped line. Metrics are read synchronously
  // from the same host call before any other paragraph can be requested.
  let id = if self.runs.length() == 0 {
    shape(text, style.font_size())
  } else {
    rich_shape(text, style.font_size(), self.runs)
  }
  if id <= 0 {
    self.failed = true
  }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(metric(0), metric(1)),
    first_baseline=metric(2),
    last_baseline=metric(2),
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(
      if id > 0 {
        id.to_uint64()
      } else {
        0UL
      },
    ),
  )
}

///|
impl @layout.TextMeasurer for NativeMeasure with fn release(_, id) {
  retire(id.to_u64().to_int())
}

///|
// Stable instance IDs route calls. The per-host generation on the wire
// changes on replacement and cannot be used to select another application.
let instances : Map[Int32, @app.App] = Map([])

///|
#export_name("basis_mount")
pub fn mount(
  generation : Int32,
  width : Double,
  height : Double,
  scale : Double,
) -> Int32 {
  guard !instances.contains(generation) &&
    @app.mount(@app.counter, generation, width, height, scale) is Some(app) else { return 0 }
  instances[generation] = app
  1
}

///|
#borrow(event)
#export_name("basis_enqueue")
pub fn enqueue(instance : Int32, event : Bytes, length : Int32, deferred : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  if length == event.length() && (deferred == 0 || deferred == 1) && app.enqueue(event, from_submit=deferred == 1) {
    1
  } else {
    0
  }
}

///|
#export_name("basis_flush")
pub fn flush(instance : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  let measure = NativeMeasure::{ runs: app.title_runs(), failed: false, }
  if app.flush(
      measure,
      bytes => !measure.failed && submit(bytes, bytes.length()) == 1,
      copied~,
      canvas_lease=canvas_hold,
    ) {
    1
  } else {
    0
  }
}

///|
#export_name("basis_dispose")
pub fn dispose(instance : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  instances.remove(instance)
  if app.dispose(
      NativeMeasure::{ runs: app.title_runs(), failed: false, },
      canvas_lease=canvas_hold,
    ) {
    1
  } else {
    0
  }
}

///|
#export_name("basis_stat")
pub fn stat(instance : Int32, field : Int32) -> Int32 {
  guard instances.get(instance) is Some(app) else { return -1 }
  app.stat(field)
}

///|
#export_name("basis_resize")
pub fn resize(instance : Int32, width : Double, height : Double, scale : Double) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  if app.resize(width, height, scale) { 1 } else { 0 }
}

///|
#export_name("basis_reconnect")
pub fn reconnect(
  instance : Int32,
  generation : Int32,
  width : Double,
  height : Double,
  scale : Double,
) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  if app.reconnect(
      NativeMeasure::{ runs: app.title_runs(), failed: false, },
      generation,
      width,
      height,
      scale,
      canvas_lease=canvas_hold,
    ) {
    1
  } else {
    0
  }
}

///|
#export_name("basis_editor_resize")
pub fn editor_resize(
  instance : Int32, width : Double, height : Double, scale : Double,
  left : Double, top : Double, right : Double, bottom : Double, keyboard : Double,
) -> Int32 {
  guard instances.get(instance) is Some(app) else { return 0 }
  if app.editor_viewport(width, height, scale, left, top, right, bottom, keyboard) { 1 } else { 0 }
}

///|
#export_name("basis_canvas_input")
pub fn canvas_input(
  instance : Int32,
  generation : Int32,
  tag : Int32,
  pointer : Int32,
  kind : Int32,
  x : Double,
  y : Double,
) -> Int32 {
  guard instances.get(instance) is Some(app) else { return -1 }
  app.canvas_input(generation, tag, pointer, kind, x, y)
}
