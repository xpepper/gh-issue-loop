# gh issue-loop

Work through your ready GitHub issues with a coding agent, and approve each plan before any code is written.

For each issue, oldest first, the tool:

1. creates a branch and a Git worktree from the latest default branch;
2. has the agent write a plan, in read-only mode;
3. shows you the plan and waits;
4. once you approve, labels the issue `in-progress`, posts the plan on it, and has the agent implement it;
5. makes sure that a draft pull request with `Closes #<number>` is open, then takes the next issue.

It works with Claude Code (`claude`), Copilot CLI (`copilot`) and Antigravity (`agy`).

## Install

You need `gh` (logged in), `jq`, `git` and one of the agents. From a clone of this repository:

```bash
gh extension install .
```

## Use

Run it inside a clone of the repository that has the issues:

```bash
gh issue-loop --dry-run          # show the next issue and the commands, change nothing
gh issue-loop --once             # handle one issue
gh issue-loop --label ready      # use another label than ready-for-agent
gh issue-loop --harness copilot -- --experimental --yolo
```

Everything after `--` goes to the agent. `gh issue-loop --help` describes every option and says which issues are skipped.

At the prompt, `y` approves the plan, `e` opens it in your editor, `s` skips the issue for this run and `q` quits. Skipping and quitting keep only the plan file.

## What the agent is trusted with

- **Permissions:** the agent implements the plan without asking for permission. The worktree protects your checkout, but it is not a sandbox: the agent can reach whatever your user account can.
- **Quality:** the tool runs no checks. It tells the agent to follow the repository's own instructions, such as `AGENTS.md` and `CONTRIBUTING.md`, and to decide for itself how to verify the change where they say nothing. The agent then declares the work ready or not ready.
- **Input:** the agent sees the issue and the comments by the repository's owner, members and collaborators. It does not see other people's comments.

## When something fails

If the agent fails, or says that the work is not ready, the loop stops. It keeps the worktree and prints the commands that discard the attempt and make the issue available again.

Plans and worktrees are in `.issue-loop/`, which the tool adds to the clone's `.git/info/exclude`.

## Development

```bash
shellcheck gh-issue-loop tests/fakes/*
bats tests
BASH_UNDER_TEST=/bin/bash bats tests   # Bash 3.2 on macOS
```

The tests need `python3`, and use a fake `gh` and fake agents. To add an agent, edit the "Harnesses" section of `gh-issue-loop`. [GLOSSARY.md](GLOSSARY.md) defines the terms that the code uses.
