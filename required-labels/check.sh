#!/usr/bin/env bash
#
# required-labels — fail unless a pull request carries the required labels.
#
# The pull request's labels are read from the event payload, so this needs no
# API token and behaves the same on GitHub Actions and Gitea Actions.
#
# Inputs (environment):
#   RL_LABELS     Required labels, one per line or comma-separated. Empty, or the
#                 literal "disabled", makes the check pass.
#   RL_MODE       any | all | exactly      (default: any)
#   RL_COUNT      Number of matches for mode=exactly (default: 1)
#   RL_USE_REGEX  true | false             (default: false)
#   RL_MESSAGE    Extra text appended to the failure output.
#
set -euo pipefail

mode="${RL_MODE:-any}"
count="${RL_COUNT:-1}"
use_regex="${RL_USE_REGEX:-false}"
custom_message="${RL_MESSAGE:-}"
required_raw="${RL_LABELS:-}"

emit_output() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    printf 'labels=%s\n' "$1" >> "$GITHUB_OUTPUT"
  fi
}

pass() {
  echo "Required labels check: PASS - $1"
  emit_output "${matched_csv:-}"
  exit 0
}

fail() {
  echo "Required labels check: FAIL - $1" >&2
  echo "Pull request labels: ${pr_csv:-<none>}" >&2
  echo "Required (mode=${mode}): ${required_csv:-<none>}" >&2
  if [ -n "$custom_message" ]; then
    echo "$custom_message" >&2
  fi
  echo "::error::$1" >&2
  exit 1
}

# --- parse the required labels (newline- and comma-separated) ---
required=()
while IFS= read -r line || [ -n "$line" ]; do
  IFS=',' read -r -a parts <<< "$line"
  for part in "${parts[@]}"; do
    part="$(printf '%s' "$part" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [ -n "$part" ] && required+=("$part")
  done
done <<< "$required_raw"

required_csv="$(IFS=,; echo "${required[*]:-}")"

# Nothing configured, or an explicit opt-out -> pass (fail-open, documented).
if [ "${#required[@]}" -eq 0 ]; then
  pass "no required labels configured"
fi
if [ "${#required[@]}" -eq 1 ] && [ "${required[0],,}" = "disabled" ]; then
  pass "'disabled' sentinel set"
fi

# --- read the pull request's labels from the event payload ---
event_path="${GITHUB_EVENT_PATH:-}"
if [ -z "$event_path" ] || [ ! -f "$event_path" ]; then
  echo "::error::GITHUB_EVENT_PATH is not set or does not exist; cannot read pull request labels." >&2
  exit 1
fi

extract_labels() {
  if command -v jq >/dev/null 2>&1; then
    jq -r '(.pull_request.labels // [])[] | if type == "object" then .name else . end' "$event_path"
  elif command -v python3 >/dev/null 2>&1; then
    python3 - "$event_path" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)
for label in (data.get("pull_request") or {}).get("labels") or []:
    name = label.get("name") if isinstance(label, dict) else label
    if name:
        print(name)
PY
  else
    echo "::error::Neither jq nor python3 is available to parse the event payload." >&2
    exit 1
  fi
}

pr_labels=()
while IFS= read -r label; do
  [ -n "$label" ] && pr_labels+=("$label")
done < <(extract_labels)

pr_csv="$(IFS=,; echo "${pr_labels[*]:-}")"

# --- match required entries against the PR labels (case-insensitive) ---
matched=()
if [ "$use_regex" = "true" ]; then
  for req in "${required[@]}"; do
    for label in "${pr_labels[@]}"; do
      if printf '%s' "$label" | grep -Eiq -- "$req"; then
        matched+=("$req")
        break
      fi
    done
  done
else
  for req in "${required[@]}"; do
    for label in "${pr_labels[@]}"; do
      if [ "${label,,}" = "${req,,}" ]; then
        matched+=("$req")
        break
      fi
    done
  done
fi

matched_csv="$(IFS=,; echo "${matched[*]:-}")"

# --- decide ---
case "$mode" in
  any)
    if [ "${#matched[@]}" -ge 1 ]; then
      pass "at least one required label is present (${matched_csv})"
    fi
    fail "none of the required labels are present"
    ;;
  all)
    if [ "${#matched[@]}" -eq "${#required[@]}" ]; then
      pass "all required labels are present (${matched_csv})"
    fi
    fail "not all required labels are present (matched ${#matched[@]}/${#required[@]})"
    ;;
  exactly)
    if ! [[ "$count" =~ ^[0-9]+$ ]]; then
      echo "::error::mode=exactly needs a numeric count, got '$count'." >&2
      exit 1
    fi
    if [ "${#matched[@]}" -eq "$count" ]; then
      pass "exactly ${count} required label(s) present (${matched_csv})"
    fi
    fail "expected exactly ${count} required label(s), found ${#matched[@]}"
    ;;
  *)
    echo "::error::Unknown mode '$mode' (expected any, all or exactly)." >&2
    exit 1
    ;;
esac
