#!/usr/bin/env bash
# test-threejs-scripts.sh — Fixtures for threejs adapter scripts (check-layers.sh, check-threejs.sh)
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LAYERS="$SCRIPT_DIR/check-layers.sh"
WRAP="$SCRIPT_DIR/check-threejs.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }
assert_has() { grep -qF -- "$3" <<< "$2" && pass "$1" || fail "$1" "missing '$3'"; }

setup() {
  T=$(mktemp -d)
  mkdir -p "$T/src/state" "$T/src/ui" "$T/src/scene" "$T/src/systems"
}
teardown() { rm -rf "$T"; T=""; }

echo "── threejs adapter scripts ─────────────────────────────"

bash "$LAYERS" --help >/dev/null
assert_eq "T1: check-layers --help exits 0" "$?" "0"
bash "$WRAP" --help >/dev/null
assert_eq "T2: check-threejs --help exits 0" "$?" "0"
bash "$LAYERS" /nonexistent >/dev/null 2>&1
assert_eq "T3: check-layers missing dir exits 2" "$?" "2"
bash "$WRAP" --rule nope >/dev/null 2>&1
assert_eq "T4: check-threejs unknown rule exits 2" "$?" "2"

setup
cat > "$T/src/state/game.ts" <<'TS'
import { createStore } from 'zustand/vanilla';
import type { Vector3 } from 'three';
export const gameStore = createStore(() => ({ score: 0 }));
TS
cat > "$T/src/ui/hud.ts" <<'TS'
import { gameStore } from '../state/game';
TS
cat > "$T/src/scene/world.ts" <<'TS'
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { gameStore } from '../state/game';
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
TS
bash "$WRAP" "$T/src" >/dev/null
assert_eq "T5: clean layered project passes (0)" "$?" "0"
teardown

setup
cat > "$T/src/state/game.ts" <<'TS'
import * as THREE from 'three';
import { hud } from '../ui/hud';
TS
cat > "$T/src/ui/hud.ts" <<'TS'
import { Mesh } from 'three';
TS
cat > "$T/src/scene/world.ts" <<'TS'
import { showToast } from '../ui/toast';
renderer.outputEncoding = THREE.sRGBEncoding;
TS
OUT=$(bash "$WRAP" "$T/src" 2>&1); RC=$?
assert_eq "T6: violations exit 1" "$RC" "1"
assert_has "T7: three in state flagged" "$OUT" "state/game.ts:1:"
assert_has "T8: ui import in state flagged" "$OUT" "state/game.ts:2:"
assert_has "T9: three in ui flagged" "$OUT" "ui/hud.ts:1:"
assert_has "T10: ui import in scene flagged" "$OUT" "scene/world.ts:1:"
assert_has "T11: common scan runs through wrapper" "$OUT" "[common-threejs]"
bash "$WRAP" --warn "$T/src" >/dev/null 2>&1
assert_eq "T12: --warn exits 0 on findings" "$?" "0"
OUT=$(bash "$WRAP" --rule threejs-architecture "$T/src" 2>&1)
grep -qF "[common-threejs]" <<< "$OUT"
assert_eq "T13: --rule limits to one check" "$?" "1"
teardown

echo "  $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
