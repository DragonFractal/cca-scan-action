#!/usr/bin/env bash
# Exercises scripts/check-regions.sh: one AWS region per run, several for Azure.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAILED=0
pass() { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILED=1; }

# check <provider> <regions> -> prints "rc|output"
check() {
  local out rc=0
  out="$(PROVIDER="$1" REGIONS="$2" bash "$ROOT/scripts/check-regions.sh" 2>&1)" || rc=$?
  echo "$rc|$out"
}
expect_ok() { # <label> <provider> <regions>
  local r; r="$(check "$2" "$3")"
  if [ "${r%%|*}" = 0 ]; then pass "$1"; else fail "$1: ${r#*|}"; fi
}
expect_refused() { # <label> <provider> <regions> <needle>
  local r; r="$(check "$2" "$3")"
  if [ "${r%%|*}" != 0 ] && [[ "${r#*|}" == *"$4"* ]]; then pass "$1"; else fail "$1: got '$r'"; fi
}

expect_ok "no region (defaults to us-east-1)" aws ""
expect_ok "one region" aws "us-east-1"
expect_ok "one region, spaces and case" aws " US-East-1 "
expect_ok "the same region twice" aws "us-east-1,us-east-1, US-EAST-1"
expect_ok "a trailing comma" aws "us-east-1,"
expect_refused "two regions" aws "us-east-1,us-west-2" "AWS scans cover one region per run for now"
expect_refused "names them" aws "us-east-1,us-west-2,eu-west-1" "us-east-1, us-west-2, eu-west-1"
expect_refused "says to run once per region" aws "us-east-1,us-west-2" "once per region"
expect_refused "provider in capitals" AWS "us-east-1,us-west-2" "one region per run"
expect_refused "a block input with one region per line" aws $'us-east-1\nus-west-2' "us-east-1, us-west-2"
expect_refused "a block input with Windows line endings" aws $'us-east-1\r\nus-west-2\r\n' "us-east-1, us-west-2"
expect_refused "a block input with a blank line and a comma list" aws $'us-east-1\n\nus-west-2,eu-west-1' "us-east-1, us-west-2, eu-west-1"
expect_ok "a block input with one region and a trailing newline" aws $'us-east-1\n'
expect_ok "a block input repeating one region" aws $'us-east-1\nus-east-1'
expect_ok "Azure takes a block of several" azure $'eastus\nwestus'
expect_ok "Azure keeps several regions" azure "eastus,westus"
expect_ok "Azure with none" azure ""

exit "$FAILED"
