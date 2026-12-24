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
