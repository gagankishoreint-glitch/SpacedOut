#!/usr/bin/env bash
set -euo pipefail

repo="gagankishoreint-glitch/SpacedOut"
issues_file="$(cd "$(dirname "$0")/.." && pwd)/docs/issues/ISSUES.md"
dry_run="${DRY_RUN:-0}"

if [[ ! -f "$issues_file" ]]; then
  echo "Issue source not found: $issues_file" >&2
  exit 1
fi
command -v gh >/dev/null || { echo "gh CLI is required." >&2; exit 1; }
command -v jq >/dev/null || { echo "jq is required." >&2; exit 1; }

labels=(
  bug enhancement ux privacy docs ci tests adaptive distribution accessibility
  needs-mac-verify severity:major severity:minor
)
milestones=(
  "P0 Safety net" "P1 Correctness" "P2 Honest outcomes" "P3 Honest stats"
  "P4 Adaptive model" "P5 Adaptive actions" "P6 Trust and distribution" "UX and growth"
)

run_or_print() {
  if [[ "$dry_run" == "1" ]]; then
    printf 'DRY RUN:'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

ensure_label() {
  local label="$1" color="6f42c1"
  if [[ "$dry_run" == "1" ]]; then
    printf 'DRY RUN: ensure label %q\n' "$label"
    return
  fi
  local existing
  existing="$(gh label list --repo "$repo" --json name --jq '.[].name')"
  if ! grep -Fxq "$label" <<<"$existing"; then
    gh label create "$label" --repo "$repo" --color "$color" --description "SpacedOut issue tracking" || true
  fi
}

ensure_milestone() {
  local title="$1" existing
  if [[ "$dry_run" == "1" ]]; then
    printf 'DRY RUN: ensure milestone %q\n' "$title"
    return
  fi
  existing="$(gh api --paginate "repos/$repo/milestones?state=all&per_page=100" --jq '.[].title')"
  if ! grep -Fxq "$title" <<<"$existing"; then
    gh api --method POST "repos/$repo/milestones" -f "title=$title" >/dev/null
  fi
}

for label in "${labels[@]}"; do ensure_label "$label"; done
for milestone in "${milestones[@]}"; do ensure_milestone "$milestone"; done

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

titles_file="$tmpdir/titles"
awk '/^Title: / { sub(/^Title: /, ""); print }' "$issues_file" >"$titles_file"

while IFS= read -r title; do
  [[ -n "$title" ]] || continue
  labels_line="$(awk -v title="$title" '
    $0 == "Title: " title { active=1; next }
    active && /^Labels: / { sub(/^Labels: /, ""); print; exit }
    active && /^## Issue / { exit }
  ' "$issues_file")"
  milestone="$(awk -v title="$title" '
    $0 == "Title: " title { active=1; next }
    active && /^Milestone: / { sub(/^Milestone: /, ""); print; exit }
    active && /^## Issue / { exit }
  ' "$issues_file")"

  body_file="$tmpdir/body.md"
  awk -v title="$title" '
    $0 == "Title: " title { active=1; next }
    active && /^### Summary$/ { body=1 }
    active && /^## Issue / { exit }
    active && body { print }
  ' "$issues_file" >"$body_file"

  if [[ "$dry_run" == "1" ]]; then
    printf 'DRY RUN: issue %q | labels=%q | milestone=%q\n' "$title" "$labels_line" "$milestone"
    continue
  fi

  existing_titles="$(gh issue list --repo "$repo" --state all --search "$title in:title" --limit 1000 --json title --jq '.[].title')"
  if grep -Fxq -- "$title" <<<"$existing_titles"; then
    printf 'Skipping existing issue: %s\n' "$title"
    continue
  fi

  gh issue create --repo "$repo" --title "$title" --body-file "$body_file" \
    --label "$labels_line" --milestone "$milestone"
done <"$titles_file"
