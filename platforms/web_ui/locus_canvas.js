export const LOCUS_WIRE_MAGIC = 0x5344434c;
export const LOCUS_WIRE_VERSION = 1;
export const LOCUS_WIRE_HEADER_BYTES = 24;
export const LOCUS_WIRE_FLAG_PIXEL_SNAPPED = 1;
export const LOCUS_WIRE_FLAGS_VALID_MASK = 1;
export const LOCUS_WIRE_ALIGNMENT = 8;
export const CANVAS_MAX_DIM_PX = 16384;
export const MAX_LOCUS_SHAPED_TEXT_ID = 2147483647;

export const LocusOp = Object.freeze({
  PushTransform: 1,
  PopTransform: 2,
  PushClipRect: 3,
  PushClipRoundedRect: 4,
  PushClipPath: 5,
  PopClip: 6,
  PushOpacityLayer: 7,
  PopOpacityLayer: 8,
  DrawRectFill: 9,
  DrawRectStroke: 10,
  DrawRoundedRectFill: 11,
  DrawRoundedRectStroke: 12,
  DrawBoxShadow: 13,
  DrawPathFill: 14,
  DrawPathStroke: 15,
  DrawTextRun: 16,
  DrawImage: 17,
});

export const LOCUS_OP_NAMES = Object.freeze({
  1: "PushTransform",
  2: "PopTransform",
  3: "PushClipRect",
  4: "PushClipRoundedRect",
  5: "PushClipPath",
  6: "PopClip",
  7: "PushOpacityLayer",
  8: "PopOpacityLayer",
  9: "DrawRectFill",
  10: "DrawRectStroke",
  11: "DrawRoundedRectFill",
  12: "DrawRoundedRectStroke",
  13: "DrawBoxShadow",
  14: "DrawPathFill",
  15: "DrawPathStroke",
  16: "DrawTextRun",
  17: "DrawImage",
});

export const LocusBlendMode = Object.freeze({
  Normal: 0,
  Multiply: 1,
  Screen: 2,
  Overlay: 3,
  Darken: 4,
  Lighten: 5,
  PlusLighter: 6,
  SrcIn: 7,
  DstIn: 8,
  Clear: 9,
});

export const LocusStrokeCap = Object.freeze({
  Butt: 0,
  Round: 1,
  Square: 2,
});

export const LocusStrokeJoin = Object.freeze({
  Miter: 0,
  Round: 1,
  Bevel: 2,
});

export const LocusStrokeAlign = Object.freeze({
  Center: 0,
  Inside: 1,
  Outside: 2,
});

export const LocusFillRule = Object.freeze({
  NonZero: 0,
  EvenOdd: 1,
});

export const LocusTextDecoration = Object.freeze({
  None: 0,
  Underline: 1,
  LineThrough: 2,
  Overline: 3,
});

export const LocusImageFit = Object.freeze({
  Fill: 0,
  Contain: 1,
  Cover: 2,
  ScaleDown: 3,
  None: 4,
});

export const LocusPaintKind = Object.freeze({
  None: 0,
  Solid: 1,
  LinearGradient: 2,
  RadialGradient: 3,
});

export const LocusPathCmd = Object.freeze({
  MoveTo: 0,
  LineTo: 1,
  QuadTo: 2,
  CubicTo: 3,
  Close: 4,
});

const STACK_KIND_TRANSFORM = 1;
const STACK_KIND_CLIP = 2;
const STACK_KIND_OPACITY = 3;

const KAPPA = 0.5522847498307936;
const DEFAULT_CANVAS_FONT_STACK =
  '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Hiragino Sans", "PingFang SC", Roboto, sans-serif';

const COMPOSITE_OP_BY_BLEND_MODE = Object.freeze({
  0: "source-over",
  1: "multiply",
  2: "screen",
  3: "overlay",
  4: "darken",
  5: "lighten",
  6: "lighter",
  7: "source-in",
  8: "destination-in",
  9: "destination-out",
});

const LINE_CAP_BY_TAG = Object.freeze({
  0: "butt",
  1: "round",
  2: "square",
});

const LINE_JOIN_BY_TAG = Object.freeze({
  0: "miter",
  1: "round",
  2: "bevel",
});

function isFiniteF64(v) {
  return typeof v === "number" && Number.isFinite(v);
}

function clamp(v, lo, hi) {
  if (!Number.isFinite(v)) return lo;
  if (v < lo) return lo;
  if (v > hi) return hi;
  return v;
}

function locusColorToCss(color, alphaScale = 1) {
  if (!color) return "transparent";
  const r = Math.round(clamp(color.r, 0, 1) * 255);
  const g = Math.round(clamp(color.g, 0, 1) * 255);
  const b = Math.round(clamp(color.b, 0, 1) * 255);
  const a = clamp(color.a * alphaScale, 0, 1);
  if (a <= 0) return "rgba(0, 0, 0, 0)";
  if (a >= 1) return `rgb(${r}, ${g}, ${b})`;
  return `rgba(${r}, ${g}, ${b}, ${Number(a.toFixed(6))})`;
}

export function blendModeToCompositeOp(blendMode) {
  const op = COMPOSITE_OP_BY_BLEND_MODE[blendMode];
  return op !== undefined ? op : null;
}

/**
 * Single authoritative physical backing dimension computation matching
 * `basis_ui_canvas_compute_backing_size` (`[1, CANVAS_MAX_DIM_PX]`).
 */
export function computeBackingSize(logicalWidth, logicalHeight, scale) {
  if (
    !isFiniteF64(logicalWidth) ||
    !isFiniteF64(logicalHeight) ||
    !isFiniteF64(scale) ||
    logicalWidth <= 0 ||
    logicalHeight <= 0 ||
    scale <= 0
  ) {
    return { ok: false, error: "INVALID_DIM", width: 0, height: 0, scale: 0 };
  }
  const scaledW = logicalWidth * scale;
  const scaledH = logicalHeight * scale;
  if (!isFiniteF64(scaledW) || !isFiniteF64(scaledH) || scaledW <= 0 || scaledH <= 0) {
    return { ok: false, error: "DIM_OVERFLOW", width: 0, height: 0, scale: 0 };
  }
  const rawW = Math.round(scaledW);
  const rawH = Math.round(scaledH);
  if (!isFiniteF64(rawW) || !isFiniteF64(rawH) || rawW > CANVAS_MAX_DIM_PX || rawH > CANVAS_MAX_DIM_PX) {
    return { ok: false, error: "DIM_EXCEEDS_MAX", width: 0, height: 0, scale: 0 };
  }
  const width = Math.max(1, rawW);
  const height = Math.max(1, rawH);
  return { ok: true, width, height, scale };
}

function binarySearchSortedIds(ids, target) {
  if (!ids || ids.length === 0) return false;
  let lo = 0;
  let hi = ids.length - 1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    const v = ids[mid] | 0;
    if (v === target) return true;
    if (v < target) lo = mid + 1;
    else hi = mid - 1;
  }
  return false;
}

function parseRect(dv, offset, end, decode) {
  if (end - offset < 32) return { ok: false, error: "TRUNCATED_PAYLOAD" };
  const x = dv.getFloat64(offset, true);
  const y = dv.getFloat64(offset + 8, true);
  const width = dv.getFloat64(offset + 16, true);
  const height = dv.getFloat64(offset + 24, true);
  if (
    !isFiniteF64(x) ||
    !isFiniteF64(y) ||
    !isFiniteF64(width) ||
    width < 0 ||
    !isFiniteF64(height) ||
    height < 0 ||
    !isFiniteF64(x + width) ||
    !isFiniteF64(y + height)
  ) {
    return { ok: false, error: "INVALID_PAYLOAD" };
  }
  return {
    ok: true,
    next: offset + 32,
    value: decode ? { x, y, width, height } : null,
  };
}

function parseCornerRadii(dv, offset, end, decode) {
  if (end - offset < 64) return { ok: false, error: "TRUNCATED_PAYLOAD" };
  const vals = decode ? new Array(8) : null;
  let prev = 0;
  for (let i = 0; i < 8; i++) {
    const v = dv.getFloat64(offset + i * 8, true);
    if (!isFiniteF64(v) || v < 0) return { ok: false, error: "INVALID_PAYLOAD" };
    if ((i & 1) === 1) {
      if ((prev === 0) !== (v === 0)) return { ok: false, error: "INVALID_PAYLOAD" };
    } else {
      prev = v;
    }
    if (vals) vals[i] = v;
  }
  return {
    ok: true,
    next: offset + 64,
    value: vals
      ? {
          tlX: vals[0],
          tlY: vals[1],
          trX: vals[2],
          trY: vals[3],
          brX: vals[4],
          brY: vals[5],
          blX: vals[6],
          blY: vals[7],
        }
      : null,
  };
}

function parseRoundedRect(dv, offset, end, decode) {
  const r = parseRect(dv, offset, end, decode);
  if (!r.ok) return r;
  const rad = parseCornerRadii(dv, r.next, end, decode);
  if (!rad.ok) return rad;
  return {
    ok: true,
    next: rad.next,
    value: decode ? { rect: r.value, radii: rad.value } : null,
  };
}

function parseColor(dv, offset, end, decode) {
  if (end - offset < 32) return { ok: false, error: "TRUNCATED_PAYLOAD" };
  const r = dv.getFloat64(offset, true);
  const g = dv.getFloat64(offset + 8, true);
  const b = dv.getFloat64(offset + 16, true);
  const a = dv.getFloat64(offset + 24, true);
  if (
    !isFiniteF64(r) || r < 0 || r > 1 ||
    !isFiniteF64(g) || g < 0 || g > 1 ||
    !isFiniteF64(b) || b < 0 || b > 1 ||
    !isFiniteF64(a) || a < 0 || a > 1
  ) {
    return { ok: false, error: "INVALID_PAYLOAD" };
  }
  return {
    ok: true,
    next: offset + 32,
    value: decode ? { r, g, b, a } : null,
  };
}

function parsePaint(dv, offset, end, decode) {
  if (end - offset < 8) return { ok: false, error: "TRUNCATED_PAYLOAD" };
  const kind = dv.getInt32(offset, true);
  const aux = dv.getInt32(offset + 4, true);
  let off = offset + 8;
  switch (kind) {
    case LocusPaintKind.None:
      if (aux !== 0) return { ok: false, error: "INVALID_PAYLOAD" };
      return { ok: true, next: off, value: decode ? { kind } : null };
    case LocusPaintKind.Solid: {
      if (aux !== 0) return { ok: false, error: "INVALID_PAYLOAD" };
      const c = parseColor(dv, off, end, decode);
      if (!c.ok) return c;
      return { ok: true, next: c.next, value: decode ? { kind, color: c.value } : null };
    }
    case LocusPaintKind.LinearGradient: {
      if (aux < 0 || end - off < 32) return { ok: false, error: "INVALID_PAYLOAD" };
      const x0 = dv.getFloat64(off, true);
      const y0 = dv.getFloat64(off + 8, true);
      const x1 = dv.getFloat64(off + 16, true);
      const y1 = dv.getFloat64(off + 24, true);
      if (!isFiniteF64(x0) || !isFiniteF64(y0) || !isFiniteF64(x1) || !isFiniteF64(y1)) {
        return { ok: false, error: "INVALID_PAYLOAD" };
      }
      off += 32;
      if (aux > Math.floor((end - off) / 40)) return { ok: false, error: "TRUNCATED_PAYLOAD" };
      const stops = decode ? new Array(aux) : null;
      for (let i = 0; i < aux; i++) {
        const stopOff = dv.getFloat64(off, true);
        if (!isFiniteF64(stopOff) || stopOff < 0 || stopOff > 1) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        off += 8;
        const c = parseColor(dv, off, end, decode);
        if (!c.ok) return c;
        off = c.next;
        if (stops) stops[i] = { offset: stopOff, color: c.value };
      }
      return {
        ok: true,
        next: off,
        value: decode ? { kind, x0, y0, x1, y1, stops } : null,
      };
    }
    case LocusPaintKind.RadialGradient: {
      if (aux < 0 || end - off < 24) return { ok: false, error: "INVALID_PAYLOAD" };
      const cx = dv.getFloat64(off, true);
      const cy = dv.getFloat64(off + 8, true);
      const radius = dv.getFloat64(off + 16, true);
      if (!isFiniteF64(cx) || !isFiniteF64(cy) || !isFiniteF64(radius) || radius < 0) {
        return { ok: false, error: "INVALID_PAYLOAD" };
      }
      off += 24;
      if (aux > Math.floor((end - off) / 40)) return { ok: false, error: "TRUNCATED_PAYLOAD" };
      const stops = decode ? new Array(aux) : null;
      for (let i = 0; i < aux; i++) {
        const stopOff = dv.getFloat64(off, true);
        if (!isFiniteF64(stopOff) || stopOff < 0 || stopOff > 1) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        off += 8;
        const c = parseColor(dv, off, end, decode);
        if (!c.ok) return c;
        off = c.next;
        if (stops) stops[i] = { offset: stopOff, color: c.value };
      }
      return {
        ok: true,
        next: off,
        value: decode ? { kind, cx, cy, radius, stops } : null,
      };
    }
    default:
      return { ok: false, error: "UNKNOWN_PAINT_KIND" };
  }
}

function parseStroke(dv, offset, end, decode) {
  if (end - offset < 32) return { ok: false, error: "TRUNCATED_PAYLOAD" };
  const width = dv.getFloat64(offset, true);
  const miterLimit = dv.getFloat64(offset + 8, true);
  const cap = dv.getInt32(offset + 16, true);
  const join = dv.getInt32(offset + 20, true);
  const align = dv.getInt32(offset + 24, true);
  const pad = dv.getInt32(offset + 28, true);
  if (
    !isFiniteF64(width) || width < 0 ||
    !isFiniteF64(miterLimit) || miterLimit < 0 ||
    cap < 0 || cap > 2 ||
    join < 0 || join > 2 ||
    align < 0 || align > 2 ||
    pad !== 0
  ) {
    return { ok: false, error: "INVALID_PAYLOAD" };
  }
  const paint = parsePaint(dv, offset + 32, end, decode);
  if (!paint.ok) return paint;
  return {
    ok: true,
    next: paint.next,
    value: decode ? { width, miterLimit, cap, join, align, paint: paint.value } : null,
  };
}

function parseVectorPath(dv, offset, end, decode) {
  if (end - offset < 8) return { ok: false, error: "TRUNCATED_PAYLOAD" };
  const fillRule = dv.getInt32(offset, true);
  const cmdCount = dv.getInt32(offset + 4, true);
  if ((fillRule !== 0 && fillRule !== 1) || cmdCount < 0) {
    return { ok: false, error: "INVALID_PAYLOAD" };
  }
  let off = offset + 8;
  const cmds = decode ? new Array(cmdCount) : null;
  for (let i = 0; i < cmdCount; i++) {
    if (end - off < 8) return { ok: false, error: "TRUNCATED_PAYLOAD" };
    const tag = dv.getInt32(off, true);
    const pad = dv.getInt32(off + 4, true);
    if (pad !== 0) return { ok: false, error: "NON_ZERO_PADDING" };
    off += 8;
    let pts = 0;
    switch (tag) {
      case LocusPathCmd.MoveTo:
      case LocusPathCmd.LineTo:
        pts = 1;
        break;
      case LocusPathCmd.QuadTo:
        pts = 2;
        break;
      case LocusPathCmd.CubicTo:
        pts = 3;
        break;
      case LocusPathCmd.Close:
        pts = 0;
        break;
      default:
        return { ok: false, error: "UNKNOWN_PATH_CMD" };
    }
    const need = pts * 16;
    if (end - off < need) return { ok: false, error: "TRUNCATED_PAYLOAD" };
    const values = decode && pts > 0 ? new Array(pts * 2) : null;
    for (let j = 0; j < pts * 2; j++) {
      const val = dv.getFloat64(off + j * 8, true);
      if (!isFiniteF64(val)) return { ok: false, error: "INVALID_PAYLOAD" };
      if (values) values[j] = val;
    }
    off += need;
    if (cmds) {
      cmds[i] = { tag, pts: values || [] };
    }
  }
  return {
    ok: true,
    next: off,
    value: decode ? { fillRule, cmds } : null,
  };
}

/**
 * Strictly validates (and optionally decodes) an 8-byte aligned `"LCDS"` v1
 * wire payload matching `basis_locus_wire_validate`.
 */
export function validateAndDecodeLocusFrame(
  wireBytes,
  activeTextIds = null,
  options = {}
) {
  const decodeCommands = options.decodeCommands !== false;
  if (!(wireBytes instanceof Uint8Array)) {
    return { ok: false, error: "INVALID_ARG", offset: 0 };
  }
  const wireLen = wireBytes.byteLength;
  if (wireLen === 0) {
    return {
      ok: true,
      header: {
        magic: LOCUS_WIRE_MAGIC,
        version: LOCUS_WIRE_VERSION,
        damageCount: 0,
        commandCount: 0,
        byteLength: 0,
        flags: 0,
        pixelSnapped: false,
      },
      damageRects: [],
      commands: [],
    };
  }
  if (wireLen < LOCUS_WIRE_HEADER_BYTES || (wireLen & 7) !== 0) {
    return { ok: false, error: "BAD_ALIGNMENT", offset: 0 };
  }
  const dv = new DataView(wireBytes.buffer, wireBytes.byteOffset, wireLen);
  const magic = dv.getUint32(0, true);
  if (magic !== LOCUS_WIRE_MAGIC) {
    return { ok: false, error: "BAD_MAGIC", offset: 0 };
  }
  const version = dv.getInt32(4, true);
  if (version !== LOCUS_WIRE_VERSION) {
    return { ok: false, error: "UNSUPPORTED_VERSION", offset: 4 };
  }
  const damageCount = dv.getInt32(8, true);
  const commandCount = dv.getInt32(12, true);
  const byteLength = dv.getInt32(16, true);
  const flags = dv.getInt32(20, true);
  if (damageCount < 0 || commandCount < 0) {
    return { ok: false, error: "INVALID_COUNT", offset: 8 };
  }
  if (byteLength !== wireLen) {
    return { ok: false, error: "LENGTH_MISMATCH", offset: 16 };
  }
  if ((flags & ~LOCUS_WIRE_FLAGS_VALID_MASK) !== 0) {
    return { ok: false, error: "INVALID_FLAGS", offset: 20 };
  }

  let cursor = LOCUS_WIRE_HEADER_BYTES;
  if (damageCount > Math.floor((wireLen - cursor) / 32)) {
    return { ok: false, error: "TRUNCATED_PAYLOAD", offset: cursor };
  }
  const damageRects = decodeCommands ? new Array(damageCount) : [];
  for (let i = 0; i < damageCount; i++) {
    const r = parseRect(dv, cursor, wireLen, decodeCommands);
    if (!r.ok) return { ok: false, error: r.error, offset: cursor };
    if (decodeCommands) damageRects[i] = r.value;
    cursor = r.next;
  }

  const checkTextMembership = activeTextIds !== null && activeTextIds !== undefined;
  const stack = [];
  const commands = decodeCommands ? new Array(commandCount) : [];

  for (let i = 0; i < commandCount; i++) {
    if (wireLen - cursor < 8) {
      return { ok: false, error: "TRUNCATED_PAYLOAD", offset: cursor };
    }
    const opcode = dv.getInt32(cursor, true);
    const recBytes = dv.getInt32(cursor + 4, true);
    if (recBytes < 8 || (recBytes & 7) !== 0 || recBytes > wireLen - cursor) {
      return { ok: false, error: "BAD_RECORD_LENGTH", offset: cursor };
    }
    const payloadStart = cursor + 8;
    const payloadEnd = cursor + recBytes;
    let pushKind = 0;
    let popKind = 0;
    let cmdObj = null;

    switch (opcode) {
      case LocusOp.PushTransform: {
        if (recBytes !== 56) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        const a = dv.getFloat64(payloadStart, true);
        const b = dv.getFloat64(payloadStart + 8, true);
        const c = dv.getFloat64(payloadStart + 16, true);
        const d = dv.getFloat64(payloadStart + 24, true);
        const e = dv.getFloat64(payloadStart + 32, true);
        const f = dv.getFloat64(payloadStart + 40, true);
        if (
          !isFiniteF64(a) || !isFiniteF64(b) || !isFiniteF64(c) ||
          !isFiniteF64(d) || !isFiniteF64(e) || !isFiniteF64(f)
        ) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        pushKind = STACK_KIND_TRANSFORM;
        if (decodeCommands) cmdObj = { op: opcode, transform: { a, b, c, d, e, f } };
        break;
      }
      case LocusOp.PopTransform:
        if (recBytes !== 8) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        popKind = STACK_KIND_TRANSFORM;
        if (decodeCommands) cmdObj = { op: opcode };
        break;
      case LocusOp.PushClipRect: {
        const r = parseRect(dv, payloadStart, payloadEnd, decodeCommands);
        if (recBytes !== 40 || !r.ok || r.next !== payloadEnd) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        pushKind = STACK_KIND_CLIP;
        if (decodeCommands) cmdObj = { op: opcode, rect: r.value };
        break;
      }
      case LocusOp.PushClipRoundedRect: {
        const rr = parseRoundedRect(dv, payloadStart, payloadEnd, decodeCommands);
        if (recBytes !== 104 || !rr.ok || rr.next !== payloadEnd) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        pushKind = STACK_KIND_CLIP;
        if (decodeCommands) cmdObj = { op: opcode, rect: rr.value.rect, radii: rr.value.radii };
        break;
      }
      case LocusOp.PushClipPath: {
        const path = parseVectorPath(dv, payloadStart, payloadEnd, decodeCommands);
        if (!path.ok || path.next !== payloadEnd) {
          return { ok: false, error: path.ok ? "LENGTH_MISMATCH" : path.error, offset: cursor };
        }
        pushKind = STACK_KIND_CLIP;
        if (decodeCommands) cmdObj = { op: opcode, path: path.value };
        break;
      }
      case LocusOp.PopClip:
        if (recBytes !== 8) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        popKind = STACK_KIND_CLIP;
        if (decodeCommands) cmdObj = { op: opcode };
        break;
      case LocusOp.PushOpacityLayer: {
        if (recBytes !== 56) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        const opacity = dv.getFloat64(payloadStart, true);
        if (!isFiniteF64(opacity) || opacity < 0 || opacity > 1) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        const bounds = parseRect(dv, payloadStart + 8, payloadEnd, decodeCommands);
        if (!bounds.ok) return { ok: false, error: bounds.error, offset: cursor };
        const blendMode = dv.getInt32(payloadStart + 40, true);
        const pad = dv.getInt32(payloadStart + 44, true);
        if (blendMode < 0 || blendMode > 9 || pad !== 0) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        pushKind = STACK_KIND_OPACITY;
        if (decodeCommands) cmdObj = { op: opcode, opacity, bounds: bounds.value, blendMode };
        break;
      }
      case LocusOp.PopOpacityLayer:
        if (recBytes !== 8) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        popKind = STACK_KIND_OPACITY;
        if (decodeCommands) cmdObj = { op: opcode };
        break;
      case LocusOp.DrawRectFill: {
        const r = parseRect(dv, payloadStart, payloadEnd, decodeCommands);
        if (!r.ok) return { ok: false, error: r.error, offset: cursor };
        const p = parsePaint(dv, r.next, payloadEnd, decodeCommands);
        if (!p.ok || p.next !== payloadEnd) {
          return { ok: false, error: p.ok ? "LENGTH_MISMATCH" : p.error, offset: cursor };
        }
        if (decodeCommands) cmdObj = { op: opcode, rect: r.value, paint: p.value };
        break;
      }
      case LocusOp.DrawRectStroke: {
        const r = parseRect(dv, payloadStart, payloadEnd, decodeCommands);
        if (!r.ok) return { ok: false, error: r.error, offset: cursor };
        const s = parseStroke(dv, r.next, payloadEnd, decodeCommands);
        if (!s.ok || s.next !== payloadEnd) {
          return { ok: false, error: s.ok ? "LENGTH_MISMATCH" : s.error, offset: cursor };
        }
        if (decodeCommands) cmdObj = { op: opcode, rect: r.value, stroke: s.value };
        break;
      }
      case LocusOp.DrawRoundedRectFill: {
        const rr = parseRoundedRect(dv, payloadStart, payloadEnd, decodeCommands);
        if (!rr.ok) return { ok: false, error: rr.error, offset: cursor };
        const p = parsePaint(dv, rr.next, payloadEnd, decodeCommands);
        if (!p.ok || p.next !== payloadEnd) {
          return { ok: false, error: p.ok ? "LENGTH_MISMATCH" : p.error, offset: cursor };
        }
        if (decodeCommands) {
          cmdObj = { op: opcode, rect: rr.value.rect, radii: rr.value.radii, paint: p.value };
        }
        break;
      }
      case LocusOp.DrawRoundedRectStroke: {
        const rr = parseRoundedRect(dv, payloadStart, payloadEnd, decodeCommands);
        if (!rr.ok) return { ok: false, error: rr.error, offset: cursor };
        const s = parseStroke(dv, rr.next, payloadEnd, decodeCommands);
        if (!s.ok || s.next !== payloadEnd) {
          return { ok: false, error: s.ok ? "LENGTH_MISMATCH" : s.error, offset: cursor };
        }
        if (decodeCommands) {
          cmdObj = { op: opcode, rect: rr.value.rect, radii: rr.value.radii, stroke: s.value };
        }
        break;
      }
      case LocusOp.DrawBoxShadow: {
        if (recBytes !== 176) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        const rr = parseRoundedRect(dv, payloadStart, payloadEnd, decodeCommands);
        if (!rr.ok) return { ok: false, error: rr.error, offset: cursor };
        const sOff = rr.next;
        const offsetX = dv.getFloat64(sOff, true);
        const offsetY = dv.getFloat64(sOff + 8, true);
        const blurRadius = dv.getFloat64(sOff + 16, true);
        const spreadRadius = dv.getFloat64(sOff + 24, true);
        if (
          !isFiniteF64(offsetX) || !isFiniteF64(offsetY) ||
          !isFiniteF64(blurRadius) || blurRadius < 0 || !isFiniteF64(spreadRadius)
        ) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        const col = parseColor(dv, sOff + 32, payloadEnd, decodeCommands);
        if (!col.ok) return { ok: false, error: col.error, offset: cursor };
        const inset = dv.getInt32(sOff + 64, true);
        const pad = dv.getInt32(sOff + 68, true);
        if ((inset !== 0 && inset !== 1) || pad !== 0 || sOff + 72 !== payloadEnd) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        if (decodeCommands) {
          cmdObj = {
            op: opcode,
            rect: rr.value.rect,
            radii: rr.value.radii,
            shadow: {
              offsetX,
              offsetY,
              blurRadius,
              spreadRadius,
              color: col.value,
              inset: inset === 1,
            },
          };
        }
        break;
      }
      case LocusOp.DrawPathFill: {
        const path = parseVectorPath(dv, payloadStart, payloadEnd, decodeCommands);
        if (!path.ok) return { ok: false, error: path.error, offset: cursor };
        const p = parsePaint(dv, path.next, payloadEnd, decodeCommands);
        if (!p.ok || p.next !== payloadEnd) {
          return { ok: false, error: p.ok ? "LENGTH_MISMATCH" : p.error, offset: cursor };
        }
        if (decodeCommands) cmdObj = { op: opcode, path: path.value, paint: p.value };
        break;
      }
      case LocusOp.DrawPathStroke: {
        const path = parseVectorPath(dv, payloadStart, payloadEnd, decodeCommands);
        if (!path.ok) return { ok: false, error: path.error, offset: cursor };
        const s = parseStroke(dv, path.next, payloadEnd, decodeCommands);
        if (!s.ok || s.next !== payloadEnd) {
          return { ok: false, error: s.ok ? "LENGTH_MISMATCH" : s.error, offset: cursor };
        }
        if (decodeCommands) cmdObj = { op: opcode, path: path.value, stroke: s.value };
        break;
      }
      case LocusOp.DrawTextRun: {
        if (recBytes !== 136) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        const shapedTextId = dv.getInt32(payloadStart, true);
        const hasBaseline = dv.getInt32(payloadStart + 4, true);
        const baseline = dv.getFloat64(payloadStart + 8, true);
        if (shapedTextId < 0 || shapedTextId > MAX_LOCUS_SHAPED_TEXT_ID) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        if (checkTextMembership && shapedTextId > 0 && !binarySearchSortedIds(activeTextIds, shapedTextId)) {
          return { ok: false, error: "UNAUTHORIZED_TEXT", offset: cursor };
        }
        if ((hasBaseline !== 0 && hasBaseline !== 1) || !isFiniteF64(baseline)) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        const bounds = parseRect(dv, payloadStart + 16, payloadEnd, decodeCommands);
        if (!bounds.ok) return { ok: false, error: bounds.error, offset: cursor };
        const color = parseColor(dv, payloadStart + 48, payloadEnd, decodeCommands);
        if (!color.ok) return { ok: false, error: color.error, offset: cursor };
        const decoration = dv.getInt32(payloadStart + 80, true);
        const hasDecorationColor = dv.getInt32(payloadStart + 84, true);
        if (decoration < 0 || decoration > 3 || (hasDecorationColor !== 0 && hasDecorationColor !== 1)) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        const decorationColor = parseColor(dv, payloadStart + 88, payloadEnd, decodeCommands);
        if (!decorationColor.ok) return { ok: false, error: decorationColor.error, offset: cursor };
        const decorationThickness = dv.getFloat64(payloadStart + 120, true);
        if (!isFiniteF64(decorationThickness) || decorationThickness < 0) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        if (decodeCommands) {
          cmdObj = {
            op: opcode,
            shapedTextId,
            hasBaseline: hasBaseline === 1,
            baseline,
            bounds: bounds.value,
            color: color.value,
            decoration,
            hasDecorationColor: hasDecorationColor === 1,
            decorationColor: decorationColor.value,
            decorationThickness,
          };
        }
        break;
      }
      case LocusOp.DrawImage: {
        if (recBytes !== 152) return { ok: false, error: "LENGTH_MISMATCH", offset: cursor };
        const imageId = dv.getInt32(payloadStart, true);
        const fit = dv.getInt32(payloadStart + 4, true);
        const hasSourceRect = dv.getInt32(payloadStart + 8, true);
        const pad = dv.getInt32(payloadStart + 12, true);
        if (imageId < 0 || fit < 0 || fit > 4 || (hasSourceRect !== 0 && hasSourceRect !== 1) || pad !== 0) {
          return { ok: false, error: "INVALID_PAYLOAD", offset: cursor };
        }
        const destRect = parseRect(dv, payloadStart + 16, payloadEnd, decodeCommands);
        if (!destRect.ok) return { ok: false, error: destRect.error, offset: cursor };
        const sourceRect = parseRect(dv, payloadStart + 48, payloadEnd, decodeCommands);
        if (!sourceRect.ok) return { ok: false, error: sourceRect.error, offset: cursor };
        const radii = parseCornerRadii(dv, payloadStart + 80, payloadEnd, decodeCommands);
        if (!radii.ok) return { ok: false, error: radii.error, offset: cursor };
        if (decodeCommands) {
          cmdObj = {
            op: opcode,
            imageId,
            fit,
            hasSourceRect: hasSourceRect === 1,
            destRect: destRect.value,
            sourceRect: hasSourceRect === 1 ? sourceRect.value : null,
            radii: radii.value,
          };
        }
        break;
      }
      default:
        return { ok: false, error: "UNKNOWN_OPCODE", offset: cursor };
    }

    if (pushKind !== 0) {
      stack.push(pushKind);
    } else if (popKind !== 0) {
      if (stack.length === 0 || stack[stack.length - 1] !== popKind) {
        return { ok: false, error: "UNBALANCED_STACK", offset: cursor };
      }
      stack.pop();
    }

    if (decodeCommands) {
      commands[i] = cmdObj;
    }
    cursor = payloadEnd;
  }

  if (cursor !== wireLen) {
    return { ok: false, error: "TRAILING_BYTES", offset: cursor };
  }
  if (stack.length !== 0) {
    return { ok: false, error: "UNBALANCED_STACK", offset: cursor };
  }

  return {
    ok: true,
    header: {
      magic,
      version,
      damageCount,
      commandCount,
      byteLength,
      flags,
      pixelSnapped: (flags & LOCUS_WIRE_FLAG_PIXEL_SNAPPED) !== 0,
    },
    damageRects,
    commands,
  };
}

function clampCornerRadii(rect, radii) {
  if (!rect || !radii || rect.width <= 0 || rect.height <= 0) {
    return { tlX: 0, tlY: 0, trX: 0, trY: 0, brX: 0, brY: 0, blX: 0, blY: 0 };
  }
  let { tlX, tlY, trX, trY, brX, brY, blX, blY } = radii;
  const w = rect.width;
  const h = rect.height;
  let factor = 1;
  if (tlX + trX > w && tlX + trX > 0) factor = Math.min(factor, w / (tlX + trX));
  if (blX + brX > w && blX + brX > 0) factor = Math.min(factor, w / (blX + brX));
  if (tlY + blY > h && tlY + blY > 0) factor = Math.min(factor, h / (tlY + blY));
  if (trY + brY > h && trY + brY > 0) factor = Math.min(factor, h / (trY + brY));
  if (factor < 1) {
    tlX *= factor;
    tlY *= factor;
    trX *= factor;
    trY *= factor;
    brX *= factor;
    brY *= factor;
    blX *= factor;
    blY *= factor;
  }
  return { tlX, tlY, trX, trY, brX, brY, blX, blY };
}

function hasAnyRadius(radii) {
  return Boolean(
    radii &&
      (radii.tlX > 0 ||
        radii.tlY > 0 ||
        radii.trX > 0 ||
        radii.trY > 0 ||
        radii.brX > 0 ||
        radii.brY > 0 ||
        radii.blX > 0 ||
        radii.blY > 0)
  );
}

function traceRoundedRectPath(ctx, rect, radii, append = false) {
  const x = rect.x;
  const y = rect.y;
  const w = Math.max(0, rect.width);
  const h = Math.max(0, rect.height);
  if (!append) ctx.beginPath();
  if (w <= 0 || h <= 0) return;
  const r = clampCornerRadii(rect, radii);
  if (!hasAnyRadius(r)) {
    ctx.moveTo(x, y);
    ctx.lineTo(x + w, y);
    ctx.lineTo(x + w, y + h);
    ctx.lineTo(x, y + h);
    ctx.closePath();
    return;
  }
  ctx.moveTo(x + r.tlX, y);
  ctx.lineTo(x + w - r.trX, y);
  if (r.trX > 0 && r.trY > 0) {
    ctx.bezierCurveTo(
      x + w - r.trX + r.trX * KAPPA,
      y,
      x + w,
      y + r.trY - r.trY * KAPPA,
      x + w,
      y + r.trY
    );
  }
  ctx.lineTo(x + w, y + h - r.brY);
  if (r.brX > 0 && r.brY > 0) {
    ctx.bezierCurveTo(
      x + w,
      y + h - r.brY + r.brY * KAPPA,
      x + w - r.brX + r.brX * KAPPA,
      y + h,
      x + w - r.brX,
      y + h
    );
  }
  ctx.lineTo(x + r.blX, y + h);
  if (r.blX > 0 && r.blY > 0) {
    ctx.bezierCurveTo(
      x + r.blX - r.blX * KAPPA,
      y + h,
      x,
      y + h - r.blY + r.blY * KAPPA,
      x,
      y + h - r.blY
    );
  }
  ctx.lineTo(x, y + r.tlY);
  if (r.tlX > 0 && r.tlY > 0) {
    ctx.bezierCurveTo(
      x,
      y + r.tlY - r.tlY * KAPPA,
      x + r.tlX - r.tlX * KAPPA,
      y,
      x + r.tlX,
      y
    );
  }
  ctx.closePath();
}

function traceVectorPath(ctx, path) {
  ctx.beginPath();
  if (!path || !Array.isArray(path.cmds)) return;
  for (let i = 0; i < path.cmds.length; i++) {
    const cmd = path.cmds[i];
    const p = cmd.pts;
    switch (cmd.tag) {
      case LocusPathCmd.MoveTo:
        ctx.moveTo(p[0], p[1]);
        break;
      case LocusPathCmd.LineTo:
        ctx.lineTo(p[0], p[1]);
        break;
      case LocusPathCmd.QuadTo:
        ctx.quadraticCurveTo(p[0], p[1], p[2], p[3]);
        break;
      case LocusPathCmd.CubicTo:
        ctx.bezierCurveTo(p[0], p[1], p[2], p[3], p[4], p[5]);
        break;
      case LocusPathCmd.Close:
        ctx.closePath();
        break;
      default:
        break;
    }
  }
}

function resolveCanvasPaint(ctx, paint) {
  if (!paint || paint.kind === LocusPaintKind.None) return null;
  if (paint.kind === LocusPaintKind.Solid) {
    if (!paint.color || paint.color.a <= 0) return null;
    return locusColorToCss(paint.color);
  }
  if (paint.kind === LocusPaintKind.LinearGradient) {
    if (!paint.stops || paint.stops.length === 0) return null;
    if (typeof ctx.createLinearGradient !== "function") {
      return locusColorToCss(paint.stops[0].color);
    }
    const g = ctx.createLinearGradient(paint.x0, paint.y0, paint.x1, paint.y1);
    for (let i = 0; i < paint.stops.length; i++) {
      g.addColorStop(clamp(paint.stops[i].offset, 0, 1), locusColorToCss(paint.stops[i].color));
    }
    return g;
  }
  if (paint.kind === LocusPaintKind.RadialGradient) {
    if (!paint.stops || paint.stops.length === 0) return null;
    if (typeof ctx.createRadialGradient !== "function") {
      return locusColorToCss(paint.stops[0].color);
    }
    const r = Math.max(0, paint.radius);
    const g = ctx.createRadialGradient(paint.cx, paint.cy, 0, paint.cx, paint.cy, r);
    for (let i = 0; i < paint.stops.length; i++) {
      g.addColorStop(clamp(paint.stops[i].offset, 0, 1), locusColorToCss(paint.stops[i].color));
    }
    return g;
  }
  return null;
}

function applyStrokeStyle(ctx, stroke, widthMultiplier = 1) {
  ctx.lineWidth = Math.max(0, stroke.width * widthMultiplier);
  ctx.miterLimit = Math.max(0, stroke.miterLimit);
  ctx.lineCap = LINE_CAP_BY_TAG[stroke.cap] || "butt";
  ctx.lineJoin = LINE_JOIN_BY_TAG[stroke.join] || "miter";
}

function adjustRectForStroke(rect, delta) {
  const nextW = rect.width + delta * 2;
  const nextH = rect.height + delta * 2;
  if (nextW <= 0 || nextH <= 0) {
    return {
      x: rect.x + rect.width * 0.5,
      y: rect.y + rect.height * 0.5,
      width: 0,
      height: 0,
    };
  }
  return {
    x: rect.x - delta,
    y: rect.y - delta,
    width: nextW,
    height: nextH,
  };
}

function adjustRadiiForStroke(radii, delta) {
  return {
    tlX: radii.tlX > 0 ? Math.max(0, radii.tlX + delta) : 0,
    tlY: radii.tlY > 0 ? Math.max(0, radii.tlY + delta) : 0,
    trX: radii.trX > 0 ? Math.max(0, radii.trX + delta) : 0,
    trY: radii.trY > 0 ? Math.max(0, radii.trY + delta) : 0,
    brX: radii.brX > 0 ? Math.max(0, radii.brX + delta) : 0,
    brY: radii.brY > 0 ? Math.max(0, radii.brY + delta) : 0,
    blX: radii.blX > 0 ? Math.max(0, radii.blX + delta) : 0,
    blY: radii.blY > 0 ? Math.max(0, radii.blY + delta) : 0,
  };
}

function computeImageDrawRects(destRect, srcWidth, srcHeight, sourceRect, fit) {
  if (srcWidth <= 0 || srcHeight <= 0 || destRect.width <= 0 || destRect.height <= 0) {
    return null;
  }
  let sx = 0;
  let sy = 0;
  let sw = srcWidth;
  let sh = srcHeight;
  if (sourceRect) {
    if (sourceRect.width <= 0 || sourceRect.height <= 0) {
      return null;
    }
    const cx0 = Math.max(0, sourceRect.x);
    const cy0 = Math.max(0, sourceRect.y);
    const cx1 = Math.min(srcWidth, sourceRect.x + sourceRect.width);
    const cy1 = Math.min(srcHeight, sourceRect.y + sourceRect.height);
    if (cx1 <= cx0 || cy1 <= cy0) {
      return null;
    }
    sx = cx0;
    sy = cy0;
    sw = cx1 - cx0;
    sh = cy1 - cy0;
  }
  const dw = destRect.width;
  const dh = destRect.height;
  let rx = destRect.x;
  let ry = destRect.y;
  let rw = dw;
  let rh = dh;
  const scaleX = dw / sw;
  const scaleY = dh / sh;

  switch (fit) {
    case LocusImageFit.Fill:
      break;
    case LocusImageFit.Contain: {
      const s = Math.min(scaleX, scaleY);
      rw = sw * s;
      rh = sh * s;
      rx = destRect.x + (dw - rw) * 0.5;
      ry = destRect.y + (dh - rh) * 0.5;
      break;
    }
    case LocusImageFit.Cover: {
      const s = Math.max(scaleX, scaleY);
      rw = sw * s;
      rh = sh * s;
      rx = destRect.x + (dw - rw) * 0.5;
      ry = destRect.y + (dh - rh) * 0.5;
      break;
    }
    case LocusImageFit.ScaleDown: {
      const s = Math.min(1, Math.min(scaleX, scaleY));
      rw = sw * s;
      rh = sh * s;
      rx = destRect.x + (dw - rw) * 0.5;
      ry = destRect.y + (dh - rh) * 0.5;
      break;
    }
    case LocusImageFit.None:
      rw = sw;
      rh = sh;
      rx = destRect.x + (dw - rw) * 0.5;
      ry = destRect.y + (dh - rh) * 0.5;
      break;
    default:
      return null;
  }

  return {
    sx,
    sy,
    sw,
    sh,
    dx: rx,
    dy: ry,
    dw: rw,
    dh: rh,
  };
}

function multiplyAffine(m1, m2) {
  return {
    a: m1.a * m2.a + m1.c * m2.b,
    b: m1.b * m2.a + m1.d * m2.b,
    c: m1.a * m2.c + m1.c * m2.d,
    d: m1.b * m2.c + m1.d * m2.d,
    e: m1.a * m2.e + m1.c * m2.f + m1.e,
    f: m1.b * m2.e + m1.d * m2.f + m1.f,
  };
}

function computePhysicalDamageRects(damageRects, scale, physW, physH) {
  const out = [];
  for (let i = 0; i < damageRects.length; i++) {
    const r = damageRects[i];
    if (!r || r.width <= 0 || r.height <= 0) continue;
    const x0 = Math.max(0, Math.min(physW, Math.floor(r.x * scale)));
    const y0 = Math.max(0, Math.min(physH, Math.floor(r.y * scale)));
    const x1 = Math.max(0, Math.min(physW, Math.ceil((r.x + r.width) * scale)));
    const y1 = Math.max(0, Math.min(physH, Math.ceil((r.y + r.height) * scale)));
    if (x1 > x0 && y1 > y0) {
      out.push({ x: x0, y: y0, width: x1 - x0, height: y1 - y0 });
    }
  }
  return out;
}

export function createCanvasBackingState(canvasEl = null) {
  return {
    canvasEl,
    physW: 0,
    physH: 0,
    logicalWidth: 0,
    logicalHeight: 0,
    scale: 1,
    initialized: false,
    renderCount: 0,
    skipCount: 0,
    fullRedrawCount: 0,
    incrementalRedrawCount: 0,
    damageUnionClearCount: 0,
    backingLostCount: 0,
    lastCommandCount: 0,
    lastDamageCount: 0,
    lastWireLen: 0,
    lastFullRedraw: false,
    lastRenderError: null,
    pendingImageIds: new Set(),
    pendingFrame: null,
    frameGen: 0,
    opCounts: new Array(18).fill(0),
    lastValidWireBytes: null,
    lastValidActiveTextIds: [],
  };
}

export function resetCanvasBackingState(backing) {
  if (!backing) return;
  if (backing.canvasEl && backing.physW > 0 && backing.physH > 0) {
    const ctx =
      typeof backing.canvasEl.getContext === "function"
        ? backing.canvasEl.getContext("2d")
        : null;
    if (
      ctx &&
      typeof ctx.save === "function" &&
      typeof ctx.restore === "function" &&
      typeof ctx.clearRect === "function"
    ) {
      ctx.save();
      if (typeof ctx.setTransform === "function") {
        ctx.setTransform(1, 0, 0, 1, 0, 0);
      }
      ctx.clearRect(0, 0, backing.physW, backing.physH);
      ctx.restore();
    }
  }
  backing.initialized = false;
  backing.physW = 0;
  backing.physH = 0;
  if (backing.canvasEl) {
    backing.canvasEl.width = 1;
    backing.canvasEl.height = 1;
  }
  backing.pendingImageIds.clear();
  backing.pendingFrame = null;
  backing.frameGen += 1;
}

function maxTransformedRectX(rect, m) {
  const x0 = rect.x;
  const y0 = rect.y;
  const x1 = rect.x + rect.width;
  const y1 = rect.y + rect.height;
  return Math.max(
    m.a * x0 + m.c * y0 + m.e,
    m.a * x1 + m.c * y0 + m.e,
    m.a * x0 + m.c * y1 + m.e,
    m.a * x1 + m.c * y1 + m.e
  );
}

function replayCommands(
  rootCtx,
  commands,
  options
) {
  const {
    physW,
    physH,
    scale,
    createCanvas,
    measurer,
    resolveImage,
    pendingImageIds,
    opCounts,
  } = options;

  let activeCtx = rootCtx;
  let currentTransform = { a: scale, b: 0, c: 0, d: scale, e: 0, f: 0 };
  const transformStack = [];
  const opacityStack = [];
  let emptySkipDepth = 0;

  if (typeof activeCtx.setTransform === "function") {
    activeCtx.setTransform(scale, 0, 0, scale, 0, 0);
  } else {
    activeCtx.scale(scale, scale);
  }

  for (let i = 0; i < commands.length; i++) {
    const cmd = commands[i];
    if (opCounts && cmd.op >= 1 && cmd.op <= 17) {
      opCounts[cmd.op] += 1;
    }
    if (emptySkipDepth > 0) {
      if (cmd.op === LocusOp.PushOpacityLayer) {
        opacityStack.push({ kind: "empty_skip" });
        emptySkipDepth += 1;
      } else if (cmd.op === LocusOp.PopOpacityLayer) {
        const layer = opacityStack.pop();
        if (layer && layer.kind === "empty_skip") {
          emptySkipDepth -= 1;
        }
      }
      continue;
    }
    switch (cmd.op) {
      case LocusOp.PushTransform: {
        activeCtx.save();
        transformStack.push(currentTransform);
        currentTransform = multiplyAffine(currentTransform, cmd.transform);
        const t = cmd.transform;
        activeCtx.transform(t.a, t.b, t.c, t.d, t.e, t.f);
        break;
      }
      case LocusOp.PopTransform: {
        activeCtx.restore();
        if (transformStack.length > 0) {
          currentTransform = transformStack.pop();
        }
        break;
      }
      case LocusOp.PushClipRect: {
        activeCtx.save();
        activeCtx.beginPath();
        activeCtx.rect(cmd.rect.x, cmd.rect.y, cmd.rect.width, cmd.rect.height);
        activeCtx.clip("nonzero");
        break;
      }
      case LocusOp.PushClipRoundedRect: {
        activeCtx.save();
        traceRoundedRectPath(activeCtx, cmd.rect, cmd.radii, false);
        activeCtx.clip("nonzero");
        break;
      }
      case LocusOp.PushClipPath: {
        activeCtx.save();
        traceVectorPath(activeCtx, cmd.path);
        activeCtx.clip(cmd.path.fillRule === LocusFillRule.EvenOdd ? "evenodd" : "nonzero");
        break;
      }
      case LocusOp.PopClip: {
        activeCtx.restore();
        break;
      }
      case LocusOp.PushOpacityLayer: {
        const compositeOp = blendModeToCompositeOp(cmd.blendMode);
        if (!compositeOp) {
          throw new Error(`Unknown BlendMode tag: ${cmd.blendMode}`);
        }
        const b = cmd.bounds;
        if (!b || b.width <= 0 || b.height <= 0) {
          opacityStack.push({ kind: "empty_skip" });
          emptySkipDepth += 1;
          break;
        }
        const needOffscreen = cmd.opacity < 1 || cmd.blendMode !== LocusBlendMode.Normal;
        let offCanvas = null;
        let offCtx = null;
        if (needOffscreen && typeof createCanvas === "function") {
          offCanvas = createCanvas();
          if (offCanvas && typeof offCanvas.getContext === "function") {
            offCanvas.width = physW;
            offCanvas.height = physH;
            offCtx = offCanvas.getContext("2d");
          }
        }
        if (offCtx) {
          // Clip BOTH parent compositing target and offscreen drawing surface to
          // `bounds` in the current transform space so Porter-Duff ops (DstIn, SrcIn,
          // Clear, etc.) never touch pixels outside the layer bounds (`DEF-04`).
          activeCtx.save();
          activeCtx.beginPath();
          activeCtx.rect(b.x, b.y, b.width, b.height);
          activeCtx.clip("nonzero");
          opacityStack.push({
            kind: "offscreen",
            parentCtx: activeCtx,
            offCanvas,
            opacity: clamp(cmd.opacity, 0, 1),
            compositeOp,
            blendMode: cmd.blendMode,
            savedTransform: currentTransform,
          });
          activeCtx = offCtx;
          activeCtx.save();
          if (typeof activeCtx.setTransform === "function") {
            activeCtx.setTransform(
              currentTransform.a,
              currentTransform.b,
              currentTransform.c,
              currentTransform.d,
              currentTransform.e,
              currentTransform.f
            );
          } else {
            activeCtx.transform(
              currentTransform.a,
              currentTransform.b,
              currentTransform.c,
              currentTransform.d,
              currentTransform.e,
              currentTransform.f
            );
          }
          activeCtx.beginPath();
          activeCtx.rect(b.x, b.y, b.width, b.height);
          activeCtx.clip("nonzero");
        } else {
          activeCtx.save();
          activeCtx.beginPath();
          activeCtx.rect(b.x, b.y, b.width, b.height);
          activeCtx.clip("nonzero");
          activeCtx.globalAlpha *= clamp(cmd.opacity, 0, 1);
          activeCtx.globalCompositeOperation = compositeOp;
          opacityStack.push({ kind: "inline" });
        }
        break;
      }
      case LocusOp.PopOpacityLayer: {
        const layer = opacityStack.pop();
        if (!layer) break;
        if (layer.kind === "empty_skip") {
          if (emptySkipDepth > 0) emptySkipDepth -= 1;
        } else if (layer.kind === "offscreen") {
          activeCtx.restore();
          const parent = layer.parentCtx;
          if (typeof parent.setTransform === "function") {
            parent.setTransform(1, 0, 0, 1, 0, 0);
          }
          parent.globalAlpha = layer.opacity;
          parent.globalCompositeOperation = layer.compositeOp;
          parent.drawImage(layer.offCanvas, 0, 0, physW, physH);
          parent.restore();
          activeCtx = parent;
          currentTransform = layer.savedTransform;
        } else {
          activeCtx.restore();
        }
        break;
      }
      case LocusOp.DrawRectFill: {
        const style = resolveCanvasPaint(activeCtx, cmd.paint);
        if (!style || cmd.rect.width <= 0 || cmd.rect.height <= 0) break;
        activeCtx.fillStyle = style;
        activeCtx.fillRect(cmd.rect.x, cmd.rect.y, cmd.rect.width, cmd.rect.height);
        break;
      }
      case LocusOp.DrawRectStroke: {
        const style = resolveCanvasPaint(activeCtx, cmd.stroke.paint);
        if (!style || cmd.stroke.width <= 0 || cmd.rect.width <= 0 || cmd.rect.height <= 0) break;
        activeCtx.save();
        activeCtx.strokeStyle = style;
        const align = cmd.stroke.align;
        const sw = cmd.stroke.width;
        if (align === LocusStrokeAlign.Inside) {
          activeCtx.beginPath();
          activeCtx.rect(cmd.rect.x, cmd.rect.y, cmd.rect.width, cmd.rect.height);
          activeCtx.clip("nonzero");
          applyStrokeStyle(activeCtx, cmd.stroke, 2);
          activeCtx.strokeRect(cmd.rect.x, cmd.rect.y, cmd.rect.width, cmd.rect.height);
        } else if (align === LocusStrokeAlign.Outside) {
          const outRect = adjustRectForStroke(cmd.rect, sw * 0.5);
          applyStrokeStyle(activeCtx, cmd.stroke, 1);
          activeCtx.strokeRect(outRect.x, outRect.y, outRect.width, outRect.height);
        } else {
          applyStrokeStyle(activeCtx, cmd.stroke, 1);
          activeCtx.strokeRect(cmd.rect.x, cmd.rect.y, cmd.rect.width, cmd.rect.height);
        }
        activeCtx.restore();
        break;
      }
      case LocusOp.DrawRoundedRectFill: {
        const style = resolveCanvasPaint(activeCtx, cmd.paint);
        if (!style || cmd.rect.width <= 0 || cmd.rect.height <= 0) break;
        activeCtx.fillStyle = style;
        traceRoundedRectPath(activeCtx, cmd.rect, cmd.radii, false);
        activeCtx.fill("nonzero");
        break;
      }
      case LocusOp.DrawRoundedRectStroke: {
        const style = resolveCanvasPaint(activeCtx, cmd.stroke.paint);
        if (!style || cmd.stroke.width <= 0 || cmd.rect.width <= 0 || cmd.rect.height <= 0) break;
        activeCtx.save();
        activeCtx.strokeStyle = style;
        const align = cmd.stroke.align;
        const sw = cmd.stroke.width;
        if (align === LocusStrokeAlign.Inside) {
          traceRoundedRectPath(activeCtx, cmd.rect, cmd.radii, false);
          activeCtx.clip("nonzero");
          applyStrokeStyle(activeCtx, cmd.stroke, 2);
          traceRoundedRectPath(activeCtx, cmd.rect, cmd.radii, false);
          activeCtx.stroke();
        } else if (align === LocusStrokeAlign.Outside) {
          const outRect = adjustRectForStroke(cmd.rect, sw * 0.5);
          const outRadii = adjustRadiiForStroke(cmd.radii, sw * 0.5);
          applyStrokeStyle(activeCtx, cmd.stroke, 1);
          traceRoundedRectPath(activeCtx, outRect, outRadii, false);
          activeCtx.stroke();
        } else {
          applyStrokeStyle(activeCtx, cmd.stroke, 1);
          traceRoundedRectPath(activeCtx, cmd.rect, cmd.radii, false);
          activeCtx.stroke();
        }
        activeCtx.restore();
        break;
      }
      case LocusOp.DrawBoxShadow: {
        const sh = cmd.shadow;
        if (!sh || !sh.color || sh.color.a <= 0) break;
        const shadowCss = locusColorToCss(sh.color);
        const scaleX = Math.hypot(currentTransform.a, currentTransform.b);
        const scaleY = Math.hypot(currentTransform.c, currentTransform.d);
        const blurScale = Math.max(1e-6, (scaleX + scaleY) * 0.5);
        const scaledBlur = sh.blurRadius * blurScale;
        const pad = Math.max(
          40,
          Math.abs(sh.offsetX) + Math.abs(sh.offsetY) + sh.blurRadius * 4 + Math.abs(sh.spreadRadius) * 2 + 32
        );
        activeCtx.save();
        if (sh.inset) {
          traceRoundedRectPath(activeCtx, cmd.rect, cmd.radii, false);
          activeCtx.clip("nonzero");
          const innerRect = adjustRectForStroke(cmd.rect, -sh.spreadRadius);
          const shiftedInner = {
            x: innerRect.x + sh.offsetX,
            y: innerRect.y + sh.offsetY,
            width: innerRect.width,
            height: innerRect.height,
          };
          const innerRadii = adjustRadiiForStroke(cmd.radii, -sh.spreadRadius);
          const outerFrame = {
            x: cmd.rect.x - pad,
            y: cmd.rect.y - pad,
            width: cmd.rect.width + pad * 2,
            height: cmd.rect.height + pad * 2,
          };
          const shiftPhys = Math.ceil(
            Math.max(0, maxTransformedRectX(outerFrame, currentTransform)) +
              Math.max(physW, physH) +
              scaledBlur * 4 +
              256
          );
          if (typeof activeCtx.setTransform === "function") {
            activeCtx.setTransform(
              currentTransform.a,
              currentTransform.b,
              currentTransform.c,
              currentTransform.d,
              currentTransform.e - shiftPhys,
              currentTransform.f
            );
          }
          activeCtx.beginPath();
          activeCtx.rect(outerFrame.x, outerFrame.y, outerFrame.width, outerFrame.height);
          if (shiftedInner.width > 0 && shiftedInner.height > 0) {
            traceRoundedRectPath(activeCtx, shiftedInner, innerRadii, true);
          }
          activeCtx.shadowColor = shadowCss;
          activeCtx.shadowBlur = scaledBlur;
          activeCtx.shadowOffsetX = shiftPhys;
          activeCtx.shadowOffsetY = 0;
          activeCtx.fillStyle = "rgba(0, 0, 0, 1)";
          activeCtx.fill("evenodd");
        } else {
          const outerRect = adjustRectForStroke(cmd.rect, sh.spreadRadius);
          const outerRadii = adjustRadiiForStroke(cmd.radii, sh.spreadRadius);
          if (outerRect.width <= 0 || outerRect.height <= 0) {
            activeCtx.restore();
            break;
          }
          // Clip out the original element interior so outer shadow never bleeds under translucent fills.
          activeCtx.beginPath();
          const clipMinX = Math.min(cmd.rect.x, outerRect.x + sh.offsetX) - pad;
          const clipMinY = Math.min(cmd.rect.y, outerRect.y + sh.offsetY) - pad;
          const clipMaxX = Math.max(cmd.rect.x + cmd.rect.width, outerRect.x + outerRect.width + sh.offsetX) + pad;
          const clipMaxY = Math.max(cmd.rect.y + cmd.rect.height, outerRect.y + outerRect.height + sh.offsetY) + pad;
          activeCtx.rect(clipMinX, clipMinY, clipMaxX - clipMinX, clipMaxY - clipMinY);
          traceRoundedRectPath(activeCtx, cmd.rect, cmd.radii, true);
          activeCtx.clip("evenodd");

          const shiftedOuter = {
            x: outerRect.x + sh.offsetX,
            y: outerRect.y + sh.offsetY,
            width: outerRect.width,
            height: outerRect.height,
          };
          // Render opaque caster strictly off-screen and cast ONLY shadowColor back into view
          // with CTM-scaled shadowBlur (`DEF-05` single-pass exact alpha & HiDPI consistency).
          const shiftPhys = Math.ceil(
            Math.max(0, maxTransformedRectX(shiftedOuter, currentTransform)) +
              Math.max(physW, physH) +
              scaledBlur * 4 +
              256
          );
          if (typeof activeCtx.setTransform === "function") {
            activeCtx.setTransform(
              currentTransform.a,
              currentTransform.b,
              currentTransform.c,
              currentTransform.d,
              currentTransform.e - shiftPhys,
              currentTransform.f
            );
          }
          activeCtx.shadowColor = shadowCss;
          activeCtx.shadowBlur = scaledBlur;
          activeCtx.shadowOffsetX = shiftPhys;
          activeCtx.shadowOffsetY = 0;
          activeCtx.fillStyle = "rgba(0, 0, 0, 1)";
          traceRoundedRectPath(activeCtx, shiftedOuter, outerRadii, false);
          activeCtx.fill("nonzero");
        }
        activeCtx.restore();
        break;
      }
      case LocusOp.DrawPathFill: {
        const style = resolveCanvasPaint(activeCtx, cmd.paint);
        if (!style || cmd.path.cmds.length === 0) break;
        activeCtx.fillStyle = style;
        traceVectorPath(activeCtx, cmd.path);
        activeCtx.fill(cmd.path.fillRule === LocusFillRule.EvenOdd ? "evenodd" : "nonzero");
        break;
      }
      case LocusOp.DrawPathStroke: {
        const style = resolveCanvasPaint(activeCtx, cmd.stroke.paint);
        if (!style || cmd.stroke.width <= 0 || cmd.path.cmds.length === 0) break;
        activeCtx.save();
        activeCtx.strokeStyle = style;
        if (cmd.stroke.align === LocusStrokeAlign.Inside) {
          traceVectorPath(activeCtx, cmd.path);
          activeCtx.clip(cmd.path.fillRule === LocusFillRule.EvenOdd ? "evenodd" : "nonzero");
          applyStrokeStyle(activeCtx, cmd.stroke, 2);
          traceVectorPath(activeCtx, cmd.path);
          activeCtx.stroke();
        } else if (cmd.stroke.align === LocusStrokeAlign.Outside && typeof createCanvas === "function") {
          const off = createCanvas();
          const offCtx = off && typeof off.getContext === "function" ? off.getContext("2d") : null;
          if (offCtx) {
            off.width = physW;
            off.height = physH;
            offCtx.save();
            if (typeof offCtx.setTransform === "function") {
              offCtx.setTransform(
                currentTransform.a,
                currentTransform.b,
                currentTransform.c,
                currentTransform.d,
                currentTransform.e,
                currentTransform.f
              );
            }
            offCtx.strokeStyle = style;
            applyStrokeStyle(offCtx, cmd.stroke, 2);
            traceVectorPath(offCtx, cmd.path);
            offCtx.stroke();
            offCtx.globalCompositeOperation = "destination-out";
            offCtx.fillStyle = "#000000";
            traceVectorPath(offCtx, cmd.path);
            offCtx.fill(cmd.path.fillRule === LocusFillRule.EvenOdd ? "evenodd" : "nonzero");
            offCtx.restore();

            activeCtx.save();
            if (typeof activeCtx.setTransform === "function") {
              activeCtx.setTransform(1, 0, 0, 1, 0, 0);
            }
            activeCtx.drawImage(off, 0, 0, physW, physH);
            activeCtx.restore();
          } else {
            applyStrokeStyle(activeCtx, cmd.stroke, 1);
            traceVectorPath(activeCtx, cmd.path);
            activeCtx.stroke();
          }
        } else {
          applyStrokeStyle(activeCtx, cmd.stroke, 1);
          traceVectorPath(activeCtx, cmd.path);
          activeCtx.stroke();
        }
        activeCtx.restore();
        break;
      }
      case LocusOp.DrawTextRun: {
        if (cmd.shapedTextId <= 0 || !measurer) break;
        const canFlight =
          typeof measurer.beginDrawFlight === "function" &&
          typeof measurer.endDrawFlight === "function";
        const acquired = canFlight ? measurer.beginDrawFlight(cmd.shapedTextId) : false;
        try {
          const entry = typeof measurer.get === "function" ? measurer.get(cmd.shapedTextId) : null;
          if (!entry || !Array.isArray(entry.lines) || entry.lines.length === 0) break;
          const fillCss = locusColorToCss(cmd.color);
          const fontSize = entry.fontSize || 14;
          const fontWeight = entry.fontWeight || 400;
          const lineHeight = entry.lineHeight || Math.ceil(fontSize * 1.25);
          const baseAscent = entry.firstBaseline || fontSize * 0.8;
          const firstBaselineY = cmd.hasBaseline ? cmd.baseline : cmd.bounds.y + baseAscent;
          activeCtx.save();
          activeCtx.font = `${fontWeight} ${fontSize}px ${DEFAULT_CANVAS_FONT_STACK}`;
          activeCtx.fillStyle = fillCss;
          activeCtx.textBaseline = "alphabetic";
          activeCtx.textAlign = "left";
          const decoColor = cmd.hasDecorationColor ? locusColorToCss(cmd.decorationColor) : fillCss;
          const decoThick = cmd.decorationThickness > 0 ? cmd.decorationThickness : Math.max(1, fontSize / 14);
          for (let li = 0; li < entry.lines.length; li++) {
            const line = entry.lines[li];
            const lw =
              Array.isArray(entry.lineWidths) && Number.isFinite(entry.lineWidths[li])
                ? entry.lineWidths[li]
                : cmd.bounds.width;
            let lx = cmd.bounds.x;
            if (entry.textAlign === 1) {
              lx += Math.max(0, (cmd.bounds.width - lw) * 0.5);
            } else if (entry.textAlign === 2) {
              lx += Math.max(0, cmd.bounds.width - lw);
            }
            const ly = firstBaselineY + li * lineHeight;
            if (typeof activeCtx.fillText === "function") {
              activeCtx.fillText(line, lx, ly);
            }
            if (cmd.decoration !== LocusTextDecoration.None && lw > 0) {
              let dy = ly + decoThick;
              if (cmd.decoration === LocusTextDecoration.LineThrough) {
                dy = ly - fontSize * 0.3;
              } else if (cmd.decoration === LocusTextDecoration.Overline) {
                dy = ly - baseAscent;
              }
              activeCtx.fillStyle = decoColor;
              activeCtx.fillRect(lx, dy, lw, decoThick);
              activeCtx.fillStyle = fillCss;
            }
          }
          activeCtx.restore();
        } finally {
          if (acquired) {
            measurer.endDrawFlight(cmd.shapedTextId);
          }
        }
        break;
      }
      case LocusOp.DrawImage: {
        if (cmd.imageId <= 0 || typeof resolveImage !== "function") break;
        const resolved = resolveImage(cmd.imageId);
        if (!resolved || !resolved.ready || !resolved.source) {
          if (pendingImageIds && resolved && resolved.pending) {
            pendingImageIds.add(cmd.imageId);
          }
          break;
        }
        const natW = resolved.width > 0 ? resolved.width : (resolved.source.width || 0);
        const natH = resolved.height > 0 ? resolved.height : (resolved.source.height || 0);
        const rects = computeImageDrawRects(cmd.destRect, natW, natH, cmd.sourceRect, cmd.fit);
        if (!rects || typeof activeCtx.drawImage !== "function") break;
        activeCtx.save();
        traceRoundedRectPath(activeCtx, cmd.destRect, cmd.radii, false);
        activeCtx.clip("nonzero");
        activeCtx.drawImage(
          resolved.source,
          rects.sx,
          rects.sy,
          rects.sw,
          rects.sh,
          rects.dx,
          rects.dy,
          rects.dw,
          rects.dh
        );
        activeCtx.restore();
        break;
      }
      default:
        throw new Error(`Unknown LCDS opcode: ${cmd.op}`);
    }
  }
}

/**
 * Applies a `SetCanvasFrame` wire payload onto a persistent `<canvas>` backing
 * store obeying Section 4.1 damage-set-union incremental replay rules.
 */
export function applyLocusFrameToBacking(backing, frame, opts = {}) {
  const {
    logicalWidth,
    logicalHeight,
    scale,
    fullRedraw = false,
    activeTextIds = [],
    wireBytes = new Uint8Array(0),
  } = frame;
  const { createCanvas = null, measurer = null, resolveImage = null } = opts;

  const size = computeBackingSize(logicalWidth, logicalHeight, scale);
  if (!size.ok) {
    resetCanvasBackingState(backing);
    backing.lastRenderError = size.error;
    return { ok: false, error: size.error, rendered: false, clearedAll: false };
  }

  // Validate wire payload FIRST before mutating canvas size, pixels, or backing metadata (`DEF-02b`).
  let decoded = null;
  if (wireBytes.byteLength > 0) {
    decoded = validateAndDecodeLocusFrame(wireBytes, activeTextIds, {
      decodeCommands: true,
    });
    if (!decoded.ok) {
      backing.lastRenderError = decoded.error;
      return { ok: false, error: decoded.error, rendered: false, clearedAll: false };
    }
  }

  const canvas = backing.canvasEl;
  const sizeChanged =
    !backing.initialized ||
    backing.physW !== size.width ||
    backing.physH !== size.height ||
    backing.scale !== size.scale;

  const ctx =
    canvas && typeof canvas.getContext === "function" ? canvas.getContext("2d") : null;
  if (
    !ctx ||
    typeof ctx.save !== "function" ||
    typeof ctx.restore !== "function" ||
    typeof ctx.clearRect !== "function"
  ) {
    if (sizeChanged && canvas) {
      canvas.width = size.width;
      canvas.height = size.height;
    }
    backing.logicalWidth = logicalWidth;
    backing.logicalHeight = logicalHeight;
    backing.scale = size.scale;
    backing.physW = size.width;
    backing.physH = size.height;
    backing.initialized = true;
    backing.lastRenderError = null;
    backing.lastWireLen = wireBytes.byteLength;
    backing.lastFullRedraw = Boolean(fullRedraw);
    backing.pendingImageIds.clear();
    backing.pendingFrame = null;
    backing.frameGen += 1;
    return { ok: true, rendered: false, clearedAll: false, noContext: true };
  }

  // wireLen === 0: update activeTextIds (done by host), clear only on fullRedraw or resize.
  if (wireBytes.byteLength === 0) {
    const shouldClear = Boolean(fullRedraw) || sizeChanged;
    if (sizeChanged && canvas) {
      canvas.width = size.width;
      canvas.height = size.height;
    }
    backing.logicalWidth = logicalWidth;
    backing.logicalHeight = logicalHeight;
    backing.scale = size.scale;
    backing.physW = size.width;
    backing.physH = size.height;
    backing.initialized = true;
    backing.lastRenderError = null;
    backing.lastWireLen = 0;
    backing.lastFullRedraw = Boolean(fullRedraw);
    backing.pendingImageIds.clear();
    backing.pendingFrame = null;
    backing.frameGen += 1;
    if (shouldClear) {
      ctx.save();
      if (typeof ctx.setTransform === "function") ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.clearRect(0, 0, size.width, size.height);
      ctx.restore();
      backing.fullRedrawCount += 1;
      backing.lastDamageCount = 0;
      backing.lastCommandCount = 0;
    } else {
      backing.skipCount += 1;
    }
    return { ok: true, rendered: false, clearedAll: shouldClear, emptyWire: true };
  }

  const { damageRects, commands } = decoded;
  const shouldFullRedraw = Boolean(fullRedraw) || sizeChanged;
  const physDamage = shouldFullRedraw
    ? []
    : computePhysicalDamageRects(damageRects, size.scale, size.width, size.height);

  // Strict Section 4.1 (`DEF-02a`): on incremental frames, empty damage_count or
  // empty clipped physical damage union MUST skip both clearRect and command replay.
  if (!shouldFullRedraw && (damageRects.length === 0 || physDamage.length === 0)) {
    backing.lastRenderError = null;
    backing.lastWireLen = wireBytes.byteLength;
    backing.lastFullRedraw = false;
    backing.lastDamageCount = damageRects.length;
    backing.lastCommandCount = commands.length;
    backing.pendingImageIds.clear();
    backing.pendingFrame = null;
    backing.frameGen += 1;
    backing.skipCount += 1;
    return { ok: true, rendered: false, clearedAll: false, skipped: true };
  }

  if (sizeChanged && canvas) {
    canvas.width = size.width;
    canvas.height = size.height;
  }

  backing.logicalWidth = logicalWidth;
  backing.logicalHeight = logicalHeight;
  backing.scale = size.scale;
  backing.physW = size.width;
  backing.physH = size.height;
  backing.initialized = true;
  backing.lastRenderError = null;
  backing.lastWireLen = wireBytes.byteLength;
  backing.lastFullRedraw = Boolean(fullRedraw);
  backing.lastDamageCount = damageRects.length;
  backing.lastCommandCount = commands.length;
  backing.lastValidWireBytes = wireBytes.slice();
  backing.lastValidActiveTextIds = activeTextIds.slice();
  backing.frameGen += 1;
  backing.pendingImageIds.clear();
  backing.pendingFrame = null;

  const replayOpts = {
    physW: size.width,
    physH: size.height,
    scale: size.scale,
    createCanvas,
    measurer,
    resolveImage,
    pendingImageIds: backing.pendingImageIds,
    opCounts: backing.opCounts,
  };

  if (shouldFullRedraw) {
    ctx.save();
    if (typeof ctx.setTransform === "function") ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, size.width, size.height);
    if (commands.length > 0) {
      replayCommands(ctx, commands, replayOpts);
    }
    ctx.restore();
    backing.renderCount += 1;
    backing.fullRedrawCount += 1;
  } else {
    // Incremental frame: construct a SINGLE non-zero winding union clip over all
    // non-empty physical damage rects, clearRect once, and replay commands once.
    ctx.save();
    if (typeof ctx.setTransform === "function") ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.beginPath();
    for (let i = 0; i < physDamage.length; i++) {
      const r = physDamage[i];
      ctx.rect(r.x, r.y, r.width, r.height);
    }
    ctx.clip("nonzero");
    ctx.clearRect(0, 0, size.width, size.height);
    backing.damageUnionClearCount += 1;
    if (commands.length > 0) {
      replayCommands(ctx, commands, replayOpts);
    }
    ctx.restore();
    backing.renderCount += 1;
    backing.incrementalRedrawCount += 1;
  }

  // Remember exact frame metadata (including original `fullRedraw` flag!) only while
  // async PNG images remain pending (`DEF-03`).
  if (backing.pendingImageIds.size > 0) {
    backing.pendingFrame = {
      wireBytes: wireBytes.slice(),
      activeTextIds: activeTextIds.slice(),
      logicalWidth,
      logicalHeight,
      scale,
      fullRedraw: shouldFullRedraw,
      frameGen: backing.frameGen,
    };
  }

  return {
    ok: true,
    rendered: true,
    clearedAll: shouldFullRedraw,
    damageUnionRects: shouldFullRedraw ? 0 : physDamage.length,
    commandCount: commands.length,
    damageCount: damageRects.length,
    pendingImages: Array.from(backing.pendingImageIds),
  };
}
