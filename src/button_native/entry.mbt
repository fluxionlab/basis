///|
#borrow(text)
extern "C" fn shape(text : String, size : Double) -> Int32 = "basis_shape"

///|
extern "C" fn metric(field : Int32) -> Double = "basis_metric"

///|
extern "C" fn retire(id : Int32) -> Unit = "basis_retire"

///|
#borrow(frame)
extern "C" fn submit(frame : Bytes, length : Int32) -> Int32 = "basis_submit"

///|
priv struct NativeMeasure {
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
  let id = shape(text, style.font_size())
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
let current : Ref[@app.App?] = Ref(None)

///|
#export_name("basis_mount")
pub fn mount(
  generation : Int32,
  width : Double,
  height : Double,
  scale : Double,
) -> Int32 {
  guard current.val is None else { return 0 }
  current.val = @app.mount(@app.counter, generation, width, height, scale)
  if current.val is Some(_) {
    1
  } else {
    0
  }
}

///|
#borrow(event)
#export_name("basis_enqueue")
pub fn enqueue(event : Bytes, length : Int32) -> Int32 {
  guard current.val is Some(app) else { return 0 }
  if length == event.length() && app.enqueue(event) {
    1
  } else {
    0
  }
}

///|
#export_name("basis_flush")
pub fn flush() -> Int32 {
  guard current.val is Some(app) else { return 0 }
  let measure = NativeMeasure::{ failed: false, }
  if app.flush(measure, bytes => {
      !measure.failed && submit(bytes, bytes.length()) == 1
    }) {
    1
  } else {
    0
  }
}

///|
#export_name("basis_dispose")
pub fn dispose() -> Int32 {
  guard current.val is Some(app) else { return 0 }
  current.val = None
  if app.dispose(NativeMeasure::{ failed: false, }) {
    1
  } else {
    0
  }
}

///|
#export_name("basis_stat")
pub fn stat(field : Int32) -> Int32 {
  guard current.val is Some(app) else { return -1 }
  app.stat(field)
}
