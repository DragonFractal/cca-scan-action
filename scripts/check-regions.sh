#!/usr/bin/env bash
# Refuses more than one distinct region for an AWS scan when the CLI in the image is older
# than 0.4.2, before any cloud call is made. Before 0.4.2 an AWS scan used the first region's
# client for every region and labelled the results with the rest, so several regions gave
# wrong results. From 0.4.2 the CLI scans each region with its own clients and several are fine.
# Older images: run once per region (a matrix does this). Azure takes several regions and is
# not checked.
#
# The CLI version is read from the image that will run (`<image> --version` prints
# `cca X.Y.Z`), not from the `version` input, because the default `latest` is a moving tag. If
# the version cannot be read the check fails closed, as for an old CLI. The image has to be
# pulled first; the action does that in the step before this one.
#
# Reads PROVIDER, REGIONS and VERSION (the image tag, default latest) from the environment.
# Exit 0 when fine, 1 when not.
set -euo pipefail

# The first CLI release that scans several AWS regions correctly (#804).
MIN_MULTI_REGION_VERSION="0.4.2"

PROVIDER="$(printf '%s' "${PROVIDER:-aws}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
[ "$PROVIDER" = "aws" ] || exit 0

# A YAML block input (`regions: |` with one region per line) arrives as lines, and `read`
# below stops at the first of them, so turn line breaks into commas first.
REGIONS="${REGIONS:-}"
REGIONS="${REGIONS//$'\r'/}"
REGIONS="${REGIONS//$'\n'/,}"

distinct=()
IFS=',' read -r -a given <<< "${REGIONS:-}"
for r in "${given[@]+"${given[@]}"}"; do
  r="$(printf '%s' "$r" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
  [ -n "$r" ] || continue
  seen=0
  for d in "${distinct[@]+"${distinct[@]}"}"; do
    [ "$d" = "$r" ] && seen=1
  done
  [ "$seen" = 1 ] || distinct+=("$r")
done

# One region is fine for every CLI version; nothing to look up.
[ "${#distinct[@]}" -gt 1 ] || exit 0

# Prints X.Y.Z (with a -suffix for a pre-release) from `<image> --version`, or nothing.
# The run is capped at 60 seconds, so a wedged container cannot hold the job, and has no
# network, because it only has to print its own version. A timeout or a failure prints
# nothing, which the caller treats as an unreadable version.
cli_version() {
  local out limit=()
  # GNU timeout is on the Linux runners; where it is missing the run is simply not capped.
  if command -v timeout >/dev/null 2>&1; then limit=(timeout 60); fi
  out="$("${limit[@]+"${limit[@]}"}" docker run --rm --network none "$1" --version 2>/dev/null | head -n1)" || return 0
  if [[ "$out" =~ ([0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?) ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  fi
}

# True when $1 is $2 or newer. A pre-release of $2 itself (0.4.2-rc1) is older than $2.
version_ge() {
  local re='^([0-9]+)\.([0-9]+)\.([0-9]+)(-.+)?$' a b
  [[ "$1" =~ $re ]] || return 1
  a=("${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}")
  local pre="${BASH_REMATCH[4]:-}"
  [[ "$2" =~ $re ]] || return 1
  b=("${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}")
  local i
  for i in 0 1 2; do
    # 10# so 08 is a number, not a bad octal.
    if (( 10#${a[i]} > 10#${b[i]} )); then return 0; fi
    if (( 10#${a[i]} < 10#${b[i]} )); then return 1; fi
  done
  [ -z "$pre" ]
}

IMAGE="dragonfractal/cca:${VERSION:-latest}"
CLI="$(cli_version "$IMAGE")"

if [ -n "$CLI" ] && version_ge "$CLI" "$MIN_MULTI_REGION_VERSION"; then
  exit 0
fi

list="$(IFS=', '; echo "${distinct[*]}")"
list="${list//,/, }"
if [ -n "$CLI" ]; then
  which="${IMAGE} is CLI ${CLI}"
else
  which="the CLI version of ${IMAGE} could not be read"
fi
echo "::error title=One region per run::AWS scans cover one region per run before CLI ${MIN_MULTI_REGION_VERSION}, and ${which}, but ${#distinct[@]} regions were given: ${list}. Use CLI ${MIN_MULTI_REGION_VERSION} or newer (set version to v${MIN_MULTI_REGION_VERSION} or later), or run the action once per region, for example with a matrix (see the README)."
exit 1
