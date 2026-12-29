load helper

pr_field() { jq -r ".[0].$1" "$FAKE/prs.json"; }

assert_stopped_with() {
  [ "$status" -eq 1 ]
  [[ "$output" == *"$1"* ]]
  [[ "$output" == *"git worktree remove --force"* && "$output" == *"--remove-label in-progress"* ]]
  [ -d .issue-loop/worktrees/issue-7 ]
  [ "$(cat "$FAKE/prs.json")" = '[]' ]
  assert_no_locks
}

@test "an approved plan ends as a draft PR, and the worktree goes" {
  run answer $'y\n'
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE/writes.log")" = "issue edit 7 --add-label in-progress
issue comment 7
pr create Issue 7" ]
  [ "$(pr_field isDraft)" = true ]
  [ "$(pr_field body)" = $'What changed.\n\nCloses #7' ]
  [ "$(git -C "$BATS_TEST_TMPDIR/origin.git" log --format=%s -1 issue-7)" = "feat: greet" ]
  [ "$(git worktree list | wc -l)" -eq 1 ]
  [ "$(cat greeting.txt)" = hello ]
  [ -z "$(git status --porcelain)" ]
  assert_no_locks
}

@test "the approved plan is posted as edited, without local paths" {
  printf '#!/bin/sh\necho "My own step" >>"$1"\n' >"$FAKE/bin/ed1"; chmod +x "$FAKE/bin/ed1"
  VISUAL=ed1 run answer $'e\ny\n'
  [ "$status" -eq 0 ]
  grep -q "My own step" "$FAKE/posted-comment.md"
  grep -q "My own step" "$FAKE/claude-execute.args"
  [[ "$(cat "$FAKE/posted-comment.md")" != *"$BATS_TEST_TMPDIR"* ]]
}

@test "the posted plan starts with the marker and names the version" {
  run answer $'y\n'
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$FAKE/posted-comment.md")" = "<!-- gh-issue-loop:plan -->" ]
  [ "$(sed -n 2p "$FAKE/posted-comment.md")" = "**Approved plan**, written with claude by $(tool --version)." ]
}

@test "the in-progress label is created if the repository lacks it" {
  labels ready-for-agent
  run answer $'y\n'
  [ "$status" -eq 0 ]
  [[ "$(head -1 "$FAKE/writes.log")" == "label create in-progress"* ]]
}

@test "after one issue the loop takes the next, from the default branch" {
  issues "$(issue 7)" "$(issue 8)"
  run answer $'y\nq\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #7:"*"issue #8:"* ]]
}

@test "each harness implements with its own permissions, and the user's options win" {
  run answer $'y\n' --harness claude -- --permission-mode acceptEdits
  [[ "$(tr '\n' ' ' <"$FAKE/claude-execute.args")" == "-p --permission-mode auto --permission-mode acceptEdits -- Implement "* ]]
}

@test "copilot and agy implement with their own permissions" {
  issues "$(issue 7)" "$(issue 8)"
  run answer $'y\n' --once --harness copilot -- --yolo
  [[ "$(tr '\n' ' ' <"$FAKE/copilot-execute.args")" == "--allow-all-tools --yolo -s -p Implement "* ]]
  echo '[]' >"$FAKE/prs.json"
  run answer $'y\n' --once --harness agy
  [ "$status" -eq 0 ]
  [[ "$(tr '\n' ' ' <"$FAKE/agy-execute.args")" == "--mode auto -p Implement "* ]]
}

@test "a PR that the harness opened is kept, and only completed" {
  cat >>"$FAKE/review.sh" <<'SH'
git push -q origin issue-7
echo '[{"number":55,"url":"https://example.invalid/pull/55","isDraft":false,"isCrossRepository":false,"body":"Mentions #77"}]' >"$FAKE/prs.json"
SH
  run answer $'y\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"pull/55"* ]]
  [[ "$(cat "$FAKE/writes.log")" != *"pr create"* ]]
  [ "$(pr_field body)" = $'Mentions #77\n\nCloses #7' ]
  [ "$(pr_field isDraft)" = true ]
}

@test "a missing description is replaced by a short one that closes the issue" {
  echo 'rm .issue-loop/pr-body.md' >>"$FAKE/execute.sh"
  run answer $'y\n'
  [ "$status" -eq 0 ]
  [[ "$(pr_field body)" == *"Closes #7"* ]]
}

@test "work that is not ready stops the loop, shows the reason and opens no PR" {
  issues "$(issue 7)" "$(issue 8)"
  echo 'printf "not ready\nThe tests fail.\n" >.issue-loop/outcome' >>"$FAKE/execute.sh"
  run answer $'y\n'
  assert_stopped_with "the work is not ready"
  [[ "$output" == *"The tests fail."* && "$output" != *"issue #8:"* ]]
}

@test "a missing outcome stops the loop" {
  echo 'rm .issue-loop/outcome' >>"$FAKE/execute.sh"
  run answer $'y\n'
  assert_stopped_with "did not record an outcome"
}

@test "a harness that fails stops the loop" {
  echo 'exit 4' >>"$FAKE/execute.sh"
  run answer $'y\n'
  assert_stopped_with "failed while implementing"
}

@test "ready without a commit stops the loop" {
  echo 'echo ready >.issue-loop/outcome' >"$FAKE/execute.sh"
  run answer $'y\n'
  assert_stopped_with "committed nothing"
}

@test "ready with uncommitted changes stops the loop" {
  echo 'echo more >>greeting.txt' >>"$FAKE/execute.sh"
  run answer $'y\n'
  assert_stopped_with "left uncommitted changes"
}

@test "ready on another branch stops the loop" {
  echo 'git switch -qc elsewhere' >>"$FAKE/execute.sh"
  run answer $'y\n'
  assert_stopped_with "left the branch issue-7"
}

@test "an interruption while implementing keeps the worktree" {
  echo 'echo half >>greeting.txt; kill -INT 0; sleep 1' >"$FAKE/execute.sh"
  run answer $'y\n'
  [ "$status" -eq 130 ]
  [ "$(tail -1 .issue-loop/worktrees/issue-7/greeting.txt)" = half ]
  [[ "$output" == *"git worktree remove --force"* ]]
  assert_no_locks
}

@test "the printed recovery commands make the issue available again" {
  echo 'exit 4' >>"$FAKE/execute.sh"
  run answer $'y\n'
  eval "$(grep -E '^  git (worktree|branch)' <<<"$output")"
  assert_nothing_left
}

# --- Review ---

@test "a fresh session reviews the change, with the same options" {
  run answer $'y\n' --harness copilot -- --yolo
  [ "$status" -eq 0 ]
  local prompt; prompt="$(cat "$FAKE/copilot-review.args")"
  [[ "$(tr '\n' ' ' <<<"$prompt")" == "--allow-all-tools --yolo -s -p Review the change "* ]]
  [[ "$prompt" == *"git diff $(git rev-parse origin/main)..HEAD"* ]]
  [[ "$prompt" == *"# Issue #7: Issue 7"* && "$prompt" == *"# The plan"* ]]
}

@test "what the review commits and writes reaches the PR" {
  cat >"$FAKE/review.sh" <<'SH'
[ "$(tail -1 greeting.txt)" = done ] || exit 9
echo fixed >>greeting.txt; git commit -qam "fix: review finding"
echo "Reviewed. Closes #7" >.issue-loop/pr-body.md
echo ready >.issue-loop/outcome
SH
  run answer $'y\n'
  [ "$status" -eq 0 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/origin.git" log --format=%s -2 issue-7)" = $'fix: review finding\nfeat: greet' ]
  [ "$(pr_field body)" = "Reviewed. Closes #7" ]
}

@test "a review that says not ready stops the loop without a PR" {
  echo 'printf "not ready\nIt breaks on empty input.\n" >.issue-loop/outcome' >"$FAKE/review.sh"
  run answer $'y\n'
  assert_stopped_with "the work is not ready"
  [[ "$output" == *"It breaks on empty input."* ]]
  [ -z "$(git -C "$BATS_TEST_TMPDIR/origin.git" branch --list issue-7)" ]
}

@test "the author's ready does not count for a review that records nothing" {
  echo ':' >"$FAKE/review.sh"
  run answer $'y\n'
  assert_stopped_with "did not record an outcome"
}

@test "a review that fails stops the loop" {
  echo 'echo ready >.issue-loop/outcome; exit 5' >"$FAKE/review.sh"
  run answer $'y\n'
  assert_stopped_with "failed while reviewing"
}

@test "work that is not ready is not reviewed" {
  echo 'echo "not ready" >.issue-loop/outcome' >>"$FAKE/execute.sh"
  run answer $'y\n'
  assert_stopped_with "the work is not ready"
  [ ! -e "$FAKE/claude-review.args" ]
}
