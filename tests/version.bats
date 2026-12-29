load helper

# script <version line> [last line]: writes a gh-issue-loop with that version.
# The lines between keep changes to the two apart, so that they merge cleanly.
script() { printf '%s\n' '#!/bin/sh' "$1" 1 2 3 4 5 6 "${2:-echo old}" >gh-issue-loop; }

commit() { git add . && git commit -qm "$1"; }

# Merges the branch into main, as GitHub does to test a pull request, and checks
# the merge against its first parent.
check_merge() {
  git checkout -q main
  git merge -q --no-ff -m merge branch
  run "$BATS_TEST_DIRNAME/check-version" HEAD^1
}

# check_change <old version line> <new version line>: checks a branch that
# changes the script and its version line.
check_change() {
  script "$1"; commit base
  git checkout -qb branch
  script "$2" "echo new"; commit change
  check_merge
}

@test "a changed script with the same version fails, and the message names it" {
  check_change 'TOOL_VERSION="0.2.0"' 'TOOL_VERSION="0.2.0"'
  [ "$status" -eq 1 ]
  [[ "$output" == *"must be higher than 0.2.0, but it is 0.2.0"*"AGENTS.md"* ]]
}

@test "a changed script with a lower version fails" {
  check_change 'TOOL_VERSION="0.10.0"' 'TOOL_VERSION="0.9.0"'
  [ "$status" -eq 1 ]
  [[ "$output" == *"must be higher than 0.10.0, but it is 0.9.0"* ]]
}

@test "a changed script with a higher version passes, comparing the parts as numbers" {
  check_change 'TOOL_VERSION="0.9.0"' 'TOOL_VERSION="0.10.0"'
  [ "$status" -eq 0 ]
  [[ "$output" == *"from 0.9.0 to 0.10.0"* ]]
}

@test "a branch that leaves the script alone passes, also behind a main that raised the version" {
  script 'TOOL_VERSION="0.1.0"'; commit base
  git checkout -qb branch
  echo more >>greeting.txt; commit docs
  git checkout -q main
  script 'TOOL_VERSION="0.2.0"' "echo new"; commit raise
  check_merge
  [ "$status" -eq 0 ]
  [[ "$output" == *"has not changed"* ]]
}

@test "the first version passes" {
  check_change '# no version' 'TOOL_VERSION="0.1.0"'
  [ "$status" -eq 0 ]
  [[ "$output" == *"first version, 0.1.0"* ]]
}

@test "a changed script with a missing or malformed version fails" {
  script 'TOOL_VERSION="0.1.0"'; commit base
  git checkout -qb branch
  local line
  for line in '# no version' 'TOOL_VERSION="0.2"' 'TOOL_VERSION="v0.2.0"' 'TOOL_VERSION="0.02.0"'; do
    script "$line" "echo new"; commit "$line"
    run "$BATS_TEST_DIRNAME/check-version" main
    [ "$status" -eq 1 ]
    [[ "$output" == *'needs a line TOOL_VERSION="X.Y.Z"'* ]]
  done
}

@test "a version that main has reached in the meantime fails" {
  script 'TOOL_VERSION="0.1.0"'; commit base
  git checkout -qb branch
  script 'TOOL_VERSION="0.2.0"' "echo new"; commit change
  git checkout -q main
  script 'TOOL_VERSION="0.2.0"'; commit raise
  check_merge
  [ "$status" -eq 1 ]
  [[ "$output" == *"must be higher than 0.2.0, but it is 0.2.0"* ]]
}

@test "a base commit that does not exist fails" {
  script 'TOOL_VERSION="0.1.0"'; commit base
  run "$BATS_TEST_DIRNAME/check-version" 0123456789012345678901234567890123456789
  [ "$status" -eq 1 ]
  [[ "$output" == *"there is no commit"* ]]
}

@test "the check does not depend on the current directory" {
  check_change 'TOOL_VERSION="0.2.0"' 'TOOL_VERSION="0.2.0"'
  mkdir sub
  cd sub
  run "$BATS_TEST_DIRNAME/check-version" HEAD^1
  [ "$status" -eq 1 ]
}
