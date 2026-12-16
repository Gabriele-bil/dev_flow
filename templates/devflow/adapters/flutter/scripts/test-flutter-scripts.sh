#!/usr/bin/env bash
# test-flutter-scripts.sh — Positive & negative fixtures for Flutter adapter check/helper scripts
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WRAPPER="$SCRIPT_DIR/check-flutter.sh"
CODEGEN="$SCRIPT_DIR/codegen.sh"
SCAFFOLD="$ADAPTER_DIR/skills/flutter-architecture/scripts/scaffold-feature.sh"
MAKEFILE="$SCRIPT_DIR/render-makefile.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── flutter adapter checks ──────────────────────────────"

bash "$WRAPPER" --help >/dev/null && bash "$CODEGEN" --help >/dev/null && bash "$SCAFFOLD" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

out=$(bash "$CODEGEN" --dry-run)
[ "$out" = "dart run build_runner build" ] && [ "$(bash "$CODEGEN" --check --dry-run)" = "dart run build_runner build --only-check" ] && pass "T2: codegen dry-run" || fail "T2" "$out"

# Clean Flutter fixture
setup
bash "$SCAFFOLD" pets "$T" >/dev/null
[ -f "$T/lib/features/pets/domain/_domain.dart" ] && [ -f "$T/lib/features/pets/_pets.dart" ] \
  && pass "T3a: scaffold creates feature barrels" || fail "T3a" "missing barrels"

cat > "$T/lib/features/pets/domain/pet.dart" <<'EOF'
final class Pet { const Pet(this.id); final String id; }
EOF
cat > "$T/lib/features/pets/providers/pets_notifier.dart" <<'EOF'
class PetsPageWidget {
  void build(dynamic context, dynamic ref) {
    final items = ref.watch(petsProvider);
  }
}
EOF
mkdir -p "$T/supabase/migrations"
cat > "$T/supabase/migrations/20260101_pets.sql" <<'EOF'
create table public.pets (id uuid primary key);
alter table public.pets enable row level security;
EOF
bash "$WRAPPER" "$T" >/dev/null
assert_eq "T3b: clean Flutter fixture passes (0)" "$?" "0"
teardown

# Violations fixture
setup
mkdir -p "$T/lib/features/auth/domain" "$T/lib/features/auth/pages" "$T/lib/features/auth/data" "$T/supabase/migrations"
cat > "$T/lib/features/auth/domain/user.dart" <<'EOF'
import '../data/user_dto.dart';
EOF
cat > "$T/lib/features/auth/pages/auth_page.dart" <<'EOF'
class AuthPage {
  Widget build(BuildContext context, WidgetRef ref) {
    final x = ref.read(authProvider);
    final old = x.valueOrNull;
    return Column(children: [ListView(children: [])]);
  }
}
EOF
cat > "$T/lib/features/auth/data/auth_ds.dart" <<'EOF'
final c = Supabase.instance.client;
EOF
cat > "$T/supabase/migrations/20260102_bad.sql" <<'EOF'
create table public.no_rls (id uuid primary key);
EOF

for rule in flutter-architecture flutter-layout flutter-riverpod flutter-supabase flutter-supabase-migrations; do
  set +e
  bash "$WRAPPER" --rule "$rule" "$T" >/dev/null
  rc=$?
  set -e
  assert_eq "T4 ($rule): detects violation (1)" "$rc" "1"
done

bash "$WRAPPER" --warn "$T" >/dev/null
assert_eq "T5: --warn always exits 0" "$?" "0"
teardown

# Makefile template
setup
bash "$MAKEFILE" --project-name acme_app --out "$T/Makefile" >/dev/null
assert_eq "T6a: render-makefile writes (0)" "$?" "0"
grep -q "^# Makefile — acme_app (Flutter)" "$T/Makefile" && ! grep -qE "supabase-start|^#>>>|^#<<<|\{\{" "$T/Makefile" \
  && pass "T6b: base render substitutes name, drops supabase block + markers" || fail "T6b" "$(head -3 "$T/Makefile")"
missing=""
for tgt in help setup get gen watch i18n format analyze lint test coverage clean run build-apk build-appbundle build-ios build-ipa build-web; do
  grep -qE "^${tgt}:" "$T/Makefile" || missing="$missing $tgt"
done
assert_eq "T6c: standard targets present" "$missing" ""
grep -q "$(printf '\t')\$(DART) run build_runner build$" "$T/Makefile" \
  && pass "T6d: recipes indented with tabs" || fail "T6d" "no tab-indented gen recipe"
set +e
bash "$MAKEFILE" --project-name acme_app --out "$T/Makefile" >/dev/null 2>&1
rc=$?
set -e
assert_eq "T6e: refuses to overwrite without --force (1)" "$rc" "1"
bash "$MAKEFILE" --project-name acme_app --with supabase --out "$T/Makefile" --force >/dev/null
grep -q "^supabase-reset:" "$T/Makefile" && pass "T6f: --with supabase keeps supabase targets" || fail "T6f" "missing supabase-reset"
if command -v make >/dev/null 2>&1; then
  make -s -C "$T" -n build-apk FLAVOR=dev >/dev/null 2>&1 && grep -q "supabase-start" <<< "$(make -s -C "$T" help)" \
    && pass "T6g: make parses the rendered Makefile" || fail "T6g" "make -n failed"
fi
set +e
bash "$MAKEFILE" --project-name x --with firebase --dry-run >/dev/null 2>&1
rc=$?
set -e
assert_eq "T6h: unknown block is a usage error (2)" "$rc" "2"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
