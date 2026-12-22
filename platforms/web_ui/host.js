import {
  ARIA_ROLE_BY_CODE,
  CANVAS_A11Y_ACTION_ACTIVATE,
  CANVAS_A11Y_ACTION_CODE_ACTIVATE,
  CANVAS_A11Y_ACTION_CODE_DECREMENT,
  CANVAS_A11Y_ACTION_CODE_DELETE,
  CANVAS_A11Y_ACTION_CODE_INCREMENT,
  CANVAS_A11Y_ACTION_DECREMENT,
  CANVAS_A11Y_ACTION_DELETE,
  CANVAS_A11Y_ACTION_INCREMENT,
  CANVAS_ARBITRATION_CAPTURED,
  CANVAS_ARBITRATION_CONSUMED,
  CANVAS_ARBITRATION_PREVENT_PARENT,
  CANVAS_POINTER_CANCEL,
  CANVAS_POINTER_DOWN,
  CANVAS_POINTER_MOVE,
  CANVAS_POINTER_UP,
  DownlinkOp,
  IMAGE_FORMAT_PNG,
  IMAGE_FORMAT_RGBA8,
  MAX_FONT_SCALE,
  MAX_IMAGE_ID,
  NavTransactionPhase,
  UplinkKind,
  VIEW_KIND_NAMES,
  ViewKind,
  encodeEvent,
  rgbaToCss,
  validateAndDecodeFrame,
  validateAssetRelativePath,
} from "./wire.js";
import { BASIS_FONT_STACK, createTextMeasurer } from "./text_measurer.js";
import {
  applyLocusFrameToBacking,
  createCanvasBackingState,
  resetCanvasBackingState,
} from "./locus_canvas.js";

const KEYBOARD_TYPE_INPUTMODE = Object.freeze({
  0: "text",
  1: "email",
  2: "numeric",
  3: "decimal",
  4: "tel",
  5: "url",
});

const RETURN_KEY_HINT = Object.freeze({
  0: "",
  1: "done",
  2: "go",
  3: "next",
  4: "search",
  5: "send",
});

const AUTOFILL_AUTOCOMPLETE = Object.freeze({
  0: "off",
  1: "one-time-code",
  2: "username",
  3: "current-password",
  4: "email",
});

const CRC32_TABLE = (() => {
  const tbl = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) !== 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    tbl[i] = c >>> 0;
  }
  return tbl;
})();

function crc32(bytes, start = 0, len = bytes.length - start) {
  let c = 0xffffffff;
  const end = start + len;
  for (let i = start; i < end; i++) {
    c = CRC32_TABLE[(c ^ bytes[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function adler32(bytes) {
  let s1 = 1;
  let s2 = 0;
  for (let i = 0; i < bytes.length; i++) {
    s1 = (s1 + bytes[i]) % 65521;
    s2 = (s2 + s1) % 65521;
  }
  return ((s2 << 16) | s1) >>> 0;
}

function writeU32Be(out, off, val) {
  out[off] = (val >>> 24) & 0xff;
  out[off + 1] = (val >>> 16) & 0xff;
  out[off + 2] = (val >>> 8) & 0xff;
  out[off + 3] = val & 0xff;
}

function makePngChunk(typeStr, data) {
  const out = new Uint8Array(12 + data.length);
  writeU32Be(out, 0, data.length);
  for (let i = 0; i < 4; i++) out[4 + i] = typeStr.charCodeAt(i);
  out.set(data, 8);
  const crc = crc32(out, 4, 4 + data.length);
  writeU32Be(out, 8 + data.length, crc);
  return out;
}

export function encodeRgba8ToPng(width, height, rgba) {
  const rowBytes = width * 4;
  const raw = new Uint8Array(height * (1 + rowBytes));
  for (let y = 0; y < height; y++) {
    const dst = y * (1 + rowBytes);
    raw[dst] = 0; // filter: None
    raw.set(rgba.subarray(y * rowBytes, y * rowBytes + rowBytes), dst + 1);
  }
  const maxBlock = 65535;
  const numBlocks = Math.max(1, Math.ceil(raw.length / maxBlock));
  const zlibLen = 2 + raw.length + numBlocks * 5 + 4;
  const zlib = new Uint8Array(zlibLen);
  zlib[0] = 0x78;
  zlib[1] = 0x01;
  let pos = 2;
  let srcOff = 0;
  for (let b = 0; b < numBlocks; b++) {
    const rem = raw.length - srcOff;
    const len = Math.min(maxBlock, rem);
    const isFinal = b === numBlocks - 1 ? 1 : 0;
    zlib[pos++] = isFinal;
    zlib[pos++] = len & 0xff;
    zlib[pos++] = (len >>> 8) & 0xff;
    const nlen = (~len) & 0xffff;
    zlib[pos++] = nlen & 0xff;
    zlib[pos++] = (nlen >>> 8) & 0xff;
    zlib.set(raw.subarray(srcOff, srcOff + len), pos);
    pos += len;
    srcOff += len;
  }
  writeU32Be(zlib, pos, adler32(raw));

  const sig = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const ihdrData = new Uint8Array(13);
  writeU32Be(ihdrData, 0, width);
  writeU32Be(ihdrData, 4, height);
  ihdrData[8] = 8; // bit depth
  ihdrData[9] = 6; // RGBA
  ihdrData[10] = 0;
  ihdrData[11] = 0;
  ihdrData[12] = 0;
  const ihdr = makePngChunk("IHDR", ihdrData);
  const idat = makePngChunk("IDAT", zlib);
  const iend = makePngChunk("IEND", new Uint8Array(0));
  const png = new Uint8Array(sig.length + ihdr.length + idat.length + iend.length);
  let off = 0;
  for (const part of [sig, ihdr, idat, iend]) {
    png.set(part, off);
    off += part.length;
  }
  return png;
}

function encodeAssetUrl(baseUrl, relPath) {
  const prefix = baseUrl.endsWith("/") ? baseUrl : `${baseUrl}/`;
  const encoded = relPath.split("/").map((seg) => encodeURIComponent(seg)).join("/");
  return `${prefix}${encoded}`;
}

function parseStrictPositiveInt(str, maxVal) {
  if (!/^[1-9][0-9]*$/.test(str)) return -1;
  const n = Number(str);
  if (!Number.isSafeInteger(n) || n <= 0 || n > maxVal) return -1;
  return n;
}

function clampDouble(v, lo, hi) {
  if (!Number.isFinite(v)) return lo;
  return Math.max(lo, Math.min(hi, v));
}

function textAlignToCss(code) {
  if (code === 1) return "center";
  if (code === 2) return "right";
  return "left";
}

function defaultPointerEventsForKind(kind) {
  return (
    kind === ViewKind.Button ||
    kind === ViewKind.TextField ||
    kind === ViewKind.MultilineTextField ||
    kind === ViewKind.ScrollView ||
    kind === ViewKind.CanvasView
  );
}

function tagNameForViewKind(kind) {
  switch (kind) {
    case ViewKind.Button:
      return "button";
    case ViewKind.TextField:
      return "input";
    case ViewKind.MultilineTextField:
      return "textarea";
    case ViewKind.CanvasView:
      return "div";
    default:
      return "div";
  }
}

export function createBasisWebHost(options = {}) {
  const {
    container,
    doc = typeof document !== "undefined" ? document : null,
    win = typeof globalThis !== "undefined" ? globalThis : null,
    createCanvas = null,
    disableSegmenter = false,
    assetBaseUrl = "/__assets/",
    urlApi = typeof URL !== "undefined" ? URL : null,
    blobFactory = typeof Blob !== "undefined" ? (parts, opts) => new Blob(parts, opts) : null,
    bridge: initialBridge = null,
    onEventSent = null,
    getVisualScale = null,
    onFrameCommitted = null,
    onScrollChanged = null,
  } = options;

  function resolveVisualScale() {
    if (typeof getVisualScale === "function") {
      const s = getVisualScale();
      if (typeof s === "number" && Number.isFinite(s) && s > 0) {
        return s;
      }
    }
    return 1;
  }

  if (!container) {
    throw new TypeError("createBasisWebHost requires a container element");
  }
  if (!doc) {
    throw new TypeError("createBasisWebHost requires a document implementation");
  }

  const measurer = createTextMeasurer({ createCanvas, doc, disableSegmenter });
  let bridge = initialBridge;
  let instanceId = 0;
  let hostGen = 1;
  let lastSeq = 0;
  let nextEventSeq = 1;
  let acceptedFrames = 0;
  let rejectedFrames = 0;
  let lastFrameOps = 0;
  let rejectNext = false;
  let disposed = false;
  let isReplayingEvent = false;
  let assetCacheBust = 0;
  let currentEnv = {
    width: 390,
    height: 844,
    scale: 1,
    darkMode: false,
    safeTop: 0,
    safeLeft: 0,
    safeBottom: 0,
    safeRight: 0,
    keyboardInset: 0,
    fontScale: 1,
  };

  let lastHapticSeq = 0;
  let lastHapticKind = 0;
  let hapticCount = 0;

  let rafScheduled = false;
  let rafId = 0;
  let rafUseTimeout = false;
  let rafSchedulesTotal = 0;
  let rafFlushesTotal = 0;

  const views = new Map();
  let rootChildren = [];
  const registeredImages = new Map();
  const activeObjectUrls = new Set();
  const pendingTimers = new Set();
  const nextNavTxByViewId = new Map();
  let activeNavGesture = null;
  let suppressNextDragClickView = null;
  let suppressNextDragClickTimer = null;
  let lastHandledGestureMoveEvent = null;
  let lastHandledGestureEndEvent = null;
  let lastHandledEscapeEvent = null;
  let nextImageRegSeq = 1;
  let focusedTextViewId = 0;

  let staleImageCallbacksIgnored = 0;
  let externalImageBlockedCount = 0;
  let scrollEchoesSuppressed = 0;
  let scrollEventsSent = 0;
  let textWritesApplied = 0;
  let textStaleWritesIgnored = 0;
  let textComposingWritesIgnored = 0;
  let textSubmitsSent = 0;
  let blurOnTapCount = 0;
  let blurOnScrollCount = 0;
  let navTransactionsSent = 0;
  let focusRestoreCount = 0;
  let canvasPointerCalls = 0;
  let canvasBackingLostCount = 0;
  let canvasA11yActionsSent = 0;
  let canvasBlockedScrollTransitions = 0;

  function scheduleTimeout(fn, delayMs = 0) {
    const setT = win && typeof win.setTimeout === "function" ? win.setTimeout : setTimeout;
    const clearT = win && typeof win.clearTimeout === "function" ? win.clearTimeout : clearTimeout;
    const handle = { id: 0, cleared: false, clearT };
    handle.id = setT(() => {
      pendingTimers.delete(handle);
      if (handle.cleared || disposed) return;
      fn();
    }, delayMs);
    pendingTimers.add(handle);
    return handle;
  }

  function cancelTimeoutHandle(handle) {
    if (!handle || handle.cleared) return;
    handle.cleared = true;
    pendingTimers.delete(handle);
    try {
      handle.clearT(handle.id);
    } catch {
      // Ignore stub clearTimeout errors.
    }
  }

  function clearAllPendingTimers() {
    for (const h of Array.from(pendingTimers)) {
      cancelTimeoutHandle(h);
    }
  }

  function createObjectUrlForBytes(bytes, mimeType) {
    if (!urlApi || typeof urlApi.createObjectURL !== "function" || typeof blobFactory !== "function") {
      return null;
    }
    try {
      const blob = blobFactory([bytes], { type: mimeType });
      const url = urlApi.createObjectURL(blob);
      if (typeof url === "string" && url.length > 0) {
        activeObjectUrls.add(url);
        return url;
      }
    } catch {
      // Fall through to null.
    }
    return null;
  }

  function revokeUrlSafe(url) {
    if (!url) return;
    activeObjectUrls.delete(url);
    if (urlApi && typeof urlApi.revokeObjectURL === "function") {
      try {
        urlApi.revokeObjectURL(url);
      } catch {
        // Ignore stub revoke errors.
      }
    }
  }

  function clearImageDecodeHandles(img) {
    if (!img) return;
    if (img.decodeImg) {
      img.decodeImg.onload = null;
      img.decodeImg.onerror = null;
      img.decodeImg = null;
    }
    img.decodedSource = null;
    img.decoded = false;
  }

  function clearRegisteredImages() {
    for (const img of registeredImages.values()) {
      clearImageDecodeHandles(img);
      if (img.objectUrl) revokeUrlSafe(img.objectUrl);
      img.objectUrl = null;
    }
    registeredImages.clear();
  }

  function buildRgba8CanvasSource(entry) {
    if (!entry || entry.format !== IMAGE_FORMAT_RGBA8 || !entry.payload) return null;
    if (entry.width <= 0 || entry.height <= 0) return null;
    const c = createCanvasElement();
    if (c && typeof c.getContext === "function") {
      c.width = entry.width;
      c.height = entry.height;
      const ctx = c.getContext("2d");
      if (ctx && typeof ctx.createImageData === "function" && typeof ctx.putImageData === "function") {
        const imgData = ctx.createImageData(entry.width, entry.height);
        if (imgData && imgData.data && imgData.data.length === entry.payload.byteLength) {
          imgData.data.set(entry.payload);
          ctx.putImageData(imgData, 0, 0);
          return c;
        }
      }
    }
    return {
      kind: "rgba8",
      width: entry.width,
      height: entry.height,
      data: entry.payload,
    };
  }

  function resolveCanvasImage(imageId) {
    const entry = registeredImages.get(imageId | 0);
    if (!entry) return { ready: false, pending: false };
    if (entry.format === IMAGE_FORMAT_RGBA8) {
      if (!entry.decodedSource) {
        entry.decodedSource = buildRgba8CanvasSource(entry);
        entry.decoded = Boolean(entry.decodedSource);
      }
      return entry.decodedSource
        ? { ready: true, source: entry.decodedSource, width: entry.width, height: entry.height }
        : { ready: false, pending: false };
    }
    if (entry.format === IMAGE_FORMAT_PNG) {
      if (entry.decoded && entry.decodedSource) {
        return {
          ready: true,
          source: entry.decodedSource,
          width: entry.decodedWidth || entry.width,
          height: entry.decodedHeight || entry.height,
        };
      }
      if (entry.decodeFailed) return { ready: false, pending: false };
      return { ready: false, pending: true };
    }
    return { ready: false, pending: false };
  }

  function redrawCanvasFromCache(view) {
    if (!view || view.detached || !view.canvasBacking) return;
    const pf = view.canvasBacking.pendingFrame;
    if (!pf || !pf.wireBytes || pf.wireBytes.byteLength === 0) return;
    // Fence against retired activeTextIds if a newer frame changed held text set (`DEF-03`).
    const heldSet = new Set(view.canvasHeldTextIds);
    for (const tid of pf.activeTextIds) {
      if (tid > 0 && !heldSet.has(tid)) {
        view.canvasBacking.pendingImageIds.clear();
        view.canvasBacking.pendingFrame = null;
        return;
      }
    }
    const res = applyLocusFrameToBacking(
      view.canvasBacking,
      {
        logicalWidth: pf.logicalWidth,
        logicalHeight: pf.logicalHeight,
        scale: pf.scale,
        fullRedraw: Boolean(pf.fullRedraw),
        activeTextIds: pf.activeTextIds,
        wireBytes: pf.wireBytes,
      },
      {
        createCanvas: createCanvasElement,
        measurer,
        resolveImage: resolveCanvasImage,
      }
    );
    if (res.ok) {
      view.el.setAttribute("data-canvas-render-count", String(view.canvasBacking.renderCount));
    }
  }

  function startCanvasPngDecode(entry) {
    if (!entry || entry.format !== IMAGE_FORMAT_PNG) return;
    if (!doc || typeof doc.createElement !== "function") return;
    if (!entry.objectUrl) return;
    let img = null;
    try {
      img = doc.createElement("img");
    } catch {
      return;
    }
    if (!img) return;
    const capturedId = entry.imageId;
    const capturedSeq = entry.regSeq;
    entry.decodeImg = img;
    entry.decoded = false;
    entry.decodeFailed = false;
    img.onload = () => {
      if (disposed) return;
      const cur = registeredImages.get(capturedId);
      if (!cur || cur.regSeq !== capturedSeq) return;
      cur.decoded = true;
      cur.decodedSource = img;
      cur.decodedWidth = img.naturalWidth > 0 ? img.naturalWidth : cur.width;
      cur.decodedHeight = img.naturalHeight > 0 ? img.naturalHeight : cur.height;
      cur.decodeImg = null;
      img.onload = null;
      img.onerror = null;
      for (const v of views.values()) {
        if (
          v.kind === ViewKind.CanvasView &&
          v.canvasBacking &&
          v.canvasBacking.pendingImageIds.has(capturedId)
        ) {
          redrawCanvasFromCache(v);
        }
      }
    };
    img.onerror = () => {
      if (disposed) return;
      const cur = registeredImages.get(capturedId);
      if (!cur || cur.regSeq !== capturedSeq) return;
      cur.decodeFailed = true;
      cur.decodeImg = null;
      img.onload = null;
      img.onerror = null;
    };
    img.src = entry.objectUrl;
  }

  function releaseCanvasScrollLocks(view) {
    if (!view || !view.canvasBlockedScrollAncestors) return;
    for (const anc of view.canvasBlockedScrollAncestors) {
      if (anc.canvasPreemptCount > 0) {
        anc.canvasPreemptCount -= 1;
        canvasBlockedScrollTransitions += 1;
      }
      if (anc.canvasPreemptCount === 0 && anc.el && anc.el.style) {
        anc.el.style.touchAction = anc.canvasSavedTouchAction || "";
        if (typeof anc.el.removeAttribute === "function") {
          anc.el.removeAttribute("data-canvas-scroll-locked");
        }
      }
    }
    view.canvasBlockedScrollAncestors.clear();
  }

  function lockCanvasScrollAncestors(view) {
    if (!view || !view.canvasBlockedScrollAncestors) return;
    let curId = view.parentId;
    let guard = 0;
    while (curId > 0 && guard < 1024) {
      const anc = views.get(curId);
      if (!anc) break;
      if (anc.kind === ViewKind.ScrollView && !view.canvasBlockedScrollAncestors.has(anc)) {
        view.canvasBlockedScrollAncestors.add(anc);
        if (anc.canvasPreemptCount === 0 && anc.el && anc.el.style) {
          anc.canvasSavedTouchAction = anc.el.style.touchAction || "";
          anc.el.style.touchAction = "none";
          if (typeof anc.el.setAttribute === "function") {
            anc.el.setAttribute("data-canvas-scroll-locked", "true");
          }
        }
        anc.canvasPreemptCount += 1;
        canvasBlockedScrollTransitions += 1;
      }
      curId = anc.parentId;
      guard += 1;
    }
  }

  function syncCanvasScrollLocks(view) {
    if (!view || view.kind !== ViewKind.CanvasView) return;
    let anyPreventing = false;
    for (const rec of view.activeCanvasPointers.values()) {
      if (rec.preventing) {
        anyPreventing = true;
        break;
      }
    }
    if (anyPreventing) {
      lockCanvasScrollAncestors(view);
    } else {
      releaseCanvasScrollLocks(view);
    }
  }

  function releaseAllCanvasPointers(view, notifyBridge = false) {
    if (!view || view.kind !== ViewKind.CanvasView) return;
    const entries = Array.from(view.activeCanvasPointers.entries());
    view.activeCanvasPointers.clear();
    for (const [domId, rec] of entries) {
      if (rec.captured && typeof view.el.releasePointerCapture === "function") {
        try {
          view.el.releasePointerCapture(domId);
        } catch {
          // Synthetic/detached elements may throw NotFoundError.
        }
      }
      if (
        notifyBridge &&
        !disposed &&
        !view.detached &&
        bridge &&
        typeof bridge.canvasPointer === "function" &&
        instanceId > 0
      ) {
        canvasPointerCalls += 1;
        bridge.canvasPointer(
          instanceId,
          hostGen,
          view.viewId,
          rec.basisPointerId,
          CANVAS_POINTER_CANCEL,
          0,
          0
        );
      }
    }
    releaseCanvasScrollLocks(view);
  }

  function handleCanvasPointer(view, ev, kindCode) {
    if (disposed || !view || view.detached || isInIsolatedSubtree(view)) return;
    const domId = ev && typeof ev.pointerId === "number" ? ev.pointerId : 0;
    const isEnd = kindCode === CANVAS_POINTER_UP || kindCode === CANVAS_POINTER_CANCEL;
    let rec = view.activeCanvasPointers.get(domId);

    if (kindCode === CANVAS_POINTER_DOWN) {
      // Recover gracefully if an uncaptured pointer missed its previous release (`DEF-01`).
      if (rec) {
        handleCanvasPointer(view, { pointerId: domId, target: view.el }, CANVAS_POINTER_CANCEL);
      }
      const tgt = ev && ev.target ? ev.target : view.el;
      if (!isElementInsideInteractiveFocusTarget(tgt)) {
        blurActiveTextInput("tap");
      }
      const basisPointerId = view.canvasNextPointerId++;
      rec = {
        domId,
        basisPointerId,
        captured: false,
        preventing: false,
      };
      view.activeCanvasPointers.set(domId, rec);
    } else if (!rec) {
      return;
    }

    const pt = computeLocalPoint(view, ev);
    if (isEnd) {
      view.activeCanvasPointers.delete(domId);
    }

    let mask = 0;
    if (bridge && typeof bridge.canvasPointer === "function" && instanceId > 0) {
      canvasPointerCalls += 1;
      mask =
        bridge.canvasPointer(
          instanceId,
          hostGen,
          view.viewId,
          rec.basisPointerId,
          kindCode,
          pt.x,
          pt.y
        ) | 0;
    }

    if (mask < 0) {
      if (rec.captured && typeof view.el.releasePointerCapture === "function") {
        try {
          view.el.releasePointerCapture(domId);
        } catch {
          // Ignore release errors for synthetic events.
        }
      }
      view.activeCanvasPointers.delete(domId);
      syncCanvasScrollLocks(view);
      return;
    }

    if ((mask & CANVAS_ARBITRATION_CONSUMED) !== 0) {
      if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
    }
    if (!isEnd && (mask & CANVAS_ARBITRATION_CAPTURED) !== 0) {
      rec.captured = true;
      if (typeof view.el.setPointerCapture === "function") {
        try {
          view.el.setPointerCapture(domId);
        } catch {
          // Synthetic/detached events may throw NotFoundError.
        }
      }
    }
    if (!isEnd && (mask & CANVAS_ARBITRATION_PREVENT_PARENT) !== 0) {
      rec.preventing = true;
      if (ev && typeof ev.preventDefault === "function") ev.preventDefault();
      if (activeNavGesture) {
        const g = activeNavGesture;
        activeNavGesture = null;
        if (g.startedTx) cancelNavTransaction(g.view);
      }
    } else if (!isEnd) {
      rec.preventing = false;
    }
    if (
      kindCode === CANVAS_POINTER_DOWN &&
      activeNavGesture &&
      ((mask & CANVAS_ARBITRATION_PREVENT_PARENT) !== 0 ||
        (mask & CANVAS_ARBITRATION_CONSUMED) !== 0)
    ) {
      const g = activeNavGesture;
      activeNavGesture = null;
      if (g.startedTx) cancelNavTransaction(g.view);
    }

    if (isEnd && rec.captured && typeof view.el.releasePointerCapture === "function") {
      try {
        view.el.releasePointerCapture(domId);
      } catch {
        // Ignore release errors for synthetic events.
      }
    }

    syncCanvasScrollLocks(view);

    if (mask !== 0 || isEnd) {
      requestFrame(instanceId);
    }
  }

  function canvasActionBitToCode(bit) {
    if (bit === CANVAS_A11Y_ACTION_ACTIVATE) return CANVAS_A11Y_ACTION_CODE_ACTIVATE;
    if (bit === CANVAS_A11Y_ACTION_INCREMENT) return CANVAS_A11Y_ACTION_CODE_INCREMENT;
    if (bit === CANVAS_A11Y_ACTION_DECREMENT) return CANVAS_A11Y_ACTION_CODE_DECREMENT;
    if (bit === CANVAS_A11Y_ACTION_DELETE) return CANVAS_A11Y_ACTION_CODE_DELETE;
    return 0;
  }

  function triggerCanvasA11yAction(viewId, itemId, actionCode) {
    if (disposed) return false;
    const vid = viewId | 0;
    const iid = itemId | 0;
    const act = actionCode | 0;
    const v = views.get(vid);
    if (!v || v.detached || v.kind !== ViewKind.CanvasView) return false;
    if (iid <= 0 || act < 1 || act > 4) return false;
    const ok = sendEvent(UplinkKind.CanvasA11yAction, vid, {
      itemId: iid,
      action: act,
    });
    if (ok) {
      canvasA11yActionsSent += 1;
      requestFrame(instanceId);
    }
    return ok;
  }

  function triggerCanvasBackingLost(targetViewId = 0) {
    if (disposed) return 0;
    const tid = targetViewId | 0;
    let count = 0;
    for (const v of views.values()) {
      if (v.detached || v.kind !== ViewKind.CanvasView) continue;
      if (tid > 0 && v.viewId !== tid) continue;
      releaseAllCanvasPointers(v, true);
      resetCanvasBackingState(v.canvasBacking);
      v.canvasBacking.backingLostCount += 1;
      v.el.setAttribute("data-canvas-backing-lost", "true");
      v.el.setAttribute("data-canvas-backing-width", "0");
      v.el.setAttribute("data-canvas-backing-height", "0");
      const sent = sendEvent(UplinkKind.CanvasBackingLost, v.viewId);
      if (sent) {
        canvasBackingLostCount += 1;
        count += 1;
      }
    }
    if (count > 0) {
      requestFrame(instanceId);
    }
    return count;
  }

  function clearCanvasA11yDom(view) {
    if (!view || !view.canvasA11yEls) return;
    for (const rec of view.canvasA11yEls.values()) {
      if (rec.el && typeof rec.el.removeEventListener === "function" && rec.onKeyDown) {
        rec.el.removeEventListener("keydown", rec.onKeyDown);
      }
      if (rec.el && rec.el.parentNode && typeof rec.el.parentNode.removeChild === "function") {
        rec.el.parentNode.removeChild(rec.el);
      }
    }
    view.canvasA11yEls.clear();
  }

  function syncCanvasA11yNodesDom(view, nodes) {
    if (!view || view.kind !== ViewKind.CanvasView) return;
    const nextNodes = Array.isArray(nodes) ? nodes.slice() : [];
    view.canvasA11yNodes = nextNodes;
    view.el.setAttribute("data-canvas-a11y-count", String(nextNodes.length));
    const layer = view.canvasA11yLayerEl;
    if (!layer || !view.canvasA11yEls) return;

    const keepIds = new Set();
    for (const node of nextNodes) {
      keepIds.add(node.itemId);
    }
    for (const [itemId, rec] of Array.from(view.canvasA11yEls.entries())) {
      if (!keepIds.has(itemId)) {
        if (rec.el && typeof rec.el.removeEventListener === "function" && rec.onKeyDown) {
          rec.el.removeEventListener("keydown", rec.onKeyDown);
        }
        if (rec.el && rec.el.parentNode === layer && typeof layer.removeChild === "function") {
          layer.removeChild(rec.el);
        }
        view.canvasA11yEls.delete(itemId);
      }
    }

    for (const node of nextNodes) {
      let rec = view.canvasA11yEls.get(node.itemId);
      if (!rec) {
        const el = doc.createElement("div");
        if (el.classList && typeof el.classList.add === "function") {
          el.classList.add("basis-canvas-a11y-node");
        }
        el.style.position = "absolute";
        el.style.pointerEvents = "none";
        el.setAttribute("tabindex", "0");
        el.setAttribute("data-canvas-a11y-item-id", String(node.itemId));
        const onKeyDown = (ev) => {
          if (disposed || view.detached || isInIsolatedSubtree(view) || !ev) return;
          const curNode = view.canvasA11yNodes.find((n) => n.itemId === node.itemId);
          if (!curNode) return;
          let actionCode = 0;
          if (ev.key === "Enter" || ev.key === " ") {
            if ((curNode.actionsMask & CANVAS_A11Y_ACTION_ACTIVATE) !== 0) {
              actionCode = canvasActionBitToCode(CANVAS_A11Y_ACTION_ACTIVATE);
            }
          } else if (ev.key === "ArrowUp") {
            if ((curNode.actionsMask & CANVAS_A11Y_ACTION_INCREMENT) !== 0) {
              actionCode = canvasActionBitToCode(CANVAS_A11Y_ACTION_INCREMENT);
            }
          } else if (ev.key === "ArrowDown") {
            if ((curNode.actionsMask & CANVAS_A11Y_ACTION_DECREMENT) !== 0) {
              actionCode = canvasActionBitToCode(CANVAS_A11Y_ACTION_DECREMENT);
            }
          } else if (ev.key === "Delete" || ev.key === "Backspace") {
            if ((curNode.actionsMask & CANVAS_A11Y_ACTION_DELETE) !== 0) {
              actionCode = canvasActionBitToCode(CANVAS_A11Y_ACTION_DELETE);
            }
          }
          if (actionCode > 0) {
            if (typeof ev.preventDefault === "function") ev.preventDefault();
            if (typeof ev.stopPropagation === "function") ev.stopPropagation();
            triggerCanvasA11yAction(view.viewId, curNode.itemId, actionCode);
          }
        };
        if (typeof el.addEventListener === "function") {
          el.addEventListener("keydown", onKeyDown);
        }
        if (typeof layer.appendChild === "function") {
          layer.appendChild(el);
        }
        rec = { el, onKeyDown };
        view.canvasA11yEls.set(node.itemId, rec);
      }

      const el = rec.el;
      el.style.left = `${node.x}px`;
      el.style.top = `${node.y}px`;
      el.style.width = `${node.width}px`;
      el.style.height = `${node.height}px`;
      el.style.pointerEvents = "none";
      const ariaRole = ARIA_ROLE_BY_CODE[node.role] || "";
      if (ariaRole) {
        el.setAttribute("role", ariaRole);
      } else {
        el.removeAttribute("role");
      }
      if (node.label) {
        el.setAttribute("aria-label", node.label);
      } else {
        el.removeAttribute("aria-label");
      }
      if (node.value) {
        el.setAttribute("aria-valuetext", node.value);
      } else {
        el.removeAttribute("aria-valuetext");
      }
      el.setAttribute("data-actions-mask", String(node.actionsMask));
    }
  }

  function childHostEl(view) {
    return view && view.contentEl ? view.contentEl : view.el;
  }

  function createCanvasElement() {
    if (typeof createCanvas === "function") return createCanvas();
    if (doc && typeof doc.createElement === "function") return doc.createElement("canvas");
    return null;
  }

  function renderImagePresentation(view) {
    if (view.kind !== ViewKind.Image) return;
    const imgEl = view.imageEl;
    const hasTint = (view.imageTintRgba & 0xff) !== 0;

    if (!view.imageLoaded || !imgEl) {
      if (imgEl) imgEl.style.display = "none";
      if (view.imageTintCanvas) view.imageTintCanvas.style.display = "none";
      view.el.setAttribute("data-image-tinted", "false");
      view.el.removeAttribute("data-image-tint-rgba");
      return;
    }

    if (!hasTint) {
      imgEl.style.display = "block";
      if (view.imageTintCanvas) view.imageTintCanvas.style.display = "none";
      view.el.setAttribute("data-image-tinted", "false");
      view.el.removeAttribute("data-image-tint-rgba");
      return;
    }

    // SRC_IN tint semantics only after successful image load (never draw solid block on pending/failed).
    let canvas = view.imageTintCanvas;
    if (!canvas) {
      canvas = createCanvasElement();
      if (canvas) {
        if (canvas.classList && typeof canvas.classList.add === "function") {
          canvas.classList.add("basis-image-tint");
        }
        canvas.setAttribute("data-image-tint-canvas", "true");
        canvas.style.position = "absolute";
        canvas.style.left = "0px";
        canvas.style.top = "0px";
        canvas.style.width = "100%";
        canvas.style.height = "100%";
        canvas.style.pointerEvents = "none";
        canvas.style.borderRadius = "inherit";
        if (typeof view.el.appendChild === "function") {
          view.el.appendChild(canvas);
        }
        view.imageTintCanvas = canvas;
      }
    }

    const w = Math.max(1, Math.round(view.width > 0 ? view.width : (view.imageNaturalWidth || 1)));
    const h = Math.max(1, Math.round(view.height > 0 ? view.height : (view.imageNaturalHeight || 1)));
    let painted = false;
    if (canvas) {
      canvas.width = w;
      canvas.height = h;
      const ctx = typeof canvas.getContext === "function" ? canvas.getContext("2d") : null;
      if (ctx) {
        ctx.clearRect(0, 0, w, h);
        ctx.globalCompositeOperation = "source-over";
        if (typeof ctx.drawImage === "function") {
          ctx.drawImage(imgEl, 0, 0, w, h);
        }
        ctx.globalCompositeOperation = "source-in";
        ctx.fillStyle = rgbaToCss(view.imageTintRgba);
        if (typeof ctx.fillRect === "function") {
          ctx.fillRect(0, 0, w, h);
        }
        ctx.globalCompositeOperation = "source-over";
        painted = true;
      }
    }
    if (painted) {
      imgEl.style.display = "none";
      canvas.style.display = "block";
    } else {
      imgEl.style.display = "block";
    }
    view.el.setAttribute("data-image-tinted", "true");
    view.el.setAttribute("data-image-tint-rgba", `0x${(view.imageTintRgba >>> 0).toString(16).padStart(8, "0")}`);
  }

  function clearImageElementHandlers(view) {
    if (view.imageEl) {
      view.imageEl.onload = null;
      view.imageEl.onerror = null;
    }
  }

  function cancelPendingImageLoad(view) {
    view.imageLoadToken += 1;
    clearImageElementHandlers(view);
  }

  function dispatchImageFailedAsync(view, capturedHostGen, capturedViewId, capturedRequestId, capturedSource, capturedLoadToken, capturedMemId, capturedRegSeq) {
    scheduleTimeout(() => {
      const current = views.get(capturedViewId);
      if (
        disposed ||
        hostGen !== capturedHostGen ||
        current !== view ||
        view.imageRequestId !== capturedRequestId ||
        view.imageSource !== capturedSource ||
        view.imageLoadToken !== capturedLoadToken
      ) {
        staleImageCallbacksIgnored += 1;
        return;
      }
      if (capturedMemId > 0) {
        const curReg = registeredImages.get(capturedMemId);
        if (!curReg || curReg.regSeq !== capturedRegSeq) {
          staleImageCallbacksIgnored += 1;
          return;
        }
      }
      view.imageLoaded = false;
      view.el.setAttribute("data-image-state", "failed");
      renderImagePresentation(view);
      if (capturedRequestId > 0) {
        sendEvent(UplinkKind.ImageFailed, capturedViewId, { requestId: capturedRequestId });
        requestFrame(instanceId);
      }
    }, 0);
  }

  function startImageLoad(view, op, loadOpts = {}) {
    const forceReload = Boolean(loadOpts && loadOpts.forceReload);
    const cacheBust = Number.isInteger(loadOpts?.cacheBust) && loadOpts.cacheBust > 0
      ? loadOpts.cacheBust
      : assetCacheBust;
    const sourceChanged = view.imageSource !== op.source;
    const reqChanged = view.imageRequestId !== op.requestId;
    view.imageRequestId = op.requestId;
    view.imageTintRgba = op.tintRgba;
    view.imageSource = op.source;
    view.el.setAttribute("data-image-source", op.source);
    view.el.setAttribute("data-image-request-id", String(op.requestId));

    if (!forceReload && !sourceChanged && !reqChanged) {
      renderImagePresentation(view);
      return;
    }

    cancelPendingImageLoad(view);
    view.imageLoaded = false;
    view.imageNaturalWidth = 0;
    view.imageNaturalHeight = 0;

    if (!op.source) {
      view.el.setAttribute("data-image-state", "empty");
      if (view.imageEl) {
        view.imageEl.removeAttribute("src");
      }
      renderImagePresentation(view);
      return;
    }

    const capturedHostGen = hostGen;
    const capturedViewId = view.viewId;
    const capturedRequestId = op.requestId;
    const capturedSource = op.source;
    const capturedLoadToken = view.imageLoadToken;

    let resolvedUrl = null;
    let capturedMemId = 0;
    let capturedRegSeq = 0;

    if (op.source.startsWith("asset://")) {
      const rel = op.source.slice("asset://".length);
      const check = validateAssetRelativePath(rel);
      if (!check.ok) {
        externalImageBlockedCount += 1;
        view.el.setAttribute("data-image-state", "loading");
        renderImagePresentation(view);
        dispatchImageFailedAsync(view, capturedHostGen, capturedViewId, capturedRequestId, capturedSource, capturedLoadToken, 0, 0);
        return;
      }
      resolvedUrl = encodeAssetUrl(assetBaseUrl, check.path);
      if (cacheBust > 0) {
        resolvedUrl += `${resolvedUrl.includes("?") ? "&" : "?"}v=${cacheBust}`;
      }
    } else if (op.source.startsWith("memory://")) {
      const idStr = op.source.slice("memory://".length);
      const imgId = parseStrictPositiveInt(idStr, MAX_IMAGE_ID);
      const reg = imgId > 0 ? registeredImages.get(imgId) : null;
      if (!reg || !reg.objectUrl) {
        view.el.setAttribute("data-image-state", "loading");
        renderImagePresentation(view);
        dispatchImageFailedAsync(view, capturedHostGen, capturedViewId, capturedRequestId, capturedSource, capturedLoadToken, 0, 0);
        return;
      }
      resolvedUrl = reg.objectUrl;
      capturedMemId = imgId;
      capturedRegSeq = reg.regSeq;
    } else {
      // Strictly block http://, https://, file://, avatar://, data:, and any unknown scheme (ZERO network requests).
      externalImageBlockedCount += 1;
      view.el.setAttribute("data-image-state", "loading");
      if (view.imageEl) view.imageEl.removeAttribute("src");
      renderImagePresentation(view);
      dispatchImageFailedAsync(view, capturedHostGen, capturedViewId, capturedRequestId, capturedSource, capturedLoadToken, 0, 0);
      return;
    }

    let imgEl = view.imageEl;
    if (!imgEl) {
      imgEl = doc.createElement("img");
      if (imgEl.classList && typeof imgEl.classList.add === "function") {
        imgEl.classList.add("basis-image-img");
      }
      imgEl.setAttribute("alt", "");
      imgEl.setAttribute("draggable", "false");
      imgEl.style.position = "absolute";
      imgEl.style.left = "0px";
      imgEl.style.top = "0px";
      imgEl.style.width = "100%";
      imgEl.style.height = "100%";
      imgEl.style.display = "none";
      imgEl.style.pointerEvents = "none";
      imgEl.style.borderRadius = "inherit";
      if (typeof view.el.appendChild === "function") {
        view.el.appendChild(imgEl);
      }
      view.imageEl = imgEl;
    }

    view.el.setAttribute("data-image-state", "loading");
    renderImagePresentation(view);

    const isStillValid = () => {
      const current = views.get(capturedViewId);
      if (
        disposed ||
        hostGen !== capturedHostGen ||
        current !== view ||
        view.imageRequestId !== capturedRequestId ||
        view.imageSource !== capturedSource ||
        view.imageLoadToken !== capturedLoadToken
      ) {
        staleImageCallbacksIgnored += 1;
        return false;
      }
      if (capturedMemId > 0) {
        const curReg = registeredImages.get(capturedMemId);
        if (!curReg || curReg.regSeq !== capturedRegSeq) {
          staleImageCallbacksIgnored += 1;
          return false;
        }
      }
      return true;
    };

    imgEl.onload = () => {
      if (!isStillValid()) return;
      clearImageElementHandlers(view);
      const nw = Number.isFinite(imgEl.naturalWidth) && imgEl.naturalWidth > 0 ? imgEl.naturalWidth : (Number.isFinite(imgEl.width) && imgEl.width > 0 ? imgEl.width : 0);
      const nh = Number.isFinite(imgEl.naturalHeight) && imgEl.naturalHeight > 0 ? imgEl.naturalHeight : (Number.isFinite(imgEl.height) && imgEl.height > 0 ? imgEl.height : 0);
      if (nw <= 0 || nh <= 0) {
        view.imageLoaded = false;
        view.el.setAttribute("data-image-state", "failed");
        renderImagePresentation(view);
        if (capturedRequestId > 0) {
          sendEvent(UplinkKind.ImageFailed, capturedViewId, { requestId: capturedRequestId });
          requestFrame(instanceId);
        }
        return;
      }
      view.imageLoaded = true;
      view.imageNaturalWidth = nw;
      view.imageNaturalHeight = nh;
      view.el.setAttribute("data-image-state", "loaded");
      view.el.setAttribute("data-image-natural-width", String(nw));
      view.el.setAttribute("data-image-natural-height", String(nh));
      renderImagePresentation(view);
      if (capturedRequestId > 0) {
        sendEvent(UplinkKind.ImageLoaded, capturedViewId, {
          requestId: capturedRequestId,
          width: nw,
          height: nh,
        });
        requestFrame(instanceId);
      }
    };

    imgEl.onerror = () => {
      if (!isStillValid()) return;
      clearImageElementHandlers(view);
      view.imageLoaded = false;
      view.el.setAttribute("data-image-state", "failed");
      renderImagePresentation(view);
      if (capturedRequestId > 0) {
        sendEvent(UplinkKind.ImageFailed, capturedViewId, { requestId: capturedRequestId });
        requestFrame(instanceId);
      }
    };

    imgEl.src = resolvedUrl;
    if (typeof imgEl.getAttribute === "function" && imgEl.getAttribute("src") !== resolvedUrl) {
      imgEl.setAttribute("src", resolvedUrl);
    }
  }

  function findViewByElement(node) {
    let cur = node;
    while (cur && cur !== container) {
      if (typeof cur.getAttribute === "function") {
        const raw = cur.getAttribute("data-view-id");
        if (raw) {
          const v = views.get(Number(raw) | 0);
          if (v) return v;
        }
      }
      cur = cur.parentNode || null;
    }
    return null;
  }

  function isElementInsideInteractiveFocusTarget(node) {
    let cur = node;
    while (cur && cur !== container) {
      const v = findViewByElement(cur);
      if (!v) break;
      if (
        v.kind === ViewKind.TextField ||
        v.kind === ViewKind.MultilineTextField ||
        v.kind === ViewKind.Button
      ) {
        return true;
      }
      cur = v.el.parentNode || null;
    }
    return false;
  }

  function getActiveTextInputView() {
    const activeEl = doc.activeElement || null;
    if (activeEl) {
      for (const v of views.values()) {
        if (
          (v.kind === ViewKind.TextField || v.kind === ViewKind.MultilineTextField) &&
          v.el === activeEl
        ) {
          return v;
        }
      }
    }
    if (focusedTextViewId > 0) {
      const v = views.get(focusedTextViewId);
      if (
        v &&
        (v.kind === ViewKind.TextField || v.kind === ViewKind.MultilineTextField) &&
        v.lastFocused
      ) {
        return v;
      }
    }
    return null;
  }

  function resetTextInputComposition(view) {
    const wasComposing = Boolean(view.isComposing);
    view.isComposing = false;
    view.markedStart = -1;
    view.markedEnd = -1;
    return wasComposing;
  }

  function clearTextInputCompositionAndFocus(view) {
    const wasComposing = resetTextInputComposition(view);
    view.lastFocused = false;
    view.savedFocusForRestore = false;
    if (focusedTextViewId === view.viewId) focusedTextViewId = 0;
    return wasComposing;
  }

  function isBottomSheetOpen(view) {
    return Boolean(
      view &&
      view.kind === ViewKind.BottomSheet &&
      view.navOverlayProps &&
      view.navOverlayProps.sheetOpen
    );
  }

  function isModalDialogOpen(view) {
    return Boolean(
      view &&
      view.kind === ViewKind.ModalDialog &&
      view.navOverlayProps &&
      view.navOverlayProps.activePageViewId > 0
    );
  }

  function isClosedModalOrSheet(view) {
    if (!view) return false;
    if (view.kind === ViewKind.ModalDialog) return !isModalDialogOpen(view);
    if (view.kind === ViewKind.BottomSheet) return !isBottomSheetOpen(view);
    return false;
  }

  function isModalActivelyIsolating(view) {
    return Boolean(
      view &&
      view.kind === ViewKind.ModalDialog &&
      !view.detached &&
      view.parentId >= 0 &&
      isModalDialogOpen(view) &&
      view.navOverlayProps &&
      view.navOverlayProps.modalA11yIsolate
    );
  }

  function isSheetActivelyIsolating(view) {
    return Boolean(
      view &&
      view.kind === ViewKind.BottomSheet &&
      !view.detached &&
      view.parentId >= 0 &&
      isBottomSheetOpen(view) &&
      view.navOverlayProps &&
      view.navOverlayProps.modalA11yIsolate
    );
  }

  function isInIsolatedSubtree(view) {
    let cur = view;
    let guard = 0;
    while (cur && guard < 1024) {
      if (cur.a11yIsolated) return true;
      cur = cur.parentId > 0 ? views.get(cur.parentId) || null : null;
      guard += 1;
    }
    return false;
  }

  function wantsPointerHits(view) {
    if (!view) return false;
    if (view.pointerEvents === true) return true;
    if (defaultPointerEventsForKind(view.kind)) return true;
    if (view.kind === ViewKind.NavigationStack) return true;
    if (view.kind === ViewKind.BottomSheet) return isBottomSheetOpen(view);
    if (view.kind === ViewKind.ModalDialog) return isModalDialogOpen(view);
    return false;
  }

  function getChildIdsForParent(parentId) {
    if (parentId === 0) return rootChildren;
    const parent = views.get(parentId);
    return parent ? parent.children : null;
  }

  function noteObservedNavTxId(viewId, txId) {
    if (viewId <= 0 || txId <= 0) return;
    const cur = nextNavTxByViewId.get(viewId) || 1;
    const nextMin = txId < 0x7fffffff ? txId + 1 : 0x7fffffff;
    if (nextMin > cur) {
      nextNavTxByViewId.set(viewId, nextMin);
    }
  }

  function allocateNavTxId(viewId) {
    if (viewId <= 0) return 0;
    const cur = nextNavTxByViewId.get(viewId) || 1;
    const next = cur < 0x7fffffff ? cur + 1 : 1;
    nextNavTxByViewId.set(viewId, next);
    return cur;
  }

  function canStartNavTransaction(view) {
    if (!view || disposed || view.detached || isInIsolatedSubtree(view)) return false;
    if (view.kind === ViewKind.NavigationStack) {
      return (
        view.children.length > 1 ||
        Boolean(view.navOverlayProps && view.navOverlayProps.modalA11yIsolate)
      );
    }
    if (view.kind === ViewKind.BottomSheet) {
      return isBottomSheetOpen(view);
    }
    if (view.kind === ViewKind.ModalDialog) {
      return isModalDialogOpen(view);
    }
    return false;
  }

  function beginNavTransaction(view) {
    if (!canStartNavTransaction(view) || view.activeGestureTxId > 0) return 0;
    const txId = allocateNavTxId(view.viewId);
    if (txId <= 0) return 0;
    const ok = sendEvent(UplinkKind.NavTransaction, view.viewId, {
      phase: NavTransactionPhase.Start,
      transactionId: txId,
      progress: 0,
    });
    if (!ok) return 0;
    navTransactionsSent += 1;
    view.activeGestureTxId = txId;
    requestFrame(instanceId);
    return txId;
  }

  function updateNavTransactionProgress(view, progress) {
    if (!view || disposed || view.activeGestureTxId <= 0) return false;
    const ok = sendEvent(UplinkKind.NavTransaction, view.viewId, {
      phase: NavTransactionPhase.Progress,
      transactionId: view.activeGestureTxId,
      progress: clampDouble(progress, 0, 1),
    });
    if (ok) {
      navTransactionsSent += 1;
      requestFrame(instanceId);
    }
    return ok;
  }

  function commitNavTransaction(view) {
    if (!view) return false;
    const txId = view.activeGestureTxId;
    view.activeGestureTxId = 0;
    if (disposed || txId <= 0) return false;
    const ok = sendEvent(UplinkKind.NavTransaction, view.viewId, {
      phase: NavTransactionPhase.Commit,
      transactionId: txId,
      progress: 0,
    });
    if (ok) {
      navTransactionsSent += 1;
      requestFrame(instanceId);
    }
    return ok;
  }

  function cancelNavTransaction(view) {
    if (!view) return false;
    const txId = view.activeGestureTxId;
    view.activeGestureTxId = 0;
    if (disposed || txId <= 0) return false;
    const ok = sendEvent(UplinkKind.NavTransaction, view.viewId, {
      phase: NavTransactionPhase.Cancel,
      transactionId: txId,
      progress: 0,
    });
    if (ok) {
      navTransactionsSent += 1;
      requestFrame(instanceId);
    }
    return ok;
  }

  function releaseFocusForIsolationInSubtree(rootView, pendingSnapshotsOut = null) {
    if (!rootView) return;
    if (rootView.kind === ViewKind.TextField || rootView.kind === ViewKind.MultilineTextField) {
      const isCurrentlyFocused =
        doc.activeElement === rootView.el ||
        rootView.lastFocused ||
        focusedTextViewId === rootView.viewId;
      if (isCurrentlyFocused) {
        const text = typeof rootView.el.value === "string" ? rootView.el.value : "";
        const len = text.length;
        const rawStart = typeof rootView.el.selectionStart === "number" ? rootView.el.selectionStart : len;
        const rawEnd = typeof rootView.el.selectionEnd === "number" ? rootView.el.selectionEnd : rawStart;
        rootView.savedSelStart = Math.max(0, Math.min(rawStart | 0, len));
        rootView.savedSelEnd = Math.max(rootView.savedSelStart, Math.min(rawEnd | 0, len));
        const wasComposing = resetTextInputComposition(rootView);
        if (wasComposing) {
          if (pendingSnapshotsOut) {
            pendingSnapshotsOut.push(rootView);
          } else {
            emitTextInputSnapshot(rootView, true);
          }
        }
        rootView.savedFocusForRestore = true;
        rootView.lastFocused = true;
        if (focusedTextViewId === rootView.viewId) {
          focusedTextViewId = 0;
        }
        rootView.installingInput = true;
        try {
          if (typeof rootView.el.blur === "function") {
            rootView.el.blur();
          }
          if (doc.activeElement === rootView.el) {
            try {
              doc.activeElement = null;
            } catch {
              // Real browsers have read-only document.activeElement.
            }
          }
        } finally {
          rootView.installingInput = false;
        }
      } else if (rootView.isComposing) {
        resetTextInputComposition(rootView);
      }
    }
    for (const cid of rootView.children) {
      const child = views.get(cid);
      if (child) releaseFocusForIsolationInSubtree(child, pendingSnapshotsOut);
    }
  }

  function syncSubtreePointerEvents(rootView) {
    if (!rootView) return;
    syncElementPointerEvents(rootView);
    for (const cid of rootView.children) {
      const child = views.get(cid);
      if (child) syncSubtreePointerEvents(child);
    }
  }

  function setViewA11yIsolated(view, isolated, pendingSnapshotsOut = null) {
    if (!view) return;
    const next = Boolean(isolated);
    const was = Boolean(view.a11yIsolated);
    view.a11yIsolated = next;
    if (next) {
      view.el.setAttribute("aria-hidden", "true");
      view.el.setAttribute("inert", "");
      view.el.inert = true;
      view.el.setAttribute("data-a11y-isolated", "true");
    } else {
      view.el.removeAttribute("aria-hidden");
      view.el.removeAttribute("inert");
      view.el.inert = false;
      view.el.removeAttribute("data-a11y-isolated");
    }
    if (!was && next) {
      if (activeNavGesture && activeNavGesture.view === view) {
        if (activeNavGesture.startedTx) {
          cancelNavTransaction(view);
        }
        activeNavGesture = null;
      }
      releaseFocusForIsolationInSubtree(view, pendingSnapshotsOut);
    }
    syncSubtreePointerEvents(view);
  }

  function restoreSavedFocusInSubtree(rootView) {
    if (!rootView || rootView.a11yIsolated || isClosedModalOrSheet(rootView)) {
      return false;
    }
    if (
      (rootView.kind === ViewKind.TextField || rootView.kind === ViewKind.MultilineTextField) &&
      rootView.savedFocusForRestore &&
      !isInIsolatedSubtree(rootView)
    ) {
      rootView.savedFocusForRestore = false;
      resetTextInputComposition(rootView);
      clearAllScrollViewUserGestures();
      rootView.installingInput = true;
      try {
        if (doc.activeElement !== rootView.el && typeof rootView.el.focus === "function") {
          rootView.el.focus();
        }
        const len = typeof rootView.el.value === "string" ? rootView.el.value.length : 0;
        const ss = Math.max(0, Math.min(rootView.savedSelStart | 0, len));
        const se = Math.max(ss, Math.min(rootView.savedSelEnd | 0, len));
        if (typeof rootView.el.setSelectionRange === "function") {
          try {
            rootView.el.setSelectionRange(ss, se);
          } catch {
            // Ignore selection errors on unsupported input types.
          }
        }
        rootView.lastFocused = true;
        focusedTextViewId = rootView.viewId;
        focusRestoreCount += 1;
      } finally {
        rootView.installingInput = false;
      }
      return true;
    }
    for (const cid of rootView.children) {
      const child = views.get(cid);
      if (child && restoreSavedFocusInSubtree(child)) {
        return true;
      }
    }
    return false;
  }

  function restoreFocusAfterOverlayClose(parentId, closingViewId, hasAnyIsolating) {
    const childIds = getChildIdsForParent(parentId);
    if (!childIds) return;
    if (hasAnyIsolating) {
      let topOverlay = null;
      for (const cid of childIds) {
        if (cid === closingViewId) continue;
        const child = views.get(cid);
        if (!child || child.a11yIsolated) continue;
        if (isModalActivelyIsolating(child) || isSheetActivelyIsolating(child)) {
          topOverlay = child;
        }
      }
      if (topOverlay) {
        restoreSavedFocusInSubtree(topOverlay);
      }
      return;
    }
    const siblings = [];
    for (const cid of childIds) {
      if (cid === closingViewId) continue;
      const sib = views.get(cid);
      if (sib && !sib.a11yIsolated && !isClosedModalOrSheet(sib)) {
        siblings.push(sib);
      }
    }
    siblings.sort((a, b) => a.viewId - b.viewId);
    for (const sib of siblings) {
      if (restoreSavedFocusInSubtree(sib)) break;
    }
  }

  function syncTransitionVisualTransform(view) {
    if (!view || !view.navOverlayProps) return;
    const progress = clampDouble(view.navOverlayProps.progress, 0, 1);
    if (view.kind === ViewKind.NavigationStack) {
      const shiftX = progress > 0 && view.width > 0 ? progress * view.width : 0;
      const activeId = view.navOverlayProps.activePageViewId;
      for (const cid of view.children) {
        const child = views.get(cid);
        if (!child) continue;
        const isActive = cid === activeId;
        child.el.style.transform = isActive && shiftX > 0 ? `translateX(${shiftX}px)` : "";
      }
    } else if (view.kind === ViewKind.BottomSheet) {
      const isOpen = isBottomSheetOpen(view);
      const shiftY = isOpen && progress > 0 && view.height > 0 ? progress * view.height : 0;
      view.el.style.transform = shiftY > 0 ? `translateY(${shiftY}px)` : "";
    } else if (view.kind === ViewKind.ModalDialog) {
      view.el.style.transform = "";
    }
  }

  function syncOverlayDirectChildPages(overlay, hideInactive, excludingViewId = 0, pendingSnapshotsOut = null) {
    if (!overlay || !overlay.navOverlayProps) return;
    const isolate = Boolean(overlay.navOverlayProps.modalA11yIsolate);
    const activeId = overlay.navOverlayProps.activePageViewId;
    for (const cid of overlay.children) {
      if (cid === excludingViewId) continue;
      const child = views.get(cid);
      if (!child) continue;
      const isActive = cid === activeId;
      const shouldIsolate = isolate && !isActive;
      setViewA11yIsolated(child, shouldIsolate, pendingSnapshotsOut);
      if (overlay.kind === ViewKind.NavigationStack) {
        if (isolate && isActive) {
          child.el.setAttribute("aria-modal", "true");
        } else {
          child.el.removeAttribute("aria-modal");
        }
      }
      if (hideInactive) {
        child.el.hidden = shouldIsolate;
        child.el.style.display = shouldIsolate ? "none" : "";
      }
    }
  }

  function syncParentOverlayIsolation(parentId, excludingViewId = 0, pendingSnapshotsOut = null) {
    if (parentId < 0) return false;
    if (parentId > 0) {
      const parentView = views.get(parentId);
      if (!parentView) return false;
      if (parentView.kind === ViewKind.NavigationStack) {
        syncOverlayDirectChildPages(parentView, false, excludingViewId, pendingSnapshotsOut);
        syncTransitionVisualTransform(parentView);
        return false;
      }
      if (parentView.kind === ViewKind.BottomSheet || parentView.kind === ViewKind.ModalDialog) {
        syncOverlayDirectChildPages(parentView, true, excludingViewId, pendingSnapshotsOut);
        syncTransitionVisualTransform(parentView);
        return false;
      }
    }

    const childIds = getChildIdsForParent(parentId);
    if (!childIds) return false;

    // Tier 1: Topmost actively isolating ModalDialog beats BottomSheet & normal siblings.
    let topmostModal = null;
    for (const cid of childIds) {
      if (cid === excludingViewId) continue;
      const child = views.get(cid);
      if (isModalActivelyIsolating(child)) {
        topmostModal = child;
      }
    }
    if (topmostModal) {
      for (const cid of childIds) {
        if (cid === excludingViewId) continue;
        const child = views.get(cid);
        if (!child) continue;
        const isTop = child === topmostModal;
        setViewA11yIsolated(child, !isTop, pendingSnapshotsOut);
        if (child.kind === ViewKind.ModalDialog || child.kind === ViewKind.BottomSheet) {
          if (isTop) {
            child.el.setAttribute("aria-modal", "true");
          } else {
            child.el.removeAttribute("aria-modal");
          }
        }
      }
      return true;
    }

    // Tier 2: Actively isolating BottomSheet isolates all non-isolating siblings.
    let hasIsolatingSheet = false;
    for (const cid of childIds) {
      if (cid === excludingViewId) continue;
      const child = views.get(cid);
      if (isSheetActivelyIsolating(child)) {
        hasIsolatingSheet = true;
        break;
      }
    }
    for (const cid of childIds) {
      if (cid === excludingViewId) continue;
      const child = views.get(cid);
      if (!child) continue;
      const isIsolatingSelf = isSheetActivelyIsolating(child);
      setViewA11yIsolated(child, isIsolatingSelf ? false : hasIsolatingSheet, pendingSnapshotsOut);
      if (child.kind === ViewKind.BottomSheet) {
        if (isIsolatingSelf) {
          child.el.setAttribute("aria-modal", "true");
        } else {
          child.el.removeAttribute("aria-modal");
        }
      } else if (child.kind === ViewKind.ModalDialog) {
        child.el.removeAttribute("aria-modal");
      }
    }
    return hasIsolatingSheet;
  }

  function findTopmostOpenModalDialog() {
    let top = null;
    const walk = (ids) => {
      for (const cid of ids) {
        const v = views.get(cid);
        if (!v || v.detached) continue;
        if (v.kind === ViewKind.ModalDialog && isModalDialogOpen(v) && !isInIsolatedSubtree(v)) {
          top = v;
        }
        if (v.children.length > 0) {
          walk(v.children);
        }
      }
    };
    walk(rootChildren);
    return top;
  }

  function readEventClientPoint(view, ev) {
    if (ev && typeof ev.clientX === "number" && typeof ev.clientY === "number") {
      const s = resolveVisualScale();
      return {
        x: Number.isFinite(ev.clientX) ? ev.clientX / s : 0,
        y: Number.isFinite(ev.clientY) ? ev.clientY / s : 0,
        hasCoords: true,
      };
    }
    if (ev && typeof ev.offsetX === "number" && typeof ev.offsetY === "number") {
      return {
        x: Number.isFinite(ev.offsetX) ? ev.offsetX : 0,
        y: Number.isFinite(ev.offsetY) ? ev.offsetY : 0,
        hasCoords: true,
      };
    }
    return { x: 0, y: 0, hasCoords: false };
  }

  function readEventTimestamp(ev) {
    if (ev && typeof ev.timeStamp === "number" && Number.isFinite(ev.timeStamp)) {
      return ev.timeStamp;
    }
    return Date.now();
  }

  function blurActiveTextInput(reason = "tap") {
    const active = getActiveTextInputView();
    if (!active) return false;
    if (reason === "tap") blurOnTapCount += 1;
    else if (reason === "scroll") blurOnScrollCount += 1;
    if (typeof active.el.blur === "function") {
      active.el.blur();
    }
    if (doc.activeElement === active.el) {
      try {
        doc.activeElement = null;
      } catch {
        // Real browsers have read-only document.activeElement; blur() already updates it.
      }
    }
    if (active.lastFocused) {
      const wasComposing = clearTextInputCompositionAndFocus(active);
      if (wasComposing) {
        emitTextInputSnapshot(active, true);
      }
      sendEvent(UplinkKind.TextInputFocus, active.viewId, { focused: false });
      requestFrame(instanceId);
    }
    return true;
  }

  function readLiveTextSnapshot(view) {
    const text = typeof view.el.value === "string" ? view.el.value : "";
    const len = text.length;
    const rawStart = typeof view.el.selectionStart === "number" ? view.el.selectionStart : len;
    const rawEnd = typeof view.el.selectionEnd === "number" ? view.el.selectionEnd : rawStart;
    const selStart = Math.max(0, Math.min(rawStart | 0, len));
    const selEnd = Math.max(selStart, Math.min(rawEnd | 0, len));
    let markedStart = -1;
    let markedEnd = -1;
    if (view.isComposing) {
      markedStart = Math.max(0, Math.min(view.markedStart >= 0 ? view.markedStart : selStart, len));
      markedEnd = Math.max(markedStart, Math.min(view.markedEnd >= markedStart ? view.markedEnd : selEnd, len));
    }
    return { text, selStart, selEnd, markedStart, markedEnd };
  }

  function emitTextInputSnapshot(view, force = false) {
    if (view.installingInput || disposed) return false;
    const snap = readLiveTextSnapshot(view);
    if (
      !force &&
      snap.text === view.lastSentText &&
      snap.selStart === view.lastSentSelStart &&
      snap.selEnd === view.lastSentSelEnd &&
      snap.markedStart === view.lastSentMarkedStart &&
      snap.markedEnd === view.lastSentMarkedEnd
    ) {
      return false;
    }
    if (view.localVersion < 0x7fffffff) {
      view.localVersion += 1;
    }
    view.lastSentText = snap.text;
    view.lastSentSelStart = snap.selStart;
    view.lastSentSelEnd = snap.selEnd;
    view.lastSentMarkedStart = snap.markedStart;
    view.lastSentMarkedEnd = snap.markedEnd;
    const focused = doc.activeElement === view.el || view.lastFocused;
    sendEvent(UplinkKind.TextInputSnapshot, view.viewId, {
      version: view.localVersion,
      text: snap.text,
      selStart: snap.selStart,
      selEnd: snap.selEnd,
      markedStart: snap.markedStart,
      markedEnd: snap.markedEnd,
      focused,
    });
    requestFrame(instanceId);
    return true;
  }

  function clearScrollSuppressionTimer(view) {
    if (view.scrollSuppressionTimer) {
      cancelTimeoutHandle(view.scrollSuppressionTimer);
      view.scrollSuppressionTimer = null;
    }
  }

  function clearUserScrollGestureTimer(view) {
    if (view.userScrollGestureTimer) {
      cancelTimeoutHandle(view.userScrollGestureTimer);
      view.userScrollGestureTimer = null;
    }
  }

  function syncUserScrollDragging(view) {
    view.userScrollDragging = Boolean(view.userScrollPointerActive || view.userScrollGestureActive);
  }

  function clearUserScrollGesture(view) {
    clearUserScrollGestureTimer(view);
    view.userScrollGestureGen += 1;
    view.userScrollGestureActive = false;
    syncUserScrollDragging(view);
  }

  function clearUserScrollPointer(view) {
    view.userScrollPointerActive = false;
    syncUserScrollDragging(view);
  }

  function clearUserScrollState(view) {
    clearUserScrollGestureTimer(view);
    view.userScrollGestureGen += 1;
    view.userScrollGestureActive = false;
    view.userScrollPointerActive = false;
    view.userScrollDragging = false;
  }

  function armUserScrollGesture(view, ttlMs = 100) {
    clearUserScrollGestureTimer(view);
    const gen = view.userScrollGestureGen + 1;
    view.userScrollGestureGen = gen;
    view.userScrollGestureActive = true;
    syncUserScrollDragging(view);
    view.userScrollGestureTimer = scheduleTimeout(() => {
      if (view.userScrollGestureGen === gen) {
        view.userScrollGestureActive = false;
        view.userScrollGestureTimer = null;
        syncUserScrollDragging(view);
      }
    }, ttlMs);
  }

  function clearAllScrollViewUserGestures() {
    for (const v of views.values()) {
      if (v.kind === ViewKind.ScrollView) {
        clearUserScrollState(v);
      }
    }
  }

  function clearAllScrollViewPointerDrags(exceptViewId = 0) {
    for (const v of views.values()) {
      if (v.kind === ViewKind.ScrollView && v.viewId !== exceptViewId && v.userScrollPointerActive) {
        clearUserScrollPointer(v);
      }
    }
  }

  function canWheelScroll(view, ev) {
    if (!ev || (typeof ev.deltaX !== "number" && typeof ev.deltaY !== "number")) {
      return true;
    }
    const sp = view.scrollProps;
    const horiz = sp ? sp.horizontalEnabled : true;
    const vert = sp ? sp.verticalEnabled : true;
    const dx = Number.isFinite(ev.deltaX) ? ev.deltaX : 0;
    const dy = Number.isFinite(ev.deltaY) ? ev.deltaY : 0;
    if (dx === 0 && dy === 0) return false;

    const curX = Number.isFinite(view.el.scrollLeft) ? Math.max(0, view.el.scrollLeft) : 0;
    const curY = Number.isFinite(view.el.scrollTop) ? Math.max(0, view.el.scrollTop) : 0;

    const domMaxX =
      typeof view.el.scrollWidth === "number" && typeof view.el.clientWidth === "number"
        ? Math.max(0, view.el.scrollWidth - view.el.clientWidth)
        : sp && Number.isFinite(sp.contentWidth) && Number.isFinite(view.width)
          ? Math.max(0, sp.contentWidth - view.width)
          : Infinity;
    const domMaxY =
      typeof view.el.scrollHeight === "number" && typeof view.el.clientHeight === "number"
        ? Math.max(0, view.el.scrollHeight - view.el.clientHeight)
        : sp && Number.isFinite(sp.contentHeight) && Number.isFinite(view.height)
          ? Math.max(0, sp.contentHeight - view.height)
          : Infinity;

    const canX = horiz && ((dx < 0 && curX > 0) || (dx > 0 && curX < domMaxX - 0.5));
    const canY = vert && ((dy < 0 && curY > 0) || (dy > 0 && curY < domMaxY - 0.5));
    return canX || canY;
  }

  function armScrollSuppression(view, targetX, targetY) {
    clearScrollSuppressionTimer(view);
    const gen = view.scrollSuppressionGen + 1;
    view.scrollSuppressionGen = gen;
    view.scrollSuppression = {
      gen,
      hostGen,
      targetX,
      targetY,
    };
    view.scrollSuppressionTimer = scheduleTimeout(() => {
      if (view.scrollSuppression && view.scrollSuppression.gen === gen) {
        view.scrollSuppression = null;
      }
      view.scrollSuppressionTimer = null;
    }, 50);
  }

  const globalListeners = [];
  let globalListenersAttached = false;
  function addGlobalListener(target, type, fn, capture = true) {
    if (target && typeof target.addEventListener === "function") {
      target.addEventListener(type, fn, capture);
      globalListeners.push([target, type, fn, capture]);
    }
  }
  function removeAllGlobalListeners() {
    for (const [target, type, fn, capture] of globalListeners) {
      if (typeof target.removeEventListener === "function") {
        target.removeEventListener(type, fn, capture);
      }
    }
    globalListeners.length = 0;
    globalListenersAttached = false;
  }

  function clearSuppressNextDragClick() {
    suppressNextDragClickView = null;
    if (suppressNextDragClickTimer) {
      cancelTimeoutHandle(suppressNextDragClickTimer);
      suppressNextDragClickTimer = null;
    }
  }

  function armSuppressNextDragClick(view) {
    clearSuppressNextDragClick();
    suppressNextDragClickView = view || null;
    suppressNextDragClickTimer = scheduleTimeout(() => {
      suppressNextDragClickView = null;
      suppressNextDragClickTimer = null;
    }, 0);
  }

  const onContainerClickCapture = (ev) => {
    if (disposed || !suppressNextDragClickView) return;
    const suppressedView = suppressNextDragClickView;
    const target = ev && ev.target ? ev.target : null;
    clearSuppressNextDragClick();
    if (target && containsNode(suppressedView.el, target)) {
      if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
      if (ev && typeof ev.preventDefault === "function") ev.preventDefault();
    }
  };

  const onContainerPointerDown = (ev) => {
    if (disposed) return;
    clearSuppressNextDragClick();
    clearAllScrollViewPointerDrags();
    const target = ev && ev.target ? ev.target : null;
    if (!isElementInsideInteractiveFocusTarget(target)) {
      blurActiveTextInput("tap");
    }
  };

  const onGlobalPointerMove = (ev) => {
    if (disposed) return;
    if (ev && ev === lastHandledGestureMoveEvent) return;
    if (ev) lastHandledGestureMoveEvent = ev;
    if (ev && typeof ev.buttons === "number" && ev.buttons === 0) {
      clearAllScrollViewPointerDrags();
      const domId = typeof ev.pointerId === "number" ? ev.pointerId : 0;
      for (const v of views.values()) {
        if (v.kind === ViewKind.CanvasView && v.activeCanvasPointers && v.activeCanvasPointers.has(domId)) {
          handleCanvasPointer(v, ev, CANVAS_POINTER_CANCEL);
        }
      }
      if (activeNavGesture) {
        const g = activeNavGesture;
        activeNavGesture = null;
        if (g.startedTx) cancelNavTransaction(g.view);
      }
      return;
    }
    if (!activeNavGesture) return;
    const g = activeNavGesture;
    if (
      g.view.detached ||
      !views.has(g.view.viewId) ||
      isInIsolatedSubtree(g.view)
    ) {
      activeNavGesture = null;
      if (g.startedTx) cancelNavTransaction(g.view);
      return;
    }
    if (
      g.pointerId !== null &&
      ev &&
      typeof ev.pointerId === "number" &&
      ev.pointerId !== g.pointerId
    ) {
      return;
    }
    const pt = readEventClientPoint(g.view, ev);
    if (!pt.hasCoords) return;
    const now = readEventTimestamp(ev);
    const dt = now - g.lastTime;
    if (dt >= 8) {
      g.velocityX = ((pt.x - g.lastX) * 1000) / dt;
      g.velocityY = ((pt.y - g.lastY) * 1000) / dt;
      g.lastMoveTime = now;
      g.lastMoveDt = dt;
    } else if (pt.x !== g.lastX || pt.y !== g.lastY) {
      g.velocityX = 0;
      g.velocityY = 0;
    }
    g.lastX = pt.x;
    g.lastY = pt.y;
    g.lastTime = now;

    const dx = pt.x - g.startX;
    const dy = pt.y - g.startY;
    if (g.kind === ViewKind.NavigationStack) {
      if (!g.startedTx && dx >= 8 && dx >= Math.abs(dy)) {
        const txId = beginNavTransaction(g.view);
        if (txId > 0) {
          g.startedTx = true;
          blurActiveTextInput("scroll");
        }
      }
      if (g.startedTx) {
        const w = g.view.width > 1 ? g.view.width : 390;
        g.lastProgress = clampDouble(dx / w, 0, 1);
        updateNavTransactionProgress(g.view, g.lastProgress);
      }
    } else if (g.kind === ViewKind.BottomSheet) {
      if (!g.startedTx && dy >= 8 && dy >= Math.abs(dx)) {
        const txId = beginNavTransaction(g.view);
        if (txId > 0) {
          g.startedTx = true;
          blurActiveTextInput("scroll");
        }
      }
      if (g.startedTx) {
        const h = g.view.height > 1 ? g.view.height : 300;
        g.lastProgress = clampDouble(dy / h, 0, 1);
        updateNavTransactionProgress(g.view, g.lastProgress);
      }
    }
  };

  const onGlobalPointerEnd = (ev) => {
    if (disposed) return;
    if (ev && ev === lastHandledGestureEndEvent) return;
    if (ev) lastHandledGestureEndEvent = ev;
    clearAllScrollViewPointerDrags();
    // Always close out matching active CanvasView pointers even if released outside
    // the canvas (`mask=0`, `CONSUMED` without capture, etc. -> `DEF-01`).
    if (ev && (ev.type === "pointerup" || ev.type === "pointercancel")) {
      const domId = typeof ev.pointerId === "number" ? ev.pointerId : 0;
      const endKind = ev.type === "pointercancel" ? CANVAS_POINTER_CANCEL : CANVAS_POINTER_UP;
      for (const v of views.values()) {
        if (v.kind === ViewKind.CanvasView && v.activeCanvasPointers && v.activeCanvasPointers.has(domId)) {
          handleCanvasPointer(v, ev, endKind);
        }
      }
    }
    if (!activeNavGesture) return;
    const g = activeNavGesture;
    if (
      g.pointerId !== null &&
      ev &&
      typeof ev.pointerId === "number" &&
      ev.pointerId !== g.pointerId
    ) {
      return;
    }
    activeNavGesture = null;
    if (ev && ev.type === "pointercancel") {
      if (g.startedTx) cancelNavTransaction(g.view);
      return;
    }
    if (g.startedTx) {
      armSuppressNextDragClick(g.view);
      const pt = readEventClientPoint(g.view, ev);
      let progress = g.lastProgress;
      let vx = g.velocityX;
      let vy = g.velocityY;
      if (pt.hasCoords) {
        const now = readEventTimestamp(ev);
        const dt = now - g.lastTime;
        if (dt >= 8 && (pt.x !== g.lastX || pt.y !== g.lastY)) {
          vx = ((pt.x - g.lastX) * 1000) / dt;
          vy = ((pt.y - g.lastY) * 1000) / dt;
        } else if (now - g.lastMoveTime >= 80) {
          vx = 0;
          vy = 0;
        }
        if (g.kind === ViewKind.NavigationStack) {
          const w = g.view.width > 1 ? g.view.width : 390;
          progress = clampDouble((pt.x - g.startX) / w, 0, 1);
        } else if (g.kind === ViewKind.BottomSheet) {
          const h = g.view.height > 1 ? g.view.height : 300;
          progress = clampDouble((pt.y - g.startY) / h, 0, 1);
        }
      }
      if (g.kind === ViewKind.NavigationStack) {
        if (progress >= 0.5 || vx >= 600) {
          commitNavTransaction(g.view);
        } else {
          cancelNavTransaction(g.view);
        }
      } else if (g.kind === ViewKind.BottomSheet) {
        if (progress >= 0.45 || vy >= 600) {
          commitNavTransaction(g.view);
        } else {
          cancelNavTransaction(g.view);
        }
      }
      return;
    }
    // Non-drag backdrop click on open BottomSheet empty space -> Start -> Commit dismiss.
    if (
      g.kind === ViewKind.BottomSheet &&
      g.targetIsSelf &&
      (!ev || !ev.target || ev.target === g.view.el) &&
      isBottomSheetOpen(g.view) &&
      !isInIsolatedSubtree(g.view)
    ) {
      const txId = beginNavTransaction(g.view);
      if (txId > 0) {
        g.view.suppressNextBackdropClick = true;
        commitNavTransaction(g.view);
      }
    }
  };

  const onGlobalTouchEnd = () => {
    if (disposed) return;
    for (const v of views.values()) {
      if (v.kind === ViewKind.ScrollView && v.userScrollGestureActive) {
        clearUserScrollGesture(v);
      }
    }
  };

  const onContainerFocusIn = () => {
    if (disposed) return;
    clearAllScrollViewUserGestures();
  };

  const onGlobalKeyDown = (ev) => {
    if (disposed || !ev || ev.key !== "Escape") return;
    if (ev === lastHandledEscapeEvent) return;
    const modal = findTopmostOpenModalDialog();
    if (!modal) return;
    lastHandledEscapeEvent = ev;
    if (typeof ev.preventDefault === "function") ev.preventDefault();
    const txId = beginNavTransaction(modal);
    if (txId > 0) {
      commitNavTransaction(modal);
    }
  };

  function attachGlobalListeners() {
    if (globalListenersAttached) return;
    addGlobalListener(container, "click", onContainerClickCapture, true);
    addGlobalListener(container, "pointerdown", onContainerPointerDown, true);
    addGlobalListener(container, "pointerup", onGlobalPointerEnd, true);
    addGlobalListener(container, "pointercancel", onGlobalPointerEnd, true);
    addGlobalListener(container, "pointermove", onGlobalPointerMove, true);
    addGlobalListener(container, "touchend", onGlobalTouchEnd, true);
    addGlobalListener(container, "touchcancel", onGlobalTouchEnd, true);
    addGlobalListener(container, "focusin", onContainerFocusIn, true);
    addGlobalListener(container, "keydown", onGlobalKeyDown, false);
    if (doc && doc !== container) {
      addGlobalListener(doc, "pointermove", onGlobalPointerMove, true);
      addGlobalListener(doc, "pointerup", onGlobalPointerEnd, true);
      addGlobalListener(doc, "pointercancel", onGlobalPointerEnd, true);
      addGlobalListener(doc, "touchend", onGlobalTouchEnd, true);
      addGlobalListener(doc, "touchcancel", onGlobalTouchEnd, true);
      addGlobalListener(doc, "keydown", onGlobalKeyDown, false);
    }
    if (win && win !== container && win !== doc) {
      addGlobalListener(win, "pointermove", onGlobalPointerMove, true);
      addGlobalListener(win, "pointerup", onGlobalPointerEnd, true);
      addGlobalListener(win, "pointercancel", onGlobalPointerEnd, true);
      addGlobalListener(win, "touchend", onGlobalTouchEnd, true);
      addGlobalListener(win, "touchcancel", onGlobalTouchEnd, true);
      addGlobalListener(win, "keydown", onGlobalKeyDown, false);
    }
    globalListenersAttached = true;
  }
  attachGlobalListeners();

  function cancelPendingWake() {
    if (!rafScheduled) return;
    rafScheduled = false;
    const id = rafId;
    rafId = 0;
    if (rafUseTimeout) {
      if (win && typeof win.clearTimeout === "function") {
        win.clearTimeout(id);
      } else if (typeof clearTimeout === "function") {
        clearTimeout(id);
      }
    } else if (win && typeof win.cancelAnimationFrame === "function") {
      win.cancelAnimationFrame(id);
    }
  }

  function invokeBridgeFlush(targetInst) {
    if (disposed || !bridge || typeof bridge.flush !== "function" || !(targetInst > 0)) {
      return 0;
    }
    const framesBefore = acceptedFrames;
    const res = bridge.flush(targetInst);
    if (
      !disposed &&
      (res === 1 || res === true) &&
      acceptedFrames === framesBefore &&
      typeof onFrameCommitted === "function"
    ) {
      onFrameCommitted({
        instanceId: targetInst,
        hostGen,
        frameSeq: lastSeq,
        opCount: 0,
        isReplaying: isReplayingEvent,
      });
    }
    return res;
  }

  function requestFrame(inst) {
    if (disposed) return 0;
    if (instanceId > 0 && inst > 0 && inst !== instanceId) return 0;
    if (rafScheduled) return 1;
    rafScheduled = true;
    rafSchedulesTotal += 1;
    const targetInst = inst > 0 ? inst : instanceId;
    const run = () => {
      if (!rafScheduled || disposed) return;
      rafScheduled = false;
      rafId = 0;
      rafFlushesTotal += 1;
      if (targetInst > 0) {
        invokeBridgeFlush(targetInst);
      }
    };
    if (win && typeof win.requestAnimationFrame === "function") {
      rafUseTimeout = false;
      rafId = win.requestAnimationFrame(run);
    } else {
      rafUseTimeout = true;
      const setT = win && typeof win.setTimeout === "function" ? win.setTimeout : setTimeout;
      rafId = setT(run, 0);
    }
    return 1;
  }

  function unregisterWake() {
    cancelPendingWake();
  }

  function syncElementPointerEvents(view) {
    const interactive = !isInIsolatedSubtree(view) && wantsPointerHits(view);
    view.el.style.pointerEvents = interactive ? "auto" : "none";
  }

  function computeLocalPoint(view, ev) {
    let lx = 0;
    let ly = 0;
    const isDirectTarget =
      ev && (ev.target === view.el || (view.canvasEl && ev.target === view.canvasEl));
    if (ev && typeof ev.offsetX === "number" && typeof ev.offsetY === "number" && isDirectTarget) {
      lx = ev.offsetX;
      ly = ev.offsetY;
    } else if (ev && typeof ev.clientX === "number" && typeof ev.clientY === "number") {
      const s = resolveVisualScale();
      const rect = typeof view.el.getBoundingClientRect === "function"
        ? view.el.getBoundingClientRect()
        : { left: view.x, top: view.y };
      const scaleX =
        typeof rect.width === "number" &&
        Number.isFinite(rect.width) &&
        rect.width > 0 &&
        view.width > 0 &&
        Math.abs(rect.width - view.width * s) <= 2
          ? rect.width / view.width
          : s;
      const scaleY =
        typeof rect.height === "number" &&
        Number.isFinite(rect.height) &&
        rect.height > 0 &&
        view.height > 0 &&
        Math.abs(rect.height - view.height * s) <= 2
          ? rect.height / view.height
          : s;
      lx = (ev.clientX - rect.left) / scaleX;
      ly = (ev.clientY - rect.top) / scaleY;
    }
    return {
      x: Number.isFinite(lx) ? lx : 0,
      y: Number.isFinite(ly) ? ly : 0,
    };
  }

  function normalizeEnvPayload(env = {}) {
    return {
      width: Number.isFinite(env.width) && env.width > 0 ? env.width : currentEnv.width,
      height: Number.isFinite(env.height) && env.height > 0 ? env.height : currentEnv.height,
      scale: Number.isFinite(env.scale) && env.scale > 0 ? env.scale : currentEnv.scale,
      darkMode: Boolean(env.darkMode),
      safeTop: Number.isFinite(env.safeTop) && env.safeTop >= 0 ? env.safeTop : 0,
      safeLeft: Number.isFinite(env.safeLeft) && env.safeLeft >= 0 ? env.safeLeft : 0,
      safeBottom: Number.isFinite(env.safeBottom) && env.safeBottom >= 0 ? env.safeBottom : 0,
      safeRight: Number.isFinite(env.safeRight) && env.safeRight >= 0 ? env.safeRight : 0,
      keyboardInset: Number.isFinite(env.keyboardInset) && env.keyboardInset >= 0 ? env.keyboardInset : 0,
      fontScale:
        Number.isFinite(env.fontScale) && env.fontScale > 0 && env.fontScale <= MAX_FONT_SCALE
          ? env.fontScale
          : 1,
    };
  }

  function extractRecordablePayload(kind, payload) {
    switch (kind) {
      case UplinkKind.Press:
      case UplinkKind.TextInputSubmit:
        return {};
      case UplinkKind.PointerDown:
      case UplinkKind.PointerUp:
      case UplinkKind.PointerCancel:
        return { x: payload.x, y: payload.y };
      case UplinkKind.EnvironmentChanged:
        return normalizeEnvPayload(payload);
      case UplinkKind.ScrollChanged:
        return {
          offsetX: payload.offsetX ?? 0,
          offsetY: payload.offsetY ?? 0,
          viewportW: payload.viewportW ?? 0,
          viewportH: payload.viewportH ?? 0,
          dragging: Boolean(payload.dragging),
          decelerating: Boolean(payload.decelerating),
        };
      case UplinkKind.TextInputSnapshot:
        return {
          text: typeof payload.text === "string" ? payload.text : "",
          selStart: payload.selStart | 0,
          selEnd: payload.selEnd | 0,
          markedStart: payload.markedStart === undefined ? -1 : (payload.markedStart | 0),
          markedEnd: payload.markedEnd === undefined ? -1 : (payload.markedEnd | 0),
          focused: Boolean(payload.focused),
        };
      case UplinkKind.TextInputFocus:
        return { focused: Boolean(payload.focused) };
      case UplinkKind.NavTransaction:
        return {
          transactionId: payload.transactionId | 0,
          phase: payload.phase | 0,
          progress: payload.progress ?? 0,
        };
      case UplinkKind.CanvasA11yAction:
        return {
          itemId: payload.itemId | 0,
          action: payload.action | 0,
        };
      default:
        return null;
    }
  }

  function sendEvent(kind, viewId, extra = {}) {
    if (disposed || !bridge || instanceId <= 0) return false;
    const seq = nextEventSeq;
    if (nextEventSeq < 0x7fffffff) nextEventSeq += 1;
    const safeExtra = extra && typeof extra === "object" ? extra : {};
    const payload = {
      ...safeExtra,
      hostGen,
      eventSeq: seq,
      viewId,
      kind,
    };
    let u8;
    try {
      u8 = encodeEvent(payload);
    } catch {
      return false;
    }
    const ok = bridge.enqueueEvent(instanceId, u8, u8.byteLength) === 1;
    if (ok) {
      if (kind === UplinkKind.EnvironmentChanged && viewId === 0) {
        currentEnv = normalizeEnvPayload(payload);
        if (container && container.style) {
          container.style.width = `${currentEnv.width}px`;
          container.style.height = `${currentEnv.height}px`;
        }
      }
      if (!isReplayingEvent && typeof onEventSent === "function") {
        const cleanPayload = extractRecordablePayload(kind, payload);
        if (cleanPayload !== null) {
          const targetView = viewId > 0 ? views.get(viewId) : null;
          onEventSent({
            kind,
            viewId,
            viewKind: targetView ? targetView.kind : 0,
            a11yLabel: targetView ? (targetView.a11yLabel || "") : "",
            payload: cleanPayload,
          });
        }
      }
    }
    return ok;
  }

  function attachViewListeners(view) {
    const listeners = [];
    const add = (type, fn, capture = false) => {
      if (typeof view.el.addEventListener === "function") {
        view.el.addEventListener(type, fn, capture);
        listeners.push([type, fn, capture]);
      }
    };

    if (view.kind === ViewKind.Button) {
      add("mousedown", (ev) => {
        if (isInIsolatedSubtree(view)) return;
        // Preserve active TextField focus on button press (matches UIKit UIButton) so
        // overlays opened from buttons can save and restore input focus cleanly (R-05).
        if (ev && typeof ev.preventDefault === "function") ev.preventDefault();
      });
      add("click", (ev) => {
        if (isInIsolatedSubtree(view)) return;
        if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
        sendEvent(UplinkKind.Press, view.viewId);
        requestFrame(instanceId);
      });
    }

    if (view.kind === ViewKind.CanvasView) {
      add("pointerdown", (ev) => handleCanvasPointer(view, ev, CANVAS_POINTER_DOWN));
      add("pointermove", (ev) => handleCanvasPointer(view, ev, CANVAS_POINTER_MOVE));
      add("pointerup", (ev) => handleCanvasPointer(view, ev, CANVAS_POINTER_UP));
      add("pointercancel", (ev) => handleCanvasPointer(view, ev, CANVAS_POINTER_CANCEL));
      add("lostpointercapture", (ev) => handleCanvasPointer(view, ev, CANVAS_POINTER_CANCEL));
    } else {
      const onPointer = (kind) => (ev) => {
        if (isInIsolatedSubtree(view)) return;
        if (!defaultPointerEventsForKind(view.kind) && !view.pointerEvents) return;
        if (kind === UplinkKind.PointerDown) {
          const tgt = ev && ev.target ? ev.target : view.el;
          if (!isElementInsideInteractiveFocusTarget(tgt)) {
            blurActiveTextInput("tap");
          }
        }
        const pt = computeLocalPoint(view, ev);
        if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
        sendEvent(kind, view.viewId, { x: pt.x, y: pt.y });
        requestFrame(instanceId);
      };

      add("pointerdown", onPointer(UplinkKind.PointerDown));
      add("pointerup", onPointer(UplinkKind.PointerUp));
      add("pointercancel", onPointer(UplinkKind.PointerCancel));
    }

    if (view.kind === ViewKind.NavigationStack) {
      add(
        "pointerdown",
        (ev) => {
          if (disposed || !canStartNavTransaction(view)) return;
          if (activeNavGesture) return;
          const local = computeLocalPoint(view, ev);
          if (local.x > 32) return;
          const pt = readEventClientPoint(view, ev);
          if (!pt.hasCoords) return;
          const now = readEventTimestamp(ev);
          activeNavGesture = {
            view,
            kind: ViewKind.NavigationStack,
            pointerId: ev && typeof ev.pointerId === "number" ? ev.pointerId : null,
            startX: pt.x,
            startY: pt.y,
            lastX: pt.x,
            lastY: pt.y,
            lastTime: now,
            lastMoveTime: now,
            lastMoveDt: 0,
            velocityX: 0,
            velocityY: 0,
            lastProgress: 0,
            startedTx: false,
            targetIsSelf: false,
          };
        },
        true
      );
    }

    if (view.kind === ViewKind.BottomSheet) {
      add(
        "pointerdown",
        (ev) => {
          if (disposed || !canStartNavTransaction(view)) return;
          if (activeNavGesture) return;
          view.suppressNextBackdropClick = false;
          const target = ev && ev.target ? ev.target : view.el;
          const targetView = findViewByElement(target);
          if (
            targetView &&
            (targetView.kind === ViewKind.TextField ||
              targetView.kind === ViewKind.MultilineTextField)
          ) {
            return;
          }
          // Do not hijack drag if pointer started inside a scrolled descendant ScrollView.
          let curScroll = targetView;
          while (curScroll && curScroll !== view) {
            if (
              curScroll.kind === ViewKind.ScrollView &&
              Number.isFinite(curScroll.el.scrollTop) &&
              curScroll.el.scrollTop > 0.5
            ) {
              return;
            }
            curScroll = curScroll.parentId > 0 ? views.get(curScroll.parentId) || null : null;
          }
          const pt = readEventClientPoint(view, ev);
          const now = readEventTimestamp(ev);
          activeNavGesture = {
            view,
            kind: ViewKind.BottomSheet,
            pointerId: ev && typeof ev.pointerId === "number" ? ev.pointerId : null,
            startX: pt.x,
            startY: pt.y,
            lastX: pt.x,
            lastY: pt.y,
            lastTime: now,
            lastMoveTime: now,
            lastMoveDt: 0,
            velocityX: 0,
            velocityY: 0,
            lastProgress: 0,
            startedTx: false,
            targetIsSelf: target === view.el,
          };
        },
        true
      );
      add("click", (ev) => {
        if (disposed || !isBottomSheetOpen(view) || isInIsolatedSubtree(view)) return;
        const target = ev && ev.target ? ev.target : view.el;
        if (target !== view.el) return;
        if (view.suppressNextBackdropClick) {
          view.suppressNextBackdropClick = false;
          return;
        }
        if (view.activeGestureTxId > 0) return;
        const txId = beginNavTransaction(view);
        if (txId > 0) {
          commitNavTransaction(view);
        }
      });
    }

    if (view.kind === ViewKind.ScrollView) {
      const clearSuppressionForUserScroll = () => {
        if (view.scrollSuppression) {
          clearScrollSuppressionTimer(view);
          view.scrollSuppression = null;
        }
      };
      add("wheel", (ev) => {
        if (disposed || isInIsolatedSubtree(view)) return;
        if (view.canvasPreemptCount > 0) {
          if (ev && typeof ev.preventDefault === "function") ev.preventDefault();
          return;
        }
        blurActiveTextInput("scroll");
        if (canWheelScroll(view, ev)) {
          clearSuppressionForUserScroll();
          armUserScrollGesture(view);
        }
      });
      add("touchmove", (ev) => {
        if (disposed || isInIsolatedSubtree(view)) return;
        if (view.canvasPreemptCount > 0) {
          if (ev && typeof ev.preventDefault === "function") ev.preventDefault();
          return;
        }
        clearSuppressionForUserScroll();
        armUserScrollGesture(view);
        blurActiveTextInput("scroll");
      });
      add("touchend", () => {
        if (disposed) return;
        clearUserScrollGesture(view);
      });
      add("touchcancel", () => {
        if (disposed) return;
        clearUserScrollGesture(view);
      });
      add("pointerdown", (ev) => {
        if (disposed || isInIsolatedSubtree(view)) return;
        if (view.canvasPreemptCount > 0) return;
        const tgt = ev && ev.target ? ev.target : view.el;
        if (tgt === view.el) {
          clearAllScrollViewPointerDrags(view.viewId);
          view.userScrollPointerActive = true;
          syncUserScrollDragging(view);
        }
      });
      add("pointerup", () => {
        if (disposed) return;
        clearUserScrollPointer(view);
      });
      add("pointercancel", () => {
        if (disposed) return;
        clearUserScrollPointer(view);
      });
      add("lostpointercapture", () => {
        if (disposed) return;
        clearUserScrollPointer(view);
      });
      add("scroll", () => {
        if (disposed || view.scrollSuppressSync) return;
        const sp = view.scrollProps;
        const horiz = sp ? sp.horizontalEnabled : true;
        const vert = sp ? sp.verticalEnabled : true;
        const rawX = Number.isFinite(view.el.scrollLeft) ? Math.max(0, view.el.scrollLeft) : 0;
        const rawY = Number.isFinite(view.el.scrollTop) ? Math.max(0, view.el.scrollTop) : 0;
        const ox = horiz ? rawX : 0;
        const oy = vert ? rawY : 0;
        const sup = view.scrollSuppression;
        if (sup && sup.hostGen === hostGen) {
          if (Math.abs(ox - sup.targetX) <= 0.5 && Math.abs(oy - sup.targetY) <= 0.5) {
            scrollEchoesSuppressed += 1;
            return;
          }
          clearScrollSuppressionTimer(view);
          view.scrollSuppression = null;
        }
        // Only active user scroll gestures (wheel / touchmove / active scrollbar pointer drag)
        // blur focused inputs. Non-gesture scroll (e.g. browser focus() auto-scroll) preserves focus (DEF-04/DEF-06).
        const dragging = Boolean(view.userScrollPointerActive || view.userScrollGestureActive);
        clearUserScrollGesture(view);
        if (dragging) {
          blurActiveTextInput("scroll");
        }
        scrollEventsSent += 1;
        sendEvent(UplinkKind.ScrollChanged, view.viewId, {
          offsetX: ox,
          offsetY: oy,
          viewportW: Math.max(0, view.width),
          viewportH: Math.max(0, view.height),
          dragging,
          decelerating: false,
        });
        if (typeof onScrollChanged === "function") {
          onScrollChanged({
            viewId: view.viewId,
            offsetX: ox,
            offsetY: oy,
            isReplaying: isReplayingEvent,
          });
        }
        requestFrame(instanceId);
      });
    }

    if (view.kind === ViewKind.TextField || view.kind === ViewKind.MultilineTextField) {
      add("focus", () => {
        if (disposed) return;
        clearAllScrollViewUserGestures();
        if (view.installingInput) return;
        if (isInIsolatedSubtree(view)) {
          view.installingInput = true;
          try {
            if (typeof view.el.blur === "function") view.el.blur();
          } finally {
            view.installingInput = false;
          }
          return;
        }
        view.savedFocusForRestore = false;
        view.lastFocused = true;
        focusedTextViewId = view.viewId;
        sendEvent(UplinkKind.TextInputFocus, view.viewId, { focused: true });
        requestFrame(instanceId);
      });
      add("blur", () => {
        if (disposed || view.installingInput) return;
        const wasComposing = clearTextInputCompositionAndFocus(view);
        if (wasComposing) {
          emitTextInputSnapshot(view, true);
        }
        sendEvent(UplinkKind.TextInputFocus, view.viewId, { focused: false });
        requestFrame(instanceId);
      });
      add("compositionstart", () => {
        if (disposed || view.installingInput || isInIsolatedSubtree(view)) return;
        const text = typeof view.el.value === "string" ? view.el.value : "";
        const start = typeof view.el.selectionStart === "number" ? view.el.selectionStart : text.length;
        view.isComposing = true;
        view.compStartPos = Math.max(0, Math.min(start | 0, text.length));
        view.markedStart = view.compStartPos;
        view.markedEnd = view.compStartPos;
      });
      add("compositionupdate", (ev) => {
        if (disposed || view.installingInput || isInIsolatedSubtree(view)) return;
        const text = typeof view.el.value === "string" ? view.el.value : "";
        const len = text.length;
        const dataLen = ev && typeof ev.data === "string" ? ev.data.length : 0;
        view.isComposing = true;
        view.markedStart = Math.max(0, Math.min(view.compStartPos, len));
        view.markedEnd = Math.max(view.markedStart, Math.min(view.markedStart + dataLen, len));
        emitTextInputSnapshot(view, false);
      });
      add("compositionend", () => {
        if (disposed || view.installingInput) return;
        if (isInIsolatedSubtree(view)) {
          resetTextInputComposition(view);
          return;
        }
        resetTextInputComposition(view);
        emitTextInputSnapshot(view, true);
      });
      add("input", () => {
        if (disposed || view.installingInput || isInIsolatedSubtree(view)) return;
        if (view.isComposing) {
          const text = typeof view.el.value === "string" ? view.el.value : "";
          const len = text.length;
          const caret = typeof view.el.selectionEnd === "number" ? Math.min(view.el.selectionEnd | 0, len) : len;
          view.markedStart = Math.max(0, Math.min(view.compStartPos, len));
          view.markedEnd = Math.max(view.markedStart, caret);
        }
        emitTextInputSnapshot(view, false);
      });
      add("select", () => {
        if (disposed || view.installingInput || isInIsolatedSubtree(view)) return;
        emitTextInputSnapshot(view, false);
      });
      if (view.kind === ViewKind.TextField) {
        add("keydown", (ev) => {
          if (disposed || view.installingInput || isInIsolatedSubtree(view)) return;
          if (!ev || ev.key !== "Enter") return;
          if (view.isComposing || ev.isComposing || ev.keyCode === 229) return;
          if (typeof ev.preventDefault === "function") ev.preventDefault();
          emitTextInputSnapshot(view, false);
          textSubmitsSent += 1;
          sendEvent(UplinkKind.TextInputSubmit, view.viewId);
          requestFrame(instanceId);
        });
      }
    }

    view.listeners = listeners;
  }

  function detachViewListeners(view) {
    if (!view.listeners) return;
    if (typeof view.el.removeEventListener === "function") {
      for (const [type, fn, capture] of view.listeners) {
        view.el.removeEventListener(type, fn, capture);
      }
    }
    view.listeners = [];
  }

  function createViewRecord(viewId, kind) {
    const el = doc.createElement(tagNameForViewKind(kind));
    if (kind === ViewKind.Button) {
      el.setAttribute("type", "button");
    }
    el.setAttribute("data-view-id", String(viewId));
    el.setAttribute("data-view-kind", VIEW_KIND_NAMES[kind] || String(kind));
    if (el.classList && typeof el.classList.add === "function") {
      el.classList.add("basis-node");
      if (kind === ViewKind.Button) el.classList.add("basis-button");
      if (kind === ViewKind.Text) el.classList.add("basis-text");
      if (kind === ViewKind.Image) el.classList.add("basis-image");
      if (kind === ViewKind.ScrollView) el.classList.add("basis-scroll");
      if (kind === ViewKind.TextField || kind === ViewKind.MultilineTextField) el.classList.add("basis-input");
      if (kind === ViewKind.NavigationStack) el.classList.add("basis-nav-stack");
      if (kind === ViewKind.BottomSheet) el.classList.add("basis-bottom-sheet");
      if (kind === ViewKind.ModalDialog) el.classList.add("basis-modal-dialog");
      if (kind === ViewKind.CanvasView) el.classList.add("basis-canvas-view");
    }
    let canvasEl = null;
    let canvasA11yLayerEl = null;
    let canvasBacking = null;
    if (kind === ViewKind.CanvasView) {
      canvasEl = createCanvasElement();
      if (canvasEl) {
        if (canvasEl.classList && typeof canvasEl.classList.add === "function") {
          canvasEl.classList.add("basis-canvas-backing");
        }
        if (typeof canvasEl.setAttribute === "function") {
          canvasEl.setAttribute("data-canvas-backing", "true");
        }
        if (canvasEl.style) {
          canvasEl.style.position = "absolute";
          canvasEl.style.left = "0px";
          canvasEl.style.top = "0px";
          canvasEl.style.width = "100%";
          canvasEl.style.height = "100%";
          canvasEl.style.display = "block";
        }
        if (typeof el.appendChild === "function") {
          el.appendChild(canvasEl);
        }
      }
      canvasA11yLayerEl = doc.createElement("div");
      if (canvasA11yLayerEl.classList && typeof canvasA11yLayerEl.classList.add === "function") {
        canvasA11yLayerEl.classList.add("basis-canvas-a11y-layer");
      }
      canvasA11yLayerEl.setAttribute("data-canvas-a11y-layer", "true");
      canvasA11yLayerEl.style.position = "absolute";
      canvasA11yLayerEl.style.left = "0px";
      canvasA11yLayerEl.style.top = "0px";
      canvasA11yLayerEl.style.width = "100%";
      canvasA11yLayerEl.style.height = "100%";
      canvasA11yLayerEl.style.pointerEvents = "none";
      if (typeof el.appendChild === "function") {
        el.appendChild(canvasA11yLayerEl);
      }
      canvasBacking = createCanvasBackingState(canvasEl);
      el.setAttribute("data-canvas-backing", "true");
    }
    let contentEl = null;
    if (kind === ViewKind.ScrollView) {
      contentEl = doc.createElement("div");
      contentEl.setAttribute("data-scroll-content", "true");
      if (contentEl.classList && typeof contentEl.classList.add === "function") {
        contentEl.classList.add("basis-scroll-content");
      }
      contentEl.style.position = "absolute";
      contentEl.style.left = "0px";
      contentEl.style.top = "0px";
      contentEl.style.width = "0px";
      contentEl.style.height = "0px";
      contentEl.style.margin = "0px";
      contentEl.style.padding = "0px";
      contentEl.style.border = "none";
      contentEl.style.pointerEvents = "none";
      if (typeof el.appendChild === "function") {
        el.appendChild(contentEl);
      }
    }
    // Strict absolute positioning aligned to @layout SetLayoutFrame — zero CSS Flexbox/Grid.
    el.style.position = "absolute";
    el.style.boxSizing = "border-box";
    el.style.margin = "0px";
    el.style.padding = "0px";
    el.style.border = "none";
    el.style.left = "0px";
    el.style.top = "0px";
    el.style.width = "0px";
    el.style.height = "0px";
    el.style.backgroundColor = "transparent";
    el.style.opacity = "1";
    el.style.overflow =
      kind === ViewKind.NavigationStack ||
      kind === ViewKind.BottomSheet ||
      kind === ViewKind.ModalDialog
        ? "hidden"
        : "visible";

    const view = {
      viewId,
      kind,
      el,
      contentEl,
      parentId: -1,
      children: [],
      detached: false,
      x: 0,
      y: 0,
      width: 0,
      height: 0,
      bgRgba: 0,
      borderRgba: 0,
      borderWidth: 0,
      cornerRadius: 0,
      opacity: 1,
      a11yRole: 0,
      a11yLabel: "",
      pointerEvents: false,
      clipsToBounds: false,
      a11yIsolated: false,
      hasShapedText: false,
      shapedTextId: 0,
      text: "",
      textRgba: 0,
      fontSize: 14,
      imageRequestId: 0,
      imageTintRgba: 0,
      imageSource: "",
      imageEl: null,
      imageTintCanvas: null,
      imageLoaded: false,
      imageLoadToken: 0,
      imageNaturalWidth: 0,
      imageNaturalHeight: 0,
      scrollProps: null,
      scrollSuppressSync: false,
      scrollSuppression: null,
      scrollSuppressionGen: 0,
      scrollSuppressionTimer: null,
      userScrollDragging: false,
      userScrollPointerActive: false,
      userScrollGestureActive: false,
      userScrollGestureGen: 0,
      userScrollGestureTimer: null,
      textInputProps: null,
      localVersion: 0,
      isComposing: false,
      compStartPos: 0,
      markedStart: -1,
      markedEnd: -1,
      lastSentText: "",
      lastSentSelStart: 0,
      lastSentSelEnd: 0,
      lastSentMarkedStart: -1,
      lastSentMarkedEnd: -1,
      lastFocused: false,
      savedFocusForRestore: false,
      savedSelStart: 0,
      savedSelEnd: 0,
      installingInput: false,
      navOverlayProps: null,
      activeGestureTxId: 0,
      suppressNextBackdropClick: false,
      canvasHeldTextIds: [],
      canvasFrameCount: 0,
      canvasLogicalWidth: 0,
      canvasLogicalHeight: 0,
      canvasScale: 1,
      canvasEl,
      canvasA11yLayerEl,
      canvasBacking,
      canvasLastFrameWire: null,
      canvasLastFrameActiveIds: [],
      canvasLastFrameFlags: 0,
      canvasA11yNodes: [],
      canvasA11yEls: kind === ViewKind.CanvasView ? new Map() : null,
      activeCanvasPointers: kind === ViewKind.CanvasView ? new Map() : null,
      canvasBlockedScrollAncestors: kind === ViewKind.CanvasView ? new Set() : null,
      canvasNextPointerId: 1,
      canvasPreemptCount: 0,
      canvasSavedTouchAction: "",
      listeners: [],
    };
    syncElementPointerEvents(view);
    attachViewListeners(view);
    return view;
  }

  function removeChildFromParentDom(parentEl, childEl) {
    if (parentEl && childEl && childEl.parentNode === parentEl && typeof parentEl.removeChild === "function") {
      parentEl.removeChild(childEl);
    }
  }

  function insertChildDomAt(parentEl, childEl, index) {
    const kids = parentEl.children || parentEl.childNodes || [];
    if (childEl.parentNode && childEl.parentNode !== parentEl && typeof childEl.parentNode.removeChild === "function") {
      childEl.parentNode.removeChild(childEl);
    }
    const refNode = index >= 0 && index < kids.length ? kids[index] : null;
    if (refNode === childEl) return;
    if (refNode && typeof parentEl.insertBefore === "function") {
      parentEl.insertBefore(childEl, refNode);
    } else if (typeof parentEl.appendChild === "function") {
      parentEl.appendChild(childEl);
    }
  }

  function containsNode(ancestor, node) {
    if (!ancestor || !node) return false;
    if (typeof ancestor.contains === "function") {
      return ancestor.contains(node);
    }
    let cur = node;
    while (cur) {
      if (cur === ancestor) return true;
      cur = cur.parentNode || null;
    }
    return false;
  }

  function childListOf(el) {
    return el.children || el.childNodes || [];
  }

  function indexOfChild(parentEl, targetEl) {
    const kids = childListOf(parentEl);
    for (let i = 0; i < kids.length; i++) {
      if (kids[i] === targetEl) return i;
    }
    return -1;
  }

  function reorderChildrenDomMinimal(parentId, parentEl, prevIds, orderedIds) {
    const orderedSet = new Set(orderedIds);
    // 1. Remove any omitted/stale children from parent DOM and reset their parentId.
    for (const oldId of prevIds) {
      if (orderedSet.has(oldId)) continue;
      const oldView = views.get(oldId);
      if (oldView) {
        removeChildFromParentDom(parentEl, oldView.el);
        if (oldView.parentId === parentId) {
          oldView.parentId = -1;
        }
      }
    }

    // 2. Build desired element list and maintain cross-parent child list consistency.
    const desiredEls = [];
    const desiredElSet = new Set();
    for (const cid of orderedIds) {
      const childView = views.get(cid);
      if (!childView) continue;
      if (childView.parentId !== parentId) {
        if (childView.parentId === 0) {
          removeFirst(rootChildren, cid);
        } else if (childView.parentId > 0) {
          const oldParent = views.get(childView.parentId);
          if (oldParent) removeFirst(oldParent.children, cid);
        }
        childView.parentId = parentId;
      }
      if (!desiredElSet.has(childView.el)) {
        desiredElSet.add(childView.el);
        desiredEls.push(childView.el);
      }
    }

    // Also drop any unexpected DOM child not present in desiredEls.
    const existingSnapshot = Array.from(childListOf(parentEl));
    for (const el of existingSnapshot) {
      if (!desiredElSet.has(el)) {
        removeChildFromParentDom(parentEl, el);
      }
    }

    // 3. Anchor on the surviving direct child containing doc.activeElement (if any) so it is
    //    NEVER passed as the moved node to insertBefore/appendChild/removeChild (avoids blur).
    const activeEl = doc.activeElement || null;
    let anchorIdx = -1;
    if (activeEl) {
      for (let i = 0; i < desiredEls.length; i++) {
        if (desiredEls[i].parentNode === parentEl && containsNode(desiredEls[i], activeEl)) {
          anchorIdx = i;
          break;
        }
      }
    }

    if (anchorIdx >= 0) {
      // Move left-side siblings right-to-left immediately before desiredEls[i + 1].
      for (let i = anchorIdx - 1; i >= 0; i--) {
        const el = desiredEls[i];
        const refEl = desiredEls[i + 1];
        if (el === refEl) continue;
        const refPos = indexOfChild(parentEl, refEl);
        const kids = childListOf(parentEl);
        if (refPos > 0 && kids[refPos - 1] === el) continue;
        if (typeof parentEl.insertBefore === "function") {
          parentEl.insertBefore(el, refEl);
        }
      }
      // Move right-side siblings left-to-right immediately after desiredEls[i - 1].
      for (let i = anchorIdx + 1; i < desiredEls.length; i++) {
        const el = desiredEls[i];
        const prevEl = desiredEls[i - 1];
        const prevPos = indexOfChild(parentEl, prevEl);
        const kids = childListOf(parentEl);
        const refEl = prevPos >= 0 && prevPos + 1 < kids.length ? kids[prevPos + 1] : null;
        if (refEl === el) continue;
        if (refEl && typeof parentEl.insertBefore === "function") {
          parentEl.insertBefore(el, refEl);
        } else if (typeof parentEl.appendChild === "function") {
          parentEl.appendChild(el);
        }
      }
      return;
    }

    // No focused surviving child: standard minimal left-to-right in-place reorder.
    for (let i = 0; i < desiredEls.length; i++) {
      const el = desiredEls[i];
      const kids = childListOf(parentEl);
      const currentAtIndex = kids[i] ?? null;
      if (currentAtIndex !== el) {
        if (currentAtIndex && typeof parentEl.insertBefore === "function") {
          parentEl.insertBefore(el, currentAtIndex);
        } else if (typeof parentEl.appendChild === "function") {
          parentEl.appendChild(el);
        }
      }
    }
  }

  function removeFirst(arr, val) {
    const idx = arr.indexOf(val);
    if (idx >= 0) arr.splice(idx, 1);
  }

  function applyShapedTextToView(view, op) {
    const shaped = op.shapedTextId > 0 ? measurer.get(op.shapedTextId) : null;
    view.hasShapedText = true;
    view.shapedTextId = op.shapedTextId;
    view.textRgba = op.textRgba;
    view.fontSize = op.fontSize;
    view.text = op.text;

    view.el.setAttribute("data-shaped-text-id", String(op.shapedTextId));
    view.el.style.color = rgbaToCss(op.textRgba);
    view.el.style.fontFamily = BASIS_FONT_STACK;
    view.el.style.fontSize = `${op.fontSize}px`;
    const fontWeight = shaped ? shaped.fontWeight : 400;
    const textAlign = shaped ? shaped.textAlign : 0;
    const lineHeight = shaped ? shaped.lineHeight : Math.ceil(op.fontSize * 1.25);
    view.el.style.fontWeight = String(fontWeight);
    view.el.style.textAlign = textAlignToCss(textAlign);
    view.el.style.lineHeight = `${lineHeight}px`;
    view.el.style.whiteSpace = "pre-wrap";

    if (shaped) {
      view.el.textContent = shaped.lines.join("\n");
      view.el.setAttribute("data-line-count", String(shaped.lines.length));
      if (shaped.truncated && shaped.ellipsis) {
        view.el.setAttribute("data-ellipsized", "true");
      } else {
        view.el.removeAttribute("data-ellipsized");
      }
    } else {
      view.el.textContent = op.text;
      view.el.removeAttribute("data-line-count");
      view.el.removeAttribute("data-ellipsized");
    }
  }

  function destroyAllViews(retiredOut) {
    clearAllPendingTimers();
    clearSuppressNextDragClick();
    activeNavGesture = null;
    nextNavTxByViewId.clear();
    for (const view of views.values()) {
      view.detached = true;
      view.activeGestureTxId = 0;
      if (view.kind === ViewKind.CanvasView) {
        releaseAllCanvasPointers(view);
        clearCanvasA11yDom(view);
        resetCanvasBackingState(view.canvasBacking);
      }
      cancelPendingImageLoad(view);
      clearScrollSuppressionTimer(view);
      view.scrollSuppression = null;
      clearUserScrollState(view);
      if (retiredOut) {
        if (view.hasShapedText && view.shapedTextId > 0) {
          retiredOut.push(view.shapedTextId);
        }
        for (const tid of view.canvasHeldTextIds) {
          if (tid > 0) retiredOut.push(tid);
        }
      }
      detachViewListeners(view);
      if (view.el.parentNode && typeof view.el.parentNode.removeChild === "function") {
        view.el.parentNode.removeChild(view.el);
      }
    }
    views.clear();
    rootChildren = [];
    focusedTextViewId = 0;
    if (typeof container.textContent === "string") {
      container.textContent = "";
    }
    clearRegisteredImages();
  }

  function submit(rawBytes, length) {
    if (disposed) return 0;
    const u8 = rawBytes instanceof Uint8Array
      ? rawBytes
      : new Uint8Array(rawBytes.buffer, rawBytes.byteOffset, rawBytes.byteLength);
    if (length !== undefined && (length | 0) !== u8.byteLength) {
      rejectedFrames += 1;
      return 0;
    }

    const decoded = validateAndDecodeFrame(u8);
    if (!decoded.ok) {
      rejectedFrames += 1;
      return 0;
    }

    const { header, ops } = decoded;
    if (header.hostGen !== hostGen || header.frameSeq <= lastSeq) {
      rejectedFrames += 1;
      return 0;
    }
    if (!header.isFullSync && header.baseSeq !== lastSeq) {
      rejectedFrames += 1;
      return 0;
    }

    // Phase A: Stage all candidate ShapedTextIds before rejection or mutation.
    const staged = [];
    for (const op of ops) {
      if (op.opcode === DownlinkOp.SetShapedText && op.shapedTextId > 0) {
        if (!measurer.stageCandidate(op.shapedTextId)) {
          for (const id of staged) measurer.cancelCandidate(id);
          rejectedFrames += 1;
          return 0;
        }
        staged.push(op.shapedTextId);
      } else if (op.opcode === DownlinkOp.SetCanvasFrame) {
        for (const tid of op.activeTextIds) {
          if (!measurer.stageCandidate(tid)) {
            for (const id of staged) measurer.cancelCandidate(id);
            rejectedFrames += 1;
            return 0;
          }
          staged.push(tid);
        }
      }
    }

    // Phase B: Rejection point cancels candidate_held without touching live view holds.
    if (rejectNext) {
      rejectNext = false;
      for (const id of staged) measurer.cancelCandidate(id);
      rejectedFrames += 1;
      return 0;
    }

    // Phase C: Apply mutations in strict acquire-before-retire order.
    const retired = [];
    const postFrameCompositionSnapshots = [];
    if (header.isFullSync) {
      destroyAllViews(retired);
    }

    for (const op of ops) {
      switch (op.opcode) {
        case DownlinkOp.CreateView: {
          if (views.has(op.viewId)) break;
          const v = createViewRecord(op.viewId, op.kind);
          views.set(op.viewId, v);
          break;
        }
        case DownlinkOp.InsertChild: {
          const child = views.get(op.childId);
          if (!child) break;
          const oldParentId = child.parentId;
          if (oldParentId >= 0 && oldParentId !== op.parentId) {
            if (oldParentId === 0) {
              removeFirst(rootChildren, op.childId);
            } else {
              const oldParent = views.get(oldParentId);
              if (oldParent) removeFirst(oldParent.children, op.childId);
            }
          }
          if (op.parentId === 0) {
            removeFirst(rootChildren, op.childId);
            const idx = Math.max(0, Math.min(op.index, rootChildren.length));
            rootChildren.splice(idx, 0, op.childId);
            insertChildDomAt(container, child.el, idx);
          } else {
            const parent = views.get(op.parentId);
            if (!parent) break;
            removeFirst(parent.children, op.childId);
            const idx = Math.max(0, Math.min(op.index, parent.children.length));
            parent.children.splice(idx, 0, op.childId);
            insertChildDomAt(childHostEl(parent), child.el, idx);
          }
          child.parentId = op.parentId;
          if (oldParentId >= 0 && oldParentId !== op.parentId) {
            syncParentOverlayIsolation(oldParentId, 0, postFrameCompositionSnapshots);
          }
          syncParentOverlayIsolation(op.parentId, 0, postFrameCompositionSnapshots);
          break;
        }
        case DownlinkOp.RemoveChild: {
          const child = views.get(op.childId);
          const oldParentId = child ? child.parentId : -1;
          if (op.parentId === 0) {
            removeFirst(rootChildren, op.childId);
            if (child) removeChildFromParentDom(container, child.el);
          } else {
            const parent = views.get(op.parentId);
            if (parent) {
              removeFirst(parent.children, op.childId);
              if (child) removeChildFromParentDom(childHostEl(parent), child.el);
            }
          }
          if (child && child.parentId === op.parentId) {
            child.parentId = -1;
            setViewA11yIsolated(child, false, postFrameCompositionSnapshots);
            child.el.hidden = false;
            child.el.style.display = "";
          }
          if (oldParentId >= 0) {
            syncParentOverlayIsolation(oldParentId, 0, postFrameCompositionSnapshots);
          }
          if (op.parentId >= 0 && op.parentId !== oldParentId) {
            syncParentOverlayIsolation(op.parentId, 0, postFrameCompositionSnapshots);
          }
          break;
        }
        case DownlinkOp.ReorderChildren: {
          const touchedOldParents = new Set();
          for (const cid of op.childIds) {
            const cv = views.get(cid);
            if (cv && cv.parentId >= 0 && cv.parentId !== op.parentId) {
              touchedOldParents.add(cv.parentId);
            }
          }
          const orderedSet = new Set(op.childIds);
          if (op.parentId === 0) {
            const prevIds = rootChildren.slice();
            rootChildren = op.childIds.slice();
            reorderChildrenDomMinimal(0, container, prevIds, rootChildren);
            for (const oldId of prevIds) {
              if (!orderedSet.has(oldId)) {
                const ov = views.get(oldId);
                if (ov) {
                  setViewA11yIsolated(ov, false, postFrameCompositionSnapshots);
                  ov.el.hidden = false;
                  ov.el.style.display = "";
                }
              }
            }
          } else {
            const parent = views.get(op.parentId);
            if (parent) {
              const prevIds = parent.children.slice();
              parent.children = op.childIds.slice();
              reorderChildrenDomMinimal(op.parentId, childHostEl(parent), prevIds, parent.children);
              for (const oldId of prevIds) {
                if (!orderedSet.has(oldId)) {
                  const ov = views.get(oldId);
                  if (ov) {
                    setViewA11yIsolated(ov, false, postFrameCompositionSnapshots);
                    ov.el.hidden = false;
                    ov.el.style.display = "";
                  }
                }
              }
            }
          }
          for (const oldPid of touchedOldParents) {
            syncParentOverlayIsolation(oldPid, 0, postFrameCompositionSnapshots);
          }
          syncParentOverlayIsolation(op.parentId, 0, postFrameCompositionSnapshots);
          break;
        }
        case DownlinkOp.RegisterImage: {
          const prev = registeredImages.get(op.imageId);
          if (prev) {
            clearImageDecodeHandles(prev);
            if (prev.objectUrl) revokeUrlSafe(prev.objectUrl);
          }
          const pngBytes =
            op.format === IMAGE_FORMAT_PNG
              ? op.payload
              : op.format === IMAGE_FORMAT_RGBA8
                ? encodeRgba8ToPng(op.width, op.height, op.payload)
                : null;
          const objectUrl = pngBytes ? createObjectUrlForBytes(pngBytes, "image/png") : null;
          const regSeq = nextImageRegSeq++;
          const imgEntry = {
            imageId: op.imageId,
            format: op.format,
            width: op.width,
            height: op.height,
            payload: op.payload,
            pngBytes,
            objectUrl,
            regSeq,
            decoded: false,
            decodeFailed: false,
            decodedSource: null,
            decodedWidth: op.width,
            decodedHeight: op.height,
            decodeImg: null,
          };
          registeredImages.set(op.imageId, imgEntry);
          if (op.format === IMAGE_FORMAT_PNG) {
            startCanvasPngDecode(imgEntry);
          }
          break;
        }
        case DownlinkOp.SetLayoutFrame: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.x = op.x;
          v.y = op.y;
          v.width = op.width;
          v.height = op.height;
          v.el.style.left = `${op.x}px`;
          v.el.style.top = `${op.y}px`;
          v.el.style.width = `${op.width}px`;
          v.el.style.height = `${op.height}px`;
          if (v.kind === ViewKind.Image && v.imageLoaded && (v.imageTintRgba & 0xff) !== 0) {
            renderImagePresentation(v);
          }
          if (
            v.navOverlayProps &&
            (v.kind === ViewKind.NavigationStack ||
              v.kind === ViewKind.BottomSheet ||
              v.kind === ViewKind.ModalDialog)
          ) {
            syncTransitionVisualTransform(v);
          }
          break;
        }
        case DownlinkOp.SetBoxStyle: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.bgRgba = op.bgRgba;
          v.borderRgba = op.borderRgba;
          v.borderWidth = op.borderWidth;
          v.cornerRadius = op.cornerRadius;
          v.opacity = op.opacity;
          v.a11yRole = op.a11yRole;
          v.a11yLabel = op.a11yLabel;
          v.pointerEvents = op.pointerEvents;
          v.clipsToBounds = op.clipsToBounds;

          v.el.style.backgroundColor = rgbaToCss(op.bgRgba);
          v.el.style.borderRadius = op.cornerRadius > 0 ? `${op.cornerRadius}px` : "0px";
          v.el.style.opacity = String(op.opacity);
          // Inset border avoids shifting child absolute (0,0) coordinate origin (matches CALayer.borderWidth).
          if (op.borderWidth > 0 && (op.borderRgba & 0xff) > 0) {
            v.el.style.boxShadow = `inset 0 0 0 ${op.borderWidth}px ${rgbaToCss(op.borderRgba)}`;
          } else {
            v.el.style.boxShadow = "none";
          }
          if (
            v.kind !== ViewKind.ScrollView &&
            v.kind !== ViewKind.NavigationStack &&
            v.kind !== ViewKind.BottomSheet &&
            v.kind !== ViewKind.ModalDialog
          ) {
            v.el.style.overflow = op.clipsToBounds ? "hidden" : "visible";
          }
          const roleName = ARIA_ROLE_BY_CODE[op.a11yRole] || "";
          if (roleName) {
            v.el.setAttribute("role", roleName);
          } else {
            v.el.removeAttribute("role");
          }
          if (op.a11yLabel) {
            v.el.setAttribute("aria-label", op.a11yLabel);
          } else {
            v.el.removeAttribute("aria-label");
          }
          syncElementPointerEvents(v);
          break;
        }
        case DownlinkOp.SetShapedText: {
          const v = views.get(op.viewId);
          if (!v) break;
          // Acquire new ID BEFORE queuing old ID for retirement (A -> B -> A safety).
          if (op.shapedTextId > 0) {
            measurer.viewAcquire(op.shapedTextId);
          }
          if (v.hasShapedText && v.shapedTextId > 0) {
            retired.push(v.shapedTextId);
          }
          applyShapedTextToView(v, op);
          break;
        }
        case DownlinkOp.SetImage: {
          const v = views.get(op.viewId);
          if (!v) break;
          startImageLoad(v, op);
          break;
        }
        case DownlinkOp.SetScrollProps: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.scrollProps = op;
          v.el.style.overflowX = op.horizontalEnabled ? "auto" : "hidden";
          v.el.style.overflowY = op.verticalEnabled ? "auto" : "hidden";
          if (v.contentEl) {
            v.contentEl.style.width = `${op.contentWidth}px`;
            v.contentEl.style.height = `${op.contentHeight}px`;
          }
          v.el.setAttribute("data-content-width", String(op.contentWidth));
          v.el.setAttribute("data-content-height", String(op.contentHeight));
          if (op.applyOffsetCorrection) {
            clearUserScrollGesture(v);
            const maxX = Math.max(0, op.contentWidth - v.width);
            const maxY = Math.max(0, op.contentHeight - v.height);
            const targetX = op.horizontalEnabled ? clampDouble(op.offsetX, 0, maxX) : 0;
            const targetY = op.verticalEnabled ? clampDouble(op.offsetY, 0, maxY) : 0;
            v.scrollSuppressSync = true;
            try {
              v.el.scrollLeft = targetX;
              v.el.scrollTop = targetY;
            } finally {
              v.scrollSuppressSync = false;
            }
            // Arm suppression using ACTUAL DOM-committed offsets (after browser flooring/rounding/clamping, DEF-05).
            const actualX = op.horizontalEnabled && Number.isFinite(v.el.scrollLeft)
              ? Math.max(0, v.el.scrollLeft)
              : 0;
            const actualY = op.verticalEnabled && Number.isFinite(v.el.scrollTop)
              ? Math.max(0, v.el.scrollTop)
              : 0;
            armScrollSuppression(v, actualX, actualY);
          }
          break;
        }
        case DownlinkOp.SetTextInputProps: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.textInputProps = op;
          v.installingInput = true;
          try {
            if (op.placeholder) {
              v.el.setAttribute("placeholder", op.placeholder);
            } else {
              v.el.removeAttribute("placeholder");
            }
            if (!op.editable) {
              v.el.setAttribute("readonly", "readonly");
            } else {
              v.el.removeAttribute("readonly");
            }
            if (v.kind === ViewKind.TextField) {
              v.el.setAttribute("type", op.secure ? "password" : "text");
            }
            v.el.setAttribute("autocorrect", op.autocorrect ? "on" : "off");
            v.el.setAttribute("spellcheck", op.autocorrect ? "true" : "false");
            v.el.setAttribute("autocapitalize", op.autocorrect ? "sentences" : "none");
            const inputMode = KEYBOARD_TYPE_INPUTMODE[op.keyboardType] || "text";
            v.el.setAttribute("inputmode", inputMode);
            v.el.setAttribute("data-keyboard-type", String(op.keyboardType));
            const enterHint = RETURN_KEY_HINT[op.returnKeyType] || "";
            if (enterHint) {
              v.el.setAttribute("enterkeyhint", enterHint);
            } else {
              v.el.removeAttribute("enterkeyhint");
            }
            v.el.setAttribute("data-return-key-type", String(op.returnKeyType));
            const autocomplete = AUTOFILL_AUTOCOMPLETE[op.autofillKind] || "off";
            v.el.setAttribute("autocomplete", autocomplete);
            v.el.setAttribute("data-autofill-kind", String(op.autofillKind));
            v.el.style.color = rgbaToCss(op.textRgba);
            v.el.style.fontSize = `${op.fontSize}px`;

            if (header.isFullSync) {
              v.localVersion = op.basisVersion;
            }

            if (header.isFullSync || op.basisVersion >= v.localVersion) {
              if (op.focused) {
                if (isInIsolatedSubtree(v)) {
                  const len = op.text.length;
                  v.savedFocusForRestore = true;
                  v.savedSelStart = Math.max(0, Math.min(op.selStart | 0, len));
                  v.savedSelEnd = Math.max(v.savedSelStart, Math.min(op.selEnd | 0, len));
                  v.lastFocused = true;
                } else {
                  v.savedFocusForRestore = false;
                  clearAllScrollViewUserGestures();
                  if (doc.activeElement !== v.el && typeof v.el.focus === "function") {
                    v.el.focus();
                  }
                  v.lastFocused = true;
                  focusedTextViewId = v.viewId;
                }
              } else {
                if (doc.activeElement === v.el && typeof v.el.blur === "function") {
                  v.el.blur();
                }
                if (doc.activeElement === v.el) {
                  try {
                    doc.activeElement = null;
                  } catch {
                    // Read-only in real browsers.
                  }
                }
                clearTextInputCompositionAndFocus(v);
              }
            }

            if (op.applyTextSelection) {
              const versionOk = header.isFullSync || op.basisVersion >= v.localVersion;
              const composingBlocked = !header.isFullSync && v.isComposing;
              if (versionOk && !composingBlocked) {
                if (header.isFullSync || v.el.value !== op.text) {
                  v.el.value = op.text;
                  if (!header.isFullSync) textWritesApplied += 1;
                }
                const len = op.text.length;
                const ss = Math.max(0, Math.min(op.selStart | 0, len));
                const se = Math.max(ss, Math.min(op.selEnd | 0, len));
                if (typeof v.el.setSelectionRange === "function") {
                  try {
                    v.el.setSelectionRange(ss, se);
                  } catch {
                    // Ignore selection errors on unsupported input types.
                  }
                }
                v.lastSentText = op.text;
                v.lastSentSelStart = ss;
                v.lastSentSelEnd = se;
                if (header.isFullSync) {
                  if (op.markedStart >= 0 && op.markedEnd >= op.markedStart && op.markedEnd <= len) {
                    v.isComposing = true;
                    v.markedStart = op.markedStart;
                    v.markedEnd = op.markedEnd;
                    v.compStartPos = op.markedStart;
                  } else {
                    v.isComposing = false;
                    v.markedStart = -1;
                    v.markedEnd = -1;
                  }
                  v.lastSentMarkedStart = v.markedStart;
                  v.lastSentMarkedEnd = v.markedEnd;
                }
              } else if (composingBlocked) {
                textComposingWritesIgnored += 1;
              } else {
                textStaleWritesIgnored += 1;
              }
            }
          } finally {
            v.installingInput = false;
          }
          break;
        }
        case DownlinkOp.SetNavOverlayProps: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.navOverlayProps = op;
          noteObservedNavTxId(v.viewId, op.transactionId);
          v.el.setAttribute("data-nav-active-page", String(op.activePageViewId));
          v.el.setAttribute("data-nav-progress", String(op.progress));
          v.el.setAttribute("data-nav-tx-id", String(op.transactionId));
          v.el.setAttribute("data-nav-flags", String(op.navFlags));
          if (v.kind === ViewKind.NavigationStack) {
            syncOverlayDirectChildPages(v, false, 0, postFrameCompositionSnapshots);
            syncTransitionVisualTransform(v);
            if (op.restoreFocus && op.activePageViewId > 0) {
              const activeChild = views.get(op.activePageViewId);
              if (activeChild) {
                restoreSavedFocusInSubtree(activeChild);
              }
            }
          } else if (v.kind === ViewKind.BottomSheet) {
            const isOpen = isBottomSheetOpen(v);
            v.el.setAttribute("data-sheet-open", isOpen ? "true" : "false");
            syncOverlayDirectChildPages(v, true, 0, postFrameCompositionSnapshots);
            syncTransitionVisualTransform(v);
            const parentView = v.parentId > 0 ? views.get(v.parentId) : null;
            if (v.parentId >= 0 && (!parentView || parentView.kind !== ViewKind.NavigationStack)) {
              const hasAnyIsolating = syncParentOverlayIsolation(v.parentId, 0, postFrameCompositionSnapshots);
              if (!isOpen && !hasAnyIsolating && op.restoreFocus) {
                restoreFocusAfterOverlayClose(v.parentId, v.viewId, false);
              }
            } else {
              setViewA11yIsolated(v, false, postFrameCompositionSnapshots);
              syncElementPointerEvents(v);
            }
          } else if (v.kind === ViewKind.ModalDialog) {
            const isOpen = isModalDialogOpen(v);
            v.el.setAttribute("data-modal-open", isOpen ? "true" : "false");
            syncOverlayDirectChildPages(v, true, 0, postFrameCompositionSnapshots);
            syncTransitionVisualTransform(v);
            const parentView = v.parentId > 0 ? views.get(v.parentId) : null;
            if (v.parentId >= 0 && (!parentView || parentView.kind !== ViewKind.NavigationStack)) {
              const hasAnyIsolating = syncParentOverlayIsolation(v.parentId, 0, postFrameCompositionSnapshots);
              if (!isOpen && op.restoreFocus) {
                restoreFocusAfterOverlayClose(v.parentId, v.viewId, hasAnyIsolating);
              }
            } else {
              setViewA11yIsolated(v, false, postFrameCompositionSnapshots);
              syncElementPointerEvents(v);
            }
          }
          break;
        }
        case DownlinkOp.SetCanvasFrame: {
          const v = views.get(op.viewId);
          if (!v) break;
          // Acquire ALL new active_text_ids BEFORE queuing old IDs for retirement.
          const nextIds = op.activeTextIds.slice();
          for (const tid of nextIds) {
            measurer.viewAcquire(tid);
          }
          for (const oldId of v.canvasHeldTextIds) {
            if (oldId > 0) retired.push(oldId);
          }
          v.canvasHeldTextIds = nextIds;
          v.canvasLogicalWidth = op.logicalWidth;
          v.canvasLogicalHeight = op.logicalHeight;
          v.canvasScale = op.scale;
          v.canvasLastFrameFlags = op.canvasFlags;
          if (op.wireBytes && op.wireBytes.byteLength > 0) {
            v.canvasLastFrameWire = op.wireBytes.slice();
            v.canvasLastFrameActiveIds = nextIds.slice();
          } else if (op.fullRedraw) {
            v.canvasLastFrameWire = new Uint8Array(0);
            v.canvasLastFrameActiveIds = nextIds.slice();
          }
          v.canvasFrameCount += 1;
          const res = applyLocusFrameToBacking(v.canvasBacking, op, {
            createCanvas: createCanvasElement,
            measurer,
            resolveImage: resolveCanvasImage,
          });
          v.el.removeAttribute("data-canvas-placeholder");
          v.el.removeAttribute("data-canvas-backing-lost");
          v.el.setAttribute("data-canvas-backing", "true");
          v.el.setAttribute("data-canvas-width", String(op.logicalWidth));
          v.el.setAttribute("data-canvas-height", String(op.logicalHeight));
          v.el.setAttribute("data-canvas-scale", String(op.scale));
          v.el.setAttribute("data-canvas-frame-count", String(v.canvasFrameCount));
          v.el.setAttribute("data-canvas-backing-width", String(v.canvasBacking.physW));
          v.el.setAttribute("data-canvas-backing-height", String(v.canvasBacking.physH));
          v.el.setAttribute("data-canvas-render-count", String(v.canvasBacking.renderCount));
          if (!res.ok) {
            v.el.setAttribute("data-canvas-backing-error", String(res.error || "ERROR"));
          } else {
            v.el.removeAttribute("data-canvas-backing-error");
          }
          break;
        }
        case DownlinkOp.SetCanvasA11yNodes: {
          const v = views.get(op.viewId);
          if (!v) break;
          syncCanvasA11yNodesDom(v, op.nodes);
          break;
        }
        case DownlinkOp.TriggerHaptic: {
          if (op.hapticSeq > lastHapticSeq) {
            lastHapticSeq = op.hapticSeq;
            lastHapticKind = op.kind;
            hapticCount += 1;
          }
          break;
        }
        case DownlinkOp.UnregisterImage: {
          const prev = registeredImages.get(op.imageId);
          if (prev) {
            clearImageDecodeHandles(prev);
            if (prev.objectUrl) revokeUrlSafe(prev.objectUrl);
          }
          registeredImages.delete(op.imageId);
          break;
        }
        case DownlinkOp.DestroyView: {
          const v = views.get(op.viewId);
          if (!v) break;
          const oldParentId = v.parentId;
          v.detached = true;
          v.activeGestureTxId = 0;
          if (activeNavGesture && activeNavGesture.view === v) {
            activeNavGesture = null;
          }
          if (v.kind === ViewKind.CanvasView) {
            releaseAllCanvasPointers(v);
            clearCanvasA11yDom(v);
            resetCanvasBackingState(v.canvasBacking);
          }
          nextNavTxByViewId.delete(op.viewId);
          cancelPendingImageLoad(v);
          clearScrollSuppressionTimer(v);
          v.scrollSuppression = null;
          clearUserScrollState(v);
          clearTextInputCompositionAndFocus(v);
          if (v.hasShapedText && v.shapedTextId > 0) {
            retired.push(v.shapedTextId);
          }
          for (const tid of v.canvasHeldTextIds) {
            if (tid > 0) retired.push(tid);
          }
          if (v.parentId === 0) {
            removeFirst(rootChildren, op.viewId);
            removeChildFromParentDom(container, v.el);
          } else if (v.parentId > 0) {
            const parent = views.get(v.parentId);
            if (parent) {
              removeFirst(parent.children, op.viewId);
              removeChildFromParentDom(childHostEl(parent), v.el);
            }
          }
          detachViewListeners(v);
          views.delete(op.viewId);
          if (oldParentId >= 0) {
            syncParentOverlayIsolation(oldParentId, op.viewId, postFrameCompositionSnapshots);
          }
          break;
        }
        default:
          break;
      }
    }

    // Phase D: Retire old view holds FIRST, then end candidate_held staging refs.
    for (const id of retired) {
      measurer.viewRetire(id);
    }
    for (const id of staged) {
      measurer.endCandidate(id);
    }

    lastSeq = header.frameSeq;
    acceptedFrames += 1;
    lastFrameOps = header.opCount;

    // Emit clean committed snapshots for any IME-composing inputs cleared by overlay isolation (R-05).
    for (const v of postFrameCompositionSnapshots) {
      if (!v.detached && views.get(v.viewId) === v) {
        emitTextInputSnapshot(v, true);
      }
    }
    if (typeof onFrameCommitted === "function") {
      onFrameCommitted({
        instanceId,
        hostGen,
        frameSeq: header.frameSeq,
        opCount: header.opCount,
        isReplaying: isReplayingEvent,
      });
    }
    return 1;
  }

  const hostGlobalAdapter = {
    shape: (...args) => measurer.shape(...args),
    metric: (field) => measurer.metric(field),
    lineCount: () => measurer.lineCount(),
    retire: (id) => measurer.retire(id),
    submit: (u8, len) => submit(u8, len),
    requestFrame: (inst) => requestFrame(inst),
    unregisterWake: (inst) => unregisterWake(inst),
  };

  function installGlobalHost() {
    if (win) {
      win.__BASIS_WEB_HOST__ = hostGlobalAdapter;
    }
  }

  function mount(nextBridge, env = {}) {
    if (nextBridge) bridge = nextBridge;
    if (!bridge) throw new TypeError("No bridge attached to BasisWebHost");
    disposed = false;
    attachGlobalListeners();
    installGlobalHost();
    hostGen = env.hostGen ?? 1;
    lastSeq = 0;
    const width = env.width ?? 390;
    const height = env.height ?? 844;
    const scale = env.scale ?? 1;
    const darkMode = env.darkMode ? 1 : 0;
    const safeTop = env.safeTop ?? 0;
    const safeLeft = env.safeLeft ?? 0;
    const safeBottom = env.safeBottom ?? 0;
    const safeRight = env.safeRight ?? 0;
    const keyboardInset = env.keyboardInset ?? 0;
    const fontScale = env.fontScale ?? 1;
    currentEnv = normalizeEnvPayload({
      width,
      height,
      scale,
      darkMode: Boolean(darkMode),
      safeTop,
      safeLeft,
      safeBottom,
      safeRight,
      keyboardInset,
      fontScale,
    });

    container.style.width = `${width}px`;
    container.style.height = `${height}px`;

    instanceId = bridge.mount(
      hostGen,
      width,
      height,
      scale,
      darkMode,
      safeTop,
      safeLeft,
      safeBottom,
      safeRight,
      keyboardInset,
      fontScale
    );
    if (instanceId <= 0) {
      return 0;
    }
    invokeBridgeFlush(instanceId);
    return instanceId;
  }

  function flush() {
    if (disposed || !bridge || instanceId <= 0) return 0;
    cancelPendingWake();
    return invokeBridgeFlush(instanceId);
  }

  function reconnect(env = {}) {
    if (disposed || !bridge || instanceId <= 0) return 0;
    cancelPendingWake();
    for (const v of views.values()) {
      if (v.kind === ViewKind.CanvasView) {
        releaseAllCanvasPointers(v);
      }
    }
    const prevGen = hostGen;
    const prevSeq = lastSeq;
    const nextGen = env.hostGen ?? hostGen + 1;
    const width = env.width ?? 390;
    const height = env.height ?? 844;
    const scale = env.scale ?? 1;
    const darkMode = env.darkMode ? 1 : 0;
    const safeTop = env.safeTop ?? 0;
    const safeLeft = env.safeLeft ?? 0;
    const safeBottom = env.safeBottom ?? 0;
    const safeRight = env.safeRight ?? 0;
    const keyboardInset = env.keyboardInset ?? 0;
    const fontScale = env.fontScale ?? 1;

    hostGen = nextGen;
    lastSeq = 0;
    const ok = bridge.reconnect(
      instanceId,
      nextGen,
      width,
      height,
      scale,
      darkMode,
      safeTop,
      safeLeft,
      safeBottom,
      safeRight,
      keyboardInset,
      fontScale
    );
    if (ok !== 1) {
      hostGen = prevGen;
      lastSeq = prevSeq;
      return 0;
    }
    container.style.width = `${width}px`;
    container.style.height = `${height}px`;
    currentEnv = normalizeEnvPayload({
      width,
      height,
      scale,
      darkMode: Boolean(darkMode),
      safeTop,
      safeLeft,
      safeBottom,
      safeRight,
      keyboardInset,
      fontScale,
    });
    return invokeBridgeFlush(instanceId);
  }

  function refreshAssets(nextVersion = 0) {
    if (disposed) return 0;
    if (Number.isInteger(nextVersion) && nextVersion > assetCacheBust) {
      assetCacheBust = nextVersion;
    } else {
      assetCacheBust += 1;
    }
    let refreshed = 0;
    for (const v of views.values()) {
      if (
        !v.detached &&
        v.kind === ViewKind.Image &&
        typeof v.imageSource === "string" &&
        v.imageSource.startsWith("asset://")
      ) {
        startImageLoad(
          v,
          {
            requestId: v.imageRequestId,
            source: v.imageSource,
            tintRgba: v.imageTintRgba,
          },
          { forceReload: true, cacheBust: assetCacheBust }
        );
        refreshed += 1;
      }
    }
    return refreshed;
  }

  function applyReplayEvent(entry) {
    if (disposed || !bridge || instanceId <= 0) {
      return { ok: false, reason: "host_disposed", detail: "Host is disposed or unmounted" };
    }
    if (!entry || typeof entry !== "object") {
      return { ok: false, reason: "invalid_entry", detail: "Replay entry must be an object" };
    }
    const kind = entry.kind | 0;
    const viewId = entry.viewId | 0;
    const expectedViewKind = Number.isInteger(entry.viewKind) ? entry.viewKind : 0;
    const payload = entry.payload && typeof entry.payload === "object" ? entry.payload : {};

    let targetView = null;
    if (kind === UplinkKind.EnvironmentChanged) {
      if (viewId !== 0) {
        return { ok: false, reason: "invalid_view_id", detail: "EnvironmentChanged requires viewId=0" };
      }
    } else {
      if (viewId <= 0) {
        return { ok: false, reason: "invalid_view_id", detail: `Invalid viewId=${viewId}` };
      }
      targetView = views.get(viewId) ?? null;
      if (!targetView || targetView.detached) {
        return { ok: false, reason: "view_missing", detail: `View #${viewId} not found in current tree` };
      }
      if (expectedViewKind > 0 && targetView.kind !== expectedViewKind) {
        return {
          ok: false,
          reason: "view_kind_mismatch",
          detail: `View #${viewId} kind changed from ${expectedViewKind} to ${targetView.kind}`,
        };
      }
    }

    isReplayingEvent = true;
    try {
      let enqueued = false;
      switch (kind) {
        case UplinkKind.EnvironmentChanged: {
          const nextEnv = normalizeEnvPayload(payload);
          enqueued = sendEvent(kind, 0, nextEnv);
          if (enqueued) {
            container.style.width = `${nextEnv.width}px`;
            container.style.height = `${nextEnv.height}px`;
          }
          break;
        }
        case UplinkKind.Press:
          if (isInIsolatedSubtree(targetView)) {
            return { ok: false, reason: "view_isolated", detail: `View #${viewId} is isolated` };
          }
          enqueued = sendEvent(kind, viewId);
          break;
        case UplinkKind.PointerDown:
        case UplinkKind.PointerUp:
        case UplinkKind.PointerCancel:
          if (isInIsolatedSubtree(targetView)) {
            return { ok: false, reason: "view_isolated", detail: `View #${viewId} is isolated` };
          }
          enqueued = sendEvent(kind, viewId, { x: payload.x ?? 0, y: payload.y ?? 0 });
          break;
        case UplinkKind.ScrollChanged: {
          if (targetView.kind !== ViewKind.ScrollView) {
            return { ok: false, reason: "view_kind_mismatch", detail: `View #${viewId} is not a ScrollView` };
          }
          const ox = Number.isFinite(payload.offsetX) && payload.offsetX >= 0 ? payload.offsetX : 0;
          const oy = Number.isFinite(payload.offsetY) && payload.offsetY >= 0 ? payload.offsetY : 0;
          armScrollSuppression(targetView, ox, oy);
          targetView.el.scrollLeft = ox;
          targetView.el.scrollTop = oy;
          scrollEventsSent += 1;
          enqueued = sendEvent(kind, viewId, {
            offsetX: ox,
            offsetY: oy,
            viewportW: Number.isFinite(payload.viewportW) && payload.viewportW >= 0 ? payload.viewportW : Math.max(0, targetView.width),
            viewportH: Number.isFinite(payload.viewportH) && payload.viewportH >= 0 ? payload.viewportH : Math.max(0, targetView.height),
            dragging: Boolean(payload.dragging),
            decelerating: Boolean(payload.decelerating),
          });
          break;
        }
        case UplinkKind.TextInputFocus: {
          if (targetView.kind !== ViewKind.TextField && targetView.kind !== ViewKind.MultilineTextField) {
            return { ok: false, reason: "view_kind_mismatch", detail: `View #${viewId} is not a text input` };
          }
          const wantFocus = Boolean(payload.focused);
          if (wantFocus && isInIsolatedSubtree(targetView)) {
            return { ok: false, reason: "view_isolated", detail: `Text input #${viewId} is isolated` };
          }
          targetView.installingInput = true;
          try {
            if (wantFocus) {
              targetView.savedFocusForRestore = false;
              if (doc.activeElement !== targetView.el && typeof targetView.el.focus === "function") {
                targetView.el.focus();
              }
              targetView.lastFocused = true;
              focusedTextViewId = targetView.viewId;
            } else {
              if (doc.activeElement === targetView.el && typeof targetView.el.blur === "function") {
                targetView.el.blur();
              }
              clearTextInputCompositionAndFocus(targetView);
            }
          } finally {
            targetView.installingInput = false;
          }
          enqueued = sendEvent(kind, viewId, { focused: wantFocus });
          break;
        }
        case UplinkKind.TextInputSnapshot: {
          if (targetView.kind !== ViewKind.TextField && targetView.kind !== ViewKind.MultilineTextField) {
            return { ok: false, reason: "view_kind_mismatch", detail: `View #${viewId} is not a text input` };
          }
          if (isInIsolatedSubtree(targetView)) {
            return { ok: false, reason: "view_isolated", detail: `Text input #${viewId} is isolated` };
          }
          const text = typeof payload.text === "string" ? payload.text : "";
          const len = text.length;
          const ss = Math.max(0, Math.min(payload.selStart | 0, len));
          const se = Math.max(ss, Math.min(payload.selEnd | 0, len));
          const ms = payload.markedStart === undefined ? -1 : (payload.markedStart | 0);
          const me = payload.markedEnd === undefined ? -1 : (payload.markedEnd | 0);
          const focused = Boolean(payload.focused);
          if (targetView.localVersion < 0x7fffffff) {
            targetView.localVersion += 1;
          }
          targetView.installingInput = true;
          try {
            targetView.el.value = text;
            if (typeof targetView.el.setSelectionRange === "function") {
              try {
                targetView.el.setSelectionRange(ss, se);
              } catch {
                // Ignore selection errors on unsupported input types.
              }
            }
            targetView.lastSentText = text;
            targetView.lastSentSelStart = ss;
            targetView.lastSentSelEnd = se;
            targetView.lastSentMarkedStart = ms;
            targetView.lastSentMarkedEnd = me;
            targetView.isComposing = ms >= 0 && me >= ms && me <= len;
            targetView.markedStart = ms;
            targetView.markedEnd = me;
            if (focused) {
              if (doc.activeElement !== targetView.el && typeof targetView.el.focus === "function") {
                targetView.el.focus();
              }
              targetView.lastFocused = true;
              focusedTextViewId = targetView.viewId;
            }
          } finally {
            targetView.installingInput = false;
          }
          enqueued = sendEvent(kind, viewId, {
            version: targetView.localVersion,
            text,
            selStart: ss,
            selEnd: se,
            markedStart: ms,
            markedEnd: me,
            focused,
          });
          break;
        }
        case UplinkKind.TextInputSubmit:
          if (targetView.kind !== ViewKind.TextField && targetView.kind !== ViewKind.MultilineTextField) {
            return { ok: false, reason: "view_kind_mismatch", detail: `View #${viewId} is not a text input` };
          }
          textSubmitsSent += 1;
          enqueued = sendEvent(kind, viewId);
          break;
        case UplinkKind.NavTransaction: {
          if (
            targetView.kind !== ViewKind.NavigationStack &&
            targetView.kind !== ViewKind.BottomSheet &&
            targetView.kind !== ViewKind.ModalDialog
          ) {
            return { ok: false, reason: "view_kind_mismatch", detail: `View #${viewId} is not a nav/overlay container` };
          }
          const txId = payload.transactionId | 0;
          const phase = payload.phase | 0;
          const progress = Number.isFinite(payload.progress) ? payload.progress : 0;
          noteObservedNavTxId(viewId, txId);
          navTransactionsSent += 1;
          enqueued = sendEvent(kind, viewId, {
            transactionId: txId,
            phase,
            progress,
          });
          if (enqueued) {
            if (phase === NavTransactionPhase.Start || phase === NavTransactionPhase.Progress) {
              targetView.activeGestureTxId = txId;
            } else if (phase === NavTransactionPhase.Commit || phase === NavTransactionPhase.Cancel) {
              if (targetView.activeGestureTxId === txId) {
                targetView.activeGestureTxId = 0;
              }
            }
          }
          break;
        }
        case UplinkKind.CanvasA11yAction:
          if (targetView.kind !== ViewKind.CanvasView) {
            return { ok: false, reason: "view_kind_mismatch", detail: `View #${viewId} is not a CanvasView` };
          }
          enqueued = sendEvent(kind, viewId, {
            itemId: payload.itemId | 0,
            action: payload.action | 0,
          });
          break;
        default:
          return { ok: false, reason: "unsupported_kind", detail: `Unsupported replay kind=${kind}` };
      }

      if (!enqueued) {
        return { ok: false, reason: "enqueue_rejected", detail: `Failed to enqueue kind=${kind} viewId=${viewId}` };
      }
      const flushed = flush();
      if (flushed !== 1) {
        return { ok: false, reason: "flush_failed", detail: `flush() returned ${flushed}` };
      }
      return { ok: true };
    } catch (err) {
      return {
        ok: false,
        reason: "exception",
        detail: err instanceof Error ? err.message : String(err),
      };
    } finally {
      isReplayingEvent = false;
    }
  }

  function dispose() {
    if (disposed) {
      return {
        ok: true,
        clean: 1,
        liveTexts: measurer.liveCount(),
        liveViews: views.size,
        liveImages: registeredImages.size,
        activeObjectUrls: activeObjectUrls.size,
        pendingTimers: pendingTimers.size,
        globalListeners: globalListeners.length,
        retireViolations: measurer.getStats().retireViolations,
      };
    }
    cancelPendingWake();
    clearAllPendingTimers();
    activeNavGesture = null;
    let clean = 1;
    if (bridge && instanceId > 0) {
      clean = bridge.dispose(instanceId);
    }
    disposed = true;
    removeAllGlobalListeners();
    const retired = [];
    destroyAllViews(retired);
    for (const id of retired) {
      measurer.viewRetire(id);
    }
    if (win && win.__BASIS_WEB_HOST__ === hostGlobalAdapter) {
      delete win.__BASIS_WEB_HOST__;
    }
    const inst = instanceId;
    instanceId = 0;
    const mStats = measurer.getStats();
    return {
      ok:
        clean === 1 &&
        mStats.liveCount === 0 &&
        views.size === 0 &&
        registeredImages.size === 0 &&
        activeObjectUrls.size === 0 &&
        pendingTimers.size === 0 &&
        globalListeners.length === 0 &&
        mStats.retireViolations === 0,
      clean,
      instanceId: inst,
      liveTexts: mStats.liveCount,
      liveViews: views.size,
      liveImages: registeredImages.size,
      activeObjectUrls: activeObjectUrls.size,
      pendingTimers: pendingTimers.size,
      globalListeners: globalListeners.length,
      retireViolations: mStats.retireViolations,
    };
  }

  function getStats() {
    return {
      instanceId,
      hostGen,
      lastSeq,
      acceptedFrames,
      rejectedFrames,
      lastFrameOps,
      viewCount: views.size,
      rootChildCount: rootChildren.length,
      registeredImageCount: registeredImages.size,
      activeObjectUrlCount: activeObjectUrls.size,
      pendingTimerCount: pendingTimers.size,
      globalListenerCount: globalListeners.length,
      hapticCount,
      lastHapticSeq,
      lastHapticKind,
      rafScheduled,
      rafSchedulesTotal,
      rafFlushesTotal,
      staleImageCallbacksIgnored,
      externalImageBlockedCount,
      scrollEchoesSuppressed,
      scrollEventsSent,
      textWritesApplied,
      textStaleWritesIgnored,
      textComposingWritesIgnored,
      textSubmitsSent,
      blurOnTapCount,
      blurOnScrollCount,
      navTransactionsSent,
      focusRestoreCount,
      canvasPointerCalls,
      canvasBackingLostCount,
      canvasA11yActionsSent,
      canvasBlockedScrollTransitions,
      activeNavGesture: activeNavGesture !== null,
      text: measurer.getStats(),
    };
  }

  installGlobalHost();

  return {
    measurer,
    adapter: hostGlobalAdapter,
    mount,
    flush,
    submit,
    reconnect,
    dispose,
    sendEvent,
    requestFrame,
    unregisterWake,
    applyReplayEvent,
    refreshAssets,
    triggerCanvasA11yAction,
    triggerCanvasBackingLost,
    resolveCanvasImage,
    getEnvironment: () => ({ ...currentEnv }),
    setRejectNext(flag) {
      rejectNext = Boolean(flag);
    },
    getInstanceId: () => instanceId,
    getView: (id) => views.get(id | 0) ?? null,
    getViews: () => Array.from(views.values()),
    getRootChildren: () => rootChildren.slice(),
    findByLabel(label) {
      for (const v of views.values()) {
        if (v.a11yLabel === label) return v;
      }
      return null;
    },
    getStats,
  };
}
