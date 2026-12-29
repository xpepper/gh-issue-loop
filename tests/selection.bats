load helper

@test "--help explains the options and needs no repository" {
  cd /
  run tool --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"--harness <name>"* && "$output" == *"--dry-run"* && "$output" == *"--version"* ]]
}

@test "--version needs no repository, no harness and no other tool" {
  mkdir "$FAKE/none"
  local shell; shell="$(command -v "${BASH_UNDER_TEST:-bash}")"
  cd /
  PATH="$FAKE/none" run "$shell" "$TOOL" --version
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^gh-issue-loop\ [0-9]+\.[0-9]+\.[0-9]+$ ]]
}

@test "an unknown option, a missing value and an unknown harness are errors" {
  run tool --nope
  [ "$status" -eq 1 ]; [[ "$output" == *"unknown option: --nope"* ]]
  run tool --label
  [ "$status" -eq 1 ]; [[ "$output" == *"--label needs a value"* ]]
  HARNESS=other run tool --dry-run
  [ "$status" -eq 1 ]; [[ "$output" == *"unknown harness: other"* ]]
}

@test "a missing dependency is named" {
  mkdir "$FAKE/few"
  local t
  for t in bash git gh; do ln -s "$(command -v "$t")" "$FAKE/few/$t"; done
  local shell; shell="$(command -v "${BASH_UNDER_TEST:-bash}")"
  PATH="$FAKE/few" run "$shell" "$TOOL" --dry-run
  [ "$status" -eq 1 ]
  [[ "$output" == *"jq is not installed"* ]]
}

@test "the oldest issue is picked, whatever order GitHub returns" {
  issues "$(issue 9)" "$(issue 3)" "$(issue 5)"
  run tool --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #3: Issue 3"* ]]
}

@test "in-progress, blocked, open blocker and linked PR rule an issue out" {
  issues \
    "$(issue 1 '.labels += [{name: "in-progress"}]')" \
    "$(issue 2 '.labels += [{name: "Blocked"}]')" \
    "$(issue 3 '.blockedBy.nodes = [{number: 1, state: "OPEN"}]')" \
    "$(issue 4 '.closedByPullRequestsReferences = [{number: 50}]')" \
    "$(issue 5 '.blockedBy = {nodes: [{number: 1, state: "CLOSED"}], totalCount: 1}')"
  run tool --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #5:"* ]]
}

@test "no eligible issue exits cleanly" {
  issues "$(issue 1 '.labels += [{name: "blocked"}]')"
  run answer ''
  [ "$status" -eq 0 ]
  [[ "$output" == *"no eligible issues"* ]]
}

@test "--label chooses another label, and a label the repository lacks is an error" {
  issues "$(issue 1)" "$(issue 2 '.labels = [{name: "ready"}]')"
  run tool --dry-run --label ready
  [[ "$output" == *"issue #2:"* ]]
  run tool --dry-run --label nope
  [ "$status" -eq 1 ]
  [[ "$output" == *'no label "nope"'* ]]
}

@test "--dry-run prints the commands and changes nothing" {
  local before; before="$(git for-each-ref; cat .git/info/exclude; ls -A)"
  run tool --dry-run --harness copilot -- --experimental --yolo
  [ "$status" -eq 0 ]
  [[ "$output" == *"git worktree add -q --no-track -b issue-7 $CLONE/.issue-loop/worktrees/issue-7 origin/main"* ]]
  [[ "$output" == *"copilot --experimental --yolo -s --plan -p PLAN_PROMPT"* ]]
  [[ "$output" == *"gh issue edit 7 --add-label in-progress"* ]]
  [[ "$output" == *"copilot --allow-all-tools --experimental --yolo -s -p EXECUTE_PROMPT"*"copilot --allow-all-tools --experimental --yolo -s -p REVIEW_PROMPT"* ]]
  [[ "$output" == *"gh pr create --draft --base main --head issue-7 --title Issue\\ 7"* ]]
  [ "$before" = "$(git for-each-ref; cat .git/info/exclude; ls -A)" ]
  [ ! -s "$FAKE/writes.log" ]
  [ ! -e "$FAKE/copilot-plan.args" ]
}
