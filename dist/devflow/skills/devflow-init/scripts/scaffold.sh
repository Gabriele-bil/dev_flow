#!/usr/bin/env bash
# scaffold.sh — Print or run evergreen @latest workspace/app scaffold commands
# Usage: bash scaffold.sh --stack <angular|nextjs|nestjs|flutter|threejs> --name <name> [--variant vanilla|react] [--nx] [--dry-run]
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: scaffold.sh --stack <angular|nextjs|nestjs|flutter|threejs> --name <app-name> [--variant vanilla|react] [--nx] [--dry-run]
Prints (with --dry-run) or executes the non-interactive @latest CLI generator for the chosen stack.
--variant applies to threejs only (default vanilla): vanilla → Vite vanilla-ts, react → Vite react-ts.
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

STACK="" NAME="" VARIANT="vanilla" NX=false DRY_RUN=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stack) STACK="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --variant) VARIANT="$2"; shift 2 ;;
    --nx) NX=true; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    *) echo "ERROR: unknown option $1" >&2; exit 2 ;;
  esac
done

[ -n "$STACK" ] && [ -n "$NAME" ] || { echo "ERROR: --stack and --name required" >&2; exit 2; }

CMD=""
if [ "$NX" = true ]; then
  case "$STACK" in
    angular) CMD="npx create-nx-workspace@latest $NAME --preset=angular-monorepo --pm=pnpm --nxCloud=skip --skipGit=true --skipGitHubPush=true --interactive=false" ;;
    nextjs)  CMD="npx create-nx-workspace@latest $NAME --preset=next --pm=pnpm --nxCloud=skip --skipGit=true --skipGitHubPush=true --interactive=false" ;;
    nestjs)  CMD="npx create-nx-workspace@latest $NAME --preset=nest --pm=pnpm --nxCloud=skip --skipGit=true --skipGitHubPush=true --interactive=false" ;;
    *)       echo "ERROR: Nx preset not supported for stack '$STACK'" >&2; exit 2 ;;
  esac
else
  case "$STACK" in
    angular) CMD="npx @angular/cli@latest new $NAME --standalone --style=css --routing --package-manager=pnpm --skip-git" ;;
    nextjs)  CMD="npx create-next-app@latest $NAME --ts --tailwind --eslint --app --import-alias '@/*' --cache-components --use-pnpm --disable-git --yes" ;;
    nestjs)  CMD="npx @nestjs/cli@latest new $NAME --package-manager=pnpm --skip-git --strict --skip-skills --no-observe" ;;
    flutter) CMD="flutter create $NAME" ;;
    threejs)
      case "$VARIANT" in
        vanilla) CMD="npx create-vite@latest $NAME --template vanilla-ts --no-interactive" ;;
        react)   CMD="npx create-vite@latest $NAME --template react-ts --no-interactive" ;;
        *)       echo "ERROR: unknown threejs variant '$VARIANT' (vanilla|react)" >&2; exit 2 ;;
      esac ;;
    *)       echo "ERROR: unknown stack '$STACK'" >&2; exit 2 ;;
  esac
fi

if [ "$DRY_RUN" = true ]; then
  echo "$CMD"
  exit 0
fi

eval "$CMD"
