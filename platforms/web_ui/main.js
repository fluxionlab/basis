import { UplinkKind } from "./wire.js";
import { createBasisWebHost } from "./host.js";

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

export function connectLiveReload(win = globalThis) {
  if (typeof win.EventSource !== "function") {
    return null;
  }
  const es = new win.EventSource("/__events");
  es.addEventListener("build_error", (ev) => {
    try {
      const payload = JSON.parse(ev.data);
      showBuildErrorOverlay(win.document, payload);
    } catch {
      showBuildErrorOverlay(win.document, { message: String(ev.data || "Build error") });
    }
  });
  es.addEventListener("reload", () => {
    hideBuildErrorOverlay(win.document);
    if (win.location && typeof win.location.reload === "function") {
      win.location.reload();
    }
  });
  return es;
}

function loadBundleScript(win, url = "/__bundle.js") {
  if (win.__BASIS_UI_BRIDGE__) {
    return Promise.resolve(win.__BASIS_UI_BRIDGE__);
  }
  return new Promise((resolve, reject) => {
    const doc = win.document;
    const script = doc.createElement("script");
    script.src = url;
    script.async = false;
    script.onload = () => {
      if (win.__BASIS_UI_BRIDGE__) {
        resolve(win.__BASIS_UI_BRIDGE__);
      } else {
        reject(new Error(`Bundle loaded from ${url} did not install __BASIS_UI_BRIDGE__`));
      }
    };
    script.onerror = () => reject(new Error(`Failed to load ${url}`));
    (doc.head || doc.body || doc.documentElement).appendChild(script);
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

export async function bootWebPreview(win = globalThis) {
  const es = connectLiveReload(win);
  const doc = win.document;
  const viewportEl = doc?.getElementById("basis-viewport");
  if (!viewportEl) {
    return { eventSource: es, host: null };
  }
  const host = createBasisWebHost({ container: viewportEl, doc, win });
  try {
    const bridge = await loadBundleScript(win, "/__bundle.js");
    const env = { hostGen: 1, ...readBrowserEnv(win, viewportEl) };
    host.mount(bridge, env);

    const pushEnv = () => {
      const next = readBrowserEnv(win, viewportEl);
      host.sendEvent(UplinkKind.EnvironmentChanged, 0, next);
      host.requestFrame(host.getInstanceId());
    };
    if (typeof win.addEventListener === "function") {
      win.addEventListener("resize", pushEnv);
      win.addEventListener("beforeunload", () => host.dispose());
    }
    if (typeof win.matchMedia === "function") {
      const mq = win.matchMedia("(prefers-color-scheme: dark)");
      if (mq && typeof mq.addEventListener === "function") {
        mq.addEventListener("change", pushEnv);
      }
    }
    win.__BASIS_WEB_PREVIEW__ = { eventSource: es, host, bridge };
    return win.__BASIS_WEB_PREVIEW__;
  } catch (err) {
    showBuildErrorOverlay(doc, {
      file: "/__bundle.js",
      line: 1,
      column: 1,
      message: err instanceof Error ? err.message : String(err),
      raw: err instanceof Error ? (err.stack || "") : "",
    });
    return { eventSource: es, host, error: err };
  }
}

if (typeof window !== "undefined" && typeof document !== "undefined") {
  bootWebPreview(window);
}
