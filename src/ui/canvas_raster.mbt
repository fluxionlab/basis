///|
/// Persistent RGBA8 software backing store for deterministic `@locus` wire v1
/// rendering and single damage-union incremental vs full-repaint pixel verification (`D-04`).
priv struct SoftwareCanvasBacking {
  width : Int32
  height : Int32
  scale : Double
  pixels : Array[Byte]
}

///|
/// Maximum physical backing dimension per axis (aligned with C11 `BASIS_UI_CANVAS_MAX_DIM_PX` / `DEF-06`).
const CANVAS_MAX_DIM_PX : Int32 = 16384

///|
fn sanitize_canvas_scale(scale : Double) -> Double {
  if is_finite_f64(scale) && scale > 0.0 {
    scale
  } else {
    1.0
  }
}

///|
fn compute_canvas_backing_dim_px(logical : Double, scale : Double) -> Int32 {
  if !is_finite_f64(logical) || logical <= 0.0 {
    return 1
  }
  let raw = (logical * scale).round()
  if !is_finite_f64(raw) || raw >= CANVAS_MAX_DIM_PX.to_double() {
    return CANVAS_MAX_DIM_PX
  }
  if raw <= 1.0 {
    return 1
  }
  raw.to_int().max(1).min(CANVAS_MAX_DIM_PX)
}

///|
fn SoftwareCanvasBacking::new(
  logical_width : Double,
  logical_height : Double,
  scale : Double,
) -> SoftwareCanvasBacking {
  let s = sanitize_canvas_scale(scale)
  let pw = compute_canvas_backing_dim_px(logical_width, s)
  let ph = compute_canvas_backing_dim_px(logical_height, s)
  { width: pw, height: ph, scale: s, pixels: Array::make(pw * ph * 4, b'\x00') }
}

///|
fn SoftwareCanvasBacking::width(self : SoftwareCanvasBacking) -> Int32 {
  self.width
}

///|
fn SoftwareCanvasBacking::height(self : SoftwareCanvasBacking) -> Int32 {
  self.height
}

///|
fn SoftwareCanvasBacking::scale(self : SoftwareCanvasBacking) -> Double {
  self.scale
}

///|
fn SoftwareCanvasBacking::clear_all(self : SoftwareCanvasBacking) -> Unit {
  for i = 0; i < self.pixels.length(); i = i + 1 {
    self.pixels[i] = b'\x00'
  }
}

///|
fn SoftwareCanvasBacking::clear_rect_px(
  self : SoftwareCanvasBacking,
  x0 : Int32,
  y0 : Int32,
  x1 : Int32,
  y1 : Int32,
) -> Unit {
  let cx0 = x0.max(0).min(self.width)
  let cy0 = y0.max(0).min(self.height)
  let cx1 = x1.max(0).min(self.width)
  let cy1 = y1.max(0).min(self.height)
  for y = cy0; y < cy1; y = y + 1 {
    let row_base = y * self.width * 4
    for x = cx0; x < cx1; x = x + 1 {
      let idx = row_base + x * 4
      self.pixels[idx] = b'\x00'
      self.pixels[idx + 1] = b'\x00'
      self.pixels[idx + 2] = b'\x00'
      self.pixels[idx + 3] = b'\x00'
    }
  }
}

///|
/// Reads the packed RGBA8 color (`0xRRGGBBAA`) at physical pixel `(px, py)`.
/// Returns `0U` if out of bounds.
fn SoftwareCanvasBacking::pixel_rgba(
  self : SoftwareCanvasBacking,
  px : Int32,
  py : Int32,
) -> UInt32 {
  if px < 0 || px >= self.width || py < 0 || py >= self.height {
    return 0U
  }
  let idx = (py * self.width + px) * 4
  let r = self.pixels[idx].to_int().reinterpret_as_uint()
  let g = self.pixels[idx + 1].to_int().reinterpret_as_uint()
  let b = self.pixels[idx + 2].to_int().reinterpret_as_uint()
  let a = self.pixels[idx + 3].to_int().reinterpret_as_uint()
  (r << 24) | (g << 16) | (b << 8) | a
}

///|
/// Samples the packed RGBA8 color (`0xRRGGBBAA`) at logical coordinates `(lx, ly)`.
fn SoftwareCanvasBacking::sample_logical_rgba(
  self : SoftwareCanvasBacking,
  lx : Double,
  ly : Double,
) -> UInt32 {
  if !is_finite_f64(lx) || !is_finite_f64(ly) {
    return 0U
  }
  let fx = (lx * self.scale).floor()
  let fy = (ly * self.scale).floor()
  if !is_finite_f64(fx) ||
    !is_finite_f64(fy) ||
    fx < 0.0 ||
    fx >= self.width.to_double() ||
    fy < 0.0 ||
    fy >= self.height.to_double() {
    return 0U
  }
  self.pixel_rgba(fx.to_int(), fy.to_int())
}

///|
/// Counts the number of mismatched RGBA pixels between two backing stores.
fn SoftwareCanvasBacking::diff_pixel_count(
  self : SoftwareCanvasBacking,
  other : SoftwareCanvasBacking,
) -> Int32 {
  if self.width != other.width || self.height != other.height {
    return (self.width * self.height).max(other.width * other.height)
  }
  let mut diffs = 0
  let total = self.width * self.height
  for p = 0; p < total; p = p + 1 {
    let idx = p * 4
    if self.pixels[idx] != other.pixels[idx] ||
      self.pixels[idx + 1] != other.pixels[idx + 1] ||
      self.pixels[idx + 2] != other.pixels[idx + 2] ||
      self.pixels[idx + 3] != other.pixels[idx + 3] {
      diffs = diffs + 1
    }
  }
  diffs
}

///|
fn raster_clamp_u8_double(v : Double) -> Int32 {
  if !is_finite_f64(v) || v <= 0.0 {
    0
  } else if v >= 1.0 {
    255
  } else {
    (v * 255.0 + 0.5).floor().to_int().max(0).min(255)
  }
}

///|
/// Deterministic Porter-Duff source-over compositing on straight RGBA8 bytes.
fn SoftwareCanvasBacking::blend_pixel(
  self : SoftwareCanvasBacking,
  px : Int32,
  py : Int32,
  sr : Int32,
  sg : Int32,
  sb : Int32,
  sa : Int32,
) -> Unit {
  if sa <= 0 || px < 0 || px >= self.width || py < 0 || py >= self.height {
    return
  }
  let idx = (py * self.width + px) * 4
  if sa >= 255 {
    self.pixels[idx] = sr.to_byte()
    self.pixels[idx + 1] = sg.to_byte()
    self.pixels[idx + 2] = sb.to_byte()
    self.pixels[idx + 3] = b'\xff'
    return
  }
  let dr = self.pixels[idx].to_int()
  let dg = self.pixels[idx + 1].to_int()
  let db = self.pixels[idx + 2].to_int()
  let da = self.pixels[idx + 3].to_int()
  let inv_sa = 255 - sa
  let out_a_255 = sa * 255 + da * inv_sa
  let out_a = (out_a_255 + 127) / 255
  if out_a <= 0 {
    self.pixels[idx] = b'\x00'
    self.pixels[idx + 1] = b'\x00'
    self.pixels[idx + 2] = b'\x00'
    self.pixels[idx + 3] = b'\x00'
    return
  }
  let out_r = ((sr * sa * 255 + dr * da * inv_sa) + out_a_255 / 2) / out_a_255
  let out_g = ((sg * sa * 255 + dg * da * inv_sa) + out_a_255 / 2) / out_a_255
  let out_b = ((sb * sa * 255 + db * da * inv_sa) + out_a_255 / 2) / out_a_255
  self.pixels[idx] = out_r.max(0).min(255).to_byte()
  self.pixels[idx + 1] = out_g.max(0).min(255).to_byte()
  self.pixels[idx + 2] = out_b.max(0).min(255).to_byte()
  self.pixels[idx + 3] = out_a.max(0).min(255).to_byte()
}

///|
fn pixel_in_damage_union(
  dmg_rects : Array[(Int32, Int32, Int32, Int32)],
  px : Int32,
  py : Int32,
) -> Bool {
  for r in dmg_rects {
    if px >= r.0 && px < r.2 && py >= r.1 && py < r.3 {
      return true
    }
  }
  false
}

///|
fn SoftwareCanvasBacking::blend_pixel_in_damage(
  self : SoftwareCanvasBacking,
  px : Int32,
  py : Int32,
  dmg_rects : Array[(Int32, Int32, Int32, Int32)],
  sr : Int32,
  sg : Int32,
  sb : Int32,
  sa : Int32,
) -> Unit {
  if dmg_rects.length() > 1 && !pixel_in_damage_union(dmg_rects, px, py) {
    return
  }
  self.blend_pixel(px, py, sr, sg, sb, sa)
}

///|
fn SoftwareCanvasBacking::fill_rect_px(
  self : SoftwareCanvasBacking,
  x0 : Int32,
  y0 : Int32,
  x1 : Int32,
  y1 : Int32,
  clip_x0 : Int32,
  clip_y0 : Int32,
  clip_x1 : Int32,
  clip_y1 : Int32,
  dmg_rects : Array[(Int32, Int32, Int32, Int32)],
  sr : Int32,
  sg : Int32,
  sb : Int32,
  sa : Int32,
) -> Unit {
  if sa <= 0 {
    return
  }
  let rx0 = x0.max(clip_x0).max(0)
  let ry0 = y0.max(clip_y0).max(0)
  let rx1 = x1.min(clip_x1).min(self.width)
  let ry1 = y1.min(clip_y1).min(self.height)
  if rx0 >= rx1 || ry0 >= ry1 {
    return
  }
  for y = ry0; y < ry1; y = y + 1 {
    for x = rx0; x < rx1; x = x + 1 {
      self.blend_pixel_in_damage(x, y, dmg_rects, sr, sg, sb, sa)
    }
  }
}

///|
fn extract_solid_rgba(
  paint : @locus.Paint,
  opacity : Double,
) -> (Int32, Int32, Int32, Int32)? {
  match paint {
    @locus.Paint::Solid(c) =>
      Some(
        (
          raster_clamp_u8_double(c.r()),
          raster_clamp_u8_double(c.g()),
          raster_clamp_u8_double(c.b()),
          raster_clamp_u8_double(c.a() * opacity),
        ),
      )
    @locus.Paint::LinearGradient(g) => {
      let stops = g.stops()
      if stops.is_empty() {
        None
      } else {
        let c = stops[0].color()
        Some(
          (
            raster_clamp_u8_double(c.r()),
            raster_clamp_u8_double(c.g()),
            raster_clamp_u8_double(c.b()),
            raster_clamp_u8_double(c.a() * opacity),
          ),
        )
      }
    }
    @locus.Paint::RadialGradient(g) => {
      let stops = g.stops()
      if stops.is_empty() {
        None
      } else {
        let c = stops[0].color()
        Some(
          (
            raster_clamp_u8_double(c.r()),
            raster_clamp_u8_double(c.g()),
            raster_clamp_u8_double(c.b()),
            raster_clamp_u8_double(c.a() * opacity),
          ),
        )
      }
    }
    @locus.Paint::None => None
  }
}

///|
fn transform_rect_bounds(
  t : @locus.Transform2D,
  r : @locus.Rect,
) -> (Double, Double, Double, Double) {
  let x0 = r.x()
  let y0 = r.y()
  let x1 = x0 + r.width()
  let y1 = y0 + r.height()
  let p0 = t.transform_point(@locus.Vec2::new(x0, y0))
  let p1 = t.transform_point(@locus.Vec2::new(x1, y0))
  let p2 = t.transform_point(@locus.Vec2::new(x0, y1))
  let p3 = t.transform_point(@locus.Vec2::new(x1, y1))
  let min_x = p0.x().min(p1.x()).min(p2.x()).min(p3.x())
  let min_y = p0.y().min(p1.y()).min(p2.y()).min(p3.y())
  let max_x = p0.x().max(p1.x()).max(p2.x()).max(p3.x())
  let max_y = p0.y().max(p1.y()).max(p2.y()).max(p3.y())
  (min_x, min_y, max_x, max_y)
}

///|
fn point_in_rounded_rect(
  px : Double,
  py : Double,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  tl : Double,
  tr : Double,
  br : Double,
  bl : Double,
) -> Bool {
  if px < x0 || px > x1 || py < y0 || py > y1 {
    return false
  }
  if tl > 0.0 && px < x0 + tl && py < y0 + tl {
    let dx = px - (x0 + tl)
    let dy = py - (y0 + tl)
    return dx * dx + dy * dy <= tl * tl
  }
  if tr > 0.0 && px > x1 - tr && py < y0 + tr {
    let dx = px - (x1 - tr)
    let dy = py - (y0 + tr)
    return dx * dx + dy * dy <= tr * tr
  }
  if br > 0.0 && px > x1 - br && py > y1 - br {
    let dx = px - (x1 - br)
    let dy = py - (y1 - br)
    return dx * dx + dy * dy <= br * br
  }
  if bl > 0.0 && px < x0 + bl && py > y1 - bl {
    let dx = px - (x0 + bl)
    let dy = py - (y1 - bl)
    return dx * dx + dy * dy <= bl * bl
  }
  true
}

///|
priv struct RasterImage {
  width : Int32
  height : Int32
  pixels : Bytes
}

///|
/// Replays a decoded `@locus.DisplayFrame` onto this persistent backing store
/// using a single damage-union clip + clear + replay pass (`D-04`).
/// When `pool` is provided, exercises Party 4 `begin_draw_flight`/`end_draw_flight`
/// for every `DrawTextRun(shaped_text > 0)`.
fn SoftwareCanvasBacking::apply_display_frame(
  self : SoftwareCanvasBacking,
  frame : @locus.DisplayFrame,
  full_redraw~ : Bool = false,
  pool? : FourPartyTextPool,
  images? : Map[Int32, RasterImage],
) -> Unit {
  if full_redraw {
    self.clear_all()
  }
  let dmg_count = frame.damage_rect_count()
  if dmg_count == 0 {
    return
  }
  let dmg_rects : Array[(Int32, Int32, Int32, Int32)] = []
  let mut bbox_x0 = self.width
  let mut bbox_y0 = self.height
  let mut bbox_x1 = 0
  let mut bbox_y1 = 0
  for i = 0; i < dmg_count; i = i + 1 {
    match frame.damage_rect_at(i) {
      Some(dr) => {
        let rx0 = (dr.x() * self.scale).floor().to_int().max(0).min(self.width)
        let ry0 = (dr.y() * self.scale)
          .floor()
          .to_int()
          .max(0)
          .min(self.height)
        let rx1 = ((dr.x() + dr.width()) * self.scale)
          .ceil()
          .to_int()
          .max(0)
          .min(self.width)
        let ry1 = ((dr.y() + dr.height()) * self.scale)
          .ceil()
          .to_int()
          .max(0)
          .min(self.height)
        if rx0 < rx1 && ry0 < ry1 {
          dmg_rects.push((rx0, ry0, rx1, ry1))
          if rx0 < bbox_x0 {
            bbox_x0 = rx0
          }
          if ry0 < bbox_y0 {
            bbox_y0 = ry0
          }
          if rx1 > bbox_x1 {
            bbox_x1 = rx1
          }
          if ry1 > bbox_y1 {
            bbox_y1 = ry1
          }
        }
      }
      None => ()
    }
  }
  if dmg_rects.is_empty() || bbox_x0 >= bbox_x1 || bbox_y0 >= bbox_y1 {
    return
  }
  // Clear ONLY the exact set union of physical damage rects (never wiping bounding-box holes).
  for r in dmg_rects {
    self.clear_rect_px(r.0, r.1, r.2, r.3)
  }
  if !frame.has_ops() {
    return
  }
  let transform_stack : Array[@locus.Transform2D] = [
    @locus.Transform2D::identity(),
  ]
  let clip_stack : Array[(Int32, Int32, Int32, Int32)] = [
    (bbox_x0, bbox_y0, bbox_x1, bbox_y1),
  ]
  let opacity_stack : Array[Double] = [1.0]
  let ops = frame.ops()
  for op in ops {
    let cur_t = transform_stack[transform_stack.length() - 1]
    let (cx0, cy0, cx1, cy1) = clip_stack[clip_stack.length() - 1]
    let cur_opacity = opacity_stack[opacity_stack.length() - 1]
    match op {
      @locus.RenderOp::PushTransform(t) => transform_stack.push(cur_t.mul(t))
      @locus.RenderOp::PopTransform =>
        if transform_stack.length() > 1 {
          ignore(transform_stack.pop())
        }
      @locus.RenderOp::PushClipRect(r) => {
        let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, r)
        let ix0 = (rx0 * self.scale).floor().to_int().max(cx0)
        let iy0 = (ry0 * self.scale).floor().to_int().max(cy0)
        let ix1 = (rx1 * self.scale).ceil().to_int().min(cx1)
        let iy1 = (ry1 * self.scale).ceil().to_int().min(cy1)
        clip_stack.push((ix0, iy0, ix1, iy1))
      }
      @locus.RenderOp::PushClipRoundedRect(rr) => {
        let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, rr.rect())
        let ix0 = (rx0 * self.scale).floor().to_int().max(cx0)
        let iy0 = (ry0 * self.scale).floor().to_int().max(cy0)
        let ix1 = (rx1 * self.scale).ceil().to_int().min(cx1)
        let iy1 = (ry1 * self.scale).ceil().to_int().min(cy1)
        clip_stack.push((ix0, iy0, ix1, iy1))
      }
      @locus.RenderOp::PushClipPath(_) => clip_stack.push((cx0, cy0, cx1, cy1))
      @locus.RenderOp::PopClip =>
        if clip_stack.length() > 1 {
          ignore(clip_stack.pop())
        }
      @locus.RenderOp::PushOpacityLayer(opacity~, ..) =>
        opacity_stack.push(cur_opacity * sanitize_opacity(opacity))
      @locus.RenderOp::PopOpacityLayer =>
        if opacity_stack.length() > 1 {
          ignore(opacity_stack.pop())
        }
      @locus.RenderOp::DrawRectFill(r, paint) =>
        match extract_solid_rgba(paint, cur_opacity) {
          Some((sr, sg, sb, sa)) => {
            let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, r)
            let px0 = (rx0 * self.scale).round().to_int()
            let py0 = (ry0 * self.scale).round().to_int()
            let px1 = (rx1 * self.scale).round().to_int()
            let py1 = (ry1 * self.scale).round().to_int()
            self.fill_rect_px(
              px0, py0, px1, py1, cx0, cy0, cx1, cy1, dmg_rects, sr, sg, sb, sa,
            )
          }
          None => ()
        }
      @locus.RenderOp::DrawRectStroke(r, stroke) =>
        match extract_solid_rgba(stroke.paint(), cur_opacity) {
          Some((sr, sg, sb, sa)) => {
            let sw = (stroke.width() * self.scale).round().to_int().max(1)
            let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, r)
            let px0 = (rx0 * self.scale).round().to_int()
            let py0 = (ry0 * self.scale).round().to_int()
            let px1 = (rx1 * self.scale).round().to_int()
            let py1 = (ry1 * self.scale).round().to_int()
            self.fill_rect_px(
              px0,
              py0,
              px1,
              (py0 + sw).min(py1),
              cx0,
              cy0,
              cx1,
              cy1,
              dmg_rects,
              sr,
              sg,
              sb,
              sa,
            )
            self.fill_rect_px(
              px0,
              (py1 - sw).max(py0 + sw),
              px1,
              py1,
              cx0,
              cy0,
              cx1,
              cy1,
              dmg_rects,
              sr,
              sg,
              sb,
              sa,
            )
            self.fill_rect_px(
              px0,
              py0 + sw,
              (px0 + sw).min(px1),
              (py1 - sw).max(py0 + sw),
              cx0,
              cy0,
              cx1,
              cy1,
              dmg_rects,
              sr,
              sg,
              sb,
              sa,
            )
            self.fill_rect_px(
              (px1 - sw).max(px0 + sw),
              py0 + sw,
              px1,
              (py1 - sw).max(py0 + sw),
              cx0,
              cy0,
              cx1,
              cy1,
              dmg_rects,
              sr,
              sg,
              sb,
              sa,
            )
          }
          None => ()
        }
      @locus.RenderOp::DrawRoundedRectFill(rr, paint) =>
        match extract_solid_rgba(paint, cur_opacity) {
          Some((sr, sg, sb, sa)) => {
            let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, rr.rect())
            let fx0 = rx0 * self.scale
            let fy0 = ry0 * self.scale
            let fx1 = rx1 * self.scale
            let fy1 = ry1 * self.scale
            let radii = rr.radii()
            let tl = radii.top_left().x().min(radii.top_left().y()) * self.scale
            let tr = radii.top_right().x().min(radii.top_right().y()) *
              self.scale
            let br = radii.bottom_right().x().min(radii.bottom_right().y()) *
              self.scale
            let bl = radii.bottom_left().x().min(radii.bottom_left().y()) *
              self.scale
            let bx0 = fx0.round().to_int().max(cx0).max(0)
            let by0 = fy0.round().to_int().max(cy0).max(0)
            let bx1 = fx1.round().to_int().min(cx1).min(self.width)
            let by1 = fy1.round().to_int().min(cy1).min(self.height)
            for y = by0; y < by1; y = y + 1 {
              let py = y.to_double() + 0.5
              for x = bx0; x < bx1; x = x + 1 {
                let px = x.to_double() + 0.5
                if point_in_rounded_rect(
                    px, py, fx0, fy0, fx1, fy1, tl, tr, br, bl,
                  ) {
                  self.blend_pixel_in_damage(x, y, dmg_rects, sr, sg, sb, sa)
                }
              }
            }
          }
          None => ()
        }
      @locus.RenderOp::DrawRoundedRectStroke(rr, stroke) =>
        match extract_solid_rgba(stroke.paint(), cur_opacity) {
          Some((sr, sg, sb, sa)) => {
            let sw = (stroke.width() * self.scale).max(1.0)
            let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, rr.rect())
            let fx0 = rx0 * self.scale
            let fy0 = ry0 * self.scale
            let fx1 = rx1 * self.scale
            let fy1 = ry1 * self.scale
            let radii = rr.radii()
            let tl = radii.top_left().x().min(radii.top_left().y()) * self.scale
            let tr = radii.top_right().x().min(radii.top_right().y()) *
              self.scale
            let br = radii.bottom_right().x().min(radii.bottom_right().y()) *
              self.scale
            let bl = radii.bottom_left().x().min(radii.bottom_left().y()) *
              self.scale
            let ix0 = fx0 + sw
            let iy0 = fy0 + sw
            let ix1 = fx1 - sw
            let iy1 = fy1 - sw
            let has_inner = ix0 < ix1 && iy0 < iy1
            let itl = (tl - sw).max(0.0)
            let itr = (tr - sw).max(0.0)
            let ibr = (br - sw).max(0.0)
            let ibl = (bl - sw).max(0.0)
            let bx0 = fx0.round().to_int().max(cx0).max(0)
            let by0 = fy0.round().to_int().max(cy0).max(0)
            let bx1 = fx1.round().to_int().min(cx1).min(self.width)
            let by1 = fy1.round().to_int().min(cy1).min(self.height)
            for y = by0; y < by1; y = y + 1 {
              let py = y.to_double() + 0.5
              for x = bx0; x < bx1; x = x + 1 {
                let px = x.to_double() + 0.5
                if point_in_rounded_rect(
                    px, py, fx0, fy0, fx1, fy1, tl, tr, br, bl,
                  ) {
                  let in_inner = has_inner &&
                    point_in_rounded_rect(
                      px, py, ix0, iy0, ix1, iy1, itl, itr, ibr, ibl,
                    )
                  if !in_inner {
                    self.blend_pixel_in_damage(x, y, dmg_rects, sr, sg, sb, sa)
                  }
                }
              }
            }
          }
          None => ()
        }
      @locus.RenderOp::DrawTextRun(shaped_text~, bounds~, style~, ..) => {
        let tid = shaped_text.to_raw()
        let mut flight_ok = true
        if tid > 0 {
          match pool {
            Some(p) => flight_ok = p.begin_draw_flight(tid)
            None => ()
          }
        }
        let col = style.color()
        let sr = raster_clamp_u8_double(col.r())
        let sg = raster_clamp_u8_double(col.g())
        let sb = raster_clamp_u8_double(col.b())
        let sa = raster_clamp_u8_double(col.a() * cur_opacity)
        let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, bounds)
        let px0 = (rx0 * self.scale).round().to_int()
        let py0 = (ry0 * self.scale).round().to_int()
        let px1 = (rx1 * self.scale).round().to_int()
        let py1 = (ry1 * self.scale).round().to_int()
        self.fill_rect_px(
          px0, py0, px1, py1, cx0, cy0, cx1, cy1, dmg_rects, sr, sg, sb, sa,
        )
        if tid > 0 && flight_ok {
          match pool {
            Some(p) => ignore(p.end_draw_flight(tid))
            None => ()
          }
        }
      }
      @locus.RenderOp::DrawPathFill(path, paint) =>
        match extract_solid_rgba(paint, cur_opacity) {
          Some((sr, sg, sb, sa)) => {
            let b = path.bounds()
            let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, b)
            let px0 = (rx0 * self.scale).round().to_int()
            let py0 = (ry0 * self.scale).round().to_int()
            let px1 = (rx1 * self.scale).round().to_int()
            let py1 = (ry1 * self.scale).round().to_int()
            self.fill_rect_px(
              px0, py0, px1, py1, cx0, cy0, cx1, cy1, dmg_rects, sr, sg, sb, sa,
            )
          }
          None => ()
        }
      @locus.RenderOp::DrawPathStroke(path, stroke) =>
        match extract_solid_rgba(stroke.paint(), cur_opacity) {
          Some((sr, sg, sb, sa)) => {
            let b = path.bounds()
            let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, b)
            let px0 = (rx0 * self.scale).round().to_int()
            let py0 = (ry0 * self.scale).round().to_int()
            let px1 = (rx1 * self.scale).round().to_int()
            let py1 = (ry1 * self.scale).round().to_int()
            self.fill_rect_px(
              px0, py0, px1, py1, cx0, cy0, cx1, cy1, dmg_rects, sr, sg, sb, sa,
            )
          }
          None => ()
        }
      @locus.RenderOp::DrawBoxShadow(_, _) => ()
      @locus.RenderOp::DrawImage(
        image~,
        dest_rect~,
        source_rect~,
        fit~,
        radii~,
      ) => {
        let img_id = image.to_raw()
        let img_opt = match images {
          Some(tbl) if img_id > 0 => tbl.get(img_id)
          _ => None
        }
        match img_opt {
          Some(img) if img.width > 0 &&
            img.height > 0 &&
            img.pixels.length().to_int64() ==
            img.width.to_int64() * img.height.to_int64() * 4L => {
            let iw = img.width.to_double()
            let ih = img.height.to_double()
            let (sx0, sy0, sw, sh) = match source_rect {
              Some(sr) => {
                let x0 = sr.x().max(0.0).min(iw)
                let y0 = sr.y().max(0.0).min(ih)
                let x1 = (sr.x() + sr.width()).max(x0).min(iw)
                let y1 = (sr.y() + sr.height()).max(y0).min(ih)
                (x0, y0, x1 - x0, y1 - y0)
              }
              None => (0.0, 0.0, iw, ih)
            }
            let (rx0, ry0, rx1, ry1) = transform_rect_bounds(cur_t, dest_rect)
            let dx0 = rx0 * self.scale
            let dy0 = ry0 * self.scale
            let dx1 = rx1 * self.scale
            let dy1 = ry1 * self.scale
            let dw = dx1 - dx0
            let dh = dy1 - dy0
            if sw > 0.0 && sh > 0.0 && dw > 0.0 && dh > 0.0 {
              let (draw_x0, draw_y0, draw_w, draw_h) = match fit {
                @locus.ImageFit::Fill => (dx0, dy0, dw, dh)
                @locus.ImageFit::Contain => {
                  let s = (dw / sw).min(dh / sh)
                  let fw = sw * s
                  let fh = sh * s
                  (dx0 + (dw - fw) * 0.5, dy0 + (dh - fh) * 0.5, fw, fh)
                }
                @locus.ImageFit::Cover => {
                  let s = (dw / sw).max(dh / sh)
                  let fw = sw * s
                  let fh = sh * s
                  (dx0 + (dw - fw) * 0.5, dy0 + (dh - fh) * 0.5, fw, fh)
                }
                @locus.ImageFit::ScaleDown => {
                  let log_w = rx1 - rx0
                  let log_h = ry1 - ry0
                  let s_log = (1.0).min((log_w / sw).min(log_h / sh))
                  let fw = sw * s_log * self.scale
                  let fh = sh * s_log * self.scale
                  (dx0 + (dw - fw) * 0.5, dy0 + (dh - fh) * 0.5, fw, fh)
                }
                @locus.ImageFit::None => {
                  let fw = sw * self.scale
                  let fh = sh * self.scale
                  (dx0 + (dw - fw) * 0.5, dy0 + (dh - fh) * 0.5, fw, fh)
                }
              }
              if draw_w > 0.0 && draw_h > 0.0 {
                let tl = radii.top_left().x().min(radii.top_left().y()) *
                  self.scale
                let tr = radii.top_right().x().min(radii.top_right().y()) *
                  self.scale
                let br = radii.bottom_right().x().min(radii.bottom_right().y()) *
                  self.scale
                let bl = radii.bottom_left().x().min(radii.bottom_left().y()) *
                  self.scale
                let has_radii = tl > 0.0 || tr > 0.0 || br > 0.0 || bl > 0.0
                let bx0 = dx0.round().to_int().max(cx0).max(0)
                let by0 = dy0.round().to_int().max(cy0).max(0)
                let bx1 = dx1.round().to_int().min(cx1).min(self.width)
                let by1 = dy1.round().to_int().min(cy1).min(self.height)
                for y = by0; y < by1; y = y + 1 {
                  let py = y.to_double() + 0.5
                  let v = (py - draw_y0) / draw_h
                  if v < 0.0 || v >= 1.0 {
                    continue
                  }
                  let src_y = (sy0 + v * sh)
                    .floor()
                    .to_int()
                    .max(0)
                    .min(img.height - 1)
                  let row_off = src_y * img.width * 4
                  for x = bx0; x < bx1; x = x + 1 {
                    let px = x.to_double() + 0.5
                    let u = (px - draw_x0) / draw_w
                    if u < 0.0 || u >= 1.0 {
                      continue
                    }
                    if has_radii &&
                      !point_in_rounded_rect(
                        px, py, dx0, dy0, dx1, dy1, tl, tr, br, bl,
                      ) {
                      continue
                    }
                    let src_x = (sx0 + u * sw)
                      .floor()
                      .to_int()
                      .max(0)
                      .min(img.width - 1)
                    let p_off = row_off + src_x * 4
                    let sr = img.pixels[p_off].to_int()
                    let sg = img.pixels[p_off + 1].to_int()
                    let sb = img.pixels[p_off + 2].to_int()
                    let sa_raw = img.pixels[p_off + 3].to_int()
                    let sa = if cur_opacity >= 1.0 {
                      sa_raw
                    } else {
                      raster_clamp_u8_double(
                        sa_raw.to_double() / 255.0 * cur_opacity,
                      )
                    }
                    self.blend_pixel_in_damage(x, y, dmg_rects, sr, sg, sb, sa)
                  }
                }
              }
            }
          }
          _ => ()
        }
      }
    }
  }
}

///|
/// Decodes an 8-byte aligned `@locus` wire v1 payload and replays it onto this backing store.
fn SoftwareCanvasBacking::apply_wire(
  self : SoftwareCanvasBacking,
  wire_bytes : Bytes,
  full_redraw~ : Bool = false,
  pool? : FourPartyTextPool,
  images? : Map[Int32, RasterImage],
) -> Bool {
  if wire_bytes.length() == 0 {
    if full_redraw {
      self.clear_all()
    }
    return true
  }
  match @locus.decode_frame(wire_bytes) {
    Ok(df) => {
      self.apply_display_frame(df, full_redraw~, pool?, images?)
      true
    }
    Err(_) => false
  }
}

///|
/// Renders a fresh full-viewport reference backing store directly from `scene`
/// (read-only `build_display_list`, without mutating `scene` damage state)
/// for bit-exact 0-error comparison against incremental dirty-union replay (`D-04`).
fn render_canvas_full_reference(
  scene : @locus.SceneGraph,
  logical_width : Double,
  logical_height : Double,
  scale : Double,
  pool? : FourPartyTextPool,
  images? : Map[Int32, RasterImage],
) -> SoftwareCanvasBacking {
  let backing = SoftwareCanvasBacking::new(logical_width, logical_height, scale)
  let viewport = @locus.Rect::new(0.0, 0.0, logical_width, logical_height)
  let config = @locus.DisplayListConfig::with_pixel_snap(scale)
  let df = @locus.build_display_list(scene, [viewport], config~)
  backing.apply_display_frame(df, full_redraw=true, pool?, images?)
  backing
}
