#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
source "${here}/common.sh"
repo="${1:-.}"

file="${repo}/.github/compose.yaml"
# A new file starts from this line, and one that's there keeps its own comments.
current='# To lint here: docker compose -f .github/compose.yaml run --rm lint rumdl check .'
if [[ -f ${file} ]]; then current="$(< "${file}")"; fi

IMAGE="$(yq '.services.lint.image // ""' <<< "${current}")"
# Only for a repo without one, since Dependabot bumps it from then on.
if [[ -z ${IMAGE} ]]; then
  newest="$(gh api repos/LahaLuhem/linterpol/releases/latest --jq .tag_name)"
  IMAGE="ghcr.io/lahaluhem/linterpol:${newest}"
fi
export IMAGE
# Any other service is the repo's own. Without network_mode, each run would leave a network behind.
wanted="$(yq '.services.lint *= {"image": strenv(IMAGE), "network_mode": "none",
  "volumes": ["..:/work:ro"]}' <<< "${current}")"

# Compared as JSON, since yq drops blank lines and that alone is no reason to rewrite the file.
before="$(yq -o json <<< "${current}")"
after="$(yq -o json <<< "${wanted}")"
if [[ ${before} == "${after}" ]]; then
  success "${file} is already up to date"
else
  printf '%s\n' "${wanted}" > "${file}"
  success "Wrote ${file}"
fi
