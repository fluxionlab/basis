#!/usr/bin/env python3
"""Reconcile native host 15-step showcase golden JSON against VirtualMobileHost reference."""
import json
from pathlib import Path
import sys


def load_expected_from_moonbit(golden_mbt: Path) -> str:
    lines = []
    in_fn = False
    for raw in golden_mbt.read_text(encoding='utf-8').splitlines():
        if 'pub fn showcase_golden_expected_json() -> String {' in raw:
            in_fn = True
            continue
        if not in_fn:
            continue
        stripped = raw.lstrip()
        if stripped.startswith('#|'):
            lines.append(stripped[2:])
        elif lines and stripped == 'expected':
            break
    if not lines:
        sys.exit(f'failed to extract expected golden JSON from {golden_mbt}')
    return '\n'.join(lines)


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit('usage: check-ui-golden.py <actual-golden-json-path>')
    actual_path = Path(sys.argv[1])
    actual_text = actual_path.read_text(encoding='utf-8').strip()

    expected_mbt_text = load_expected_from_moonbit(Path('src/ui_demos/golden.mbt')).strip()
    actual_obj = json.loads(actual_text)
    expected_obj = json.loads(expected_mbt_text)

    if actual_obj != expected_obj:
        if len(actual_obj.get('steps', [])) != len(expected_obj.get('steps', [])):
            sys.exit(
                f'step count mismatch: actual={len(actual_obj.get("steps", []))} '
                f'expected={len(expected_obj.get("steps", []))}'
            )
        for idx, (a_step, e_step) in enumerate(zip(actual_obj['steps'], expected_obj['steps']), 1):
            if a_step != e_step:
                sys.exit(
                    f'step {idx} ({e_step.get("step_name")}) mismatch:\n'
                    f'actual={json.dumps(a_step, sort_keys=True)}\n'
                    f'expected={json.dumps(e_step, sort_keys=True)}'
                )
        sys.exit('top-level golden trajectory field mismatch')

    if actual_text != expected_mbt_text:
        for idx, (al, el) in enumerate(zip(actual_text.splitlines(), expected_mbt_text.splitlines()), 1):
            if al != el:
                sys.exit(f'canonical JSON line {idx} differs:\nactual={al}\nexpected={el}')
        sys.exit('canonical JSON line count mismatch')

    ref_doc = Path('docs/composable-viewctx-spine/reference/showcase_golden_trajectory.json')
    if ref_doc.exists():
        ref_text = ref_doc.read_text(encoding='utf-8').strip()
        if actual_text != ref_text:
            sys.exit(f'actual JSON differs from {ref_doc}')

    steps = actual_obj['steps']
    if len(steps) != 15:
        sys.exit(f'expected 15 golden steps, got {len(steps)}')
    if not (actual_obj['final_app_clean'] and actual_obj['final_old_pool_clean'] and actual_obj['final_new_pool_clean']):
        sys.exit('final clean flags not all true')

    print(
        f'UI golden trajectory reconciled: steps={len(steps)} bytes={len(actual_text)} '
        f'exact_match=1 failed=0 unknown=0'
    )


if __name__ == '__main__':
    main()
