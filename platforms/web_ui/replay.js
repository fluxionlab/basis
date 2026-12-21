import {
  MAX_FONT_SCALE,
  NavTransactionPhase,
  UplinkKind,
  VIEW_KIND_NAMES,
} from "./wire.js";

export const TRACE_SCHEMA = "basis-web-trace/v1";
export const TRACE_VERSION = 1;

// Explicit classification for EVERY authoritative UplinkKind in wire.js (14/14).
// Any unlisted kind resolves to "unknown" and fails structural checks.
export const UPLINK_RECORD_POLICY = Object.freeze({
  [UplinkKind.Press]: "record",
  [UplinkKind.PointerDown]: "record",
  [UplinkKind.PointerUp]: "record",
  [UplinkKind.PointerCancel]: "record",
  [UplinkKind.ImageLoaded]: "exclude",
  [UplinkKind.ImageFailed]: "exclude",
  [UplinkKind.EnvironmentChanged]: "record",
  [UplinkKind.ScrollChanged]: "record",
  [UplinkKind.TextInputSnapshot]: "record",
  [UplinkKind.TextInputFocus]: "record",
  [UplinkKind.NavTransaction]: "record",
  [UplinkKind.CanvasA11yAction]: "record",
  [UplinkKind.CanvasBackingLost]: "exclude",
  [UplinkKind.TextInputSubmit]: "record",
});

export const UPLINK_KIND_NAME = Object.freeze({
  [UplinkKind.Press]: "Press",
  [UplinkKind.PointerDown]: "PointerDown",
  [UplinkKind.PointerUp]: "PointerUp",
  [UplinkKind.PointerCancel]: "PointerCancel",
  [UplinkKind.ImageLoaded]: "ImageLoaded",
  [UplinkKind.ImageFailed]: "ImageFailed",
  [UplinkKind.EnvironmentChanged]: "EnvironmentChanged",
  [UplinkKind.ScrollChanged]: "ScrollChanged",
  [UplinkKind.TextInputSnapshot]: "TextInputSnapshot",
  [UplinkKind.TextInputFocus]: "TextInputFocus",
  [UplinkKind.NavTransaction]: "NavTransaction",
  [UplinkKind.CanvasA11yAction]: "CanvasA11yAction",
  [UplinkKind.CanvasBackingLost]: "CanvasBackingLost",
  [UplinkKind.TextInputSubmit]: "TextInputSubmit",
});

export function classifyUplinkKind(kind) {
  if (!Number.isInteger(kind)) return "unknown";
  if (Object.prototype.hasOwnProperty.call(UPLINK_RECORD_POLICY, kind)) {
    return UPLINK_RECORD_POLICY[kind];
  }
  return "unknown";
}

export function getUplinkKindName(kind) {
  if (!Number.isInteger(kind)) return `Unknown(${String(kind)})`;
  return Object.prototype.hasOwnProperty.call(UPLINK_KIND_NAME, kind)
    ? UPLINK_KIND_NAME[kind]
    : `Unknown(${kind})`;
}

export function auditUplinkClassification(uplinkKindEnum = UplinkKind) {
  const entries = Object.entries(uplinkKindEnum);
  const record = [];
  const exclude = [];
  const unknown = [];
  for (const [name, value] of entries) {
    const policy = classifyUplinkKind(value);
    if (policy === "record") {
      record.push({ name, value });
    } else if (policy === "exclude") {
      exclude.push({ name, value });
    } else {
      unknown.push({ name, value });
    }
  }
  return {
    total: entries.length,
    record,
    exclude,
    unknown,
    ok: unknown.length === 0,
  };
}

function isPlainObject(v) {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function isFiniteNum(v) {
  return typeof v === "number" && Number.isFinite(v);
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

export function cloneEnvSnapshot(env = {}) {
  return {
    width: isFiniteNum(env.width) && env.width > 0 ? env.width : 390,
    height: isFiniteNum(env.height) && env.height > 0 ? env.height : 844,
    scale: isFiniteNum(env.scale) && env.scale > 0 ? env.scale : 1,
    darkMode: Boolean(env.darkMode),
    safeTop: isFiniteNum(env.safeTop) && env.safeTop >= 0 ? env.safeTop : 0,
    safeLeft: isFiniteNum(env.safeLeft) && env.safeLeft >= 0 ? env.safeLeft : 0,
    safeBottom: isFiniteNum(env.safeBottom) && env.safeBottom >= 0 ? env.safeBottom : 0,
    safeRight: isFiniteNum(env.safeRight) && env.safeRight >= 0 ? env.safeRight : 0,
    keyboardInset: isFiniteNum(env.keyboardInset) && env.keyboardInset >= 0 ? env.keyboardInset : 0,
    fontScale: isFiniteNum(env.fontScale) && env.fontScale > 0 && env.fontScale <= MAX_FONT_SCALE ? env.fontScale : 1,
  };
}

function validateEnvObject(env, pathLabel) {
  if (!isPlainObject(env)) {
    return { ok: false, error: `${pathLabel} must be an object` };
  }
  const darkOk = typeof env.darkMode === "boolean" || env.darkMode === 0 || env.darkMode === 1;
  if (!darkOk) {
    return { ok: false, error: `${pathLabel}.darkMode must be a boolean` };
  }
  if (!isFiniteNum(env.width) || env.width <= 0) {
    return { ok: false, error: `${pathLabel}.width must be a finite positive number` };
  }
  if (!isFiniteNum(env.height) || env.height <= 0) {
    return { ok: false, error: `${pathLabel}.height must be a finite positive number` };
  }
  if (!isFiniteNum(env.scale) || env.scale <= 0) {
    return { ok: false, error: `${pathLabel}.scale must be a finite positive number` };
  }
  for (const field of ["safeTop", "safeLeft", "safeBottom", "safeRight", "keyboardInset"]) {
    const val = env[field] === undefined ? 0 : env[field];
    if (!isFiniteNum(val) || val < 0) {
      return { ok: false, error: `${pathLabel}.${field} must be a non-negative finite number` };
    }
  }
  const fs = env.fontScale === undefined ? 1 : env.fontScale;
  if (!isFiniteNum(fs) || fs <= 0 || fs > MAX_FONT_SCALE) {
    return { ok: false, error: `${pathLabel}.fontScale must be in (0, ${MAX_FONT_SCALE}]` };
  }
  return { ok: true, value: cloneEnvSnapshot(env) };
}

function clonePayloadForKind(kind, rawPayload) {
  const p = isPlainObject(rawPayload) ? rawPayload : {};
  switch (kind) {
    case UplinkKind.Press:
    case UplinkKind.TextInputSubmit:
      return {};
    case UplinkKind.PointerDown:
    case UplinkKind.PointerUp:
    case UplinkKind.PointerCancel:
      return {
        x: isFiniteNum(p.x) ? p.x : 0,
        y: isFiniteNum(p.y) ? p.y : 0,
      };
    case UplinkKind.EnvironmentChanged:
      return cloneEnvSnapshot(p);
    case UplinkKind.ScrollChanged:
      return {
        offsetX: isFiniteNum(p.offsetX) && p.offsetX >= 0 ? p.offsetX : 0,
        offsetY: isFiniteNum(p.offsetY) && p.offsetY >= 0 ? p.offsetY : 0,
        viewportW: isFiniteNum(p.viewportW) && p.viewportW >= 0 ? p.viewportW : 0,
        viewportH: isFiniteNum(p.viewportH) && p.viewportH >= 0 ? p.viewportH : 0,
        dragging: Boolean(p.dragging),
        decelerating: Boolean(p.decelerating),
      };
    case UplinkKind.TextInputSnapshot: {
      const text = typeof p.text === "string" ? p.text : "";
      const len = text.length;
      const selStart = Number.isInteger(p.selStart) ? Math.max(0, Math.min(p.selStart, len)) : len;
      const selEnd = Number.isInteger(p.selEnd) ? Math.max(selStart, Math.min(p.selEnd, len)) : selStart;
      const markedStart = p.markedStart === undefined ? -1 : (p.markedStart | 0);
      const markedEnd = p.markedEnd === undefined ? -1 : (p.markedEnd | 0);
      return {
        text,
        selStart,
        selEnd,
        markedStart,
        markedEnd,
        focused: Boolean(p.focused),
      };
    }
    case UplinkKind.TextInputFocus:
      return { focused: Boolean(p.focused) };
    case UplinkKind.NavTransaction:
      return {
        transactionId: p.transactionId | 0,
        phase: p.phase | 0,
        progress: isFiniteNum(p.progress) ? Math.max(0, Math.min(1, p.progress)) : 0,
      };
    case UplinkKind.CanvasA11yAction:
      return {
        itemId: p.itemId | 0,
        action: p.action | 0,
      };
    default:
      return {};
  }
}

export function cloneReplayEntry(raw) {
  const kind = raw.kind | 0;
  return {
    kind,
    kindName: getUplinkKindName(kind),
    viewId: raw.viewId | 0,
    viewKind: Number.isInteger(raw.viewKind) ? raw.viewKind : 0,
    a11yLabel: typeof raw.a11yLabel === "string" ? raw.a11yLabel : "",
    payload: clonePayloadForKind(kind, raw.payload),
  };
}

export function canFoldEvents(prev, next) {
  if (!prev || !next) return false;
  if (prev.kind !== next.kind || prev.viewId !== next.viewId) return false;
  switch (next.kind) {
    case UplinkKind.ScrollChanged:
      // Consecutive scroll updates on the same ScrollView safely fold to the latest offset.
      return true;
    case UplinkKind.TextInputSnapshot:
      // Consecutive non-committing snapshots on the same input safely fold to the latest text/selection.
      return true;
    case UplinkKind.EnvironmentChanged:
      // Consecutive environment changes fold to the final environment state.
      return true;
    case UplinkKind.NavTransaction:
      // Only consecutive Progress updates for the exact same (viewId, transactionId) fold safely.
      return (
        prev.payload?.phase === NavTransactionPhase.Progress &&
        next.payload?.phase === NavTransactionPhase.Progress &&
        prev.payload?.transactionId === next.payload?.transactionId
      );
    default:
      return false;
  }
}

export function compactReplayEvents(events) {
  const out = [];
  let foldedCount = 0;
  for (const raw of events) {
    const entry = cloneReplayEntry(raw);
    if (out.length > 0 && canFoldEvents(out[out.length - 1], entry)) {
      out[out.length - 1] = entry;
      foldedCount += 1;
    } else {
      out.push(entry);
    }
  }
  return { events: out, foldedCount };
}

function validateTraceEvent(raw, idx) {
  const label = `events[${idx}]`;
  if (!isPlainObject(raw)) {
    return { ok: false, error: `${label} must be an object` };
  }
  if (!Number.isInteger(raw.kind)) {
    return { ok: false, error: `${label}.kind must be an integer` };
  }
  const policy = classifyUplinkKind(raw.kind);
  if (policy === "unknown") {
    return { ok: false, error: `${label}.kind=${raw.kind} is unknown` };
  }
  if (policy !== "record") {
    return { ok: false, error: `${label}.kind=${getUplinkKindName(raw.kind)} is excluded from deterministic traces` };
  }
  if (raw.kindName !== undefined && raw.kindName !== getUplinkKindName(raw.kind)) {
    return {
      ok: false,
      error: `${label}.kindName="${String(raw.kindName)}" does not match kind=${raw.kind} (${getUplinkKindName(raw.kind)})`,
    };
  }
  if (!Number.isInteger(raw.viewId)) {
    return { ok: false, error: `${label}.viewId must be an integer` };
  }
  if (raw.kind === UplinkKind.EnvironmentChanged) {
    if (raw.viewId !== 0) {
      return { ok: false, error: `${label}.viewId must be 0 for EnvironmentChanged` };
    }
  } else if (raw.viewId <= 0) {
    return { ok: false, error: `${label}.viewId must be > 0 for ${getUplinkKindName(raw.kind)}` };
  }
  const viewKind = raw.viewKind === undefined ? 0 : raw.viewKind;
  if (!Number.isInteger(viewKind) || (viewKind !== 0 && !Object.prototype.hasOwnProperty.call(VIEW_KIND_NAMES, viewKind))) {
    return { ok: false, error: `${label}.viewKind=${String(raw.viewKind)} is invalid` };
  }
  if (raw.a11yLabel !== undefined && typeof raw.a11yLabel !== "string") {
    return { ok: false, error: `${label}.a11yLabel must be a string` };
  }
  const p = raw.payload === undefined ? {} : raw.payload;
  if (!isPlainObject(p)) {
    return { ok: false, error: `${label}.payload must be an object` };
  }

  switch (raw.kind) {
    case UplinkKind.Press:
    case UplinkKind.TextInputSubmit:
      break;
    case UplinkKind.PointerDown:
    case UplinkKind.PointerUp:
    case UplinkKind.PointerCancel:
      if (!isFiniteNum(p.x) || !isFiniteNum(p.y)) {
        return { ok: false, error: `${label}.payload requires finite x and y` };
      }
      break;
    case UplinkKind.EnvironmentChanged: {
      const envRes = validateEnvObject(p, `${label}.payload`);
      if (!envRes.ok) return envRes;
      break;
    }
    case UplinkKind.ScrollChanged:
      for (const field of ["offsetX", "offsetY", "viewportW", "viewportH"]) {
        const val = p[field] === undefined ? 0 : p[field];
        if (!isFiniteNum(val) || val < 0) {
          return { ok: false, error: `${label}.payload.${field} must be a non-negative finite number` };
        }
      }
      break;
    case UplinkKind.TextInputSnapshot: {
      if (typeof p.text !== "string" || !validateJsUtf16(p.text)) {
        return { ok: false, error: `${label}.payload.text must be a valid UTF-16 string` };
      }
      const len = p.text.length;
      const ss = p.selStart === undefined ? len : p.selStart;
      const se = p.selEnd === undefined ? ss : p.selEnd;
      if (!Number.isInteger(ss) || !Number.isInteger(se) || ss < 0 || se < ss || se > len) {
        return { ok: false, error: `${label}.payload selection range out of bounds` };
      }
      const ms = p.markedStart === undefined ? -1 : p.markedStart;
      const me = p.markedEnd === undefined ? -1 : p.markedEnd;
      const markedOk = (ms === -1 && me === -1) || (Number.isInteger(ms) && Number.isInteger(me) && ms >= 0 && me >= ms && me <= len);
      if (!markedOk) {
        return { ok: false, error: `${label}.payload marked range out of bounds` };
      }
      break;
    }
    case UplinkKind.TextInputFocus:
      if (typeof p.focused !== "boolean" && p.focused !== 0 && p.focused !== 1) {
        return { ok: false, error: `${label}.payload.focused must be a boolean` };
      }
      break;
    case UplinkKind.NavTransaction:
      if (!Number.isInteger(p.transactionId) || p.transactionId <= 0) {
        return { ok: false, error: `${label}.payload.transactionId must be a positive integer` };
      }
      if (!Number.isInteger(p.phase) || p.phase < 1 || p.phase > 4) {
        return { ok: false, error: `${label}.payload.phase must be in 1..4` };
      }
      if (!isFiniteNum(p.progress ?? 0) || (p.progress ?? 0) < 0 || (p.progress ?? 0) > 1) {
        return { ok: false, error: `${label}.payload.progress must be in [0, 1]` };
      }
      break;
    case UplinkKind.CanvasA11yAction:
      if (!Number.isInteger(p.itemId) || p.itemId <= 0) {
        return { ok: false, error: `${label}.payload.itemId must be a positive integer` };
      }
      if (!Number.isInteger(p.action) || p.action < 1 || p.action > 4) {
        return { ok: false, error: `${label}.payload.action must be in 1..4` };
      }
      break;
    default:
      return { ok: false, error: `${label}.kind=${raw.kind} is unhandled` };
  }

  return {
    ok: true,
    value: cloneReplayEntry({
      kind: raw.kind,
      viewId: raw.viewId,
      viewKind,
      a11yLabel: raw.a11yLabel ?? "",
      payload: p,
    }),
  };
}

export function serializeTraceJson({ initialEnv = null, events = [] } = {}) {
  const doc = {
    schema: TRACE_SCHEMA,
    version: TRACE_VERSION,
    initialEnv: initialEnv ? cloneEnvSnapshot(initialEnv) : null,
    events: events.map((ev) => cloneReplayEntry(ev)),
  };
  return JSON.stringify(doc, null, 2);
}

export function parseAndValidateTraceJson(jsonStr) {
  if (typeof jsonStr !== "string" || jsonStr.trim().length === 0) {
    return { ok: false, error: "Trace JSON is empty" };
  }
  let parsed;
  try {
    parsed = JSON.parse(jsonStr);
  } catch (err) {
    return {
      ok: false,
      error: `Invalid JSON syntax: ${err instanceof Error ? err.message : String(err)}`,
    };
  }
  if (!isPlainObject(parsed)) {
    return { ok: false, error: "Trace root must be a JSON object" };
  }
  if (parsed.schema !== TRACE_SCHEMA) {
    return {
      ok: false,
      error: `Unsupported trace schema "${String(parsed.schema)}" (expected "${TRACE_SCHEMA}")`,
    };
  }
  if (parsed.version !== TRACE_VERSION) {
    return {
      ok: false,
      error: `Unsupported trace version "${String(parsed.version)}" (expected ${TRACE_VERSION})`,
    };
  }
  let initialEnv = null;
  if (parsed.initialEnv !== undefined && parsed.initialEnv !== null) {
    const envRes = validateEnvObject(parsed.initialEnv, "initialEnv");
    if (!envRes.ok) return envRes;
    initialEnv = envRes.value;
  }
  if (!Array.isArray(parsed.events)) {
    return { ok: false, error: "Trace events must be an array" };
  }
  const validated = [];
  for (let i = 0; i < parsed.events.length; i++) {
    const evRes = validateTraceEvent(parsed.events[i], i);
    if (!evRes.ok) return evRes;
    validated.push(evRes.value);
  }
  const compacted = compactReplayEvents(validated);
  return {
    ok: true,
    trace: {
      schema: TRACE_SCHEMA,
      version: TRACE_VERSION,
      initialEnv,
      events: compacted.events,
      foldedCount: compacted.foldedCount,
    },
  };
}

function sameEnv(a, b) {
  if (!a || !b) return false;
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

export function createReplayController(options = {}) {
  let preserveState = options.preserveState !== undefined ? Boolean(options.preserveState) : true;
  let initialEnv = options.initialEnv ? cloneEnvSnapshot(options.initialEnv) : null;
  let events = [];
  let rawRecordedCount = 0;
  let foldedCount = 0;
  let stepCursor = 0;
  let status = "idle";
  let message = "Ready";
  const onStateChange = typeof options.onStateChange === "function" ? options.onStateChange : null;

  function notify() {
    if (onStateChange) {
      onStateChange(getSnapshot());
    }
  }

  function setStatus(nextStatus, nextMessage) {
    status = nextStatus;
    message = nextMessage;
    notify();
  }

  function setInitialEnv(env) {
    initialEnv = env ? cloneEnvSnapshot(env) : null;
    notify();
  }

  function setPreserveState(flag) {
    preserveState = Boolean(flag);
    notify();
  }

  function record(raw) {
    if (!raw || typeof raw !== "object") return false;
    const policy = classifyUplinkKind(raw.kind);
    if (policy !== "record") return false;
    const entry = cloneReplayEntry(raw);
    rawRecordedCount += 1;
    if (events.length > 0 && canFoldEvents(events[events.length - 1], entry)) {
      events[events.length - 1] = entry;
      foldedCount += 1;
    } else {
      events.push(entry);
    }
    stepCursor = events.length;
    if (status === "idle" || status === "reset") {
      message = `Recording (${events.length})`;
    }
    notify();
    return true;
  }

  function applySingle(host, entry) {
    try {
      const res = host.applyReplayEvent(entry);
      if (res && res.ok === true) {
        return { ok: true };
      }
      return {
        ok: false,
        reason: res?.reason || "apply_failed",
        detail: res?.detail || "",
        kindName: entry.kindName || getUplinkKindName(entry.kind),
        viewId: entry.viewId,
      };
    } catch (err) {
      return {
        ok: false,
        reason: "exception",
        detail: err instanceof Error ? err.message : String(err),
        kindName: entry.kindName || getUplinkKindName(entry.kind),
        viewId: entry.viewId,
      };
    }
  }

  function replayAll({ host, fallbackEnv = null, truncateOnFailure = true } = {}) {
    if (!host || typeof host.applyReplayEvent !== "function") {
      const errMsg = "Replay host is unavailable";
      setStatus("error", errMsg);
      return { ok: false, degraded: false, applied: 0, total: events.length, reason: "no_host", detail: errMsg };
    }
    const queue = events.slice();
    const total = queue.length;
    for (let i = 0; i < total; i++) {
      const entry = queue[i];
      const res = applySingle(host, entry);
      if (!res.ok) {
        const failedEntry = queue[i];
        const droppedTail = queue.slice(i);
        const hadEnvInTail = droppedTail.some((e) => e.kind === UplinkKind.EnvironmentChanged);
        if (truncateOnFailure) {
          events = queue.slice(0, i);
        }
        stepCursor = i;
        if (fallbackEnv) {
          const normalizedFallback = cloneEnvSnapshot(fallbackEnv);
          const curEnv = typeof host.getEnvironment === "function" ? host.getEnvironment() : null;
          if (hadEnvInTail || !curEnv || !sameEnv(curEnv, normalizedFallback)) {
            applySingle(host, {
              kind: UplinkKind.EnvironmentChanged,
              kindName: "EnvironmentChanged",
              viewId: 0,
              viewKind: 0,
              a11yLabel: "",
              payload: normalizedFallback,
            });
          }
        }
        const msg = `Replay stopped at step ${i + 1}/${total} (${res.kindName} #${res.viewId}: ${res.reason}). Kept ${i}/${total} steps.`;
        setStatus("degraded", msg);
        return {
          ok: false,
          degraded: true,
          applied: i,
          total,
          failedIndex: i,
          failedEntry,
          reason: res.reason,
          detail: res.detail,
          droppedCount: droppedTail.length,
        };
      }
    }
    stepCursor = total;
    setStatus("replayed", total === 0 ? "Reloaded (0 events)" : `Replayed ${total} event${total === 1 ? "" : "s"}`);
    return { ok: true, degraded: false, applied: total, total, droppedCount: 0 };
  }

  function stepForward({ host, remount = null, env = null } = {}) {
    if (events.length === 0) {
      setStatus("idle", "No events recorded to step");
      return { ok: true, done: true, step: 0, total: 0 };
    }
    let activeHost = host;
    if (stepCursor >= events.length) {
      if (typeof remount !== "function") {
        setStatus("error", "Cannot restart step replay without remount");
        return { ok: false, done: false, step: stepCursor, total: events.length, reason: "no_remount" };
      }
      const nextHost = remount(initialEnv || env || undefined);
      if (nextHost) activeHost = nextHost;
      stepCursor = 0;
    }
    if (!activeHost || typeof activeHost.applyReplayEvent !== "function") {
      setStatus("error", "Replay host is unavailable");
      return { ok: false, done: false, step: stepCursor, total: events.length, reason: "no_host" };
    }
    const idx = stepCursor;
    const entry = events[idx];
    const res = applySingle(activeHost, entry);
    if (!res.ok) {
      events = events.slice(0, idx);
      stepCursor = idx;
      if (env) {
        applySingle(activeHost, {
          kind: UplinkKind.EnvironmentChanged,
          kindName: "EnvironmentChanged",
          viewId: 0,
          viewKind: 0,
          a11yLabel: "",
          payload: cloneEnvSnapshot(env),
        });
      }
      const msg = `Step ${idx + 1} failed (${res.kindName} #${res.viewId}: ${res.reason}). Kept ${idx} steps.`;
      setStatus("degraded", msg);
      return { ok: false, done: false, step: idx, total: events.length, reason: res.reason, detail: res.detail };
    }
    stepCursor = idx + 1;
    const msg = `Step ${stepCursor}/${events.length}: ${entry.kindName}${entry.viewId > 0 ? ` #${entry.viewId}` : ""}`;
    setStatus("stepping", msg);
    return { ok: true, done: stepCursor >= events.length, step: stepCursor, total: events.length, entry };
  }

  function clearHistory() {
    events = [];
    rawRecordedCount = 0;
    foldedCount = 0;
    stepCursor = 0;
    setStatus("reset", "History cleared — reset to initial view");
  }

  function exportJson() {
    return serializeTraceJson({ initialEnv, events });
  }

  function importJson(jsonStr, { replace = true } = {}) {
    const res = parseAndValidateTraceJson(jsonStr);
    if (!res.ok) {
      setStatus("error", `Import rejected: ${res.error}`);
      return res;
    }
    if (replace) {
      events = res.trace.events.slice();
      rawRecordedCount = res.trace.events.length + res.trace.foldedCount;
      foldedCount = res.trace.foldedCount;
      if (res.trace.initialEnv) {
        initialEnv = cloneEnvSnapshot(res.trace.initialEnv);
      }
      stepCursor = 0;
      setStatus("imported", `Imported ${events.length} event${events.length === 1 ? "" : "s"}`);
    }
    return { ok: true, trace: res.trace };
  }

  function getSnapshot() {
    return {
      preserveState,
      eventCount: events.length,
      rawRecordedCount,
      foldedCount,
      stepCursor,
      status,
      message,
      initialEnv: initialEnv ? cloneEnvSnapshot(initialEnv) : null,
      events: events.map((ev) => cloneReplayEntry(ev)),
    };
  }

  return {
    isPreserveState: () => preserveState,
    setPreserveState,
    getInitialEnv: () => (initialEnv ? cloneEnvSnapshot(initialEnv) : null),
    setInitialEnv,
    record,
    replayAll,
    stepForward,
    clearHistory,
    exportJson,
    importJson,
    getSnapshot,
    getEvents: () => events.map((ev) => cloneReplayEntry(ev)),
  };
}
