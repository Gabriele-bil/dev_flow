#!/usr/bin/env bash
# test-nestjs-scripts.sh — Positive & negative fixtures for NestJS adapter check scripts
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WRAPPER="$SCRIPT_DIR/check-nestjs.sh"
MIG_SH="$ADAPTER_DIR/skills/nestjs-database/scripts/migration.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── nestjs adapter checks ───────────────────────────────"

bash "$WRAPPER" --help >/dev/null && bash "$MIG_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

# Clean fixture
setup
mkdir -p "$T/src/users" "$T/prisma"
touch "$T/prisma/schema.prisma"
out=$(bash "$MIG_SH" generate add_users --root "$T" --dry-run)
grep -qF "prisma migrate dev --create-only --name add_users" <<< "$out" && pass "T2a: prisma migration dry-run" || fail "T2a" "$out"

cat > "$T/src/main.ts" <<'EOF'
app.useSecurityHeaders();
app.enableShutdownHooks();
app.useGlobalPipes(new ValidationPipe({ whitelist: true }));
EOF
cat > "$T/src/app.module.ts" <<'EOF'
@Module({ imports: [ThrottlerModule.forRoot()] })
export class AppModule {}
EOF
cat > "$T/src/users/users.controller.ts" <<'EOF'
@ApiTags('users')
@Controller('users')
export class UsersController {
  @Get()
  @ApiOperation({ summary: 'List' })
  findAll(): Promise<UserDto[]> { return Promise.resolve([]); }
}
EOF
bash "$WRAPPER" "$T/src" >/dev/null
assert_eq "T2b: clean NestJS fixture passes (0)" "$?" "0"
teardown

# Violations fixture
setup
mkdir -p "$T/src/orders"
cat > "$T/src/main.ts" <<'EOF'
app.use(helmet());
process.on('SIGTERM', () => {});
EOF
cat > "$T/src/app.module.ts" <<'EOF'
@Module({ imports: [forwardRef(() => OrdersModule)] })
export class AppModule {}
EOF
cat > "$T/src/orders/orders.controller.ts" <<'EOF'
@Controller('orders')
export class OrdersController {
  findAll(): Promise<OrderEntity[]> {
    try { console.log('x'); } catch (e) {}
    return Promise.resolve([]);
  }
}
EOF

for rule in nestjs-api-design nestjs-architecture nestjs-error-handling nestjs-performance nestjs-security; do
  set +e
  bash "$WRAPPER" --rule "$rule" "$T/src" >/dev/null
  rc=$?
  set -e
  assert_eq "T3 ($rule): detects violation (1)" "$rc" "1"
done

bash "$WRAPPER" --warn "$T/src" >/dev/null
assert_eq "T4: --warn always exits 0" "$?" "0"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
