import {
  CANVAS_A11Y_ACTION_ACTIVATE,
  CANVAS_A11Y_ACTION_CODE_ACTIVATE,
  CANVAS_A11Y_ACTION_CODE_DECREMENT,
  CANVAS_A11Y_ACTION_CODE_DELETE,
  CANVAS_A11Y_ACTION_CODE_INCREMENT,
  CANVAS_A11Y_ACTION_DECREMENT,
  CANVAS_A11Y_ACTION_DELETE,
  CANVAS_A11Y_ACTION_INCREMENT,
  VIEW_KIND_NAMES,
  ViewKind,
} from "./wire.js";

const CANVAS_A11Y_ACTION_SPECS = Object.freeze([
  { bit: CANVAS_A11Y_ACTION_ACTIVATE, code: CANVAS_A11Y_ACTION_CODE_ACTIVATE, label: "Activate" },
  { bit: CANVAS_A11Y_ACTION_INCREMENT, code: CANVAS_A11Y_ACTION_CODE_INCREMENT, label: "Increment" },
  { bit: CANVAS_A11Y_ACTION_DECREMENT, code: CANVAS_A11Y_ACTION_CODE_DECREMENT, label: "Decrement" },
  { bit: CANVAS_A11Y_ACTION_DELETE, code: CANVAS_A11Y_ACTION_CODE_DELETE, label: "Delete" },
]);

export const MIN_TOUCH_TARGET_PT = 44.0;
export const WCAG_CONTRAST_NORMAL = 4.5;
export const WCAG_CONTRAST_LARGE = 3.0;
export const TEXT_OVERFLOW_TOLERANCE_PT = 0.5;
export const DEFAULT_LIGHT_VIEWPORT_BG_RGBA = 0xf8fafcff;
export const DEFAULT_DARK_VIEWPORT_BG_RGBA = 0x0f172aff;

const A11Y_ROLE_NAMES = Object.freeze({
  0: "None",
  1: "Group",
  2: "Text",
  3: "Button",
  4: "Image",
  5: "Header",
  6: "TextField",
  7: "ScrollArea",
  8: "Canvas",
  9: "Adjustable",
  10: "Sheet",
  11: "Dialog",
  12: "Alert",
});

function clamp01(v) {
  if (!Number.isFinite(v)) return 0;
  if (v <= 0) return 0;
  if (v >= 1) return 1;
  return v;
}

function toHex2(byteVal) {
  const n = Math.max(0, Math.min(255, byteVal | 0));
  return n.toString(16).toUpperCase().padStart(2, "0");
}

function fmtNum(v) {
  if (!Number.isFinite(v)) return "0";
  const rounded = Math.round(v * 10) / 10;
  return Number.isInteger(rounded) ? String(rounded) : rounded.toFixed(1);
}

export function unpackRgba(rgba) {
  const u = (rgba >>> 0);
  const r = (u >>> 24) & 0xff;
  const g = (u >>> 16) & 0xff;
  const b = (u >>> 8) & 0xff;
  const a = u & 0xff;
  return {
    r: r / 255,
    g: g / 255,
    b: b / 255,
    a: a / 255,
    rByte: r,
    gByte: g,
    bByte: b,
    aByte: a,
  };
}

export function formatDualColor(rgba) {
  const u = rgba >>> 0;
  const r = (u >>> 24) & 0xff;
  const g = (u >>> 16) & 0xff;
  const b = (u >>> 8) & 0xff;
  const a = u & 0xff;
  const rh = toHex2(r);
  const gh = toHex2(g);
  const bh = toHex2(b);
  const ah = toHex2(a);
  const isTransparent = a === 0;
  const isOpaque = a === 255;
  const hex = isOpaque ? `#${rh}${gh}${bh}` : `#${rh}${gh}${bh}${ah}`;
  const moonbit = isOpaque
    ? `Color::rgb(0x${rh}, 0x${gh}, 0x${bh})`
    : `Color::rgba(0x${rh}, 0x${gh}, 0x${bh}, 0x${ah})`;
  return {
    rgba: u,
    r,
    g,
    b,
    a,
    isTransparent,
    isOpaque,
    hex,
    moonbit,
    css: isTransparent
      ? "transparent"
      : isOpaque
        ? `rgb(${r}, ${g}, ${b})`
        : `rgba(${r}, ${g}, ${b}, ${Number((a / 255).toFixed(4))})`,
  };
}

export function sourceOver(dst, src) {
  const sa = clamp01(src.a);
  const da = clamp01(dst.a);
  const outA = sa + da * (1 - sa);
  if (outA <= 0) {
    return { r: 0, g: 0, b: 0, a: 0 };
  }
  return {
    r: (src.r * sa + dst.r * da * (1 - sa)) / outA,
    g: (src.g * sa + dst.g * da * (1 - sa)) / outA,
    b: (src.b * sa + dst.b * da * (1 - sa)) / outA,
    a: outA,
  };
}

export function toPremul(color) {
  const a = clamp01(color?.a ?? 0);
  return {
    r: clamp01(color?.r ?? 0) * a,
    g: clamp01(color?.g ?? 0) * a,
    b: clamp01(color?.b ?? 0) * a,
    a,
  };
}

export function overPremul(dst, src) {
  const inv = 1 - clamp01(src.a);
  return {
    r: src.r + dst.r * inv,
    g: src.g + dst.g * inv,
    b: src.b + dst.b * inv,
    a: src.a + dst.a * inv,
  };
}

export function scalePremul(p, opacity) {
  const op = clamp01(opacity);
  return {
    r: p.r * op,
    g: p.g * op,
    b: p.b * op,
    a: p.a * op,
  };
}

export function fromPremul(p) {
  const a = clamp01(p.a);
  if (a <= 0) {
    return { r: 0, g: 0, b: 0, a: 0 };
  }
  return {
    r: clamp01(p.r / a),
    g: clamp01(p.g / a),
    b: clamp01(p.b / a),
    a,
  };
}

// Isolated group compositing matching CSS / CALayer / Android RenderNode opacity semantics.
export function compositeLayerChain(chain, viewportBgRgba, leafFgRgba = null) {
  let acc = leafFgRgba === null ? { r: 0, g: 0, b: 0, a: 0 } : toPremul(unpackRgba(leafFgRgba));
  if (Array.isArray(chain)) {
    for (let i = chain.length - 1; i >= 0; i--) {
      const layer = chain[i];
      const layerBg = toPremul(unpackRgba(layer.bgRgba));
      acc = scalePremul(overPremul(layerBg, acc), layer.opacity);
    }
  }
  const vpBg = toPremul(unpackRgba(viewportBgRgba));
  return fromPremul(overPremul(vpBg, acc));
}

export function srgbToLinear(c) {
  const x = clamp01(c);
  return x <= 0.04045 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4);
}

export function relativeLuminance(rgb) {
  return 0.2126 * srgbToLinear(rgb.r) + 0.7152 * srgbToLinear(rgb.g) + 0.0722 * srgbToLinear(rgb.b);
}

export function contrastRatioFromColors(fg, bg) {
  const l1 = relativeLuminance(fg);
  const l2 = relativeLuminance(bg);
  const lighter = Math.max(l1, l2);
  const darker = Math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

export function computeContrastRatio(fgRgba, bgRgba) {
  const bg = unpackRgba(bgRgba);
  const fg = sourceOver(bg, unpackRgba(fgRgba));
  return contrastRatioFromColors(fg, bg);
}

export function isLargeText(fontSize, fontWeight) {
  const fs = Number.isFinite(fontSize) ? fontSize : 14;
  const fw = Number.isFinite(fontWeight) ? fontWeight : 400;
  return fs >= 18 || (fw >= 700 && fs >= 14);
}

export function isInteractiveView(view) {
  if (!view) return false;
  if (
    view.kind === ViewKind.Button ||
    view.kind === ViewKind.TextField ||
    view.kind === ViewKind.MultilineTextField
  ) {
    return true;
  }
  return view.pointerEvents === true;
}

function isClosedOverlay(view) {
  if (!view) return false;
  if (view.kind === ViewKind.BottomSheet) {
    return !(view.navOverlayProps && view.navOverlayProps.sheetOpen);
  }
  if (view.kind === ViewKind.ModalDialog) {
    return !(view.navOverlayProps && view.navOverlayProps.activePageViewId > 0);
  }
  return false;
}

function isDomHidden(view) {
  const el = view?.el;
  if (!el) return false;
  if (el.hidden === true) return true;
  const style = el.style;
  if (style) {
    if (style.display === "none") return true;
    if (style.visibility === "hidden") return true;
  }
  return false;
}

function intersectRects(a, b) {
  if (!a || !b) return null;
  const x1 = Math.max(a.x, b.x);
  const y1 = Math.max(a.y, b.y);
  const x2 = Math.min(a.x + a.width, b.x + b.width);
  const y2 = Math.min(a.y + a.height, b.y + b.height);
  if (x2 <= x1 || y2 <= y1) {
    return null;
  }
  return { x: x1, y: y1, width: x2 - x1, height: y2 - y1 };
}

function isOverlayClippingKind(kind) {
  return (
    kind === ViewKind.ScrollView ||
    kind === ViewKind.NavigationStack ||
    kind === ViewKind.BottomSheet ||
    kind === ViewKind.ModalDialog
  );
}

function resolveViewFontMeta(view, measurer) {
  const shaped =
    view && view.shapedTextId > 0 && measurer && typeof measurer.get === "function"
      ? measurer.get(view.shapedTextId)
      : null;
  const fontSize =
    (shaped && Number.isFinite(shaped.fontSize) ? shaped.fontSize : null) ??
    (view?.textInputProps && Number.isFinite(view.textInputProps.fontSize)
      ? view.textInputProps.fontSize
      : null) ??
    (Number.isFinite(view?.fontSize) ? view.fontSize : 14);
  const fontWeight = shaped && Number.isFinite(shaped.fontWeight) ? shaped.fontWeight : 400;
  return { shaped, fontSize, fontWeight };
}

export function buildViewSnapshot(host, env = null) {
  const effectiveEnv =
    env || (host && typeof host.getEnvironment === "function" ? host.getEnvironment() : null) || {};
  const viewportWidth = Number.isFinite(effectiveEnv.width) && effectiveEnv.width > 0 ? effectiveEnv.width : 390;
  const viewportHeight = Number.isFinite(effectiveEnv.height) && effectiveEnv.height > 0 ? effectiveEnv.height : 844;
  const viewportBgRgba = effectiveEnv.darkMode
    ? DEFAULT_DARK_VIEWPORT_BG_RGBA
    : DEFAULT_LIGHT_VIEWPORT_BG_RGBA;
  const viewportRect = { x: 0, y: 0, width: viewportWidth, height: viewportHeight };

  const nodes = [];
  const byId = new Map();
  const roots = [];
  let isolatedCount = 0;
  let skippedCount = 0;

  if (!host || typeof host.getRootChildren !== "function" || typeof host.getView !== "function") {
    return {
      nodes,
      byId,
      roots,
      viewportWidth,
      viewportHeight,
      viewportBgRgba,
      isolatedCount,
      skippedCount,
    };
  }

  const measurer = host.measurer || null;
  const rootIds = host.getRootChildren() || [];
  let paintOrder = 0;

  function visit(
    viewId,
    parentEntry,
    parentOffsetX,
    parentOffsetY,
    clipRect,
    parentOpacity,
    parentIsolated,
    parentInactive,
    parentClosed,
    parentHidden,
    layerChain,
    depth,
    guardSet
  ) {
    if (guardSet.has(viewId)) return null;
    const view = host.getView(viewId);
    if (!view || view.detached) return null;
    guardSet.add(viewId);

    const selfOpacity = Number.isFinite(view.opacity) ? clamp01(view.opacity) : 1;
    const effectiveOpacity = parentOpacity * selfOpacity;
    const ownIsolated = Boolean(view.a11yIsolated);
    const closedOverlay = isClosedOverlay(view);
    const domHidden = isDomHidden(view);

    let navChildInactive = false;
    if (parentEntry) {
      const pView = parentEntry.view;
      const navProps = pView.navOverlayProps;
      if (navProps) {
        if (
          pView.kind === ViewKind.NavigationStack ||
          pView.kind === ViewKind.BottomSheet ||
          pView.kind === ViewKind.ModalDialog
        ) {
          if (navProps.activePageViewId > 0 && viewId !== navProps.activePageViewId) {
            navChildInactive = true;
          } else if (
            (pView.kind === ViewKind.BottomSheet || pView.kind === ViewKind.ModalDialog) &&
            navProps.modalA11yIsolate &&
            viewId !== navProps.activePageViewId
          ) {
            navChildInactive = true;
          }
        }
      }
    }

    const inheritedIsolated = parentIsolated || ownIsolated;
    const insideClosed = parentClosed || closedOverlay;
    const insideInactive = parentInactive || navChildInactive;
    const insideHidden = parentHidden || domHidden;

    // Account for interactive transition transforms matching host.js syncTransitionVisualTransform.
    let shiftX = 0;
    let shiftY = 0;
    if (
      parentEntry &&
      parentEntry.view.kind === ViewKind.NavigationStack &&
      parentEntry.view.navOverlayProps &&
      parentEntry.view.navOverlayProps.activePageViewId === viewId
    ) {
      const progress = clamp01(parentEntry.view.navOverlayProps.progress);
      if (progress > 0 && parentEntry.view.width > 0) {
        shiftX = progress * parentEntry.view.width;
      }
    }
    if (view.kind === ViewKind.BottomSheet && view.navOverlayProps && view.navOverlayProps.sheetOpen) {
      const progress = clamp01(view.navOverlayProps.progress);
      if (progress > 0 && view.height > 0) {
        shiftY = progress * view.height;
      }
    }

    const vx = parentOffsetX + (Number.isFinite(view.x) ? view.x : 0) + shiftX;
    const vy = parentOffsetY + (Number.isFinite(view.y) ? view.y : 0) + shiftY;
    const vw = Number.isFinite(view.width) ? view.width : 0;
    const vh = Number.isFinite(view.height) ? view.height : 0;
    const rect = { x: vx, y: vy, width: vw, height: vh };
    const relRect = {
      x: Number.isFinite(view.x) ? view.x : 0,
      y: Number.isFinite(view.y) ? view.y : 0,
      width: vw,
      height: vh,
    };

    const visibleRect = intersectRects(rect, clipRect);
    const clips = isOverlayClippingKind(view.kind) || view.clipsToBounds === true;
    const childClipRect = clips ? intersectRects(rect, clipRect) : clipRect;

    const scrollLeft =
      view.kind === ViewKind.ScrollView && Number.isFinite(view.el?.scrollLeft)
        ? Math.max(0, view.el.scrollLeft)
        : 0;
    const scrollTop =
      view.kind === ViewKind.ScrollView && Number.isFinite(view.el?.scrollTop)
        ? Math.max(0, view.el.scrollTop)
        : 0;

    const nextLayerChain = layerChain.concat([{ bgRgba: view.bgRgba >>> 0, opacity: selfOpacity }]);
    const effectiveBg = compositeLayerChain(nextLayerChain, viewportBgRgba, null);

    const active =
      !inheritedIsolated &&
      !insideClosed &&
      !insideInactive &&
      !insideHidden &&
      effectiveOpacity > 0 &&
      vw > 0 &&
      vh > 0;

    const skipReason = inheritedIsolated
      ? "isolated"
      : insideClosed
        ? "closed"
        : insideInactive
          ? "inactive"
          : insideHidden
            ? "hidden"
            : effectiveOpacity <= 0
              ? "opacity_zero"
              : vw <= 0 || vh <= 0
                ? "empty_rect"
                : null;

    if (!active) {
      skippedCount += 1;
      if (inheritedIsolated) isolatedCount += 1;
    }

    const { shaped, fontSize, fontWeight } = resolveViewFontMeta(view, measurer);
    const kindName = VIEW_KIND_NAMES[view.kind] || `Kind(${view.kind})`;
    const roleName = A11Y_ROLE_NAMES[view.a11yRole] || `Role(${view.a11yRole})`;

    const entry = {
      viewId,
      kind: view.kind,
      kindName,
      roleName,
      view,
      parentId: parentEntry ? parentEntry.viewId : 0,
      parentRect: parentEntry ? parentEntry.rect : viewportRect,
      depth,
      paintOrder: paintOrder++,
      rect,
      relRect,
      visibleRect,
      scrollLeft,
      scrollTop,
      selfOpacity,
      effectiveOpacity,
      effectiveBg,
      compositeChain: nextLayerChain,
      a11yIsolated: ownIsolated,
      inheritedIsolated,
      insideClosed,
      insideInactive,
      insideHidden,
      active,
      skipReason,
      shaped,
      fontSize,
      fontWeight,
      children: [],
    };

    nodes.push(entry);
    byId.set(viewId, entry);

    const childIds = Array.isArray(view.children) ? view.children : [];
    const childOffsetX = vx - scrollLeft;
    const childOffsetY = vy - scrollTop;
    for (const cid of childIds) {
      const childEntry = visit(
        cid,
        entry,
        childOffsetX,
        childOffsetY,
        childClipRect,
        effectiveOpacity,
        inheritedIsolated,
        insideInactive,
        insideClosed,
        insideHidden,
        nextLayerChain,
        depth + 1,
        guardSet
      );
      if (childEntry) {
        entry.children.push(childEntry);
      }
    }

    guardSet.delete(viewId);
    return entry;
  }

  const guardSet = new Set();
  for (const rid of rootIds) {
    const rootEntry = visit(
      rid,
      null,
      0,
      0,
      viewportRect,
      1,
      false,
      false,
      false,
      false,
      [],
      0,
      guardSet
    );
    if (rootEntry) roots.push(rootEntry);
  }

  return {
    nodes,
    byId,
    roots,
    viewportWidth,
    viewportHeight,
    viewportBgRgba,
    isolatedCount,
    skippedCount,
  };
}

export function hitTestPoint(snapshot, x, y) {
  if (!snapshot || !Array.isArray(snapshot.nodes)) return null;
  let best = null;
  for (const entry of snapshot.nodes) {
    if (!entry.active) continue;
    const hitRect = entry.visibleRect;
    if (!hitRect) continue;
    if (
      x >= hitRect.x &&
      x <= hitRect.x + hitRect.width &&
      y >= hitRect.y &&
      y <= hitRect.y + hitRect.height
    ) {
      if (!best || entry.paintOrder > best.paintOrder) {
        best = entry;
      }
    }
  }
  return best;
}

function intervalOverlap(a0, a1, b0, b1) {
  const start = Math.max(a0, b0);
  const end = Math.min(a1, b1);
  return end > start ? { start, end, len: end - start } : null;
}

export function computeSpacingGuides(entry, snapshot) {
  if (!entry || !snapshot) {
    return { parent: null, siblings: [] };
  }
  const r = entry.rect;
  const p = entry.parentRect || {
    x: 0,
    y: 0,
    width: snapshot.viewportWidth,
    height: snapshot.viewportHeight,
  };

  const parent = {
    parentId: entry.parentId,
    parentRect: p,
    top: r.y - p.y,
    left: r.x - p.x,
    bottom: p.y + p.height - (r.y + r.height),
    right: p.x + p.width - (r.x + r.width),
  };

  const siblingEntries =
    entry.parentId > 0
      ? snapshot.byId.get(entry.parentId)?.children || []
      : snapshot.roots || [];

  let nearestAbove = null;
  let nearestBelow = null;
  let nearestLeft = null;
  let nearestRight = null;

  for (const sib of siblingEntries) {
    if (sib.viewId === entry.viewId || !sib.active) continue;
    const s = sib.rect;
    const hOv = intervalOverlap(r.x, r.x + r.width, s.x, s.x + s.width);
    const vOv = intervalOverlap(r.y, r.y + r.height, s.y, s.y + s.height);

    if (hOv) {
      if (s.y + s.height <= r.y + 0.01) {
        const gap = Math.max(0, r.y - (s.y + s.height));
        if (!nearestAbove || gap < nearestAbove.gap) {
          const midX = (hOv.start + hOv.end) / 2;
          nearestAbove = {
            siblingId: sib.viewId,
            axis: "vertical",
            side: "top",
            gap,
            x1: midX,
            y1: s.y + s.height,
            x2: midX,
            y2: r.y,
            label: `${fmtNum(gap)}`,
          };
        }
      } else if (s.y >= r.y + r.height - 0.01) {
        const gap = Math.max(0, s.y - (r.y + r.height));
        if (!nearestBelow || gap < nearestBelow.gap) {
          const midX = (hOv.start + hOv.end) / 2;
          nearestBelow = {
            siblingId: sib.viewId,
            axis: "vertical",
            side: "bottom",
            gap,
            x1: midX,
            y1: r.y + r.height,
            x2: midX,
            y2: s.y,
            label: `${fmtNum(gap)}`,
          };
        }
      }
    }

    if (vOv) {
      if (s.x + s.width <= r.x + 0.01) {
        const gap = Math.max(0, r.x - (s.x + s.width));
        if (!nearestLeft || gap < nearestLeft.gap) {
          const midY = (vOv.start + vOv.end) / 2;
          nearestLeft = {
            siblingId: sib.viewId,
            axis: "horizontal",
            side: "left",
            gap,
            x1: s.x + s.width,
            y1: midY,
            x2: r.x,
            y2: midY,
            label: `${fmtNum(gap)}`,
          };
        }
      } else if (s.x >= r.x + r.width - 0.01) {
        const gap = Math.max(0, s.x - (r.x + r.width));
        if (!nearestRight || gap < nearestRight.gap) {
          const midY = (vOv.start + vOv.end) / 2;
          nearestRight = {
            siblingId: sib.viewId,
            axis: "horizontal",
            side: "right",
            gap,
            x1: r.x + r.width,
            y1: midY,
            x2: s.x,
            y2: midY,
            label: `${fmtNum(gap)}`,
          };
        }
      }
    }
  }

  const siblings = [nearestAbove, nearestBelow, nearestLeft, nearestRight].filter(Boolean);
  return { parent, siblings };
}

function getAuditTextMeta(entry) {
  const v = entry.view;
  if (v.kind === ViewKind.Text) {
    const str = typeof v.text === "string" ? v.text : "";
    if (str.trim().length === 0) return null;
    return {
      text: str,
      textRgba: v.textRgba >>> 0,
      fontSize: entry.fontSize,
      fontWeight: entry.fontWeight,
      shaped: entry.shaped,
    };
  }
  if (v.kind === ViewKind.Button && v.hasShapedText) {
    const str = typeof v.text === "string" ? v.text : "";
    if (str.trim().length === 0) return null;
    return {
      text: str,
      textRgba: v.textRgba >>> 0,
      fontSize: entry.fontSize,
      fontWeight: entry.fontWeight,
      shaped: entry.shaped,
    };
  }
  if (v.kind === ViewKind.TextField || v.kind === ViewKind.MultilineTextField) {
    const rawVal =
      typeof v.el?.value === "string"
        ? v.el.value
        : typeof v.textInputProps?.text === "string"
          ? v.textInputProps.text
          : "";
    if (rawVal.trim().length === 0) return null;
    const textRgba =
      v.textInputProps && Number.isFinite(v.textInputProps.textRgba)
        ? v.textInputProps.textRgba >>> 0
        : v.textRgba >>> 0;
    return {
      text: rawVal,
      textRgba,
      fontSize: entry.fontSize,
      fontWeight: entry.fontWeight,
      shaped: null,
    };
  }
  return null;
}

export function runUxAudit(host, env = null, existingSnapshot = null) {
  const snapshot = existingSnapshot || buildViewSnapshot(host, env);
  const issues = [];
  const byCategory = {
    touch_target: [],
    contrast: [],
    truncation: [],
  };
  let scannedCount = 0;

  for (const entry of snapshot.nodes) {
    if (!entry.active) continue;
    scannedCount += 1;
    const v = entry.view;
    const r = entry.rect;

    // 1. Touch target check (< 44.0pt width or height).
    if (isInteractiveView(v)) {
      if (r.width < MIN_TOUCH_TARGET_PT - 1e-9 || r.height < MIN_TOUCH_TARGET_PT - 1e-9) {
        const issue = {
          id: `touch_target:${entry.viewId}`,
          category: "touch_target",
          viewId: entry.viewId,
          kindName: entry.kindName,
          a11yLabel: v.a11yLabel || "",
          rect: r,
          message: `Touch target ${fmtNum(r.width)}×${fmtNum(r.height)}pt < ${MIN_TOUCH_TARGET_PT}pt`,
          actualWidth: r.width,
          actualHeight: r.height,
          requiredMin: MIN_TOUCH_TARGET_PT,
        };
        issues.push(issue);
        byCategory.touch_target.push(issue);
      }
    }

    // 2. Contrast & truncation checks.
    const textMeta = getAuditTextMeta(entry);
    if (textMeta) {
      const bg = compositeLayerChain(entry.compositeChain, snapshot.viewportBgRgba, null);
      const compositedFg = compositeLayerChain(entry.compositeChain, snapshot.viewportBgRgba, textMeta.textRgba);
      const ratio = contrastRatioFromColors(compositedFg, bg);
      const large = isLargeText(textMeta.fontSize, textMeta.fontWeight);
      const threshold = large ? WCAG_CONTRAST_LARGE : WCAG_CONTRAST_NORMAL;
      if (ratio < threshold - 1e-6) {
        const bgRgba =
          ((Math.round(bg.r * 255) & 0xff) << 24) |
          ((Math.round(bg.g * 255) & 0xff) << 16) |
          ((Math.round(bg.b * 255) & 0xff) << 8) |
          0xff;
        const issue = {
          id: `contrast:${entry.viewId}`,
          category: "contrast",
          viewId: entry.viewId,
          kindName: entry.kindName,
          a11yLabel: v.a11yLabel || "",
          rect: r,
          text: textMeta.text,
          ratio: Number(ratio.toFixed(2)),
          threshold,
          isLargeText: large,
          fgHex: formatDualColor(textMeta.textRgba).hex,
          bgHex: formatDualColor(bgRgba >>> 0).hex,
          message: `Contrast ${ratio.toFixed(2)}:1 < ${threshold.toFixed(1)}:1 (${large ? "large" : "normal"})`,
        };
        issues.push(issue);
        byCategory.contrast.push(issue);
      }

      if (textMeta.shaped) {
        const s = textMeta.shaped;
        const isTruncated = s.truncated === true;
        const overflowsW = Number.isFinite(s.width) && s.width > r.width + TEXT_OVERFLOW_TOLERANCE_PT;
        const overflowsH = Number.isFinite(s.height) && s.height > r.height + TEXT_OVERFLOW_TOLERANCE_PT;
        if (isTruncated || overflowsW || overflowsH) {
          const reason = isTruncated ? "truncated" : "overflow";
          const issue = {
            id: `truncation:${entry.viewId}`,
            category: "truncation",
            viewId: entry.viewId,
            kindName: entry.kindName,
            a11yLabel: v.a11yLabel || "",
            rect: r,
            text: textMeta.text,
            reason,
            truncated: isTruncated,
            measuredWidth: s.width,
            measuredHeight: s.height,
            boxWidth: r.width,
            boxHeight: r.height,
            message: isTruncated
              ? `Text truncated (${s.maxLines > 0 ? `maxLines=${s.maxLines}` : "clipped"}${s.ellipsis ? ", ellipsis" : ""})`
              : `Text overflow ${fmtNum(s.width)}×${fmtNum(s.height)}pt > ${fmtNum(r.width)}×${fmtNum(r.height)}pt`,
          };
          issues.push(issue);
          byCategory.truncation.push(issue);
        }
      }
    }
  }

  return {
    issues,
    byCategory,
    scannedCount,
    skippedCount: snapshot.skippedCount,
    isolatedCount: snapshot.isolatedCount,
    viewportBgRgba: snapshot.viewportBgRgba,
  };
}

export function filterTreeEntries(snapshot, rawQuery) {
  const query = typeof rawQuery === "string" ? rawQuery.trim().toLowerCase() : "";
  const matchedIds = new Set();
  const visibleIds = new Set();
  if (!snapshot || !Array.isArray(snapshot.nodes)) {
    return { matchedIds, visibleIds, query };
  }
  if (!query) {
    for (const entry of snapshot.nodes) {
      matchedIds.add(entry.viewId);
      visibleIds.add(entry.viewId);
    }
    return { matchedIds, visibleIds, query };
  }
  const normalizedIdQuery = query.startsWith("#") ? query.slice(1) : query;
  for (const entry of snapshot.nodes) {
    const idStr = String(entry.viewId);
    const kindStr = entry.kindName.toLowerCase();
    const labelStr = (entry.view.a11yLabel || "").toLowerCase();
    const matches =
      (normalizedIdQuery.length > 0 && idStr.includes(normalizedIdQuery)) ||
      kindStr.includes(query) ||
      labelStr.includes(query);
    if (matches) {
      matchedIds.add(entry.viewId);
      visibleIds.add(entry.viewId);
      let pid = entry.parentId;
      let guard = 0;
      while (pid > 0 && guard < 1024) {
        visibleIds.add(pid);
        const parent = snapshot.byId.get(pid);
        pid = parent ? parent.parentId : 0;
        guard += 1;
      }
    }
  }
  return { matchedIds, visibleIds, query };
}

function setElStyle(el, prop, value) {
  if (el && el.style) {
    el.style[prop] = value;
  }
}

function clearChildren(el) {
  if (!el) return;
  if (Array.isArray(el.children)) {
    while (el.children.length > 0) {
      const child = el.children[el.children.length - 1];
      if (typeof el.removeChild === "function") {
        el.removeChild(child);
      } else {
        el.children.pop();
      }
    }
  } else if (typeof el.textContent === "string") {
    el.textContent = "";
  }
}

function makeDiv(doc, className, text = "") {
  const el = doc.createElement("div");
  if (className) {
    if (el.className !== undefined) {
      el.className = className;
    }
    if (el.classList && typeof el.classList.add === "function") {
      for (const cls of className.split(/\s+/)) {
        if (cls) el.classList.add(cls);
      }
    }
  }
  if (text !== "") {
    el.textContent = text;
  }
  return el;
}

export function createInspectorController(options = {}) {
  const doc = options.doc || (typeof document !== "undefined" ? document : null);
  const win = options.win || (typeof globalThis !== "undefined" ? globalThis : null);
  const getHost = typeof options.getHost === "function" ? options.getHost : () => null;
  const getEnv = typeof options.getEnv === "function" ? options.getEnv : () => null;
  const getVisualScale =
    typeof options.getVisualScale === "function" ? options.getVisualScale : () => 1;
  const onLayoutChange =
    typeof options.onLayoutChange === "function" ? options.onLayoutChange : () => {};
  const clipboardWrite =
    typeof options.clipboardWrite === "function"
      ? options.clipboardWrite
      : async (text) => {
          const nav = win?.navigator;
          if (nav?.clipboard && typeof nav.clipboard.writeText === "function") {
            await nav.clipboard.writeText(text);
            return true;
          }
          return false;
        };

  const elById = (id) => (doc && typeof doc.getElementById === "function" ? doc.getElementById(id) : null);

  let inspectEnabled = false;
  let auditEnabled = false;
  let activeTab = "inspect";
  let selectedViewId = 0;
  let selectedCanvasA11yItemId = 0;
  let hoveredViewId = 0;
  let searchQuery = "";
  let collapsedIds = new Set();
  let lastSnapshot = null;
  let lastAudit = null;
  let lastCopied = null;
  let refreshCount = 0;
  let disposed = false;

  const baseListeners = [];
  const overlayListeners = [];
  const pendingTimers = new Set();

  function addTrackedListener(list, target, type, fn, capture = false) {
    if (!target || typeof target.addEventListener !== "function") return;
    target.addEventListener(type, fn, capture);
    list.push({ target, type, fn, capture });
  }

  function removeTrackedListeners(list) {
    while (list.length > 0) {
      const rec = list.pop();
      if (rec.target && typeof rec.target.removeEventListener === "function") {
        rec.target.removeEventListener(rec.type, rec.fn, rec.capture);
      }
    }
  }

  function clearTimers() {
    for (const tid of pendingTimers) {
      if (win && typeof win.clearTimeout === "function") {
        win.clearTimeout(tid);
      } else if (typeof clearTimeout === "function") {
        clearTimeout(tid);
      }
    }
    pendingTimers.clear();
  }

  function overlayEl() {
    return options.overlayEl || elById("basis-inspector-overlay");
  }
  function auditOverlayEl() {
    return options.auditOverlayEl || elById("basis-audit-overlay");
  }
  function panelEl() {
    return options.panelEl || elById("basis-inspector-panel");
  }
  function treeEl() {
    return options.treeEl || elById("basis-inspector-tree");
  }
  function detailEl() {
    return options.detailEl || elById("basis-inspector-detail");
  }
  function searchInputEl() {
    return options.searchInputEl || elById("basis-tree-search");
  }
  function auditSummaryEl() {
    return options.auditSummaryEl || elById("basis-audit-summary");
  }
  function auditListEl() {
    return options.auditListEl || elById("basis-audit-list");
  }
  function inspectToggleBtn() {
    return options.inspectToggleBtn || elById("basis-inspect-toggle");
  }
  function auditToggleBtn() {
    return options.auditToggleBtn || elById("basis-audit-toggle");
  }
  function auditCountEl() {
    return options.auditCountEl || elById("basis-audit-count");
  }
  function tabInspectBtn() {
    return options.tabInspectBtn || elById("basis-inspector-tab-inspect");
  }
  function tabAuditBtn() {
    return options.tabAuditBtn || elById("basis-inspector-tab-audit");
  }
  function tabInspectPane() {
    return elById("basis-inspector-pane-inspect");
  }
  function tabAuditPane() {
    return elById("basis-inspector-pane-audit");
  }
  function closeBtn() {
    return options.closeBtn || elById("basis-inspector-close");
  }
  function viewportEl() {
    return elById("basis-viewport");
  }

  function copyText(text) {
    lastCopied = String(text ?? "");
    try {
      const res = clipboardWrite(lastCopied);
      if (res && typeof res.catch === "function") {
        res.catch(() => {});
      }
    } catch {
      // Clipboard API may be unavailable in headless contexts.
    }
    return lastCopied;
  }

  function computeLogicalFromEvent(ev) {
    const vp = viewportEl() || overlayEl();
    const rect = vp && typeof vp.getBoundingClientRect === "function" ? vp.getBoundingClientRect() : { left: 0, top: 0 };
    const rawScale = Number(getVisualScale());
    const scale = Number.isFinite(rawScale) && rawScale > 0 ? rawScale : 1;
    const cx = Number.isFinite(ev?.clientX) ? ev.clientX : rect.left;
    const cy = Number.isFinite(ev?.clientY) ? ev.clientY : rect.top;
    return {
      x: (cx - rect.left) / scale,
      y: (cy - rect.top) / scale,
    };
  }

  function blockEvent(ev) {
    if (!ev) return;
    if (typeof ev.preventDefault === "function") ev.preventDefault();
    if (typeof ev.stopPropagation === "function") ev.stopPropagation();
  }

  function handleOverlayPointerMove(ev) {
    blockEvent(ev);
    const pt = computeLogicalFromEvent(ev);
    const hit = hitTestPoint(lastSnapshot, pt.x, pt.y);
    const nextId = hit ? hit.viewId : 0;
    if (nextId !== hoveredViewId) {
      hoveredViewId = nextId;
      renderOverlay();
    }
  }

  function handleOverlayClick(ev) {
    blockEvent(ev);
    const pt = computeLogicalFromEvent(ev);
    const hit = hitTestPoint(lastSnapshot, pt.x, pt.y);
    if (hit) {
      selectView(hit.viewId);
    } else {
      selectView(0);
    }
  }

  function syncOverlayListeners() {
    const ov = overlayEl();
    removeTrackedListeners(overlayListeners);
    if (!inspectEnabled || !ov || disposed) {
      return;
    }
    addTrackedListener(overlayListeners, ov, "pointermove", handleOverlayPointerMove, false);
    addTrackedListener(overlayListeners, ov, "pointerdown", blockEvent, false);
    addTrackedListener(overlayListeners, ov, "pointerup", blockEvent, false);
    addTrackedListener(overlayListeners, ov, "mousedown", blockEvent, false);
    addTrackedListener(overlayListeners, ov, "mouseup", blockEvent, false);
    addTrackedListener(overlayListeners, ov, "touchstart", blockEvent, false);
    addTrackedListener(overlayListeners, ov, "click", handleOverlayClick, false);
  }

  function renderToggleButtons() {
    const iBtn = inspectToggleBtn();
    if (iBtn) {
      iBtn.setAttribute("aria-pressed", inspectEnabled ? "true" : "false");
      if (inspectEnabled) iBtn.setAttribute("data-active", "true");
      else iBtn.removeAttribute("data-active");
    }
    const aBtn = auditToggleBtn();
    if (aBtn) {
      aBtn.setAttribute("aria-pressed", auditEnabled ? "true" : "false");
      if (auditEnabled) aBtn.setAttribute("data-active", "true");
      else aBtn.removeAttribute("data-active");
    }
    const cnt = auditCountEl();
    if (cnt) {
      cnt.textContent = lastAudit ? String(lastAudit.issues.length) : "0";
    }
    const pEl = panelEl();
    if (pEl) {
      pEl.hidden = !(inspectEnabled || auditEnabled);
    }
    const tInspect = tabInspectBtn();
    const tAudit = tabAuditBtn();
    if (tInspect) {
      tInspect.setAttribute("aria-selected", activeTab === "inspect" ? "true" : "false");
      if (activeTab === "inspect") tInspect.setAttribute("data-active", "true");
      else tInspect.removeAttribute("data-active");
    }
    if (tAudit) {
      tAudit.setAttribute("aria-selected", activeTab === "audit" ? "true" : "false");
      if (activeTab === "audit") tAudit.setAttribute("data-active", "true");
      else tAudit.removeAttribute("data-active");
    }
    const paneI = tabInspectPane();
    const paneA = tabAuditPane();
    if (paneI) paneI.hidden = activeTab !== "inspect";
    if (paneA) paneA.hidden = activeTab !== "audit";
  }

  function renderOverlay() {
    const ov = overlayEl();
    if (!ov || !doc) return;
    clearChildren(ov);
    ov.hidden = !inspectEnabled;
    if (!inspectEnabled) {
      setElStyle(ov, "pointerEvents", "none");
      return;
    }
    setElStyle(ov, "pointerEvents", "auto");
    if (!lastSnapshot) return;

    const hoverEntry =
      hoveredViewId > 0 && hoveredViewId !== selectedViewId
        ? lastSnapshot.byId.get(hoveredViewId) || null
        : null;
    if (hoverEntry) {
      const box = makeDiv(doc, "basis-inspect-box basis-inspect-hover");
      setElStyle(box, "left", `${hoverEntry.rect.x}px`);
      setElStyle(box, "top", `${hoverEntry.rect.y}px`);
      setElStyle(box, "width", `${hoverEntry.rect.width}px`);
      setElStyle(box, "height", `${hoverEntry.rect.height}px`);
      box.setAttribute("data-inspect-hover-id", String(hoverEntry.viewId));
      ov.appendChild(box);
    }

    const selEntry = selectedViewId > 0 ? lastSnapshot.byId.get(selectedViewId) || null : null;
    if (!selEntry) return;

    const r = selEntry.rect;
    const guides = computeSpacingGuides(selEntry, lastSnapshot);

    const selBox = makeDiv(doc, "basis-inspect-box basis-inspect-selected");
    setElStyle(selBox, "left", `${r.x}px`);
    setElStyle(selBox, "top", `${r.y}px`);
    setElStyle(selBox, "width", `${r.width}px`);
    setElStyle(selBox, "height", `${r.height}px`);
    selBox.setAttribute("data-inspect-selected-id", String(selEntry.viewId));
    selBox.setAttribute("data-wire-rect", `${r.x},${r.y},${r.width},${r.height}`);
    ov.appendChild(selBox);

    if (selEntry.view.kind === ViewKind.CanvasView && selectedCanvasA11yItemId > 0) {
      const a11yNodes = Array.isArray(selEntry.view.canvasA11yNodes)
        ? selEntry.view.canvasA11yNodes
        : [];
      const targetNode = a11yNodes.find((n) => n.itemId === selectedCanvasA11yItemId) || null;
      if (targetNode) {
        const ax = r.x + targetNode.x;
        const ay = r.y + targetNode.y;
        const a11yBox = makeDiv(doc, "basis-inspect-canvas-a11y");
        setElStyle(a11yBox, "left", `${ax}px`);
        setElStyle(a11yBox, "top", `${ay}px`);
        setElStyle(a11yBox, "width", `${targetNode.width}px`);
        setElStyle(a11yBox, "height", `${targetNode.height}px`);
        a11yBox.setAttribute("data-inspect-canvas-a11y-id", String(targetNode.itemId));
        a11yBox.setAttribute("data-inspect-canvas-a11y-view-id", String(selEntry.viewId));
        a11yBox.setAttribute(
          "data-inspect-canvas-a11y-rect",
          `${targetNode.x},${targetNode.y},${targetNode.width},${targetNode.height}`
        );
        ov.appendChild(a11yBox);
      }
    }

    const dimBadge = makeDiv(
      doc,
      "basis-inspect-dim-badge",
      `#${selEntry.viewId} ${selEntry.kindName} · ${fmtNum(r.width)}×${fmtNum(r.height)}`
    );
    setElStyle(dimBadge, "left", `${Math.max(0, r.x)}px`);
    setElStyle(dimBadge, "top", `${r.y >= 20 ? r.y - 20 : r.y + r.height + 2}px`);
    ov.appendChild(dimBadge);

    if (guides.parent) {
      const pr = guides.parent.parentRect;
      const pTop = guides.parent.top;
      const pLeft = guides.parent.left;
      const pBottom = guides.parent.bottom;
      const pRight = guides.parent.right;
      const midX = r.x + r.width / 2;
      const midY = r.y + r.height / 2;

      const addGuide = (cls, x1, y1, x2, y2, val, side) => {
        const horiz = Math.abs(y1 - y2) < 0.01;
        const len = horiz ? Math.abs(x2 - x1) : Math.abs(y2 - y1);
        if (len < 0.5) return;
        const line = makeDiv(doc, `basis-inspect-guide ${cls}`);
        line.setAttribute("data-guide-side", side);
        line.setAttribute("data-guide-value", fmtNum(val));
        if (horiz) {
          setElStyle(line, "left", `${Math.min(x1, x2)}px`);
          setElStyle(line, "top", `${y1}px`);
          setElStyle(line, "width", `${len}px`);
          setElStyle(line, "height", "1px");
        } else {
          setElStyle(line, "left", `${x1}px`);
          setElStyle(line, "top", `${Math.min(y1, y2)}px`);
          setElStyle(line, "width", "1px");
          setElStyle(line, "height", `${len}px`);
        }
        ov.appendChild(line);

        const lbl = makeDiv(doc, "basis-inspect-guide-label", fmtNum(val));
        lbl.setAttribute("data-guide-label-side", side);
        setElStyle(lbl, "left", `${(x1 + x2) / 2}px`);
        setElStyle(lbl, "top", `${(y1 + y2) / 2}px`);
        ov.appendChild(lbl);
      };

      if (pTop > 0.5) addGuide("basis-inspect-guide-parent", midX, pr.y, midX, r.y, pTop, "parent-top");
      if (pBottom > 0.5) addGuide("basis-inspect-guide-parent", midX, r.y + r.height, midX, pr.y + pr.height, pBottom, "parent-bottom");
      if (pLeft > 0.5) addGuide("basis-inspect-guide-parent", pr.x, midY, r.x, midY, pLeft, "parent-left");
      if (pRight > 0.5) addGuide("basis-inspect-guide-parent", r.x + r.width, midY, pr.x + pr.width, midY, pRight, "parent-right");
    }

    for (const sg of guides.siblings) {
      if (sg.gap < 0.5) continue;
      const horiz = sg.axis === "horizontal";
      const line = makeDiv(doc, "basis-inspect-guide basis-inspect-guide-sibling");
      line.setAttribute("data-guide-sibling-id", String(sg.siblingId));
      line.setAttribute("data-guide-side", `sibling-${sg.side}`);
      line.setAttribute("data-guide-value", fmtNum(sg.gap));
      if (horiz) {
        setElStyle(line, "left", `${Math.min(sg.x1, sg.x2)}px`);
        setElStyle(line, "top", `${sg.y1}px`);
        setElStyle(line, "width", `${Math.abs(sg.x2 - sg.x1)}px`);
        setElStyle(line, "height", "1px");
      } else {
        setElStyle(line, "left", `${sg.x1}px`);
        setElStyle(line, "top", `${Math.min(sg.y1, sg.y2)}px`);
        setElStyle(line, "width", "1px");
        setElStyle(line, "height", `${Math.abs(sg.y2 - sg.y1)}px`);
      }
      ov.appendChild(line);

      const lbl = makeDiv(doc, "basis-inspect-guide-label basis-inspect-guide-label-sibling", sg.label);
      setElStyle(lbl, "left", `${(sg.x1 + sg.x2) / 2}px`);
      setElStyle(lbl, "top", `${(sg.y1 + sg.y2) / 2}px`);
      ov.appendChild(lbl);
    }
  }

  function renderAuditOverlay() {
    const ov = auditOverlayEl();
    if (!ov || !doc) return;
    clearChildren(ov);
    ov.hidden = !auditEnabled;
    if (!auditEnabled || !lastAudit) return;

    for (const issue of lastAudit.issues) {
      const entry = lastSnapshot ? lastSnapshot.byId.get(issue.viewId) || null : null;
      const visRect = entry ? entry.visibleRect : issue.rect;
      if (!visRect || visRect.width <= 0 || visRect.height <= 0) {
        continue;
      }
      const isClipped =
        entry &&
        (visRect.x > entry.rect.x + 0.01 ||
          visRect.y > entry.rect.y + 0.01 ||
          visRect.width < entry.rect.width - 0.01 ||
          visRect.height < entry.rect.height - 0.01);
      const box = makeDiv(doc, `basis-audit-box basis-audit-${issue.category}`);
      setElStyle(box, "left", `${visRect.x}px`);
      setElStyle(box, "top", `${visRect.y}px`);
      setElStyle(box, "width", `${visRect.width}px`);
      setElStyle(box, "height", `${visRect.height}px`);
      box.setAttribute("data-audit-issue-id", issue.id);
      box.setAttribute("data-audit-category", issue.category);
      box.setAttribute("data-audit-view-id", String(issue.viewId));
      if (isClipped) {
        box.setAttribute("data-audit-clipped", "true");
      }

      const tag = makeDiv(
        doc,
        "basis-audit-tag",
        issue.category === "touch_target"
          ? `${fmtNum(issue.actualWidth)}×${fmtNum(issue.actualHeight)}`
          : issue.category === "contrast"
            ? `${issue.ratio.toFixed(1)}:1`
            : issue.reason === "truncated"
              ? "TRUNC"
              : "OVERFLOW"
      );
      box.appendChild(tag);
      ov.appendChild(box);
    }
  }

  function renderTree() {
    const container = treeEl();
    if (!container || !doc) return;
    clearChildren(container);
    if (!lastSnapshot) return;

    const { matchedIds, visibleIds, query } = filterTreeEntries(lastSnapshot, searchQuery);

    function appendNode(entry) {
      if (!visibleIds.has(entry.viewId)) return;
      const hasChildren = entry.children.some((c) => visibleIds.has(c.viewId));
      const isCollapsed = !query && collapsedIds.has(entry.viewId);
      const isSelected = entry.viewId === selectedViewId;
      const isMatch = matchedIds.has(entry.viewId);

      const row = makeDiv(
        doc,
        `basis-tree-row${isSelected ? " is-selected" : ""}${!entry.active ? " is-inactive" : ""}${isMatch ? " is-match" : ""}`
      );
      row.setAttribute("data-tree-view-id", String(entry.viewId));
      row.setAttribute("data-tree-kind", entry.kindName);
      setElStyle(row, "paddingLeft", `${8 + entry.depth * 14}px`);

      const toggle = doc.createElement("button");
      toggle.setAttribute("type", "button");
      if (toggle.className !== undefined) toggle.className = "basis-tree-toggle";
      toggle.textContent = hasChildren ? (isCollapsed ? "▸" : "▾") : "·";
      toggle.setAttribute("aria-label", hasChildren ? "Toggle subtree" : "Leaf node");
      toggle.setAttribute("data-tree-toggle-id", String(entry.viewId));
      if (hasChildren && typeof toggle.addEventListener === "function") {
        toggle.addEventListener("click", (ev) => {
          if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
          setNodeCollapsed(entry.viewId, !collapsedIds.has(entry.viewId));
        });
      }
      row.appendChild(toggle);

      const labelBtn = doc.createElement("button");
      labelBtn.setAttribute("type", "button");
      if (labelBtn.className !== undefined) labelBtn.className = "basis-tree-label";
      const labelText = entry.view.a11yLabel ? ` "${entry.view.a11yLabel}"` : "";
      labelBtn.textContent = `#${entry.viewId} ${entry.kindName}${labelText}`;
      labelBtn.setAttribute("data-tree-select-id", String(entry.viewId));
      if (typeof labelBtn.addEventListener === "function") {
        labelBtn.addEventListener("click", () => {
          focusViewInInspector(entry.viewId);
        });
      }
      row.appendChild(labelBtn);

      if (entry.skipReason) {
        const badge = makeDiv(doc, "basis-tree-badge", entry.skipReason);
        badge.setAttribute("data-tree-skip", entry.skipReason);
        row.appendChild(badge);
      }

      container.appendChild(row);

      if (!isCollapsed) {
        for (const child of entry.children) {
          appendNode(child);
        }
      }
    }

    for (const root of lastSnapshot.roots) {
      appendNode(root);
    }
  }

  function appendColorRow(parent, label, rgba) {
    const fmt = formatDualColor(rgba);
    const row = makeDiv(doc, "basis-detail-color-row");
    row.setAttribute("data-color-field", label);
    row.setAttribute("data-color-hex", fmt.hex);
    row.setAttribute("data-color-moonbit", fmt.moonbit);

    const swatch = makeDiv(doc, "basis-detail-swatch");
    setElStyle(swatch, "backgroundColor", fmt.css);
    row.appendChild(swatch);

    const info = makeDiv(doc, "basis-detail-color-info");
    info.appendChild(makeDiv(doc, "basis-detail-key", label));

    const vals = makeDiv(doc, "basis-detail-color-vals");
    const hexBtn = doc.createElement("button");
    hexBtn.setAttribute("type", "button");
    if (hexBtn.className !== undefined) hexBtn.className = "basis-copy-chip";
    hexBtn.textContent = fmt.hex;
    hexBtn.setAttribute("data-copy-value", fmt.hex);
    if (typeof hexBtn.addEventListener === "function") {
      hexBtn.addEventListener("click", () => {
        copyText(fmt.hex);
      });
    }
    vals.appendChild(hexBtn);

    const mbBtn = doc.createElement("button");
    mbBtn.setAttribute("type", "button");
    if (mbBtn.className !== undefined) mbBtn.className = "basis-copy-chip";
    mbBtn.textContent = fmt.moonbit;
    mbBtn.setAttribute("data-copy-value", fmt.moonbit);
    if (typeof mbBtn.addEventListener === "function") {
      mbBtn.addEventListener("click", () => {
        copyText(fmt.moonbit);
      });
    }
    vals.appendChild(mbBtn);

    info.appendChild(vals);
    row.appendChild(info);
    parent.appendChild(row);
  }

  function appendKv(parent, key, value, attrName = null) {
    const row = makeDiv(doc, "basis-detail-kv");
    if (attrName) row.setAttribute(attrName, String(value));
    row.appendChild(makeDiv(doc, "basis-detail-key", key));
    row.appendChild(makeDiv(doc, "basis-detail-val", String(value)));
    parent.appendChild(row);
  }

  function renderDetail() {
    const container = detailEl();
    if (!container || !doc) return;
    clearChildren(container);

    const entry = selectedViewId > 0 && lastSnapshot ? lastSnapshot.byId.get(selectedViewId) || null : null;
    if (!entry) {
      container.appendChild(makeDiv(doc, "basis-detail-empty", "Select a view in the viewport or tree to inspect."));
      return;
    }

    const v = entry.view;
    const r = entry.rect;
    const guides = computeSpacingGuides(entry, lastSnapshot);

    const title = makeDiv(doc, "basis-detail-title", `#${entry.viewId} ${entry.kindName}`);
    title.setAttribute("data-detail-view-id", String(entry.viewId));
    container.appendChild(title);

    appendKv(container, "WireRect", `(${fmtNum(r.x)}, ${fmtNum(r.y)}, ${fmtNum(r.width)}, ${fmtNum(r.height)})`, "data-detail-wire-rect");
    appendKv(container, "Relative", `(${fmtNum(entry.relRect.x)}, ${fmtNum(entry.relRect.y)})`);
    if (guides.parent) {
      appendKv(
        container,
        "Parent Insets",
        `T:${fmtNum(guides.parent.top)} R:${fmtNum(guides.parent.right)} B:${fmtNum(guides.parent.bottom)} L:${fmtNum(guides.parent.left)}`,
        "data-detail-parent-insets"
      );
    }
    if (guides.siblings.length > 0) {
      appendKv(
        container,
        "Sibling Gaps",
        guides.siblings.map((s) => `${s.side}:${s.label}(#${s.siblingId})`).join(" "),
        "data-detail-sibling-gaps"
      );
    }

    appendColorRow(container, "background", v.bgRgba);
    if ((v.borderWidth || 0) > 0 || (v.borderRgba >>> 0) !== 0) {
      appendColorRow(container, "border", v.borderRgba);
    }
    if (v.hasShapedText || (v.textRgba >>> 0) !== 0) {
      appendColorRow(container, "text", v.textRgba);
    }
    if (v.kind === ViewKind.TextField || v.kind === ViewKind.MultilineTextField) {
      if (v.textInputProps && Number.isFinite(v.textInputProps.textRgba)) {
        appendColorRow(container, "inputText", v.textInputProps.textRgba);
      }
    }
    if (v.kind === ViewKind.Image && (v.imageTintRgba >>> 0) !== 0) {
      appendColorRow(container, "tint", v.imageTintRgba);
    }

    appendKv(container, "cornerRadius", `${fmtNum(v.cornerRadius)}pt`);
    appendKv(container, "borderWidth", `${fmtNum(v.borderWidth)}pt`);
    appendKv(container, "opacity", `${fmtNum(v.opacity)} (eff ${fmtNum(entry.effectiveOpacity)})`);
    appendKv(container, "fontSize", `${fmtNum(entry.fontSize)}pt`);
    appendKv(container, "fontWeight", String(entry.fontWeight));
    if (entry.shaped) {
      appendKv(container, "max_lines", String(entry.shaped.maxLines || 0));
      appendKv(container, "ellipsis", entry.shaped.ellipsis ? "true" : "false");
      appendKv(container, "truncated", entry.shaped.truncated ? "true" : "false");
      appendKv(container, "measured", `${fmtNum(entry.shaped.width)}×${fmtNum(entry.shaped.height)}pt`);
    } else if (v.hasShapedText) {
      appendKv(container, "max_lines", "0");
      appendKv(container, "ellipsis", "false");
    }
    appendKv(container, "a11yRole", `${entry.roleName} (${v.a11yRole})`);
    appendKv(container, "a11yLabel", v.a11yLabel || "(none)");
    appendKv(container, "a11yIsolated", entry.inheritedIsolated ? "true" : "false");
    appendKv(container, "pointerEvents", v.pointerEvents ? "true" : "false");
    appendKv(container, "clipsToBounds", v.clipsToBounds ? "true" : "false");

    if (v.kind === ViewKind.CanvasView) {
      const a11yNodes = Array.isArray(v.canvasA11yNodes) ? v.canvasA11yNodes : [];
      const backingW = v.canvasBacking ? v.canvasBacking.physW : 0;
      const backingH = v.canvasBacking ? v.canvasBacking.physH : 0;
      appendKv(container, "canvasBacking", `${backingW}×${backingH}px @${fmtNum(v.canvasScale || 1)}x`);
      const sectionTitle = makeDiv(doc, "basis-detail-section-title", `Canvas A11y Nodes (${a11yNodes.length})`);
      sectionTitle.setAttribute("data-canvas-a11y-section", "true");
      container.appendChild(sectionTitle);
      if (a11yNodes.length === 0) {
        container.appendChild(makeDiv(doc, "basis-detail-empty", "No virtual a11y nodes."));
      } else {
        for (const node of a11yNodes) {
          const isNodeSel = selectedCanvasA11yItemId === node.itemId;
          const card = makeDiv(doc, `basis-canvas-a11y-item${isNodeSel ? " is-selected" : ""}`);
          card.setAttribute("data-inspector-canvas-a11y-item", String(node.itemId));
          card.setAttribute("data-actions-mask", String(node.actionsMask));
          const roleName = A11Y_ROLE_NAMES[node.role] || `Role(${node.role})`;
          const selBtn = doc.createElement("button");
          selBtn.setAttribute("type", "button");
          if (selBtn.className !== undefined) selBtn.className = "basis-canvas-a11y-select";
          selBtn.textContent =
            `#${node.itemId} ${roleName}` +
            (node.label ? ` "${node.label}"` : "") +
            (node.value ? ` [${node.value}]` : "") +
            ` mask=${node.actionsMask}`;
          if (typeof selBtn.addEventListener === "function") {
            selBtn.addEventListener("click", () => {
              selectCanvasA11yNode(v.viewId, node.itemId);
            });
          }
          card.appendChild(selBtn);

          const actionsRow = makeDiv(doc, "basis-canvas-a11y-actions");
          for (const spec of CANVAS_A11Y_ACTION_SPECS) {
            if ((node.actionsMask & spec.bit) === 0) continue;
            const actBtn = doc.createElement("button");
            actBtn.setAttribute("type", "button");
            if (actBtn.className !== undefined) actBtn.className = "basis-copy-chip";
            actBtn.textContent = spec.label;
            actBtn.setAttribute("data-canvas-a11y-action", String(spec.code));
            actBtn.setAttribute("data-canvas-a11y-action-name", spec.label);
            actBtn.setAttribute("data-canvas-a11y-item-id", String(node.itemId));
            if (typeof actBtn.addEventListener === "function") {
              actBtn.addEventListener("click", () => {
                const h = getHost();
                if (h && typeof h.triggerCanvasA11yAction === "function") {
                  h.triggerCanvasA11yAction(v.viewId, node.itemId, spec.code);
                }
              });
            }
            actionsRow.appendChild(actBtn);
          }
          card.appendChild(actionsRow);
          container.appendChild(card);
        }
      }
    }
  }

  function renderAuditPanel() {
    const sumEl = auditSummaryEl();
    const listEl = auditListEl();
    if (!doc) return;
    if (sumEl) {
      if (!lastAudit) {
        sumEl.textContent = "Audit idle";
      } else {
        sumEl.textContent =
          `${lastAudit.issues.length} issues · ` +
          `Touch ${lastAudit.byCategory.touch_target.length} · ` +
          `Contrast ${lastAudit.byCategory.contrast.length} · ` +
          `Trunc ${lastAudit.byCategory.truncation.length} · ` +
          `Scanned ${lastAudit.scannedCount} (isolated skipped ${lastAudit.isolatedCount})`;
      }
      sumEl.setAttribute("data-audit-total", lastAudit ? String(lastAudit.issues.length) : "0");
    }
    if (!listEl) return;
    clearChildren(listEl);
    if (!lastAudit || lastAudit.issues.length === 0) {
      listEl.appendChild(makeDiv(doc, "basis-detail-empty", lastAudit ? "No UX or WCAG issues in active layer." : "Click Audit to scan active layer."));
      return;
    }

    for (const issue of lastAudit.issues) {
      const btn = doc.createElement("button");
      btn.setAttribute("type", "button");
      if (btn.className !== undefined) btn.className = `basis-audit-item basis-audit-item-${issue.category}`;
      btn.setAttribute("data-audit-list-id", issue.id);
      btn.setAttribute("data-audit-list-view-id", String(issue.viewId));
      btn.setAttribute("data-audit-list-category", issue.category);
      const label = issue.a11yLabel ? ` "${issue.a11yLabel}"` : "";
      btn.textContent = `[${issue.category}] #${issue.viewId} ${issue.kindName}${label} — ${issue.message}`;
      if (typeof btn.addEventListener === "function") {
        btn.addEventListener("click", () => {
          focusViewInInspector(issue.viewId);
        });
      }
      listEl.appendChild(btn);
    }
  }

  function focusViewInInspector(viewId) {
    if (!inspectEnabled) {
      setInspectEnabled(true);
    } else if (activeTab !== "inspect") {
      setActiveTab("inspect");
    }
    selectView(viewId);
  }

  function refresh() {
    if (disposed) return null;
    if (!inspectEnabled && !auditEnabled) return null;
    refreshCount += 1;
    const host = getHost();
    const env = getEnv();
    lastSnapshot = buildViewSnapshot(host, env);
    if (selectedViewId > 0 && !lastSnapshot.byId.has(selectedViewId)) {
      selectedViewId = 0;
      selectedCanvasA11yItemId = 0;
    } else if (selectedViewId > 0 && selectedCanvasA11yItemId > 0) {
      const selEntry = lastSnapshot.byId.get(selectedViewId);
      const nodes = Array.isArray(selEntry?.view?.canvasA11yNodes)
        ? selEntry.view.canvasA11yNodes
        : [];
      if (!nodes.some((n) => n.itemId === selectedCanvasA11yItemId)) {
        selectedCanvasA11yItemId = 0;
      }
    }
    if (hoveredViewId > 0 && !lastSnapshot.byId.has(hoveredViewId)) {
      hoveredViewId = 0;
    }
    if (auditEnabled) {
      lastAudit = runUxAudit(host, env, lastSnapshot);
    }
    renderToggleButtons();
    renderOverlay();
    renderAuditOverlay();
    renderTree();
    renderDetail();
    renderAuditPanel();
    return { snapshot: lastSnapshot, audit: lastAudit };
  }

  function setInspectEnabled(next) {
    const val = Boolean(next);
    const wasVisible = inspectEnabled || auditEnabled;
    inspectEnabled = val;
    if (inspectEnabled) {
      activeTab = "inspect";
    } else {
      hoveredViewId = 0;
      if (auditEnabled) activeTab = "audit";
    }
    syncOverlayListeners();
    if (inspectEnabled || auditEnabled) {
      refresh();
    } else {
      renderToggleButtons();
      renderOverlay();
      renderAuditOverlay();
    }
    const nowVisible = inspectEnabled || auditEnabled;
    if (wasVisible !== nowVisible) {
      onLayoutChange();
    }
    return inspectEnabled;
  }

  function toggleInspect() {
    return setInspectEnabled(!inspectEnabled);
  }

  function setAuditEnabled(next) {
    const val = Boolean(next);
    const wasVisible = inspectEnabled || auditEnabled;
    auditEnabled = val;
    if (auditEnabled) {
      activeTab = "audit";
    } else if (inspectEnabled) {
      activeTab = "inspect";
    }
    if (inspectEnabled || auditEnabled) {
      refresh();
    } else {
      renderToggleButtons();
      renderOverlay();
      renderAuditOverlay();
    }
    const nowVisible = inspectEnabled || auditEnabled;
    if (wasVisible !== nowVisible) {
      onLayoutChange();
    }
    return auditEnabled;
  }

  function toggleAudit() {
    return setAuditEnabled(!auditEnabled);
  }

  function setActiveTab(tab) {
    activeTab = tab === "audit" ? "audit" : "inspect";
    renderToggleButtons();
    return activeTab;
  }

  function setSearchQuery(q) {
    searchQuery = typeof q === "string" ? q : "";
    const inp = searchInputEl();
    if (inp && inp.value !== searchQuery) {
      inp.value = searchQuery;
    }
    renderTree();
    return searchQuery;
  }

  function setNodeCollapsed(viewId, collapsed) {
    const id = viewId | 0;
    if (collapsed) collapsedIds.add(id);
    else collapsedIds.delete(id);
    renderTree();
  }

  function expandAll() {
    collapsedIds.clear();
    renderTree();
  }

  function collapseAll() {
    if (!lastSnapshot) return;
    for (const entry of lastSnapshot.nodes) {
      if (entry.children.length > 0 && entry.depth > 0) {
        collapsedIds.add(entry.viewId);
      }
    }
    renderTree();
  }

  function selectView(viewId) {
    const id = viewId | 0;
    const nextViewId = id > 0 && lastSnapshot && lastSnapshot.byId.has(id) ? id : 0;
    if (nextViewId !== selectedViewId) {
      selectedCanvasA11yItemId = 0;
    }
    selectedViewId = nextViewId;
    renderOverlay();
    renderTree();
    renderDetail();
    return selectedViewId;
  }

  function selectCanvasA11yNode(viewId, itemId) {
    if (!lastSnapshot) refresh();
    const vid = viewId | 0;
    const iid = itemId | 0;
    const entry = vid > 0 && lastSnapshot ? lastSnapshot.byId.get(vid) || null : null;
    if (!entry || entry.view.kind !== ViewKind.CanvasView) {
      selectedCanvasA11yItemId = 0;
      renderOverlay();
      renderDetail();
      return 0;
    }
    selectedViewId = vid;
    const nodes = Array.isArray(entry.view.canvasA11yNodes) ? entry.view.canvasA11yNodes : [];
    selectedCanvasA11yItemId = nodes.some((n) => n.itemId === iid) ? iid : 0;
    renderOverlay();
    renderTree();
    renderDetail();
    return selectedCanvasA11yItemId;
  }

  function hoverView(viewId) {
    const id = viewId | 0;
    hoveredViewId = id > 0 && lastSnapshot && lastSnapshot.byId.has(id) ? id : 0;
    renderOverlay();
    return hoveredViewId;
  }

  function pickAtLogicalPoint(x, y) {
    if (!lastSnapshot) refresh();
    return hitTestPoint(lastSnapshot, x, y);
  }

  function pickAtClientPoint(clientX, clientY) {
    if (!lastSnapshot) refresh();
    const pt = computeLogicalFromEvent({ clientX, clientY });
    return hitTestPoint(lastSnapshot, pt.x, pt.y);
  }

  function attach() {
    if (disposed) return;
    removeTrackedListeners(baseListeners);
    const iBtn = inspectToggleBtn();
    if (iBtn) addTrackedListener(baseListeners, iBtn, "click", () => toggleInspect());
    const aBtn = auditToggleBtn();
    if (aBtn) addTrackedListener(baseListeners, aBtn, "click", () => toggleAudit());
    const cBtn = closeBtn();
    if (cBtn) {
      addTrackedListener(baseListeners, cBtn, "click", () => {
        const wasVisible = inspectEnabled || auditEnabled;
        inspectEnabled = false;
        auditEnabled = false;
        hoveredViewId = 0;
        syncOverlayListeners();
        renderToggleButtons();
        renderOverlay();
        renderAuditOverlay();
        if (wasVisible) onLayoutChange();
      });
    }
    const tI = tabInspectBtn();
    if (tI) addTrackedListener(baseListeners, tI, "click", () => setActiveTab("inspect"));
    const tA = tabAuditBtn();
    if (tA) addTrackedListener(baseListeners, tA, "click", () => setActiveTab("audit"));
    const sInp = searchInputEl();
    if (sInp) {
      addTrackedListener(baseListeners, sInp, "input", () => setSearchQuery(sInp.value || ""));
      addTrackedListener(baseListeners, sInp, "change", () => setSearchQuery(sInp.value || ""));
    }
    const expBtn = elById("basis-tree-expand-all");
    if (expBtn) addTrackedListener(baseListeners, expBtn, "click", () => expandAll());
    const colBtn = elById("basis-tree-collapse-all");
    if (colBtn) addTrackedListener(baseListeners, colBtn, "click", () => collapseAll());

    syncOverlayListeners();
    renderToggleButtons();
    renderOverlay();
    renderAuditOverlay();
    if (inspectEnabled || auditEnabled) {
      refresh();
    }
  }

  function dispose() {
    if (disposed) return;
    disposed = true;
    inspectEnabled = false;
    auditEnabled = false;
    hoveredViewId = 0;
    selectedViewId = 0;
    selectedCanvasA11yItemId = 0;
    clearTimers();
    removeTrackedListeners(overlayListeners);
    removeTrackedListeners(baseListeners);
    const ov = overlayEl();
    if (ov) {
      clearChildren(ov);
      ov.hidden = true;
    }
    const aov = auditOverlayEl();
    if (aov) {
      clearChildren(aov);
      aov.hidden = true;
    }
  }

  return {
    attach,
    dispose,
    refresh,
    setInspectEnabled,
    toggleInspect,
    isInspectEnabled: () => inspectEnabled,
    setAuditEnabled,
    toggleAudit,
    isAuditEnabled: () => auditEnabled,
    setActiveTab,
    setSearchQuery,
    getSearchQuery: () => searchQuery,
    setNodeCollapsed,
    isNodeCollapsed: (id) => collapsedIds.has(id | 0),
    expandAll,
    collapseAll,
    selectView,
    selectCanvasA11yNode,
    getSelectedCanvasA11y: () => ({
      viewId: selectedViewId,
      itemId: selectedCanvasA11yItemId,
    }),
    hoverView,
    getSelectedViewId: () => selectedViewId,
    getHoveredViewId: () => hoveredViewId,
    pickAtLogicalPoint,
    pickAtClientPoint,
    computeSpacingGuides: (viewId) => {
      if (!lastSnapshot) refresh();
      const entry = lastSnapshot?.byId.get(viewId | 0);
      return entry ? computeSpacingGuides(entry, lastSnapshot) : { parent: null, siblings: [] };
    },
    runAudit: () => {
      lastSnapshot = buildViewSnapshot(getHost(), getEnv());
      lastAudit = runUxAudit(getHost(), getEnv(), lastSnapshot);
      renderToggleButtons();
      renderAuditOverlay();
      renderAuditPanel();
      return lastAudit;
    },
    getLastAudit: () => lastAudit,
    getSnapshot: () => lastSnapshot,
    getLastCopied: () => lastCopied,
    copyText,
    getState: () => ({
      inspectEnabled,
      auditEnabled,
      activeTab,
      selectedViewId,
      hoveredViewId,
      searchQuery,
      overlayListenerCount: overlayListeners.length,
      baseListenerCount: baseListeners.length,
      totalListenerCount: overlayListeners.length + baseListeners.length,
      pendingTimers: pendingTimers.size,
      refreshCount,
      issueCount: lastAudit ? lastAudit.issues.length : 0,
    }),
  };
}
