#!/usr/bin/env bash
# test-scan-threejs.sh — Positive & negative fixtures for common-threejs/scripts/scan-threejs.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHK="$SCRIPT_DIR/scan-threejs.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }
assert_has() { grep -qF -- "$3" <<< "$2" && pass "$1" || fail "$1" "missing '$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── scan-threejs.sh ─────────────────────────────────────"

bash "$CHK" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

bash "$CHK" /nonexistent/path >/dev/null 2>&1
assert_eq "T2: missing path exits 2" "$?" "2"

setup
cat > "$T/good.ts" <<'EOF'
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
const geometry = new THREE.BufferGeometry();
EOF
cat > "$T/good-webgpu.ts" <<'EOF'
import type { Mesh } from 'three';
import * as THREE from 'three/webgpu';
import { color } from 'three/tsl';
const material = new THREE.MeshStandardNodeMaterial();
material.colorNode = color(0xff0000);
EOF
cat > "$T/Scene.tsx" <<'EOF'
import { Canvas, useFrame } from '@react-three/fiber';
function Box() {
  useFrame((_, delta) => { ref.current.rotation.y += delta; });
  return <mesh ref={ref} />;
}
export const Scene = () => <Canvas dpr={[1, 2]}><Box /></Canvas>;
EOF
bash "$CHK" "$T" >/dev/null
assert_eq "T3: current-API code passes (0)" "$?" "0"
teardown

setup
cat > "$T/legacy.js" <<'EOF'
import * as THREE from 'three';
import { OrbitControls } from 'three/examples/js/controls/OrbitControls';
renderer.outputEncoding = THREE.sRGBEncoding;
renderer.useLegacyLights = false;
const g = new THREE.Geometry();
renderer.setPixelRatio(window.devicePixelRatio);
const clock = new THREE.Clock();
EOF
cat > "$T/index.html" <<'EOF'
<script src="https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js"></script>
EOF
cat > "$T/gpu.ts" <<'EOF'
import * as THREE from 'three';
import { WebGPURenderer } from 'three/webgpu';
const m = new THREE.ShaderMaterial({ vertexShader, fragmentShader });
EOF
cat > "$T/Spin.tsx" <<'EOF'
import { useFrame } from '@react-three/fiber';
useFrame(() => setAngle((a) => a + 0.01));
EOF
set +e
OUT=$(bash "$CHK" "$T" 2>&1)
RC=$?
assert_eq "T4: legacy code exits 1" "$RC" "1"
assert_has "T5: outputEncoding flagged with fix" "$OUT" "legacy.js:3:renderer.outputEncoding = THREE.sRGBEncoding; — encoding API replaced in r152"
assert_has "T6: useLegacyLights flagged" "$OUT" "legacy.js:4:"
assert_has "T7: examples/js flagged" "$OUT" "legacy.js:2:"
assert_has "T8: Geometry flagged" "$OUT" "legacy.js:5:"
assert_has "T9: uncapped DPR flagged" "$OUT" "legacy.js:6:"
assert_has "T10: CDN script flagged" "$OUT" "index.html:1:"
assert_has "T11: ShaderMaterial on WebGPU flagged" "$OUT" "gpu.ts:3:"
assert_has "T12: mixed three + three/webgpu flagged" "$OUT" "gpu.ts:1:"
assert_has "T13: setState in useFrame flagged" "$OUT" "Spin.tsx:2:"
assert_has "T14: deprecated Clock flagged" "$OUT" "legacy.js:7:"
teardown

echo "  $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
