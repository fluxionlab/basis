#!/usr/bin/env bash
set -euo pipefail

TARGET_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
mkdir -p "$TARGET_ROOT/.deps"

HUB_OR_REPO_PARENT=""
if git -C "$TARGET_ROOT" rev-parse --git-common-dir >/dev/null 2>&1; then
  COMMON_GIT_DIR="$(cd "$TARGET_ROOT" && cd "$(git rev-parse --git-common-dir)" && pwd)"
  HUB_OR_REPO_PARENT="$(cd "$COMMON_GIT_DIR/../.." && pwd)"
fi

link_dep() {
  local name="$1"
  local env_override="$2"

  local dep_path="$TARGET_ROOT/.deps/$name"
  if [[ -n "$env_override" ]]; then
    if [[ ! -f "$env_override/moon.mod" ]]; then
      echo "error: override directory '$env_override' for fluxionlab/$name does not contain moon.mod" >&2
      exit 1
    fi
    local override_physical=""
    override_physical="$(cd "$env_override" && pwd -P)"
    if [[ -d "$dep_path" && ! -L "$dep_path" ]]; then
      local existing_physical=""
      existing_physical="$(cd "$dep_path" && pwd -P)"
      if [[ "$existing_physical" == "$override_physical" ]]; then
        return 0
      fi
      echo "error: '$dep_path' is an existing real directory ($existing_physical) that differs from override '$override_physical'" >&2
      exit 1
    fi
    ln -sfn "$override_physical" "$dep_path"
    return 0
  fi

  if [[ -L "$dep_path" ]]; then
    local link_target=""
    link_target="$(readlink "$dep_path" || true)"
    local resolved_target=""
    if [[ -d "$dep_path" ]]; then
      resolved_target="$(cd "$dep_path" 2>/dev/null && pwd -P || true)"
    fi
    if [[ "$link_target" != */_build/* && "$resolved_target" != */_build/* && -d "$dep_path" && -f "$dep_path/moon.mod" ]]; then
      return 0
    fi
  elif [[ -d "$dep_path" && -f "$dep_path/moon.mod" ]]; then
    return 0
  fi

  local candidates=()
  if [[ -n "${DELTA_DIR:-}" ]]; then
    local delta_parent=""
    delta_parent="$(dirname "$DELTA_DIR")"
    candidates+=(
      "$delta_parent/$name"
      "$delta_parent/$name/main"
    )
  fi
  candidates+=(
    "$TARGET_ROOT/../.deps/$name"
    "$TARGET_ROOT/../../.deps/$name"
    "$TARGET_ROOT/../$name"
    "$TARGET_ROOT/../$name/main"
    "$TARGET_ROOT/../../$name"
    "$TARGET_ROOT/../../$name/main"
  )
  if [[ -n "$HUB_OR_REPO_PARENT" ]]; then
    candidates+=(
      "$HUB_OR_REPO_PARENT/$name"
      "$HUB_OR_REPO_PARENT/$name/main"
    )
  fi

  local resolved=""
  for candidate in "${candidates[@]}"; do
    if [[ -f "$candidate/moon.mod" ]]; then
      local physical=""
      physical="$(cd "$candidate" && pwd -P)"
      if [[ "$physical" != */_build/* ]]; then
        resolved="$physical"
        break
      fi
    fi
  done

  if [[ -z "$resolved" ]]; then
    echo "error: cannot locate fluxionlab/$name checkout (place $name or $name/main as sibling in workspace/hub)" >&2
    exit 1
  fi

  if [[ -d "$dep_path" && ! -L "$dep_path" ]]; then
    echo "error: '$dep_path' is an existing real directory without moon.mod; refusing to link inside it" >&2
    exit 1
  fi
  ln -sfn "$resolved" "$dep_path"
}

link_dep "delta" "${DELTA_DIR:-}"
link_dep "layout" "${LAYOUT_DIR:-}"
link_dep "locus" "${LOCUS_DIR:-}"
link_dep "headless" "${HEADLESS_DIR:-}"
