import {
  LOCUS_WIRE_MAGIC,
  LOCUS_WIRE_VERSION,
  LOCUS_WIRE_HEADER_BYTES,
  validateAndDecodeLocusFrame,
} from "./locus_canvas.js";

export {
  LOCUS_WIRE_MAGIC,
  LOCUS_WIRE_VERSION,
  LOCUS_WIRE_HEADER_BYTES,
};

export const DOWNLINK_MAGIC = 0x55534142;
export const UPLINK_MAGIC = 0x45554142;
export const PROTOCOL_VERSION = 1;
export const HEADER_BYTES = 32;
export const RECORD_HEADER_BYTES = 8;
export const FLAG_FULL_SYNC = 1;
export const MAX_ALIGNED_LEN = 0x7ffffff8;
export const MAX_SHAPED_TEXT_ID = 2147483647;
export const MAX_IMAGE_ID = 2147483647;
export const MAX_IMAGE_DIM = 16384;
export const MAX_FONT_SCALE = 8.0;

export const BOX_STYLE_FLAG_POINTER_EVENTS = 1;
export const BOX_STYLE_FLAG_CLIPS_TO_BOUNDS = 2;
export const BOX_STYLE_FLAGS_VALID_MASK = 3;

export const SCROLL_FLAG_APPLY_OFFSET_CORRECTION = 1;
export const SCROLL_FLAG_HORIZONTAL_ENABLED = 2;
export const SCROLL_FLAG_VERTICAL_ENABLED = 4;
export const SCROLL_FLAGS_VALID_MASK = 7;

export const SCROLL_EVENT_FLAG_DRAGGING = 1;
export const SCROLL_EVENT_FLAG_DECELERATING = 2;
export const SCROLL_EVENT_FLAGS_VALID_MASK = 3;

export const TEXT_INPUT_FLAG_FOCUSED = 1;
export const TEXT_INPUT_FLAG_MULTILINE = 2;
export const TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION = 4;
export const TEXT_INPUT_FLAG_EDITABLE = 8;
export const TEXT_INPUT_FLAG_SECURE = 16;
export const TEXT_INPUT_FLAG_AUTOCORRECT = 32;
export const TEXT_INPUT_FLAGS_VALID_MASK = 63;

export const TEXT_INPUT_EVENT_FLAG_FOCUSED = 1;
export const TEXT_INPUT_EVENT_FLAGS_VALID_MASK = 1;

export const NAV_FLAG_MODAL_A11Y_ISOLATE = 1;
export const NAV_FLAG_RESTORE_FOCUS = 2;
export const NAV_FLAG_SHEET_OPEN = 4;
export const NAV_FLAGS_VALID_MASK = 7;

export const CANVAS_FLAG_FULL_REDRAW = 1;
export const CANVAS_FLAGS_VALID_MASK = 1;

export const CANVAS_A11Y_ACTION_ACTIVATE = 1;
export const CANVAS_A11Y_ACTION_INCREMENT = 2;
export const CANVAS_A11Y_ACTION_DECREMENT = 4;
export const CANVAS_A11Y_ACTION_DELETE = 8;
export const CANVAS_A11Y_ACTIONS_VALID_MASK = 15;

export const CANVAS_A11Y_ACTION_CODE_ACTIVATE = 1;
export const CANVAS_A11Y_ACTION_CODE_INCREMENT = 2;
export const CANVAS_A11Y_ACTION_CODE_DECREMENT = 3;
export const CANVAS_A11Y_ACTION_CODE_DELETE = 4;

export const CANVAS_ARBITRATION_CONSUMED = 1;
export const CANVAS_ARBITRATION_CAPTURED = 2;
export const CANVAS_ARBITRATION_PREVENT_PARENT = 4;

export const CANVAS_POINTER_DOWN = 1;
export const CANVAS_POINTER_MOVE = 2;
export const CANVAS_POINTER_UP = 3;
export const CANVAS_POINTER_CANCEL = 4;

export const IMAGE_FORMAT_RGBA8 = 1;
export const IMAGE_FORMAT_PNG = 2;

export const ViewKind = Object.freeze({
  Column: 1,
  Row: 2,
  Stack: 3,
  Box: 4,
  Text: 5,
  Button: 6,
  Image: 7,
  ScrollView: 8,
  TextField: 9,
  MultilineTextField: 10,
  NavigationStack: 11,
  BottomSheet: 12,
  CanvasView: 13,
  ModalDialog: 14,
});

export const VIEW_KIND_NAMES = Object.freeze({
  1: "Column",
  2: "Row",
  3: "Stack",
  4: "Box",
  5: "Text",
  6: "Button",
  7: "Image",
  8: "ScrollView",
  9: "TextField",
  10: "MultilineTextField",
  11: "NavigationStack",
  12: "BottomSheet",
  13: "CanvasView",
  14: "ModalDialog",
});

export const A11yRole = Object.freeze({
  None: 0,
  Group: 1,
  Text: 2,
  Button: 3,
  Image: 4,
  Header: 5,
  TextField: 6,
  ScrollArea: 7,
  Canvas: 8,
  Adjustable: 9,
  Sheet: 10,
  Dialog: 11,
  Alert: 12,
});

export const ARIA_ROLE_BY_CODE = Object.freeze({
  0: "",
  1: "group",
  2: "",
  3: "button",
  4: "img",
  5: "heading",
  6: "textbox",
  7: "region",
  8: "img",
  9: "slider",
  10: "dialog",
  11: "dialog",
  12: "alertdialog",
});

export const DownlinkOp = Object.freeze({
  CreateView: 1,
  InsertChild: 2,
  RemoveChild: 3,
  ReorderChildren: 4,
  SetLayoutFrame: 5,
  SetBoxStyle: 6,
  SetShapedText: 7,
  SetImage: 8,
  DestroyView: 9,
  SetScrollProps: 10,
  SetTextInputProps: 11,
  SetNavOverlayProps: 12,
  SetCanvasFrame: 13,
  SetCanvasA11yNodes: 14,
  TriggerHaptic: 15,
  RegisterImage: 16,
  UnregisterImage: 17,
});

export const UplinkKind = Object.freeze({
  Press: 1,
  PointerDown: 2,
  PointerUp: 3,
  PointerCancel: 4,
  ImageLoaded: 5,
  ImageFailed: 6,
  EnvironmentChanged: 7,
  ScrollChanged: 8,
  TextInputSnapshot: 9,
  TextInputFocus: 10,
  NavTransaction: 11,
  CanvasA11yAction: 12,
  CanvasBackingLost: 13,
  TextInputSubmit: 14,
});

export const NavTransactionPhase = Object.freeze({
  Start: 1,
  Progress: 2,
  Cancel: 3,
  Commit: 4,
});

function align8(n) {
  if (!Number.isInteger(n) || n < 0 || n > MAX_ALIGNED_LEN) {
    return -1;
  }
  const rem = n & 7;
  return rem === 0 ? n : n + (8 - rem);
}

function normalizeZero(v) {
  return v === 0 ? 0 : v;
}

function isFiniteDouble(v) {
  return typeof v === "number" && Number.isFinite(v);
}

function checkZeroPad(u8, start, end) {
  for (let i = start; i < end; i++) {
    if (u8[i] !== 0) {
      return false;
    }
  }
  return true;
}

function decodeUtf16LeStrict(dv, byteOffset, units) {
  if (units < 0) return null;
  if (units === 0) return "";
  let out = "";
  let i = 0;
  while (i < units) {
    const u = dv.getUint16(byteOffset + i * 2, true);
    if (u >= 0xd800 && u <= 0xdbff) {
      if (i + 1 >= units) return null;
      const next = dv.getUint16(byteOffset + (i + 1) * 2, true);
      if (next < 0xdc00 || next > 0xdfff) return null;
      out += String.fromCharCode(u, next);
      i += 2;
    } else if (u >= 0xdc00 && u <= 0xdfff) {
      return null;
    } else {
      out += String.fromCharCode(u);
      i += 1;
    }
  }
  return out;
}

function validateJsUtf16(str) {
  if (typeof str !== "string") return false;
  for (let i = 0; i < str.length; i++) {
    const u = str.charCodeAt(i);
    if (u >= 0xd800 && u <= 0xdbff) {
      if (i + 1 >= str.length) return false;
      const next = str.charCodeAt(i + 1);
      if (next < 0xdc00 || next > 0xdfff) return false;
      i += 1;
    } else if (u >= 0xdc00 && u <= 0xdfff) {
      return false;
    }
  }
  return true;
}

function validSelectionAndMarked(textUnits, selStart, selEnd, markedStart, markedEnd) {
  if (textUnits < 0) return false;
  if (selStart < 0 || selEnd < selStart || selEnd > textUnits) return false;
  const markedNone = markedStart === -1 && markedEnd === -1;
  const markedValid = markedStart >= 0 && markedEnd >= markedStart && markedEnd <= textUnits;
  return markedNone || markedValid;
}

function opPhase(opcode) {
  switch (opcode) {
    case DownlinkOp.CreateView:
      return 0;
    case DownlinkOp.InsertChild:
    case DownlinkOp.RemoveChild:
    case DownlinkOp.ReorderChildren:
    case DownlinkOp.RegisterImage:
      return 1;
    case DownlinkOp.SetLayoutFrame:
    case DownlinkOp.SetBoxStyle:
    case DownlinkOp.SetShapedText:
    case DownlinkOp.SetImage:
    case DownlinkOp.SetScrollProps:
    case DownlinkOp.SetTextInputProps:
    case DownlinkOp.SetNavOverlayProps:
    case DownlinkOp.SetCanvasFrame:
    case DownlinkOp.SetCanvasA11yNodes:
    case DownlinkOp.TriggerHaptic:
      return 2;
    case DownlinkOp.DestroyView:
    case DownlinkOp.UnregisterImage:
      return 3;
    default:
      return -1;
  }
}

export function toUint8Array(input) {
  if (input instanceof Uint8Array) {
    return input.constructor === Uint8Array
      ? input
      : new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  if (ArrayBuffer.isView(input)) {
    return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  if (input instanceof ArrayBuffer) {
    return new Uint8Array(input);
  }
  return null;
}

export function rgbaToCss(rgba) {
  const u = rgba >>> 0;
  const r = (u >>> 24) & 0xff;
  const g = (u >>> 16) & 0xff;
  const b = (u >>> 8) & 0xff;
  const a = u & 0xff;
  if (a === 0) return "transparent";
  if (a === 255) return `rgb(${r}, ${g}, ${b})`;
  const af = Number((a / 255).toFixed(4));
  return `rgba(${r}, ${g}, ${b}, ${af})`;
}

export function decodeTextLayoutMeta(encoded) {
  const str = typeof encoded === "string" ? encoded : "";
  if (
    str.length >= 9 &&
    str.charCodeAt(0) === 0x1e &&
    str.charCodeAt(1) === 0x42 &&
    str.charCodeAt(2) === 0x54 &&
    str.charCodeAt(3) === 0x50 &&
    str.charCodeAt(4) === 0x3a &&
    str.charCodeAt(6) === 0x3a &&
    str.charCodeAt(8) === 0x1f
  ) {
    const alignCh = str.charCodeAt(5);
    const ellCh = str.charCodeAt(7);
    if (alignCh >= 0x30 && alignCh <= 0x32 && (ellCh === 0x30 || ellCh === 0x31)) {
      return {
        baseFamily: str.length === 9 ? "" : str.slice(9),
        textAlign: alignCh - 0x30,
        ellipsis: ellCh === 0x31,
      };
    }
  }
  return { baseFamily: str, textAlign: 0, ellipsis: false };
}

export function validateAssetRelativePath(rel) {
  if (typeof rel !== "string" || rel.length === 0) {
    return { ok: false, reason: "empty" };
  }
  if (rel.startsWith("/") || rel.includes("\\") || rel.includes("\0")) {
    return { ok: false, reason: "forbidden_char" };
  }
  const segs = rel.split("/");
  for (let i = 0; i < segs.length; i++) {
    const seg = segs[i];
    if (seg.length === 0 || seg === "." || seg === "..") {
      return { ok: false, reason: "traversal" };
    }
    if (seg.startsWith(".")) {
      return { ok: false, reason: "hidden" };
    }
    const isLast = i === segs.length - 1;
    if (!isLast && seg.startsWith("_")) {
      return { ok: false, reason: "metadata_dir" };
    }
    if (isLast) {
      const lower = seg.toLowerCase();
      if (lower === "thumbs.db" || lower === "picasa.ini" || seg.endsWith("~")) {
        return { ok: false, reason: "metadata_file" };
      }
    }
  }
  return { ok: true, path: rel };
}

function validateLocusWireHeader(wireU8, activeTextIds = null) {
  const res = validateAndDecodeLocusFrame(wireU8, activeTextIds, {
    decodeCommands: false,
  });
  return res.ok;
}

function decodeCanvasA11yNodes(u8, dv, startOff, entriesLen, nodeCount) {
  const nodes = [];
  const seen = new Set();
  let off = 0;
  for (let i = 0; i < nodeCount; i++) {
    if (entriesLen - off < 56) {
      return { ok: false, error: "RECORD_TRUNCATED" };
    }
    const base = startOff + off;
    const itemId = dv.getInt32(base + 0, true);
    const role = dv.getInt32(base + 4, true);
    const actionsMask = dv.getInt32(base + 8, true);
    const reserved = dv.getInt32(base + 12, true);
    if (itemId <= 0 || role < 0 || role > 12 || seen.has(itemId)) {
      return { ok: false, error: "INVALID_PAYLOAD" };
    }
    if ((actionsMask & ~CANVAS_A11Y_ACTIONS_VALID_MASK) !== 0 || reserved !== 0) {
      return { ok: false, error: "NON_ZERO_RESERVED" };
    }
    const x = dv.getFloat64(base + 16, true);
    const y = dv.getFloat64(base + 24, true);
    const width = dv.getFloat64(base + 32, true);
    const height = dv.getFloat64(base + 40, true);
    if (!isFiniteDouble(x) || !isFiniteDouble(y) || !isFiniteDouble(width) || width < 0 || !isFiniteDouble(height) || height < 0) {
      return { ok: false, error: "INVALID_PAYLOAD" };
    }
    const labelUnits = dv.getInt32(base + 48, true);
    const valueUnits = dv.getInt32(base + 52, true);
    if (labelUnits < 0 || valueUnits < 0) {
      return { ok: false, error: "INVALID_PAYLOAD" };
    }
    const availUnits = Math.floor((entriesLen - (off + 56)) / 2);
    if (labelUnits > availUnits || valueUnits > availUnits - labelUnits) {
      return { ok: false, error: "RECORD_TRUNCATED" };
    }
    const rawLen = 56 + (labelUnits + valueUnits) * 2;
    const alignedLen = align8(rawLen);
    if (alignedLen < 0 || alignedLen > entriesLen - off) {
      return { ok: false, error: "RECORD_TRUNCATED" };
    }
    if (!checkZeroPad(u8, base + rawLen, base + alignedLen)) {
      return { ok: false, error: "NON_ZERO_RESERVED" };
    }
    const label = decodeUtf16LeStrict(dv, base + 56, labelUnits);
    const value = decodeUtf16LeStrict(dv, base + 56 + labelUnits * 2, valueUnits);
    if (label === null || value === null) {
      return { ok: false, error: "INVALID_UTF16" };
    }
    seen.add(itemId);
    nodes.push({
      itemId,
      role,
      actionsMask,
      x: normalizeZero(x),
      y: normalizeZero(y),
      width: normalizeZero(width),
      height: normalizeZero(height),
      label,
      value,
    });
    off += alignedLen;
  }
  if (off !== entriesLen) {
    return { ok: false, error: "LENGTH_MISMATCH" };
  }
  return { ok: true, nodes };
}

export function validateAndDecodeFrame(input) {
  const u8 = toUint8Array(input);
  if (!u8) {
    return { ok: false, error: "INVALID_ARG" };
  }
  const len = u8.byteLength;
  if (len < HEADER_BYTES) {
    return { ok: false, error: "TOO_SHORT" };
  }
  if ((len & 7) !== 0) {
    return { ok: false, error: "BAD_ALIGNMENT" };
  }
  if (len > MAX_ALIGNED_LEN) {
    return { ok: false, error: "LENGTH_MISMATCH" };
  }
  const dv = new DataView(u8.buffer, u8.byteOffset, len);
  const magic = dv.getUint32(0, true);
  if (magic !== DOWNLINK_MAGIC) {
    return { ok: false, error: "BAD_MAGIC" };
  }
  const version = dv.getInt32(4, true);
  if (version !== PROTOCOL_VERSION) {
    return { ok: false, error: "UNSUPPORTED_VERSION" };
  }
  const totalBytes = dv.getUint32(8, true);
  if (totalBytes !== len) {
    return { ok: false, error: "LENGTH_MISMATCH" };
  }
  const hostGen = dv.getInt32(12, true);
  const frameSeq = dv.getInt32(16, true);
  const baseSeq = dv.getInt32(20, true);
  const opCount = dv.getInt32(24, true);
  const flags = dv.getInt32(28, true);
  if (hostGen <= 0 || frameSeq <= 0 || baseSeq < 0 || frameSeq <= baseSeq || opCount < 0) {
    return { ok: false, error: "INVALID_HEADER" };
  }
  if ((flags & ~FLAG_FULL_SYNC) !== 0) {
    return { ok: false, error: "INVALID_HEADER" };
  }

  const header = {
    hostGen,
    frameSeq,
    baseSeq,
    opCount,
    flags,
    totalBytes,
    isFullSync: (flags & FLAG_FULL_SYNC) !== 0,
  };

  const ops = [];
  let offset = HEADER_BYTES;
  let lastPhase = 0;

  while (offset < len) {
    if (ops.length >= opCount) {
      return { ok: false, error: "OP_COUNT_MISMATCH" };
    }
    const remaining = len - offset;
    if (remaining < RECORD_HEADER_BYTES) {
      return { ok: false, error: "RECORD_TRUNCATED" };
    }
    const opcode = dv.getUint16(offset, true);
    const recFlags = dv.getUint16(offset + 2, true);
    if (recFlags !== 0) {
      return { ok: false, error: "NON_ZERO_RESERVED" };
    }
    const recLen = dv.getInt32(offset + 4, true);
    if (recLen < RECORD_HEADER_BYTES || (recLen & 7) !== 0) {
      return { ok: false, error: "BAD_ALIGNMENT" };
    }
    if (recLen > remaining) {
      return { ok: false, error: "RECORD_TRUNCATED" };
    }
    const recEnd = offset + recLen;
    let op = null;

    switch (opcode) {
      case DownlinkOp.CreateView: {
        if (recLen !== 16) return { ok: false, error: "LENGTH_MISMATCH" };
        const viewId = dv.getInt32(offset + 8, true);
        const kind = dv.getInt32(offset + 12, true);
        if (viewId <= 0 || kind < 1 || kind > 14) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = { opcode, viewId, kind };
        break;
      }
      case DownlinkOp.InsertChild: {
        if (recLen !== 24) return { ok: false, error: "LENGTH_MISMATCH" };
        const parentId = dv.getInt32(offset + 8, true);
        const childId = dv.getInt32(offset + 12, true);
        const index = dv.getInt32(offset + 16, true);
        const reserved = dv.getInt32(offset + 20, true);
        if (reserved !== 0) return { ok: false, error: "NON_ZERO_RESERVED" };
        if (parentId < 0 || childId <= 0 || index < 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = { opcode, parentId, childId, index };
        break;
      }
      case DownlinkOp.RemoveChild: {
        if (recLen !== 16) return { ok: false, error: "LENGTH_MISMATCH" };
        const parentId = dv.getInt32(offset + 8, true);
        const childId = dv.getInt32(offset + 12, true);
        if (parentId < 0 || childId <= 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = { opcode, parentId, childId };
        break;
      }
      case DownlinkOp.ReorderChildren: {
        if (recLen < 16) return { ok: false, error: "RECORD_TRUNCATED" };
        const parentId = dv.getInt32(offset + 8, true);
        const count = dv.getInt32(offset + 12, true);
        if (parentId < 0 || count < 0) return { ok: false, error: "INVALID_PAYLOAD" };
        if (count > Math.floor((recLen - 16) / 4)) {
          return { ok: false, error: "RECORD_TRUNCATED" };
        }
        const rawLen = 16 + count * 4;
        if (align8(rawLen) !== recLen) return { ok: false, error: "LENGTH_MISMATCH" };
        if (!checkZeroPad(u8, offset + rawLen, recEnd)) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const childIds = new Array(count);
        for (let i = 0; i < count; i++) {
          const cid = dv.getInt32(offset + 16 + i * 4, true);
          if (cid <= 0) return { ok: false, error: "INVALID_PAYLOAD" };
          childIds[i] = cid;
        }
        op = { opcode, parentId, childIds };
        break;
      }
      case DownlinkOp.SetLayoutFrame: {
        if (recLen !== 48) return { ok: false, error: "LENGTH_MISMATCH" };
        const viewId = dv.getInt32(offset + 8, true);
        const reserved = dv.getInt32(offset + 12, true);
        if (reserved !== 0) return { ok: false, error: "NON_ZERO_RESERVED" };
        const x = dv.getFloat64(offset + 16, true);
        const y = dv.getFloat64(offset + 24, true);
        const width = dv.getFloat64(offset + 32, true);
        const height = dv.getFloat64(offset + 40, true);
        if (
          viewId <= 0 ||
          !isFiniteDouble(x) ||
          !isFiniteDouble(y) ||
          !isFiniteDouble(width) ||
          width < 0 ||
          !isFiniteDouble(height) ||
          height < 0
        ) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = {
          opcode,
          viewId,
          x: normalizeZero(x),
          y: normalizeZero(y),
          width: normalizeZero(width),
          height: normalizeZero(height),
        };
        break;
      }
      case DownlinkOp.SetBoxStyle: {
        if (recLen < 56) return { ok: false, error: "RECORD_TRUNCATED" };
        const viewId = dv.getInt32(offset + 8, true);
        const bgRgba = dv.getUint32(offset + 12, true);
        const borderRgba = dv.getUint32(offset + 16, true);
        const a11yRole = dv.getInt32(offset + 20, true);
        const borderWidth = dv.getFloat64(offset + 24, true);
        const cornerRadius = dv.getFloat64(offset + 32, true);
        const opacity = dv.getFloat64(offset + 40, true);
        const units = dv.getInt32(offset + 48, true);
        const boxFlags = dv.getInt32(offset + 52, true);
        if (viewId <= 0 || a11yRole < 0 || a11yRole > 12 || units < 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if ((boxFlags & ~BOX_STYLE_FLAGS_VALID_MASK) !== 0) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const avail = recEnd - (offset + 56);
        if (units > Math.floor(avail / 2)) return { ok: false, error: "RECORD_TRUNCATED" };
        const byteLen = units * 2;
        if (align8(byteLen) !== avail) return { ok: false, error: "LENGTH_MISMATCH" };
        if (!checkZeroPad(u8, offset + 56 + byteLen, recEnd)) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const a11yLabel = decodeUtf16LeStrict(dv, offset + 56, units);
        if (a11yLabel === null) return { ok: false, error: "INVALID_UTF16" };
        if (
          !isFiniteDouble(borderWidth) ||
          borderWidth < 0 ||
          !isFiniteDouble(cornerRadius) ||
          cornerRadius < 0 ||
          !isFiniteDouble(opacity) ||
          opacity < 0 ||
          opacity > 1
        ) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = {
          opcode,
          viewId,
          bgRgba,
          borderRgba,
          a11yRole,
          borderWidth: normalizeZero(borderWidth),
          cornerRadius: normalizeZero(cornerRadius),
          opacity: normalizeZero(opacity),
          a11yLabel,
          pointerEvents: (boxFlags & BOX_STYLE_FLAG_POINTER_EVENTS) !== 0,
          clipsToBounds: (boxFlags & BOX_STYLE_FLAG_CLIPS_TO_BOUNDS) !== 0,
          boxFlags,
        };
        break;
      }
      case DownlinkOp.SetShapedText: {
        if (recLen < 32) return { ok: false, error: "RECORD_TRUNCATED" };
        const viewId = dv.getInt32(offset + 8, true);
        const shapedTextId = dv.getInt32(offset + 12, true);
        const textRgba = dv.getUint32(offset + 16, true);
        const units = dv.getInt32(offset + 20, true);
        const fontSize = dv.getFloat64(offset + 24, true);
        if (
          viewId <= 0 ||
          shapedTextId < 0 ||
          shapedTextId > MAX_SHAPED_TEXT_ID ||
          units < 0 ||
          !isFiniteDouble(fontSize) ||
          fontSize <= 0
        ) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        const avail = recEnd - (offset + 32);
        if (units > Math.floor(avail / 2)) return { ok: false, error: "RECORD_TRUNCATED" };
        const byteLen = units * 2;
        if (align8(byteLen) !== avail) return { ok: false, error: "LENGTH_MISMATCH" };
        if (!checkZeroPad(u8, offset + 32 + byteLen, recEnd)) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const text = decodeUtf16LeStrict(dv, offset + 32, units);
        if (text === null) return { ok: false, error: "INVALID_UTF16" };
        op = { opcode, viewId, shapedTextId, textRgba, fontSize, text };
        break;
      }
      case DownlinkOp.SetImage: {
        if (recLen < 24) return { ok: false, error: "RECORD_TRUNCATED" };
        const viewId = dv.getInt32(offset + 8, true);
        const requestId = dv.getInt32(offset + 12, true);
        const tintRgba = dv.getUint32(offset + 16, true);
        const units = dv.getInt32(offset + 20, true);
        if (viewId <= 0 || requestId < 0 || units < 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        const avail = recEnd - (offset + 24);
        if (units > Math.floor(avail / 2)) return { ok: false, error: "RECORD_TRUNCATED" };
        const byteLen = units * 2;
        if (align8(byteLen) !== avail) return { ok: false, error: "LENGTH_MISMATCH" };
        if (!checkZeroPad(u8, offset + 24 + byteLen, recEnd)) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const source = decodeUtf16LeStrict(dv, offset + 24, units);
        if (source === null) return { ok: false, error: "INVALID_UTF16" };
        op = { opcode, viewId, requestId, tintRgba, source };
        break;
      }
      case DownlinkOp.DestroyView: {
        if (recLen !== 16) return { ok: false, error: "LENGTH_MISMATCH" };
        const viewId = dv.getInt32(offset + 8, true);
        const reserved = dv.getInt32(offset + 12, true);
        if (reserved !== 0) return { ok: false, error: "NON_ZERO_RESERVED" };
        if (viewId <= 0) return { ok: false, error: "INVALID_PAYLOAD" };
        op = { opcode, viewId };
        break;
      }
      case DownlinkOp.SetScrollProps: {
        if (recLen !== 48) return { ok: false, error: "LENGTH_MISMATCH" };
        const viewId = dv.getInt32(offset + 8, true);
        const scrollFlags = dv.getInt32(offset + 12, true);
        if (viewId <= 0) return { ok: false, error: "INVALID_PAYLOAD" };
        if ((scrollFlags & ~SCROLL_FLAGS_VALID_MASK) !== 0) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const contentWidth = dv.getFloat64(offset + 16, true);
        const contentHeight = dv.getFloat64(offset + 24, true);
        const offsetX = dv.getFloat64(offset + 32, true);
        const offsetY = dv.getFloat64(offset + 40, true);
        if (
          !isFiniteDouble(contentWidth) ||
          contentWidth < 0 ||
          !isFiniteDouble(contentHeight) ||
          contentHeight < 0 ||
          !isFiniteDouble(offsetX) ||
          offsetX < 0 ||
          !isFiniteDouble(offsetY) ||
          offsetY < 0
        ) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = {
          opcode,
          viewId,
          scrollFlags,
          applyOffsetCorrection: (scrollFlags & SCROLL_FLAG_APPLY_OFFSET_CORRECTION) !== 0,
          horizontalEnabled: (scrollFlags & SCROLL_FLAG_HORIZONTAL_ENABLED) !== 0,
          verticalEnabled: (scrollFlags & SCROLL_FLAG_VERTICAL_ENABLED) !== 0,
          contentWidth: normalizeZero(contentWidth),
          contentHeight: normalizeZero(contentHeight),
          offsetX: normalizeZero(offsetX),
          offsetY: normalizeZero(offsetY),
        };
        break;
      }
      case DownlinkOp.SetTextInputProps: {
        if (recLen < 64) return { ok: false, error: "RECORD_TRUNCATED" };
        const viewId = dv.getInt32(offset + 8, true);
        const basisVersion = dv.getInt32(offset + 12, true);
        const selStart = dv.getInt32(offset + 16, true);
        const selEnd = dv.getInt32(offset + 20, true);
        const markedStart = dv.getInt32(offset + 24, true);
        const markedEnd = dv.getInt32(offset + 28, true);
        const inputFlags = dv.getInt32(offset + 32, true);
        const autofillKind = dv.getInt32(offset + 36, true);
        const textRgba = dv.getUint32(offset + 40, true);
        const kbRet = dv.getUint32(offset + 44, true);
        const fontSize = dv.getFloat64(offset + 48, true);
        const textUnits = dv.getInt32(offset + 56, true);
        const placeholderUnits = dv.getInt32(offset + 60, true);
        if (viewId <= 0 || basisVersion < 0 || textUnits < 0 || placeholderUnits < 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if ((inputFlags & ~TEXT_INPUT_FLAGS_VALID_MASK) !== 0 || (kbRet >>> 16) !== 0) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const keyboardType = kbRet & 0xff;
        const returnKeyType = (kbRet >>> 8) & 0xff;
        if (autofillKind < 0 || autofillKind > 4 || keyboardType > 5 || returnKeyType > 5) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if (!isFiniteDouble(fontSize) || fontSize <= 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        const avail = recEnd - (offset + 64);
        const availUnits = Math.floor(avail / 2);
        if (textUnits > availUnits || placeholderUnits > availUnits - textUnits) {
          return { ok: false, error: "RECORD_TRUNCATED" };
        }
        const totalStrBytes = (textUnits + placeholderUnits) * 2;
        if (align8(totalStrBytes) !== avail) return { ok: false, error: "LENGTH_MISMATCH" };
        if (!checkZeroPad(u8, offset + 64 + totalStrBytes, recEnd)) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const text = decodeUtf16LeStrict(dv, offset + 64, textUnits);
        const placeholder = decodeUtf16LeStrict(dv, offset + 64 + textUnits * 2, placeholderUnits);
        if (text === null || placeholder === null) {
          return { ok: false, error: "INVALID_UTF16" };
        }
        if (!validSelectionAndMarked(textUnits, selStart, selEnd, markedStart, markedEnd)) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = {
          opcode,
          viewId,
          basisVersion,
          selStart,
          selEnd,
          markedStart,
          markedEnd,
          inputFlags,
          focused: (inputFlags & TEXT_INPUT_FLAG_FOCUSED) !== 0,
          multiline: (inputFlags & TEXT_INPUT_FLAG_MULTILINE) !== 0,
          applyTextSelection: (inputFlags & TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION) !== 0,
          editable: (inputFlags & TEXT_INPUT_FLAG_EDITABLE) !== 0,
          secure: (inputFlags & TEXT_INPUT_FLAG_SECURE) !== 0,
          autocorrect: (inputFlags & TEXT_INPUT_FLAG_AUTOCORRECT) !== 0,
          autofillKind,
          keyboardType,
          returnKeyType,
          textRgba,
          fontSize,
          text,
          placeholder,
        };
        break;
      }
      case DownlinkOp.SetNavOverlayProps: {
        if (recLen !== 32) return { ok: false, error: "LENGTH_MISMATCH" };
        const viewId = dv.getInt32(offset + 8, true);
        const activePageViewId = dv.getInt32(offset + 12, true);
        const transactionId = dv.getInt32(offset + 16, true);
        const navFlags = dv.getInt32(offset + 20, true);
        const progress = dv.getFloat64(offset + 24, true);
        if (viewId <= 0 || activePageViewId < 0 || transactionId < 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if ((navFlags & ~NAV_FLAGS_VALID_MASK) !== 0) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        if (!isFiniteDouble(progress) || progress < 0 || progress > 1) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = {
          opcode,
          viewId,
          activePageViewId,
          transactionId,
          navFlags,
          modalA11yIsolate: (navFlags & NAV_FLAG_MODAL_A11Y_ISOLATE) !== 0,
          restoreFocus: (navFlags & NAV_FLAG_RESTORE_FOCUS) !== 0,
          sheetOpen: (navFlags & NAV_FLAG_SHEET_OPEN) !== 0,
          progress: normalizeZero(progress),
        };
        break;
      }
      case DownlinkOp.SetCanvasFrame: {
        if (recLen < 48) return { ok: false, error: "RECORD_TRUNCATED" };
        const viewId = dv.getInt32(offset + 8, true);
        const canvasFlags = dv.getInt32(offset + 12, true);
        const logicalWidth = dv.getFloat64(offset + 16, true);
        const logicalHeight = dv.getFloat64(offset + 24, true);
        const scale = dv.getFloat64(offset + 32, true);
        const idCount = dv.getInt32(offset + 40, true);
        const wireLen = dv.getInt32(offset + 44, true);
        if (viewId <= 0 || idCount < 0 || wireLen < 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if ((canvasFlags & ~CANVAS_FLAGS_VALID_MASK) !== 0) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        if (
          !isFiniteDouble(logicalWidth) ||
          logicalWidth <= 0 ||
          !isFiniteDouble(logicalHeight) ||
          logicalHeight <= 0 ||
          !isFiniteDouble(scale) ||
          scale <= 0
        ) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if (idCount > Math.floor((recLen - 48) / 4)) {
          return { ok: false, error: "RECORD_TRUNCATED" };
        }
        const idsRawLen = 48 + idCount * 4;
        const idsPaddedLen = align8(idsRawLen);
        if (wireLen !== 0 && (wireLen < LOCUS_WIRE_HEADER_BYTES || (wireLen & 7) !== 0)) {
          return { ok: false, error: "BAD_ALIGNMENT" };
        }
        if (idsPaddedLen + wireLen !== recLen) {
          return { ok: false, error: "LENGTH_MISMATCH" };
        }
        const activeTextIds = new Array(idCount);
        let prevId = 0;
        for (let i = 0; i < idCount; i++) {
          const tid = dv.getInt32(offset + 48 + i * 4, true);
          if (tid <= prevId || tid > MAX_SHAPED_TEXT_ID) {
            return { ok: false, error: "INVALID_PAYLOAD" };
          }
          activeTextIds[i] = tid;
          prevId = tid;
        }
        if (!checkZeroPad(u8, offset + idsRawLen, offset + idsPaddedLen)) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const wireBytes =
          wireLen > 0
            ? u8.subarray(offset + idsPaddedLen, offset + idsPaddedLen + wireLen)
            : new Uint8Array(0);
        if (!validateLocusWireHeader(wireBytes, activeTextIds)) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = {
          opcode,
          viewId,
          canvasFlags,
          fullRedraw: (canvasFlags & CANVAS_FLAG_FULL_REDRAW) !== 0,
          logicalWidth,
          logicalHeight,
          scale,
          activeTextIds,
          wireBytes,
        };
        break;
      }
      case DownlinkOp.SetCanvasA11yNodes: {
        if (recLen < 16) return { ok: false, error: "RECORD_TRUNCATED" };
        const viewId = dv.getInt32(offset + 8, true);
        const nodeCount = dv.getInt32(offset + 12, true);
        if (viewId <= 0 || nodeCount < 0) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        const decoded = decodeCanvasA11yNodes(u8, dv, offset + 16, recLen - 16, nodeCount);
        if (!decoded.ok) return decoded;
        op = { opcode, viewId, nodes: decoded.nodes };
        break;
      }
      case DownlinkOp.TriggerHaptic: {
        if (recLen !== 24) return { ok: false, error: "LENGTH_MISMATCH" };
        const viewId = dv.getInt32(offset + 8, true);
        const kind = dv.getInt32(offset + 12, true);
        const hapticSeq = dv.getInt32(offset + 16, true);
        const reserved = dv.getInt32(offset + 20, true);
        if (reserved !== 0) return { ok: false, error: "NON_ZERO_RESERVED" };
        if (viewId < 0 || hapticSeq <= 0 || kind < 1 || kind > 7) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = { opcode, viewId, kind, hapticSeq };
        break;
      }
      case DownlinkOp.RegisterImage: {
        if (recLen < 32) return { ok: false, error: "RECORD_TRUNCATED" };
        const imageId = dv.getInt32(offset + 8, true);
        const format = dv.getInt32(offset + 12, true);
        const width = dv.getInt32(offset + 16, true);
        const height = dv.getInt32(offset + 20, true);
        const byteLen = dv.getInt32(offset + 24, true);
        const reserved = dv.getInt32(offset + 28, true);
        if (reserved !== 0) return { ok: false, error: "NON_ZERO_RESERVED" };
        if (
          imageId <= 0 ||
          imageId > MAX_IMAGE_ID ||
          (format !== IMAGE_FORMAT_RGBA8 && format !== IMAGE_FORMAT_PNG)
        ) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if (byteLen <= 0 || byteLen > recLen - 32) {
          return { ok: false, error: "RECORD_TRUNCATED" };
        }
        if (align8(32 + byteLen) !== recLen) {
          return { ok: false, error: "LENGTH_MISMATCH" };
        }
        if (format === IMAGE_FORMAT_RGBA8) {
          if (
            width <= 0 ||
            width > MAX_IMAGE_DIM ||
            height <= 0 ||
            height > MAX_IMAGE_DIM ||
            width * height * 4 !== byteLen
          ) {
            return { ok: false, error: "INVALID_PAYLOAD" };
          }
        } else if (width < 0 || width > MAX_IMAGE_DIM || height < 0 || height > MAX_IMAGE_DIM || byteLen < 8) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        if (!checkZeroPad(u8, offset + 32 + byteLen, recEnd)) {
          return { ok: false, error: "NON_ZERO_RESERVED" };
        }
        const payload = u8.slice(offset + 32, offset + 32 + byteLen);
        op = { opcode, imageId, format, width, height, payload };
        break;
      }
      case DownlinkOp.UnregisterImage: {
        if (recLen !== 16) return { ok: false, error: "LENGTH_MISMATCH" };
        const imageId = dv.getInt32(offset + 8, true);
        const reserved = dv.getInt32(offset + 12, true);
        if (reserved !== 0) return { ok: false, error: "NON_ZERO_RESERVED" };
        if (imageId <= 0 || imageId > MAX_IMAGE_ID) {
          return { ok: false, error: "INVALID_PAYLOAD" };
        }
        op = { opcode, imageId };
        break;
      }
      default:
        return { ok: false, error: "UNKNOWN_OPCODE" };
    }

    const phase = opPhase(opcode);
    if (phase < lastPhase) {
      return { ok: false, error: "INVALID_OP_ORDER" };
    }
    lastPhase = phase;
    ops.push(op);
    offset = recEnd;
  }

  if (ops.length !== opCount) {
    return { ok: false, error: "OP_COUNT_MISMATCH" };
  }
  return { ok: true, header, ops };
}

export function encodeEvent(ev) {
  if (!ev || typeof ev !== "object") {
    throw new TypeError("encodeEvent requires an event object");
  }
  const hostGen = ev.hostGen | 0;
  const eventSeq = ev.eventSeq | 0;
  const viewId = ev.viewId | 0;
  const kind = ev.kind | 0;
  if (hostGen <= 0 || eventSeq <= 0) {
    throw new RangeError("hostGen and eventSeq must be positive Int32");
  }

  let totalBytes = 0;
  let aux = 0;
  let snapshotText = "";

  switch (kind) {
    case UplinkKind.Press:
    case UplinkKind.CanvasBackingLost:
    case UplinkKind.TextInputSubmit:
      if (viewId <= 0) throw new RangeError("viewId must be > 0");
      totalBytes = 32;
      break;
    case UplinkKind.PointerDown:
    case UplinkKind.PointerUp:
    case UplinkKind.PointerCancel:
      if (viewId <= 0 || !isFiniteDouble(ev.x) || !isFiniteDouble(ev.y)) {
        throw new RangeError("Invalid pointer event payload");
      }
      totalBytes = 48;
      break;
    case UplinkKind.ImageLoaded: {
      const reqId = ev.requestId | 0;
      if (viewId <= 0 || reqId <= 0 || !isFiniteDouble(ev.width) || ev.width < 0 || !isFiniteDouble(ev.height) || ev.height < 0) {
        throw new RangeError("Invalid ImageLoaded payload");
      }
      totalBytes = 48;
      aux = reqId;
      break;
    }
    case UplinkKind.ImageFailed: {
      const reqId = ev.requestId | 0;
      if (viewId <= 0 || reqId <= 0) throw new RangeError("Invalid ImageFailed payload");
      totalBytes = 32;
      aux = reqId;
      break;
    }
    case UplinkKind.EnvironmentChanged: {
      const darkMode = typeof ev.darkMode === "boolean" ? (ev.darkMode ? 1 : 0) : (ev.darkMode | 0);
      const kb = ev.keyboardInset === undefined ? 0 : ev.keyboardInset;
      const fs = ev.fontScale === undefined ? 1 : ev.fontScale;
      if (
        viewId !== 0 ||
        (darkMode !== 0 && darkMode !== 1) ||
        !isFiniteDouble(ev.width) ||
        ev.width <= 0 ||
        !isFiniteDouble(ev.height) ||
        ev.height <= 0 ||
        !isFiniteDouble(ev.scale) ||
        ev.scale <= 0 ||
        !isFiniteDouble(ev.safeTop ?? 0) ||
        (ev.safeTop ?? 0) < 0 ||
        !isFiniteDouble(ev.safeLeft ?? 0) ||
        (ev.safeLeft ?? 0) < 0 ||
        !isFiniteDouble(ev.safeBottom ?? 0) ||
        (ev.safeBottom ?? 0) < 0 ||
        !isFiniteDouble(ev.safeRight ?? 0) ||
        (ev.safeRight ?? 0) < 0 ||
        !isFiniteDouble(kb) ||
        kb < 0 ||
        !isFiniteDouble(fs) ||
        fs <= 0 ||
        fs > MAX_FONT_SCALE
      ) {
        throw new RangeError("Invalid EnvironmentChanged payload");
      }
      aux = darkMode;
      totalBytes = normalizeZero(kb) === 0 && fs === 1 ? 88 : 104;
      break;
    }
    case UplinkKind.ScrollChanged: {
      const scrollFlags = (ev.dragging ? SCROLL_EVENT_FLAG_DRAGGING : 0) | (ev.decelerating ? SCROLL_EVENT_FLAG_DECELERATING : 0);
      if (
        viewId <= 0 ||
        !isFiniteDouble(ev.offsetX ?? 0) ||
        (ev.offsetX ?? 0) < 0 ||
        !isFiniteDouble(ev.offsetY ?? 0) ||
        (ev.offsetY ?? 0) < 0 ||
        !isFiniteDouble(ev.viewportW ?? 0) ||
        (ev.viewportW ?? 0) < 0 ||
        !isFiniteDouble(ev.viewportH ?? 0) ||
        (ev.viewportH ?? 0) < 0
      ) {
        throw new RangeError("Invalid ScrollChanged payload");
      }
      aux = scrollFlags;
      totalBytes = 64;
      break;
    }
    case UplinkKind.TextInputSnapshot: {
      snapshotText = typeof ev.text === "string" ? ev.text : "";
      if (!validateJsUtf16(snapshotText)) {
        throw new RangeError("Invalid UTF-16 in TextInputSnapshot");
      }
      const ver = ev.version | 0;
      const selStart = ev.selStart | 0;
      const selEnd = ev.selEnd | 0;
      const markedStart = ev.markedStart === undefined ? -1 : (ev.markedStart | 0);
      const markedEnd = ev.markedEnd === undefined ? -1 : (ev.markedEnd | 0);
      if (viewId <= 0 || ver <= 0 || !validSelectionAndMarked(snapshotText.length, selStart, selEnd, markedStart, markedEnd)) {
        throw new RangeError("Invalid TextInputSnapshot payload");
      }
      totalBytes = align8(64 + snapshotText.length * 2);
      break;
    }
    case UplinkKind.TextInputFocus: {
      const focused = typeof ev.focused === "boolean" ? (ev.focused ? 1 : 0) : (ev.focused | 0);
      if (viewId <= 0 || (focused !== 0 && focused !== 1)) {
        throw new RangeError("Invalid TextInputFocus payload");
      }
      totalBytes = 40;
      break;
    }
    case UplinkKind.NavTransaction: {
      const phase = ev.phase | 0;
      const txId = ev.transactionId | 0;
      const progress = ev.progress ?? 0;
      if (viewId <= 0 || txId <= 0 || phase < 1 || phase > 4 || !isFiniteDouble(progress) || progress < 0 || progress > 1) {
        throw new RangeError("Invalid NavTransaction payload");
      }
      aux = phase;
      totalBytes = 48;
      break;
    }
    case UplinkKind.CanvasA11yAction: {
      const action = ev.action | 0;
      const itemId = ev.itemId | 0;
      if (viewId <= 0 || itemId <= 0 || action < 1 || action > 4) {
        throw new RangeError("Invalid CanvasA11yAction payload");
      }
      aux = action;
      totalBytes = 40;
      break;
    }
    default:
      throw new RangeError(`Unknown UplinkKind: ${kind}`);
  }

  const buf = new ArrayBuffer(totalBytes);
  const u8 = new Uint8Array(buf);
  const dv = new DataView(buf);
  dv.setUint32(0, UPLINK_MAGIC, true);
  dv.setInt32(4, PROTOCOL_VERSION, true);
  dv.setUint32(8, totalBytes, true);
  dv.setInt32(12, hostGen, true);
  dv.setInt32(16, eventSeq, true);
  dv.setInt32(20, viewId, true);
  dv.setInt32(24, kind, true);
  dv.setInt32(28, aux, true);

  switch (kind) {
    case UplinkKind.PointerDown:
    case UplinkKind.PointerUp:
    case UplinkKind.PointerCancel:
      dv.setFloat64(32, normalizeZero(ev.x), true);
      dv.setFloat64(40, normalizeZero(ev.y), true);
      break;
    case UplinkKind.ImageLoaded:
      dv.setFloat64(32, normalizeZero(ev.width), true);
      dv.setFloat64(40, normalizeZero(ev.height), true);
      break;
    case UplinkKind.EnvironmentChanged:
      dv.setFloat64(32, ev.width, true);
      dv.setFloat64(40, ev.height, true);
      dv.setFloat64(48, ev.scale, true);
      dv.setFloat64(56, normalizeZero(ev.safeTop ?? 0), true);
      dv.setFloat64(64, normalizeZero(ev.safeLeft ?? 0), true);
      dv.setFloat64(72, normalizeZero(ev.safeBottom ?? 0), true);
      dv.setFloat64(80, normalizeZero(ev.safeRight ?? 0), true);
      if (totalBytes === 104) {
        dv.setFloat64(88, normalizeZero(ev.keyboardInset ?? 0), true);
        dv.setFloat64(96, ev.fontScale ?? 1, true);
      }
      break;
    case UplinkKind.ScrollChanged:
      dv.setFloat64(32, normalizeZero(ev.offsetX ?? 0), true);
      dv.setFloat64(40, normalizeZero(ev.offsetY ?? 0), true);
      dv.setFloat64(48, normalizeZero(ev.viewportW ?? 0), true);
      dv.setFloat64(56, normalizeZero(ev.viewportH ?? 0), true);
      break;
    case UplinkKind.TextInputSnapshot: {
      const focused = ev.focused ? TEXT_INPUT_EVENT_FLAG_FOCUSED : 0;
      dv.setInt32(32, ev.version | 0, true);
      dv.setInt32(36, ev.selStart | 0, true);
      dv.setInt32(40, ev.selEnd | 0, true);
      dv.setInt32(44, ev.markedStart === undefined ? -1 : (ev.markedStart | 0), true);
      dv.setInt32(48, ev.markedEnd === undefined ? -1 : (ev.markedEnd | 0), true);
      dv.setInt32(52, focused, true);
      dv.setInt32(56, snapshotText.length, true);
      dv.setInt32(60, 0, true);
      for (let i = 0; i < snapshotText.length; i++) {
        dv.setUint16(64 + i * 2, snapshotText.charCodeAt(i), true);
      }
      break;
    }
    case UplinkKind.TextInputFocus:
      dv.setInt32(32, ev.focused ? 1 : 0, true);
      dv.setInt32(36, 0, true);
      break;
    case UplinkKind.NavTransaction:
      dv.setInt32(32, ev.transactionId | 0, true);
      dv.setInt32(36, 0, true);
      dv.setFloat64(40, normalizeZero(ev.progress ?? 0), true);
      break;
    case UplinkKind.CanvasA11yAction:
      dv.setInt32(32, ev.itemId | 0, true);
      dv.setInt32(36, 0, true);
      break;
    default:
      break;
  }

  return u8;
}
