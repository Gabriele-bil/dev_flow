#!/usr/bin/env bash
# scan-threejs.sh — Grep-based audit for high-confidence three.js regressions
# Flags APIs removed from three.js (training-data leftovers), CDN script builds,
# GLSL materials mixed into a WebGPURenderer file, mixed 'three' / 'three/webgpu'
# imports, uncapped devicePixelRatio, and React state set inside useFrame.
# Portable across macOS BSD and Linux GNU.
# Exit: 0 = clean, 1 = findings reported, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: scan-threejs.sh <path ...>
Audits .js/.mjs/.ts/.jsx/.tsx/.html/.vue/.svelte files that use three.js.
Prints one line per finding: file:line: code — reason → fix
Exit: 0 clean, 1 findings, 2 usage error.
EOF
}

PATHS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -*) echo "scan-threejs.sh: unknown option $1" >&2; usage >&2; exit 2 ;;
    *) PATHS+=("$1"); shift ;;
  esac
done
[[ ${#PATHS[@]} -gt 0 ]] || PATHS=(".")
for p in "${PATHS[@]}"; do
  [[ -e "$p" ]] || { echo "scan-threejs.sh: no such path: $p" >&2; exit 2; }
done

FILES=$(find "${PATHS[@]}" -type f \( -name '*.js' -o -name '*.mjs' -o -name '*.ts' -o -name '*.jsx' \
  -o -name '*.tsx' -o -name '*.html' -o -name '*.vue' -o -name '*.svelte' \) \
  ! -path '*/node_modules/*' ! -path '*/.next/*' ! -path '*/dist/*' ! -path '*/build/*' \
  ! -name '*.min.js' 2>/dev/null || true)

VIOL=0
# report <file> <grep -nE output> <message>
report() {
  [[ -n "$2" ]] || return 0
  printf '%s\n' "$2" | while IFS= read -r line; do
    printf '%s:%s — %s\n' "$1" "$line" "$3"
  done
  VIOL=1
}

# ERE<TAB>message — APIs removed from three.js; any hit is code written for an old release
RULES=$(cat <<'EOF'
\boutputEncoding\b|\b(sRGBEncoding|LinearEncoding)\b	encoding API replaced in r152 → renderer.outputColorSpace / texture.colorSpace = SRGBColorSpace (color maps only)
\b(useLegacyLights|physicallyCorrectLights)\b	legacy-lights switch removed (r165) → physically based light units (default); rescale intensities
three/examples/js/	removed non-module examples → import from 'three/addons/...'
(new[[:space:]]+(THREE\.)?Geometry\(|THREE\.Geometry\b)	removed Geometry class → BufferGeometry
<script[^>]+src=[^>]*three(\.min)?\.js	CDN script build (removed) → npm 'three' or import map pinned to package.json version
new[[:space:]]+(THREE\.)?Clock\(	Clock deprecated since r183 → Timer (timer.connect(document); timer.update() per frame)
new[[:space:]]+(THREE\.)?PostProcessing\(	PostProcessing renamed in r183 → RenderPipeline
\b(RGBELoader)\b	RGBELoader renamed in r180 → HDRLoader
\.(renderAsync|computeAsync|detectSupportAsync)\(	async renderer method deprecated in r181 → await renderer.init() once, then render()/compute()/detectSupport()
EOF
)

if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    grep -qE "three|@react-three|THREE" "$f" 2>/dev/null || continue

    while IFS=$'\t' read -r re msg; do
      [[ -n "$re" ]] || continue
      report "$f" "$(grep -nE "$re" "$f" 2>/dev/null || true)" "$msg"
    done <<< "$RULES"

    # GLSL material / onBeforeCompile in a file that runs on WebGPURenderer
    if grep -qE "from[[:space:]]+['\"]three/webgpu['\"]|WebGPURenderer" "$f"; then
      report "$f" "$(grep -nE '\b(ShaderMaterial|RawShaderMaterial|onBeforeCompile)\b' "$f" || true)" \
        "GLSL material on WebGPURenderer (unsupported) → NodeMaterial + TSL ('three/tsl')"
      report "$f" "$(grep -nE "from[[:space:]]+['\"]three['\"]" "$f" | grep -vE '^[0-9]+:[[:space:]]*import[[:space:]]+type[[:space:]]' || true)" \
        "'three' and 'three/webgpu' imported together (two copies of the library) → import only from 'three/webgpu'"
    fi

    # Uncapped device pixel ratio: 3x screens render 9x pixels
    report "$f" "$(grep -nE 'setPixelRatio\([[:space:]]*(window\.)?devicePixelRatio[[:space:]]*\)|dpr=\{[[:space:]]*(window\.)?devicePixelRatio[[:space:]]*\}' "$f" || true)" \
      "uncapped devicePixelRatio → Math.min(devicePixelRatio, 2) (R3F: dpr={[1, 2]})"

    # React state set on the same line as useFrame: re-renders every frame
    report "$f" "$(grep -nE 'useFrame\(.*\bset[A-Z][A-Za-z0-9]*\(' "$f" || true)" \
      "setState inside useFrame (re-render per frame) → mutate ref.current in useFrame"
  done <<< "$FILES"
fi

exit "$VIOL"
