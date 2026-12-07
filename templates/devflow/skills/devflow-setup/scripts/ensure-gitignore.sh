#!/usr/bin/env bash
# ensure-gitignore.sh — Ensure devflow runtime files (state, metrics, handoffs, test-author markers) are gitignored
# Usage: bash ensure-gitignore.sh [gitignore-path]
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: ensure-gitignore.sh [path/to/.gitignore]
Idempotently appends .devflow-state.json, .devflow-metrics/, handoff.md and test-author markers to .gitignore (requires git repo when creating).
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

GI="${1:-.gitignore}"
DIR=$(dirname "$GI")

if [ ! -f "$GI" ]; then
  if git -C "$DIR" rev-parse --git-dir >/dev/null 2>&1 || [ -d "$DIR/.git" ]; then
    : > "$GI"
  else
    echo "Not a git repo and no .gitignore — skipping."
    exit 0
  fi
fi

add_entry() {
  local entry="$1" comment="$2"
  if ! grep -qxF "$entry" "$GI" 2>/dev/null; then
    [ -s "$GI" ] && printf '\n' >> "$GI"
    printf '%s\n%s\n' "$comment" "$entry" >> "$GI"
  fi
}

add_entry ".devflow-state.json" "# devflow runtime state"
add_entry ".devflow-metrics/" "# devflow local telemetry"
add_entry "devflow/**/handoff.md" "# devflow session handoffs and test-author markers (never committed)"
add_entry "devflow/**/.handoffs/" "# devflow handoff archive"
add_entry "devflow/**/.test-owned" "# devflow test-author ownership list"
add_entry "devflow/**/.test-barrier.*" "# devflow test-author barrier markers"

# D11: verify tracked documentation paths are not accidentally gitignored
DOC_WARN=0
for pat in "devflow" "devflow/" "devflow/**" "*.md" "ARCHITECTURE.md" "DESIGN.md" "PRODUCT.md" ".impeccable/design.json"; do
  if grep -qxF "$pat" "$GI" 2>/dev/null; then
    echo "WARN: $GI excludes '$pat' — remove this rule so DevFlow docs and indexes stay versioned in git (D11)." >&2
    DOC_WARN=$((DOC_WARN + 1))
  fi
done
echo "Verified $GI"
