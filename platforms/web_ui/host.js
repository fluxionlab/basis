import {
  ARIA_ROLE_BY_CODE,
  DownlinkOp,
  UplinkKind,
  VIEW_KIND_NAMES,
  ViewKind,
  encodeEvent,
  rgbaToCss,
  validateAndDecodeFrame,
} from "./wire.js";
import { BASIS_FONT_STACK, createTextMeasurer } from "./text_measurer.js";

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
    urlApi = typeof URL !== "undefined" ? URL : null,
    bridge: initialBridge = null,
  } = options;

  if (!container) {
    throw new TypeError("createBasisWebHost requires a container element");
  }
  if (!doc) {
    throw new TypeError("createBasisWebHost requires a document implementation");
  }

  const measurer = createTextMeasurer({ createCanvas, doc });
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
    }
    registeredImages.clear();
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
      const pt = computeLocalPoint(view, ev);
      if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
      sendEvent(kind, view.viewId, { x: pt.x, y: pt.y });
      requestFrame(instanceId);
    };

    add("pointerdown", onPointer(UplinkKind.PointerDown));
    add("pointerup", onPointer(UplinkKind.PointerUp));
    add("pointercancel", onPointer(UplinkKind.PointerCancel));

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
      if (kind === ViewKind.CanvasView) el.classList.add("basis-canvas-placeholder");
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
      scrollProps: null,
      textInputProps: null,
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
    for (const view of views.values()) {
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
            insertChildDomAt(parent.el, child.el, idx);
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
              if (child) removeChildFromParentDom(parent.el, child.el);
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
              reorderChildrenDomMinimal(op.parentId, parent.el, prevIds, parent.children);
            }
          }
          break;
        }
        case DownlinkOp.RegisterImage: {
          const prev = registeredImages.get(op.imageId);
          if (prev && prev.objectUrl) revokeUrlSafe(prev.objectUrl);
          registeredImages.set(op.imageId, {
            imageId: op.imageId,
            format: op.format,
            width: op.width,
            height: op.height,
            payload: op.payload,
            objectUrl: null,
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
          v.imageRequestId = op.requestId;
          v.imageTintRgba = op.tintRgba;
          v.imageSource = op.source;
          v.el.setAttribute("data-image-source", op.source);
          v.el.setAttribute("data-image-request-id", String(op.requestId));
          break;
        }
        case DownlinkOp.SetScrollProps: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.scrollProps = op;
          v.el.style.overflowX = op.horizontalEnabled ? "auto" : "hidden";
          v.el.style.overflowY = op.verticalEnabled ? "auto" : "hidden";
          break;
        }
        case DownlinkOp.SetTextInputProps: {
          const v = views.get(op.viewId);
          if (!v) break;
          v.textInputProps = op;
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
          if (op.applyTextSelection) {
            v.el.value = op.text;
          }
          v.el.style.color = rgbaToCss(op.textRgba);
          v.el.style.fontSize = `${op.fontSize}px`;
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
              removeChildFromParentDom(parent.el, v.el);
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
        retireViolations: measurer.getStats().retireViolations,
      };
    }
    cancelPendingWake();
    let clean = 1;
    if (bridge && instanceId > 0) {
      clean = bridge.dispose(instanceId);
    }
    disposed = true;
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
        mStats.retireViolations === 0,
      clean,
      instanceId: inst,
      liveTexts: mStats.liveCount,
      liveViews: views.size,
      liveImages: registeredImages.size,
      activeObjectUrls: activeObjectUrls.size,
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
      hapticCount,
      lastHapticSeq,
      lastHapticKind,
      rafScheduled,
      rafSchedulesTotal,
      rafFlushesTotal,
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
