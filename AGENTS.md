# Working on gh issue-loop

The tool is one Bash script, `gh-issue-loop`. The tests in `tests/` run it with a fake `gh` and fake harnesses.

## Before a pull request

Run these checks:

```bash
shellcheck gh-issue-loop tests/check-version tests/fakes/*
bats tests
tests/check-version "$(git merge-base origin/main HEAD)"
```

`tests/check-version` compares commits, so run it after you commit.

`bats tests` uses the first `bash` on your `PATH`, which must be a current version. On macOS, also run the tests with the Bash 3.2 that the system ships:

```bash
BASH_UNDER_TEST=/bin/bash bats tests
```

CI (`.github/workflows/ci.yml`) runs these checks on Ubuntu for every pull request, and the tests also with Bash 3.2. The tests run on macOS itself every night (`.github/workflows/macos.yml`), because GitHub is often short of macOS runners.

## Version

`TOOL_VERSION` in `gh-issue-loop` is the version of the tool. It follows [Semantic Versioning](https://semver.org).

- A pull request that changes `gh-issue-loop` in any way, prompts and comments included, raises the version once. Changes only to tests, CI or documentation keep it.
- While the version is `0.x`, a new feature or a breaking change raises the minor number, and everything else raises the patch number.
- Only the maintainer decides on `1.0.0`.
- If `main` has reached the same number in the meantime, update the branch and raise the version again.

CI fails a pull request that changes the script without a higher version than `main` has. It does not check which number went up.

## Bash 3.2

The script must run on Bash 3.2, which rejects or misreads some code that newer versions accept:

- It misreads a quoted slash inside `${text//...}`. Put the pattern and the replacement in variables, as `clean_plan` does.
- Under `set -u`, it treats an empty array as unset. Write `${array[@]+"${array[@]}"}`.

## Where things belong

- Everything specific to one harness stays in `run_plan` and `run_execute`. A new harness also needs its name in `SUPPORTED_HARNESSES`, in the help text, in the README, and in the `setup` function of `tests/helper.bash`.
- Only `await_approval` knows how a plan is approved. The rest of the script sees only `DECISION`.
- Only `take_lock` and `release_lock` know how an issue lock is stored.

## Safety rules

- `--dry-run` changes nothing. Any command that `preview_issue` reaches and that changes something must go through `run`.
- Uncommitted work is never deleted. The script prints `git worktree remove --force` for the user, but never runs it.
- A loop only removes a worktree that it created itself. `STAGE` and `BASE_SHA` must never describe another one.
- Nothing is implemented before the plan is approved.

## Tests

- Never call the real `gh` or a real harness. Extend the fakes in `tests/fakes/` instead.
- Bats ignores a failing `! command` unless it is the last line of the test. Use `run command`, then check `$status`.

## Prompts

The tests cannot tell whether a prompt works. After changing one, try it with real harnesses in a throwaway repository. If you could not, say so in the pull request, so that the maintainer can do it before merging.

## Vocabulary and commits

Use the terms in [GLOSSARY.md](GLOSSARY.md), and [Conventional Commits](https://www.conventionalcommits.org/) for commit messages.
