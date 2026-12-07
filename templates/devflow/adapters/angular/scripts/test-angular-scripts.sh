#!/usr/bin/env bash
# test-angular-scripts.sh — Positive & negative fixtures for Angular adapter check scripts
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WRAPPER="$SCRIPT_DIR/check-angular.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── angular adapter checks ──────────────────────────────"

bash "$WRAPPER" --help >/dev/null
assert_eq "T1: wrapper --help exits 0" "$?" "0"

# Clean fixture
setup
mkdir -p "$T/src/app/pages/home"
cat > "$T/package.json" <<'EOF'
{ "dependencies": { "@angular/core": "22.2.0", "@angular/aria": "22.2.0" } }
EOF
cat > "$T/src/styles.css" <<'EOF'
.opt[aria-selected="true"] { outline-color: var(--primary); }
EOF
cat > "$T/src/app/pages/home/page.ts" <<'EOF'
import { Component, input } from '@angular/core';
@Component({ selector: 'app-home', template: '@if (ok()) { <p>Hi</p> }' })
export class HomePage { readonly ok = input(true); }
EOF
cat > "$T/src/app/pages/home/home.routes.ts" <<'EOF'
export const routes = [{ path: '', loadComponent: () => import('./page').then(m => m.HomePage) }];
EOF
cat > "$T/src/app/pages/home/page.spec.ts" <<'EOF'
import { TestBed } from '@angular/core/testing';
it('works', async () => { await fixture.whenStable(); });
EOF
bash "$WRAPPER" "$T" >/dev/null
assert_eq "T2: clean Angular fixture passes (0)" "$?" "0"
teardown

# Violations across rules
setup
mkdir -p "$T/src/app/pages/auth" "$T/src/app/pages/cart"
cat > "$T/src/app/pages/auth/legacy.component.ts" <<'EOF'
import { trigger } from '@angular/animations';
import { Store } from '@ngrx/store';
import { HttpClient } from '@angular/common/http';
import { OtherPage } from '../pages/cart/page';
@Component({ standalone: false, template: '<ul ngListbox></ul><div *ngIf="x"></div>' })
export class LegacyComp {
  @Input() x = '';
  constructor(private http: HttpClient) {}
}
EOF
cat > "$T/src/app/pages/auth/auth.routes.ts" <<'EOF'
export class LegacyGuard implements CanActivate { canActivate() { return true; } }
export const r = [{ path: 'x', component: LegacyComp }];
EOF
cat > "$T/src/app/pages/auth/legacy.spec.ts" <<'EOF'
it('old', fakeAsync(() => { spyOn(obj, 'm'); }));
EOF

for rule in angular-animations angular-architecture angular-aria angular-component angular-http angular-routing angular-testing; do
  set +e
  bash "$WRAPPER" --rule "$rule" "$T" >/dev/null
  rc=$?
  set -e
  assert_eq "T3 ($rule): detects violation (1)" "$rc" "1"
done

bash "$WRAPPER" --warn "$T" >/dev/null
assert_eq "T4: --warn always exits 0" "$?" "0"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
