load helper

# --- Worktrees ---

assert_no_delete_commands() {
  [[ "$1" != *"git worktree remove"* && "$1" != *"git branch -D"* && "$1" != *"git push origin --delete"* ]]
}

# rival_creates <branch>: something else creates the worktree just before the tool does.
rival_creates() {
  fake_git <<SH
if [ "\$1 \$2" = "worktree add" ] && [[ "\$*" == *"$1 "* ]] && once rival; then
  git worktree add -q --no-track -b "$1" "$CLONE/.issue-loop/worktrees/$1" origin/main
fi
SH
}

assert_kept_worktree_of_rival() {
  [ "$status" -eq 1 ]
  [[ "$output" == *"cannot create the worktree"* ]]
  [[ "$output" != *"unbound variable"* ]]
  assert_no_delete_commands "$output"
  [ -e "$CLONE/.issue-loop/worktrees/$1/greeting.txt" ]
  git show-ref --verify --quiet "refs/heads/$1"
  assert_no_locks
}

@test "a worktree that something else creates first is kept" {
  rival_creates issue-7
  run answer $'q\n'
  assert_kept_worktree_of_rival issue-7
}

@test "a worktree that something else creates first is kept on a later issue too" {
  issues "$(issue 7)" "$(issue 8)"
  rival_creates issue-8
  run answer $'s\nq\n'
  [[ "$output" == *"issue #7:"*"issue #8:"* ]]
  assert_kept_worktree_of_rival issue-8
}

@test "an interruption while the worktree is being created leaves nothing behind" {
  fake_git <<'SH'
if [ "$1 $2" = "worktree add" ]; then kill -TERM "$PPID"; fi
SH
  run answer $'q\n'
  [ "$status" -eq 143 ]
  [[ "$output" != *"unbound variable"* ]]
  assert_nothing_left
}

# Sets up a filter that Git runs during the checkout. It signals the whole
# process group, as Ctrl-C does.
interrupt_checkout() {
  echo '* filter=interrupt' >.git/info/attributes
  git config filter.interrupt.smudge 'kill -INT 0; sleep 1'
}

@test "an interruption during the checkout of the worktree leaves no branch behind" {
  interrupt_checkout
  run answer ''
  [ "$status" -eq 130 ]
  assert_nothing_left
}

@test "a branch that cannot be deleted after an interruption is reported, and the lock released" {
  interrupt_checkout
  fake_git <<'SH'
if [ "$1 $2 $3" = "branch -q -D" ]; then exit 1; fi
SH
  run answer ''
  [ "$status" -eq 130 ]
  [[ "$output" == *"could not delete the branch issue-7"* ]]
  assert_no_locks
}

@test "an interruption keeps a branch that has commits, when there is no worktree" {
  fake_git <<'SH'
if [ "$1 $2" = "worktree add" ] && once rival; then
  git branch issue-7 "$(git commit-tree -p origin/main -m work 'origin/main^{tree}')"
  kill -TERM "$PPID"
fi
SH
  run answer ''
  [ "$status" -eq 143 ]
  [ ! -e .issue-loop/worktrees/issue-7 ]
  [ "$(git rev-list --count origin/main..issue-7)" -eq 1 ]
  assert_no_locks
}

# --- Fetching ---

@test "a fetch that fails once is tried again" {
  fake_git <<'SH'
if [ "$1" = fetch ] && once fetch; then echo "error: cannot lock ref" >&2; exit 1; fi
SH
  run answer $'q\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"cannot lock ref"*"Approve this plan?"* ]]
}

@test "a fetch that keeps failing stops the loop after three tries" {
  fake_git <<'SH'
if [ "$1" = fetch ]; then echo try >>"$FAKE/fetches"; exit 1; fi
SH
  run answer $'q\n'
  [ "$status" -eq 1 ]
  [[ "$output" == *"cannot fetch main"* && "$output" != *"Approve this plan?"* ]]
  [ "$(wc -l <"$FAKE/fetches")" -eq 3 ]
  assert_nothing_left
}

# --- Locks ---

# The first loop finished issue 7, and the second one took issue 8 meanwhile.
assert_both_loops_worked() {
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE/writes.log")" = "issue edit 7 --add-label in-progress
issue comment 7
pr create Issue 7" ]
  [ "$(cat "$FAKE/second/status")" -eq 0 ]
  local second; second="$(cat "$FAKE/second/output")"
  [[ "$second" == *"issue #8:"*"# The plan"*"no eligible issues"* ]]
  [[ "$second" != *"issue #7:"* ]]
  assert_no_delete_commands "$second"
  assert_no_locks
}

@test "while one loop plans, a second one takes the next issue" {
  issues "$(issue 7)" "$(issue 8)"
  second_loop $'s\n'
  printf '%s\n' "bash \"\$FAKE/second.sh\"" 'echo "# The plan"' >"$FAKE/plan.sh"
  run answer $'y\n' --once
  assert_both_loops_worked
  [ "$(grep -c "issue #7 is taken by another loop" "$FAKE/second/output")" -eq 1 ]
}

@test "while one loop waits for approval, a second one takes the next issue" {
  issues "$(issue 7)" "$(issue 8)"
  second_loop $'s\n'
  EDITOR="bash '$FAKE/second.sh' #" run answer $'e\ny\n' --once
  assert_both_loops_worked
}

@test "while one loop implements, a second one takes the next issue" {
  issues "$(issue 7)" "$(issue 8)"
  second_loop $'s\n'
  { echo "bash \"\$FAKE/second.sh\""; cat "$FAKE/execute.sh"; } >"$FAKE/execute2" && mv "$FAKE/execute2" "$FAKE/execute.sh"
  run answer $'y\n' --once
  assert_both_loops_worked
}

@test "a second loop with no other issue ends normally" {
  second_loop ''
  printf '%s\n' "bash \"\$FAKE/second.sh\"" 'echo "# The plan"' >"$FAKE/plan.sh"
  run answer $'y\n'
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE/second/status")" -eq 0 ]
  local second; second="$(cat "$FAKE/second/output")"
  [[ "$second" == *"issue #7 is taken by another loop"*"no eligible issues"* ]]
  assert_no_delete_commands "$second"
}

@test "an issue that was passed over is not offered later, when it is free again" {
  issues "$(issue 7)" "$(issue 8)"
  lock 7 $$
  echo 'git update-ref -d refs/issue-loop/issue-7; echo "# The plan"' >"$FAKE/plan.sh"
  run answer $'s\ns\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #8:"*"no eligible issues"* && "$output" != *"issue #7:"* ]]
  assert_nothing_left
}

@test "--once does not count an issue that was passed over" {
  issues "$(issue 7)" "$(issue 8)"
  lock 7 $$
  run answer $'s\n' --once
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #8:"*"Approve this plan?"* ]]
}

@test "the lock of a loop that has died is taken over" {
  lock 7 "$(dead_process)"
  run answer $'q\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #7:"*"Approve this plan?"* ]]
  assert_nothing_left
}

@test "the lock of a loop that has died is taken over by one with the same process number" {
  export -f lock
  # shellcheck disable=SC2016 # exec keeps the process number of the inner shell
  run python3 "$BATS_TEST_DIRNAME/with_tty.py" $'q\n' bash -c 'lock 7 $$; exec "$@"' bash "${BASH_UNDER_TEST:-bash}" "$TOOL"
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #7:"*"Approve this plan?"* ]]
  assert_nothing_left
}

@test "the worktree of a loop that has died is kept, with its branch" {
  lock 7 "$(dead_process)"
  git worktree add -q --no-track -b issue-7 .issue-loop/worktrees/issue-7 origin/main
  run answer $'q\n'
  [ "$status" -eq 1 ]
  [[ "$output" == *"git worktree remove --force"*"git branch -D issue-7"* ]]
  [ -e .issue-loop/worktrees/issue-7/greeting.txt ]
  git show-ref --verify --quiet refs/heads/issue-7
  assert_no_locks
}

@test "if two loops take over the same lock, only one gets the issue" {
  issues "$(issue 7)" "$(issue 8)"
  lock 7 "$(dead_process)"
  export RIVAL=$$
  fake_git <<'SH'
if [ "$1 $2" = "update-ref refs/issue-loop/issue-7" ] && once rival; then
  git update-ref "$2" "$(echo "$RIVAL" | git hash-object -w --stdin)"
fi
SH
  run answer $'s\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #7 is taken by another loop (process $$)"*"issue #8:"* ]]
  [[ "$output" != *"issue #7:"* ]]
  [ "$(git cat-file blob refs/issue-loop/issue-7)" = $$ ]
}

@test "an issue that another loop has just finished is left alone" {
  issues "$(issue 7)" "$(issue 8)"
  # The other loop finishes between our reading of the list and our lock.
  fake_git <<'SH'
if [ "$1 $2" = "update-ref refs/issue-loop/issue-7" ] && once rival; then
  gh issue edit 7 --add-label in-progress
  git branch issue-7 origin/main
fi
SH
  echo 'git for-each-ref --format="%(refname)" refs/issue-loop >"$FAKE/locks"; echo "# The plan"' >"$FAKE/plan.sh"
  run answer $'s\n'
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE/locks")" = refs/issue-loop/issue-8 ]
  [[ "$output" == *"issue #8:"*"no eligible issues"* && "$output" != *"issue #7:"* ]]
  assert_no_delete_commands "$output"
  assert_no_locks
}

@test "an interruption while the lock is being taken releases it" {
  fake_git <<'SH'
# Signals the whole process group, but lets Git itself finish.
if [ "$1 $2" = "update-ref refs/issue-loop/issue-7" ]; then trap '' TERM; kill -TERM 0; fi
SH
  run answer $'q\n'
  [ "$status" -eq 143 ]
  assert_nothing_left
}

@test "an interruption just after another loop took the lock leaves that lock alone" {
  export RIVAL=$$
  fake_git <<'SH'
if [ "$1 $2" = "update-ref refs/issue-loop/issue-7" ] && once rival; then
  trap '' TERM
  git update-ref "$2" "$(echo "$RIVAL" | git hash-object -w --stdin)"
  kill -TERM 0
fi
SH
  run answer $'q\n'
  [ "$status" -eq 143 ]
  [ "$(git cat-file blob refs/issue-loop/issue-7)" = $$ ]
}

@test "a lock that cannot be taken or released is reported" {
  issues "$(issue 7)" "$(issue 8)"
  fake_git <<'SH'
if [ "$1 $2" = "update-ref -d" ] && once release; then echo "no release" >&2; exit 1; fi
if [ "$1 $2" = "update-ref refs/issue-loop/issue-8" ]; then echo "no lock" >&2; exit 1; fi
SH
  run answer $'s\n'
  [ "$status" -eq 1 ]
  [[ "$output" == *"no release"*"could not release the lock refs/issue-loop/issue-7"* ]]
  [[ "$output" == *"cannot lock issue #8: no lock"* ]]
}

@test "--dry-run passes over a locked issue and leaves the locks as they were" {
  issues "$(issue 7)" "$(issue 8)"
  lock 7 $$
  lock 8 "$(dead_process)"
  local before; before="$(git for-each-ref)"
  run tool --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"issue #7 is taken by another loop"*"issue #8:"*"Would run:"* ]]
  [ "$before" = "$(git for-each-ref)" ]
  [ ! -s "$FAKE/writes.log" ]
}
