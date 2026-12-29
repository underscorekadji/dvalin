# Contributing to Dvalin

Thank you for helping. Dvalin is a Claude Code plugin: skills in `skills/*/SKILL.md` tell Claude what to do, and small bash scripts in `scripts/` do every change to the user's files, so the behaviour stays checked and testable.

## Proposing changes

- **A bug or an idea:** open an Issue with the [Bug report](https://github.com/underscorekadji/dvalin/issues/new?template=bug_report.yml) or [Idea](https://github.com/underscorekadji/dvalin/issues/new?template=idea.yml) form. Please fill in every required field: we need them to reproduce the problem.
- **A code change:** discuss it in an Issue first, then fork the repository, push a branch to your fork and open a pull request that references the Issue (`Closes #12`). CI runs on pull requests; for a first-time contributor the owner approves the first run.
  - Keep the pull request small and about one thing.
  - CI must be green on macOS and Windows.
  - The owner reviews and merges.
- Only the owner pushes to `main` and runs the Release workflow.

Everything in the repository is in English: code, comments, docs, commit messages, issues and pull requests.

## Development rules

**Scripts** (`scripts/*.sh`)

- Bash 3.2 compatible (macOS `/bin/bash`), and working in Git Bash on Windows.
- JSON only through perl's `JSON::PP`; core perl modules only. No python, node, jq, zip or shasum.
- Text the user typed (titles, materials, notes) reaches a script only on stdin through a heredoc with a quoted delimiter (`<<'EOF'`), so the shell runs nothing in it.
- Paths go as one argument in single quotes. A path that contains a single quote is not supported: `check-location.sh` refuses such a path (exit 4), and skills never pass one.
- A slug goes on the command line only after the kebab-case check.
- Skills call scripts exactly as `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh" <args>`: one call each, no `cd`, `&&`, pipes or variables around it.
- Exit codes: 0 ok, 1 error, 2 usage, 3 not found, 4 refused for safety. Exceptions: `health.sh` exits 1 when a check fails; `setup-status.sh` and `health.sh --prereqs` always exit 0 and report in their output.
- Shared helpers live in `scripts/lib.sh` (sourced, never executed).

**Skills** (`skills/<name>/SKILL.md`)

- `disable-model-invocation: true` means only the user can start the skill: `setup`, which installs software and creates the archive. `new` and `record` have neither flag: Claude starts them when the user describes a part or a print result, and the user can also type them, so their descriptions say when to use them. `user-invocable: false` means a background skill Claude loads on its own (`workflow`, `fusion-modeling`, `fdm-defaults`).
- `allowed-tools` grants last only for the turn that invoked the skill. Don't rely on them later in a conversation.
- Only Fusion's read tool is pre-approved. Tools that change a design or run a script in Fusion always go through the normal permission check.
- Shipped text never names a command that doesn't exist yet.

**Names.** No "Bambu", "Fusion", "Autodesk" or "Claude" in the plugin name, the marketplace name or the user command names (trademarks). Background skills and the MCP server key may describe what they work with.

## Tests

```
bash tests/run.sh
claude plugin validate .
```

`tests/run.sh` runs every `tests/test-*.sh`. CI runs it on macOS (`/bin/bash` 3.2) and on Windows Git Bash, with `core.autocrlf=true` as on a typical Windows machine and a path that contains a space. Every script change needs a test in `tests/`. Tests use the helpers in `tests/helpers.sh` and a fresh temp folder whose name contains a space and a non-ASCII character.

`evals/` holds behaviour checks: what Claude actually does with the skills. `tests/test-evals.sh` only checks that the cases are complete. The maintainer runs the evals before a release, on macOS or Linux. They call real models and cost usage, so set a limit.

```
claude plugin eval . --case '<name>' --runs 1 --threshold 0 --scaffold --ablation none --model claude-haiku-5-5 --judge-model claude-haiku-5-5 --no-publish
claude plugin eval . --tag read --scaffold --ablation none --threshold 0.8 --model claude-haiku-5-5 --judge-model claude-haiku-5-5 --max-cost-usd <limit> --no-publish
claude plugin eval . --tag record --scaffold --ablation none --threshold 0.8 --model claude-haiku-5-5 --judge-model claude-haiku-5-5 --max-cost-usd <limit> --no-publish --allow-tools Edit "Bash(bash *)"
```

With two to five graders and three runs, `0.8` forgives one to three stray verdicts per case, so also read which grader failed. Run the `record` cases only from a plain clone outside your home folder (not a worktree): with a Bash grant the sandbox makes the home folder unreadable, scripts included. Make a fresh clone after every commit you want to test (`git clone --branch <branch> <repo> <outside folder>`), or you check the old text. Without a terminal, add `--trust-plugin`.

## Releasing

Owner only. A release is what users receive: Claude Code offers an update only when the `version` in `.claude-plugin/plugin.json` changes, so ordinary pushes to `main` do not reach users who already have it installed. The version decides *when* an update is offered, not which commit arrives: whoever installs or updates later gets what `main` holds at that moment, under the latest release number, so keep `main` releasable. Never edit the version by hand. Run the release workflow instead:

```
gh workflow run release.yml -f bump=patch  # or minor / major; add -f dry_run=true to only preview
```

It runs the tests on macOS and Windows, raises the version, commits it to `main`, tags the commit `v<version>` and publishes a GitHub release. Afterwards run `git pull --rebase` locally, because `main` now has the release commit. Users who watch releases see it; mention notable changes in the release notes.
