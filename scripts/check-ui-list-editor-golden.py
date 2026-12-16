#!/usr/bin/env python3
"""Reconcile Q-02 18-step list-editor golden JSON against MoonBit reference.

Usage:
  check-ui-list-editor-golden.py                         # Verify reference JSON vs src/ui_demos/list_editor_golden.mbt
  check-ui-list-editor-golden.py <actual-golden-json>    # Reconcile actual host JSON vs reference & MoonBit
"""
import json
from pathlib import Path
import sys


EXPECTED_STEP_NAMES = [
    "initial_mount",
    "idle_frame",
    "pinyin_composing_start",
    "reorder_while_composing",
    "grow_row0_above_composing",
    "external_write_while_composing",
    "scroll_offscreen_pinned",
    "head_insert_anchor_compensate",
    "scroll_back_to_top",
    "pinyin_commit_discard_stale",
    "otp_input_verified",
    "scroll_to_mid",
    "reject_head_insert",
    "resync_after_reject",
    "edit_after_reject_same_host",
    "reconnect_host2",
    "post_reconnect_input_v1",
    "dispose_clean",
]

REQUIRED_TOP_KEYS = {
    "final_app_clean",
    "final_old_pool_clean",
    "final_new_pool_clean",
    "steps",
}


def load_expected_from_moonbit(golden_mbt: Path) -> str:
    if not golden_mbt.exists():
        sys.exit(f"missing MoonBit golden reference source: {golden_mbt}")
    lines = []
    in_fn = False
    for raw in golden_mbt.read_text(encoding="utf-8").splitlines():
        if "pub fn list_editor_golden_expected_json() -> String {" in raw:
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
        sys.exit(f"failed to extract expected Q-02 golden JSON from {golden_mbt}")
    return "\n".join(lines)


def find_view(step: dict, label: str):
    for v in step.get("views", []):
        if v.get("a11y_label") == label:
            return v
    return None


def verify_semantic_invariants(obj: dict) -> None:
    keys = set(obj.keys())
    unknown_keys = keys - REQUIRED_TOP_KEYS
    missing_keys = REQUIRED_TOP_KEYS - keys
    if unknown_keys or missing_keys:
        sys.exit(
            f"top-level schema mismatch: missing={sorted(missing_keys)} unknown={sorted(unknown_keys)}"
        )

    if not (
        obj["final_app_clean"] is True
        and obj["final_old_pool_clean"] is True
        and obj["final_new_pool_clean"] is True
    ):
        sys.exit(
            f"final clean flags not all true: app={obj['final_app_clean']} "
            f"old_pool={obj['final_old_pool_clean']} new_pool={obj['final_new_pool_clean']}"
        )

    steps = obj["steps"]
    if not isinstance(steps, list) or len(steps) != len(EXPECTED_STEP_NAMES):
        sys.exit(
            f"expected {len(EXPECTED_STEP_NAMES)} golden steps, got "
            f"{len(steps) if isinstance(steps, list) else type(steps).__name__}"
        )

    for idx, (step, expected_name) in enumerate(zip(steps, EXPECTED_STEP_NAMES), 1):
        if step.get("step_name") != expected_name:
            sys.exit(
                f"step {idx} name mismatch: actual={step.get('step_name')!r} expected={expected_name!r}"
            )
        if step.get("pool_violations") != 0:
            sys.exit(f"step {idx} ({expected_name}) has pool_violations={step.get('pool_violations')}")
        active_views = step.get("active_views")
        if not isinstance(active_views, int) or active_views < 0 or active_views >= 160:
            sys.exit(f"step {idx} ({expected_name}) active_views out of constant bound: {active_views}")
        if active_views != len(step.get("views", [])):
            sys.exit(
                f"step {idx} ({expected_name}) active_views={active_views} != len(views)={len(step.get('views', []))}"
            )
        vl = find_view(step, "Main Virtual List")
        if idx < 18:
            if vl is None:
                sys.exit(f"step {idx} ({expected_name}) missing Main Virtual List")
            if len(vl.get("children", [])) > 14:
                sys.exit(
                    f"step {idx} ({expected_name}) Main Virtual List children={len(vl['children'])} exceeds window bound 14"
                )

    # Verify Input 1 identity, composing marked range, selection, and focus across steps 3..9
    inp1_s1 = find_view(steps[0], "Input 1")
    if inp1_s1 is None:
        sys.exit("step 1 missing Input 1")
    inp1_id = inp1_s1["view_id"]
    for step_idx in range(2, 9):
        step = steps[step_idx]
        inp1 = find_view(step, "Input 1")
        if inp1 is None:
            sys.exit(f"step {step_idx + 1} ({step['step_name']}) lost pinned Input 1")
        if (
            inp1.get("view_id") != inp1_id
            or inp1.get("input_text") != "你好ni'hao"
            or inp1.get("input_sel_start") != 8
            or inp1.get("input_sel_end") != 8
            or inp1.get("input_marked_start") != 2
            or inp1.get("input_marked_end") != 8
            or inp1.get("input_focused") is not True
        ):
            sys.exit(f"step {step_idx + 1} ({step['step_name']}) Input 1 composing state corrupted: {inp1}")

    # Step 10: committed text, marked cleared, stale write discarded
    inp1_s10 = find_view(steps[9], "Input 1")
    if (
        inp1_s10 is None
        or inp1_s10.get("view_id") != inp1_id
        or inp1_s10.get("input_text") != "你好世界"
        or inp1_s10.get("input_marked_start") != -1
        or inp1_s10.get("input_marked_end") != -1
        or inp1_s10.get("input_version") != 2
    ):
        sys.exit(f"step 10 Input 1 commit mismatch: {inp1_s10}")

    # Step 16..17: reconnect version reset (0) -> post-reconnect input (1), OneTimeCode preserved
    inp2_s16 = find_view(steps[15], "Input 2")
    if (
        inp2_s16 is None
        or inp2_s16.get("input_autofill") != "OneTimeCode"
        or inp2_s16.get("input_version") != 0
        or inp2_s16.get("input_focused") is not True
    ):
        sys.exit(f"step 16 reconnect Input 2 mismatch: {inp2_s16}")
    inp2_s17 = find_view(steps[16], "Input 2")
    if (
        inp2_s17 is None
        or inp2_s17.get("input_autofill") != "OneTimeCode"
        or inp2_s17.get("input_text") != "998877"
        or inp2_s17.get("input_version") != 1
    ):
        sys.exit(f"step 17 post-reconnect Input 2 mismatch: {inp2_s17}")

    # Step 18: dispose_clean completely zeroed
    s18 = steps[17]
    if (
        s18.get("accepted") is not True
        or s18.get("active_views") != 0
        or s18.get("active_text_pool_entries") != 0
        or s18.get("pool_violations") != 0
        or s18.get("views") != []
    ):
        sys.exit(f"step 18 dispose_clean not clean: {s18}")


def main() -> None:
    if len(sys.argv) not in (1, 2):
        sys.exit("usage: check-ui-list-editor-golden.py [actual-golden-json-path]")

    ref_doc = Path("docs/composable-list-and-editor/reference/list_editor_golden_trajectory.json")
    if not ref_doc.exists():
        sys.exit(f"missing authoritative reference file: {ref_doc}")

    actual_path = Path(sys.argv[1]) if len(sys.argv) == 2 else ref_doc
    if not actual_path.exists():
        sys.exit(f"missing actual golden JSON file: {actual_path}")

    actual_text = actual_path.read_text(encoding="utf-8").strip()
    expected_mbt_text = load_expected_from_moonbit(Path("src/ui_demos/list_editor_golden.mbt")).strip()
    ref_text = ref_doc.read_text(encoding="utf-8").strip()

    try:
        actual_obj = json.loads(actual_text)
    except json.JSONDecodeError as exc:
        sys.exit(f"invalid actual JSON in {actual_path}: {exc}")
    expected_obj = json.loads(expected_mbt_text)

    verify_semantic_invariants(actual_obj)

    if actual_obj != expected_obj:
        if len(actual_obj.get("steps", [])) != len(expected_obj.get("steps", [])):
            sys.exit(
                f"step count mismatch: actual={len(actual_obj.get('steps', []))} "
                f"expected={len(expected_obj.get('steps', []))}"
            )
        for idx, (a_step, e_step) in enumerate(
            zip(actual_obj["steps"], expected_obj["steps"]), 1
        ):
            if a_step != e_step:
                sys.exit(
                    f"step {idx} ({e_step.get('step_name')}) mismatch:\n"
                    f"actual_keys={sorted(a_step.keys())}\n"
                    f"expected_keys={sorted(e_step.keys())}\n"
                    f"actual_views={a_step.get('active_views')} expected_views={e_step.get('active_views')}"
                )
        sys.exit("top-level Q-02 golden trajectory field mismatch")

    if actual_text != expected_mbt_text:
        for idx, (al, el) in enumerate(
            zip(actual_text.splitlines(), expected_mbt_text.splitlines()), 1
        ):
            if al != el:
                sys.exit(f"canonical JSON line {idx} differs from src/ui_demos/list_editor_golden.mbt")
        sys.exit("canonical JSON line count mismatch vs src/ui_demos/list_editor_golden.mbt")

    if actual_text != ref_text:
        sys.exit(f"actual JSON differs byte-for-byte from {ref_doc}")

    print(
        f"UI list-editor golden trajectory reconciled: steps={len(actual_obj['steps'])} "
        f"bytes={len(actual_text)} exact_match=1 failed=0 unknown=0"
    )


if __name__ == "__main__":
    main()
