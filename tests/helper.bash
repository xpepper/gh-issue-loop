# Shared set-up: a throwaway clone with a local remote, and fake gh and harnesses.

TOOL="$BATS_TEST_DIRNAME/../gh-issue-loop"

# A line for a fake. It has the next line typed, and waits until that line is in
# the terminal, without reading it.
# shellcheck disable=SC2034 # the tests use it
TYPE_NOW="printf 'type now: ' >&2; until read -t 0 <&2; do sleep 0.1; done"

setup() {
  export FAKE="$BATS_TEST_TMPDIR/fake"
  export HOME="$BATS_TEST_TMPDIR/home"
  export GIT_CONFIG_NOSYSTEM=1
  mkdir -p "$FAKE/bin" "$HOME"
  cp "$BATS_TEST_DIRNAME"/fakes/* "$FAKE/bin/"
  local harness
  for harness in claude copilot agy; do
    [ ! -e "$FAKE/bin/harness" ] || cp "$FAKE/bin/harness" "$FAKE/bin/$harness"
  done
  export PATH="$FAKE/bin:$PATH"
  unset HARNESS VISUAL EDITOR

  git config --global user.name tester
  git config --global user.email tester@example.invalid
  git config --global init.defaultBranch main
  git init -q --bare "$BATS_TEST_TMPDIR/origin.git"
  git clone -q "$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/clone" 2>/dev/null
  cd "$BATS_TEST_TMPDIR/clone" || return 1
  echo hello >greeting.txt
  git add . && git commit -qm init && git push -q origin main
  CLONE="$(pwd -P)"

  labels ready-for-agent ready in-progress blocked
  echo '{"comments":[]}' >"$FAKE/comments.json"
  echo '[]' >"$FAKE/prs.json"
  : >"$FAKE/writes.log"
  issues "$(issue 7)"
  # shellcheck disable=SC2016
  echo 'echo "# The plan"; echo "Change [it](file://$PWD/greeting.txt#L1) and $PWD/other.txt, see $HOME/notes"' >"$FAKE/plan.sh"
  cat >"$FAKE/execute.sh" <<'SH'
echo done >>greeting.txt
git commit -qam "feat: greet"
printf 'What changed.\n\nCloses #7\n' >.issue-loop/pr-body.md
echo ready >.issue-loop/outcome
SH
  echo 'echo ready >.issue-loop/outcome' >"$FAKE/review.sh"
}

labels() { printf '%s\n' "$@" | jq -R '{name: .}' | jq -s . >"$FAKE/labels.json"; }
issues() { printf '%s\n' "$@" | jq -s . >"$FAKE/issues.json"; }

# issue <number> [jq filter that changes the default issue]
issue() {
  jq -nc --argjson n "$1" '{
    number: $n, title: "Issue \($n)", body: "Body \($n)", url: "https://example.invalid/issues/\($n)",
    createdAt: "2026-01-\(if $n < 10 then "0" else "" end)\($n)T00:00:00Z",
    labels: [{name: "ready-for-agent"}], blockedBy: {nodes: [], totalCount: 0},
    closedByPullRequestsReferences: []} | '"${2:-.}"
}

# Runs the tool under the Bash being tested.
tool() { "${BASH_UNDER_TEST:-bash}" "$TOOL" "$@"; }

# answer <keys> [arguments]: runs the tool at a terminal and types the keys, one
# line at each approval prompt, or when a fake runs $TYPE_NOW.
answer() {
  local keys="$1"
  shift
  python3 "$BATS_TEST_DIRNAME/with_tty.py" "$keys" "${BASH_UNDER_TEST:-bash}" "$TOOL" "$@"
}

# Counts the bells in $output.
bells() { tr -dc '\a' <<<"$output" | wc -c; }

# lock <issue> <process>: locks the issue, as a loop in that process would.
lock() { git update-ref "refs/issue-loop/issue-$1" "$(echo "$2" | git hash-object -w --stdin)"; }

# Prints the number of a process that has ended.
dead_process() { sh -c 'echo $$'; }

assert_no_locks() { [ -z "$(git -C "$CLONE" for-each-ref refs/issue-loop)" ]; }

# Replaces git with one that first runs the script on standard input, and then
# the real Git. In that script, "once <name>" succeeds only the first time, so
# that the script can use git too.
# shellcheck disable=SC2016 # the generated script expands these
fake_git() {
  local real
  real="$(command -v git)"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'once() { mkdir "$FAKE/once-$1" 2>/dev/null; }\n'
    cat
    printf 'exec %q "$@"\n' "$real"
  } >"$FAKE/bin/git"
  chmod +x "$FAKE/bin/git"
}

# second_loop <keys> [arguments]: writes $FAKE/second.sh, which runs a whole
# second loop in the same clone. Call it from a fake that the first loop runs.
# Only the first call does something, because the second loop runs that fake too.
# shellcheck disable=SC2016 # the generated script expands these
second_loop() {
  local keys="$1"
  shift
  {
    printf 'mkdir "$FAKE/second" 2>/dev/null || exit 0\n'
    printf 'cd %q\n' "$CLONE"
    printf '%q ' python3 "$BATS_TEST_DIRNAME/with_tty.py" "$keys" "${BASH_UNDER_TEST:-bash}" "$TOOL" "$@"
    printf '>"$FAKE/second/output" 2>&1 </dev/null\necho $? >"$FAKE/second/status"\n'
  } >"$FAKE/second.sh"
}

assert_nothing_left() {
  assert_no_locks
  [ -z "$(git -C "$CLONE" status --porcelain)" ]
  [ -z "$(git -C "$CLONE" branch --list 'issue-*')" ]
  [ "$(git -C "$CLONE" worktree list | wc -l)" -eq 1 ]
}
