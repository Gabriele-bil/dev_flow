#!/usr/bin/env bash
# validate-mermaid.sh — Validate Mermaid fenced blocks in Markdown files (D13)
# Runs fast bash structural checks always; invokes mmdc (mermaid-cli) when installed on PATH.
# Usage: bash validate-mermaid.sh [--strict] [--require] [--no-mmdc] [--max-nodes N] <file.md...>
# Exit 0: valid (or no blocks unless --require)
# Exit 1: Mermaid syntax error (or >max-nodes under --strict, or 0 blocks with --require)
# Exit 64: usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: validate-mermaid.sh [--strict] [--require] [--no-mmdc] [--max-nodes N] <file.md...>

Options:
  --strict         Treat node-budget exceedance (>max-nodes) and warnings as errors
  --require        Fail if target file(s) contain zero ```mermaid blocks
  --no-mmdc        Skip mermaid-cli (mmdc) even when installed on PATH
  --max-nodes N    Node warning threshold for flowchart/graph blocks (default: 20)
  -h, --help       Show this help
EOF
}

STRICT=false
REQUIRE=false
NO_MMDC=false
MAX_NODES=20
FILES=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --strict) STRICT=true; shift ;;
    --require) REQUIRE=true; shift ;;
    --no-mmdc) NO_MMDC=true; shift ;;
    --max-nodes)
      [[ "${2:-}" =~ ^[0-9]+$ ]] || { echo "validate-mermaid: --max-nodes requires an integer" >&2; exit 64; }
      MAX_NODES="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "validate-mermaid: unknown option '$1'" >&2; exit 64 ;;
    *) FILES+=("$1"); shift ;;
  esac
done

if [[ ${#FILES[@]} -eq 0 ]]; then
  echo "validate-mermaid: expected at least one file" >&2
  exit 64
fi

HAS_MMDC=false
if [[ "$NO_MMDC" == false ]] && command -v mmdc >/dev/null 2>&1; then
  HAS_MMDC=true
fi

TOTAL_BLOCKS=0
ERRORS=0
WARNINGS=0

validate_block_awk() {
  local block_file="$1" max_n="$2"
  awk -v max_nodes="$max_n" '
    BEGIN {
      seen_header = 0
      nonempty = 0
      err = 0
      warn = 0
      is_graph = 0
      nodes = ""
      node_count = 0
      valid_hdr = "^(flowchart|graph|sequenceDiagram|classDiagram|stateDiagram|stateDiagram-v2|erDiagram|gantt|pie|gitGraph|journey|mindmap|timeline|C4Context|C4Container|C4Component|C4Dynamic|architecture-beta|block-beta|quadrantChart|sankey-beta|xychart-beta)([[:space:]]|$)"
    }
    {
      line = $0
      sub(/\r$/, "", line)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
      if (line == "" || line ~ /^%%/) next
      nonempty++

      if (!seen_header) {
        if (line ~ valid_hdr) {
          seen_header = 1
          if (line ~ /^(flowchart|graph)([[:space:]]|$)/) is_graph = 1
        } else {
          printf "ERR:invalid or missing Mermaid diagram type on line: %s\n", line
          err++
          exit 0
        }
        next
      }

      if (line ~ /^subgraph([[:space:]]|$)/ || line == "end" || line ~ /^(classDef|class|style|linkStyle|click|direction)[[:space:]]/) {
        next
      }

      # Track node IDs in flowchart/graph for size budget
      if (is_graph) {
        tmp = line
        # Strip quoted strings so text inside quotes does not confuse brackets/nodes
        gsub(/"[^"]*"/, "\"\"", tmp)
        if (tmp ~ /(-->|-.->|==>|--[[:space:]]|---)[[:space:]]*$/) {
          printf "ERR:dangling edge with missing target: %s\n", line
          err++
        }
        # Rough node extraction: tokens before [ ( { or around edges
        n = split(tmp, toks, /[[:space:]]+/)
        for (i = 1; i <= n; i++) {
          t = toks[i]
          if (t ~ /^(-->|-.->|==>|--|---|o--o|x--x|<-->|\|.*\|)$/) continue
          sub(/[\[\(\{].*/, "", t)
          if (t ~ /^[A-Za-z0-9_.-]+$/ && t != "subgraph" && t != "end") {
            if (index(nodes, "|" t "|") == 0) {
              nodes = nodes "|" t "|"
              node_count++
            }
          }
        }
      }

      # Check balanced quotes and brackets on flowchart/graph lines
      # (skip free-form text messages after ":" in sequenceDiagram/erDiagram/stateDiagram)
      check_line = line
      if (!is_graph && check_line ~ /:/) {
        next
      }

      # Count unescaped double quotes
      q = 0
      sq = 0; cr = 0; pr = 0
      in_q = 0
      len = length(check_line)
      for (i = 1; i <= len; i++) {
        ch = substr(check_line, i, 1)
        prev = (i > 1) ? substr(check_line, i - 1, 1) : ""
        if (ch == "\"" && prev != "\\") {
          in_q = !in_q
          q++
          continue
        }
        if (in_q) continue
        if (ch == "[") sq++
        else if (ch == "]") sq--
        else if (ch == "{") cr++
        else if (ch == "}") cr--
        else if (ch == "(") pr++
        else if (ch == ")") pr--
        if (sq < 0 || cr < 0 || pr < 0) {
          printf "ERR:unexpected closing bracket in line: %s\n", line
          err++
          break
        }
      }
      if (q % 2 != 0) {
        printf "ERR:unclosed double quote in line: %s\n", line
        err++
      } else if (sq != 0 || cr != 0 || pr != 0) {
        printf "ERR:unbalanced brackets in line: %s\n", line
        err++
      }
    }
    END {
      if (nonempty == 0) {
        print "ERR:empty mermaid block"
        err++
      } else if (!seen_header && err == 0) {
        print "ERR:missing Mermaid diagram header"
        err++
      } else if (is_graph && max_nodes > 0 && node_count > max_nodes) {
        printf "WARN:diagram has %d nodes (budget <=%d); consider splitting\n", node_count, max_nodes
      }
    }
  ' "$block_file"
}

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

for f in "${FILES[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "✗ validate-mermaid: file not found: $f" >&2
    ERRORS=$((ERRORS + 1))
    continue
  fi

  # Extract mermaid blocks into TMP_DIR/block_N.mmd and detect unclosed fences
  extract_out=$(awk -v outdir="$TMP_DIR" '
    BEGIN { in_m = 0; blk = 0; start_line = 0 }
    /^[[:space:]]*```[[:space:]]*mermaid([[:space:]]|$)/ {
      if (in_m) {
        printf "ERR:%d:nested mermaid fence\n", NR
      } else {
        in_m = 1
        blk++
        start_line = NR
        fname = outdir "/block_" blk ".mmd"
        printf "" > fname
      }
      next
    }
    in_m && /^[[:space:]]*```[[:space:]]*$/ {
      printf "BLK:%d:%s\n", start_line, fname
      in_m = 0
      close(fname)
      next
    }
    in_m {
      print $0 >> fname
    }
    END {
      if (in_m) {
        printf "ERR:%d:unclosed ```mermaid fence\n", start_line
      }
    }
  ' "$f")

  while IFS= read -r rec; do
    [[ -n "$rec" ]] || continue
    case "$rec" in
      ERR:*)
        rest="${rec#ERR:}"
        lno="${rest%%:*}"
        msg="${rest#*:}"
        echo "✗ ${f}:${lno}: ${msg}" >&2
        ERRORS=$((ERRORS + 1))
        ;;
      BLK:*)
        rest="${rec#BLK:}"
        lno="${rest%%:*}"
        bfile="${rest#*:}"
        TOTAL_BLOCKS=$((TOTAL_BLOCKS + 1))

        while IFS= read -r bmsg; do
          [[ -n "$bmsg" ]] || continue
          case "$bmsg" in
            ERR:*)
              echo "✗ ${f}:${lno}: ${bmsg#ERR:}" >&2
              ERRORS=$((ERRORS + 1))
              ;;
            WARN:*)
              echo "⚠ ${f}:${lno}: ${bmsg#WARN:}" >&2
              WARNINGS=$((WARNINGS + 1))
              ;;
          esac
        done < <(validate_block_awk "$bfile" "$MAX_NODES")

        if [[ "$HAS_MMDC" == true ]]; then
          svg_out="${bfile}.svg"
          mmdc_err=$(mktemp "$TMP_DIR/mmdc.XXXXXX")
          if ! mmdc -i "$bfile" -o "$svg_out" >/dev/null 2>"$mmdc_err"; then
            first_err=$(head -3 "$mmdc_err" | tr '\n' ' ')
            echo "✗ ${f}:${lno}: mmdc failed: ${first_err:-unknown render error}" >&2
            ERRORS=$((ERRORS + 1))
          fi
        fi
        ;;
    esac
  done <<< "$extract_out"
done

if [[ "$REQUIRE" == true && "$TOTAL_BLOCKS" -eq 0 ]]; then
  echo "✗ validate-mermaid: no \`\`\`mermaid blocks found (expected >=1)" >&2
  ERRORS=$((ERRORS + 1))
fi

if [[ "$STRICT" == true && "$WARNINGS" -gt 0 ]]; then
  ERRORS=$((ERRORS + WARNINGS))
fi

if [[ "$ERRORS" -gt 0 ]]; then
  echo "validate-mermaid: $ERRORS error(s), $WARNINGS warning(s) across $TOTAL_BLOCKS block(s)" >&2
  exit 1
fi

mmdc_note="mmdc: skipped (not installed)"
[[ "$NO_MMDC" == true ]] && mmdc_note="mmdc: disabled"
[[ "$HAS_MMDC" == true ]] && mmdc_note="mmdc: verified"
echo "✓ validate-mermaid: $TOTAL_BLOCKS block(s) valid ($mmdc_note)"
exit 0
