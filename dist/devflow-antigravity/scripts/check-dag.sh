#!/usr/bin/env bash
# check-dag.sh — Validate blueprint/roadmap Dependency DAG (cycles, blockers, parallel-safe lanes)
# Exit: 0 = valid DAG (prints critical path depth), 1 = cycle or parallel-safe violation, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-dag.sh <path/to/blueprint.md>
Parses the Dependency Graph / Blockers table, verifies zero cycles, checks
that [parallel-safe] rows do not share lanes under identical blockers, and prints critical path depth.
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

FILE="$1"
[ -f "$FILE" ] || { echo "ERROR: file not found: $FILE" >&2; exit 2; }

awk -F'|' '
  function trim(s) {
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
    return s
  }
  function norm_id(s) {
    s = trim(s)
    gsub(/[`\[\]]/, "", s)
    if (s ~ /^TASK-[0-9]+$/) sub(/^TASK-/, "", s)
    return s
  }
  /^\|/ {
    for (i = 1; i <= NF; i++) c[i] = trim($i)
    # Detect header row strictly by presence of a Blocker column (never overwrite on data rows)
    row_has_blk = 0
    for (i = 2; i <= NF; i++) {
      if (tolower(c[i]) ~ /blocker/) row_has_blk = 1
    }
    if (row_has_blk) {
      h_id = 2; h_lane = 0; h_blk = 0; h_par = 0
      for (i = 2; i <= NF; i++) {
        low = tolower(c[i])
        if (low ~ /^(task|step)/) h_id = i
        if (low ~ /^lane/) h_lane = i
        if (low ~ /blocker/) h_blk = i
        if (low ~ /parallel/) h_par = i
      }
      in_tbl = 1
      next
    }
    if (!in_tbl) next
    if (c[2] ~ /^-+$/ || c[2] == "") next

    raw_id = c[h_id]
    nid = norm_id(raw_id)
    if (nid !~ /^[0-9]{3}$/) next

    nodes[nid] = 1
    order_list[++n_cnt] = nid
    lane[nid] = (h_lane > 0 ? c[h_lane] : "")
    gsub(/`/, "", lane[nid])
    par_raw = (h_par > 0 ? tolower(c[h_par]) : "no")
    par[nid] = (par_raw ~ /^yes/ ? "yes" : "no")

    blk_raw = (h_blk > 0 ? c[h_blk] : "")
    gsub(/`/, "", blk_raw)
    blk_key[nid] = tolower(blk_raw)
    indeg[nid] = 0

    if (blk_raw != "" && tolower(blk_raw) !~ /^(none|—|-)$/) {
      m_cnt = split(blk_raw, toks, /[,[:space:]]+/)
      for (k = 1; k <= m_cnt; k++) {
        bid = norm_id(toks[k])
        if (bid ~ /^[0-9]{3}$/) {
          if (bid == nid) {
            self_cycle = 1
            print "CYCLE: " nid " blocks itself"
            exit 1
          }
          if (!(bid SUBSEP nid in edge_seen)) {
            edge_seen[bid, nid] = 1
            adj[bid] = (adj[bid] == "" ? nid : adj[bid] " " nid)
            indeg[nid]++
          }
        }
      }
    }
  }
  END {
    if (self_cycle) exit 1
    if (n_cnt == 0) {
      print "ERROR: no dependency table rows parsed from " FILENAME > "/dev/stderr"
      exit 2
    }

    # Kahn topological sort + longest path (portable BSD/GNU, catches cycles reliably)
    head = 1; tail = 0
    for (i = 1; i <= n_cnt; i++) {
      u = order_list[i]
      if (indeg[u] == 0) {
        q[++tail] = u
        depth[u] = 1
      } else {
        depth[u] = 1
      }
    }

    visited = 0
    max_depth = 0
    while (head <= tail) {
      u = q[head++]
      visited++
      if (depth[u] > max_depth) max_depth = depth[u]
      split(adj[u], kids, " ")
      for (k in kids) {
        v = kids[k]
        if (v == "") continue
        if (depth[u] + 1 > depth[v]) depth[v] = depth[u] + 1
        indeg[v]--
        if (indeg[v] == 0) q[++tail] = v
      }
    }

    if (visited < n_cnt) {
      print "CYCLE: circular dependency detected in " FILENAME
      exit 1
    }

    # Parallel-safe rows with non-empty shared lane & identical blockers conflict
    viol = 0
    for (i = 1; i <= n_cnt; i++) {
      u = order_list[i]
      if (par[u] != "yes" || lane[u] == "") continue
      for (j = i + 1; j <= n_cnt; j++) {
        v = order_list[j]
        if (par[v] == "yes" && lane[u] == lane[v] && blk_key[u] == blk_key[v]) {
          print "PARALLEL_CONFLICT: " u " and " v " share lane \x27" lane[u] "\x27 under blockers \x27" blk_key[u] "\x27"
          viol = 1
        }
      }
    }
    if (viol) exit 1

    print "DAG OK (critical_path=" max_depth ")"
    exit 0
  }
' "$FILE"
