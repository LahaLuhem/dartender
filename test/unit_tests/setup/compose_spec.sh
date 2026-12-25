# shellcheck shell=bash
# shellcheck disable=SC2154  # ShellSpec sets the SHELLSPEC_* variables
Include test/support/repo.sh
Include test/fakes/gh.sh

Describe 'setup/compose.sh'
  script="${SHELLSPEC_PROJECT_ROOT}/scripts/setup/compose.sh"
  linterpol='ghcr.io/lahaluhem/linterpol'
  BeforeEach 'fresh_gh'

  has_compose() {
    printf '%s\n' "$@" > "${r}/.github/compose.yaml"
  }

  others() {
    yq -o json -I 0 '.services | del(.lint)' "${r}/.github/compose.yaml"
  }

  image() {
    yq '.services.lint.image' "${r}/.github/compose.yaml"
  }

  mount() {
    yq '.services.lint.volumes | join(" ")' "${r}/.github/compose.yaml"
  }

  mtime() {
    stat -c %Y "${r}/.github/compose.yaml"
  }

  It "starts a repo off on linterpol's newest release, with the repo mounted read-only"
    r="$(repo)"
    # From inside the repo with no argument, the way the setup runs it.
    cd "${r}" || return
    When run script "${script}"
    The status should be success
    The output should be present
    The result of function image should equal "${linterpol}:${NEWEST}"
    The result of function mount should equal '..:/work:ro'
  End

  It 'keeps the version a repo is on, since Dependabot bumps it, while fixing the rest'
    r="$(repo)"
    has_compose 'services:' '  lint:' "    image: ${linterpol}:0.0.1" '    volumes: ["..:/work"]'
    When run script "${script}" "${r}"
    The status should be success
    The output should be present
    The result of function image should equal "${linterpol}:0.0.1"
    The result of function mount should equal '..:/work:ro'
  End

  It "adds lint next to the repo's own services, and leaves those as they are"
    r="$(repo)"
    has_compose 'services:' '  # Needs a JRE.' '  lint-jvm:' '    image: jvm:1' '    volumes: [a:/b]'
    When run script "${script}" "${r}"
    The status should be success
    The output should be present
    The result of function image should equal "${linterpol}:${NEWEST}"
    The result of function others should equal '{"lint-jvm":{"image":"jvm:1","volumes":["a:/b"]}}'
    The contents of file "${r}/.github/compose.yaml" should include '# Needs a JRE.'
  End

  It 'leaves a file that is already right alone, however it is laid out, and says so'
    r="$(repo)"
    # The gh stand-in would eat ShellSpec's own input.
    "${script}" "${r}" < /dev/null > /dev/null
    # Blank lines are what yq would drop on a rewrite.
    laid_out="$(sed 's/^services:$/&\n/' "${r}/.github/compose.yaml")"
    has_compose "${laid_out}"
    # Backdated, so a rewrite would show even within the same second.
    touch -t 200001010000 "${r}/.github/compose.yaml"
    stamp="$(mtime)"
    When run script "${script}" "${r}"
    The status should be success
    The output should include 'already'
    The result of function mtime should equal "${stamp}"
  End

  It "writes nothing when GitHub won't say what linterpol's newest release is"
    r="$(repo)"
    export FAIL_ON='releases/latest'
    When run script "${script}" "${r}"
    The status should be failure
    The file "${r}/.github/compose.yaml" should not be exist
  End
End
