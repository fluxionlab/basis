import { MAX_FONT_SCALE } from "./wire.js";

export const DEFAULT_PRESET_ID = "iphone-14";

export const DEVICE_PRESETS = Object.freeze([
  Object.freeze({
    id: "iphone-se",
    label: "iPhone SE",
    width: 375,
    height: 667,
    scale: 2,
    safeTop: 20,
    safeLeft: 0,
    safeBottom: 0,
    safeRight: 0,
  }),
  Object.freeze({
    id: "iphone-14",
    label: "iPhone 14",
    width: 390,
    height: 844,
    scale: 3,
    safeTop: 47,
    safeLeft: 0,
    safeBottom: 34,
    safeRight: 0,
  }),
  Object.freeze({
    id: "iphone-16-pro",
    label: "iPhone 16 Pro",
    width: 393,
    height: 852,
    scale: 3,
    safeTop: 59,
    safeLeft: 0,
    safeBottom: 34,
    safeRight: 0,
  }),
  Object.freeze({
    id: "iphone-16-pro-max",
    label: "iPhone 16 Pro Max",
    width: 440,
    height: 956,
    scale: 3,
    safeTop: 62,
    safeLeft: 0,
    safeBottom: 34,
    safeRight: 0,
  }),
  Object.freeze({
    id: "android",
    label: "Android",
    width: 360,
    height: 800,
    scale: 3,
    safeTop: 24,
    safeLeft: 0,
    safeBottom: 16,
    safeRight: 0,
  }),
]);

export const MIN_SAFE_AREA = 0;
export const MAX_SAFE_AREA = 200;
export const MIN_KEYBOARD_INSET = 0;
export const MAX_KEYBOARD_INSET = 360;
export const QUICK_KEYBOARD_INSET = 300;
export const MIN_FONT_SCALE = 0.85;
export const MAX_UI_FONT_SCALE = Math.min(2.0, MAX_FONT_SCALE);
export const DEFAULT_FONT_SCALE = 1.0;
export const LARGE_FONT_SCALE = 1.35;
export const MIN_FIT_SCALE = 0.25;
export const MAX_FIT_SCALE = 1.0;

function isFiniteNum(v) {
  return typeof v === "number" && Number.isFinite(v);
}

function parseNumericInput(raw) {
  if (typeof raw === "number") {
    return Number.isFinite(raw) ? raw : NaN;
  }
  if (typeof raw === "string") {
    const trimmed = raw.trim();
    if (trimmed.length === 0) return NaN;
    const parsed = Number(trimmed);
    return Number.isFinite(parsed) ? parsed : NaN;
  }
  return NaN;
}

export function getPresetById(id) {
  return DEVICE_PRESETS.find((p) => p.id === id) || null;
}

export function rotateSafeArea(env, toLandscape) {
  const safeTop = isFiniteNum(env?.safeTop) ? env.safeTop : 0;
  const safeLeft = isFiniteNum(env?.safeLeft) ? env.safeLeft : 0;
  const safeBottom = isFiniteNum(env?.safeBottom) ? env.safeBottom : 0;
  const safeRight = isFiniteNum(env?.safeRight) ? env.safeRight : 0;
  if (toLandscape) {
    // 90° CCW: top -> left, right -> top, bottom -> right, left -> bottom
    return {
      safeTop: safeRight,
      safeLeft: safeTop,
      safeBottom: safeLeft,
      safeRight: safeBottom,
    };
  }
  // 90° CW inverse: restores exact portrait values on double flip
  return {
    safeTop: safeLeft,
    safeLeft: safeBottom,
    safeBottom: safeRight,
    safeRight: safeTop,
  };
}

export function clampSafeArea(raw) {
  const num = parseNumericInput(raw);
  if (!Number.isFinite(num)) {
    return { ok: false, value: null, clamped: false };
  }
  const rounded = Math.round(num * 100) / 100;
  const value = Math.max(MIN_SAFE_AREA, Math.min(MAX_SAFE_AREA, rounded));
  return { ok: true, value, clamped: value !== rounded };
}

export function clampKeyboardInset(raw) {
  const num = parseNumericInput(raw);
  if (!Number.isFinite(num)) {
    return { ok: false, value: null, clamped: false };
  }
  const rounded = Math.round(num * 100) / 100;
  const value = Math.max(MIN_KEYBOARD_INSET, Math.min(MAX_KEYBOARD_INSET, rounded));
  return { ok: true, value, clamped: value !== rounded };
}

export function clampFontScale(raw) {
  const num = parseNumericInput(raw);
  if (!Number.isFinite(num)) {
    return { ok: false, value: null, clamped: false };
  }
  const value = Math.round(Math.max(MIN_FONT_SCALE, Math.min(MAX_UI_FONT_SCALE, num)) * 100) / 100;
  const clamped = num < MIN_FONT_SCALE || num > MAX_UI_FONT_SCALE;
  return { ok: true, value, clamped };
}

export function cloneToolbarEnv(env = {}) {
  const fallback = getPresetById(DEFAULT_PRESET_ID);
  const w = isFiniteNum(env.width) && env.width > 0 ? env.width : fallback.width;
  const h = isFiniteNum(env.height) && env.height > 0 ? env.height : fallback.height;
  const s = isFiniteNum(env.scale) && env.scale > 0 ? env.scale : fallback.scale;
  const safeTop = clampSafeArea(env.safeTop);
  const safeLeft = clampSafeArea(env.safeLeft);
  const safeBottom = clampSafeArea(env.safeBottom);
  const safeRight = clampSafeArea(env.safeRight);
  const kb = clampKeyboardInset(env.keyboardInset);
  const fs = clampFontScale(env.fontScale);
  return {
    width: w,
    height: h,
    scale: s,
    darkMode: Boolean(env.darkMode),
    safeTop: safeTop.ok ? safeTop.value : 0,
    safeLeft: safeLeft.ok ? safeLeft.value : 0,
    safeBottom: safeBottom.ok ? safeBottom.value : 0,
    safeRight: safeRight.ok ? safeRight.value : 0,
    keyboardInset: kb.ok ? kb.value : 0,
    fontScale: fs.ok ? fs.value : DEFAULT_FONT_SCALE,
  };
}

export function sanitizeEnvUpdate(partial = {}, baseEnv = {}) {
  const next = cloneToolbarEnv(baseEnv);
  const clampedFields = [];
  const rejectedFields = [];

  if (!partial || typeof partial !== "object") {
    return { ok: false, env: next, clampedFields, rejectedFields: ["env"] };
  }

  for (const field of ["width", "height", "scale"]) {
    if (Object.prototype.hasOwnProperty.call(partial, field)) {
      const n = parseNumericInput(partial[field]);
      if (!Number.isFinite(n) || n <= 0) {
        rejectedFields.push(field);
      } else {
        next[field] = n;
      }
    }
  }

  if (Object.prototype.hasOwnProperty.call(partial, "darkMode")) {
    next.darkMode = Boolean(partial.darkMode);
  }

  for (const field of ["safeTop", "safeLeft", "safeBottom", "safeRight"]) {
    if (Object.prototype.hasOwnProperty.call(partial, field)) {
      const res = clampSafeArea(partial[field]);
      if (!res.ok) {
        rejectedFields.push(field);
      } else {
        next[field] = res.value;
        if (res.clamped) clampedFields.push(field);
      }
    }
  }

  if (Object.prototype.hasOwnProperty.call(partial, "keyboardInset")) {
    const res = clampKeyboardInset(partial.keyboardInset);
    if (!res.ok) {
      rejectedFields.push("keyboardInset");
    } else {
      next.keyboardInset = res.value;
      if (res.clamped) clampedFields.push("keyboardInset");
    }
  }

  if (Object.prototype.hasOwnProperty.call(partial, "fontScale")) {
    const res = clampFontScale(partial.fontScale);
    if (!res.ok) {
      rejectedFields.push("fontScale");
    } else {
      next.fontScale = res.value;
      if (res.clamped) clampedFields.push("fontScale");
    }
  }

  return {
    ok: rejectedFields.length === 0,
    env: next,
    clampedFields,
    rejectedFields,
  };
}

export function computeFitScale(stageWidth, stageHeight, envWidth, envHeight, padding = 32) {
  if (!isFiniteNum(envWidth) || envWidth <= 0 || !isFiniteNum(envHeight) || envHeight <= 0) {
    return 1.0;
  }
  if (!isFiniteNum(stageWidth) || stageWidth <= 0 || !isFiniteNum(stageHeight) || stageHeight <= 0) {
    return 1.0;
  }
  const availW = Math.max(1, stageWidth - padding);
  const availH = Math.max(1, stageHeight - padding);
  const raw = Math.min(availW / envWidth, availH / envHeight, MAX_FIT_SCALE);
  const clamped = Math.max(MIN_FIT_SCALE, Math.min(MAX_FIT_SCALE, raw));
  return Math.round(clamped * 10000) / 10000;
}

export function isEditableTarget(target, doc = null) {
  const candidates = [];
  if (target) candidates.push(target);
  if (doc && doc.activeElement && doc.activeElement !== target) {
    candidates.push(doc.activeElement);
  }
  for (const el of candidates) {
    if (!el || typeof el !== "object") continue;
    const tag = typeof el.tagName === "string" ? el.tagName.toUpperCase() : "";
    if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") {
      return true;
    }
    if (el.isContentEditable === true) {
      return true;
    }
    if (typeof el.getAttribute === "function") {
      const ce = el.getAttribute("contenteditable");
      if (ce === "" || ce === "true" || ce === "plaintext-only") {
        return true;
      }
    }
  }
  return false;
}

function sameEnv(a, b) {
  return (
    a.width === b.width &&
    a.height === b.height &&
    a.scale === b.scale &&
    Boolean(a.darkMode) === Boolean(b.darkMode) &&
    a.safeTop === b.safeTop &&
    a.safeLeft === b.safeLeft &&
    a.safeBottom === b.safeBottom &&
    a.safeRight === b.safeRight &&
    a.keyboardInset === b.keyboardInset &&
    a.fontScale === b.fontScale
  );
}

function formatScalePct(scale) {
  return `${Math.round(scale * 100)}%`;
}

function formatFontScale(fs) {
  return `${fs.toFixed(2).replace(/0$/, "")}x`;
}

function setAttr(el, name, value) {
  if (el && typeof el.setAttribute === "function") {
    el.setAttribute(name, value);
  }
}

export function createPreviewToolbar(options = {}) {
  const doc = options.doc || (typeof document !== "undefined" ? document : null);
  const win = options.win || (typeof globalThis !== "undefined" ? globalThis : null);
  const onEnvironmentChange =
    typeof options.onEnvironmentChange === "function" ? options.onEnvironmentChange : null;

  const initialPreset = getPresetById(options.presetId || DEFAULT_PRESET_ID) || getPresetById(DEFAULT_PRESET_ID);
  let presetId = initialPreset.id;
  let env = cloneToolbarEnv({
    width: initialPreset.width,
    height: initialPreset.height,
    scale: initialPreset.scale,
    safeTop: initialPreset.safeTop,
    safeLeft: initialPreset.safeLeft,
    safeBottom: initialPreset.safeBottom,
    safeRight: initialPreset.safeRight,
    darkMode: false,
    keyboardInset: 0,
    fontScale: DEFAULT_FONT_SCALE,
    ...(options.initialEnv || {}),
  });

  let orientation = env.width > env.height ? "landscape" : "portrait";
  let fitToWindow = options.fitToWindow !== undefined ? Boolean(options.fitToWindow) : true;
  let visualScale = 1.0;
  let showSafeAreaOverlay = Boolean(options.showSafeAreaOverlay);
  let manualDarkOverride = false;
  let attached = false;
  let disposed = false;
  const listeners = [];
  let safeOverlayBuilt = false;
  let keyboardOverlayBuilt = false;
  let safeBars = { top: null, bottom: null, left: null, right: null };

  const elById = (id) => (doc && typeof doc.getElementById === "function" ? doc.getElementById(id) : null);

  function addListener(target, type, fn, capture = false) {
    if (!target || typeof target.addEventListener !== "function") return;
    target.addEventListener(type, fn, capture);
    listeners.push([target, type, fn, capture]);
  }

  function removeAllListeners() {
    while (listeners.length > 0) {
      const [target, type, fn, capture] = listeners.pop();
      if (target && typeof target.removeEventListener === "function") {
        target.removeEventListener(type, fn, capture);
      }
    }
  }

  function hasToolbarDom() {
    return Boolean(
      elById("basis-viewport-stage") ||
        elById("basis-env-preset") ||
        elById("basis-env-bar")
    );
  }

  function ensureSafeOverlayDom(overlay) {
    if (!overlay || safeOverlayBuilt || !doc || typeof doc.createElement !== "function") return;
    safeOverlayBuilt = true;
    for (const edge of ["top", "bottom", "left", "right"]) {
      const bar = doc.createElement("div");
      bar.className = `basis-safe-edge basis-safe-edge-${edge}`;
      setAttr(bar, "data-safe-edge", edge);
      if (edge === "top") {
        const notch = doc.createElement("div");
        notch.className = "basis-safe-notch";
        bar.appendChild(notch);
      } else if (edge === "bottom") {
        const indicator = doc.createElement("div");
        indicator.className = "basis-safe-home-indicator";
        bar.appendChild(indicator);
      }
      overlay.appendChild(bar);
      safeBars[edge] = bar;
    }
  }

  function ensureKeyboardOverlayDom(overlay) {
    if (!overlay || keyboardOverlayBuilt || !doc || typeof doc.createElement !== "function") return;
    keyboardOverlayBuilt = true;
    const header = doc.createElement("div");
    header.className = "basis-keyboard-header";
    header.textContent = "Simulated Keyboard";
    overlay.appendChild(header);
    const grid = doc.createElement("div");
    grid.className = "basis-keyboard-grid";
    const rows = [
      ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
      ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
      ["⇧", "Z", "X", "C", "V", "B", "N", "M", "⌫"],
      ["123", "space", "return"],
    ];
    for (const keys of rows) {
      const rowEl = doc.createElement("div");
      rowEl.className = "basis-keyboard-row";
      for (const label of keys) {
        const keyEl = doc.createElement("span");
        keyEl.className = label === "space" ? "basis-keyboard-key basis-keyboard-key-space" : "basis-keyboard-key";
        keyEl.textContent = label;
        rowEl.appendChild(keyEl);
      }
      grid.appendChild(rowEl);
    }
    overlay.appendChild(grid);
  }

  function renderStageAndScale() {
    const stageEl = elById("basis-viewport-stage");
    const scalerEl = elById("basis-viewport-scaler");
    const frameEl = elById("basis-viewport-frame");
    const viewportEl = elById("basis-viewport");

    if (fitToWindow && stageEl) {
      const stageW = stageEl.clientWidth || 0;
      const stageH = stageEl.clientHeight || 0;
      visualScale = computeFitScale(stageW, stageH, env.width, env.height, 32);
    } else {
      visualScale = 1.0;
    }

    if (viewportEl && viewportEl.style) {
      viewportEl.style.width = `${env.width}px`;
      viewportEl.style.height = `${env.height}px`;
    }
    if (frameEl && frameEl.style) {
      frameEl.style.width = `${env.width}px`;
      frameEl.style.height = `${env.height}px`;
      frameEl.style.transformOrigin = "top left";
      frameEl.style.transform = visualScale === 1 ? "none" : `scale(${visualScale})`;
      setAttr(frameEl, "data-visual-scale", String(visualScale));
      setAttr(frameEl, "data-orientation", orientation);
    }
    if (scalerEl && scalerEl.style) {
      scalerEl.style.width = `${Math.round(env.width * visualScale * 100) / 100}px`;
      scalerEl.style.height = `${Math.round(env.height * visualScale * 100) / 100}px`;
    }

    const fitScaleReadout = elById("basis-env-fit-scale");
    if (fitScaleReadout) {
      fitScaleReadout.textContent = formatScalePct(visualScale);
    }
    const fitEl = elById("basis-env-fit");
    if (fitEl && typeof fitEl.checked === "boolean") {
      fitEl.checked = fitToWindow;
    }
    const dimEl = elById("basis-env-dimensions");
    if (dimEl) {
      dimEl.textContent = `${env.width}×${env.height} @${env.scale}x`;
    }
  }

  function renderOverlays() {
    const safeOverlay = elById("basis-safe-area-overlay");
    if (safeOverlay) {
      ensureSafeOverlayDom(safeOverlay);
      safeOverlay.hidden = !showSafeAreaOverlay;
      setAttr(safeOverlay, "data-visible", showSafeAreaOverlay ? "true" : "false");
      if (safeBars.top && safeBars.top.style) {
        safeBars.top.style.height = `${env.safeTop}px`;
        safeBars.top.hidden = env.safeTop <= 0;
      }
      if (safeBars.bottom && safeBars.bottom.style) {
        safeBars.bottom.style.height = `${env.safeBottom}px`;
        safeBars.bottom.hidden = env.safeBottom <= 0;
      }
      if (safeBars.left && safeBars.left.style) {
        safeBars.left.style.width = `${env.safeLeft}px`;
        safeBars.left.hidden = env.safeLeft <= 0;
      }
      if (safeBars.right && safeBars.right.style) {
        safeBars.right.style.width = `${env.safeRight}px`;
        safeBars.right.hidden = env.safeRight <= 0;
      }
    }

    const kbOverlay = elById("basis-keyboard-overlay");
    if (kbOverlay) {
      ensureKeyboardOverlayDom(kbOverlay);
      kbOverlay.hidden = env.keyboardInset <= 0;
      if (kbOverlay.style) {
        kbOverlay.style.height = `${env.keyboardInset}px`;
      }
      setAttr(kbOverlay, "data-inset", String(env.keyboardInset));
    }
  }

  function renderControls() {
    const presetEl = elById("basis-env-preset");
    if (presetEl) {
      presetEl.value = presetId;
    }
    const rotateEl = elById("basis-env-rotate");
    if (rotateEl) {
      setAttr(rotateEl, "data-orientation", orientation);
      setAttr(rotateEl, "aria-pressed", orientation === "landscape" ? "true" : "false");
    }
    const darkEl = elById("basis-env-dark");
    if (darkEl) {
      setAttr(darkEl, "aria-pressed", env.darkMode ? "true" : "false");
      setAttr(darkEl, "data-active", env.darkMode ? "true" : "false");
      darkEl.textContent = env.darkMode ? "Dark" : "Light";
    }
    const safeToggleEl = elById("basis-env-safe-overlay");
    if (safeToggleEl && typeof safeToggleEl.checked === "boolean") {
      safeToggleEl.checked = showSafeAreaOverlay;
    }
    const safeMap = [
      ["basis-safe-top", env.safeTop],
      ["basis-safe-left", env.safeLeft],
      ["basis-safe-bottom", env.safeBottom],
      ["basis-safe-right", env.safeRight],
    ];
    for (const [id, val] of safeMap) {
      const el = elById(id);
      if (el) el.value = String(val);
    }
    const kbSlider = elById("basis-env-keyboard");
    if (kbSlider) kbSlider.value = String(env.keyboardInset);
    const kbVal = elById("basis-env-keyboard-val");
    if (kbVal) kbVal.textContent = `${Math.round(env.keyboardInset)}pt`;
    const kbToggle = elById("basis-env-keyboard-toggle");
    if (kbToggle) {
      const active = env.keyboardInset > 0;
      setAttr(kbToggle, "aria-pressed", active ? "true" : "false");
      setAttr(kbToggle, "data-active", active ? "true" : "false");
      kbToggle.textContent = active ? "Hide KB" : "300pt";
    }
    const fsSlider = elById("basis-env-font-scale");
    if (fsSlider) fsSlider.value = String(env.fontScale);
    const fsVal = elById("basis-env-font-scale-val");
    if (fsVal) fsVal.textContent = formatFontScale(env.fontScale);
    const fs100 = elById("basis-env-font-100");
    if (fs100) {
      const active = Math.abs(env.fontScale - 1.0) < 0.005;
      setAttr(fs100, "aria-pressed", active ? "true" : "false");
      setAttr(fs100, "data-active", active ? "true" : "false");
    }
    const fs135 = elById("basis-env-font-135");
    if (fs135) {
      const active = Math.abs(env.fontScale - 1.35) < 0.005;
      setAttr(fs135, "aria-pressed", active ? "true" : "false");
      setAttr(fs135, "data-active", active ? "true" : "false");
    }
  }

  function renderAll() {
    renderControls();
    renderStageAndScale();
    renderOverlays();
  }

  function emitChange(prevEnv, nextEnv) {
    if (onEnvironmentChange && !sameEnv(prevEnv, nextEnv)) {
      onEnvironmentChange(cloneToolbarEnv(nextEnv));
    }
  }

  function applyEnv(partial, { emit = true, allowPartial = false } = {}) {
    const res = sanitizeEnvUpdate(partial, env);
    if (!res.ok && !allowPartial) {
      renderControls();
      return {
        ok: false,
        env: cloneToolbarEnv(env),
        clampedFields: res.clampedFields,
        rejectedFields: res.rejectedFields,
      };
    }
    const prev = env;
    env = res.env;
    orientation = env.width > env.height ? "landscape" : "portrait";
    renderAll();
    if (emit) {
      emitChange(prev, env);
    }
    return {
      ok: res.ok,
      env: cloneToolbarEnv(env),
      clampedFields: res.clampedFields,
      rejectedFields: res.rejectedFields,
    };
  }

  function setPreset(id, { emit = true } = {}) {
    const preset = getPresetById(id);
    if (!preset) {
      return { ok: false, error: `Unknown preset: ${String(id)}`, env: cloneToolbarEnv(env) };
    }
    presetId = preset.id;
    orientation = "portrait";
    return applyEnv(
      {
        width: preset.width,
        height: preset.height,
        scale: preset.scale,
        safeTop: preset.safeTop,
        safeLeft: preset.safeLeft,
        safeBottom: preset.safeBottom,
        safeRight: preset.safeRight,
      },
      { emit }
    );
  }

  function toggleOrientation({ emit = true } = {}) {
    const toLandscape = orientation !== "landscape";
    const rotatedSafe = rotateSafeArea(env, toLandscape);
    orientation = toLandscape ? "landscape" : "portrait";
    return applyEnv(
      {
        width: env.height,
        height: env.width,
        safeTop: rotatedSafe.safeTop,
        safeLeft: rotatedSafe.safeLeft,
        safeBottom: rotatedSafe.safeBottom,
        safeRight: rotatedSafe.safeRight,
      },
      { emit }
    );
  }

  function setFitToWindow(flag) {
    fitToWindow = Boolean(flag);
    renderStageAndScale();
    return { ok: true, fitToWindow, visualScale };
  }

  function updateFitScale() {
    renderStageAndScale();
    return visualScale;
  }

  function setDarkMode(flag, { manual = true, emit = true } = {}) {
    if (manual) manualDarkOverride = true;
    return applyEnv({ darkMode: Boolean(flag) }, { emit });
  }

  function toggleDarkMode({ manual = true, emit = true } = {}) {
    return setDarkMode(!env.darkMode, { manual, emit });
  }

  function setShowSafeAreaOverlay(flag) {
    showSafeAreaOverlay = Boolean(flag);
    renderControls();
    renderOverlays();
    return { ok: true, showSafeAreaOverlay };
  }

  function setSafeArea(edges = {}, { emit = true } = {}) {
    const partial = {};
    if (Object.prototype.hasOwnProperty.call(edges, "safeTop")) partial.safeTop = edges.safeTop;
    if (Object.prototype.hasOwnProperty.call(edges, "top")) partial.safeTop = edges.top;
    if (Object.prototype.hasOwnProperty.call(edges, "safeLeft")) partial.safeLeft = edges.safeLeft;
    if (Object.prototype.hasOwnProperty.call(edges, "left")) partial.safeLeft = edges.left;
    if (Object.prototype.hasOwnProperty.call(edges, "safeBottom")) partial.safeBottom = edges.safeBottom;
    if (Object.prototype.hasOwnProperty.call(edges, "bottom")) partial.safeBottom = edges.bottom;
    if (Object.prototype.hasOwnProperty.call(edges, "safeRight")) partial.safeRight = edges.safeRight;
    if (Object.prototype.hasOwnProperty.call(edges, "right")) partial.safeRight = edges.right;
    return applyEnv(partial, { emit });
  }

  function setKeyboardInset(val, { emit = true } = {}) {
    return applyEnv({ keyboardInset: val }, { emit });
  }

  function toggleQuickKeyboard({ emit = true } = {}) {
    const target = env.keyboardInset > 0 ? 0 : QUICK_KEYBOARD_INSET;
    return setKeyboardInset(target, { emit });
  }

  function setFontScale(val, { emit = true } = {}) {
    return applyEnv({ fontScale: val }, { emit });
  }

  function syncFromEnv(nextEnv) {
    if (!nextEnv || typeof nextEnv !== "object") return;
    env = cloneToolbarEnv(nextEnv);
    orientation = env.width > env.height ? "landscape" : "portrait";
    const matched = DEVICE_PRESETS.find(
      (p) =>
        (p.width === env.width && p.height === env.height && p.scale === env.scale) ||
        (p.height === env.width && p.width === env.height && p.scale === env.scale)
    );
    if (matched) presetId = matched.id;
    renderAll();
  }

  function populatePresetOptions() {
    const presetEl = elById("basis-env-preset");
    if (!presetEl || !doc || typeof doc.createElement !== "function") return;
    if (presetEl.children && presetEl.children.length > 0) return;
    for (const preset of DEVICE_PRESETS) {
      const opt = doc.createElement("option");
      opt.value = preset.id;
      opt.textContent = `${preset.label} (${preset.width}×${preset.height})`;
      presetEl.appendChild(opt);
    }
  }

  function isDarkModeShortcut(ev) {
    if (!ev || ev.defaultPrevented || ev.isComposing === true) return false;
    if (ev.altKey !== true || ev.ctrlKey || ev.metaKey || ev.shiftKey) return false;
    const key = typeof ev.key === "string" ? ev.key : "";
    const code = typeof ev.code === "string" ? ev.code : "";
    // Standard Alt+D ("d" / "D") and macOS physical Option+D (key "∂", code "KeyD").
    return key === "d" || key === "D" || (code === "KeyD" && (key === "∂" || key === ""));
  }

  function onKeyDown(ev) {
    if (disposed || !isDarkModeShortcut(ev)) return;
    if (isEditableTarget(ev.target, doc)) {
      return;
    }
    if (typeof ev.preventDefault === "function") ev.preventDefault();
    toggleDarkMode({ manual: true, emit: true });
  }

  function attach() {
    if (attached || disposed) return;
    attached = true;
    populatePresetOptions();

    const presetEl = elById("basis-env-preset");
    if (presetEl) {
      addListener(presetEl, "change", () => {
        setPreset(presetEl.value, { emit: true });
      });
    }
    const rotateEl = elById("basis-env-rotate");
    if (rotateEl) {
      addListener(rotateEl, "click", () => {
        toggleOrientation({ emit: true });
      });
    }
    const fitEl = elById("basis-env-fit");
    if (fitEl) {
      addListener(fitEl, "change", () => {
        setFitToWindow(Boolean(fitEl.checked));
      });
    }
    const darkEl = elById("basis-env-dark");
    if (darkEl) {
      addListener(darkEl, "click", () => {
        toggleDarkMode({ manual: true, emit: true });
      });
    }
    const safeToggleEl = elById("basis-env-safe-overlay");
    if (safeToggleEl) {
      addListener(safeToggleEl, "change", () => {
        setShowSafeAreaOverlay(Boolean(safeToggleEl.checked));
      });
    }
    const safeBindings = [
      ["basis-safe-top", "safeTop"],
      ["basis-safe-left", "safeLeft"],
      ["basis-safe-bottom", "safeBottom"],
      ["basis-safe-right", "safeRight"],
    ];
    for (const [id, field] of safeBindings) {
      const inputEl = elById(id);
      if (!inputEl) continue;
      addListener(inputEl, "input", () => {
        const parsed = parseNumericInput(inputEl.value);
        if (!Number.isFinite(parsed) || parsed < 0) {
          return;
        }
        setSafeArea({ [field]: parsed }, { emit: true });
      });
      addListener(inputEl, "change", () => {
        setSafeArea({ [field]: inputEl.value }, { emit: true });
      });
    }
    const kbSlider = elById("basis-env-keyboard");
    if (kbSlider) {
      const handler = () => {
        setKeyboardInset(kbSlider.value, { emit: true });
      };
      addListener(kbSlider, "input", handler);
      addListener(kbSlider, "change", handler);
    }
    const kbToggle = elById("basis-env-keyboard-toggle");
    if (kbToggle) {
      addListener(kbToggle, "click", () => {
        toggleQuickKeyboard({ emit: true });
      });
    }
    const fsSlider = elById("basis-env-font-scale");
    if (fsSlider) {
      const handler = () => {
        setFontScale(fsSlider.value, { emit: true });
      };
      addListener(fsSlider, "input", handler);
      addListener(fsSlider, "change", handler);
    }
    const fs100 = elById("basis-env-font-100");
    if (fs100) {
      addListener(fs100, "click", () => {
        setFontScale(DEFAULT_FONT_SCALE, { emit: true });
      });
    }
    const fs135 = elById("basis-env-font-135");
    if (fs135) {
      addListener(fs135, "click", () => {
        setFontScale(LARGE_FONT_SCALE, { emit: true });
      });
    }

    if (win) {
      addListener(win, "keydown", onKeyDown, false);
    }

    renderAll();
  }

  function dispose() {
    if (disposed) return;
    disposed = true;
    removeAllListeners();
  }

  return {
    attach,
    dispose,
    hasToolbarDom,
    hasManualDarkOverride: () => manualDarkOverride,
    getVisualScale: () => visualScale,
    getEnv: () => cloneToolbarEnv(env),
    getState: () => ({
      presetId,
      orientation,
      fitToWindow,
      visualScale,
      showSafeAreaOverlay,
      manualDarkOverride,
      env: cloneToolbarEnv(env),
    }),
    getListenerCount: () => listeners.length,
    applyEnv,
    setPreset,
    toggleOrientation,
    setFitToWindow,
    updateFitScale,
    setDarkMode,
    toggleDarkMode,
    setShowSafeAreaOverlay,
    setSafeArea,
    setKeyboardInset,
    toggleQuickKeyboard,
    setFontScale,
    syncFromEnv,
  };
}
