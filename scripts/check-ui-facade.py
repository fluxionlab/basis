#!/usr/bin/env python3
"""Structural facade gate for basis v2 (`D-02`, `K-1`, `R-01`, `R-02`).

Authoritative population:
  - src/pkg.generated.mbti (root facade: strictly `version()` only)
  - src/app/pkg.generated.mbti (Phase 1 app facade: exact 8 business roots, 0 drift)
  - src/ui/pkg.generated.mbti (Phase 2 UI facade: exact 17 builders, 33 types, whitelisted methods, 0 leaks, unknown-as-failure)
  - src/ui_demos/ business blueprints & README.mbt.md @ui code blocks (0 non-comment `ignore(`)

Usage:
  python3 scripts/check-ui-facade.py
  python3 scripts/check-ui-facade.py --self-test-mutations
"""
from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
import re
import sys
import tempfile


ROOT_ALLOWED_VALUES = {"version"}

APP_REQUIRED_ROOTS = {
    "adaptive",
    "article",
    "canvas",
    "counter",
    "document",
    "editor",
    "pairs",
    "windowed",
}
APP_ALLOWED_VALUES = APP_REQUIRED_ROOTS | {"column", "mount"}
APP_ALLOWED_TYPES = {
    "App",
    "Column",
    "Editing",
    "EditorEvent",
    "EditorItem",
    "Event",
    "Memory",
    "MemoryEditor",
    "MemoryView",
    "RichTitle",
    "TitleRun",
}

UI_ALLOWED_VALUES = {
    "bottom_sheet",
    "box",
    "button",
    "canvas_view",
    "column",
    "image",
    "image_reactive",
    "modal_dialog",
    "multiline_text_field",
    "navigation_stack",
    "offstage",
    "pressable",
    "row",
    "scroll_view",
    "stack",
    "static_button",
    "static_text",
    "text",
    "text_field",
    "virtual_list",
}

UI_BUILDER_TYPES = {
    "BottomSheetBuilder",
    "ButtonBuilder",
    "CanvasViewBuilder",
    "ContainerBuilder",
    "ImageBuilder",
    "ModalDialogBuilder",
    "NavStackBuilder",
    "PressableBuilder",
    "ScrollViewBuilder",
    "TextBuilder",
    "TextFieldBuilder",
    "VirtualListBuilder",
}

UI_ALLOWED_TYPES = UI_BUILDER_TYPES | {
    "BottomSheetController",
    "CanvasController",
    "CanvasPointerContext",
    "CanvasPointerKind",
    "CanvasPrepareContext",
    "CanvasStats",
    "Color",
    "FontWeight",
    "FourPartyTextPool",
    "ImageData",
    "ImageHandle",
    "ModalDialogController",
    "NavController",
    "NavOverlayStats",
    "PointerEvent",
    "PointerKind",
    "RowItemCtx",
    "SafeAreaInsets",
    "ScrollEvent",
    "TextAlign",
    "TextInputState",
    "UiApp",
    "UiStats",
    "ViewCtx",
    "ViewHandle",
    "VirtualListStats",
    "VirtualMobileHost",
    "VirtualView",
}

UI_ENUM_TYPES = {
    "CanvasPointerKind",
    "FontWeight",
    "ImageData",
    "PointerKind",
    "TextAlign",
}

UI_PUBLIC_FIELD_STRUCTS = {
    "CanvasStats",
    "NavOverlayStats",
    "TextInputState",
    "UiStats",
    "VirtualListStats",
    "VirtualView",
}

UI_OPAQUE_STRUCTS = UI_ALLOWED_TYPES - UI_ENUM_TYPES - UI_PUBLIC_FIELD_STRUCTS
UI_REQUIRED_PRIVATE_MARKER_STRUCTS = UI_OPAQUE_STRUCTS | {"VirtualView"}

UI_ALLOWED_IMPLS = {
    "pub impl @text.TextMeasurer for FourPartyTextPool",
}

UI_ALLOWED_METHODS: dict[str, set[str]] = {
    "BottomSheetBuilder": {
        "a11y",
        "background",
        "bind_background",
        "bind_style",
        "handle",
        "mount",
        "on_dismiss",
        "on_transaction_cancel",
        "on_transaction_commit",
        "position",
        "style",
        "test_id",
    },
    "BottomSheetController": {
        "active_transaction_id",
        "depth",
        "dismiss",
        "is_mounted",
        "is_open",
        "new",
        "open",
        "pop",
        "pop_to_root",
        "push",
        "replace_top",
        "stats",
        "top_key",
        "transition_progress",
        "view_handle",
    },
    "ButtonBuilder": {
        "a11y",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_border",
        "bind_disabled",
        "bind_font_weight",
        "bind_opacity",
        "bind_style",
        "bind_text_color",
        "border",
        "corner_radius",
        "disabled",
        "ellipsis",
        "font_size",
        "font_weight",
        "handle",
        "hit_slop",
        "hit_slop_edges",
        "max_lines",
        "mount",
        "on_pointer",
        "on_press",
        "opacity",
        "position",
        "pressed_opacity",
        "style",
        "test_id",
        "text_align",
        "text_color",
        "text_style",
    },
    "CanvasController": {
        "is_mounted",
        "mark_dirty",
        "new",
        "request_full_redraw",
        "router",
        "scene",
        "set_a11y_nodes",
        "stats",
        "view_handle",
    },
    "CanvasPointerContext": {
        "allow_parent_scroll",
        "captured_node",
        "consume",
        "dispatch",
        "kind",
        "mark_dirty",
        "pointer_id",
        "prevent_parent_scroll",
        "release_pointer_capture",
        "router",
        "scene",
        "set_a11y_nodes",
        "set_pointer_capture",
        "x",
        "y",
    },
    "CanvasPointerKind": {
        "from_code",
        "to_code",
    },
    "CanvasPrepareContext": {
        "attach_shared_layout_text",
        "clear_node_text",
        "font_scale",
        "is_full_redraw",
        "is_reconnect_resync",
        "logical_height",
        "logical_width",
        "measure_and_attach_text",
        "router",
        "scale",
        "scene",
        "set_a11y_nodes",
    },
    "CanvasStats": set(),
    "CanvasViewBuilder": {
        "a11y",
        "a11y_nodes",
        "background",
        "bind_a11y_label",
        "bind_a11y_nodes",
        "bind_background",
        "bind_border",
        "bind_opacity",
        "bind_style",
        "border",
        "controller",
        "corner_radius",
        "handle",
        "mount",
        "on_a11y_action",
        "on_pointer",
        "on_prepare",
        "opacity",
        "position",
        "setup",
        "style",
        "test_id",
    },
    "Color": {
        "black",
        "from_rgba_u32",
        "rgb",
        "rgba",
        "to_rgba_u32",
        "transparent",
        "white",
    },
    "ContainerBuilder": {
        "a11y",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_border",
        "bind_hidden",
        "bind_opacity",
        "bind_style",
        "blocks_pointer_events",
        "border",
        "children",
        "clips_to_bounds",
        "corner_radius",
        "handle",
        "hidden",
        "mount",
        "on_pointer",
        "opacity",
        "position",
        "style",
        "test_id",
    },
    "FontWeight": {
        "from_code",
        "to_code",
    },
    "FourPartyTextPool": {
        "active_count",
        "begin_draw_flight",
        "cancel_candidate",
        "ellipsis_of",
        "end_candidate",
        "end_draw_flight",
        "font_family_of",
        "font_size_of",
        "font_weight_of",
        "is_clean",
        "is_live",
        "layout_release_count",
        "max_lines_of",
        "measure",
        "measure_count",
        "new",
        "physical_free_count",
        "premature_release_count",
        "release",
        "stage_candidate",
        "text_align_of",
        "text_of",
        "view_acquire",
        "view_retire",
        "violation_count",
    },
    "ImageBuilder": {
        "a11y",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_opacity",
        "bind_style",
        "bind_tint",
        "corner_radius",
        "handle",
        "mount",
        "on_failed",
        "on_loaded",
        "opacity",
        "position",
        "style",
        "test_id",
        "tint",
    },
    "ImageData": set(),
    "ImageHandle": {
        "image_id",
        "invalid",
        "is_valid",
        "locus_image_id",
        "uri",
    },
    "ModalDialogBuilder": {
        "a11y",
        "background",
        "bind_background",
        "bind_style",
        "handle",
        "mount",
        "on_dismiss",
        "on_transaction_cancel",
        "on_transaction_commit",
        "style",
        "test_id",
    },
    "ModalDialogController": {
        "dismiss",
        "is_mounted",
        "is_open",
        "new",
        "present",
        "stats",
        "top_key",
        "view_handle",
    },
    "NavController": {
        "active_transaction_id",
        "can_pop",
        "contains_key",
        "depth",
        "is_mounted",
        "new",
        "pop",
        "pop_to_root",
        "pop_until",
        "push",
        "replace_top",
        "stats",
        "top_key",
        "transition_progress",
        "view_handle",
    },
    "NavOverlayStats": set(),
    "NavStackBuilder": {
        "a11y",
        "background",
        "bind_background",
        "bind_style",
        "handle",
        "mount",
        "on_transaction_cancel",
        "on_transaction_commit",
        "position",
        "style",
        "test_id",
    },
    "PointerEvent": {
        "kind",
        "new",
        "x",
        "y",
    },
    "PointerKind": set(),
    "PressableBuilder": {
        "a11y",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_border",
        "bind_disabled",
        "bind_hidden",
        "bind_opacity",
        "bind_style",
        "border",
        "children",
        "clips_to_bounds",
        "corner_radius",
        "disabled",
        "handle",
        "hidden",
        "hit_slop",
        "hit_slop_edges",
        "mount",
        "on_pointer",
        "on_press",
        "on_press_state",
        "opacity",
        "position",
        "pressed_opacity",
        "style",
        "test_id",
    },
    "RowItemCtx": {
        "index",
        "item",
        "key",
        "peek_index",
        "peek_item",
    },
    "SafeAreaInsets": {
        "bottom",
        "left",
        "new",
        "right",
        "top",
        "zero",
    },
    "ScrollEvent": {
        "decelerating",
        "dragging",
        "new",
        "offset_x",
        "offset_y",
        "viewport_h",
        "viewport_w",
    },
    "ScrollViewBuilder": {
        "a11y",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_border",
        "bind_opacity",
        "bind_style",
        "border",
        "children",
        "corner_radius",
        "handle",
        "horizontal",
        "mount",
        "on_pointer",
        "on_scroll",
        "opacity",
        "position",
        "style",
        "test_id",
        "vertical",
    },
    "TextAlign": {
        "from_code",
        "to_code",
    },
    "TextBuilder": {
        "a11y",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_color",
        "bind_font_weight",
        "bind_opacity",
        "bind_style",
        "color",
        "ellipsis",
        "font_size",
        "font_weight",
        "handle",
        "max_lines",
        "mount",
        "opacity",
        "position",
        "style",
        "test_id",
        "text_align",
        "text_style",
    },
    "TextFieldBuilder": {
        "a11y",
        "autocorrect",
        "autofill",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_border",
        "bind_color",
        "bind_opacity",
        "bind_placeholder",
        "bind_style",
        "bind_value",
        "border",
        "color",
        "corner_radius",
        "editable",
        "font_size",
        "handle",
        "keyboard_type",
        "mount",
        "on_change",
        "on_focus",
        "on_pointer",
        "on_state_change",
        "on_submit",
        "opacity",
        "placeholder",
        "position",
        "return_key_type",
        "secure",
        "style",
        "test_id",
        "value",
    },
    "TextInputState": {
        "is_composing",
    },
    "UiApp": {
        "active_callback_slot_count",
        "active_canvas_count",
        "active_nav_overlay_count",
        "active_registered_image_count",
        "active_view_count",
        "active_virtual_list_departing_rows",
        "active_virtual_list_mounted_rows",
        "active_virtual_list_pinned_rows",
        "canvas_pointer",
        "canvas_stats",
        "confirmed_base_seq",
        "dispose",
        "enqueue_event",
        "enqueue_event_bytes",
        "flush",
        "focus_text_input",
        "font_scale",
        "host_gen",
        "is_clean",
        "is_strictly_clean",
        "keyboard_inset",
        "layout_diagnostics",
        "mount",
        "nav_overlay_stats",
        "peak_virtual_list_layout_nodes",
        "peak_virtual_list_mounted_rows",
        "reconnect",
        "register_image",
        "register_png_image",
        "register_rgba8_image",
        "reorder_children",
        "request_frame",
        "runtime_diagnostics",
        "scroll_to",
        "set_text_input_value",
        "set_wake_handler",
        "stale_text_writes_ignored",
        "stats",
        "text_input_state",
        "unregister_image",
        "virtual_list_stats",
    },
    "UiStats": set(),
    "ViewCtx": {
        "atom",
        "component",
        "computed",
        "dark_mode",
        "dismiss_keyboard",
        "focus_text_input",
        "font_scale",
        "for_each",
        "keyboard_inset",
        "mount_dynamic",
        "mount_keyed",
        "register_image",
        "register_png_image",
        "register_rgba8_image",
        "reorder_children",
        "request_frame",
        "runtime",
        "safe_area",
        "scale_factor",
        "scheduler",
        "scope",
        "trigger_haptic",
        "unregister_image",
        "viewport_height",
        "viewport_width",
    },
    "ViewHandle": {
        "from_id",
        "invalid",
        "is_valid",
        "view_id",
    },
    "VirtualListBuilder": {
        "a11y",
        "background",
        "bind_a11y_label",
        "bind_background",
        "bind_border",
        "bind_opacity",
        "bind_style",
        "border",
        "corner_radius",
        "fill_width",
        "handle",
        "horizontal",
        "mount",
        "on_pointer",
        "on_scroll",
        "opacity",
        "position",
        "style",
        "test_id",
    },
    "VirtualListStats": set(),
    "VirtualMobileHost": {
        "accepted_frames",
        "active_registered_image_count",
        "active_view_count",
        "canvas_diff_against_full_redraw",
        "destroy",
        "encode_canvas_a11y_action",
        "encode_canvas_backing_lost",
        "encode_environment",
        "encode_image_failed",
        "encode_image_loaded",
        "encode_nav_transaction",
        "encode_pointer",
        "encode_press",
        "encode_scroll",
        "encode_text_input_focus",
        "encode_text_input_snapshot",
        "encode_text_input_submit",
        "find_by_a11y_label",
        "find_by_test_id",
        "haptic_log",
        "host_gen",
        "last_haptic_seq",
        "last_ops",
        "last_seq",
        "new",
        "reject_next_frame",
        "rejected_frames",
        "root_children",
        "submit",
        "text_pool",
        "tick",
        "view",
    },
    "VirtualView": {
        "canvas_pixel_size",
        "sample_canvas_rgba",
    },
}

FORBIDDEN_UI_SYMBOLS = {
    "SoftwareCanvasBacking",
    "render_canvas_full_reference",
    "showcase_card_root",
    "list_editor_golden_root",
    "list_editor_scale_50k_root",
    "nav_canvas_golden_root",
    "ListEditorItem",
    "NavCanvasCardItem",
    "dispatch_event_bytes",
    "canvas_pointer_raw",
    "capture_view_snapshots",
}


class FacadeValidationError(Exception):
    def __init__(
        self,
        message: str,
        *,
        leaked: int = 0,
        unknown: int = 0,
        ignore_hits: int = 0,
    ) -> None:
        super().__init__(message)
        self.leaked = leaked
        self.unknown = unknown
        self.ignore_hits = ignore_hits


@dataclass
class ParsedMbti:
    values: dict[str, str] = field(default_factory=dict)
    types: set[str] = field(default_factory=set)
    type_kinds: dict[str, str] = field(default_factory=dict)
    methods: dict[tuple[str, str], str] = field(default_factory=dict)
    impls: set[str] = field(default_factory=set)
    struct_fields: list[tuple[str, str]] = field(default_factory=list)
    enum_variants: list[tuple[str, str]] = field(default_factory=list)
    opaque_markers: set[str] = field(default_factory=set)
    unknown_lines: list[str] = field(default_factory=list)


def parse_mbti(text: str) -> ParsedMbti:
    parsed = ParsedMbti()
    in_import = False
    current_type: str | None = None
    current_kind: str | None = None
    for raw in text.splitlines():
        s = raw.strip()
        if current_type is not None:
            if s == "}":
                current_type = None
                current_kind = None
            elif s == "// private fields":
                parsed.opaque_markers.add(current_type)
            elif not s or s.startswith("//"):
                pass
            elif current_kind == "enum":
                parsed.enum_variants.append((current_type, s))
            else:
                parsed.struct_fields.append((current_type, s))
            continue
        if not s or s.startswith("//"):
            continue
        if s.startswith("package "):
            continue
        if s.startswith("import {") or s.startswith("import("):
            if not (s.endswith("}") or s.endswith(")")):
                in_import = True
            continue
        if in_import:
            if s in ("}", ")"):
                in_import = False
            continue
        if raw.startswith("#"):
            continue
        m_type = re.match(
            r"^pub(?:\(all\))?\s+(struct|enum)\s+([A-Za-z0-9_]+)\b", raw
        )
        if m_type:
            tkind = m_type.group(1)
            tname = m_type.group(2)
            parsed.types.add(tname)
            parsed.type_kinds[tname] = tkind
            if raw.rstrip().endswith("{"):
                current_type = tname
                current_kind = tkind
            continue
        if raw.startswith("pub impl "):
            parsed.impls.add(s)
            continue
        m_meth = re.match(
            r"^pub fn(?:\[[^\]]+\])?\s+([A-Za-z0-9_]+)::([A-Za-z0-9_]+)\b", raw
        )
        if m_meth:
            parsed.methods[(m_meth.group(1), m_meth.group(2))] = s
            continue
        m_val = re.match(r"^pub fn(?:\[[^\]]+\])?\s+([A-Za-z0-9_]+)\b", raw)
        if m_val:
            parsed.values[m_val.group(1)] = s
            continue
        parsed.unknown_lines.append(s)
    return parsed


def is_forbidden_symbol(name: str) -> bool:
    low = name.lower()
    if name in FORBIDDEN_UI_SYMBOLS:
        return True
    if name.startswith("Golden") or name.startswith("NavCanvasGolden"):
        return True
    if "golden" in low or "fixture" in low or "debug_hook" in low:
        return True
    if name.endswith("_raw"):
        return True
    return False


def strip_comments_and_strings(line: str) -> str:
    """Strip // comments, #| multiline strings, char literals, and string bodies
    while preserving code inside MoonBit \\{...} string interpolations."""
    if line.lstrip().startswith("#|"):
        return ""
    out: list[str] = []
    # Stack entries: ["code", brace_depth] or ["str", 0]
    stack: list[list] = [["code", 0]]
    i = 0
    n = len(line)
    while i < n:
        mode = stack[-1][0]
        ch = line[i]
        if mode == "str":
            if ch == "\\":
                if i + 1 < n and line[i + 1] == "{":
                    out.append(" ")
                    stack.append(["code", 1])
                    i += 2
                    continue
                i += 2
                continue
            if ch == '"':
                out.append('""')
                stack.pop()
                i += 1
                continue
            i += 1
            continue
        if ch == "/" and i + 1 < n and line[i + 1] == "/":
            break
        if ch == '"':
            stack.append(["str", 0])
            i += 1
            continue
        if ch == "'":
            out.append("''")
            i += 1
            escaped = False
            while i < n:
                c = line[i]
                if escaped:
                    escaped = False
                elif c == "\\":
                    escaped = True
                elif c == "'":
                    i += 1
                    break
                i += 1
            continue
        if ch == "{" and len(stack) > 1:
            stack[-1][1] += 1
            out.append(ch)
            i += 1
            continue
        if ch == "}" and len(stack) > 1:
            stack[-1][1] -= 1
            if stack[-1][1] == 0:
                out.append(" ")
                stack.pop()
            else:
                out.append(ch)
            i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def count_mbt_ignore_hits(text: str) -> list[int]:
    hits: list[int] = []
    for lineno, raw in enumerate(text.splitlines(), 1):
        code = strip_comments_and_strings(raw)
        if "ignore(" in code:
            hits.append(lineno)
    return hits


def count_readme_ui_ignore_hits(text: str) -> list[int]:
    hits: list[int] = []
    in_fence = False
    is_mbt_fence = False
    block_lines: list[tuple[int, str]] = []

    def flush_block() -> None:
        if not block_lines:
            return
        body = "\n".join(line for _, line in block_lines)
        if "@ui." in body or "fluxionlab/basis/ui" in body:
            for lineno, raw in block_lines:
                if "ignore(" in strip_comments_and_strings(raw):
                    hits.append(lineno)

    for lineno, raw in enumerate(text.splitlines(), 1):
        stripped = raw.strip()
        if stripped.startswith("```"):
            if not in_fence:
                in_fence = True
                lang = stripped[3:].strip().split()[0] if stripped[3:].strip() else ""
                is_mbt_fence = lang in ("mbt", "moonbit")
                block_lines = []
            else:
                if is_mbt_fence:
                    flush_block()
                in_fence = False
                is_mbt_fence = False
                block_lines = []
            continue
        if in_fence and is_mbt_fence:
            block_lines.append((lineno, raw))
    return hits


def validate_root_mbti(text: str) -> ParsedMbti:
    parsed = parse_mbti(text)
    if parsed.unknown_lines:
        raise FacadeValidationError(
            f"src/pkg.generated.mbti has unknown declarations: {parsed.unknown_lines}",
            unknown=len(parsed.unknown_lines),
        )
    extra_vals = set(parsed.values.keys()) - ROOT_ALLOWED_VALUES
    missing_vals = ROOT_ALLOWED_VALUES - set(parsed.values.keys())
    if extra_vals or parsed.types or parsed.methods or parsed.impls:
        unknown_n = len(extra_vals) + len(parsed.types) + len(parsed.methods) + len(parsed.impls)
        raise FacadeValidationError(
            f"src/pkg.generated.mbti leaked/extra exports: values={sorted(extra_vals)} "
            f"types={sorted(parsed.types)} methods={sorted(parsed.methods.keys())} impls={sorted(parsed.impls)}",
            unknown=unknown_n,
        )
    if missing_vals:
        raise FacadeValidationError(f"src/pkg.generated.mbti missing required exports: {sorted(missing_vals)}")
    if parsed.values["version"] != "pub fn version() -> String":
        raise FacadeValidationError(
            f"src/pkg.generated.mbti version signature drifted: {parsed.values['version']!r}"
        )
    return parsed


def validate_app_mbti(text: str) -> ParsedMbti:
    parsed = parse_mbti(text)
    if parsed.unknown_lines:
        raise FacadeValidationError(
            f"src/app/pkg.generated.mbti has unknown declarations: {parsed.unknown_lines}",
            unknown=len(parsed.unknown_lines),
        )
    missing_roots = APP_REQUIRED_ROOTS - set(parsed.values.keys())
    if missing_roots:
        raise FacadeValidationError(
            f"src/app/pkg.generated.mbti missing Phase 1 root(s): {sorted(missing_roots)}"
        )
    for root in sorted(APP_REQUIRED_ROOTS):
        expected_sig = f"pub fn {root}(@core.Runtime) -> Column"
        if parsed.values[root] != expected_sig:
            raise FacadeValidationError(
                f"src/app/pkg.generated.mbti root `{root}` signature drifted: "
                f"{parsed.values[root]!r} != {expected_sig!r}"
            )
    extra_vals = set(parsed.values.keys()) - APP_ALLOWED_VALUES
    extra_types = parsed.types - APP_ALLOWED_TYPES
    missing_types = APP_ALLOWED_TYPES - parsed.types
    if extra_vals or extra_types:
        raise FacadeValidationError(
            f"src/app/pkg.generated.mbti has unexpected exports: values={sorted(extra_vals)} types={sorted(extra_types)}",
            unknown=len(extra_vals) + len(extra_types),
        )
    if missing_types:
        raise FacadeValidationError(
            f"src/app/pkg.generated.mbti missing Phase 1 types: {sorted(missing_types)}"
        )
    return parsed


def validate_ui_mbti(text: str) -> ParsedMbti:
    parsed = parse_mbti(text)
    leaked_items: list[str] = []
    unknown_items: list[str] = []

    for line in parsed.unknown_lines:
        if any(sym in line for sym in FORBIDDEN_UI_SYMBOLS) or "golden" in line.lower():
            leaked_items.append(f"decl:{line}")
        else:
            unknown_items.append(f"decl:{line}")

    val_names = set(parsed.values.keys())
    for name in sorted(val_names - UI_ALLOWED_VALUES):
        if is_forbidden_symbol(name):
            leaked_items.append(f"val:{name}")
        else:
            unknown_items.append(f"val:{name}")

    for tname in sorted(parsed.types - UI_ALLOWED_TYPES):
        if is_forbidden_symbol(tname):
            leaked_items.append(f"type:{tname}")
        else:
            unknown_items.append(f"type:{tname}")

    for (owner, mname) in sorted(parsed.methods.keys()):
        if owner not in UI_ALLOWED_TYPES:
            if is_forbidden_symbol(owner) or is_forbidden_symbol(mname):
                leaked_items.append(f"method:{owner}::{mname}")
            else:
                unknown_items.append(f"method:{owner}::{mname}")
            continue
        allowed_for_owner = UI_ALLOWED_METHODS.get(owner, set())
        if mname not in allowed_for_owner:
            if is_forbidden_symbol(mname):
                leaked_items.append(f"method:{owner}::{mname}")
            else:
                unknown_items.append(f"method:{owner}::{mname}")

    for impl_line in sorted(parsed.impls - UI_ALLOWED_IMPLS):
        unknown_items.append(f"impl:{impl_line}")

    for owner, field_line in parsed.struct_fields:
        if owner in UI_OPAQUE_STRUCTS:
            leaked_items.append(f"opaque_field:{owner}.{field_line}")
            continue
        tokens = re.findall(r"[A-Za-z_][A-Za-z0-9_]*", field_line)
        if (
            any(sym in field_line for sym in FORBIDDEN_UI_SYMBOLS)
            or any(is_forbidden_symbol(tok) for tok in tokens)
        ):
            leaked_items.append(f"field:{owner}.{field_line}")

    for owner, variant_line in parsed.enum_variants:
        tokens = re.findall(r"[A-Za-z_][A-Za-z0-9_]*", variant_line)
        if (
            any(sym in variant_line for sym in FORBIDDEN_UI_SYMBOLS)
            or any(is_forbidden_symbol(tok) for tok in tokens)
        ):
            leaked_items.append(f"enum_variant:{owner}.{variant_line}")

    missing_private_markers = sorted(
        (UI_REQUIRED_PRIVATE_MARKER_STRUCTS & parsed.types) - parsed.opaque_markers
    )
    for owner in missing_private_markers:
        leaked_items.append(f"missing_private_fields:{owner}")

    if leaked_items or unknown_items:
        raise FacadeValidationError(
            f"src/ui/pkg.generated.mbti violation: leaked={len(leaked_items)} ({leaked_items[:8]}) "
            f"unknown={len(unknown_items)} ({unknown_items[:8]})",
            leaked=len(leaked_items),
            unknown=len(unknown_items),
        )

    missing_vals = UI_ALLOWED_VALUES - val_names
    missing_types = UI_ALLOWED_TYPES - parsed.types
    missing_impls = UI_ALLOWED_IMPLS - parsed.impls
    expected_methods = {
        (owner, mname)
        for owner, mset in UI_ALLOWED_METHODS.items()
        for mname in mset
    }
    missing_methods = sorted(expected_methods - set(parsed.methods.keys()))
    if missing_vals or missing_types or missing_impls or missing_methods:
        raise FacadeValidationError(
            f"src/ui/pkg.generated.mbti missing facade items: values={sorted(missing_vals)} "
            f"types={sorted(missing_types)} impls={sorted(missing_impls)} "
            f"missing_methods={[f'{o}::{m}' for o, m in missing_methods[:8]]} "
            f"(total_missing_methods={len(missing_methods)})"
        )

    # Every Builder must provide `.mount(Self...) -> Unit`, `.handle(Self...) -> ViewHandle`,
    # and `.test_id(Self..., String) -> Unit` (`D-06`, `D-07`).
    for builder in sorted(UI_BUILDER_TYPES):
        mount_sig = parsed.methods.get((builder, "mount"))
        handle_sig = parsed.methods.get((builder, "handle"))
        test_id_sig = parsed.methods.get((builder, "test_id"))
        if not mount_sig or not re.search(r"->\s*Unit$", mount_sig):
            raise FacadeValidationError(
                f"src/ui/pkg.generated.mbti builder {builder} missing `.mount(Self) -> Unit` (got {mount_sig!r})"
            )
        if not handle_sig or not re.search(r"->\s*ViewHandle$", handle_sig):
            raise FacadeValidationError(
                f"src/ui/pkg.generated.mbti builder {builder} missing `.handle(Self) -> ViewHandle` (got {handle_sig!r})"
            )
        if not test_id_sig or not re.search(
            r"\(Self(?:\[[^\]]+\])?,\s*String\)\s*->\s*Unit$", test_id_sig
        ):
            raise FacadeValidationError(
                f"src/ui/pkg.generated.mbti builder {builder} missing `.test_id(Self, String) -> Unit` (got {test_id_sig!r})"
            )

    return parsed


def validate_blueprint_sources(
    blueprint_paths: list[Path], readme_path: Path
) -> tuple[int, int]:
    total_hits = 0
    details: list[str] = []
    for bp in blueprint_paths:
        if not bp.exists():
            raise FacadeValidationError(f"missing required UI business blueprint: {bp}")
        hits = count_mbt_ignore_hits(bp.read_text(encoding="utf-8"))
        if hits:
            total_hits += len(hits)
            details.append(f"{bp}:{hits}")
    if not readme_path.exists():
        raise FacadeValidationError(f"missing README.mbt.md at {readme_path}")
    readme_hits = count_readme_ui_ignore_hits(readme_path.read_text(encoding="utf-8"))
    if readme_hits:
        total_hits += len(readme_hits)
        details.append(f"{readme_path}:{readme_hits}")
    if total_hits > 0:
        raise FacadeValidationError(
            f"non-comment `ignore(` found in UI business blueprints/README: hits={total_hits} ({', '.join(details)})",
            ignore_hits=total_hits,
        )
    return len(blueprint_paths), 0


def discover_blueprint_paths(repo_root: Path) -> list[Path]:
    required = [
        repo_root / "src/ui_demos/showcase.mbt",
        repo_root / "src/ui_demos/list_editor_demo.mbt",
        repo_root / "src/ui_demos/nav_canvas_demo.mbt",
        repo_root / "src/ui_demos/endurance_demo.mbt",
        repo_root / "src/ui_demos/media_forms_demo.mbt",
        repo_root / "src/ui_demos/modal_sheet_demo.mbt",
    ]
    paths = list(required)
    docs_ui = repo_root / "docs/ui-v2"
    if docs_ui.exists():
        for mbt in sorted(docs_ui.glob("*.mbt")):
            paths.append(mbt)
    return paths


def run_check(repo_root: Path) -> dict[str, int]:
    root_mbti = repo_root / "src/pkg.generated.mbti"
    app_mbti = repo_root / "src/app/pkg.generated.mbti"
    ui_mbti = repo_root / "src/ui/pkg.generated.mbti"
    readme = repo_root / "README.mbt.md"

    for req in (root_mbti, app_mbti, ui_mbti, readme):
        if not req.exists():
            raise FacadeValidationError(f"missing authoritative file: {req}")

    validate_root_mbti(root_mbti.read_text(encoding="utf-8"))
    validate_app_mbti(app_mbti.read_text(encoding="utf-8"))
    ui_parsed = validate_ui_mbti(ui_mbti.read_text(encoding="utf-8"))
    blueprints = discover_blueprint_paths(repo_root)
    bp_count, ignore_hits = validate_blueprint_sources(blueprints, readme)

    return {
        "ui_values": len(ui_parsed.values),
        "ui_types": len(ui_parsed.types),
        "ui_methods": len(ui_parsed.methods),
        "builders": len(UI_BUILDER_TYPES),
        "blueprints": bp_count,
        "leaked": 0,
        "ignore_hits": ignore_hits,
        "unknown": 0,
    }


def run_negative_mutation_qualification(repo_root: Path) -> None:
    root_text = (repo_root / "src/pkg.generated.mbti").read_text(encoding="utf-8")
    app_text = (repo_root / "src/app/pkg.generated.mbti").read_text(encoding="utf-8")
    ui_text = (repo_root / "src/ui/pkg.generated.mbti").read_text(encoding="utf-8")
    showcase_text = (repo_root / "src/ui_demos/showcase.mbt").read_text(encoding="utf-8")
    readme_text = (repo_root / "README.mbt.md").read_text(encoding="utf-8")

    rejected = 0

    def expect_reject(name: str, fn, *, expect_leaked: bool = False, expect_unknown: bool = False, expect_ignore: bool = False) -> None:
        nonlocal rejected
        try:
            fn()
        except FacadeValidationError as exc:
            if expect_leaked and exc.leaked <= 0:
                sys.exit(f"FAIL mutation {name}: expected leaked > 0, got {exc.leaked} ({exc})")
            if expect_unknown and exc.unknown <= 0:
                sys.exit(f"FAIL mutation {name}: expected unknown > 0, got {exc.unknown} ({exc})")
            if expect_ignore and exc.ignore_hits <= 0:
                sys.exit(f"FAIL mutation {name}: expected ignore_hits > 0, got {exc.ignore_hits} ({exc})")
            rejected += 1
            print(f"  [PASS negative mutation rejected] {name}: {exc}")
            return
        sys.exit(f"FAIL mutation {name}: silently accepted instead of rejected!")

    # 1. Unauthorized unknown top-level symbol in src/ui
    expect_reject(
        "ui_unauthorized_top_level_fn",
        lambda: validate_ui_mbti(
            ui_text.replace("// Errors", "pub fn debug_dump_tree(ViewCtx) -> Unit\n\n// Errors", 1)
        ),
        expect_unknown=True,
    )

    # 2. SoftwareCanvasBacking type leak (both private-abstract `type` and `pub struct`)
    expect_reject(
        "ui_software_canvas_backing_type_leak",
        lambda: validate_ui_mbti(
            ui_text.replace("// Type aliases", "type SoftwareCanvasBacking\n\n// Type aliases", 1)
        ),
        expect_leaked=True,
    )

    # 3. Golden root + type leak
    expect_reject(
        "ui_golden_symbol_leak",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "// Errors",
                "pub fn nav_canvas_golden_root(ViewCtx) -> Unit\n\n// Errors",
                1,
            )
        ),
        expect_leaked=True,
    )

    # 4. Remove `.mount(Self) -> Unit` from ButtonBuilder and PressableBuilder
    expect_reject(
        "ui_builder_missing_mount",
        lambda: validate_ui_mbti(
            ui_text.replace("pub fn ButtonBuilder::mount(Self) -> Unit\n", "", 1)
        ),
    )
    expect_reject(
        "ui_pressable_builder_missing_mount",
        lambda: validate_ui_mbti(
            ui_text.replace("pub fn PressableBuilder::mount(Self) -> Unit\n", "", 1)
        ),
    )
    expect_reject(
        "ui_builder_missing_test_id",
        lambda: validate_ui_mbti(
            ui_text.replace("pub fn ContainerBuilder::test_id(Self, String) -> Unit\n", "", 1)
        ),
    )
    expect_reject(
        "ui_builder_bad_test_id_signature",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "pub fn ContainerBuilder::test_id(Self, String) -> Unit\n",
                "pub fn ContainerBuilder::test_id(Self, Int32) -> Unit\n",
                1,
            )
        ),
    )
    expect_reject(
        "ui_container_missing_hidden",
        lambda: validate_ui_mbti(
            ui_text.replace("pub fn ContainerBuilder::hidden(Self, Bool) -> Unit\n", "", 1)
        ),
    )
    expect_reject(
        "ui_pressable_missing_bind_hidden",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "pub fn PressableBuilder::bind_hidden(Self, () -> Bool) -> Unit\n",
                "",
                1,
            )
        ),
    )
    expect_reject(
        "ui_view_ctx_missing_for_each",
        lambda: validate_ui_mbti(
            re.sub(r"^pub fn\[[^\]]+\] ViewCtx::for_each\b[^\n]*\n", "", ui_text, count=1, flags=re.M)
        ),
    )
    expect_reject(
        "ui_missing_offstage_value",
        lambda: validate_ui_mbti(
            re.sub(r"^pub fn offstage\b[^\n]*\n", "", ui_text, count=1, flags=re.M)
        ),
    )

    # 5. Raw internal hook method leak (`UiApp::canvas_pointer_raw`)
    expect_reject(
        "ui_raw_hook_method_leak",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "pub fn UiApp::canvas_pointer(",
                "pub fn UiApp::canvas_pointer_raw(Self, Int32, Int32, Int32, Int32, Double, Double) -> Int32\npub fn UiApp::canvas_pointer(",
                1,
            )
        ),
        expect_leaked=True,
    )

    # 6. Inject non-comment `ignore(` into business blueprint
    with tempfile.TemporaryDirectory() as td:
        bad_bp = Path(td) / "showcase.mbt"
        bad_bp.write_text(showcase_text + "\nfn _bad() -> Unit { ignore(1) }\n", encoding="utf-8")
        good_readme = Path(td) / "README.mbt.md"
        good_readme.write_text(readme_text, encoding="utf-8")
        expect_reject(
            "demo_blueprint_ignore_injected",
            lambda: validate_blueprint_sources([bad_bp], good_readme),
            expect_ignore=True,
        )

        # 7. Inject `ignore(` in README @ui code block
        bad_readme = Path(td) / "README_bad.mbt.md"
        bad_readme.write_text(
            readme_text
            + '\n```mbt check\ntest "bad ui block" {\n  ignore(@ui.Color::black())\n}\n```\n',
            encoding="utf-8",
        )
        good_bp = Path(td) / "showcase_ok.mbt"
        good_bp.write_text(showcase_text, encoding="utf-8")
        expect_reject(
            "readme_ui_block_ignore_injected",
            lambda: validate_blueprint_sources([good_bp], bad_readme),
            expect_ignore=True,
        )

    # 8. Tamper src/pkg.generated.mbti with extra export
    expect_reject(
        "root_pkg_extra_export",
        lambda: validate_root_mbti(root_text + "\npub fn leaked_root_helper() -> Unit\n"),
        expect_unknown=True,
    )

    # 9. Drop a Phase 1 root from src/app/pkg.generated.mbti
    expect_reject(
        "app_pkg_missing_phase1_root",
        lambda: validate_app_mbti(
            re.sub(r"^pub fn canvas\b[^\n]*\n", "", app_text, count=1, flags=re.M)
        ),
    )

    # 10. Leak a forbidden internal type inside a public struct field
    expect_reject(
        "ui_struct_field_backing_leak",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "  mut canvas_frame_count : Int32\n",
                "  mut canvas_backing : SoftwareCanvasBacking?\n  mut canvas_frame_count : Int32\n",
                1,
            )
        ),
        expect_leaked=True,
    )

    # 11. Drop a whitelisted non-mount/handle method (`missing_methods` bidirectional check)
    expect_reject(
        "ui_missing_whitelisted_method",
        lambda: validate_ui_mbti(
            ui_text.replace("pub fn ButtonBuilder::on_press(Self, () -> Unit) -> Unit\n", "", 1)
        ),
    )

    # 12. Expose a public field on an opaque struct (`UiApp`)
    expect_reject(
        "ui_opaque_struct_public_field_leak",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "pub struct UiApp {\n  // private fields\n}",
                "pub struct UiApp {\n  core_state : Int32\n  // private fields\n}",
                1,
            )
        ),
        expect_leaked=True,
    )

    # 13. Remove `// private fields` marker from an opaque struct (`ViewCtx`)
    expect_reject(
        "ui_opaque_struct_missing_private_marker",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "pub struct ViewCtx {\n  // private fields\n}",
                "pub struct ViewCtx {\n}",
                1,
            )
        ),
        expect_leaked=True,
    )

    # 14. Inject a forbidden word (`debug_hook` / `_raw`) in a public struct field (`UiStats`)
    expect_reject(
        "ui_public_struct_forbidden_field_word",
        lambda: validate_ui_mbti(
            ui_text.replace(
                "  reconnect_count : Int32\n",
                "  reconnect_count : Int32\n  debug_hook_raw : Int32\n",
                1,
            )
        ),
        expect_leaked=True,
    )

    # 15. Missing required `src/ui_demos/endurance_demo.mbt`
    with tempfile.TemporaryDirectory() as td:
        tmp_root = Path(td)
        (tmp_root / "src/ui_demos").mkdir(parents=True)
        for name in ("showcase.mbt", "list_editor_demo.mbt", "nav_canvas_demo.mbt"):
            (tmp_root / "src/ui_demos" / name).write_text(
                (repo_root / "src/ui_demos" / name).read_text(encoding="utf-8"),
                encoding="utf-8",
            )
        good_readme = tmp_root / "README.mbt.md"
        good_readme.write_text(readme_text, encoding="utf-8")
        expect_reject(
            "endurance_demo_missing_required",
            lambda: validate_blueprint_sources(discover_blueprint_paths(tmp_root), good_readme),
        )

        # Positive control: `"ignore("` inside string literals, comments, and #| multiline strings must pass.
        str_ok_bp = tmp_root / "str_ok.mbt"
        str_ok_bp.write_text(
            showcase_text
            + '\n// ignore(1) in comment\n'
            + 'fn _ok_str() -> String {\n'
            + '  let _q = \'"\'\n'
            + '  let _m = "never call ignore(1) here"\n'
            + '  let _raw =\n'
            + '    #| ignore(2) in multiline string\n'
            + '  _m + _raw\n'
            + '}\n',
            encoding="utf-8",
        )
        validate_blueprint_sources([str_ok_bp], good_readme)
        print("  [PASS positive control] string_literal_ignore_allowed")

        # 16. Real `ignore(` after char literal `'"'` and string literal must be rejected.
        bad_after_str = tmp_root / "bad_after_str.mbt"
        bad_after_str.write_text(
            showcase_text
            + '\nfn _bad_after_str() -> Unit { let _q = \'"\'; let _s = "ok"; ignore(1) }\n',
            encoding="utf-8",
        )
        expect_reject(
            "ignore_after_string_and_char_quote",
            lambda: validate_blueprint_sources([bad_after_str], good_readme),
            expect_ignore=True,
        )

        # 17. Real `ignore(` inside MoonBit string interpolation `\{...}` must be rejected.
        bad_interp = tmp_root / "bad_interp.mbt"
        bad_interp.write_text(
            showcase_text
            + '\nfn _bad_interp() -> String { "val=\\{ignore(1)}" }\n',
            encoding="utf-8",
        )
        expect_reject(
            "ignore_inside_string_interpolation",
            lambda: validate_blueprint_sources([bad_interp], good_readme),
            expect_ignore=True,
        )

    # Restore/verify real repo passes cleanly.
    stats = run_check(repo_root)
    print(
        f"UI facade qualification passed: mutations_rejected={rejected} "
        f"ui_values={stats['ui_values']} ui_types={stats['ui_types']} "
        f"ui_methods={stats['ui_methods']} builders={stats['builders']} "
        f"blueprints={stats['blueprints']} leaked=0 ignore_hits=0 unknown=0"
    )


def main() -> None:
    repo_root = Path(".").resolve()
    if len(sys.argv) == 2 and sys.argv[1] == "--self-test-mutations":
        run_negative_mutation_qualification(repo_root)
        return
    if len(sys.argv) != 1:
        sys.exit("usage: check-ui-facade.py [--self-test-mutations]")
    try:
        stats = run_check(repo_root)
    except FacadeValidationError as exc:
        sys.exit(
            f"UI facade check FAILED (leaked={exc.leaked} ignore_hits={exc.ignore_hits} unknown={exc.unknown}): {exc}"
        )
    print(
        f"UI facade check passed: ui_values={stats['ui_values']} ui_types={stats['ui_types']} "
        f"ui_methods={stats['ui_methods']} builders={stats['builders']} "
        f"blueprints={stats['blueprints']} leaked=0 ignore_hits=0 unknown=0"
    )


if __name__ == "__main__":
    main()
