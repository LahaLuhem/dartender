# shellcheck shell=bash
# shellcheck disable=SC2154  # ShellSpec sets the SHELLSPEC_* variables
Include test/fakes/gh.sh

Describe 'setup/apply.sh'
  apply="${SHELLSPEC_PROJECT_ROOT}/scripts/setup/apply.sh"
  example="${SHELLSPEC_PROJECT_ROOT}/scripts/setup/protected.example.json"
  labels="${SHELLSPEC_PROJECT_ROOT}/scripts/sem-labels.json"
  ours="$(jq -c '[{id: 42, name: .name}]' "${example}")"

  BeforeEach 'fresh_gh'

  same_json_as() {
    jq -S . > "${dir}/sent.json"
    jq -S . "$1" > "${dir}/want.json"
    cmp -s "${dir}/sent.json" "${dir}/want.json"
  }

  set_labels() {
    grep '^label create ' "${CALLS}" || :
  }

  sent_settings() {
    jq -r 'to_entries | sort_by(.key)[] | "\(.key)=\(.value)"' "${SETTINGS_BODY}"
  }

  writes() {
    grep -v '^api GET ' "${CALLS}" || :
  }

  It 'creates the example ruleset when the repo has none by its name'
    When run script "${apply}" owner/repo
    The status should be success
    The output should be present
    The contents of file "${CALLS}" should include 'api POST repos/owner/repo/rulesets'
    The contents of file "${CALLS}" should not include 'api PUT'
    The contents of file "${BODY}" should satisfy same_json_as "${example}"
  End

  It 'puts the example ruleset over the one by that name when it differs'
    export RULESETS="${ours}"
    When run script "${apply}" owner/repo
    The status should be success
    The output should be present
    The contents of file "${CALLS}" should include 'api PUT repos/owner/repo/rulesets/42'
    The contents of file "${CALLS}" should not include 'api POST'
    The contents of file "${BODY}" should satisfy same_json_as "${example}"
  End

  It 'leaves the ruleset from before dartender alone, and says to delete it'
    export RULESETS='[{"id": 42, "name": "Protected"}]'
    When run script "${apply}" owner/repo
    The status should be success
    The output should include 'older ruleset'
    The contents of file "${CALLS}" should include 'api POST repos/owner/repo/rulesets'
    The contents of file "${CALLS}" should not include 'rulesets/42'
  End

  It 'sets only the labels that are missing or differ, as sem-labels.json has them'
    LABELS="$(jq -c 'map(select(.name != "sem-skip") | {name, color, description}
      | if .name == "sem-add" then .color = "000000" else . end | . + {id: 1})' "${labels}")"
    export LABELS
    expected="$(jq -r '.[] | select(.name | IN("sem-add", "sem-skip")) | "label create \(.name) "
      + "--repo owner/repo --color \(.color) --description \(.description) --force"' "${labels}")"
    When run script "${apply}" owner/repo
    The status should be success
    The output should be present
    The result of function set_labels should equal "${expected}"
  End

  It 'turns on auto-merge and rebase-only merging, and deletes merged branches'
    expected="$(printf '%s\n' allow_auto_merge=true allow_merge_commit=false \
      allow_rebase_merge=true allow_squash_merge=false delete_branch_on_merge=true)"
    When run script "${apply}" owner/repo
    The status should be success
    The output should be present
    The contents of file "${CALLS}" should include 'api PATCH repos/owner/repo'
    The result of function sent_settings should equal "${expected}"
  End

  It 'changes nothing that is already set, and says so'
    already_set_up
    When run script "${apply}" owner/repo
    The status should be success
    The output should include 'already'
    The result of function writes should be blank
  End

  Describe "when the API won't take the ruleset"
    Parameters
      'api GET repos/owner/repo/rulesets' none
      'api GET repos/owner/repo/rulesets/42' ours
      'api POST' none
      'api PUT' ours
    End

    It "says how to set it by hand and stops, when '$1' fails"
      export FAIL_ON="$1"
      if [[ $2 == ours ]]; then export RULESETS="${ours}"; fi
      When run script "${apply}" owner/repo
      The status should be failure
      The error should include "${example}"
      The contents of file "${CALLS}" should include "$1"
      The contents of file "${CALLS}" should not include 'label create'
      The contents of file "${CALLS}" should not include 'api PATCH'
    End
  End

  It 'stops at any other gh call that fails, without the reminder'
    export FAIL_ON='label create'
    When run script "${apply}" owner/repo
    The status should be failure
    The output should be present
    The error should be blank
    The contents of file "${CALLS}" should include 'label create'
    The contents of file "${CALLS}" should not include 'api PATCH'
  End

  Describe 'a command line it refuses before calling gh'
    Parameters
      'without a repo' ''
      'with a flag' '--help'
      'with anything after the repo' 'owner/repo --bogus'
    End

    It "refuses one $1"
      # shellcheck disable=SC2086  # split on purpose, into the arguments the row stands for
      When run script "${apply}" $2
      The status should be failure
      The error should be present
      The contents of file "${CALLS}" should equal ''
    End
  End
End
