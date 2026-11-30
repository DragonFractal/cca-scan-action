#!/usr/bin/env bash
# Registers the scan's credential values with the runner's masker (::add-mask::), so
# GitHub redacts them from the step log, annotations and summaries even when the CLI
# prints them in a form the exact-match masking in summarize.sh would not catch.
# Values under 4 characters are skipped (masking them would scramble the log).
#
# Usage: mask-credentials.sh   (prints workflow commands on stdout)
set -euo pipefail

# shellcheck source=scripts/mask-vars.sh
. "$(dirname "$0")/mask-vars.sh"

for name in $MASK_VARS; do
  value="${!name:-}"
  # A multi-line value is masked line by line (the runner masks single lines).
  while IFS= read -r line || [ -n "$line" ]; do
    [ "${#line}" -ge 4 ] && echo "::add-mask::$line"
  done <<<"$value"
done
exit 0
