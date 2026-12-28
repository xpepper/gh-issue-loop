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
