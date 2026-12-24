#!/usr/bin/env bash
# shellcheck disable=SC2154  # actions/gate sets what this reads
set -euo pipefail

jq -r 'to_entries[] | "\(.key)=\(.value.result)"' <<< "${NEEDS}"

# Names what passes, not what fails, since GitHub has results its docs leave out, like `abandoned`.
passes='length > 0 and all(.[]; .result | IN("success", "skipped"))'
if ! jq -e "${passes}" <<< "${NEEDS}" > /dev/null; then
  echo "::error::Not every job passed. One result can cover several jobs, so check the job list."
  exit 1
fi
