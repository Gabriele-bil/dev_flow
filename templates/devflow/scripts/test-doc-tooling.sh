#!/usr/bin/env bash
# test-doc-tooling.sh — Tests for validate-doc-coverage.sh, check-doc-impact.sh
# and docs-inventory.sh. Each test builds a throwaway repo shaped like this one
# (templates/devflow/… + docs/ + README.md) and runs a copy of the script there,
# since the scripts derive the repo root from their own location.
# Usage: bash templates/devflow/scripts/test-doc-tooling.sh
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PASS=0
FAIL=0
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi; }
assert_contains() { if printf '%s' "$2" | grep -qF -- "$3"; then pass "$1"; else fail "$1" "'$3' not in: $2"; fi; }
assert_not_contains() { if printf '%s' "$2" | grep -qF -- "$3"; then fail "$1" "'$3' unexpectedly in: $2"; else pass "$1"; fi; }

# setup — minimal fake repo where every component is documented
setup() {
  T=$(mktemp -d)
  local P="$T/templates/devflow"
  mkdir -p "$P/scripts" "$P/skills/devflow-alpha" "$P/agents" "$P/hooks/lib" "$P/hooks/tests" \
           "$P/references" "$P/adapters/demo/skills/demo-skill" "$P/evals/cases" \
           "$T/docs/flows" "$T/docs/adr" "$T/scripts/builders"
  cp "$SCRIPT_DIR/validate-doc-coverage.sh" "$SCRIPT_DIR/check-doc-impact.sh" \
     "$SCRIPT_DIR/docs-inventory.sh" "$P/scripts/"
  echo "---" > "$P/skills/devflow-alpha/SKILL.md"
  echo "# agent" > "$P/agents/helper.md"
  echo "# ref" > "$P/references/guide.md"
  echo "---" > "$P/adapters/demo/skills/demo-skill/SKILL.md"
  echo "#!/bin/bash" > "$P/hooks/do-thing.sh"
  echo "#!/bin/bash" > "$P/hooks/lib/util.sh"
  echo "#!/bin/bash" > "$P/hooks/tests/test-do-thing.sh"
  echo "{}" > "$P/evals/cases/one.json"
  echo "#!/bin/bash" > "$T/scripts/build.sh"
  echo "#!/bin/bash" > "$T/scripts/builders/build-x.sh"
  echo "# ADR" > "$T/docs/adr/0001-first.md"
  cat > "$P/hooks/hooks.json" <<'EOF'
{"hooks":{"PostToolUse":[{"matcher":"Write|Edit","hooks":[{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/do-thing.sh\"","async":true,"timeout":5}]}],
          "Stop":[{"hooks":[{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/do-thing.sh\""}]}]}}
EOF
  local scripts="validate-doc-coverage.sh check-doc-impact.sh docs-inventory.sh"
  cat > "$T/README.md" <<EOF
devflow.alpha helper guide.md demo-skill build.sh build-x.sh $scripts
EOF
  echo "devflow.alpha do-thing.sh pre-invocation.sh guide.md" > "$P/README.md"
  echo "do-thing.sh pre-invocation.sh" > "$T/docs/architecture.md"
  echo "Uses devflow.alpha" > "$T/docs/flows/01-overview.md"
  echo "helper" > "$T/docs/flows/06-agenti.md"
  echo "do-thing.sh pre-invocation.sh util.sh" > "$T/docs/flows/07-hooks.md"
  echo "$scripts" > "$T/docs/flows/09-build-distribuzione-qualita.md"
}
teardown() { rm -rf "$T"; }

run() { local s="$1"; shift; (cd "$T" && bash "templates/devflow/scripts/$s" "$@" 2>&1); }

git_init() {
  (cd "$T" && git init -q -b main && git config user.email t@example.com && git config user.name t \
    && git add -A && git commit -qm init) >/dev/null 2>&1
}

echo "── doc tooling scripts ─────────────────────────────────"

# ── validate-doc-coverage ────────────────────────────────────────────────────
setup
out=$(run validate-doc-coverage.sh); rc=$?
assert_eq "C1: fully documented fixture passes" "$rc" "0"
assert_contains "C1b: reports success" "$out" "every component documented"

mkdir -p "$T/templates/devflow/skills/devflow-beta"
out=$(run validate-doc-coverage.sh); rc=$?
assert_eq "C2: undocumented core skill fails" "$rc" "1"
assert_contains "C2b: names the missing skill" "$out" "missing skill 'devflow.beta'"
rm -rf "$T/templates/devflow/skills/devflow-beta"

echo "# a" > "$T/templates/devflow/agents/ghost.md"
out=$(run validate-doc-coverage.sh); rc=$?
assert_eq "C3: undocumented agent fails" "$rc" "1"
assert_contains "C3b: names the missing agent and doc" "$out" "docs/flows/06-agenti.md: missing agent 'ghost'"
rm "$T/templates/devflow/agents/ghost.md"

echo "#!/bin/bash" > "$T/templates/devflow/scripts/test-anything.sh"
out=$(run validate-doc-coverage.sh); rc=$?
assert_eq "C4: test-* scripts are not required in docs" "$rc" "0"

echo "#!/bin/bash" > "$T/templates/devflow/hooks/lib/newlib.sh"
out=$(run validate-doc-coverage.sh); rc=$?
assert_eq "C5: undocumented hook lib fails" "$rc" "1"
rm "$T/templates/devflow/hooks/lib/newlib.sh"

echo "All suites: 660 PASS" >> "$T/docs/flows/09-build-distribuzione-qualita.md"
out=$(run validate-doc-coverage.sh); rc=$?
assert_eq "C6: test-result snapshot fails" "$rc" "1"
assert_contains "C6b: points at file:line" "$out" "09-build-distribuzione-qualita.md:2: hardcoded test-result snapshot"
teardown

setup
out=$(run validate-doc-coverage.sh --bogus); rc=$?
assert_eq "C7: unknown option exits 64" "$rc" "64"
out=$(run validate-doc-coverage.sh -v); rc=$?
assert_contains "C8: --verbose prints requirement count" "$out" "checked "
teardown

# ── docs-inventory ───────────────────────────────────────────────────────────
setup
cat > "$T/docs/flows/01-overview.md" <<'EOF'
Uses devflow.alpha

<!-- generated:inventory-counts -->
stale
<!-- /generated:inventory-counts -->

<!-- generated:hooks-table -->
<!-- /generated:hooks-table -->
tail line
EOF
out=$(run docs-inventory.sh --check); rc=$?
assert_eq "I1: --check fails on stale block" "$rc" "1"
assert_contains "I1b: names the stale doc" "$out" "docs/flows/01-overview.md: generated block(s) stale"

out=$(run docs-inventory.sh); rc=$?
assert_eq "I2: regenerate exits 0" "$rc" "0"
doc=$(cat "$T/docs/flows/01-overview.md")
assert_contains "I2b: core skill count" "$doc" "| Core skills | 1 |"
assert_contains "I2c: handler count" "$doc" "| Hook handlers in \`hooks.json\` | 2 |"
assert_contains "I2d: event count" "$doc" "| Hook events in \`hooks.json\` | 2 |"
assert_contains "I2e: ADR count" "$doc" "| Plugin ADRs | 1 |"
assert_contains "I2f: scripts exclude tests" "$doc" "| Shared scripts (excl. tests) | 3 |"
assert_contains "I2g: matcher pipe escaped" "$doc" "| PostToolUse | \`Write\\|Edit\` | \`do-thing.sh\` | yes | 5 |"
assert_contains "I2h: no matcher / no timeout rendered as —" "$doc" "| Stop | — | \`do-thing.sh\` | no | — |"
assert_contains "I2i: text outside blocks preserved" "$doc" "tail line"
assert_not_contains "I2j: old block content removed" "$doc" "stale"

out=$(run docs-inventory.sh --check); rc=$?
assert_eq "I3: --check passes after regenerate" "$rc" "0"

before=$(cat "$T/docs/flows/01-overview.md")
run docs-inventory.sh >/dev/null
assert_eq "I4: regenerate is idempotent" "$(cat "$T/docs/flows/01-overview.md")" "$before"

mkdir -p "$T/templates/devflow/skills/devflow-beta"
out=$(run docs-inventory.sh --check); rc=$?
assert_eq "I5: new component makes block stale" "$rc" "1"
teardown

setup
printf '<!-- generated:nope -->\n<!-- /generated:nope -->\n' > "$T/docs/flows/02-x.md"
out=$(run docs-inventory.sh); rc=$?
assert_eq "I6: unknown block name fails" "$rc" "1"
assert_contains "I6b: names the unknown block" "$out" "unknown generated block 'nope'"
printf '<!-- generated:hooks-table -->\nno end\n' > "$T/docs/flows/02-x.md"
out=$(run docs-inventory.sh); rc=$?
assert_eq "I7: unclosed block fails" "$rc" "1"
assert_contains "I7b: reports missing close marker" "$out" "has no closing"
assert_eq "I7c: unclosed doc is left untouched" "$(cat "$T/docs/flows/02-x.md")" "$(printf '<!-- generated:hooks-table -->\nno end')"
out=$(run docs-inventory.sh --bogus); rc=$?
assert_eq "I8: unknown option exits 64" "$rc" "64"
teardown

# ── check-doc-impact ─────────────────────────────────────────────────────────
setup
cat > "$T/docs/flows/07-hooks.md" <<'EOF'
---
covers:
  - templates/devflow/hooks/**
  - "!templates/devflow/hooks/tests/**"
---
do-thing.sh pre-invocation.sh util.sh
EOF
git_init

out=$(run check-doc-impact.sh); rc=$?
assert_eq "D1: clean tree exits 0" "$rc" "0"
assert_contains "D1b: reports no changes" "$out" "no changes"

echo "# edit" >> "$T/templates/devflow/hooks/lib/util.sh"
out=$(run check-doc-impact.sh); rc=$?
assert_eq "D2: covered change without doc warns but exits 0" "$rc" "0"
assert_contains "D2b: names the stale doc" "$out" "docs/flows/07-hooks.md not updated"
assert_contains "D2c: lists the covered file" "$out" "templates/devflow/hooks/lib/util.sh"
out=$(run check-doc-impact.sh --strict); rc=$?
assert_eq "D3: --strict exits 1" "$rc" "1"
out=$(cd "$T" && GITHUB_ACTIONS=true bash templates/devflow/scripts/check-doc-impact.sh 2>&1)
assert_contains "D4: GitHub annotation emitted" "$out" "::warning file=docs/flows/07-hooks.md::"

echo "more" >> "$T/docs/flows/07-hooks.md"
out=$(run check-doc-impact.sh --strict); rc=$?
assert_eq "D5: doc updated in same change passes" "$rc" "0"
(cd "$T" && git checkout -q -- . )

echo "# t" >> "$T/templates/devflow/hooks/tests/test-do-thing.sh"
out=$(run check-doc-impact.sh --strict); rc=$?
assert_eq "D6: '!' exclusion ignores test changes" "$rc" "0"
(cd "$T" && git checkout -q -- . )

echo "#!/bin/bash" > "$T/templates/devflow/hooks/new-hook.sh"
out=$(run check-doc-impact.sh --strict); rc=$?
assert_eq "D7: untracked covered file is a finding" "$rc" "1"
rm "$T/templates/devflow/hooks/new-hook.sh"

echo "x" > "$T/templates/devflow/references/guide.md"
out=$(run check-doc-impact.sh --strict); rc=$?
assert_eq "D8: uncovered change passes" "$rc" "0"
(cd "$T" && git checkout -q -- . )

# --base mode: commit range
(cd "$T" && git checkout -qb feat && echo "# c" >> templates/devflow/hooks/do-thing.sh \
  && git commit -qam "change hook") >/dev/null 2>&1
out=$(run check-doc-impact.sh --base main --strict); rc=$?
assert_eq "D9: --base range finds stale doc" "$rc" "1"
(cd "$T" && echo "# d" >> templates/devflow/hooks/do-thing.sh \
  && git commit -qam "refactor hook" -m "Docs-Impact: none") >/dev/null 2>&1
out=$(run check-doc-impact.sh --base main --strict); rc=$?
assert_eq "D10: Docs-Impact: none opts out" "$rc" "0"
assert_contains "D10b: reports skip" "$out" "skipped"

out=$(run check-doc-impact.sh --base no-such-ref); rc=$?
assert_eq "D11: unknown ref exits 64" "$rc" "64"
out=$(run check-doc-impact.sh --base); rc=$?
assert_eq "D12: --base without ref exits 64" "$rc" "64"
teardown

setup
out=$(run check-doc-impact.sh); rc=$?
assert_eq "D13: outside a git repo exits 64" "$rc" "64"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
