#!/usr/bin/env python3
"""Reconcile Q-03 19-step nav-and-canvas golden JSON against MoonBit reference.

Usage:
  check-ui-nav-canvas-golden.py                         # Verify reference JSON vs src/ui_demos/nav_canvas_golden.mbt & 0 ignore( in demo
  check-ui-nav-canvas-golden.py <actual-golden-json>    # Reconcile actual host JSON vs reference & MoonBit
  check-ui-nav-canvas-golden.py --self-test-mutations   # Run positive check + 7 negative mutation qualification checks
"""
import copy
import json
from pathlib import Path
import sys
import tempfile


EXPECTED_STEP_NAMES = [
    "initial_mount",
    "search_edit",
    "scroll_main_list",
    "push_detail_page",
    "detail_note_edit",
    "sheet_open",
    "sheet_drag_cancel",
    "sheet_drag_commit",
    "nav_swipe_cancel",
    "canvas_multitouch_drag",
    "canvas_blank_parent_scroll",
    "canvas_a11y_increment",
    "canvas_idle_noop",
    "canvas_delete_last_clear",
    "env_rotate_keyboard_font_scale",
    "canvas_backing_lost_recover",
    "nav_commit_reject_resync",
    "repush_and_reconnect_host2",
    "dispose_active_multitouch_and_sheet",
]

REQUIRED_TOP_KEYS = {
    "final_app_clean",
    "final_strictly_clean",
    "final_old_pool_clean",
    "final_new_pool_clean",
    "steps",
}

REQUIRED_STEP_KEYS = {
    "step_name",
    "host_gen",
    "accepted",
    "layout_solves_delta",
    "text_measures_delta",
    "frame_ops",
    "active_views",
    "active_text_pool_entries",
    "pool_violations",
    "pointer_arbitrations",
    "haptic_count",
    "last_haptic_seq",
    "last_haptic_kind",
    "root_children",
    "views",
}

BASE_VIEW_KEYS = {
    "view_id",
    "kind",
    "parent_id",
    "children",
    "frame",
    "bg",
    "border",
    "border_w",
    "radius",
    "opacity",
    "a11y_role",
    "a11y_label",
    "a11y_isolated",
}

TEXT_VIEW_KEYS = {"has_shaped_text_id", "text", "text_rgba", "font_size"}
IMAGE_VIEW_KEYS = {"image_source", "image_request_id", "image_tint"}
SCROLL_VIEW_KEYS = {
    "scroll_content_w",
    "scroll_content_h",
    "scroll_offset_x",
    "scroll_offset_y",
}
INPUT_VIEW_KEYS = {
    "input_text",
    "input_placeholder",
    "input_sel_start",
    "input_sel_end",
    "input_marked_start",
    "input_marked_end",
    "input_focused",
    "input_multiline",
    "input_autofill",
    "input_version",
}
NAV_VIEW_KEYS = {
    "nav_active_page_view_id",
    "nav_tx_id",
    "nav_modal_a11y_isolate",
    "nav_restore_focus",
    "nav_sheet_open",
    "nav_progress",
    "nav_focus_restore_count",
}
CANVAS_VIEW_KEYS = {
    "canvas_width_px",
    "canvas_height_px",
    "canvas_active_text_count",
    "canvas_frame_count",
    "canvas_full_redraw_count",
    "canvas_ref_diff_pixels",
    "canvas_a11y_nodes",
    "canvas_probes",
}

FRAME_KEYS = {"x", "y", "w", "h"}
A11Y_NODE_KEYS = {"item_id", "role", "actions_mask", "frame", "label", "value"}
PROBE_KEYS = {"name", "x", "y", "rgba"}

KNOWN_VIEW_KINDS = {
    "Column",
    "Row",
    "Stack",
    "Box",
    "Text",
    "Button",
    "Image",
    "ScrollView",
    "TextField",
    "MultilineTextField",
    "NavigationStack",
    "BottomSheet",
    "CanvasView",
}

KNOWN_A11Y_ROLES = {
    "None",
    "Group",
    "Text",
    "Button",
    "Image",
    "Header",
    "TextField",
    "ScrollArea",
    "Canvas",
    "Adjustable",
    "Sheet",
}

KNOWN_HAPTIC_KINDS = {
    "None",
    "Light",
    "Medium",
    "Heavy",
    "Selection",
    "Success",
    "Warning",
    "Error",
}

KNOWN_AUTOFILL_KINDS = {"None", "OneTimeCode"}


class GoldenValidationError(Exception):
    def __init__(self, message: str, unknown_count: int = 0) -> None:
        super().__init__(message)
        self.unknown_count = unknown_count


def strip_line_comments(line: str) -> str:
    """Strips // line comments outside string literals."""
    in_str = False
    escaped = False
    for idx in range(len(line)):
        ch = line[idx]
        if in_str:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_str = False
            continue
        if ch == '"':
            in_str = True
        elif ch == "/" and idx + 1 < len(line) and line[idx + 1] == "/":
            return line[:idx]
    return line


def check_demo_zero_ignore(demo_mbt: Path) -> int:
    if not demo_mbt.exists():
        raise GoldenValidationError(f"missing Q-03 demo source: {demo_mbt}")
    hits = []
    for lineno, raw in enumerate(demo_mbt.read_text(encoding="utf-8").splitlines(), 1):
        code = strip_line_comments(raw)
        if "ignore(" in code:
            hits.append(lineno)
    if hits:
        raise GoldenValidationError(
            f"{demo_mbt} contains {len(hits)} non-comment `ignore(` call(s) at line(s) {hits}; required 0"
        )
    return 0


def load_expected_from_moonbit(golden_mbt: Path) -> str:
    if not golden_mbt.exists():
        raise GoldenValidationError(f"missing MoonBit golden reference source: {golden_mbt}")
    lines = []
    in_fn = False
    for raw in golden_mbt.read_text(encoding="utf-8").splitlines():
        if "pub fn nav_canvas_golden_expected_json() -> String {" in raw:
            in_fn = True
            continue
        if not in_fn:
            continue
        stripped = raw.lstrip()
        if stripped.startswith("#|"):
            lines.append(stripped[2:])
        elif lines and stripped == "expected":
            break
    if not lines:
        raise GoldenValidationError(f"failed to extract expected Q-03 golden JSON from {golden_mbt}")
    return "\n".join(lines)


def find_view(step: dict, label: str):
    for v in step.get("views", []):
        if v.get("a11y_label") == label:
            return v
    return None


def probe_map(canvas_view: dict) -> dict:
    return {p["name"]: p["rgba"] for p in canvas_view.get("canvas_probes", [])}


def validate_frame_obj(frame: object, ctx: str) -> None:
    if not isinstance(frame, dict):
        raise GoldenValidationError(f"{ctx}: frame must be dict")
    keys = set(frame.keys())
    unknown = keys - FRAME_KEYS
    missing = FRAME_KEYS - keys
    if unknown:
        raise GoldenValidationError(
            f"{ctx}: unknown frame keys={sorted(unknown)}", unknown_count=len(unknown)
        )
    if missing:
        raise GoldenValidationError(f"{ctx}: missing frame keys={sorted(missing)}")


def validate_view_schema(v: object, step_label: str) -> None:
    if not isinstance(v, dict):
        raise GoldenValidationError(f"{step_label}: view must be dict")
    keys = set(v.keys())
    missing_base = BASE_VIEW_KEYS - keys
    if missing_base:
        raise GoldenValidationError(
            f"{step_label} view {v.get('view_id')}: missing base keys={sorted(missing_base)}"
        )
    kind = v["kind"]
    if kind not in KNOWN_VIEW_KINDS:
        raise GoldenValidationError(
            f"{step_label} view {v.get('view_id')}: unknown view kind={kind!r}",
            unknown_count=1,
        )
    role = v["a11y_role"]
    if role not in KNOWN_A11Y_ROLES:
        raise GoldenValidationError(
            f"{step_label} view {v.get('view_id')}: unknown a11y_role={role!r}",
            unknown_count=1,
        )
    validate_frame_obj(v["frame"], f"{step_label} view {v.get('view_id')}")

    allowed = set(BASE_VIEW_KEYS)
    if any(k in keys for k in TEXT_VIEW_KEYS):
        if not TEXT_VIEW_KEYS.issubset(keys):
            raise GoldenValidationError(
                f"{step_label} view {v.get('view_id')}: incomplete text fields"
            )
        allowed |= TEXT_VIEW_KEYS
    if kind == "Image":
        if not IMAGE_VIEW_KEYS.issubset(keys):
            raise GoldenValidationError(
                f"{step_label} view {v.get('view_id')}: missing image fields"
            )
        allowed |= IMAGE_VIEW_KEYS
    if kind == "ScrollView":
        if not SCROLL_VIEW_KEYS.issubset(keys):
            raise GoldenValidationError(
                f"{step_label} view {v.get('view_id')}: missing scroll fields"
            )
        allowed |= SCROLL_VIEW_KEYS
    if kind in ("TextField", "MultilineTextField"):
        if not INPUT_VIEW_KEYS.issubset(keys):
            raise GoldenValidationError(
                f"{step_label} view {v.get('view_id')}: missing text_input fields"
            )
        if v["input_autofill"] not in KNOWN_AUTOFILL_KINDS:
            raise GoldenValidationError(
                f"{step_label} view {v.get('view_id')}: unknown input_autofill={v['input_autofill']!r}",
                unknown_count=1,
            )
        allowed |= INPUT_VIEW_KEYS
    if kind in ("NavigationStack", "BottomSheet"):
        if not NAV_VIEW_KEYS.issubset(keys):
            raise GoldenValidationError(
                f"{step_label} view {v.get('view_id')}: missing nav_overlay fields"
            )
        allowed |= NAV_VIEW_KEYS
    if kind == "CanvasView":
        if not CANVAS_VIEW_KEYS.issubset(keys):
            raise GoldenValidationError(
                f"{step_label} view {v.get('view_id')}: missing canvas fields"
            )
        allowed |= CANVAS_VIEW_KEYS
        if v["canvas_ref_diff_pixels"] != 0:
            raise GoldenValidationError(
                f"{step_label} canvas {v.get('a11y_label')!r} has canvas_ref_diff_pixels={v['canvas_ref_diff_pixels']} != 0"
            )
        for n in v["canvas_a11y_nodes"]:
            if not isinstance(n, dict):
                raise GoldenValidationError(f"{step_label}: canvas_a11y_node must be dict")
            nk = set(n.keys())
            n_unk = nk - A11Y_NODE_KEYS
            n_mis = A11Y_NODE_KEYS - nk
            if n_unk:
                raise GoldenValidationError(
                    f"{step_label}: unknown canvas_a11y_node keys={sorted(n_unk)}",
                    unknown_count=len(n_unk),
                )
            if n_mis:
                raise GoldenValidationError(
                    f"{step_label}: missing canvas_a11y_node keys={sorted(n_mis)}"
                )
            if n["role"] not in KNOWN_A11Y_ROLES:
                raise GoldenValidationError(
                    f"{step_label}: unknown canvas a11y role={n['role']!r}",
                    unknown_count=1,
                )
            validate_frame_obj(n["frame"], f"{step_label} canvas a11y node {n['item_id']}")
        for p in v["canvas_probes"]:
            if not isinstance(p, dict):
                raise GoldenValidationError(f"{step_label}: canvas_probe must be dict")
            pk = set(p.keys())
            p_unk = pk - PROBE_KEYS
            p_mis = PROBE_KEYS - pk
            if p_unk:
                raise GoldenValidationError(
                    f"{step_label}: unknown canvas_probe keys={sorted(p_unk)}",
                    unknown_count=len(p_unk),
                )
            if p_mis:
                raise GoldenValidationError(
                    f"{step_label}: missing canvas_probe keys={sorted(p_mis)}"
                )

    unknown_view_keys = keys - allowed
    if unknown_view_keys:
        raise GoldenValidationError(
            f"{step_label} view {v.get('view_id')}: unknown view keys={sorted(unknown_view_keys)}",
            unknown_count=len(unknown_view_keys),
        )


def verify_semantic_invariants(obj: object) -> None:
    if not isinstance(obj, dict):
        raise GoldenValidationError("top-level JSON must be an object")
    keys = set(obj.keys())
    unknown_keys = keys - REQUIRED_TOP_KEYS
    missing_keys = REQUIRED_TOP_KEYS - keys
    if unknown_keys:
        raise GoldenValidationError(
            f"unknown top-level keys={sorted(unknown_keys)}",
            unknown_count=len(unknown_keys),
        )
    if missing_keys:
        raise GoldenValidationError(f"missing top-level keys={sorted(missing_keys)}")

    if not (
        obj["final_app_clean"] is True
        and obj["final_strictly_clean"] is True
        and obj["final_old_pool_clean"] is True
        and obj["final_new_pool_clean"] is True
    ):
        raise GoldenValidationError(
            f"final clean flags not all true: app={obj['final_app_clean']} "
            f"strict={obj['final_strictly_clean']} old_pool={obj['final_old_pool_clean']} "
            f"new_pool={obj['final_new_pool_clean']}"
        )

    steps = obj["steps"]
    if not isinstance(steps, list) or len(steps) != len(EXPECTED_STEP_NAMES):
        raise GoldenValidationError(
            f"expected {len(EXPECTED_STEP_NAMES)} golden steps, got "
            f"{len(steps) if isinstance(steps, list) else type(steps).__name__}"
        )

    for idx, (step, expected_name) in enumerate(zip(steps, EXPECTED_STEP_NAMES), 1):
        if not isinstance(step, dict):
            raise GoldenValidationError(f"step {idx}: must be dict")
        sk = set(step.keys())
        s_unk = sk - REQUIRED_STEP_KEYS
        s_mis = REQUIRED_STEP_KEYS - sk
        if s_unk:
            raise GoldenValidationError(
                f"step {idx}: unknown step keys={sorted(s_unk)}",
                unknown_count=len(s_unk),
            )
        if s_mis:
            raise GoldenValidationError(f"step {idx}: missing step keys={sorted(s_mis)}")
        if step["step_name"] != expected_name:
            raise GoldenValidationError(
                f"step {idx} name mismatch: actual={step['step_name']!r} expected={expected_name!r}"
            )
        if step["accepted"] is not True:
            raise GoldenValidationError(f"step {idx} ({expected_name}) accepted={step['accepted']}")
        if step["pool_violations"] != 0:
            raise GoldenValidationError(
                f"step {idx} ({expected_name}) pool_violations={step['pool_violations']}"
            )
        if step["last_haptic_kind"] not in KNOWN_HAPTIC_KINDS:
            raise GoldenValidationError(
                f"step {idx} ({expected_name}) unknown haptic kind={step['last_haptic_kind']!r}",
                unknown_count=1,
            )
        if step["active_views"] != len(step["views"]):
            raise GoldenValidationError(
                f"step {idx} ({expected_name}) active_views={step['active_views']} != len(views)={len(step['views'])}"
            )
        for v in step["views"]:
            validate_view_schema(v, f"step {idx} ({expected_name})")

    # Step 1: initial_mount
    nav1 = find_view(steps[0], "Main NavStack")
    mlist1 = find_view(steps[0], "Main Card List")
    if nav1 is None or nav1["frame"] != {"x": 0.0, "y": 0.0, "w": 390.0, "h": 600.0}:
        raise GoldenValidationError(f"step 1 Main NavStack frame mismatch: {nav1}")
    if mlist1 is None or len(mlist1["children"]) > 14:
        raise GoldenValidationError(f"step 1 Main Card List bound violated: {mlist1}")

    # Step 2: search_edit
    search2 = find_view(steps[1], "Search Input")
    if search2 is None or search2["input_text"] != "Chart" or search2["input_version"] != 1:
        raise GoldenValidationError(f"step 2 Search Input mismatch: {search2}")

    # Step 3: scroll_main_list
    mlist3 = find_view(steps[2], "Main Card List")
    if mlist3 is None or mlist3["scroll_offset_y"] != 240.0:
        raise GoldenValidationError(f"step 3 Main Card List scroll mismatch: {mlist3}")

    # Step 4: push_detail_page
    s4 = steps[3]
    nav4 = find_view(s4, "Main NavStack")
    home4 = find_view(s4, "home")
    detail4 = find_view(s4, "detail-4")
    chart4 = find_view(s4, "Chart Canvas")
    spark4 = find_view(s4, "Mini Sparkline Canvas")
    if (
        nav4 is None
        or nav4["nav_modal_a11y_isolate"] is not True
        or home4 is None
        or home4["a11y_isolated"] is not True
        or detail4 is None
        or detail4["a11y_isolated"] is not False
    ):
        raise GoldenValidationError("step 4 nav stack push / a11y isolation mismatch")
    if chart4 is None or spark4 is None:
        raise GoldenValidationError("step 4 missing Chart Canvas or Mini Sparkline Canvas")
    if probe_map(chart4).get("bar1_init") != "#2563ebff" or probe_map(chart4).get("bar2") != "#10b981ff":
        raise GoldenValidationError(f"step 4 Chart Canvas initial probes mismatch: {chart4['canvas_probes']}")
    if probe_map(spark4).get("spark_bar") != "#7c3aedff":
        raise GoldenValidationError(f"step 4 Sparkline Canvas initial probes mismatch: {spark4['canvas_probes']}")
    if s4["haptic_count"] != 1 or s4["last_haptic_kind"] != "Light":
        raise GoldenValidationError(f"step 4 haptic mismatch: {s4['haptic_count']}/{s4['last_haptic_kind']}")

    detail_vid = detail4["view_id"]
    chart_vid = chart4["view_id"]
    spark_vid = spark4["view_id"]

    # Step 5: detail_note_edit
    note5 = find_view(steps[4], "Detail Note Input")
    if note5 is None or note5["input_text"] != "Keep draft 42" or note5["input_version"] != 1:
        raise GoldenValidationError(f"step 5 Detail Note Input mismatch: {note5}")
    note_vid = note5["view_id"]

    # Step 6..7: sheet_open -> sheet_drag_cancel (scope & taps:1 preserved, 0 layout on cancel)
    sheet6 = find_view(steps[5], "Detail Action Sheet")
    panel6 = find_view(steps[5], "Action Sheet Panel")
    title6 = find_view(steps[5], "Action Sheet Title")
    dlayer6 = find_view(steps[5], "Detail Content Layer")
    if (
        sheet6 is None
        or sheet6["nav_sheet_open"] is not True
        or panel6 is None
        or title6 is None
        or "taps:1" not in title6["text"]
        or dlayer6 is None
        or dlayer6["a11y_isolated"] is not True
    ):
        raise GoldenValidationError("step 6 sheet_open state mismatch")

    s7 = steps[6]
    sheet7 = find_view(s7, "Detail Action Sheet")
    panel7 = find_view(s7, "Action Sheet Panel")
    title7 = find_view(s7, "Action Sheet Title")
    if (
        s7["layout_solves_delta"] != 0
        or s7["text_measures_delta"] != 0
        or sheet7 is None
        or sheet7["nav_sheet_open"] is not True
        or panel7 is None
        or panel7["view_id"] != panel6["view_id"]
        or title7 is None
        or title7["text"] != title6["text"]
    ):
        raise GoldenValidationError("step 7 sheet_drag_cancel failed to preserve sheet scope/state")

    # Step 8: sheet_drag_commit (disposed + a11y restored + focus restore count = 1)
    sheet8 = find_view(steps[7], "Detail Action Sheet")
    dlayer8 = find_view(steps[7], "Detail Content Layer")
    if (
        sheet8 is None
        or sheet8["nav_sheet_open"] is not False
        or sheet8["nav_focus_restore_count"] != 1
        or find_view(steps[7], "Action Sheet Panel") is not None
        or dlayer8 is None
        or dlayer8["a11y_isolated"] is not False
    ):
        raise GoldenValidationError("step 8 sheet_drag_commit failed to dismiss or restore a11y/focus")

    # Step 9: nav_swipe_cancel (detail scope, note text & both canvas view_ids 100% preserved)
    s9 = steps[8]
    detail9 = find_view(s9, "detail-4")
    note9 = find_view(s9, "Detail Note Input")
    chart9 = find_view(s9, "Chart Canvas")
    spark9 = find_view(s9, "Mini Sparkline Canvas")
    if (
        s9["layout_solves_delta"] != 0
        or s9["text_measures_delta"] != 0
        or detail9 is None
        or detail9["view_id"] != detail_vid
        or note9 is None
        or note9["view_id"] != note_vid
        or note9["input_text"] != "Keep draft 42"
        or chart9 is None
        or chart9["view_id"] != chart_vid
        or spark9 is None
        or spark9["view_id"] != spark_vid
    ):
        raise GoldenValidationError("step 9 nav_swipe_cancel corrupted detail scope, note, or canvas identity")

    # Step 10: canvas_multitouch_drag (exact 3-bit arbitration + incremental pixel move)
    s10 = steps[9]
    if s10["pointer_arbitrations"] != [7, 7, 5, 5, 1]:
        raise GoldenValidationError(
            f"step 10 multi-touch arbitration mismatch: {s10['pointer_arbitrations']} != [7, 7, 5, 5, 1]"
        )
    chart10 = find_view(s10, "Chart Canvas")
    spark10 = find_view(s10, "Mini Sparkline Canvas")
    p10 = probe_map(chart10)
    if (
        p10.get("bar1_init") != "#00000000"
        or p10.get("bar1_drag") != "#2563ebff"
        or p10.get("bar2") != "#10b981ff"
        or chart10["canvas_frame_count"] != 2
        or chart10["canvas_full_redraw_count"] != 1
        or spark10["canvas_frame_count"] != 1
    ):
        raise GoldenValidationError(f"step 10 canvas drag probes/counts mismatch: {chart10}")

    # Step 11: canvas_blank_parent_scroll
    s11 = steps[10]
    dscroll11 = find_view(s11, "Detail Scroll View")
    if s11["pointer_arbitrations"] != [0, 0] or dscroll11 is None or dscroll11["scroll_offset_y"] != 64.0:
        raise GoldenValidationError(f"step 11 blank canvas / parent scroll mismatch: arb={s11['pointer_arbitrations']} scroll={dscroll11}")

    # Step 12: canvas_a11y_increment
    s12 = steps[11]
    chart12 = find_view(s12, "Chart Canvas")
    p12 = probe_map(chart12)
    if (
        p12.get("bar1_drag") != "#00000000"
        or p12.get("bar1_inc") != "#2563ebff"
        or not chart12["canvas_a11y_nodes"]
        or chart12["canvas_a11y_nodes"][0]["value"] != "value=70"
        or s12["haptic_count"] != 3
        or s12["last_haptic_kind"] != "Selection"
    ):
        raise GoldenValidationError(f"step 12 canvas a11y increment mismatch: {chart12}")

    # Step 13: canvas_idle_noop
    s13 = steps[12]
    chart13 = find_view(s13, "Chart Canvas")
    spark13 = find_view(s13, "Mini Sparkline Canvas")
    if (
        s13["layout_solves_delta"] != 0
        or s13["text_measures_delta"] != 0
        or s13["frame_ops"] != 0
        or chart13["canvas_frame_count"] != 3
        or spark13["canvas_frame_count"] != 1
    ):
        raise GoldenValidationError(f"step 13 idle noop violated: {s13['frame_ops']}")

    # Step 14: canvas_delete_last_clear
    s14 = steps[13]
    chart14 = find_view(s14, "Chart Canvas")
    spark14 = find_view(s14, "Mini Sparkline Canvas")
    p14 = probe_map(chart14)
    if (
        any(rgba != "#00000000" for rgba in p14.values())
        or chart14["canvas_active_text_count"] != 0
        or chart14["canvas_a11y_nodes"] != []
        or chart14["canvas_frame_count"] != 4
        or chart14["canvas_full_redraw_count"] != 1
        or probe_map(spark14).get("spark_bar") != "#7c3aedff"
    ):
        raise GoldenValidationError(f"step 14 last-primitive erase failed: {chart14}")

    # Step 15: env_rotate_keyboard_font_scale
    s15 = steps[14]
    nav15 = find_view(s15, "Main NavStack")
    envbar15 = find_view(s15, "Env Status Bar")
    dhdr15 = find_view(s15, "Detail Header")
    spark15 = find_view(s15, "Mini Sparkline Canvas")
    if (
        nav15 is None
        or nav15["frame"] != {"x": 0.0, "y": 0.0, "w": 600.0, "h": 390.0}
        or envbar15 is None
        or envbar15["font_size"] != 21.0
        or "Env:Dark FS:1.5 KB:120 SA:0/21" not in envbar15["text"]
        or dhdr15 is None
        or dhdr15["font_size"] != 21.0
        or spark15 is None
        or spark15["canvas_frame_count"] != 2
    ):
        raise GoldenValidationError("step 15 env rotate/keyboard/font_scale mismatch")

    # Step 16: canvas_backing_lost_recover
    s16 = steps[15]
    spark16 = find_view(s16, "Mini Sparkline Canvas")
    if (
        s16["layout_solves_delta"] != 0
        or spark16 is None
        or spark16["canvas_full_redraw_count"] != 2
        or probe_map(spark16).get("spark_bar") != "#7c3aedff"
    ):
        raise GoldenValidationError(f"step 16 backing-lost recover mismatch: {spark16}")

    # Step 17: nav_commit_reject_resync
    s17 = steps[16]
    nav17 = find_view(s17, "Main NavStack")
    home17 = find_view(s17, "home")
    search17 = find_view(s17, "Search Input")
    if (
        find_view(s17, "detail-4") is not None
        or nav17 is None
        or nav17["nav_modal_a11y_isolate"] is not False
        or nav17["nav_restore_focus"] is not True
        or nav17["nav_focus_restore_count"] != 1
        or home17 is None
        or home17["a11y_isolated"] is not False
        or search17 is None
        or search17["input_text"] != "Chart"
    ):
        raise GoldenValidationError("step 17 nav_commit_reject_resync failed to unload/restore home")

    # Step 18: repush_and_reconnect_host2
    s18 = steps[17]
    chart18 = find_view(s18, "Chart Canvas")
    spark18 = find_view(s18, "Mini Sparkline Canvas")
    if (
        s18["host_gen"] != 2
        or find_view(s18, "detail-4") is None
        or chart18 is None
        or spark18 is None
        or probe_map(chart18).get("bar1_init") != "#2563ebff"
        or probe_map(spark18).get("spark_bar") != "#7c3aedff"
    ):
        raise GoldenValidationError("step 18 repush_and_reconnect_host2 state/canvas mismatch")

    # Step 19: dispose_active_multitouch_and_sheet
    s19 = steps[18]
    if (
        s19["host_gen"] != 2
        or s19["pointer_arbitrations"] != [7, 5]
        or s19["active_views"] != 0
        or s19["active_text_pool_entries"] != 0
        or s19["pool_violations"] != 0
        or s19["views"] != []
    ):
        raise GoldenValidationError(f"step 19 dispose_active_multitouch_and_sheet not clean: {s19}")


def reconcile_text(
    actual_text: str,
    expected_mbt_text: str,
    ref_text: str,
    ref_doc: Path,
    demo_mbt: Path,
) -> dict:
    check_demo_zero_ignore(demo_mbt)
    try:
        actual_obj = json.loads(actual_text)
    except json.JSONDecodeError as exc:
        raise GoldenValidationError(f"invalid actual JSON: {exc}") from exc
    expected_obj = json.loads(expected_mbt_text)

    verify_semantic_invariants(actual_obj)

    if actual_obj != expected_obj:
        if len(actual_obj.get("steps", [])) != len(expected_obj.get("steps", [])):
            raise GoldenValidationError(
                f"step count mismatch: actual={len(actual_obj.get('steps', []))} "
                f"expected={len(expected_obj.get('steps', []))}"
            )
        for idx, (a_step, e_step) in enumerate(
            zip(actual_obj["steps"], expected_obj["steps"]), 1
        ):
            if a_step != e_step:
                raise GoldenValidationError(
                    f"step {idx} ({e_step.get('step_name')}) mismatch vs MoonBit reference"
                )
        raise GoldenValidationError("top-level Q-03 golden trajectory field mismatch")

    if actual_text != expected_mbt_text:
        for idx, (al, el) in enumerate(
            zip(actual_text.splitlines(), expected_mbt_text.splitlines()), 1
        ):
            if al != el:
                raise GoldenValidationError(
                    f"canonical JSON line {idx} differs from src/ui_demos/nav_canvas_golden.mbt"
                )
        raise GoldenValidationError(
            "canonical JSON line count mismatch vs src/ui_demos/nav_canvas_golden.mbt"
        )

    if actual_text != ref_text:
        raise GoldenValidationError(f"actual JSON differs byte-for-byte from {ref_doc}")

    return actual_obj


def run_negative_mutation_qualification(
    ref_doc: Path, expected_mbt_text: str, ref_text: str, demo_mbt: Path
) -> None:
    base_obj = json.loads(ref_text)

    def mut_nav_cancel_corrupted(obj: dict) -> None:
        note = find_view(obj["steps"][8], "Detail Note Input")
        note["input_text"] = "LOST_DRAFT"

    def mut_canvas_probe_pixel(obj: dict) -> None:
        chart = find_view(obj["steps"][9], "Chart Canvas")
        for p in chart["canvas_probes"]:
            if p["name"] == "bar1_drag":
                p["rgba"] = "#00000000"

    def mut_last_primitive_not_cleared(obj: dict) -> None:
        chart = find_view(obj["steps"][13], "Chart Canvas")
        for p in chart["canvas_probes"]:
            if p["name"] == "bar2":
                p["rgba"] = "#10b981ff"

    def mut_multitouch_arbitration_dropped(obj: dict) -> None:
        obj["steps"][9]["pointer_arbitrations"] = [7, 7, 5, 1, 1]

    def mut_unknown_field_injected(obj: dict) -> None:
        obj["steps"][0]["unknown_extra_field"] = 123

    def mut_strictly_clean_false(obj: dict) -> None:
        obj["final_strictly_clean"] = False

    def mut_canvas_ref_diff_nonzero(obj: dict) -> None:
        chart = find_view(obj["steps"][9], "Chart Canvas")
        chart["canvas_ref_diff_pixels"] = 1

    mutations = [
        ("nav_cancel_state_corrupted", mut_nav_cancel_corrupted, False),
        ("canvas_probe_pixel_tampered", mut_canvas_probe_pixel, False),
        ("last_primitive_erase_residual", mut_last_primitive_not_cleared, False),
        ("multitouch_arbitration_tampered", mut_multitouch_arbitration_dropped, False),
        ("unknown_field_injected", mut_unknown_field_injected, True),
        ("strictly_clean_false", mut_strictly_clean_false, False),
        ("canvas_ref_diff_nonzero", mut_canvas_ref_diff_nonzero, False),
    ]

    for name, fn, expect_unknown in mutations:
        mutated = copy.deepcopy(base_obj)
        fn(mutated)
        try:
            verify_semantic_invariants(mutated)
        except GoldenValidationError as exc:
            if expect_unknown and exc.unknown_count <= 0:
                sys.exit(
                    f"FAIL mutation {name}: expected unknown_count > 0, got {exc.unknown_count} ({exc})"
                )
            print(f"  [PASS negative mutation rejected] {name}: {exc}")
            continue
        sys.exit(f"FAIL mutation {name}: was silently accepted instead of rejected!")

    # Also qualify non-comment ignore( rejection on a temporary mutated demo file.
    with tempfile.TemporaryDirectory() as td:
        bad_demo = Path(td) / "nav_canvas_demo_bad.mbt"
        bad_demo.write_text(
            demo_mbt.read_text(encoding="utf-8") + "\nfn _bad() -> Unit { ignore(1) }\n",
            encoding="utf-8",
        )
        try:
            check_demo_zero_ignore(bad_demo)
        except GoldenValidationError as exc:
            print(f"  [PASS negative mutation rejected] demo_ignore_call_injected: {exc}")
        else:
            sys.exit("FAIL mutation demo_ignore_call_injected: was silently accepted!")

    # Restore / verify original passes after all mutations.
    obj = reconcile_text(ref_text, expected_mbt_text, ref_text, ref_doc, demo_mbt)
    print(
        f"UI nav-and-canvas golden qualification passed: mutations_rejected={len(mutations) + 1} "
        f"restored_steps={len(obj['steps'])} demo_ignore_count=0 exact_match=1 failed=0 unknown=0"
    )


def main() -> None:
    ref_doc = Path("docs/composable-nav-and-canvas/reference/nav_canvas_golden_trajectory.json")
    golden_mbt = Path("src/ui_demos/nav_canvas_golden.mbt")
    demo_mbt = Path("src/ui_demos/nav_canvas_demo.mbt")

    if len(sys.argv) == 2 and sys.argv[1] == "--self-test-mutations":
        if not ref_doc.exists():
            sys.exit(f"missing authoritative reference file: {ref_doc}")
        expected_mbt_text = load_expected_from_moonbit(golden_mbt).strip()
        ref_text = ref_doc.read_text(encoding="utf-8").strip()
        run_negative_mutation_qualification(ref_doc, expected_mbt_text, ref_text, demo_mbt)
        return

    if len(sys.argv) not in (1, 2):
        sys.exit(
            "usage: check-ui-nav-canvas-golden.py [actual-golden-json-path | --self-test-mutations]"
        )

    if not ref_doc.exists():
        sys.exit(f"missing authoritative reference file: {ref_doc}")

    actual_path = Path(sys.argv[1]) if len(sys.argv) == 2 else ref_doc
    if not actual_path.exists():
        sys.exit(f"missing actual golden JSON file: {actual_path}")

    actual_text = actual_path.read_text(encoding="utf-8").strip()
    try:
        expected_mbt_text = load_expected_from_moonbit(golden_mbt).strip()
        ref_text = ref_doc.read_text(encoding="utf-8").strip()
        actual_obj = reconcile_text(actual_text, expected_mbt_text, ref_text, ref_doc, demo_mbt)
    except GoldenValidationError as exc:
        sys.exit(f"ERROR (unknown={exc.unknown_count}): {exc}")

    print(
        f"UI nav-and-canvas golden trajectory reconciled: steps={len(actual_obj['steps'])} "
        f"bytes={len(actual_text)} demo_ignore_count=0 exact_match=1 failed=0 unknown=0"
    )


if __name__ == "__main__":
    main()
