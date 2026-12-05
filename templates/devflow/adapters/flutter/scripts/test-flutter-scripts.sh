#!/usr/bin/env bash
# test-flutter-scripts.sh — Positive & negative fixtures for Flutter adapter check/helper scripts
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WRAPPER="$SCRIPT_DIR/check-flutter.sh"
CODEGEN="$SCRIPT_DIR/codegen.sh"
SCAFFOLD="$ADAPTER_DIR/skills/flutter-architecture/scripts/scaffold-feature.sh"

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
grep -qF "dart run build_runner build --delete-conflicting-outputs" <<< "$out" && pass "T2: codegen dry-run" || fail "T2" "$out"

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

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
