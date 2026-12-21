import {
  ARIA_ROLE_BY_CODE,
  DownlinkOp,
  IMAGE_FORMAT_PNG,
  IMAGE_FORMAT_RGBA8,
  MAX_IMAGE_ID,
  UplinkKind,
  VIEW_KIND_NAMES,
  ViewKind,
  encodeEvent,
  rgbaToCss,
  validateAndDecodeFrame,
  validateAssetRelativePath,
} from "./wire.js";
import { BASIS_FONT_STACK, createTextMeasurer } from "./text_measurer.js";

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
    kind === ViewKind.ScrollView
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
  } = options;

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

  function clearRegisteredImages() {
    for (const img of registeredImages.values()) {
      if (img.objectUrl) revokeUrlSafe(img.objectUrl);
      img.objectUrl = null;
    }
    registeredImages.clear();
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

  function startImageLoad(view, op) {
    const sourceChanged = view.imageSource !== op.source;
    const reqChanged = view.imageRequestId !== op.requestId;
    view.imageRequestId = op.requestId;
    view.imageTintRgba = op.tintRgba;
    view.imageSource = op.source;
    view.el.setAttribute("data-image-source", op.source);
    view.el.setAttribute("data-image-request-id", String(op.requestId));

    if (!sourceChanged && !reqChanged) {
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

  function clearTextInputCompositionAndFocus(view) {
    const wasComposing = view.isComposing;
    view.isComposing = false;
    view.markedStart = -1;
    view.markedEnd = -1;
    view.lastFocused = false;
    if (focusedTextViewId === view.viewId) focusedTextViewId = 0;
    return wasComposing;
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
  }

  const onContainerPointerDown = (ev) => {
    if (disposed) return;
    clearAllScrollViewPointerDrags();
    const target = ev && ev.target ? ev.target : null;
    if (!isElementInsideInteractiveFocusTarget(target)) {
      blurActiveTextInput("tap");
    }
  };

  const onGlobalPointerEnd = () => {
    if (disposed) return;
    clearAllScrollViewPointerDrags();
  };

  const onContainerPointerMove = (ev) => {
    if (disposed) return;
    if (ev && typeof ev.buttons === "number" && ev.buttons === 0) {
      clearAllScrollViewPointerDrags();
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

  addGlobalListener(container, "pointerdown", onContainerPointerDown, true);
  addGlobalListener(container, "pointerup", onGlobalPointerEnd, true);
  addGlobalListener(container, "pointercancel", onGlobalPointerEnd, true);
  addGlobalListener(container, "pointermove", onContainerPointerMove, true);
  addGlobalListener(container, "touchend", onGlobalTouchEnd, true);
  addGlobalListener(container, "touchcancel", onGlobalTouchEnd, true);
  addGlobalListener(container, "focusin", onContainerFocusIn, true);
  if (doc && doc !== container) {
    addGlobalListener(doc, "pointerup", onGlobalPointerEnd, true);
    addGlobalListener(doc, "pointercancel", onGlobalPointerEnd, true);
    addGlobalListener(doc, "touchend", onGlobalTouchEnd, true);
    addGlobalListener(doc, "touchcancel", onGlobalTouchEnd, true);
  }
  if (win && win !== container && win !== doc) {
    addGlobalListener(win, "pointerup", onGlobalPointerEnd, true);
    addGlobalListener(win, "pointercancel", onGlobalPointerEnd, true);
    addGlobalListener(win, "touchend", onGlobalTouchEnd, true);
    addGlobalListener(win, "touchcancel", onGlobalTouchEnd, true);
  }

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
      if (bridge && typeof bridge.flush === "function" && targetInst > 0) {
        bridge.flush(targetInst);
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
    const interactive =
      !view.a11yIsolated &&
      (defaultPointerEventsForKind(view.kind) || view.pointerEvents === true);
    view.el.style.pointerEvents = interactive ? "auto" : "none";
  }

  function computeLocalPoint(view, ev) {
    let lx = 0;
    let ly = 0;
    if (ev && typeof ev.offsetX === "number" && typeof ev.offsetY === "number" && ev.target === view.el) {
      lx = ev.offsetX;
      ly = ev.offsetY;
    } else if (ev && typeof ev.clientX === "number" && typeof ev.clientY === "number") {
      const rect = typeof view.el.getBoundingClientRect === "function"
        ? view.el.getBoundingClientRect()
        : { left: view.x, top: view.y };
      lx = ev.clientX - rect.left;
      ly = ev.clientY - rect.top;
    }
    return {
      x: Number.isFinite(lx) ? lx : 0,
      y: Number.isFinite(ly) ? ly : 0,
    };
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
    return bridge.enqueueEvent(instanceId, u8, u8.byteLength) === 1;
  }

  function attachViewListeners(view) {
    const listeners = [];
    const add = (type, fn) => {
      if (typeof view.el.addEventListener === "function") {
        view.el.addEventListener(type, fn);
        listeners.push([type, fn]);
      }
    };

    if (view.kind === ViewKind.Button) {
      add("click", (ev) => {
        if (view.a11yIsolated) return;
        if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
        sendEvent(UplinkKind.Press, view.viewId);
        requestFrame(instanceId);
      });
    }

    const onPointer = (kind) => (ev) => {
      if (view.a11yIsolated) return;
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

    if (view.kind === ViewKind.ScrollView) {
      const clearSuppressionForUserScroll = () => {
        if (view.scrollSuppression) {
          clearScrollSuppressionTimer(view);
          view.scrollSuppression = null;
        }
      };
      add("wheel", (ev) => {
        if (disposed || view.a11yIsolated) return;
        blurActiveTextInput("scroll");
        if (canWheelScroll(view, ev)) {
          clearSuppressionForUserScroll();
          armUserScrollGesture(view);
        }
      });
      add("touchmove", () => {
        if (disposed || view.a11yIsolated) return;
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
        if (disposed || view.a11yIsolated) return;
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
        requestFrame(instanceId);
      });
    }

    if (view.kind === ViewKind.TextField || view.kind === ViewKind.MultilineTextField) {
      add("focus", () => {
        if (disposed) return;
        clearAllScrollViewUserGestures();
        if (view.installingInput || view.a11yIsolated) return;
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
        if (disposed || view.installingInput) return;
        const text = typeof view.el.value === "string" ? view.el.value : "";
        const start = typeof view.el.selectionStart === "number" ? view.el.selectionStart : text.length;
        view.isComposing = true;
        view.compStartPos = Math.max(0, Math.min(start | 0, text.length));
        view.markedStart = view.compStartPos;
        view.markedEnd = view.compStartPos;
      });
      add("compositionupdate", (ev) => {
        if (disposed || view.installingInput) return;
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
        view.isComposing = false;
        view.markedStart = -1;
        view.markedEnd = -1;
        emitTextInputSnapshot(view, true);
      });
      add("input", () => {
        if (disposed || view.installingInput) return;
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
        if (disposed || view.installingInput) return;
        emitTextInputSnapshot(view, false);
      });
      if (view.kind === ViewKind.TextField) {
        add("keydown", (ev) => {
          if (disposed || view.installingInput || view.a11yIsolated) return;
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
      for (const [type, fn] of view.listeners) {
        view.el.removeEventListener(type, fn);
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
      if (kind === ViewKind.CanvasView) el.classList.add("basis-canvas-placeholder");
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
    el.style.overflow = "visible";

    const view = {
      viewId,
      kind,
      el,
      contentEl,
      parentId: -1,
      children: [],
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
      installingInput: false,
      navOverlayProps: null,
      canvasHeldTextIds: [],
      canvasFrameCount: 0,
      canvasLogicalWidth: 0,
      canvasLogicalHeight: 0,
      canvasScale: 1,
      canvasA11yNodes: [],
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
    for (const view of views.values()) {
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
          break;
        }
        case DownlinkOp.RemoveChild: {
          const child = views.get(op.childId);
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
          }
          break;
        }
        case DownlinkOp.ReorderChildren: {
          if (op.parentId === 0) {
            const prevIds = rootChildren.slice();
            rootChildren = op.childIds.slice();
            reorderChildrenDomMinimal(0, container, prevIds, rootChildren);
          } else {
            const parent = views.get(op.parentId);
            if (parent) {
              const prevIds = parent.children.slice();
              parent.children = op.childIds.slice();
              reorderChildrenDomMinimal(op.parentId, childHostEl(parent), prevIds, parent.children);
            }
          }
          break;
        }
        case DownlinkOp.RegisterImage: {
          const prev = registeredImages.get(op.imageId);
          if (prev && prev.objectUrl) revokeUrlSafe(prev.objectUrl);
          const pngBytes =
            op.format === IMAGE_FORMAT_PNG
              ? op.payload
              : op.format === IMAGE_FORMAT_RGBA8
                ? encodeRgba8ToPng(op.width, op.height, op.payload)
                : null;
          const objectUrl = pngBytes ? createObjectUrlForBytes(pngBytes, "image/png") : null;
          const regSeq = nextImageRegSeq++;
          registeredImages.set(op.imageId, {
            imageId: op.imageId,
            format: op.format,
            width: op.width,
            height: op.height,
            payload: op.payload,
            pngBytes,
            objectUrl,
            regSeq,
          });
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
          if (v.kind !== ViewKind.ScrollView) {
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
              if (op.focused && !v.a11yIsolated) {
                clearAllScrollViewUserGestures();
                if (doc.activeElement !== v.el && typeof v.el.focus === "function") {
                  v.el.focus();
                }
                v.lastFocused = true;
                focusedTextViewId = v.viewId;
              } else if (!op.focused) {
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
          v.el.setAttribute("data-nav-active-page", String(op.activePageViewId));
          v.el.setAttribute("data-nav-progress", String(op.progress));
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
          v.canvasFrameCount += 1;
          v.el.setAttribute("data-canvas-placeholder", "true");
          v.el.setAttribute("data-canvas-width", String(op.logicalWidth));
          v.el.setAttribute("data-canvas-height", String(op.logicalHeight));
          v.el.setAttribute("data-canvas-scale", String(op.scale));
          v.el.setAttribute("data-canvas-frame-count", String(v.canvasFrameCount));
          break;
        }
        case DownlinkOp.SetCanvasA11yNodes: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.canvasA11yNodes = op.nodes.slice();
          v.el.setAttribute("data-canvas-a11y-count", String(v.canvasA11yNodes.length));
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
          if (prev && prev.objectUrl) revokeUrlSafe(prev.objectUrl);
          registeredImages.delete(op.imageId);
          break;
        }
        case DownlinkOp.DestroyView: {
          const v = views.get(op.viewId);
          if (!v) break;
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
    bridge.flush(instanceId);
    return instanceId;
  }

  function flush() {
    if (disposed || !bridge || instanceId <= 0) return 0;
    cancelPendingWake();
    return bridge.flush(instanceId);
  }

  function reconnect(env = {}) {
    if (disposed || !bridge || instanceId <= 0) return 0;
    cancelPendingWake();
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
    return bridge.flush(instanceId);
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
        retireViolations: measurer.getStats().retireViolations,
      };
    }
    cancelPendingWake();
    clearAllPendingTimers();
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
        mStats.retireViolations === 0,
      clean,
      instanceId: inst,
      liveTexts: mStats.liveCount,
      liveViews: views.size,
      liveImages: registeredImages.size,
      activeObjectUrls: activeObjectUrls.size,
      pendingTimers: pendingTimers.size,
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
