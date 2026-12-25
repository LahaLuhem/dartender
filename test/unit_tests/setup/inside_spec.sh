# shellcheck shell=bash
# shellcheck disable=SC2154  # ShellSpec sets the SHELLSPEC_* variables
Include test/support/repo.sh
Include test/fakes/gh.sh
Include test/fakes/pub.sh

# The scripts it runs have specs of their own, so this covers what chaining them can break.
Describe 'setup/inside.sh'
  script="${SHELLSPEC_PROJECT_ROOT}/scripts/setup/inside.sh"
  manifest='{"image":"img","checks":[{"name":"a","cmd":"a"}]}'

  # Listed by the pub stand-in as the repo's one package, at its root, for the release caller.
  one_package() { pub_lists p:.; }
  BeforeEach 'fresh_gh' 'one_package'

  mtime() {
    stat -c %Y "${r}/.github/dependabot.yml"
  }

  writes() {
    grep -vE '^(api GET |repo view |gum |mason )' "${CALLS}" || :
  }

  make_call() {
    grep '^mason make ' "${CALLS}" || :
  }

  asked() {
    grep '^gum ' "${CALLS}" || :
  }

  blocks() {
    yq '[.updates[] | ."package-ecosystem" + " " + .directory] | .[]' \
      "${r}/.github/dependabot.yml"
  }

  default_of() {
    INPUT="$1" yq '.on.workflow_call.inputs[strenv(INPUT)].default' \
      "${SHELLSPEC_PROJECT_ROOT}/.github/workflows/ci.yml"
  }

  has_python() {
    # detect.sh stops on a benchmark/python without tests.
    mkdir -p "${r}/benchmark/python/tests"
  }

  It 'changes nothing on a repo that is already set up, and says so'
    r="$(repo "${manifest}")"
    track "${r}" pubspec.yaml
    track "${r}" .github/workflows/ci.yml
    export MASON_RC=0
    "${SHELLSPEC_PROJECT_ROOT}/scripts/setup/compose.sh" "${r}" < /dev/null > /dev/null
    "${SHELLSPEC_PROJECT_ROOT}/scripts/setup/dependabot.sh" "${r}" > /dev/null
    # Backdated, so a rewrite would show even within the same second.
    touch -t 200001010000 "${r}/.github/dependabot.yml"
    stamp="$(mtime)"
    already_set_up
    cd "${r}" || return
    When run script "${script}"
    The status should be success
    The output should include 'already'
    The result of function mtime should equal "${stamp}"
    The result of function writes should be blank
  End

  It "leaves GitHub alone when it can't write the dependabot.yml"
    # No lint manifest, which detect.sh stops on, and no callers to bring one.
    r="$(repo)"
    export DECLINE_ON='callers'
    cd "${r}" || return
    When run script "${script}"
    The status should be failure
    The output should be present
    The stderr should be present
    The contents of file "${CALLS}" should not include 'api '
  End

  It "changes nothing when it can't tell which GitHub repo it's in"
    r="$(repo "${manifest}")"
    track "${r}" pubspec.yaml
    export FAIL_ON='repo view'
    cd "${r}" || return
    When run script "${script}"
    The status should be failure
    The result of function make_call should be blank
    The file "${r}/.github/dependabot.yml" should not be exist
    The contents of file "${CALLS}" should not include 'api '
  End

  Describe 'the callers'
    It "falls back to ci.yml's own default for an input the ci caller doesn't pass yet, quietly"
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      has_python
      caller="$(printf '%s\n' 'jobs:' '  ci:' '    with:' '      coveralls: false' \
        '      min-coverage: 90' '      coverage-excludes: lib/x.dart')"
      track "${r}" .github/workflows/ci.yml "${caller}"
      python_min_coverage="$(default_of python-min-coverage)"
      ignored_lints="$(default_of ignored-lints)"
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The stderr should be blank
      The result of function make_call should end with \
        "--python_min_coverage ${python_min_coverage} --ignored_lints ${ignored_lints} --codegen false"
    End

    It "has the same run's dependabot.yml watch what it wrote"
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function blocks should include 'github-actions /'
      The result of function blocks should include 'docker-compose /.github'
    End

    It 'leaves them alone when told no'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      export DECLINE_ON='callers'
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function make_call should be blank
      The file "${r}/.github/compose.yaml" should not be exist
      The file "${r}/.github/dependabot.yml" should be exist
    End
  End

  Describe "the ci caller's inputs"
    # Every input differs from ci.yml's default, so a question starting from the default shows.
    with_caller() {
      local caller
      caller="$(printf '%s\n' 'jobs:' '  ci:' '    with:' '      coveralls: false' \
        '      min-coverage: 90' '      coverage-excludes: lib/x.dart' \
        '      python-min-coverage: 80' '      ignored-lints: lint_a')"
      track "${r}" .github/workflows/ci.yml "${caller}"
      has_python
    }

    Describe 'the starting answers'
      Parameters
        'with Enter' ''
        'under -y' -y
      End

      It "keeps what the repo's ci caller passes now, $1"
        r="$(repo "${manifest}")"
        track "${r}" pubspec.yaml
        with_caller
        cd "${r}" || return
        When run script "${script}" ${2:+"$2"}
        The status should be success
        The output should be present
        The result of function make_call should end with \
          '--coveralls false --min_coverage 90 --coverage_excludes lib/x.dart --python_min_coverage 80 --ignored_lints lint_a --codegen false'
      End
    End

    It "leaves out the Python coverage where there's no benchmark/python"
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function asked should not include 'benchmark/python'
      The result of function make_call should include '--python false '
    End

    Describe 'what gets typed'
      Parameters
        'the lowest coverage' 'coverage that passes' 80 '--min_coverage 80 '
        'the excludes' 'out of coverage' 'lib/y.dart' '--coverage_excludes lib/y.dart'
        'the lowest Python coverage' 'benchmark/python' 70 '--python_min_coverage 70'
        'the ignored lints' 'Analyze to ignore' 'lint_b' '--ignored_lints lint_b'
        'the shell scripts' 'ShellCheck' 'tool/*.sh' '--shellcheck_paths tool/*.sh '
      End

      It "takes what gets typed for $1 over what the repo has now"
        r="$(repo "${manifest}")"
        track "${r}" pubspec.yaml
        with_caller
        export TYPE_ON="$2" TYPED="$3"
        cd "${r}" || return
        When run script "${script}"
        The status should be success
        The output should be present
        The result of function make_call should include "$4"
      End
    End

    It 'takes a yes to Coveralls when the repo has it off'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      with_caller
      export ACCEPT_ON='Coveralls'
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function make_call should include '--coveralls true '
    End

    Describe "a coverage that isn't a number"
      Parameters
        'the lowest coverage' 'coverage that passes'
        'the lowest Python coverage' 'benchmark/python'
      End

      It "stops before writing anything at $1 that isn't a number"
        r="$(repo "${manifest}")"
        track "${r}" pubspec.yaml
        has_python
        export TYPE_ON="$2" TYPED='ninety'
        cd "${r}" || return
        When run script "${script}"
        The status should be failure
        The output should be present
        The error should be present
        The result of function make_call should be blank
        The file "${r}/.github/dependabot.yml" should not be exist
      End
    End

    It 'stops at ctrl+c in an input, instead of taking what was there'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      export ABORT_ON='coverage that passes'
      cd "${r}" || return
      When run script "${script}"
      The status should equal 130
      The output should be present
      The result of function make_call should be blank
    End
  End

  Describe 'the shell scripts for ShellCheck'
    checking() {
      printf '{"image":"img","checks":[{"name":"ShellCheck","cmd":"shellcheck %s"}]}' "$1"
    }

    It "starts from the ones the repo's lint-checks.json has now"
      lint="$(checking 'scripts/*.sh bench/*.sh')"
      r="$(repo "${lint}")"
      track "${r}" pubspec.yaml
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function make_call should include '--shellcheck_paths scripts/*.sh bench/*.sh '
    End

    It 'starts from scripts/*.sh for a repo without a lint-checks.json but with scripts there'
      r="$(repo)"
      track "${r}" pubspec.yaml
      track "${r}" scripts/release.sh
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function make_call should include \
        '--shellcheck true --shellcheck_paths scripts/*.sh '
    End

    It 'starts from none for a lint-checks.json without ShellCheck, even with scripts there'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      track "${r}" scripts/release.sh
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function make_call should include '--shellcheck false '
    End

    It 'starts from none without a lint-checks.json or scripts/*.sh'
      r="$(repo)"
      track "${r}" pubspec.yaml
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The result of function make_call should include '--shellcheck false '
    End
  End

  Describe 'asking before each part'
    It 'leaves the dependabot.yml alone when told no, and still sets up GitHub'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      export DECLINE_ON='dependabot.yml'
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The file "${r}/.github/dependabot.yml" should not be exist
      The contents of file "${CALLS}" should include 'api POST repos/owner/repo/rulesets'
    End

    It 'leaves GitHub alone when told no, and still writes the dependabot.yml'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      export DECLINE_ON='GitHub'
      cd "${r}" || return
      When run script "${script}"
      The status should be success
      The output should be present
      The file "${r}/.github/dependabot.yml" should be exist
      The result of function writes should be blank
    End

    It 'stops at ctrl+c instead of taking it as a no'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      export ABORT_ON='dependabot.yml'
      cd "${r}" || return
      When run script "${script}"
      The status should equal 130
      The output should be present
      The file "${r}/.github/dependabot.yml" should not be exist
      The result of function writes should be blank
    End

    It 'asks nothing under -y, and does every part'
      r="$(repo "${manifest}")"
      track "${r}" pubspec.yaml
      cd "${r}" || return
      When run script "${script}" -y
      The status should be success
      The output should be present
      The contents of file "${CALLS}" should not include 'gum '
      The result of function make_call should be present
      The file "${r}/.github/dependabot.yml" should be exist
      The contents of file "${CALLS}" should include 'api POST repos/owner/repo/rulesets'
    End
  End

  It "refuses an argument it doesn't know, before doing anything"
    r="$(repo "${manifest}")"
    track "${r}" pubspec.yaml
    cd "${r}" || return
    When run script "${script}" --help
    The status should be failure
    The error should be present
    The file "${r}/.github/dependabot.yml" should not be exist
    The contents of file "${CALLS}" should equal ''
  End
End
