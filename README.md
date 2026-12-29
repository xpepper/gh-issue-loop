# gh issue-loop

Work through your ready GitHub issues with a coding agent, and approve each plan before any code is written.

For each issue, oldest first, the tool:

1. creates a branch and a Git worktree from the latest default branch;
2. has the agent write a plan, in read-only mode;
3. shows you the plan and waits;
4. once you approve, labels the issue `in-progress`, posts the plan on it, and has the agent implement it;
5. has a fresh session of the agent review the change, fix what matters and run the full checks;
6. makes sure that a draft pull request with `Closes #<number>` is open, then takes the next issue.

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
gh issue-loop --version          # show the version
```

Everything after `--` goes to the agent. `gh issue-loop --help` describes every option and says which issues are skipped.

At the prompt, `y` approves the plan, `e` opens it in your editor, `s` skips the issue for this run and `q` quits. Anything typed before the prompt appears is ignored. Skipping and quitting keep only the plan file. The comment with the approved plan names the version of the tool.

The tool rings the terminal bell when a plan is ready, and when the loop ends or stops on a failure. Many terminals can turn the bell into a notification.

An agent can work for a long time without printing anything. Meanwhile, the tool reports every minute how long it has been running, how many commits it has made and how many files have uncommitted changes.

### Run several loops

You can run several loops in the same clone, each in its own terminal. A loop passes over an issue that another one is working on, and takes the next one. It does not come back to that issue in the same run. This does not cover loops in different clones or on different computers.

### Choose the model and reasoning effort

The tool does not pick a model or an effort level, so each agent uses its own defaults. To choose them, pass the agent's options after `--`:

```bash
# Claude Code
gh issue-loop -- --model claude-sonnet-5-6 --effort high

# Copilot CLI
gh issue-loop --harness copilot -- --model claude-sonnet-5.6 --reasoning-effort high

# Antigravity
gh issue-loop --harness agy -- --model gemini-4-neon --effort high
```

The same model and effort are used to write the plan, to implement it and to review the change.

Each agent has its own spelling and its own list of models:

- **Claude Code** also accepts `opus`, `sonnet` and other aliases, which mean the latest model of that name. `claude --help` lists the effort levels.
- **Copilot CLI** lists models in `copilot help config`, although the list can lag behind what `--model` accepts. The effort levels that work depend on the model. Some models also offer a longer context window: add `--context long_context` to use it.
- **Antigravity** lists models with `agy models`. The names there include the effort level, as in `gemini-4-neon-high`. Use either that name or `--effort`: if the two disagree, `agy` stops with an error.

## What the agent is trusted with

- **Permissions:** the agent implements the plan and reviews the change without asking for permission. The worktree protects your checkout, but it is not a sandbox: the agent can reach whatever your user account can.
- **Quality:** the tool runs no checks. It tells the agent to follow the repository's own instructions, such as `AGENTS.md` and `CONTRIBUTING.md`, and to decide for itself how to verify the change where they say nothing. Both the session that implements the plan and the one that reviews the change must declare the work ready.
- **Review:** the reviewer sees the issue, the plan and the change, but not the session that wrote it. It reviews the way the repository's instructions ask, if they say how. It fixes what it finds itself, and nobody reviews those fixes before you do.
- **Input:** the agent sees the issue and the comments by the repository's owner, members and collaborators. It does not see other people's comments.

## When something fails

If the agent fails, or says that the work is not ready, before or after the review, the loop stops. It keeps the worktree and prints the commands that discard the attempt and make the issue available again.

If a loop is killed, the next loop that reaches its issue takes over its lock. If it finds a worktree there, it keeps it, stops and prints the same commands. The lock contains the number of the loop's process. If another program has that number by now, the issue is passed over as if a loop were working on it. To remove the lock, run `git update-ref -d refs/issue-loop/issue-<number>`.

Plans and worktrees are in `.issue-loop/`, which the tool adds to the clone's `.git/info/exclude`.

## Development

You need `shellcheck`, `bats` and `python3`. [AGENTS.md](AGENTS.md) has the checks to run before a pull request, and the rules for changing the code, the tests and the prompts.

## Licence

This tool is available under the [MIT licence](LICENSE).
