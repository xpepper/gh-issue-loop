load helper

@test "the bell rings once when a plan is ready, and not when you quit" {
  run answer $'q\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"# The plan"*$'\a'*"Approve this plan?"* ]]
  [ "$(bells)" -eq 1 ]
  run answer $'\x04' # end of input
  [ "$status" -eq 0 ]
  [ "$(bells)" -eq 1 ]
}

@test "the bell does not ring again after an edit or an unknown answer" {
  EDITOR=true run answer $'e\nx\nq\n'
  [ "$(grep -c "Approve this plan?" <<<"$output")" -eq 3 ]
  [ "$(bells)" -eq 1 ]
}

@test "the bell rings for each plan, and when no issue is left" {
  issues "$(issue 7)" "$(issue 8)"
  run answer $'s\ns\n'
  [ "$status" -eq 0 ]
  [ "$(bells)" -eq 3 ]
  issues "$(issue 1 '.labels += [{name: "blocked"}]')"
  run answer ''
  [[ "$output" == *"no eligible issues"*$'\a'* ]]
  [ "$(bells)" -eq 1 ]
}

@test "the bell rings when --once ends the loop" {
  run answer $'y\n' --once
  [ "$status" -eq 0 ]
  [ "$(bells)" -eq 2 ]
}

@test "the bell rings when a failure stops the loop" {
  echo 'exit 4' >>"$FAKE/execute.sh"
  run answer $'y\n'
  [[ "$output" == *"failed while implementing"*$'\a'* ]]
  [ "$(bells)" -eq 2 ]
}

@test "the bell rings when a failure stops the loop before the prompt" {
  echo 'exit 3' >"$FAKE/plan.sh"
  run answer ''
  [[ "$output" == *"failed while planning"*$'\a'* ]]
  [ "$(bells)" -eq 1 ]
  rm "$FAKE/issues.json" # makes gh fail, which stops the tool without a message
  run answer ''
  [ "$status" -ne 0 ]
  [ "$(bells)" -eq 1 ]
}

@test "the bell does not ring when you interrupt the tool" {
  echo 'kill -INT 0; sleep 1' >"$FAKE/plan.sh"
  run answer ''
  [ "$status" -eq 130 ]
  [ "$(bells)" -eq 0 ]
  echo 'kill -TERM 0; sleep 1' >"$FAKE/plan.sh"
  run answer ''
  [ "$status" -eq 143 ]
  [ "$(bells)" -eq 0 ]
}

@test "an interruption while implementing adds no bell to the one for the plan" {
  echo 'kill -INT 0; sleep 1' >"$FAKE/execute.sh"
  run answer $'y\n'
  [ "$status" -eq 130 ]
  [ "$(bells)" -eq 1 ]
}

@test "the bell does not ring for --dry-run, --help or a wrong option" {
  run answer '' --dry-run
  [ "$status" -eq 0 ]; [[ "$output" == *"Would run:"* ]]
  [ "$(bells)" -eq 0 ]
  run answer '' --help
  [ "$status" -eq 0 ]; [[ "$output" == *"Usage:"* ]]
  [ "$(bells)" -eq 0 ]
  run answer '' --nope
  [ "$status" -eq 1 ]; [[ "$output" == *"unknown option"* ]]
  [ "$(bells)" -eq 0 ]
}

@test "no bell is written when standard error is not a terminal" {
  # A pipe, so that the prompt still reaches with_tty.py, which answers it.
  # shellcheck disable=SC2016 # bash expands these
  run python3 "$BATS_TEST_DIRNAME/with_tty.py" $'s\n' \
    bash -o pipefail -c '"$@" 2>&1 | cat >&2' bash "${BASH_UNDER_TEST:-bash}" "$TOOL"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Approve this plan?"*"no eligible issues"* ]]
  [ "$(bells)" -eq 0 ]
}

@test "closing the terminal, which then refuses the bell, still removes the untouched worktree" {
  # macOS sends HUP as soon as the terminal closes. The last line is for systems
  # that do not.
  cat >"$FAKE/plan.sh" <<'SH'
kill -KILL "$TERMINAL_PID"
while kill -0 "$TERMINAL_PID" 2>/dev/null; do sleep 0.1; done
kill -HUP 0; sleep 1
SH
  # Returns when the tool ends, because the tool holds standard output open.
  run answer ''
  [ "$status" -eq 137 ] # the terminal was killed
  assert_nothing_left
}
