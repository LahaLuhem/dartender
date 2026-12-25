#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
source "${here}/common.sh"

usage() {
  error "Usage: callers.sh <coveralls> <min-coverage> <coverage-excludes> <python-min-coverage>" \
    "<ignored-lints> <shellcheck-paths> [folder]"
  exit 2
}

[[ $# -ge 6 && $# -le 7 ]] || usage
coveralls="$1" min_coverage="$2" coverage_excludes="$3" python_min_coverage="$4"
ignored_lints="$5" shellcheck_paths="$6" repo="${7:-.}"
branch="$(git -C "${repo}" symbolic-ref --short refs/remotes/origin/HEAD)"
branch="${branch#origin/}"
# mason renders a section even for an empty string, so the brick switches these on booleans.
shellcheck=false
if [[ ${shellcheck_paths} == *[![:space:]]* ]]; then shellcheck=true; fi
python=false
if [[ -n ${python_min_coverage} ]]; then python=true; fi
# The release caller asks which package only where more than one publishes, as their tags name it.
listed="$("${here}/../ci/packages.sh" "${repo}")"
published=()
while IFS=$'\t' read -r name _ publishes; do
  if [[ ${publishes} == true ]]; then published+=("${name}"); fi
done <<< "${listed}"
workspace=false
if [[ ${#published[@]} -gt 1 ]]; then workspace=true; fi
# mason takes a list as JSON.
# shellcheck disable=SC2016  # a jq program, whose $ARGS is a jq variable
packages="$(jq -cn '$ARGS.positional' --args "${published[@]}")"
lints="$(jq -cRs '[scan("\\S+")]' <<< "${ignored_lints}")"

# post_gen.dart takes the caller back out where this is false.
codegen=false
if [[ -f "${repo}/.github/codegen.json" ]]; then codegen=true; fi

# mason writes the hook's lockfile into the brick, and setup.sh mounts dartender read-only.
staged="$(mktemp -d)"
trap 'rm -rf "${staged}"' EXIT
cp -r "${here}/../../bricks/callers" "${staged}/callers"
# Global, so mason leaves no mason.yaml in the repo.
mason add -g callers --path "${staged}/callers" > /dev/null
rc=0
out="$(mason make callers --output-dir "${repo}" --on-conflict overwrite --set-exit-if-changed \
  --shellcheck "${shellcheck}" --shellcheck_paths "${shellcheck_paths}" --python "${python}" \
  --workspace "${workspace}" --packages "${packages}" \
  --default_branch "${branch}" --coveralls "${coveralls}" --min_coverage "${min_coverage}" \
  --coverage_excludes "${coverage_excludes}" --python_min_coverage "${python_min_coverage}" \
  --ignored_lints "${lints}" --codegen "${codegen}" 2>&1)" || rc=$?
case "${rc}" in
  0) success "The callers, lint-checks.json and renovate.json in ${repo} are already up to date" ;;
  # What --set-exit-if-changed exits with when it changed a file.
  70) success "Wrote the callers, lint-checks.json and renovate.json in ${repo}" ;;
  *)
    error "mason couldn't write the callers, lint-checks.json and renovate.json: ${out}"
    exit "${rc}"
    ;;
esac
