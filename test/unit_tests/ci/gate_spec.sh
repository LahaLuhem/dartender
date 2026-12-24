# shellcheck shell=bash
# shellcheck disable=SC2154  # ShellSpec sets the SHELLSPEC_* variables
Describe 'ci/gate.sh'
  check="${SHELLSPEC_PROJECT_ROOT}/scripts/ci/gate.sh"

  # What a gate gets from GitHub, where the last job ended as $1.
  needs() {
    jq -n --arg result "$1" '{
      plan: {result: "success", outputs: {package: "true"}},
      lint: {result: $result, outputs: {}}
    }'
  }

  It 'passes jobs that succeeded or were skipped'
    NEEDS="$(needs skipped)"
    export NEEDS
    When run script "${check}"
    The status should be success
    The output should be present
  End

  Describe 'a job that ended any other way'
    Parameters
      # What GitHub returns when no runner takes the job, which its docs leave out.
      abandoned
      something-new
    End

    It "fails the gate on $1"
      NEEDS="$(needs "$1")"
      export NEEDS
      When run script "${check}"
      The status should be failure
      The output should be present
    End
  End

  It 'lists how each job ended, so the log says which one stopped it'
    NEEDS="$(needs abandoned)"
    export NEEDS
    When run script "${check}"
    The status should be failure
    The line 1 of output should equal 'plan=success'
    The line 2 of output should equal 'lint=abandoned'
  End

  Describe 'a gate with no job to judge'
    Parameters
      'waits on nothing' '{}'
      "wasn't handed its needs" ''
    End

    It "fails when it $1"
      export NEEDS="$2"
      When run script "${check}"
      The status should be failure
      The output should be present
    End
  End
End

Describe 'the gates in the workflows'
  # Names each gate, a job that reads how all it needs ended, and after it any job it forgot.
  gates() {
    local file jobs
    for file in "${SHELLSPEC_PROJECT_ROOT}"/.github/workflows/*.yml; do
      jobs="$(yq -o=json .jobs "${file}")"
      jq -r --arg file "${file##*/}" '. as $jobs | to_entries[]
        | select(.value | tostring | test("needs\\.\\*|toJSON\\(needs\\)"))
        | (($jobs | keys) - [.key] - ([.value.needs] | flatten)) as $forgot
        | [$file, .key] + $forgot | join(" ")' <<< "${jobs}"
    done
  }

  It 'each wait on every other job in their workflow'
    When call gates
    The output should equal "$(printf '%s\n' 'ci.yml ok' 'conventions.yml ok' \
      'self-test.yml self-test-ok')"
  End
End
