import { UplinkKind } from "./wire.js";
import { createBasisWebHost } from "./host.js";
import { createReplayController } from "./replay.js";
import { DEFAULT_PRESET_ID, createPreviewToolbar, getPresetById } from "./toolbar.js";
import { createInspectorController } from "./inspector.js";

export function showBuildErrorOverlay(doc, payload) {
  const box = doc?.getElementById("basis-build-error");
  if (!box) return;
  const locEl = doc.getElementById("basis-build-error-loc");
  const msgEl = doc.getElementById("basis-build-error-msg");
  const rawEl = doc.getElementById("basis-build-error-raw");
  const file = payload?.file ?? "unknown";
  const line = payload?.line ?? 1;
  const col = payload?.column ?? 1;
  if (locEl) locEl.textContent = `${file}:${line}:${col}`;
  if (msgEl) msgEl.textContent = payload?.message ?? "MoonBit build failed";
  if (rawEl) rawEl.textContent = payload?.raw ?? "";
  box.hidden = false;
}

export function hideBuildErrorOverlay(doc) {
  const box = doc?.getElementById("basis-build-error");
  if (box) {
    box.hidden = true;
  }
}

export function parseReloadPayload(ev) {
  if (!ev || ev.data === undefined || ev.data === null || ev.data === "") {
    return { kind: "shell", gen: 0 };
  }
  try {
    const data = JSON.parse(ev.data);
    const gen = Number.isInteger(data?.gen) ? data.gen : 0;
    const rawKind = data?.kind;
    if (rawKind === "bundle" || rawKind === "assets" || rawKind === "shell") {
      return { kind: rawKind, gen };
    }
    return { kind: "bundle", gen };
  } catch {
    return { kind: "shell", gen: 0 };
  }
}

export function updateHmrStatusBanner(doc, snapshot) {
  if (!doc || !snapshot) return;
  const statusEl = doc.getElementById("basis-hmr-status");
  if (statusEl) {
    statusEl.textContent = snapshot.message || "Ready";
    statusEl.setAttribute("data-status", snapshot.status || "idle");
  }
  const countEl = doc.getElementById("basis-replay-count");
  if (countEl) {
    if (snapshot.status === "stepping") {
      countEl.textContent = `${snapshot.stepCursor}/${snapshot.eventCount}`;
    } else {
      countEl.textContent = String(snapshot.eventCount);
    }
  }
  const preserveEl = doc.getElementById("basis-hmr-preserve");
  if (preserveEl && typeof preserveEl.checked === "boolean") {
    preserveEl.checked = Boolean(snapshot.preserveState);
  }
}

export function connectLiveReload(win = globalThis, handlers = {}) {
  if (typeof win.EventSource !== "function") {
    return null;
  }
  const es = new win.EventSource("/__events");
  es.addEventListener("build_error", (ev) => {
    let payload = null;
    try {
      payload = JSON.parse(ev.data);
    } catch {
      payload = { message: String(ev.data || "Build error") };
    }
    showBuildErrorOverlay(win.document, payload);
    if (typeof handlers.onBuildError === "function") {
      handlers.onBuildError(payload);
    }
  });
  es.addEventListener("reload", (ev) => {
    hideBuildErrorOverlay(win.document);
    const info = parseReloadPayload(ev);
    if (info.kind === "bundle" && typeof handlers.onBundleReload === "function") {
      handlers.onBundleReload(info);
      return;
    }
    if (info.kind === "assets" && typeof handlers.onAssetsReload === "function") {
      handlers.onAssetsReload(info);
      return;
    }
    if (win.location && typeof win.location.reload === "function") {
      win.location.reload();
    }
  });
  return es;
}

function defaultLoadBundleScript(win, url = "/__bundle.js", { forceReload = false } = {}) {
  if (!forceReload && win.__BASIS_UI_BRIDGE__) {
    return Promise.resolve(win.__BASIS_UI_BRIDGE__);
  }
  return new Promise((resolve, reject) => {
    const doc = win.document;
    const parent = doc.head || doc.body || doc.documentElement;
    const prevBridge = win.__BASIS_UI_BRIDGE__;
    if (forceReload) {
      if (typeof doc.querySelectorAll === "function") {
        const prevScripts = doc.querySelectorAll('script[data-basis-bundle="true"]');
        for (const oldScript of prevScripts) {
          if (typeof oldScript.remove === "function") {
            oldScript.remove();
          } else if (oldScript.parentNode && typeof oldScript.parentNode.removeChild === "function") {
            oldScript.parentNode.removeChild(oldScript);
          }
        }
      }
      delete win.__BASIS_UI_BRIDGE__;
    }
    const script = doc.createElement("script");
    script.src = url;
    script.async = false;
    if (typeof script.setAttribute === "function") {
      script.setAttribute("data-basis-bundle", "true");
    }
    script.onload = () => {
      if (win.__BASIS_UI_BRIDGE__) {
        resolve(win.__BASIS_UI_BRIDGE__);
      } else {
        if (forceReload && prevBridge) {
          win.__BASIS_UI_BRIDGE__ = prevBridge;
        }
        reject(new Error(`Bundle loaded from ${url} did not install __BASIS_UI_BRIDGE__`));
      }
    };
    script.onerror = () => {
      if (forceReload && prevBridge) {
        win.__BASIS_UI_BRIDGE__ = prevBridge;
      }
      reject(new Error(`Failed to load ${url}`));
    };
    parent.appendChild(script);
  });
}

function readBrowserEnv(win, viewportEl) {
  const width = viewportEl?.clientWidth || 390;
  const height = viewportEl?.clientHeight || 844;
  const scale = typeof win.devicePixelRatio === "number" && win.devicePixelRatio > 0 ? win.devicePixelRatio : 1;
  const darkMode =
    typeof win.matchMedia === "function" && win.matchMedia("(prefers-color-scheme: dark)").matches;
  return {
    width,
    height,
    scale,
    darkMode,
    safeTop: 0,
    safeLeft: 0,
    safeBottom: 0,
    safeRight: 0,
    keyboardInset: 0,
    fontScale: 1.0,
  };
}

function triggerJsonDownload(doc, filename, content) {
  if (!doc || typeof doc.createElement !== "function") return false;
  if (typeof Blob === "undefined" || typeof URL === "undefined" || typeof URL.createObjectURL !== "function") {
    return false;
  }
  const blob = new Blob([content], { type: "application/json;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const a = doc.createElement("a");
  a.href = url;
  a.download = filename;
  if (doc.body && typeof doc.body.appendChild === "function") {
    doc.body.appendChild(a);
  }
  if (typeof a.click === "function") {
    a.click();
  }
  if (typeof a.remove === "function") {
    a.remove();
  }
  if (typeof URL.revokeObjectURL === "function") {
    URL.revokeObjectURL(url);
  }
  return true;
}

export async function bootWebPreview(win = globalThis, options = {}) {
  const doc = win.document;
  const viewportEl = doc?.getElementById("basis-viewport");
  const loadBundleFn = typeof options.loadBundle === "function"
    ? options.loadBundle
    : (url, opts) => defaultLoadBundleScript(win, url, opts);

  const replay = createReplayController({
    preserveState: options.preserveState !== undefined ? options.preserveState : true,
    onStateChange: (snap) => updateHmrStatusBanner(doc, snap),
  });

  let hostGenCounter = 1;
  let hmrCount = 0;
  let lastDisposeResult = null;
  let lastHotReload = null;
  let reloadInFlight = false;
  let queuedReload = null;
  let activeHost = null;
  let activeBridge = null;
  let toolbar = null;
  let inspector = null;
  let inspectorBatchDepth = 0;
  let inspectorDirtyInBatch = false;

  function refreshInspector() {
    if (inspector && typeof inspector.refresh === "function") {
      inspector.refresh();
    }
  }

  function notifyInspectorFromHost(info = null) {
    if (inspectorBatchDepth > 0 || info?.isReplaying) {
      inspectorDirtyInBatch = true;
      return;
    }
    refreshInspector();
  }

  function beginInspectorBatch() {
    inspectorBatchDepth += 1;
  }

  function endInspectorBatch(forceRefresh = false) {
    if (inspectorBatchDepth > 0) {
      inspectorBatchDepth -= 1;
    }
    if (inspectorBatchDepth === 0 && (inspectorDirtyInBatch || forceRefresh)) {
      inspectorDirtyInBatch = false;
      refreshInspector();
    }
  }

  function makeHost(bridgeForMount = null) {
    return createBasisWebHost({
      container: viewportEl,
      doc,
      win,
      bridge: bridgeForMount,
      onEventSent: (rec) => replay.record(rec),
      getVisualScale: () => (toolbar ? toolbar.getVisualScale() : 1),
      onFrameCommitted: (info) => notifyInspectorFromHost(info),
      onScrollChanged: (info) => notifyInspectorFromHost(info),
    });
  }

  function pushEnvironmentToHost(nextEnv) {
    if (!activeHost) return false;
    const ok = activeHost.sendEvent(UplinkKind.EnvironmentChanged, 0, nextEnv);
    if (ok) {
      activeHost.requestFrame(activeHost.getInstanceId());
    }
    return ok;
  }

  function remountFresh(envOverride = null, nextBridge = null) {
    beginInspectorBatch();
    try {
      if (activeHost) {
        lastDisposeResult = activeHost.dispose();
      }
      const targetBridge = nextBridge || activeBridge;
      const mountEnv = envOverride || replay.getInitialEnv() || readBrowserEnv(win, viewportEl);
      hostGenCounter += 1;
      const nextHost = makeHost(null);
      nextHost.mount(targetBridge, { ...mountEnv, hostGen: hostGenCounter });
      activeHost = nextHost;
      activeBridge = targetBridge;
      if (previewState) {
        previewState.host = activeHost;
        previewState.bridge = activeBridge;
        previewState.lastDisposeResult = lastDisposeResult;
      }
      return activeHost;
    } finally {
      endInspectorBatch(true);
    }
  }

  function currentEnvForAction() {
    if (toolbar) return toolbar.getEnv();
    if (activeHost) return activeHost.getEnvironment();
    return readBrowserEnv(win, viewportEl);
  }

  function syncToolbarFromHost(host = activeHost) {
    if (toolbar && host && typeof host.getEnvironment === "function") {
      toolbar.syncFromEnv(host.getEnvironment());
    }
  }

  function resetPreviewToInitial() {
    const curEnv = currentEnvForAction();
    replay.clearHistory();
    replay.setInitialEnv(curEnv);
    const nextHost = remountFresh(curEnv);
    syncToolbarFromHost(nextHost);
    return nextHost;
  }

  function importTraceJsonAndReplay(jsonStr) {
    const res = replay.importJson(jsonStr, { replace: true });
    if (!res.ok) return res;
    const targetEnv = replay.getInitialEnv() || currentEnvForAction();
    beginInspectorBatch();
    try {
      const nextHost = remountFresh(targetEnv);
      const replayResult = replay.replayAll({
        host: nextHost,
        fallbackEnv: targetEnv,
        truncateOnFailure: true,
      });
      syncToolbarFromHost(nextHost);
      return { ok: replayResult.ok, trace: res.trace, replayResult };
    } finally {
      endInspectorBatch(true);
    }
  }

  async function performHotReload(info = { kind: "bundle", gen: 0 }) {
    if (!replay.isPreserveState()) {
      if (win.location && typeof win.location.reload === "function") {
        win.location.reload();
      }
      return { ok: true, mode: "full_reload" };
    }
    if (reloadInFlight) {
      queuedReload = info;
      return { ok: true, queued: true };
    }
    reloadInFlight = true;
    beginInspectorBatch();
    try {
      const currentEnv = currentEnvForAction();
      const initialEnv = replay.getInitialEnv() || currentEnv;
      if (activeHost) {
        lastDisposeResult = activeHost.dispose();
      }
      const nextGen = Number.isInteger(info?.gen) && info.gen > 0 ? info.gen : hmrCount + 2;
      const url = `/__bundle.js?gen=${nextGen}`;
      const newBridge = await loadBundleFn(url, { forceReload: true, gen: nextGen });
      hostGenCounter += 1;
      const nextHost = makeHost(null);
      nextHost.mount(newBridge, { ...initialEnv, hostGen: hostGenCounter });
      activeHost = nextHost;
      activeBridge = newBridge;
      const replayResult = replay.replayAll({
        host: activeHost,
        fallbackEnv: currentEnv,
        truncateOnFailure: true,
      });
      syncToolbarFromHost(activeHost);
      hmrCount += 1;
      lastHotReload = {
        gen: nextGen,
        hostGen: hostGenCounter,
        disposeResult: lastDisposeResult,
        replayResult,
      };
      if (previewState) {
        previewState.host = activeHost;
        previewState.bridge = activeBridge;
        previewState.hmrCount = hmrCount;
        previewState.lastDisposeResult = lastDisposeResult;
        previewState.lastHotReload = lastHotReload;
      }
      hideBuildErrorOverlay(doc);
      return lastHotReload;
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      showBuildErrorOverlay(doc, {
        file: "/__bundle.js",
        line: 1,
        column: 1,
        message: `HMR reload failed: ${msg}`,
        raw: err instanceof Error ? (err.stack || "") : "",
      });
      lastHotReload = {
        gen: info?.gen || 0,
        error: msg,
        disposeResult: lastDisposeResult,
      };
      if (previewState) {
        previewState.lastDisposeResult = lastDisposeResult;
        previewState.lastHotReload = lastHotReload;
      }
      return { ok: false, error: msg, disposeResult: lastDisposeResult };
    } finally {
      endInspectorBatch(true);
      reloadInFlight = false;
      if (queuedReload) {
        const next = queuedReload;
        queuedReload = null;
        await performHotReload(next);
      }
    }
  }

  function handleAssetsReload(info = { kind: "assets", gen: 0 }) {
    if (activeHost && typeof activeHost.refreshAssets === "function") {
      const refreshed = activeHost.refreshAssets(info.gen || 0);
      return refreshed;
    }
    return 0;
  }

  function wireToolbarControls() {
    if (!doc) return;
    const preserveEl = doc.getElementById("basis-hmr-preserve");
    if (preserveEl && typeof preserveEl.addEventListener === "function") {
      preserveEl.checked = replay.isPreserveState();
      preserveEl.addEventListener("change", () => {
        replay.setPreserveState(Boolean(preserveEl.checked));
      });
    }
    const stepEl = doc.getElementById("basis-replay-step");
    if (stepEl && typeof stepEl.addEventListener === "function") {
      stepEl.addEventListener("click", () => {
        beginInspectorBatch();
        try {
          replay.stepForward({
            host: activeHost,
            remount: (env) => remountFresh(env),
            env: currentEnvForAction(),
          });
          syncToolbarFromHost(activeHost);
        } finally {
          endInspectorBatch(true);
        }
      });
    }
    const resetEl = doc.getElementById("basis-replay-reset");
    if (resetEl && typeof resetEl.addEventListener === "function") {
      resetEl.addEventListener("click", () => {
        resetPreviewToInitial();
      });
    }
    const exportEl = doc.getElementById("basis-replay-export");
    if (exportEl && typeof exportEl.addEventListener === "function") {
      exportEl.addEventListener("click", () => {
        const json = replay.exportJson();
        triggerJsonDownload(doc, "basis-web-trace.json", json);
      });
    }
    const importBtn = doc.getElementById("basis-replay-import");
    const fileInput = doc.getElementById("basis-replay-file");
    if (importBtn && fileInput && typeof importBtn.addEventListener === "function") {
      importBtn.addEventListener("click", () => {
        if (typeof fileInput.click === "function") {
          fileInput.click();
        }
      });
    }
    if (fileInput && typeof fileInput.addEventListener === "function") {
      fileInput.addEventListener("change", async () => {
        const file = fileInput.files && fileInput.files[0];
        if (!file) return;
        try {
          const text = typeof file.text === "function" ? await file.text() : "";
          importTraceJsonAndReplay(text);
        } finally {
          fileInput.value = "";
        }
      });
    }
    const backingLostBtn = doc.getElementById("basis-canvas-backing-lost");
    if (backingLostBtn && typeof backingLostBtn.addEventListener === "function") {
      backingLostBtn.addEventListener("click", () => {
        if (activeHost && typeof activeHost.triggerCanvasBackingLost === "function") {
          activeHost.triggerCanvasBackingLost(0);
        }
      });
    }
    updateHmrStatusBanner(doc, replay.getSnapshot());
  }

  let previewState = null;

  const es = connectLiveReload(win, {
    onBundleReload: (info) => {
      void performHotReload(info);
    },
    onAssetsReload: (info) => {
      handleAssetsReload(info);
    },
  });

  if (!viewportEl) {
    return { eventSource: es, host: null, replay };
  }

  const hasToolbarShell = Boolean(
    doc?.getElementById("basis-viewport-stage") || doc?.getElementById("basis-env-preset")
  );
  const baseBrowserEnv = readBrowserEnv(win, viewportEl);
  const defaultPreset = getPresetById(DEFAULT_PRESET_ID);
  const initialMountEnv = hasToolbarShell && defaultPreset
    ? {
        width: defaultPreset.width,
        height: defaultPreset.height,
        scale: defaultPreset.scale,
        darkMode: baseBrowserEnv.darkMode,
        safeTop: defaultPreset.safeTop,
        safeLeft: defaultPreset.safeLeft,
        safeBottom: defaultPreset.safeBottom,
        safeRight: defaultPreset.safeRight,
        keyboardInset: 0,
        fontScale: 1.0,
      }
    : baseBrowserEnv;

  toolbar = createPreviewToolbar({
    doc,
    win,
    presetId: DEFAULT_PRESET_ID,
    initialEnv: initialMountEnv,
    onEnvironmentChange: (nextEnv) => {
      pushEnvironmentToHost(nextEnv);
    },
  });

  activeHost = makeHost(null);
  try {
    const bridge = await loadBundleFn("/__bundle.js", { forceReload: false, gen: 1 });
    activeBridge = bridge;
    const initEnv = toolbar.getEnv();
    replay.setInitialEnv(initEnv);
    activeHost.mount(bridge, { hostGen: hostGenCounter, ...initEnv });
    toolbar.attach();

    inspector = createInspectorController({
      doc,
      win,
      getHost: () => activeHost,
      getEnv: () => currentEnvForAction(),
      getVisualScale: () => (toolbar ? toolbar.getVisualScale() : 1),
      onLayoutChange: () => {
        if (hasToolbarShell && toolbar) {
          toolbar.updateFitScale();
        }
      },
    });
    inspector.attach();

    const handleResize = () => {
      if (hasToolbarShell) {
        // Only recompute visual Fit-to-Window scaling; never overwrite preset/theme/env (N-03).
        toolbar.updateFitScale();
        return;
      }
      if (!activeHost) return;
      const next = readBrowserEnv(win, viewportEl);
      toolbar.syncFromEnv(next);
      activeHost.sendEvent(UplinkKind.EnvironmentChanged, 0, next);
      activeHost.requestFrame(activeHost.getInstanceId());
    };
    const handleColorSchemeChange = () => {
      if (!activeHost) return;
      const dark =
        typeof win.matchMedia === "function" && win.matchMedia("(prefers-color-scheme: dark)").matches;
      if (hasToolbarShell) {
        if (!toolbar.hasManualDarkOverride()) {
          toolbar.setDarkMode(dark, { manual: false, emit: true });
        }
        return;
      }
      const next = readBrowserEnv(win, viewportEl);
      toolbar.syncFromEnv(next);
      activeHost.sendEvent(UplinkKind.EnvironmentChanged, 0, next);
      activeHost.requestFrame(activeHost.getInstanceId());
    };
    if (typeof win.addEventListener === "function") {
      win.addEventListener("resize", handleResize);
      win.addEventListener("beforeunload", () => {
        if (inspector) inspector.dispose();
        if (toolbar) toolbar.dispose();
        if (activeHost) activeHost.dispose();
      });
    }
    if (typeof win.matchMedia === "function") {
      const mq = win.matchMedia("(prefers-color-scheme: dark)");
      if (mq && typeof mq.addEventListener === "function") {
        mq.addEventListener("change", handleColorSchemeChange);
      }
    }

    wireToolbarControls();

    previewState = {
      eventSource: es,
      host: activeHost,
      bridge: activeBridge,
      replay,
      toolbar,
      inspector,
      hotReload: (info) => performHotReload(info),
      refreshAssets: (info) => handleAssetsReload(info),
      resetToInitial: () => resetPreviewToInitial(),
      importTraceAndReplay: (jsonStr) => importTraceJsonAndReplay(jsonStr),
      get hmrCount() {
        return hmrCount;
      },
      set hmrCount(v) {
        hmrCount = v;
      },
      lastDisposeResult,
      lastHotReload,
    };
    win.__BASIS_WEB_PREVIEW__ = previewState;
    return previewState;
  } catch (err) {
    showBuildErrorOverlay(doc, {
      file: "/__bundle.js",
      line: 1,
      column: 1,
      message: err instanceof Error ? err.message : String(err),
      raw: err instanceof Error ? (err.stack || "") : "",
    });
    return { eventSource: es, host: activeHost, replay, error: err };
  }
}

if (typeof window !== "undefined" && typeof document !== "undefined") {
  bootWebPreview(window);
}
