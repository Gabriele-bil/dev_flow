#!/usr/bin/env bash
# fixtures/project.sh — shared test helper. Source it, then call
# df_fixture_project <dir> to turn <dir> into a minimal DevFlow project.
#
# Hooks act only where devflow/config.md exists (ADR 0043). Tests create the
# file instead of exporting DEVFLOW_HOOK_SCOPE=global, so the gated path is the
# one under test. An existing config.md is left untouched.

df_fixture_project() {
  local d="$1"
  [ -n "$d" ] || return 1
  mkdir -p "$d/devflow" || return 1
  [ -f "$d/devflow/config.md" ] \
    || printf '# DevFlow Configuration\n\n**Layout version:** 3\n' > "$d/devflow/config.md"
}
