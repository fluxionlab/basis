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

if (typeof window !== "undefined" && typeof document !== "undefined") {
  connectLiveReload(window);
}
