import { MAX_SHAPED_TEXT_ID } from "./wire.js";

export const BASIS_FONT_STACK =
  '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Hiragino Sans", "PingFang SC", Roboto, sans-serif';

export function normalizeFontWeight(weight) {
  const w = Number(weight) || 400;
  if (w >= 700) return 700;
  if (w >= 600) return 600;
  if (w >= 500) return 500;
  return 400;
}

export function splitHardNewlines(text) {
  const str = typeof text === "string" ? text : String(text ?? "");
  const segments = [];
  let start = 0;
  let i = 0;
  while (i < str.length) {
    const ch = str.charCodeAt(i);
    let breakLen = 0;
    if (ch === 0x0d && i + 1 < str.length && str.charCodeAt(i + 1) === 0x0a) {
      breakLen = 2;
    } else if (ch === 0x0d || ch === 0x0a || ch === 0x2028 || ch === 0x2029) {
      breakLen = 1;
    }
    if (breakLen > 0) {
      segments.push(str.slice(start, i));
      i += breakLen;
      start = i;
    } else {
      i += 1;
    }
  }
  segments.push(str.slice(start));
  return segments;
}

function makeSegmenters(disableSegmenter = false) {
  let graphemeSeg = null;
  let wordSeg = null;
  if (!disableSegmenter && typeof Intl !== "undefined" && typeof Intl.Segmenter === "function") {
    try {
      graphemeSeg = new Intl.Segmenter(undefined, { granularity: "grapheme" });
      wordSeg = new Intl.Segmenter(undefined, { granularity: "word" });
    } catch {
      graphemeSeg = null;
      wordSeg = null;
    }
  }
  return { graphemeSeg, wordSeg };
}

function splitGraphemes(text, graphemeSeg) {
  if (!text) return [];
  if (graphemeSeg) {
    const out = [];
    for (const part of graphemeSeg.segment(text)) {
      if (part.segment.length > 0) out.push(part.segment);
    }
    return out;
  }
  const out = [];
  let i = 0;
  while (i < text.length) {
    const u = text.charCodeAt(i);
    if (u >= 0xd800 && u <= 0xdbff && i + 1 < text.length) {
      const next = text.charCodeAt(i + 1);
      if (next >= 0xdc00 && next <= 0xdfff) {
        out.push(text.slice(i, i + 2));
        i += 2;
        continue;
      }
    }
    out.push(text[i]);
    i += 1;
  }
  return out;
}

function splitBreakTokens(text, wordSeg, graphemeSeg) {
  if (!text) return [];
  if (wordSeg) {
    const out = [];
    for (const part of wordSeg.segment(text)) {
      if (part.segment.length > 0) out.push(part.segment);
    }
    return out;
  }
  return splitGraphemes(text, graphemeSeg);
}

function isWideCharCode(cp) {
  return (
    (cp >= 0x1100 && cp <= 0x115f) ||
    (cp >= 0x2e80 && cp <= 0x303e) ||
    (cp >= 0x3041 && cp <= 0x33ff) ||
    (cp >= 0x3400 && cp <= 0x4dbf) ||
    (cp >= 0x4e00 && cp <= 0xa4cf) ||
    (cp >= 0xac00 && cp <= 0xd7a3) ||
    (cp >= 0xf900 && cp <= 0xfaff) ||
    (cp >= 0xfe10 && cp <= 0xfe6f) ||
    (cp >= 0xff01 && cp <= 0xff60) ||
    (cp >= 0xffe0 && cp <= 0xffe6) ||
    cp >= 0x1f300
  );
}

function isAllWhitespace(s) {
  return /^\s+$/.test(s);
}

function fallbackMeasureWidth(str, fontSize, fontWeight, graphemeSeg) {
  if (!str) return 0;
  const weightScale = fontWeight >= 700 ? 1.04 : fontWeight >= 600 ? 1.02 : 1.0;
  let total = 0;
  for (const g of splitGraphemes(str, graphemeSeg)) {
    const cp = g.codePointAt(0) ?? 0;
    if (g === " ") {
      total += fontSize * 0.28;
    } else if (isWideCharCode(cp)) {
      total += fontSize * 1.0;
    } else if ("ilIjt.,:;'!".includes(g)) {
      total += fontSize * 0.32;
    } else if ("mwMW@%".includes(g)) {
      total += fontSize * 0.85;
    } else {
      total += fontSize * 0.56;
    }
  }
  return total * weightScale;
}

export function createTextMeasurer(options = {}) {
  const {
    createCanvas,
    doc = typeof document !== "undefined" ? document : null,
    disableSegmenter = false,
  } = options;
  const { graphemeSeg, wordSeg } = makeSegmenters(Boolean(disableSegmenter));
  let ctx = null;
  let usingFallback = false;

  try {
    let canvas = null;
    if (typeof createCanvas === "function") {
      canvas = createCanvas();
    } else if (doc && typeof doc.createElement === "function") {
      canvas = doc.createElement("canvas");
    }
    if (canvas && typeof canvas.getContext === "function") {
      ctx = canvas.getContext("2d");
    }
  } catch {
    ctx = null;
  }
  if (!ctx || typeof ctx.measureText !== "function") {
    usingFallback = true;
  }

  let nextId = 1;
  let lastMetrics = [0, 0, 0, 0];
  let lastLineCount = 1;
  let retireViolations = 0;
  let totalShaped = 0;
  let totalFreed = 0;
  const entries = new Map();
  const freed = new Set();

  function measureRaw(str, fontSize, fontWeight) {
    if (!str) return 0;
    if (!usingFallback && ctx) {
      ctx.font = `${fontWeight} ${fontSize}px ${BASIS_FONT_STACK}`;
      const m = ctx.measureText(str);
      if (m && typeof m.width === "number" && Number.isFinite(m.width)) {
        return Math.max(0, m.width);
      }
    }
    return fallbackMeasureWidth(str, fontSize, fontWeight, graphemeSeg);
  }

  function ellipsizeLine(text, fontSize, fontWeight, maxWidth, hasMaxWidth) {
    const ell = "\u2026";
    if (!hasMaxWidth) {
      return text + ell;
    }
    if (measureRaw(text + ell, fontSize, fontWeight) <= maxWidth) {
      return text + ell;
    }
    const clusters = splitGraphemes(text, graphemeSeg);
    let best = ell;
    let prefix = "";
    for (let i = 0; i < clusters.length; i++) {
      const nextPrefix = prefix + clusters[i];
      const cand = nextPrefix + ell;
      if (measureRaw(cand, fontSize, fontWeight) <= maxWidth) {
        prefix = nextPrefix;
        best = cand;
      } else {
        break;
      }
    }
    return best;
  }

  function wrapParagraph(para, fontSize, fontWeight, hasMaxWidth, maxWidth) {
    if (para.length === 0) return [""];
    if (!hasMaxWidth) return [para];
    if (maxWidth <= 0) {
      return splitGraphemes(para, graphemeSeg);
    }
    if (measureRaw(para, fontSize, fontWeight) <= maxWidth) {
      return [para];
    }
    const tokens = splitBreakTokens(para, wordSeg, graphemeSeg);
    const lines = [];
    let current = "";
    for (const token of tokens) {
      const cand = current + token;
      if (measureRaw(cand, fontSize, fontWeight) <= maxWidth) {
        current = cand;
        continue;
      }
      if (current.length > 0) {
        if (isAllWhitespace(token)) {
          lines.push(current);
          current = "";
          continue;
        }
        lines.push(current.replace(/[ \t]+$/, ""));
        current = "";
        if (isAllWhitespace(token)) {
          continue;
        }
      }
      if (measureRaw(token, fontSize, fontWeight) <= maxWidth) {
        current = token;
      } else {
        // Break oversized token strictly by grapheme cluster (never splits surrogate pairs).
        const clusters = splitGraphemes(token, graphemeSeg);
        let chunk = "";
        for (const g of clusters) {
          if (chunk.length === 0) {
            chunk = g;
          } else if (measureRaw(chunk + g, fontSize, fontWeight) <= maxWidth) {
            chunk += g;
          } else {
            lines.push(chunk);
            chunk = g;
          }
        }
        current = chunk;
      }
    }
    if (current.length > 0 || lines.length === 0) {
      lines.push(current);
    }
    return lines;
  }

  function maybeDelete(id, entry) {
    if (
      !entry.layoutHeld &&
      entry.candidateHeld === 0 &&
      entry.viewHeld === 0 &&
      entry.drawInFlight === 0
    ) {
      entries.delete(id);
      freed.add(id);
      totalFreed += 1;
    }
  }

  function shape(
    text,
    fontSize,
    hasMaxWidthFlag,
    maxWidthVal,
    rawFontWeight = 400,
    textAlign = 0,
    maxLinesVal = 0,
    ellipsisFlag = 0
  ) {
    if (nextId > MAX_SHAPED_TEXT_ID) {
      return 0;
    }
    const id = nextId++;
    const str = typeof text === "string" ? text : String(text ?? "");
    const fSize = Number.isFinite(fontSize) && fontSize > 0 ? fontSize : 14;
    const fWeight = normalizeFontWeight(rawFontWeight);
    const hasMaxWidth = Boolean(hasMaxWidthFlag) && Number.isFinite(maxWidthVal) && maxWidthVal >= 0;
    const maxWidth = hasMaxWidth ? maxWidthVal : Infinity;
    const maxLines = Number.isInteger(maxLinesVal) && maxLinesVal > 0 ? maxLinesVal : 0;
    const ellipsis = Boolean(ellipsisFlag);

    const paragraphs = splitHardNewlines(str);
    let lines = [];
    for (const para of paragraphs) {
      const wrapped = wrapParagraph(para, fSize, fWeight, hasMaxWidth, maxWidth);
      for (const line of wrapped) lines.push(line);
    }
    if (lines.length === 0) lines = [""];

    let truncated = false;
    if (maxLines > 0 && lines.length > maxLines) {
      truncated = true;
      lines = lines.slice(0, maxLines);
      if (ellipsis) {
        const lastIdx = lines.length - 1;
        lines[lastIdx] = ellipsizeLine(lines[lastIdx], fSize, fWeight, maxWidth, hasMaxWidth);
      }
    }

    let maxLineW = 0;
    const lineWidths = new Array(lines.length);
    for (let i = 0; i < lines.length; i++) {
      const lw = measureRaw(lines[i], fSize, fWeight);
      lineWidths[i] = lw;
      if (lw > maxLineW) maxLineW = lw;
    }

    const lineHeight = Math.ceil(fSize * 1.25);
    const ascent = fSize * 0.8;
    const width = str.length === 0 ? 0 : Math.min(maxLineW, hasMaxWidth ? maxWidth : maxLineW);
    const height = lines.length * lineHeight;
    const firstBaseline = ascent;
    const lastBaseline = (lines.length - 1) * lineHeight + ascent;

    const entry = {
      id,
      text: str,
      lines,
      lineWidths,
      lineHeight,
      width,
      height,
      firstBaseline,
      lastBaseline,
      fontSize: fSize,
      fontWeight: fWeight,
      textAlign: textAlign >= 0 && textAlign <= 2 ? textAlign : 0,
      maxLines,
      ellipsis,
      truncated,
      layoutHeld: true,
      candidateHeld: 0,
      viewHeld: 0,
      drawInFlight: 0,
    };

    entries.set(id, entry);
    totalShaped += 1;
    lastMetrics = [width, height, firstBaseline, lastBaseline];
    lastLineCount = lines.length;
    return id;
  }

  function metric(field) {
    return lastMetrics[field] ?? 0;
  }

  function lineCount() {
    return lastLineCount;
  }

  function retire(id) {
    const key = id | 0;
    const entry = entries.get(key);
    if (!entry || !entry.layoutHeld) {
      retireViolations += 1;
      return false;
    }
    entry.layoutHeld = false;
    maybeDelete(key, entry);
    return true;
  }

  function stageCandidate(id) {
    const key = id | 0;
    if (key <= 0 || freed.has(key)) return false;
    const entry = entries.get(key);
    if (!entry) return false;
    entry.candidateHeld += 1;
    return true;
  }

  function cancelCandidate(id) {
    const key = id | 0;
    const entry = entries.get(key);
    if (!entry || entry.candidateHeld <= 0) {
      retireViolations += 1;
      return false;
    }
    entry.candidateHeld -= 1;
    maybeDelete(key, entry);
    return true;
  }

  function endCandidate(id) {
    return cancelCandidate(id);
  }

  function viewAcquire(id) {
    const key = id | 0;
    if (key <= 0 || freed.has(key)) return false;
    const entry = entries.get(key);
    if (!entry) return false;
    entry.viewHeld += 1;
    return true;
  }

  function viewRetire(id) {
    const key = id | 0;
    const entry = entries.get(key);
    if (!entry || entry.viewHeld <= 0) {
      retireViolations += 1;
      return false;
    }
    entry.viewHeld -= 1;
    maybeDelete(key, entry);
    return true;
  }

  function beginDrawFlight(id) {
    const key = id | 0;
    if (key <= 0 || freed.has(key)) return false;
    const entry = entries.get(key);
    if (!entry) return false;
    entry.drawInFlight += 1;
    return true;
  }

  function endDrawFlight(id) {
    const key = id | 0;
    const entry = entries.get(key);
    if (!entry || entry.drawInFlight <= 0) {
      retireViolations += 1;
      return false;
    }
    entry.drawInFlight -= 1;
    maybeDelete(key, entry);
    return true;
  }

  function get(id) {
    return entries.get(id | 0) ?? null;
  }

  function liveCount() {
    return entries.size;
  }

  function getStats() {
    let drawInFlightCount = 0;
    for (const entry of entries.values()) {
      drawInFlightCount += entry.drawInFlight;
    }
    return {
      liveCount: entries.size,
      totalShaped,
      totalFreed,
      retireViolations,
      drawInFlightCount,
      usingFallback,
    };
  }

  function reset() {
    entries.clear();
    freed.clear();
    lastMetrics = [0, 0, 0, 0];
    lastLineCount = 1;
  }

  return {
    shape,
    metric,
    lineCount,
    retire,
    stageCandidate,
    cancelCandidate,
    endCandidate,
    viewAcquire,
    viewRetire,
    beginDrawFlight,
    endDrawFlight,
    get,
    liveCount,
    getStats,
    reset,
  };
}
