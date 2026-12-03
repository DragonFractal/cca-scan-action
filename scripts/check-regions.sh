#!/usr/bin/env bash
# Refuses more than one distinct region for an AWS scan, before the image is pulled
# or any cloud call is made. AWS scans cover one region per run for now: a scan
# given several regions would use the first region's client for all of them and
# label the results with the rest. Run once per region (a matrix does this).
# Azure takes several regions and is not checked.
#
# Reads PROVIDER and REGIONS from the environment. Exit 0 when fine, 1 when not.
set -euo pipefail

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

if [ "${#distinct[@]}" -gt 1 ]; then
  list="$(IFS=', '; echo "${distinct[*]}")"
  list="${list//,/, }"
  echo "::error title=One region per run::AWS scans cover one region per run for now, but ${#distinct[@]} regions were given: ${list}. Run the action once per region, for example with a matrix (see the README)."
  exit 1
fi
