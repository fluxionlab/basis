package lab.fluxion.basis.ui;

import java.util.Locale;

/**
 * Pure Java geometry, RGBA, canonical JSON, and little-endian wire utilities
 * shared between the Android UI host and JVM unit tests.
 */
public final class BasisUIGeometry {
    public static final int DOWNLINK_MAGIC = 0x55534142;
    public static final int PROTOCOL_VERSION = 1;
    public static final int HEADER_BYTES = 32;
    public static final int FLAG_FULL_SYNC = 1;

    public static final int ROOT_SHOWCASE = 0;
    public static final int ROOT_LIST_EDITOR_GOLDEN = 1;
    public static final int ROOT_LIST_EDITOR_SCALE_50K = 2;
    public static final int ROOT_NAV_CANVAS_GOLDEN = 3;
    public static final int ROOT_ENDURANCE_COMPOSITE = 4;

    public static final int VIEW_COLUMN = 1;
    public static final int VIEW_ROW = 2;
    public static final int VIEW_STACK = 3;
    public static final int VIEW_BOX = 4;
    public static final int VIEW_TEXT = 5;
    public static final int VIEW_BUTTON = 6;
    public static final int VIEW_IMAGE = 7;
    public static final int VIEW_SCROLL_VIEW = 8;
    public static final int VIEW_TEXT_FIELD = 9;
    public static final int VIEW_MULTILINE_TEXT_FIELD = 10;
    public static final int VIEW_NAVIGATION_STACK = 11;
    public static final int VIEW_BOTTOM_SHEET = 12;
    public static final int VIEW_CANVAS_VIEW = 13;

    public static final int A11Y_NONE = 0;
    public static final int A11Y_GROUP = 1;
    public static final int A11Y_TEXT = 2;
    public static final int A11Y_BUTTON = 3;
    public static final int A11Y_IMAGE = 4;
    public static final int A11Y_HEADER = 5;
    public static final int A11Y_TEXT_FIELD = 6;
    public static final int A11Y_SCROLL_AREA = 7;
    public static final int A11Y_CANVAS = 8;
    public static final int A11Y_ADJUSTABLE = 9;
    public static final int A11Y_SHEET = 10;

    public static final int AUTOFILL_NONE = 0;
    public static final int AUTOFILL_ONE_TIME_CODE = 1;

    public static final int BOX_STYLE_FLAG_POINTER_EVENTS = 1;
    public static final int BOX_STYLE_FLAGS_VALID_MASK = 1;

    public static final int SCROLL_FLAG_APPLY_OFFSET_CORRECTION = 1;
    public static final int SCROLL_FLAG_HORIZONTAL_ENABLED = 2;
    public static final int SCROLL_FLAG_VERTICAL_ENABLED = 4;

    public static final int SCROLL_EVENT_FLAG_DRAGGING = 1;
    public static final int SCROLL_EVENT_FLAG_DECELERATING = 2;

    public static final int TEXT_INPUT_FLAG_FOCUSED = 1;
    public static final int TEXT_INPUT_FLAG_MULTILINE = 2;
    public static final int TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION = 4;
    public static final int TEXT_INPUT_FLAG_EDITABLE = 8;

    public static final double MAX_FONT_SCALE = 8.0;

    public static final int NAV_FLAG_MODAL_A11Y_ISOLATE = 1;
    public static final int NAV_FLAG_RESTORE_FOCUS = 2;
    public static final int NAV_FLAG_SHEET_OPEN = 4;

    public static final int CANVAS_FLAG_FULL_REDRAW = 1;

    public static final int CANVAS_A11Y_ACTION_ACTIVATE = 1;
    public static final int CANVAS_A11Y_ACTION_INCREMENT = 2;
    public static final int CANVAS_A11Y_ACTION_DECREMENT = 4;
    public static final int CANVAS_A11Y_ACTION_DELETE = 8;

    public static final int CANVAS_ACTION_ACTIVATE = 1;
    public static final int CANVAS_ACTION_INCREMENT = 2;
    public static final int CANVAS_ACTION_DECREMENT = 3;
    public static final int CANVAS_ACTION_DELETE = 4;

    public static final int NAV_TX_START = 1;
    public static final int NAV_TX_PROGRESS = 2;
    public static final int NAV_TX_CANCEL = 3;
    public static final int NAV_TX_COMMIT = 4;

    public static final int CANVAS_POINTER_DOWN = 1;
    public static final int CANVAS_POINTER_MOVE = 2;
    public static final int CANVAS_POINTER_UP = 3;
    public static final int CANVAS_POINTER_CANCEL = 4;

    public static final int CANVAS_ARBITRATION_CONSUMED = 1;
    public static final int CANVAS_ARBITRATION_CAPTURED = 2;
    public static final int CANVAS_ARBITRATION_PREVENT_PARENT = 4;

    public static final int HAPTIC_NONE = 0;
    public static final int HAPTIC_LIGHT = 1;
    public static final int HAPTIC_MEDIUM = 2;
    public static final int HAPTIC_HEAVY = 3;
    public static final int HAPTIC_SELECTION = 4;
    public static final int HAPTIC_SUCCESS = 5;
    public static final int HAPTIC_WARNING = 6;
    public static final int HAPTIC_ERROR = 7;

    public static final int LOCUS_WIRE_FLAG_PIXEL_SNAPPED = 1;

    public static final int LOCUS_OP_PUSH_TRANSFORM = 1;
    public static final int LOCUS_OP_POP_TRANSFORM = 2;
    public static final int LOCUS_OP_PUSH_CLIP_RECT = 3;
    public static final int LOCUS_OP_PUSH_CLIP_ROUNDED_RECT = 4;
    public static final int LOCUS_OP_PUSH_CLIP_PATH = 5;
    public static final int LOCUS_OP_POP_CLIP = 6;
    public static final int LOCUS_OP_PUSH_OPACITY_LAYER = 7;
    public static final int LOCUS_OP_POP_OPACITY_LAYER = 8;
    public static final int LOCUS_OP_DRAW_RECT_FILL = 9;
    public static final int LOCUS_OP_DRAW_RECT_STROKE = 10;
    public static final int LOCUS_OP_DRAW_ROUNDED_RECT_FILL = 11;
    public static final int LOCUS_OP_DRAW_ROUNDED_RECT_STROKE = 12;
    public static final int LOCUS_OP_DRAW_BOX_SHADOW = 13;
    public static final int LOCUS_OP_DRAW_PATH_FILL = 14;
    public static final int LOCUS_OP_DRAW_PATH_STROKE = 15;
    public static final int LOCUS_OP_DRAW_TEXT_RUN = 16;
    public static final int LOCUS_OP_DRAW_IMAGE = 17;

    public static final int OP_CREATE_VIEW = 1;
    public static final int OP_INSERT_CHILD = 2;
    public static final int OP_REMOVE_CHILD = 3;
    public static final int OP_REORDER_CHILDREN = 4;
    public static final int OP_SET_LAYOUT_FRAME = 5;
    public static final int OP_SET_BOX_STYLE = 6;
    public static final int OP_SET_SHAPED_TEXT = 7;
    public static final int OP_SET_IMAGE = 8;
    public static final int OP_DESTROY_VIEW = 9;
    public static final int OP_SET_SCROLL_PROPS = 10;
    public static final int OP_SET_TEXT_INPUT_PROPS = 11;
    public static final int OP_SET_NAV_OVERLAY_PROPS = 12;
    public static final int OP_SET_CANVAS_FRAME = 13;
    public static final int OP_SET_CANVAS_A11Y_NODES = 14;
    public static final int OP_TRIGGER_HAPTIC = 15;

    public static final int UPLINK_PRESS = 1;
    public static final int UPLINK_POINTER_DOWN = 2;
    public static final int UPLINK_POINTER_UP = 3;
    public static final int UPLINK_POINTER_CANCEL = 4;
    public static final int UPLINK_IMAGE_LOADED = 5;
    public static final int UPLINK_IMAGE_FAILED = 6;
    public static final int UPLINK_ENVIRONMENT_CHANGED = 7;
    public static final int UPLINK_SCROLL_CHANGED = 8;
    public static final int UPLINK_TEXT_INPUT_SNAPSHOT = 9;
    public static final int UPLINK_TEXT_INPUT_FOCUS = 10;
    public static final int UPLINK_NAV_TRANSACTION = 11;
    public static final int UPLINK_CANVAS_A11Y_ACTION = 12;
    public static final int UPLINK_CANVAS_BACKING_LOST = 13;

    public static final int STAT_LAYOUT_SOLVES = 0;
    public static final int STAT_TEXT_MEASURES = 1;
    public static final int STAT_LAYOUT_CACHE_HITS = 2;
    public static final int STAT_SUBMITTED_FRAMES = 3;
    public static final int STAT_REJECTED_FRAMES = 4;
    public static final int STAT_EMITTED_OPS = 5;
    public static final int STAT_EMITTED_BYTES = 6;
    public static final int STAT_LAST_FRAME_OPS = 7;
    public static final int STAT_LAST_FRAME_LAYOUT_SOLVES = 8;
    public static final int STAT_LAST_FRAME_TEXT_MEASURES = 9;
    public static final int STAT_STALE_IMAGE_EVENTS_IGNORED = 10;
    public static final int STAT_RECONNECT_COUNT = 11;
    public static final int STAT_ACTIVE_VIEWS = 12;
    public static final int STAT_ACTIVE_CALLBACKS = 13;
    public static final int STAT_HOST_GEN = 14;
    public static final int STAT_CONFIRMED_BASE_SEQ = 15;
    public static final int STAT_IS_CLEAN = 16;
    public static final int STAT_ACTIVE_SCOPES = 17;
    public static final int STAT_ACTIVE_LAYOUT_NODES = 18;
    public static final int STAT_VL_MOUNTED_ROWS = 19;
    public static final int STAT_VL_PINNED_ROWS = 20;
    public static final int STAT_VL_DEPARTING_ROWS = 21;
    public static final int STAT_PEAK_VL_MOUNTED_ROWS = 22;
    public static final int STAT_PEAK_VL_LAYOUT_NODES = 23;
    public static final int STAT_STALE_TEXT_WRITES_IGNORED = 24;
    public static final int STAT_IS_STRICTLY_CLEAN = 25;
    public static final int STAT_ACTIVE_CANVASES = 26;
    public static final int STAT_ACTIVE_NAV_OVERLAYS = 27;

    private BasisUIGeometry() {}

    /** Converts protocol 0xRRGGBBAA into Android 0xAARRGGBB. */
    public static int rgbaToArgb(int rgba) {
        return ((rgba & 0xFF) << 24) | ((rgba >>> 8) & 0x00FFFFFF);
    }

    /** Converts Android 0xAARRGGBB into protocol 0xRRGGBBAA. */
    public static int argbToRgba(int argb) {
        return ((argb & 0x00FFFFFF) << 8) | ((argb >>> 24) & 0xFF);
    }

    public static int snapPixels(double logical, double scale) {
        if (!Double.isFinite(logical) || !Double.isFinite(scale) || scale <= 0.0) {
            return 0;
        }
        return (int) Math.round(logical * scale);
    }

    public static double pixelToLogical(int px, double scale) {
        if (!Double.isFinite(scale) || scale <= 0.0) {
            return 0.0;
        }
        return ((double) px) / scale;
    }

    public static double sanitizeNonNegDouble(double value) {
        return (Double.isFinite(value) && value > 0.0) ? value : 0.0;
    }

    public static int clampInt(int value, int lo, int hi) {
        if (value < lo) {
            return lo;
        }
        if (value > hi) {
            return hi;
        }
        return value;
    }

    public static double clampUnitProgress(double progress) {
        if (!Double.isFinite(progress) || progress <= 0.0) {
            return 0.0;
        }
        if (progress >= 1.0) {
            return 1.0;
        }
        return progress;
    }

    public static int clampByte(double component) {
        if (!Double.isFinite(component) || component <= 0.0) {
            return 0;
        }
        if (component >= 1.0) {
            return 255;
        }
        long v = Math.round(component * 255.0);
        if (v < 0L) {
            return 0;
        }
        if (v > 255L) {
            return 255;
        }
        return (int) v;
    }

    public static int locusColorToArgb(double r, double g, double b, double a) {
        return (clampByte(a) << 24)
                | (clampByte(r) << 16)
                | (clampByte(g) << 8)
                | clampByte(b);
    }

    public static double clampFontScale(double fontScale) {
        if (!Double.isFinite(fontScale) || fontScale <= 0.0) {
            return 1.0;
        }
        if (fontScale > MAX_FONT_SCALE) {
            return MAX_FONT_SCALE;
        }
        return fontScale;
    }

    /** Deterministic text metric formula matching VirtualMobileHost, C11, and iOS. */
    public static double[] deterministicMeasure(
            int utf16Len, double fontSize, boolean hasMaxWidth, double maxWidth) {
        int safeLen = Math.max(0, utf16Len);
        double rawW = (double) safeLen * fontSize * 0.5;
        double lineH = fontSize * 1.25;
        double w = rawW;
        int lines = 1;
        if (hasMaxWidth && maxWidth > 0.0 && rawW > maxWidth) {
            int n = (int) Math.ceil(rawW / maxWidth);
            if (n < 1) {
                n = 1;
            }
            w = maxWidth;
            lines = n;
        }
        double h = lineH * (double) lines;
        double firstBaseline = fontSize;
        double lastBaseline = fontSize + lineH * (double) (lines - 1);
        return new double[] { w, h, firstBaseline, lastBaseline, (double) lines };
    }

    /** Formats a double to fixed 2 decimals matching C11 llround(v * 100.0). */
    public static void appendFixed2(StringBuilder out, double value) {
        double safe = Double.isFinite(value) ? value : 0.0;
        long scaled = (safe >= 0.0) ? Math.round(safe * 100.0) : -Math.round((-safe) * 100.0);
        boolean neg = scaled < 0L;
        long absVal = neg ? -scaled : scaled;
        long whole = absVal / 100L;
        long frac = absVal % 100L;
        if (neg) {
            out.append('-');
        }
        out.append(whole).append('.');
        if (frac < 10L) {
            out.append('0');
        }
        out.append(frac);
    }

    public static String formatFixed2(double value) {
        StringBuilder sb = new StringBuilder(16);
        appendFixed2(sb, value);
        return sb.toString();
    }

    public static void appendRgbaHex(StringBuilder out, int rgba) {
        out.append(String.format(Locale.ROOT, "\"#%08x\"", rgba));
    }

    public static void appendJsonString(StringBuilder out, String s) {
        out.append('"');
        if (s != null) {
            for (int i = 0; i < s.length(); i++) {
                char c = s.charAt(i);
                switch (c) {
                    case '"':
                        out.append("\\\"");
                        break;
                    case '\\':
                        out.append("\\\\");
                        break;
                    case '\n':
                        out.append("\\n");
                        break;
                    case '\r':
                        out.append("\\r");
                        break;
                    case '\t':
                        out.append("\\t");
                        break;
                    default:
                        if (c < 0x20) {
                            out.append(String.format(Locale.ROOT, "\\u%04x", (int) c));
                        } else {
                            out.append(c);
                        }
                        break;
                }
            }
        }
        out.append('"');
    }

    public static String viewKindName(int kind) {
        switch (kind) {
            case VIEW_COLUMN:
                return "Column";
            case VIEW_ROW:
                return "Row";
            case VIEW_STACK:
                return "Stack";
            case VIEW_BOX:
                return "Box";
            case VIEW_TEXT:
                return "Text";
            case VIEW_BUTTON:
                return "Button";
            case VIEW_IMAGE:
                return "Image";
            case VIEW_SCROLL_VIEW:
                return "ScrollView";
            case VIEW_TEXT_FIELD:
                return "TextField";
            case VIEW_MULTILINE_TEXT_FIELD:
                return "MultilineTextField";
            case VIEW_NAVIGATION_STACK:
                return "NavigationStack";
            case VIEW_BOTTOM_SHEET:
                return "BottomSheet";
            case VIEW_CANVAS_VIEW:
                return "CanvasView";
            default:
                return "Unknown";
        }
    }

    public static String a11yRoleName(int role) {
        switch (role) {
            case A11Y_NONE:
                return "None";
            case A11Y_GROUP:
                return "Group";
            case A11Y_TEXT:
                return "Text";
            case A11Y_BUTTON:
                return "Button";
            case A11Y_IMAGE:
                return "Image";
            case A11Y_HEADER:
                return "Header";
            case A11Y_TEXT_FIELD:
                return "TextField";
            case A11Y_SCROLL_AREA:
                return "ScrollArea";
            case A11Y_CANVAS:
                return "Canvas";
            case A11Y_ADJUSTABLE:
                return "Adjustable";
            case A11Y_SHEET:
                return "Sheet";
            default:
                return "None";
        }
    }

    public static String hapticKindName(int kind) {
        switch (kind) {
            case HAPTIC_LIGHT:
                return "Light";
            case HAPTIC_MEDIUM:
                return "Medium";
            case HAPTIC_HEAVY:
                return "Heavy";
            case HAPTIC_SELECTION:
                return "Selection";
            case HAPTIC_SUCCESS:
                return "Success";
            case HAPTIC_WARNING:
                return "Warning";
            case HAPTIC_ERROR:
                return "Error";
            case HAPTIC_NONE:
            default:
                return "None";
        }
    }

    public static String autofillKindName(int kind) {
        if (kind == AUTOFILL_ONE_TIME_CODE) {
            return "OneTimeCode";
        }
        return "None";
    }

    public static int readU16LE(byte[] buf, int off) {
        return (buf[off] & 0xFF) | ((buf[off + 1] & 0xFF) << 8);
    }

    public static int readI32LE(byte[] buf, int off) {
        return (buf[off] & 0xFF)
                | ((buf[off + 1] & 0xFF) << 8)
                | ((buf[off + 2] & 0xFF) << 16)
                | ((buf[off + 3] & 0xFF) << 24);
    }

    public static double readF64LE(byte[] buf, int off) {
        long lo = readI32LE(buf, off) & 0xFFFFFFFFL;
        long hi = readI32LE(buf, off + 4) & 0xFFFFFFFFL;
        return Double.longBitsToDouble(lo | (hi << 32));
    }

    public static String readUtf16LE(byte[] buf, int off, int units) {
        if (units <= 0) {
            return "";
        }
        char[] chars = new char[units];
        for (int i = 0; i < units; i++) {
            chars[i] = (char) readU16LE(buf, off + i * 2);
        }
        return new String(chars);
    }

    public static void putU16LE(byte[] buf, int off, int v) {
        buf[off] = (byte) (v & 0xFF);
        buf[off + 1] = (byte) ((v >>> 8) & 0xFF);
    }

    public static void putI32LE(byte[] buf, int off, int v) {
        buf[off] = (byte) (v & 0xFF);
        buf[off + 1] = (byte) ((v >>> 8) & 0xFF);
        buf[off + 2] = (byte) ((v >>> 16) & 0xFF);
        buf[off + 3] = (byte) ((v >>> 24) & 0xFF);
    }

    public static void putF64LE(byte[] buf, int off, double v) {
        long bits = Double.doubleToRawLongBits(v);
        putI32LE(buf, off, (int) (bits & 0xFFFFFFFFL));
        putI32LE(buf, off + 4, (int) ((bits >>> 32) & 0xFFFFFFFFL));
    }

    public static int align8(int n) {
        return (n + 7) & ~7;
    }
}
