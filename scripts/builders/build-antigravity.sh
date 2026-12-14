#!/usr/bin/env bash
# build-antigravity.sh — Genera dist/devflow-antigravity/ per Antigravity CLI (agy).
# Richiede build-claude.sh già eseguito (parte da dist/devflow/).
# Variabili richieste (esportate da build-plugin.sh):
#   DIST_DIR, NAME, VERSION, DESCRIPTION, AUTHOR, ROOT_DIR, TEMPLATE_DIR
#
# Albero separato da quello Claude Code perché i due host divergono:
#   - hooks.json nella radice, formato (agy 1.5.x) {"<nome>": {"<Evento>": [...]}}:
#     eventi tool [{matcher, hooks: [{command, timeout?}]}], eventi di ciclo di
#     vita [{command, timeout?}]; restano solo SessionStart, PreToolUse,
#     PostToolUse e Stop: gli eventi assenti in Antigravity (PreCompact,
#     Pre/PostModelSwitch, PostToolUseFailure, UserPromptSubmit, SubagentStop,
#     SessionEnd) e la voce SessionStart "compact" sono esclusi, e
#     metrics-collect.sh prompt passa su PreInvocation; esclusi anche gli hook
#     inerti su agy (post-bash-output-filter.sh esce se DF_HOST != claude;
#     pre/post-fetch-cache.sh non hanno output del tool nel PostToolUse di agy);
#     matcher tradotti nei nomi tool attivi di agy; gli hook async: true vengono
#     incapsulati con hooks/lib/async-run.sh (ADR 0025) mentre le guardie restano
#     sincrone (stdout scartato, ma df_context/df_notify su PostToolUse/Stop
#     passano dalla coda pending_agy_* di lib/emit.sh, svuotata da
#     pre-invocation.sh); ogni comando riceve DEVFLOW_HOST/DEVFLOW_EVENT e gira
#     dalla radice del plugin.
#   - le skill sono i comandi slash: name = nome della cartella (devflow-<passo>,
#     /devflow-<passo>), e /devflow:<passo> del build Claude Code → /devflow-<passo>.
#   - frontmatter: via i campi solo-Claude Code da skill e agenti;
#     disable-model-invocation resta: agy lo rispetta;
#     `tools` e `model` degli agenti tradotti nei valori nativi di agy.
#   - rules/: orientamento statico complementare a SessionStart/PreInvocation.
#   - @devflow/<dir>/ e ${CLAUDE_PLUGIN_ROOT} → ${DEVFLOW_PLUGIN_ROOT} (risolto a runtime, ADR 0026).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

step "Build Antigravity CLI plugin"

[ -d "$DIST_DIR/skills" ] || fail "skills/ non trovata in $DIST_DIR — eseguire prima build-claude.sh"

AGY_DIR="${AGY_DIST_DIR:-$ROOT_DIR/dist/$NAME-antigravity}"
AGY_RUNTIME_TOKEN="\${DEVFLOW_PLUGIN_ROOT}"

rm -rf "$AGY_DIR"
mkdir -p "$AGY_DIR"
# AGENTS.md escluso: agy carica regole solo da rules/ (orientamento → rules/)
for ITEM in skills adapters hooks agents references config.md ETHOS.md agent.yaml README.md LICENSE; do
  [ -e "$DIST_DIR/$ITEM" ] && cp -R "$DIST_DIR/$ITEM" "$AGY_DIR/$ITEM"
done
mkdir -p "$AGY_DIR/scripts"
if [ -d "$DIST_DIR/scripts" ]; then
  cp -R "$DIST_DIR/scripts/." "$AGY_DIR/scripts/"
fi
if [ -f "$TEMPLATE_DIR/scripts/agy-statusline.sh" ]; then
  cp "$TEMPLATE_DIR/scripts/agy-statusline.sh" "$AGY_DIR/scripts/agy-statusline.sh"
fi
if [ -d "$TEMPLATE_DIR/assets" ]; then
  cp -R "$TEMPLATE_DIR/assets" "$AGY_DIR/assets"
fi
rm -f "$AGY_DIR/hooks/hooks.json"
chmod +x "$AGY_DIR"/hooks/*.sh "$AGY_DIR"/hooks/lib/*.sh "$AGY_DIR"/scripts/*.sh 2>/dev/null || true
find "$AGY_DIR/skills" "$AGY_DIR/adapters" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
ok "Albero copiato (senza commands/ e manifest Claude Code)"

# ── Manifest ──────────────────────────────────────────────────────────────────
step "Generazione plugin.json"
mkdir -p "$AGY_DIR/.antigravity-plugin"
AGY_KEYWORDS_JSON=$(printf '%s' "${KEYWORDS_JSON:-[]}" | jq -c 'map(select(. != "claude-code")) + ["antigravity"] | unique')
LOGO_REL=""
[ -f "$AGY_DIR/assets/logo.svg" ] && LOGO_REL="assets/logo.svg"
if ! jq -n \
  --arg name        "$NAME" \
  --arg displayName "DevFlow" \
  --arg version     "$VERSION" \
  --arg description "$DESCRIPTION" \
  --arg author      "$AUTHOR" \
  --arg license     "${LICENSE_ID:-MIT}" \
  --arg logo        "$LOGO_REL" \
  --arg repository  "${REPOSITORY:-}" \
  --arg homepage    "${HOMEPAGE:-}" \
  --argjson keywords "${AGY_KEYWORDS_JSON:-[]}" \
  '{
    "$schema": "https://antigravity.google/schemas/v1/plugin.json",
    name: $name,
    displayName: $displayName,
    version: $version,
    description: $description,
    suggestedPrompts: [
      "Run /devflow-setup to configure DevFlow for this workspace",
      "Run /devflow-status to check the active feature and next step",
      "Run /devflow-task to turn a feature idea into a structured spec"
    ],
    author: {name: $author},
    license: $license
  }
  + (if $logo       != "" then {logo: $logo}             else {} end)
  + (if $repository != "" then {repository: $repository} else {} end)
  + (if $homepage   != "" then {homepage:   $homepage}   else {} end)
  + (if ($keywords | length) > 0 then {keywords: $keywords} else {} end)' \
  > "$AGY_DIR/.antigravity-plugin/plugin.json"; then
  fail "jq: generazione plugin.json fallita"
fi
ok ".antigravity-plugin/plugin.json"

# ── hooks.json ────────────────────────────────────────────────────────────────
step "Traduzione hooks/hooks.json → hooks.json (formato agy)"
if ! jq --arg name "$NAME" '
  def tool_matcher:
    if . == null or . == "*" or . == "" then ".*"
    else split("|") | map(
      if . == "Bash" then "run_command"
      elif . == "Write" then "write_file"
      elif . == "Edit" or . == "MultiEdit" then "edit_file"
      elif . == "Read" then "read_file"
      elif . == "WebFetch" then "read_url_content"
      elif . == "Agent" or . == "Task" then "invoke_subagent"
      else . end) | unique | join("|")
    end;
  def agy_command($event):
    "DEVFLOW_HOST=antigravity DEVFLOW_EVENT=\($event) "
    + (sub("\"\\$\\{CLAUDE_PLUGIN_ROOT\\}/"; "\"") | sub("\\$\\{CLAUDE_PLUGIN_ROOT\\}/"; ""));
  # Hook inerti su agy: non registrati (vedi intestazione).
  def agy_inert:
    .command | test("hooks/(post-bash-output-filter|pre-fetch-cache|post-fetch-cache|post-turn-budget)\\.sh");
  def agy_handler($event):
    (.command | agy_command($event)) as $cmd
    | (.timeout // 10) as $to
    | if .async == true then
        {command: "bash \"hooks/lib/async-run.sh\" \($to) \($cmd | @sh)", timeout: 5}
      else
        {command: $cmd} + (if .timeout != null then {timeout: .timeout} else {} end)
      end;
  .hooks
  | with_entries(select(.key | IN("SessionStart", "PreToolUse", "PostToolUse", "Stop")))
  | with_entries(.key as $event | .value |= [
      .[] | select(($event == "SessionStart" and .matcher == "compact") | not)
      | (.matcher | tool_matcher) as $m
      | .hooks[] | select(agy_inert | not) | agy_handler($event) as $h
      | if ($event | IN("PreToolUse", "PostToolUse"))
        then {matcher: $m, hooks: [$h]}
        else $h end
    ])
  | . + {
      PreInvocation: [
        {command: "DEVFLOW_HOST=antigravity DEVFLOW_EVENT=PreInvocation bash \"hooks/pre-invocation.sh\"", timeout: 5},
        {command: "DEVFLOW_HOST=antigravity DEVFLOW_EVENT=PreInvocation bash \"hooks/metrics-collect.sh\" prompt", timeout: 10}
      ]
    }
  | {($name): .}
' "$DIST_DIR/hooks/hooks.json" > "$AGY_DIR/hooks.json"; then
  fail "jq: traduzione hooks.json fallita"
fi
ok "hooks.json: $(jq -r '[.[] | to_entries[] | .value | length] | add' "$AGY_DIR/hooks.json") hook, eventi $(jq -r '[.[] | keys[]] | join(", ")' "$AGY_DIR/hooks.json")"

# ── Frontmatter ───────────────────────────────────────────────────────────────
# strip_frontmatter_keys <file> <key...> — rimuove le chiavi (e le righe di
# continuazione indentate) dal primo blocco --- … --- del file.
strip_frontmatter_keys() {
  local file="$1"; shift
  local keys="|$*|"; keys="${keys// /|}"
  awk -v keys="$keys" '
    NR == 1 && $0 == "---" { fm = 1; print; next }
    fm && $0 == "---" { fm = 0; skip = 0; print; next }
    fm {
      if (match($0, /^[A-Za-z_-]+:/)) {
        k = substr($0, 1, RLENGTH - 1)
        skip = index(keys, "|" k "|") > 0
      } else if ($0 !~ /^[[:space:]]/) { skip = 0 }
      if (!skip) print
      next
    }
    { print }
  ' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
}

step "Frontmatter skill e agenti"
# disable-model-invocation non è qui: agy lo rispetta (la skill non si attiva
# da sola e resta invocabile come /<nome>).
# user-invocable: solo Claude Code (nasconde la skill dal menu slash); su agy
# devflow-beautify resta visibile come /devflow-beautify.
CLAUDE_ONLY_SKILL_KEYS="model effort allowed-tools disallowed-tools context agent background user-invocable"
while IFS= read -r f; do
  # shellcheck disable=SC2086
  strip_frontmatter_keys "$f" $CLAUDE_ONLY_SKILL_KEYS
done < <(find "$AGY_DIR/skills" "$AGY_DIR/adapters" -name SKILL.md)
USER_ONLY_CC="$(grep -l '^disable-model-invocation: true' "$DIST_DIR"/skills/*/SKILL.md | wc -l | tr -d ' ')"
USER_ONLY_AGY="$(grep -l '^disable-model-invocation: true' "$AGY_DIR"/skills/*/SKILL.md | wc -l | tr -d ' ')"
[ "$USER_ONLY_CC" = "$USER_ONLY_AGY" ] || fail "disable-model-invocation perso: $USER_ONLY_CC skill in Claude Code, $USER_ONLY_AGY in Antigravity"

# agy_tools "Read, Grep, Bash" → "[read_file, run_command]".
# Usa esclusivamente i nomi tool attivi di agy (read_file, write_file, edit_file,
# run_command, search_web, invoke_subagent); nomi legacy non mappati possono
# causare hang nei subagenti (docs/subagents.md).
agy_tools() {
  local out="" t m
  for t in $(printf '%s' "$1" | tr ',[]' '   '); do
    case "$t" in
      Read|Grep|Glob) m="read_file" ;;
      Bash) m="run_command" ;;
      Write) m="write_file" ;;
      Edit|MultiEdit) m="edit_file" ;;
      WebFetch|WebSearch) m="search_web" ;;
      Agent|Task) m="invoke_subagent" ;;
      *) return 1 ;;
    esac
    out="$out $m"
  done
  printf '[%s]' "$(printf '%s\n' $out | awk '!seen[$0]++' | paste -sd, - | sed 's/,/, /g')"
}

agy_model() {
  case "$1" in
    haiku) echo "flash_lite" ;;
    opus) echo "pro" ;;
    sonnet|inherit|"") echo "inherit" ;;
    *) echo "inherit" ;;
  esac
}

for f in "$AGY_DIR"/agents/*.md; do
  [ -f "$f" ] || continue
  AGENT_NAME="$(basename "$f" .md)"
  CC_TOOLS="$(awk 'NR > 1 && /^---$/ { exit } /^tools:/ { sub(/^tools:[[:space:]]*/, ""); print }' "$f")"
  CC_MODEL="$(awk 'NR > 1 && /^---$/ { exit } /^model:/ { sub(/^model:[[:space:]]*/, ""); gsub(/[[:space:]]+/, ""); print }' "$f")"
  strip_frontmatter_keys "$f" tools disallowedTools model effort maxTurns experimental color
  if [ -n "$CC_TOOLS" ]; then
    AGY_TOOLS="$(agy_tools "$CC_TOOLS")" || fail "$(basename "$f"): tool senza equivalente agy in '$CC_TOOLS' — aggiungerlo ad agy_tools"
  else
    # Senza tools su Claude Code eredita tutto; set esplicito per step-runner
    AGY_TOOLS="$(agy_tools "Read, Grep, Glob, Bash, Write, Edit")"
  fi
  AGY_MODEL="$(agy_model "$CC_MODEL")"
  MAIN_AGENT="false"
  case "$AGENT_NAME" in
    code-reviewer|security-auditor) MAIN_AGENT="true" ;;
  esac
  EXTRA_POL=""
  if [ -n "$CC_TOOLS" ] && ! grep -qE '\bBash\b' <<< "$CC_TOOLS"; then
    EXTRA_POL="off"
  fi
  TOOLS_LINE="tools: $AGY_TOOLS"
  awk -v t="$TOOLS_LINE" -v m="model: $AGY_MODEL" -v ma="mainAgent: $MAIN_AGENT" -v ep="$EXTRA_POL" \
    'NR == 1 && $0 == "---" { print; print "subagent: true"; print ma; print m; if (t != "") print t; if (ep != "") { print "commandExecutionPolicy: off"; print "inheritMcp: false" } next } { print }' \
    "$f" > "$f.tmp" && mv "$f.tmp" "$f"
done
# Un agente senza Write/Edit su Claude Code non deve averli su Antigravity
for f in "$DIST_DIR"/agents/*.md; do
  [ -f "$f" ] || continue
  if awk 'NR > 1 && /^---$/ { exit } /^disallowedTools:/ && /Write/' "$f" | grep -c . >/dev/null; then
    grep -qE '^tools: .*(write_file|edit_file)' "$AGY_DIR/agents/$(basename "$f")" \
      && fail "$(basename "$f"): tool di scrittura nel build Antigravity"
    grep -q '^tools: \[' "$AGY_DIR/agents/$(basename "$f")" || fail "$(basename "$f"): tools mancante nel build Antigravity (l'agente avrebbe i tool di scrittura di default)"
  fi
done
# Nessun nome tool legacy ritirato negli agenti Antigravity
LEGACY_AGENT_TOOLS="$(grep -rnE '\b(view_file|write_to_file|replace_file_content|multi_replace_file_content|grep_search|find_by_name|list_dir|read_url_content)\b' "$AGY_DIR/agents/" || true)"
[ -z "$LEGACY_AGENT_TOOLS" ] || fail "nomi tool legacy negli agenti Antigravity: $LEGACY_AGENT_TOOLS"
ok "Campi solo-Claude Code rimossi, tools/model/mainAgent degli agenti tradotti"

# Percorsi del plugin: nessun percorso assoluto di installazione nei sorgenti
# distribuiti; hooks e script derivano la propria root via dirname "$0", mentre
# le skill usano il token ${DEVFLOW_PLUGIN_ROOT} risolto a runtime da session-start.sh
# (così la stessa build funziona sia in user scope sia in workspace scope, ADR 0026).
step "Percorsi del plugin → $AGY_RUNTIME_TOKEN"
PLUGIN_DIRS_RE='(references|adapters|skills|agents|scripts|assets)'
while IFS= read -r f; do
  sed -E -e '/^> \*\*Plugin root:\*\*/d' \
    -e "s#@devflow/${PLUGIN_DIRS_RE}/#$AGY_RUNTIME_TOKEN/\1/#g" \
    -e "s#\\\$\\{CLAUDE_PLUGIN_ROOT\\}#$AGY_RUNTIME_TOKEN#g" "$f" > "$f.tmp" && mv "$f.tmp" "$f"
done < <(find "$AGY_DIR/skills" "$AGY_DIR/references" "$AGY_DIR/agents" "$AGY_DIR/adapters" \
  -name '*.md' ! -path '*/templates/*' ! -path '*/assets/*.template.md' 2>/dev/null)
LEFT="$(find "$AGY_DIR/skills" "$AGY_DIR/references" "$AGY_DIR/agents" "$AGY_DIR/adapters" \
  -name '*.md' ! -path '*/templates/*' ! -path '*/assets/*.template.md' -exec grep -lE "@devflow/${PLUGIN_DIRS_RE}/|CLAUDE_PLUGIN_ROOT|Plugin root:" {} + 2>/dev/null || true)"
[ -z "$LEFT" ] || fail "percorsi non tradotti in: $LEFT"
ABS_AGY="$(grep -rlE '(\$HOME|~/)\.gemini/config/plugins' "$AGY_DIR/skills" "$AGY_DIR/references" "$AGY_DIR/agents" "$AGY_DIR/adapters" "$AGY_DIR/hooks" "$AGY_DIR/hooks.json" 2>/dev/null || true)"
[ -z "$ABS_AGY" ] || fail "percorsi assoluti ~/.gemini/config/plugins vietati in build Antigravity (ADR 0026): $ABS_AGY"
ok "Percorsi del plugin risolti (runtime token ${AGY_RUNTIME_TOKEN})"

# ── Nomi slash ────────────────────────────────────────────────────────────────
# Il build Claude Code accorcia name: devflow-<passo> in name: <passo> (comando
# /devflow:<passo>). agy non mette prefissi di plugin e vuole name uguale alla
# cartella: qui il comando resta /devflow-<passo>, che non collide con /plan & co.
step "Nomi slash → /$NAME-<passo>"
for d in "$AGY_DIR"/skills/*/; do
  f="$d/SKILL.md"; [ -f "$f" ] || continue
  dir_name="$(basename "$d")"
  awk -v n="$dir_name" 'NR > 1 && /^---$/ { fm = 1 } !fm && !done && /^name:/ { print "name: " n; done = 1; next } { print }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
done
AGY_STEPS_RE="$(find "$AGY_DIR/skills" -mindepth 1 -maxdepth 1 -type d -name "$NAME-*" | sed "s#.*/$NAME-##" | sort -r | paste -sd'|' -)"
while IFS= read -r f; do
  sed -E "s#/${NAME}:(${AGY_STEPS_RE})([^a-z-]|\$)#/${NAME}-\1\2#g" "$f" > "$f.tmp"
  [ -x "$f" ] && chmod +x "$f.tmp"
  mv "$f.tmp" "$f"
done < <(grep -rlE "/${NAME}:(${AGY_STEPS_RE})" "$AGY_DIR" --include='*.md' --include='*.sh' --include='*.yaml' --include='*.html' --include='*.json' --include='*.txt' 2>/dev/null)
find "$AGY_DIR" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
LEFT="$(grep -rlE "/${NAME}:(${AGY_STEPS_RE})([^a-z-]|\$)" "$AGY_DIR" 2>/dev/null || true)"
[ -z "$LEFT" ] || fail "/$NAME:<passo> non tradotto in: $LEFT"
ok "Skill invocabili come /$NAME-<passo>"

# ── Nomi dei tool ─────────────────────────────────────────────────────────────
# Il build Claude Code ha lasciato `AskUserQuestion`: qui diventa ask_question,
# tranne nelle righe di tabella etichettate per host (**Claude Code**), dove la
# sintassi della chiamata è quella di Claude Code.
step "Nomi dei tool → Antigravity"
while IFS= read -r f; do
  sed -E '/\*\*Claude Code\*\*/!s#AskUserQuestion#ask_question#g' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
done < <(grep -rl 'AskUserQuestion' "$AGY_DIR/skills" "$AGY_DIR/references" "$AGY_DIR/agents" "$AGY_DIR/adapters" 2>/dev/null)
LEFT="$(grep -rn 'AskUserQuestion' "$AGY_DIR/skills" "$AGY_DIR/references" "$AGY_DIR/agents" "$AGY_DIR/adapters" 2>/dev/null | grep -v '\*\*Claude Code\*\*' || true)"
[ -z "$LEFT" ] || fail "AskUserQuestion rimasto fuori dalle righe per host: $LEFT"
ok "Domande all'utente: ask_question"

# ── rules/ ────────────────────────────────────────────────────────────────────
step "rules/devflow-orientation.md"
mkdir -p "$AGY_DIR/rules"
{
  printf '%s\n' '---' 'trigger: model_decision' \
    'description: DevFlow pipeline routing — which devflow skill to run next for a spec-driven feature (task, plan, implement, test, ship, pr).' '---' ''
  cat "$AGY_DIR/references/orientation.md"
} > "$AGY_DIR/rules/devflow-orientation.md"
ok "rules/devflow-orientation.md"

if command -v agy >/dev/null 2>&1; then
  step "agy plugin validate --strict"
  agy plugin validate --strict "$AGY_DIR" || fail "agy plugin validate --strict fallito"
fi
