#!/usr/bin/env bash
# doctor.sh — DevFlow Environment, MCP, and Pipeline Health Diagnostic
# Usage: bash skills/devflow-doctor/scripts/doctor.sh [--json] [--fix] [--context] [--help]
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
WORKSPACE_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

JSON_MODE=false
FIX_MODE=false
CONTEXT_MODE=false

for arg in "$@"; do
  case "$arg" in
    --json) JSON_MODE=true ;;
    --fix) FIX_MODE=true ;;
    --context) CONTEXT_MODE=true ;;
    -h|--help)
      echo "Usage: bash doctor.sh [--json] [--fix] [--context]"
      exit 0
      ;;
  esac
done

# ── Color / formatting helpers (disabled in JSON mode) ──────────────────────
if [[ "$JSON_MODE" == false && -t 1 ]]; then
  C_RESET="\033[0m"
  C_BOLD="\033[1m"
  C_GREEN="\033[32m"
  C_YELLOW="\033[33m"
  C_RED="\033[31m"
  C_CYAN="\033[36m"
  C_GRAY="\033[90m"
else
  C_RESET=""
  C_BOLD=""
  C_GREEN=""
  C_YELLOW=""
  C_RED=""
  C_CYAN=""
  C_GRAY=""
fi

# Track issues
CRITICAL_ERRORS=0
WARNINGS=0
REMEDIATIONS=()

# ── Section 1: Detect Client Environment ─────────────────────────────────────
DETECTED_CLIENT="Unknown"
MCP_CONFIG_PATHS=()

# Check Antigravity (CLI sets ANTIGRAVITY_CONVERSATION_ID for hooks/tools)
if [[ -n "${ANTIGRAVITY_CONVERSATION_ID:-}" || -n "${ANTIGRAVITY_APP_DIR:-}" || -d "$HOME/.gemini/antigravity-cli" || -d "$HOME/.gemini/antigravity-ide" || -d "$WORKSPACE_ROOT/.agents" ]]; then
  DETECTED_CLIENT="Antigravity"
fi
[[ -f "$HOME/.gemini/config/mcp_config.json" ]] && MCP_CONFIG_PATHS+=("$HOME/.gemini/config/mcp_config.json")
[[ -f "$HOME/.gemini/antigravity/mcp_config.json" ]] && MCP_CONFIG_PATHS+=("$HOME/.gemini/antigravity/mcp_config.json")
[[ -f "$WORKSPACE_ROOT/.agents/mcp_config.json" ]] && MCP_CONFIG_PATHS+=("$WORKSPACE_ROOT/.agents/mcp_config.json")

# Check Claude Code (CLAUDECODE=1 inside a session wins over file heuristics)
if [[ -n "${CLAUDECODE:-}" ]]; then
  DETECTED_CLIENT="Claude Code"
elif [[ -f "$WORKSPACE_ROOT/.mcp.json" || -f "$HOME/.claude.json" ]]; then
  [[ "$DETECTED_CLIENT" == "Unknown" ]] && DETECTED_CLIENT="Claude Code"
fi
[[ -f "$WORKSPACE_ROOT/.mcp.json" ]] && MCP_CONFIG_PATHS+=("$WORKSPACE_ROOT/.mcp.json")
[[ -f "$HOME/.claude.json" ]] && MCP_CONFIG_PATHS+=("$HOME/.claude.json")

# ── Section 2: Detect Active Adapter ─────────────────────────────────────────
CONFIG_FILE=""
if [[ -f "$WORKSPACE_ROOT/devflow/config.md" ]]; then
  CONFIG_FILE="$WORKSPACE_ROOT/devflow/config.md"
elif [[ -f "$WORKSPACE_ROOT/.devflow/config.md" ]]; then
  CONFIG_FILE="$WORKSPACE_ROOT/.devflow/config.md"
elif [[ -f "$PLUGIN_ROOT/config.md" ]]; then
  CONFIG_FILE="$PLUGIN_ROOT/config.md"
fi

DETECTED_ADAPTER="unknown"
ADAPTER_STATUS="missing"

if [[ -n "$CONFIG_FILE" && -f "$CONFIG_FILE" ]]; then
  RAW_ADAPTER=$(grep -iE '\*\*Adapter:\*\*' "$CONFIG_FILE" | head -1 | sed -E 's/.*\*\*Adapter:\*\*[[:space:]]*//' | tr -d '`* ' | tr '[:upper:]' '[:lower:]')
  if [[ -n "$RAW_ADAPTER" && "$RAW_ADAPTER" != *"[todo"* ]]; then
    DETECTED_ADAPTER="$RAW_ADAPTER"
    ADAPTER_STATUS="configured"
  fi
fi

# Fallback auto-detection if config.md is unconfigured
if [[ "$DETECTED_ADAPTER" == "unknown" ]]; then
  if [[ -f "$WORKSPACE_ROOT/pubspec.yaml" ]]; then
    DETECTED_ADAPTER="flutter"
    ADAPTER_STATUS="inferred (pubspec.yaml)"
  elif [[ -f "$WORKSPACE_ROOT/angular.json" ]] || grep -q '"@angular/' "$WORKSPACE_ROOT/package.json" 2>/dev/null; then
    DETECTED_ADAPTER="angular"
    ADAPTER_STATUS="inferred (angular.json/package.json)"
  elif [[ -f "$WORKSPACE_ROOT/next.config.js" || -f "$WORKSPACE_ROOT/next.config.mjs" || -f "$WORKSPACE_ROOT/next.config.ts" ]] || grep -q '"next"' "$WORKSPACE_ROOT/package.json" 2>/dev/null; then
    DETECTED_ADAPTER="nextjs"
    ADAPTER_STATUS="inferred (next.config/package.json)"
  elif [[ -f "$WORKSPACE_ROOT/nest-cli.json" ]] || grep -q '"@nestjs/' "$WORKSPACE_ROOT/package.json" 2>/dev/null; then
    DETECTED_ADAPTER="nestjs"
    ADAPTER_STATUS="inferred (nest-cli.json/package.json)"
  elif grep -q '"three"' "$WORKSPACE_ROOT/package.json" 2>/dev/null; then
    DETECTED_ADAPTER="threejs"
    ADAPTER_STATUS="inferred (three in package.json)"
  fi
fi

# ── Section 3: Inspect Configured MCP Servers ────────────────────────────────
CONFIGURED_MCPS=()
for CFG in "${MCP_CONFIG_PATHS[@]}"; do
  if [[ -f "$CFG" ]] && command -v jq >/dev/null 2>&1; then
    # ~/.claude.json keeps `claude mcp add` (local scope) entries under .projects[<path>]
    SERVERS=$(jq -r --arg ws "$WORKSPACE_ROOT" '((.mcpServers // {}) + (.projects[$ws].mcpServers // {})) | keys[]' "$CFG" 2>/dev/null || true)
    while IFS= read -r s; do
      [[ -n "$s" ]] && CONFIGURED_MCPS+=("$s")
    done <<< "$SERVERS"
  fi
done

# Deduplicate configured MCPs
UNIQUE_MCPS=()
if [[ ${#CONFIGURED_MCPS[@]} -gt 0 ]]; then
  while IFS= read -r item; do
    [[ -n "$item" ]] && UNIQUE_MCPS+=("$item")
  done < <(printf '%s\n' "${CONFIGURED_MCPS[@]}" | sort -u)
fi

is_mcp_configured() {
  local target="$1"
  for m in "${UNIQUE_MCPS[@]}"; do
    if [[ "$m" == "$target" ]]; then
      return 0
    fi
  done
  return 1
}

# Baseline check
MCP_RESULTS=()
record_mcp() {
  local name="$1"
  local tier="$2"     # baseline | stack-core | conditional
  local note="$3"
  local status="MISSING"

  if is_mcp_configured "$name"; then
    status="OK"
  else
    if [[ "$tier" == "baseline" || "$tier" == "stack-core" ]]; then
      status="DEGRADED"
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Configure MCP server '$name' ($note)")
    else
      status="OPTIONAL"
    fi
  fi
  MCP_RESULTS+=("$name|$tier|$status|$note")
}

record_mcp "context7" "baseline" "Live library/API documentation"
record_mcp "sequential-thinking" "baseline" "Multi-step reasoning & refactoring"
record_mcp "code-review-graph" "baseline" "Code graph: index-first exploration & blast radius (setup: references/mcp-catalog.md)"

case "$DETECTED_ADAPTER" in
  flutter)
    record_mcp "dart" "stack-core" "Dart symbol lookup & signatures"
    ;;
  angular)
    record_mcp "angular-cli" "stack-core" "Angular CLI best practices & devserver"
    record_mcp "playwright" "stack-core" "Runtime e2e verify & ARIA accessibility trees"
    ;;
  nextjs)
    record_mcp "next-devtools" "stack-core" "Next.js 16+ dev diagnostics & Server Actions"
    record_mcp "playwright" "stack-core" "Runtime browser verification & ARIA trees"
    ;;
  nestjs)
    record_mcp "openapi" "stack-core" "OpenAPI / Swagger spec inspection"
    ;;
  threejs)
    record_mcp "playwright" "stack-core" "Canvas screenshots, console errors & renderer.info checks"
    ;;
esac

# Check conditional infrastructure
if grep -qiE 'supabase' "$WORKSPACE_ROOT/package.json" 2>/dev/null || grep -qiE 'supabase' "$WORKSPACE_ROOT/pubspec.yaml" 2>/dev/null; then
  record_mcp "supabase" "conditional" "Detected Supabase dependency in project"
fi

if grep -qiE 'pg|postgres|typeorm' "$WORKSPACE_ROOT/package.json" 2>/dev/null; then
  record_mcp "postgres" "conditional" "Detected PostgreSQL / TypeORM in project"
fi

if [[ "$DETECTED_ADAPTER" == "nextjs" && -f "$WORKSPACE_ROOT/components.json" ]]; then
  record_mcp "shadcn" "conditional" "Detected shadcn/ui (components.json)"
fi

if grep -qiE 'sentry' "$WORKSPACE_ROOT/package.json" 2>/dev/null || grep -qiE 'sentry' "$WORKSPACE_ROOT/pubspec.yaml" 2>/dev/null; then
  record_mcp "sentry" "conditional" "Detected Sentry monitoring in project"
fi

# ── Section 4: Inspect CLI Toolchain ─────────────────────────────────────────
CLI_RESULTS=()
check_cli() {
  local bin="$1"
  local required="$2"
  local ver_flag="${3:---version}"

  if command -v "$bin" >/dev/null 2>&1; then
    local ver
    ver=$("$bin" $ver_flag 2>&1 | head -1 | tr -d '\r\n')
    CLI_RESULTS+=("$bin|OK|$ver")
  else
    if [[ "$required" == "true" ]]; then
      CLI_RESULTS+=("$bin|MISSING|Not found in PATH")
      CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
      REMEDIATIONS+=("Install required tool: $bin")
    else
      CLI_RESULTS+=("$bin|OPTIONAL|Not found in PATH")
      WARNINGS=$((WARNINGS + 1))
    fi
  fi
}

check_cli "git" "true" "--version"
# ~~vcs CLI for the origin host (references/connectors.md): glab on GitLab, gh otherwise
case "$(git remote get-url origin 2>/dev/null)" in
  *gitlab*) check_cli "glab" "false" "--version" ;;
  *) check_cli "gh" "false" "--version" ;;
esac
check_cli "jq" "true" "--version"

# Optional tools: each silently disables a feature when absent — say which
check_optional() {
  local label="$1" feature="$2" remedy="$3"; shift 3
  local bin
  for bin in "$@"; do
    if command -v "$bin" >/dev/null 2>&1; then
      CLI_RESULTS+=("$label|OK|$(command -v "$bin")")
      return
    fi
  done
  CLI_RESULTS+=("$label|OPTIONAL|Missing — $feature disabled")
  WARNINGS=$((WARNINGS + 1))
  REMEDIATIONS+=("Install $label ($remedy) — enables $feature")
}
check_optional "yq" "project instincts (learning hooks, devflow.learn)" "brew install yq" yq
check_optional "timeout" "time limits on Stop-hook lint/typecheck" "brew install coreutils" timeout gtimeout
check_optional "curl" "WebFetch revalidation cache" "brew install curl" curl
check_optional "sha256" "WebFetch revalidation cache" "shasum ships with Perl" shasum sha256sum

case "$DETECTED_ADAPTER" in
  flutter)
    check_cli "flutter" "true" "--version"
    check_cli "dart" "true" "--version"
    ;;
  angular)
    check_cli "node" "true" "-v"
    check_cli "pnpm" "false" "-v"
    check_cli "ng" "false" "version"
    ;;
  nextjs|threejs)
    check_cli "node" "true" "-v"
    check_cli "pnpm" "false" "-v"
    ;;
  nestjs)
    check_cli "node" "true" "-v"
    check_cli "npm" "true" "-v"
    check_cli "nest" "false" "--version"
    ;;
  *)
    check_cli "node" "false" "-v"
    ;;
esac

# code-review-graph: CLI present + graph built (MCP entry checked in Section 3)
if command -v code-review-graph >/dev/null 2>&1; then
  if [[ -f "$WORKSPACE_ROOT/.code-review-graph/graph.db" ]]; then
    CLI_RESULTS+=("code-review-graph|OK|graph built")
  else
    CLI_RESULTS+=("code-review-graph|OPTIONAL|Graph not built — index-first exploration disabled")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Build the code graph: code-review-graph build")
  fi
else
  CLI_RESULTS+=("code-review-graph|OPTIONAL|Missing — index-first exploration disabled")
  WARNINGS=$((WARNINGS + 1))
  REMEDIATIONS+=("Install code-review-graph (pipx install code-review-graph, then install --platform claude-code|antigravity --no-skills --no-instructions -y) — see references/mcp-catalog.md")
fi

# Design skill (impeccable) — UI adapters only (single-app or monorepo with >=1 UI app)
_HAS_UI_APP=false
case "$DETECTED_ADAPTER" in
  angular|nextjs|flutter|threejs) _HAS_UI_APP=true ;;
esac
if [[ -n "$CONFIG_FILE" ]] && grep -q '^## Apps' "$CONFIG_FILE" 2>/dev/null; then
  if awk '/^## Apps/{f=1;next} /^## /{f=0} f && /^\|/' "$CONFIG_FILE" | grep -qiE '\|[[:space:]]*(angular|nextjs|flutter|threejs)[[:space:]]*\|'; then
    _HAS_UI_APP=true
  fi
fi

IMPECCABLE_AT=""
if [[ "$_HAS_UI_APP" == true ]]; then
  for d in "$WORKSPACE_ROOT/.claude/skills/impeccable" "$HOME/.claude/skills/impeccable" \
           "$WORKSPACE_ROOT/.agents/skills/impeccable" "$WORKSPACE_ROOT/.agent/skills/impeccable" \
           "$HOME/.gemini/config/skills/impeccable"; do
    [[ -f "$d/SKILL.md" ]] && { IMPECCABLE_AT="$d"; break; }
  done
  if [[ -z "$IMPECCABLE_AT" ]] && grep -q '"impeccable@' "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null; then
    IMPECCABLE_AT="Claude Code plugin"
  fi
  if [[ -n "$IMPECCABLE_AT" ]]; then
    CLI_RESULTS+=("impeccable|OK|$IMPECCABLE_AT")
  else
    CLI_RESULTS+=("impeccable|OPTIONAL|Missing — UI design falls back to DevFlow DESIGN.md/PRODUCT.md")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Run devflow.setup (auto-installs impeccable for UI adapters) or install manually (/plugin marketplace add pbakaus/impeccable, then /plugin install impeccable@impeccable — or npx impeccable install)")
  fi
fi

# Optional language server plugin (P3-3): Claude Code code intelligence for the
# adapter's language. INFO only — never a warning.
case "$DETECTED_ADAPTER" in
  angular|nestjs|nextjs|threejs)
    if grep -q '"typescript-lsp@' "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null; then
      CLI_RESULTS+=("typescript-lsp|OK|Claude Code plugin")
    else
      CLI_RESULTS+=("typescript-lsp|INFO|Not installed — /plugin install typescript-lsp@claude-plugins-official adds go-to-definition and diagnostics for TypeScript")
    fi ;;
esac

# Optional Mermaid renderer (mmdc) — bash fallback always active; never inflates warnings
if command -v mmdc >/dev/null 2>&1; then
  CLI_RESULTS+=("mmdc|OK|$(command -v mmdc)")
fi

# ── Section 5: Pipeline & Repository Health ──────────────────────────────────
PIPELINE_RESULTS=()

# Git repo check
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  BRANCH=$(git branch --show-current 2>/dev/null || echo "detached")
  DIRTY=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$DIRTY" -eq 0 ]]; then
    PIPELINE_RESULTS+=("Git Working Tree|OK|Clean (branch: $BRANCH)")
  else
    PIPELINE_RESULTS+=("Git Working Tree|WARN|$DIRTY uncommitted change(s) (branch: $BRANCH)")
    WARNINGS=$((WARNINGS + 1))
  fi
else
  PIPELINE_RESULTS+=("Git Repository|FAIL|Not inside a git repository")
  CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
  REMEDIATIONS+=("Initialize git repository: git init")
fi

# Pipeline State (.devflow-state.json)
STATE_FILE="$WORKSPACE_ROOT/.devflow-state.json"
if [[ -f "$STATE_FILE" ]]; then
  if command -v jq >/dev/null 2>&1 && jq empty "$STATE_FILE" >/dev/null 2>&1; then
    ACTIVE_FEAT=$(jq -r '.feature // .active_feature // empty' "$STATE_FILE")
    NEXT_STEP=$(jq -r '.next_step // empty' "$STATE_FILE")
    if [[ -n "$ACTIVE_FEAT" ]]; then
      PIPELINE_RESULTS+=("Pipeline State|OK|Feature: $ACTIVE_FEAT — next step: ${NEXT_STEP:-none}")
    else
      PIPELINE_RESULTS+=("Pipeline State|OK|Idle (no active feature)")
    fi
  else
    PIPELINE_RESULTS+=("Pipeline State|FAIL|Corrupted JSON in .devflow-state.json")
    CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
    REMEDIATIONS+=("Repair pipeline state with 'devflow.resume' (resyncs .devflow-state.json from plan.md)")
    if [[ "$FIX_MODE" == true ]]; then
      echo '{}' > "$STATE_FILE"
      REMEDIATIONS+=("Auto-fix: Reset corrupted .devflow-state.json to valid idle state")
    fi
  fi
else
  PIPELINE_RESULTS+=("Pipeline State|OK|No active state (idle)")
fi

# Gitignore check (missing file: warn; --fix creates it so the entries below get appended)
if [[ ! -f "$WORKSPACE_ROOT/.gitignore" ]]; then
  if [[ "$FIX_MODE" == true ]]; then
    : > "$WORKSPACE_ROOT/.gitignore"
    REMEDIATIONS+=("Auto-fix: Created .gitignore")
  else
    PIPELINE_RESULTS+=("Gitignore Protection|WARN|No .gitignore — .devflow-state.json and .devflow-metrics/ are not ignored")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Create .gitignore with .devflow-state.json and .devflow-metrics/ (or run 'devflow.doctor --fix')")
  fi
fi
if [[ -f "$WORKSPACE_ROOT/.gitignore" ]]; then
  if grep -qF ".devflow-state.json" "$WORKSPACE_ROOT/.gitignore"; then
    PIPELINE_RESULTS+=("Gitignore Protection|OK|.devflow-state.json is ignored")
  else
    PIPELINE_RESULTS+=("Gitignore Protection|WARN|.devflow-state.json not in .gitignore")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Add .devflow-state.json to .gitignore")
    if [[ "$FIX_MODE" == true ]]; then
      echo -e "\n# devflow runtime state\n.devflow-state.json" >> "$WORKSPACE_ROOT/.gitignore"
      REMEDIATIONS+=("Auto-fix: Appended .devflow-state.json to .gitignore")
    fi
  fi
  if grep -qxF ".devflow-metrics/" "$WORKSPACE_ROOT/.gitignore"; then
    PIPELINE_RESULTS+=("Telemetry Folder|OK|.devflow-metrics/ is ignored")
  else
    PIPELINE_RESULTS+=("Telemetry Folder|WARN|.devflow-metrics/ not in .gitignore")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Add .devflow-metrics/ to .gitignore")
    if [[ "$FIX_MODE" == true ]]; then
      echo -e "\n# devflow local telemetry\n.devflow-metrics/" >> "$WORKSPACE_ROOT/.gitignore"
      REMEDIATIONS+=("Auto-fix: Appended .devflow-metrics/ to .gitignore")
    fi
  fi
fi

# Antigravity plugin install: hooks are read only from <plugin>/hooks.json (workspace scope takes precedence over user scope)
AGY_PLUGIN_DIR=""
for cand in "$WORKSPACE_ROOT/.agents/plugins/devflow" "$HOME/.gemini/config/plugins/devflow" "$HOME/.gemini/antigravity-cli/plugins/devflow"; do
  if [[ -d "$cand" ]]; then
    AGY_PLUGIN_DIR="$cand"
    break
  fi
done
if [[ -n "$AGY_PLUGIN_DIR" ]]; then
  if [[ -f "$AGY_PLUGIN_DIR/hooks.json" ]]; then
    PIPELINE_RESULTS+=("Antigravity Hooks|OK|$AGY_PLUGIN_DIR/hooks.json")
    if [[ -f "$AGY_PLUGIN_DIR/hooks/session-start.sh" ]] && grep -q 'DEVFLOW_PLUGIN_ROOT' "$AGY_PLUGIN_DIR/hooks/session-start.sh" 2>/dev/null; then
      PIPELINE_RESULTS+=("Antigravity Runtime Paths|OK|session-start.sh injects DEVFLOW_PLUGIN_ROOT for $AGY_PLUGIN_DIR")
    else
      PIPELINE_RESULTS+=("Antigravity Runtime Paths|WARN|session-start.sh missing DEVFLOW_PLUGIN_ROOT hint (workspace-scope paths may not resolve)")
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Rebuild/reinstall Antigravity plugin via build-plugin.sh / install-plugin.sh")
    fi
  else
    PIPELINE_RESULTS+=("Antigravity Hooks|WARN|No hooks.json at the plugin root — guards and telemetry inactive")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Reinstall the plugin: bash scripts/install-plugin.sh --target antigravity")
  fi
fi

# Antigravity CLI config & auth sanity (only when Antigravity is detected)
if [[ "$DETECTED_CLIENT" == "Antigravity" || -d "$HOME/.gemini/antigravity-cli" ]] && command -v jq >/dev/null 2>&1; then
  AGY_GLOBAL_CFG="$HOME/.gemini/config/config.json"
  if [[ -f "$AGY_GLOBAL_CFG" ]]; then
    if jq -e '.plugins.devflow.enabled == false' "$AGY_GLOBAL_CFG" >/dev/null 2>&1; then
      PIPELINE_RESULTS+=("Antigravity Plugin|WARN|devflow is disabled in $AGY_GLOBAL_CFG")
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Enable plugin: agy plugin enable devflow")
    fi
  fi

  AGY_SETTINGS="$HOME/.gemini/antigravity-cli/settings.json"
  if [[ -f "$AGY_SETTINGS" ]]; then
    if ! jq -e '.' "$AGY_SETTINGS" >/dev/null 2>&1; then
      PIPELINE_RESULTS+=("Antigravity Settings|FAIL|Invalid JSON in $AGY_SETTINGS — agy stops at Settings Error screen")
      CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
      REMEDIATIONS+=("Fix JSON syntax in $AGY_SETTINGS")
    else
      AGY_PROVIDER=$(jq -r '.modelProvider // empty' "$AGY_SETTINGS" 2>/dev/null || true)
      if [[ "$AGY_PROVIDER" == "gemini" && -z "${GEMINI_API_KEY:-}" ]]; then
        PIPELINE_RESULTS+=("Antigravity Auth|FAIL|modelProvider=gemini in settings.json but GEMINI_API_KEY is unset")
        CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
        REMEDIATIONS+=("Export GEMINI_API_KEY or remove modelProvider from $AGY_SETTINGS")
      elif [[ "$AGY_PROVIDER" != "gemini" && -n "${GEMINI_API_KEY:-}" ]]; then
        PIPELINE_RESULTS+=("Antigravity Auth|WARN|GEMINI_API_KEY is set without modelProvider=\"gemini\" in $AGY_SETTINGS (key ignored)")
        WARNINGS=$((WARNINGS + 1))
        REMEDIATIONS+=("To use API key auth, set \"modelProvider\": \"gemini\" in $AGY_SETTINGS")
      fi
      AGY_ART_POLICY=$(jq -r '.artifactReviewPolicy // empty' "$AGY_SETTINGS" 2>/dev/null || true)
      if [[ "$AGY_ART_POLICY" == "always-proceed" ]]; then
        PIPELINE_RESULTS+=("Antigravity Artifacts|INFO|artifactReviewPolicy=always-proceed skips inline /artifact review pauses")
      fi
      AGY_DIS_SLASH=$(jq -r '.disableSlashCommands // false' "$AGY_SETTINGS" 2>/dev/null || echo false)
      if [[ "$AGY_DIS_SLASH" == "true" ]]; then
        PIPELINE_RESULTS+=("Antigravity Headless|WARN|disableSlashCommands=true prevents /devflow-* expansion in -p mode")
        WARNINGS=$((WARNINGS + 1))
      fi
      AGY_STATUSLINE=$(jq -r '.statusLine.command // empty' "$AGY_SETTINGS" 2>/dev/null || true)
      if [[ -z "$AGY_STATUSLINE" && -n "$AGY_PLUGIN_DIR" ]]; then
        PIPELINE_RESULTS+=("Antigravity StatusLine|INFO|Optional status bar helper available at $AGY_PLUGIN_DIR/scripts/agy-statusline.sh")
      fi
    fi
  elif [[ -n "${GEMINI_API_KEY:-}" ]]; then
    PIPELINE_RESULTS+=("Antigravity Auth|WARN|GEMINI_API_KEY is set without $AGY_SETTINGS (modelProvider=\"gemini\" required)")
    WARNINGS=$((WARNINGS + 1))
  fi
fi

# Instincts check
INSTINCTS_FILE="$WORKSPACE_ROOT/.devflow-instincts.yaml"
if [[ -f "$INSTINCTS_FILE" ]]; then
  INSTINCTS_COUNT=$(grep -E '^[[:space:]]*- id:' "$INSTINCTS_FILE" 2>/dev/null | wc -l | tr -d ' ')
  PIPELINE_RESULTS+=("Instincts Engine|OK|$INSTINCTS_COUNT recorded project instinct(s)")
else
  PIPELINE_RESULTS+=("Instincts Engine|INFO|No project instincts recorded yet")
fi

# Config ## Commands check (ADR 0024)
_extract_setup_commands_block() {
  local setup_md="$1"
  [ -f "$setup_md" ] || return 1
  awk '/^## Setup: config commands/{on=1;next} on && /^## /{exit} on && /^\|/{print}' "$setup_md"
}

if [[ -n "$CONFIG_FILE" && "$CONFIG_FILE" == "$WORKSPACE_ROOT/devflow/config.md" ]]; then
  if ! grep -q '^## Commands' "$CONFIG_FILE"; then
    if [[ "$FIX_MODE" == true && "$DETECTED_ADAPTER" != "unknown" ]] && ! grep -q '^## Apps' "$CONFIG_FILE"; then
      CMD_TBL=$(_extract_setup_commands_block "$PLUGIN_ROOT/adapters/$DETECTED_ADAPTER/steps/setup.md" || true)
      if [[ -n "$CMD_TBL" ]]; then
        printf '\n## Commands\n\n%s\n' "$CMD_TBL" >> "$CONFIG_FILE"
        PIPELINE_RESULTS+=("Config Commands|OK|Added ## Commands from adapters/$DETECTED_ADAPTER/steps/setup.md")
        REMEDIATIONS+=("Auto-fix: Appended ## Commands to devflow/config.md for adapter '$DETECTED_ADAPTER'")
      else
        PIPELINE_RESULTS+=("Config Commands|WARN|devflow/config.md missing ## Commands (could not load adapter defaults)")
        WARNINGS=$((WARNINGS + 1))
      fi
    elif [[ "$FIX_MODE" == true ]] && grep -q '^## Apps' "$CONFIG_FILE"; then
      MONOREPO_CMDS=""
      while IFS='|' read -r _ c_app _ c_ad _; do
        c_app=$(printf '%s' "$c_app" | sed 's/^[[:space:]`]*//;s/[[:space:]`]*$//')
        c_ad=$(printf '%s' "$c_ad" | sed 's/^[[:space:]`]*//;s/[[:space:]`]*$//' | tr '[:upper:]' '[:lower:]')
        [[ -z "$c_app" || "$c_app" == "App" || "$c_app" == ---* ]] && continue
        CMD_TBL=$(_extract_setup_commands_block "$PLUGIN_ROOT/adapters/$c_ad/steps/setup.md" || true)
        [[ -n "$CMD_TBL" ]] && MONOREPO_CMDS="${MONOREPO_CMDS}"$'\n'"### ${c_app}"$'\n\n'"${CMD_TBL}"$'\n'
      done < <(awk '/^## Apps/{f=1;next} /^## /{f=0} f && /^\|/' "$CONFIG_FILE")
      if [[ -n "$MONOREPO_CMDS" ]]; then
        printf '\n## Commands\n%s' "$MONOREPO_CMDS" >> "$CONFIG_FILE"
        PIPELINE_RESULTS+=("Config Commands|OK|Added ## Commands per monorepo app from adapter steps/setup.md")
        REMEDIATIONS+=("Auto-fix: Appended per-app ## Commands to devflow/config.md")
      else
        PIPELINE_RESULTS+=("Config Commands|WARN|devflow/config.md missing ## Commands section")
        WARNINGS=$((WARNINGS + 1))
      fi
    else
      PIPELINE_RESULTS+=("Config Commands|WARN|devflow/config.md missing ## Commands section — stack-aware hooks skipped")
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Run 'devflow.doctor --fix' or 'devflow.setup' to add ## Commands to devflow/config.md")
    fi
  else
    MISSING_KEYS=""
    CMD_SEC=$(awk '/^## Commands/{on=1;next} on && /^## /{exit} on{print}' "$CONFIG_FILE")
    for k in format lint analyze test debug-pattern protected-configs dev-port; do
      if ! printf '%s\n' "$CMD_SEC" | grep -qE "^(\|[[:space:]]*${k}[[:space:]]*\||[[:space:]]*(-[[:space:]]*)?${k}:)"; then
        MISSING_KEYS="${MISSING_KEYS:+$MISSING_KEYS, }$k"
      fi
    done
    if [[ -n "$MISSING_KEYS" ]]; then
      PIPELINE_RESULTS+=("Config Commands|WARN|devflow/config.md ## Commands missing key(s): $MISSING_KEYS (skipped by hooks)")
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Add missing ## Commands key(s) ($MISSING_KEYS) to devflow/config.md")
    else
      PIPELINE_RESULTS+=("Config Commands|OK|devflow/config.md ## Commands present (7/7 keys)")
    fi
  fi
fi

# Layout version & root allowlist check (D1, D6, ADR 0029)
if [[ -n "$CONFIG_FILE" && "$CONFIG_FILE" == "$WORKSPACE_ROOT/devflow/config.md" ]]; then
  LAYOUT_VER=$(sed -nE 's/^\*\*Layout version:\*\*[[:space:]]*([0-9]+).*/\1/p' "$CONFIG_FILE" | head -1)
  if [[ -z "$LAYOUT_VER" || "$LAYOUT_VER" -lt 3 ]] 2>/dev/null; then
    PIPELINE_RESULTS+=("Layout Version|FAIL|Obsolete DevFlow layout in devflow/config.md (expected Layout version: 3)")
    CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
    REMEDIATIONS+=("Run /devflow.setup to upgrade project layout to v3")
  else
    PIPELINE_RESULTS+=("Layout Version|OK|v${LAYOUT_VER}")
  fi
elif [[ -f "$WORKSPACE_ROOT/constitution.md" || -f "$WORKSPACE_ROOT/REGISTRY.md" || -f "$WORKSPACE_ROOT/docs/product.md" || -d "$WORKSPACE_ROOT/docs/adr" || -f "$WORKSPACE_ROOT/.devflow/config.md" ]]; then
  PIPELINE_RESULTS+=("Layout Version|FAIL|Legacy DevFlow v2 files detected without Layout version 3")
  CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
  REMEDIATIONS+=("Run /devflow.setup to migrate legacy v2 layout to v3")
fi

# Root Markdown allowlist check (D1)
ROOT_CLUTTER=()
for rmd in "$WORKSPACE_ROOT"/*.md; do
  [[ -f "$rmd" ]] || continue
  rb=$(basename "$rmd")
  case "$rb" in
    AGENTS.md|README.md|CHANGELOG.md|LICENSE.md|CONTRIBUTING.md|DESIGN.md|PRODUCT.md|ARCHITECTURE.md) ;;
    *) ROOT_CLUTTER+=("$rb") ;;
  esac
done
if [[ ${#ROOT_CLUTTER[@]} -gt 0 ]]; then
  _CLUTTER_STR=$(IFS=', '; echo "${ROOT_CLUTTER[*]}")
  PIPELINE_RESULTS+=("Root Markdown Allowlist|WARN|Unexpected root Markdown file(s): $_CLUTTER_STR (D1)")
  WARNINGS=$((WARNINGS + 1))
  REMEDIATIONS+=("Run /devflow.setup to migrate/clean extra root Markdown files ($_CLUTTER_STR) — only AGENTS.md, README.md, CHANGELOG.md, LICENSE, CONTRIBUTING.md, DESIGN.md, PRODUCT.md, ARCHITECTURE.md belong in root")
fi

# Consumer ADRs check (ADR 0028): index sync, numbering gaps/dupes, missing Status
_ADR_DIR="$WORKSPACE_ROOT/devflow/adr"
_HAS_CONSUMER_ADRS=false
if [[ -d "$_ADR_DIR" ]]; then
  for _af in "$_ADR_DIR"/ADR-*.md; do
    [[ -f "$_af" ]] && { _HAS_CONSUMER_ADRS=true; break; }
  done
  [[ "$_HAS_CONSUMER_ADRS" == false && -f "$_ADR_DIR/README.md" ]] && grep -qE 'ADR-[0-9]{3}' "$_ADR_DIR/README.md" 2>/dev/null && _HAS_CONSUMER_ADRS=true
fi
if [[ "$_HAS_CONSUMER_ADRS" == true ]]; then
  _write_consumer_adr_index() {
    local idx="$_ADR_DIR/README.md" f base aid ttl st dt scp tok
    {
      echo "<!-- devflow-managed:start:index -->"
      echo "# Architecture Decision Records — Index"
      echo ""
      echo "| ADR | Title | Status | Date | Scope | ~Tokens |"
      echo "| --- | --- | --- | --- | --- | --- |"
      for f in "$_ADR_DIR"/ADR-*.md; do
        [[ -f "$f" ]] || continue
        base=$(basename "$f")
        aid=$(printf '%s' "$base" | sed -nE 's/^(ADR-[0-9]{3,}).*/\1/p')
        [[ -n "$aid" ]] || aid="$base"
        ttl=$(awk '/^# /{sub(/^# (ADR-[0-9]{3,}:[[:space:]]*)?/, ""); print; exit}' "$f" 2>/dev/null)
        [[ -n "$ttl" ]] || ttl="${base%.md}"
        st=$(awk '/^\*\*Status:\*\*|^- \*\*Status:\*\*/{sub(/.*\*\*Status:\*\*[[:space:]]*/, ""); sub(/<!--.*/, ""); gsub(/^[[:space:]\*`]+|[[:space:]\*`]+$/, ""); print; exit}' "$f" 2>/dev/null)
        [[ -n "$st" ]] || st="—"
        dt=$(awk '/^\*\*Date:\*\*|^- \*\*Date:\*\*/{sub(/.*\*\*Date:\*\*[[:space:]]*/, ""); sub(/<!--.*/, ""); gsub(/^[[:space:]\*`]+|[[:space:]\*`]+$/, ""); print; exit}' "$f" 2>/dev/null)
        [[ -n "$dt" ]] || dt="—"
        scp=$(awk '/^\*\*Scope:\*\*|^- \*\*Scope:\*\*/{sub(/.*\*\*Scope:\*\*[[:space:]]*/, ""); sub(/<!--.*/, ""); gsub(/^[[:space:]\*`]+|[[:space:]\*`]+$/, ""); print; exit}' "$f" 2>/dev/null)
        [[ -n "$scp" ]] || scp="—"
        tok=$(awk '{ w += NF } END { printf "%d", int(w * 1.33 + 0.5) }' "$f" 2>/dev/null || echo 0)
        printf '| [%s](%s) | %s | %s | %s | %s | %s |\n' "$aid" "$base" "$ttl" "$st" "$dt" "$scp" "$tok"
      done
      echo "<!-- devflow-managed:end:index -->"
    } > "$idx"
  }

  _ADR_ISSUES=()
  _ADR_INDEX_DIRTY=false
  _ADR_SEEN_NUMS=""
  _ADR_MAX_NUM=0
  _ADR_COUNT=0
  for _af in "$_ADR_DIR"/ADR-*.md; do
    [[ -f "$_af" ]] || continue
    _ADR_COUNT=$((_ADR_COUNT + 1))
    _base=$(basename "$_af")
    _num=$(printf '%s' "$_base" | sed -nE 's/^ADR-([0-9]{3,}).*/\1/p')
    if [[ -z "$_num" ]]; then
      _ADR_ISSUES+=("invalid filename '$_base' (expected ADR-NNN-slug.md)")
      continue
    fi
    _nval=$((10#$_num))
    [[ $_nval -gt $_ADR_MAX_NUM ]] && _ADR_MAX_NUM=$_nval
    if printf ' %s ' "$_ADR_SEEN_NUMS" | grep -qF " $_num "; then
      _ADR_ISSUES+=("duplicate ADR-$_num")
    else
      _ADR_SEEN_NUMS="$_ADR_SEEN_NUMS $_num"
    fi
    _st=$(awk '/^\*\*Status:\*\*|^- \*\*Status:\*\*/{sub(/.*\*\*Status:\*\*[[:space:]]*/, ""); sub(/<!--.*/, ""); gsub(/^[[:space:]\*`]+|[[:space:]\*`]+$/, ""); print; exit}' "$_af" 2>/dev/null)
    if [[ -z "$_st" ]]; then
      _ADR_ISSUES+=("$_base missing **Status:**")
    fi
    if [[ -f "$_ADR_DIR/README.md" ]] && ! grep -qF "ADR-${_num}" "$_ADR_DIR/README.md" 2>/dev/null; then
      _ADR_ISSUES+=("ADR-${_num} missing from devflow/adr/README.md")
      _ADR_INDEX_DIRTY=true
    fi
  done
  if [[ $_ADR_MAX_NUM -gt 0 ]]; then
    _i=1
    while [[ $_i -le $_ADR_MAX_NUM ]]; do
      _pad=$(printf '%03d' "$_i")
      if ! printf ' %s ' "$_ADR_SEEN_NUMS" | grep -qF " $_pad "; then
        _ADR_ISSUES+=("numbering gap: missing ADR-${_pad}")
      fi
      _i=$((_i + 1))
    done
  fi
  if [[ ! -f "$_ADR_DIR/README.md" ]]; then
    _ADR_ISSUES+=("missing devflow/adr/README.md index")
    _ADR_INDEX_DIRTY=true
  else
    while IFS= read -r _rnum; do
      [[ -n "$_rnum" ]] || continue
      if ! printf ' %s ' "$_ADR_SEEN_NUMS" | grep -qF " ${_rnum#ADR-} "; then
        _ADR_ISSUES+=("devflow/adr/README.md lists missing $_rnum")
        _ADR_INDEX_DIRTY=true
      fi
    done < <(grep -oE 'ADR-[0-9]{3,}' "$_ADR_DIR/README.md" 2>/dev/null | sort -u)
  fi

  if [[ "$FIX_MODE" == true && "$_ADR_INDEX_DIRTY" == true ]]; then
    _write_consumer_adr_index
    REMEDIATIONS+=("Auto-fix: Regenerated devflow/adr/README.md from $_ADR_COUNT ADR file(s)")
    # Re-evaluate remaining non-index issues (gaps, dupes, missing status)
    _REMAINING=()
    for _iss in "${_ADR_ISSUES[@]}"; do
      case "$_iss" in
        *"README.md"* ) ;;
        *) _REMAINING+=("$_iss") ;;
      esac
    done
    if [[ ${#_REMAINING[@]} -gt 0 ]]; then
      _ADR_ISSUES=("${_REMAINING[@]}")
    else
      _ADR_ISSUES=()
    fi
  fi

  if [[ ${#_ADR_ISSUES[@]} -eq 0 ]]; then
    PIPELINE_RESULTS+=("Consumer ADRs|OK|$_ADR_COUNT ADR(s) indexed cleanly in devflow/adr/README.md")
  else
    _JOINED=$(IFS='; '; echo "${_ADR_ISSUES[*]}")
    PIPELINE_RESULTS+=("Consumer ADRs|WARN|$_JOINED")
    WARNINGS=$((WARNINGS + 1))
    if [[ "$_ADR_INDEX_DIRTY" == true ]]; then
      REMEDIATIONS+=("Run 'devflow.doctor --fix' to regenerate devflow/adr/README.md")
    fi
  fi
fi

# Docs indexes check (D8, D9)
DOCS_INDEX_SH="$PLUGIN_ROOT/scripts/docs-index.sh"
[[ -f "$DOCS_INDEX_SH" ]] || DOCS_INDEX_SH="$WORKSPACE_ROOT/templates/devflow/scripts/docs-index.sh"
if [[ -d "$WORKSPACE_ROOT/devflow" && -f "$DOCS_INDEX_SH" ]]; then
  if bash "$DOCS_INDEX_SH" --check --root "$WORKSPACE_ROOT" >/dev/null 2>&1; then
    PIPELINE_RESULTS+=("Docs Indexes|OK|All devflow/ README.md indexes and frontmatter valid")
  elif [[ "$FIX_MODE" == true ]]; then
    bash "$DOCS_INDEX_SH" --root "$WORKSPACE_ROOT" >/dev/null 2>&1 || true
    if bash "$DOCS_INDEX_SH" --check --root "$WORKSPACE_ROOT" >/dev/null 2>&1; then
      PIPELINE_RESULTS+=("Docs Indexes|OK|Regenerated devflow/ README.md indexes")
      REMEDIATIONS+=("Auto-fix: Regenerated recursive devflow/ README.md indexes")
    else
      _IDX_ERR=$(bash "$DOCS_INDEX_SH" --check --root "$WORKSPACE_ROOT" 2>&1 | head -3 | tr '\n' '; ')
      PIPELINE_RESULTS+=("Docs Indexes|WARN|Issues remain after index regen: $_IDX_ERR")
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Add YAML frontmatter (summary, read_when, updated) + > Index backlinks to flagged devflow/ docs")
    fi
  else
    _IDX_ERR=$(bash "$DOCS_INDEX_SH" --check --root "$WORKSPACE_ROOT" 2>&1 | head -3 | tr '\n' '; ')
    PIPELINE_RESULTS+=("Docs Indexes|WARN|Index/frontmatter issues: $_IDX_ERR")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Run 'devflow.doctor --fix' or 'docs-index.sh' to regenerate devflow/ README.md indexes")
  fi
fi

# Architecture docs check: presence, Mermaid syntax, Verified at drift (D12, D13)
VALIDATE_MERMAID_SH="$PLUGIN_ROOT/scripts/validate-mermaid.sh"
[[ -f "$VALIDATE_MERMAID_SH" ]] || VALIDATE_MERMAID_SH="$WORKSPACE_ROOT/templates/devflow/scripts/validate-mermaid.sh"
if [[ -f "$CONFIG_FILE" && "$CONFIG_FILE" == "$WORKSPACE_ROOT/devflow/config.md" ]]; then
  if command -v mmdc >/dev/null 2>&1; then
    PIPELINE_RESULTS+=("Mermaid Validator|OK|mmdc + bash structural validation active")
  else
    PIPELINE_RESULTS+=("Mermaid Validator|INFO|bash structural validation active (optional mmdc not installed)")
  fi

  _ARCH_FILES=()
  [[ -f "$WORKSPACE_ROOT/ARCHITECTURE.md" ]] && _ARCH_FILES+=("$WORKSPACE_ROOT/ARCHITECTURE.md")
  if grep -q '^## Apps' "$CONFIG_FILE" 2>/dev/null; then
    while IFS='|' read -r _ c_app c_path _; do
      c_app=$(printf '%s' "$c_app" | sed 's/^[[:space:]`]*//;s/[[:space:]`]*$//')
      c_path=$(printf '%s' "$c_path" | sed 's/^[[:space:]`]*//;s/[[:space:]`]*$//;s#^\./##;s#/$##')
      [[ -z "$c_app" || "$c_app" == "App" || "$c_app" == ---* || -z "$c_path" ]] && continue
      [[ -f "$WORKSPACE_ROOT/$c_path/ARCHITECTURE.md" ]] && _ARCH_FILES+=("$WORKSPACE_ROOT/$c_path/ARCHITECTURE.md")
    done < <(awk '/^## Apps/{f=1;next} /^## /{f=0} f && /^\|/' "$CONFIG_FILE")
  fi

  if [[ ${#_ARCH_FILES[@]} -eq 0 ]]; then
    PIPELINE_RESULTS+=("Architecture|WARN|Missing ARCHITECTURE.md — run /devflow.setup to generate")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Run /devflow.setup to generate ARCHITECTURE.md with system diagram and boundaries")
  else
    _ARCH_WARNS=()
    for _af in "${_ARCH_FILES[@]}"; do
      _arel="${_af#"$WORKSPACE_ROOT/"}"
      if [[ -f "$VALIDATE_MERMAID_SH" ]] && ! bash "$VALIDATE_MERMAID_SH" --no-mmdc "$_af" >/dev/null 2>&1; then
        _ARCH_WARNS+=("$_arel has invalid Mermaid diagram")
      fi
      _vsha=$(sed -nE 's/^\*\*Verified at:\*\*[[:space:]]*([0-9a-fA-F]{6,40}).*/\1/p' "$_af" | head -1)
      if [[ -z "$_vsha" ]]; then
        _ARCH_WARNS+=("$_arel missing **Verified at:** commit SHA")
      elif git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        if git rev-parse --verify "${_vsha}^{commit}" >/dev/null 2>&1; then
          _changed_since=$(git diff --name-only "$_vsha"..HEAD -- . ':!devflow' ':!*.md' 2>/dev/null | head -1 || true)
          if [[ -n "$_changed_since" ]]; then
            _ARCH_WARNS+=("$_arel Verified at $_vsha is behind HEAD (architecture drift)")
          fi
        else
          _ARCH_WARNS+=("$_arel Verified at $_vsha not found in git history")
        fi
      fi
    done
    if [[ ${#_ARCH_WARNS[@]} -eq 0 ]]; then
      PIPELINE_RESULTS+=("Architecture|OK|${#_ARCH_FILES[@]} ARCHITECTURE.md file(s) valid and up to date")
    else
      _AJOIN=$(IFS='; '; echo "${_ARCH_WARNS[*]}")
      PIPELINE_RESULTS+=("Architecture|WARN|$_AJOIN")
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Refresh stale/invalid ARCHITECTURE.md via /devflow.setup or update diagram + **Verified at:** SHA")
    fi
  fi
fi

# Design context check (ADR 0030, D4): DESIGN.md, PRODUCT.md, ui-guidelines.md for UI apps
if [[ "$_HAS_UI_APP" == true && -f "$CONFIG_FILE" && "$CONFIG_FILE" == "$WORKSPACE_ROOT/devflow/config.md" ]]; then
  _DESIGN_MISSING=()
  _GUIDELINES_MISSING=()
  _DESIGN_DEVFLOW_OWNED=false

  [[ -f "$WORKSPACE_ROOT/DESIGN.md" ]] || _DESIGN_MISSING+=("DESIGN.md")
  [[ -f "$WORKSPACE_ROOT/PRODUCT.md" ]] || _DESIGN_MISSING+=("PRODUCT.md")
  [[ -f "$WORKSPACE_ROOT/DESIGN.md" ]] && grep -qE '^owner:[[:space:]]*devflow' "$WORKSPACE_ROOT/DESIGN.md" 2>/dev/null && _DESIGN_DEVFLOW_OWNED=true
  [[ -f "$WORKSPACE_ROOT/PRODUCT.md" ]] && grep -qE '^owner:[[:space:]]*devflow' "$WORKSPACE_ROOT/PRODUCT.md" 2>/dev/null && _DESIGN_DEVFLOW_OWNED=true

  if grep -q '^## Apps' "$CONFIG_FILE" 2>/dev/null; then
    while IFS='|' read -r _ c_app c_path c_ad _; do
      c_app=$(printf '%s' "$c_app" | sed 's/^[[:space:]`]*//;s/[[:space:]`]*$//')
      c_path=$(printf '%s' "$c_path" | sed 's/^[[:space:]`]*//;s/[[:space:]`]*$//;s#^\./##;s#/$##')
      c_ad=$(printf '%s' "$c_ad" | sed 's/^[[:space:]`]*//;s/[[:space:]`]*$//' | tr '[:upper:]' '[:lower:]')
      [[ -z "$c_app" || "$c_app" == "App" || "$c_app" == ---* || -z "$c_path" ]] && continue
      case "$c_ad" in angular|nextjs|flutter) ;; *) continue ;; esac
      [[ -f "$WORKSPACE_ROOT/$c_path/DESIGN.md" ]] || _DESIGN_MISSING+=("$c_path/DESIGN.md")
      [[ -f "$WORKSPACE_ROOT/$c_path/PRODUCT.md" ]] || _DESIGN_MISSING+=("$c_path/PRODUCT.md")
      [[ -f "$WORKSPACE_ROOT/devflow/design/apps/$c_app.md" ]] || _GUIDELINES_MISSING+=("devflow/design/apps/$c_app.md")
      [[ -f "$WORKSPACE_ROOT/$c_path/DESIGN.md" ]] && grep -qE '^owner:[[:space:]]*devflow' "$WORKSPACE_ROOT/$c_path/DESIGN.md" 2>/dev/null && _DESIGN_DEVFLOW_OWNED=true
      [[ -f "$WORKSPACE_ROOT/$c_path/PRODUCT.md" ]] && grep -qE '^owner:[[:space:]]*devflow' "$WORKSPACE_ROOT/$c_path/PRODUCT.md" 2>/dev/null && _DESIGN_DEVFLOW_OWNED=true
    done < <(awk '/^## Apps/{f=1;next} /^## /{f=0} f && /^\|/' "$CONFIG_FILE")
  else
    [[ -f "$WORKSPACE_ROOT/devflow/design/ui-guidelines.md" ]] || _GUIDELINES_MISSING+=("devflow/design/ui-guidelines.md")
  fi

  if [[ ${#_DESIGN_MISSING[@]} -gt 0 ]]; then
    _DMISS=$(printf '%s, ' "${_DESIGN_MISSING[@]}"); _DMISS="${_DMISS%, }"
    PIPELINE_RESULTS+=("Design Context|FAIL|Missing $_DMISS — run /devflow.setup (ADR 0030)")
    CRITICAL_ERRORS=$((CRITICAL_ERRORS + 1))
    REMEDIATIONS+=("Run /devflow.setup to generate missing DESIGN.md / PRODUCT.md")
  elif [[ ${#_GUIDELINES_MISSING[@]} -gt 0 ]]; then
    _GMISS=$(printf '%s, ' "${_GUIDELINES_MISSING[@]}"); _GMISS="${_GMISS%, }"
    PIPELINE_RESULTS+=("Design Context|WARN|DESIGN.md + PRODUCT.md present; missing $_GMISS")
    WARNINGS=$((WARNINGS + 1))
    REMEDIATIONS+=("Run /devflow.setup to generate stack UI guidelines ($_GMISS)")
  else
    PIPELINE_RESULTS+=("Design Context|OK|DESIGN.md, PRODUCT.md, and ui-guidelines present for UI app(s)")
  fi

  if [[ "$_DESIGN_DEVFLOW_OWNED" == true && -n "$IMPECCABLE_AT" ]]; then
    PIPELINE_RESULTS+=("Design Ownership|INFO|DevFlow fallback (owner: devflow) active with impeccable installed — consider /impeccable init + /impeccable document")
    REMEDIATIONS+=("Consider replacing DevFlow fallback DESIGN.md/PRODUCT.md with /impeccable init + /impeccable document")
  fi
fi

# E2E smoke readiness check (ADR 0033)
if [[ -f "$CONFIG_FILE" && "$CONFIG_FILE" == "$WORKSPACE_ROOT/devflow/config.md" && "$DETECTED_ADAPTER" != "unknown" ]]; then
  case "$DETECTED_ADAPTER" in
    nextjs|angular|threejs)
      if [[ -f "$WORKSPACE_ROOT/playwright.config.ts" || -f "$WORKSPACE_ROOT/playwright.config.js" || -f "$WORKSPACE_ROOT/playwright.config.mjs" ]]; then
        if [[ -x "$WORKSPACE_ROOT/node_modules/.bin/playwright" ]] || command -v playwright >/dev/null 2>&1; then
          PIPELINE_RESULTS+=("E2E Smoke Target|OK|Playwright config and runner detected")
        else
          PIPELINE_RESULTS+=("E2E Smoke Target|WARN|Playwright config found but playwright binary missing")
          WARNINGS=$((WARNINGS + 1))
          REMEDIATIONS+=("Install Playwright browsers/runner: npx playwright install")
        fi
      else
        PIPELINE_RESULTS+=("E2E Smoke Target|INFO|No playwright.config.* found — E2E specs will mark L4b N/A (PARTIAL) until configured")
      fi
      ;;
    flutter)
      if command -v maestro >/dev/null 2>&1 || [[ -d "$WORKSPACE_ROOT/integration_test" ]]; then
        PIPELINE_RESULTS+=("E2E Smoke Target|OK|Flutter E2E target ready (maestro or integration_test/)")
      else
        PIPELINE_RESULTS+=("E2E Smoke Target|INFO|Neither maestro nor integration_test/ found — UI E2E will mark L4b N/A (PARTIAL)")
      fi
      ;;
    nestjs)
      if compgen -G "$WORKSPACE_ROOT/test/*.e2e-spec.ts" >/dev/null 2>&1 || [[ -f "$WORKSPACE_ROOT/test/jest-e2e.json" ]]; then
        PIPELINE_RESULTS+=("E2E Smoke Target|OK|NestJS Supertest e2e target configured")
      else
        PIPELINE_RESULTS+=("E2E Smoke Target|INFO|No test/jest-e2e.json or *.e2e-spec.ts found")
      fi
      ;;
  esac
fi

# ── Section 6: Startup Context Audit (--context) ────────────────────────────
CONTEXT_RESULTS=()
CONTEXT_TOTAL_TOKENS=0
if [[ "$CONTEXT_MODE" == true ]]; then
  record_ctx() {
    local src="$1" status="$2" tokens="$3" detail="$4"
    CONTEXT_TOTAL_TOKENS=$((CONTEXT_TOTAL_TOKENS + tokens))
    CONTEXT_RESULTS+=("$src|$status|$tokens|$detail")
  }
  est_tokens_bytes() {
    local b="${1:-0}"
    echo $(( (b + 3) / 4 ))
  }
  # 1. Governing docs in workspace
  for doc in "AGENTS.md" "devflow/context/constitution.md" "devflow/context/registry.md" "devflow/context/product.md" "devflow/README.md"; do
    DOC_PATH="$WORKSPACE_ROOT/$doc"
    [[ -f "$DOC_PATH" ]] || continue
    BYTES=$(wc -c < "$DOC_PATH" | tr -d ' ')
    TOK=$(est_tokens_bytes "$BYTES")
    C_STAT="OK"
    C_NOTE="$BYTES bytes"
    if [[ "$doc" == "AGENTS.md" && $BYTES -gt 24000 ]]; then
      C_STAT="WARN"
      C_NOTE="$BYTES bytes (>24,000 byte Antigravity cap)"
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Trim $doc ($BYTES > 24,000 bytes — Antigravity truncates single rule files over 24 KB)")
    elif [[ "$doc" == "AGENTS.md" && $TOK -gt 2000 ]]; then
      C_STAT="WARN"
      C_NOTE="$BYTES bytes (>2000 tok budget)"
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Trim $doc (~$TOK est. tokens > 2000): move reference detail to devflow/docs/ or skills")
    elif [[ "$doc" == "devflow/context/registry.md" && $TOK -gt 3000 ]]; then
      C_STAT="WARN"
      C_NOTE="$BYTES bytes (>3000 tok budget)"
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Trim devflow/context/registry.md (~$TOK est. tokens > 3000): keep one-line pattern pointers")
    fi
    record_ctx "$doc" "$C_STAT" "$TOK" "$C_NOTE"
  done
  # Helper: YAML frontmatter bytes + path (when present) or full file bytes for rules
  agy_frontmatter_bytes() {
    local f="$1" b
    b=$(awk 'NR==1 && $0=="---"{fm=1; next} fm && $0=="---"{exit} fm{print}' "$f" 2>/dev/null | wc -c | tr -d ' ')
    echo $(( b + ${#f} ))
  }
  # 2. Core skill frontmatter / descriptions
  CORE_DESC_BYTES=0
  CORE_SKILL_COUNT=0
  for sf in "$PLUGIN_ROOT"/skills/*/SKILL.md; do
    [[ -f "$sf" ]] || continue
    CORE_SKILL_COUNT=$((CORE_SKILL_COUNT + 1))
    if [[ "$DETECTED_CLIENT" == "Antigravity" ]]; then
      DB=$(agy_frontmatter_bytes "$sf")
    else
      DB=$(awk '/^description:/{sub(/^description:[[:space:]]*/,""); print; exit}' "$sf" | wc -c | tr -d ' ')
    fi
    CORE_DESC_BYTES=$((CORE_DESC_BYTES + DB))
  done
  CORE_SKILLS_TOK=$(est_tokens_bytes "$CORE_DESC_BYTES")
  record_ctx "Core skill descriptions ($CORE_SKILL_COUNT)" "OK" "$CORE_SKILLS_TOK" "$CORE_DESC_BYTES bytes"
  # 3. Active adapter + common skill descriptions (not scanned at startup on Antigravity)
  ADAPTER_DESC_BYTES=0
  ADAPTER_SKILL_COUNT=0
  if [[ "$DETECTED_CLIENT" == "Antigravity" ]]; then
    record_ctx "Adapter+common skills" "OK" "0" "not loaded at startup (outside 1-level skills/ scan)"
  else
    for sf in "$PLUGIN_ROOT"/adapters/common/skills/*/SKILL.md; do
      [[ -f "$sf" ]] || continue
      ADAPTER_SKILL_COUNT=$((ADAPTER_SKILL_COUNT + 1))
      DB=$(awk '/^description:/{sub(/^description:[[:space:]]*/,""); print; exit}' "$sf" | wc -c | tr -d ' ')
      ADAPTER_DESC_BYTES=$((ADAPTER_DESC_BYTES + DB))
    done
    if [[ "$DETECTED_ADAPTER" != "unknown" && -d "$PLUGIN_ROOT/adapters/$DETECTED_ADAPTER/skills" ]]; then
      for sf in "$PLUGIN_ROOT/adapters/$DETECTED_ADAPTER"/skills/*/SKILL.md; do
        [[ -f "$sf" ]] || continue
        ADAPTER_SKILL_COUNT=$((ADAPTER_SKILL_COUNT + 1))
        DB=$(awk '/^description:/{sub(/^description:[[:space:]]*/,""); print; exit}' "$sf" | wc -c | tr -d ' ')
        ADAPTER_DESC_BYTES=$((ADAPTER_DESC_BYTES + DB))
      done
    fi
    record_ctx "Adapter+common skill descriptions ($ADAPTER_SKILL_COUNT)" "OK" "$(est_tokens_bytes "$ADAPTER_DESC_BYTES")" "$ADAPTER_DESC_BYTES bytes"
  fi
  # 3b. Antigravity bundled/workspace agents and rules
  AGY_AGENTS_TOK=0
  AGY_RULES_TOK=0
  if [[ "$DETECTED_CLIENT" == "Antigravity" ]]; then
    AGY_AGENT_BYTES=0
    AGY_AGENT_COUNT=0
    for af in "$PLUGIN_ROOT"/agents/*.md "$WORKSPACE_ROOT"/.agents/agents/*.md; do
      [[ -f "$af" ]] || continue
      AGY_AGENT_COUNT=$((AGY_AGENT_COUNT + 1))
      AB=$(agy_frontmatter_bytes "$af")
      AGY_AGENT_BYTES=$((AGY_AGENT_BYTES + AB))
    done
    AGY_AGENTS_TOK=$(est_tokens_bytes "$AGY_AGENT_BYTES")
    record_ctx "Agent frontmatter ($AGY_AGENT_COUNT)" "OK" "$AGY_AGENTS_TOK" "$AGY_AGENT_BYTES bytes"

    AGY_RULE_BYTES=0
    AGY_RULE_COUNT=0
    for rf in "$PLUGIN_ROOT"/rules/*.md "$WORKSPACE_ROOT"/.agents/rules/*.md; do
      [[ -f "$rf" ]] || continue
      AGY_RULE_COUNT=$((AGY_RULE_COUNT + 1))
      R_TRIG=$(awk 'NR==1 && $0=="---"{fm=1; next} fm && $0=="---"{exit} fm && /^trigger:/{sub(/^trigger:[[:space:]]*/,""); print; exit}' "$rf" 2>/dev/null)
      if [[ -z "$R_TRIG" || "$R_TRIG" == "always_on" ]]; then
        RB=$(wc -c < "$rf" | tr -d ' ')
      else
        RB=$(agy_frontmatter_bytes "$rf")
      fi
      AGY_RULE_BYTES=$((AGY_RULE_BYTES + RB))
    done
    AGY_RULES_TOK=$(est_tokens_bytes "$AGY_RULE_BYTES")
    record_ctx "Plugin & workspace rules ($AGY_RULE_COUNT)" "OK" "$AGY_RULES_TOK" "$AGY_RULE_BYTES bytes"
  fi
  # 4. Project instincts (local + shared)
  INST_BYTES=0
  INST_TOTAL=0
  for inf in "$WORKSPACE_ROOT/.devflow-instincts.yaml" "$WORKSPACE_ROOT/.devflow-instincts.shared.yaml"; do
    [[ -f "$inf" ]] || continue
    IB=$(wc -c < "$inf" | tr -d ' ')
    IC=$(grep -cE '^[[:space:]]*- id:' "$inf" 2>/dev/null || true)
    INST_BYTES=$((INST_BYTES + IB))
    INST_TOTAL=$((INST_TOTAL + IC))
  done
  if [[ $INST_TOTAL -gt 0 || $INST_BYTES -gt 0 ]]; then
    ITOK=$(est_tokens_bytes "$INST_BYTES")
    ISTAT="OK"
    INOTE="$INST_TOTAL instinct(s), $INST_BYTES bytes"
    if [[ $INST_TOTAL -gt 25 ]]; then
      ISTAT="WARN"
      INOTE="$INST_TOTAL instinct(s) (>25 budget)"
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Prune/consolidate project instincts ($INST_TOTAL > 25): run /devflow.learn prune")
    fi
    record_ctx "Project instincts" "$ISTAT" "$ITOK" "$INOTE"
  fi
  # 5. Configured MCP server schema overhead
  MCP_COUNT=${#UNIQUE_MCPS[@]}
  if [[ "$DETECTED_CLIENT" == "Antigravity" ]]; then
    EAGER_TOOLS=0
    if command -v jq >/dev/null 2>&1; then
      for CFG in "${MCP_CONFIG_PATHS[@]}"; do
        [[ -f "$CFG" && "$CFG" != *".mcp.json" && "$CFG" != *".claude.json" ]] || continue
        EC=$(jq '[.mcpServers // {} | to_entries[] | (.value.tools // {}) | to_entries[] | select(.value.eager == true)] | length' "$CFG" 2>/dev/null || echo 0)
        EAGER_TOOLS=$((EAGER_TOOLS + EC))
      done
    fi
    MCP_TOK=$((EAGER_TOOLS * 150))
    record_ctx "Configured MCP schemas ($MCP_COUNT)" "OK" "$MCP_TOK" "$EAGER_TOOLS eager tool(s); remaining servers lazy via call_mcp_tool"
    AGY_CUST_TOK=$((CORE_SKILLS_TOK + AGY_AGENTS_TOK + AGY_RULES_TOK + MCP_TOK))
    if [[ $AGY_CUST_TOK -gt 20000 ]]; then
      PIPELINE_RESULTS+=("Antigravity Customization Cap|WARN|~$AGY_CUST_TOK / 20000 est. tokens (skills + agents + rules + eager MCP)")
      WARNINGS=$((WARNINGS + 1))
      REMEDIATIONS+=("Trim Antigravity startup customizations (~$AGY_CUST_TOK > 20,000 est. tokens): shorten descriptions or remove eager MCP flags")
    else
      PIPELINE_RESULTS+=("Antigravity Customization Cap|OK|~$AGY_CUST_TOK / 20000 est. tokens (skills + agents + rules + eager MCP)")
    fi
  else
    MCP_TOK=$((MCP_COUNT * 400))
    record_ctx "Configured MCP schemas ($MCP_COUNT)" "OK" "$MCP_TOK" "~400 tok/server heuristic"
  fi
fi

# Overall Verdict
OVERALL_STATUS="healthy"
EXIT_CODE=0
if [[ $CRITICAL_ERRORS -gt 0 ]]; then
  OVERALL_STATUS="unhealthy"
  EXIT_CODE=2
elif [[ $WARNINGS -gt 0 ]]; then
  OVERALL_STATUS="degraded"
  EXIT_CODE=1
fi

if [[ "$JSON_MODE" == true ]]; then
  # rows "a|b|c" → JSON objects with the given keys (jq only, no python)
  rows_json() {
    local keys="$1"; shift
    printf '%s\n' "$@" | jq -R --arg keys "$keys" '
      select(length > 0) | split("|") as $p
      | ($keys | split(",")) as $k
      | if ($p | length) >= ($k | length)
        then [range(0; $k | length) | {($k[.]): $p[.]}] | add
        else empty end' | jq -s '.'
  }
  jq -n \
    --arg status "$OVERALL_STATUS" --argjson exit_code "$EXIT_CODE" \
    --arg client "$DETECTED_CLIENT" --arg adapter "$DETECTED_ADAPTER" --arg adapter_status "$ADAPTER_STATUS" \
    --argjson mcp "$(rows_json name,tier,status,note ${MCP_RESULTS[@]+"${MCP_RESULTS[@]}"})" \
    --argjson cli "$(rows_json name,status,detail ${CLI_RESULTS[@]+"${CLI_RESULTS[@]}"})" \
    --argjson pipeline "$(rows_json check,status,detail ${PIPELINE_RESULTS[@]+"${PIPELINE_RESULTS[@]}"})" \
    --argjson remediations "$(printf '%s\n' ${REMEDIATIONS[@]+"${REMEDIATIONS[@]}"} | jq -R 'select(length > 0)' | jq -s '.')" \
    --argjson ctx_on "$CONTEXT_MODE" \
    --argjson ctx_total "$CONTEXT_TOTAL_TOKENS" \
    --argjson ctx "$(rows_json source,status,est_tokens,detail ${CONTEXT_RESULTS[@]+"${CONTEXT_RESULTS[@]}"})" \
    '{status: $status, exit_code: $exit_code, client: $client,
      adapter: {name: $adapter, status: $adapter_status},
      mcp_servers: $mcp, cli_tools: $cli, pipeline_health: $pipeline,
      remediations: $remediations}
      + (if $ctx_on then {context_audit: $ctx, context_total_est_tokens: $ctx_total} else {} end)'

  exit $EXIT_CODE
fi

# Human-readable terminal output
echo -e "${C_BOLD}DevFlow Doctor Diagnostic${C_RESET}"
echo -e "${C_GRAY}======================================================${C_RESET}"
echo -e "Client:  ${C_CYAN}$DETECTED_CLIENT${C_RESET}"
echo -e "Adapter: ${C_CYAN}$DETECTED_ADAPTER${C_RESET} (${ADAPTER_STATUS})"
if [[ ${#MCP_CONFIG_PATHS[@]} -gt 0 ]]; then
  echo -e "Configs: ${C_GRAY}$(IFS=', '; echo "${MCP_CONFIG_PATHS[*]}")"
fi
echo ""

# 1. MCP Servers
echo -e "${C_BOLD}1. Model Context Protocol (MCP) Baseline${C_RESET}"
for res in "${MCP_RESULTS[@]}"; do
  IFS='|' read -r name tier status note <<< "$res"
  case "$status" in
    OK)
      echo -e "  ${C_GREEN}✓${C_RESET} ${C_BOLD}$name${C_RESET} (${tier}) — ${C_GREEN}Configured${C_RESET}"
      ;;
    DEGRADED)
      echo -e "  ${C_YELLOW}⚠${C_RESET} ${C_BOLD}$name${C_RESET} (${tier}) — ${C_YELLOW}Absent (CLI fallback active)${C_RESET} — ${C_GRAY}$note${C_RESET}"
      ;;
    OPTIONAL)
      echo -e "  ${C_GRAY}·${C_RESET} ${C_BOLD}$name${C_RESET} (${tier}) — ${C_GRAY}Not configured (optional)${C_RESET} — ${C_GRAY}$note${C_RESET}"
      ;;
  esac
done
echo ""

# 2. CLI Toolchain
echo -e "${C_BOLD}2. CLI Toolchain${C_RESET}"
for res in "${CLI_RESULTS[@]}"; do
  IFS='|' read -r bin status detail <<< "$res"
  case "$status" in
    OK)
      echo -e "  ${C_GREEN}✓${C_RESET} ${C_BOLD}$bin${C_RESET} — ${C_GRAY}$detail${C_RESET}"
      ;;
    MISSING)
      echo -e "  ${C_RED}✗${C_RESET} ${C_BOLD}$bin${C_RESET} — ${C_RED}Missing required binary${C_RESET}"
      ;;
    OPTIONAL)
      echo -e "  ${C_YELLOW}⚠${C_RESET} ${C_BOLD}$bin${C_RESET} — ${C_YELLOW}Not found in PATH (optional)${C_RESET}"
      ;;
    INFO)
      echo -e "  ${C_GRAY}ℹ${C_RESET} ${C_BOLD}$bin${C_RESET} — ${C_GRAY}$detail${C_RESET}"
      ;;
  esac
done
echo ""

# 3. Pipeline & Workspace Health
echo -e "${C_BOLD}3. Pipeline & Workspace Health${C_RESET}"
for res in "${PIPELINE_RESULTS[@]}"; do
  IFS='|' read -r check status detail <<< "$res"
  case "$status" in
    OK)
      echo -e "  ${C_GREEN}✓${C_RESET} ${C_BOLD}$check${C_RESET}: $detail"
      ;;
    WARN)
      echo -e "  ${C_YELLOW}⚠${C_RESET} ${C_BOLD}$check${C_RESET}: $detail"
      ;;
    FAIL)
      echo -e "  ${C_RED}✗${C_RESET} ${C_BOLD}$check${C_RESET}: $detail"
      ;;
    INFO)
      echo -e "  ${C_GRAY}·${C_RESET} ${C_BOLD}$check${C_RESET}: $detail"
      ;;
  esac
done
echo ""

# 4. Startup Context Audit (--context)
if [[ "$CONTEXT_MODE" == true ]]; then
  echo -e "${C_BOLD}4. Startup Context Audit (--context)${C_RESET}"
  for res in "${CONTEXT_RESULTS[@]}"; do
    IFS='|' read -r src status tokens detail <<< "$res"
    case "$status" in
      OK)
        echo -e "  ${C_GREEN}✓${C_RESET} ${C_BOLD}$src${C_RESET} — ~${tokens} est. tokens ${C_GRAY}($detail)${C_RESET}"
        ;;
      WARN)
        echo -e "  ${C_YELLOW}⚠${C_RESET} ${C_BOLD}$src${C_RESET} — ~${tokens} est. tokens ${C_YELLOW}($detail)${C_RESET}"
        ;;
    esac
  done
  echo -e "  ${C_BOLD}Total estimated startup context:${C_RESET} ~${CONTEXT_TOTAL_TOKENS} tokens"
  echo ""
fi

# 5. Summary & Remediations
echo -e "${C_GRAY}──────────────────────────────────────────────────────${C_RESET}"
if [[ "$OVERALL_STATUS" == "healthy" ]]; then
  echo -e "Status: ${C_GREEN}${C_BOLD}HEALTHY${C_RESET} — All systems ready for DevFlow pipeline."
elif [[ "$OVERALL_STATUS" == "degraded" ]]; then
  echo -e "Status: ${C_YELLOW}${C_BOLD}DEGRADED${C_RESET} — Pipeline functional with graceful fallbacks ($WARNINGS warning(s))."
else
  echo -e "Status: ${C_RED}${C_BOLD}UNHEALTHY${C_RESET} — $CRITICAL_ERRORS critical issue(s) detected."
fi

if [[ ${#REMEDIATIONS[@]} -gt 0 ]]; then
  echo ""
  echo -e "${C_BOLD}Recommended Actions:${C_RESET}"
  for rem in "${REMEDIATIONS[@]}"; do
    echo -e "  - $rem"
  done
  echo ""
  echo -e "${C_GRAY}Tip: Run 'devflow.setup --mcp' to generate or update your client MCP configuration.${C_RESET}"
fi

exit $EXIT_CODE
