#!/usr/bin/env bash
# Exercises scripts/check-regions.sh: several AWS regions need CLI 0.4.2 or newer, read from the
# image's `--version`; one region and Azure are never looked up. A fake `docker` on the PATH
# stands in for the image.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAILED=0
pass() { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILED=1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin"
cat > "$WORK/bin/docker" <<'FAKE'
#!/usr/bin/env bash
# Records its arguments; answers `run --rm <image> --version` with $FAKE_DOCKER_OUT.
echo "$*" >> "$FAKE_DOCKER_CALLS"
printf '%s\n' "${FAKE_DOCKER_OUT-}"
exit "${FAKE_DOCKER_RC:-0}"
FAKE
chmod +x "$WORK/bin/docker"
export FAKE_DOCKER_CALLS="$WORK/calls"

# check <provider> <regions> <what the image prints for --version> [rc] [image tag]
# -> prints "rc|output"
check() {
  local out rc=0
  : > "$FAKE_DOCKER_CALLS"
  out="$(PATH="$WORK/bin:$PATH" PROVIDER="$1" REGIONS="$2" VERSION="${5-}" \
    FAKE_DOCKER_OUT="$3" FAKE_DOCKER_RC="${4:-0}" \
    bash "$ROOT/scripts/check-regions.sh" 2>&1)" || rc=$?
  echo "$rc|$out"
}
expect_ok() { # <label> <provider> <regions> <version output> [rc] [tag]
  local r; r="$(check "$2" "$3" "${4-cca 0.4.2}" "${5:-0}" "${6-}")"
  if [ "${r%%|*}" = 0 ]; then pass "$1"; else fail "$1: ${r#*|}"; fi
}
expect_refused() { # <label> <provider> <regions> <version output> <needle> [rc] [tag]
  local r; r="$(check "$2" "$3" "$4" "${6:-0}" "${7-}")"
  if [ "${r%%|*}" != 0 ] && [[ "${r#*|}" == *"$5"* ]]; then pass "$1"; else fail "$1: got '$r'"; fi
}
expect_no_docker() { # <label> : the last check made no call to docker
  if [ ! -s "$FAKE_DOCKER_CALLS" ]; then pass "$1"; else fail "$1: docker was called: $(cat "$FAKE_DOCKER_CALLS")"; fi
}

echo "one region or none: fine for any CLI, no lookup"
expect_ok "no region (defaults to us-east-1)" aws "" "cca 0.4.1"
expect_no_docker "no region does not run the image"
expect_ok "one region, old CLI" aws "us-east-1" "cca 0.1.0"
expect_no_docker "one region does not run the image"
expect_ok "one region, spaces and case" aws " US-East-1 " "cca 0.4.1"
expect_ok "the same region twice" aws "us-east-1,us-east-1, US-EAST-1" "cca 0.4.1"
expect_no_docker "the same region twice does not run the image"
expect_ok "a trailing comma" aws "us-east-1," "cca 0.4.1"
expect_ok "a block input with one region and a trailing newline" aws $'us-east-1\n' "cca 0.4.1"
expect_ok "a block input repeating one region" aws $'us-east-1\nus-east-1' "cca 0.4.1"

echo "Azure is never checked"
expect_ok "Azure takes a block of several" azure $'eastus\nwestus' "cca 0.4.1"
expect_ok "Azure keeps several regions" azure "eastus,westus" "cca 0.1.0"
expect_ok "Azure with none" azure "" "cca 0.4.1"
expect_no_docker "Azure does not run the image"

echo "several AWS regions: allowed from CLI 0.4.2"
expect_ok "0.4.2 exactly" aws "us-east-1,us-west-2" "cca 0.4.2"
expect_ok "a later patch" aws "us-east-1,us-west-2" "cca 0.4.3"
expect_ok "a later minor" aws "us-east-1,us-west-2" "cca 0.5.0"
expect_ok "0.10.0 is newer than 0.4.2, not older" aws "us-east-1,us-west-2" "cca 0.10.0"
expect_ok "a major version" aws "us-east-1,us-west-2" "cca 1.0.0"
expect_ok "three regions" aws "us-east-1,us-west-2,eu-west-1" "cca 0.4.2"
expect_ok "a block input with one region per line" aws $'us-east-1\nus-west-2' "cca 0.4.2"
expect_ok "provider in capitals" AWS "us-east-1,us-west-2" "cca 0.4.2"
expect_ok "a pre-release of a later version" aws "us-east-1,us-west-2" "cca 0.4.3-rc.1"
expect_ok "a version line with trailing text" aws "us-east-1,us-west-2" "cca 0.4.2 (abc1234)"

echo "several AWS regions: kept for CLIs older than 0.4.2"
expect_refused "0.4.1" aws "us-east-1,us-west-2" "cca 0.4.1" "before CLI 0.4.2"
expect_refused "names the image's version" aws "us-east-1,us-west-2" "cca 0.4.1" "is CLI 0.4.1"
expect_refused "names the cutoff in the fix" aws "us-east-1,us-west-2" "cca 0.4.1" "Use CLI 0.4.2 or newer"
expect_refused "names them" aws "us-east-1,us-west-2,eu-west-1" "cca 0.4.1" "us-east-1, us-west-2, eu-west-1"
expect_refused "says to run once per region" aws "us-east-1,us-west-2" "cca 0.4.1" "once per region"
expect_refused "0.4.0" aws "us-east-1,us-west-2" "cca 0.4.0" "is CLI 0.4.0"
expect_refused "0.3.9 (a bigger patch, an older minor)" aws "us-east-1,us-west-2" "cca 0.3.9" "is CLI 0.3.9"
expect_refused "0.1.13" aws "us-east-1,us-west-2" "cca 0.1.13" "is CLI 0.1.13"
expect_refused "a pre-release of 0.4.2 is older than 0.4.2" aws "us-east-1,us-west-2" "cca 0.4.2-rc.1" "is CLI 0.4.2-rc.1"
expect_refused "provider in capitals" AWS "us-east-1,us-west-2" "cca 0.4.1" "one region per run"
expect_refused "a block input with one region per line" aws $'us-east-1\nus-west-2' "cca 0.4.1" "us-east-1, us-west-2"
expect_refused "a block input with Windows line endings" aws $'us-east-1\r\nus-west-2\r\n' "cca 0.4.1" "us-east-1, us-west-2"
expect_refused "a block input with a blank line and a comma list" aws $'us-east-1\n\nus-west-2,eu-west-1' "cca 0.4.1" "us-east-1, us-west-2, eu-west-1"

echo "the version cannot be read: fail closed"
expect_refused "empty output" aws "us-east-1,us-west-2" "" "could not be read"
expect_refused "no version in the output" aws "us-east-1,us-west-2" "cca unknown" "could not be read"
expect_refused "the image fails to run" aws "us-east-1,us-west-2" "" "could not be read" 1

echo "which image is asked"
check aws "us-east-1,us-west-2" "cca 0.4.2" 0 "" >/dev/null
if grep -q -- "run --rm dragonfractal/cca:latest --version" "$FAKE_DOCKER_CALLS"; then pass "no version input means latest"; else fail "no version input means latest: $(cat "$FAKE_DOCKER_CALLS")"; fi
check aws "us-east-1,us-west-2" "cca 0.4.2" 0 "v0.4.2" >/dev/null
if grep -q -- "run --rm dragonfractal/cca:v0.4.2 --version" "$FAKE_DOCKER_CALLS"; then pass "an explicit tag is the image asked"; else fail "an explicit tag is the image asked: $(cat "$FAKE_DOCKER_CALLS")"; fi
# The tag is not what decides: a moving tag that points at an old image is refused.
expect_refused "latest that is still 0.4.1" aws "us-east-1,us-west-2" "cca 0.4.1" "dragonfractal/cca:latest is CLI 0.4.1" 0 "latest"
expect_refused "a tag that says 0.4.2 but reports 0.4.1 is judged by the image" aws "us-east-1,us-west-2" "cca 0.4.1" "is CLI 0.4.1" 0 "v0.4.2"

exit "$FAILED"
