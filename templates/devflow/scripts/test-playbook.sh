#!/usr/bin/env bash
# test-playbook.sh — Behavioral tests for playbook.sh (ADR 0036).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PLAYBOOK_SH="$SCRIPT_DIR/playbook.sh"
TEMPLATE="$PLUGIN_ROOT/assets/PLAYBOOK.template.md"

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL: $label — expected '$expected', got '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local label="$1" needle="$2" haystack="$3"
  if printf '%s' "$haystack" | grep -qF -- "$needle"; then
    PASS=$((PASS + 1))
  else
    echo "FAIL: $label — expected to contain '$needle'" >&2
    printf '  actual: %s\n' "$haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_not_contains() {
  local label="$1" needle="$2" haystack="$3"
  if printf '%s' "$haystack" | grep -qF -- "$needle"; then
    echo "FAIL: $label — did NOT expect to contain '$needle'" >&2
    FAIL=$((FAIL + 1))
  else
    PASS=$((PASS + 1))
  fi
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cd "$TMP"
git init -q
git config user.email test@example.com
git config user.name Test

# 1. Missing playbook
out=$(bash "$PLAYBOOK_SH" stats)
assert_eq "stats without file" "playbook: none" "$out"
q0=$(bash "$PLAYBOOK_SH" query --paths src/foo.ts --step implement)
assert_eq "query without file is empty" "" "$q0"

# 2. Seed from template & add entries
mkdir -p devflow
sed 's/{{DATE}}/2026-04-01/g' "$TEMPLATE" > devflow/playbook.md

bash "$PLAYBOOK_SH" add \
  --title "Missing rate-limit middleware on public POST routes" \
  --scope "src/api/*.ts" \
  --steps "plan, implement, ship" \
  --domain "backend" \
  --status "active" \
  --anti-pattern "Defining router.post without expressRateLimit" \
  --why "Allows brute-force bursts" \
  --fix "Wrap with \`rateLimit\` from src/middleware/rate-limit.ts" \
  --seen "2026-04-01 feature 001 (review)" >/dev/null

bash "$PLAYBOOK_SH" add \
  --title "Unbounded SQL query in repository list" \
  --scope "src/db/**" \
  --steps "implement, ship" \
  --domain "db" \
  --status "active" \
  --anti-pattern "findAll() without LIMIT" \
  --fix "Pass \`limit\` option in src/db/paginate.ts" \
  --seen "2026-04-01 feature 002 (review)" >/dev/null

out_lint=$(bash "$PLAYBOOK_SH" lint)
assert_contains "lint passes" "playbook lint: ok" "$out_lint"

# 3. Query filtering by path, step, domain, max, format
q_api=$(bash "$PLAYBOOK_SH" query --paths src/api/users.ts --step implement --max 5 --format brief)
assert_contains "query path match includes AP-001" "AP-001" "$q_api"
assert_contains "query brief has citation tag" "[playbook:AP-001]" "$q_api"

q_db_full=$(bash "$PLAYBOOK_SH" query --domain db --step ship --format full)
assert_contains "query domain match includes AP-002" "### AP-002" "$q_db_full"
assert_contains "query full includes Anti-pattern" "**Anti-pattern:**" "$q_db_full"

q_max1=$(bash "$PLAYBOOK_SH" query --paths src/api/users.ts --domain db --step implement --max 1)
line_cnt=$(printf '%s\n' "$q_max1" | grep -c '^• AP-')
assert_eq "query --max 1 returns 1 line" "1" "$line_cnt"

# 4. Retired entry is excluded from query
bash "$PLAYBOOK_SH" status AP-002 retired --reason "Migrated to Prisma paginate" >/dev/null
q_retired=$(bash "$PLAYBOOK_SH" query --paths src/db/users.ts --step implement)
assert_not_contains "retired entry excluded" "AP-002" "$q_retired"

# 5. Jaccard match & dedup via add -> increments Seen instead of adding AP-003
m_id=$(bash "$PLAYBOOK_SH" match --title "Missing rate-limit middleware on public POST routes" --scope "src/api/*.ts")
assert_eq "match exact returns AP-001" "AP-001" "$m_id"

out_dup=$(bash "$PLAYBOOK_SH" add \
  --title "Rate-limit middleware missing on public POST routes" \
  --scope "src/api/*.ts" \
  --anti-pattern "dup" \
  --fix "See \`rateLimit\`" \
  --seen "2026-04-02 feature 003 (review)")
assert_contains "dedup updates Seen count" "Seen → 2" "$out_dup"
assert_contains "dedup file has Seen: 2" "**Seen:** 2" "$(cat devflow/playbook.md)"
stats_after_dup=$(bash "$PLAYBOOK_SH" stats)
assert_contains "still 2 entries after dedup" "Playbook: 2 entries" "$stats_after_dup"

# 6. Recurrence emits telemetry event
out_rec=$(bash "$PLAYBOOK_SH" recurrence AP-001 --feature 004)
assert_contains "recurrence emits message" "recurrence recorded for AP-001" "$out_rec"
if command -v jq >/dev/null 2>&1; then
  assert_contains "recurrence telemetry logged" "\"playbook.recurrence\"" "$(cat .devflow-metrics/playbook.jsonl)"
fi

# 7. Candidate cap (3 per feature)
for n in 1 2 3 4; do
  res=$(bash "$PLAYBOOK_SH" add \
    --title "Unique pitfall number $n in feature 010" \
    --scope "src/mod$n/*.ts" \
    --status "candidate" \
    --anti-pattern "pattern $n" \
    --fix "Use \`helper$n\`" \
    --seen "2026-04-03 feature 010 (ship)" \
    --feature "010")
  if [ "$n" -eq 4 ]; then
    assert_contains "4th candidate capped" "candidate cap (3/feature) reached" "$res"
  fi
done

# Verify telemetry file emitted when jq is available
if command -v jq >/dev/null 2>&1; then
  assert_eq "playbook telemetry jsonl exists" "yes" "$( [ -f .devflow-metrics/playbook.jsonl ] && echo yes || echo no )"
fi

# 8. Renumber sequential IDs after manual gap
cat >> devflow/playbook.md <<'EOF'

### AP-019 — Gap entry
- **Status:** active
- **Scope:** `src/gap/*.ts` · steps: implement · domain: backend
- **Seen:** 1 — 2026-04-04 feature 011 (review)
- **Anti-pattern:** Gap pattern
- **Fix:** Use `safeGap()`
EOF
bash "$PLAYBOOK_SH" renumber >/dev/null
assert_not_contains "AP-019 renumbered away" "AP-019" "$(cat devflow/playbook.md)"
assert_contains "AP-006 created by renumber" "### AP-006 — Gap entry" "$(cat devflow/playbook.md)"

# 9. Lint catches vague Fix and invalid Scope
cat >> devflow/playbook.md <<'EOF'

### AP-007 — Vague pitfall
- **Status:** active
- **Scope:** everywhere · steps: implement · domain: any
- **Seen:** 1 — 2026-04-05 manual
- **Anti-pattern:** Bad code
- **Fix:** Be careful next time
EOF
set +e
lint_bad=$(bash "$PLAYBOOK_SH" lint 2>&1)
rc=$?
set -e
assert_eq "lint exits 2 on bad entry" "2" "$rc"
assert_contains "lint flags scope" "Scope must include a concrete path/glob" "$lint_bad"
assert_contains "lint flags fix" "Fix must name a concrete path or" "$lint_bad"

echo "test-playbook: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
