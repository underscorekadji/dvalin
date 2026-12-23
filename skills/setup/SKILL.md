---
name: setup
description: Guided, resumable setup of a Dvalin print archive (folder, git and Git LFS, the printer profile, the Fusion connection). Safe to re-run as a health check.
disable-model-invocation: true
allowed-tools:
  - Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/*)
  - Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/*)
  - Bash(bash '${CLAUDE_PLUGIN_ROOT}/scripts/*)
  - Read(/${CLAUDE_PLUGIN_ROOT}/**)
  - mcp__plugin_dvalin_fusion__fusion_mcp_read
---

# Set up Dvalin

You are guiding the user through their first contact with Dvalin. Many users have never used git or a terminal. Speak plainly, ask **one question at a time**, and say what each step is for in one sentence. Follow the user's language in the conversation.

You orchestrate; the scripts do the mechanics. You never create, edit or delete files inside the archive folder yourself: only `init-archive.sh` creates it. You never stage with `git add -A` or `git add .`.

## How to call the scripts

- Always exactly this form, the path in double quotes: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh" <args>`. Each call is a Bash call of its own: no `cd`, `&&`, pipes or variables around it.
- Paths go as one argument in **single quotes**, written out in full, e.g. `'/Users/ana/print archive'`. Never pass `~` to a script: replace it first (see **Every run starts here**). A path that contains a single quote (`'`) is not supported: don't pass it to any script, ask for another one. (`check-location.sh` refuses such a path too, with exit 4.)
- **Anything the user typed** (names, emails, models, plates, materials) never goes into a command line. Strings reach the setup state on stdin with a quoted heredoc:

  ```
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --state set init.printer.plate - <<'EOF'
  Textured PEI
  EOF
  ```

- `set-json <key> <json>` takes its value as an argument, so use it only for values you chose from a fixed set: numbers, `true`, `false`, `null`. Example: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --state set-json step 3`.
- A structured value that holds user text (the materials list) goes as `set-json <key> -`, the JSON on stdin through a quoted heredoc. Escape `"` and `\` inside the strings:

  ```
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --state set-json init.printer.materials - <<'EOF'
  [{"brand":"Prusament","type":"PLA","colour":"Galaxy Black"}]
  EOF
  ```

- **Read saved values only from `setup-status.sh`**: its `saved` line holds every answer saved so far, and its `pointer` line the saved archive location. Run it again whenever you need them; it always exits 0. Never use `config.sh --state get` or `config.sh --pointer get` in setup: a key or pointer that doesn't exist yet makes them exit 3, which shows the user a red error.

**Exit codes** (all scripts):

| Code | Meaning | What you do |
|---|---|---|
| 0 | ok | continue |
| 1 | error, message on stderr (`dvalin: error: …`) | show the message in plain words and stop that step. Exception: `health.sh --root` exits 1 when a check failed; its lines are still valid, so report them |
| 2 | usage | a bug in this skill's call: show the call and the message, stop, don't improvise. Exception: `init-archive.sh` also exits 2 for an invalid document; fix the named field and retry once |
| 3 | not found: a key, the pointer or the archive | setup's normal path never meets it, because it reads saved values from `setup-status.sh`. If it happens, say in plain words what is missing |
| 4 | refused for safety | explain why in plain words and ask the user what to do; never force or work around it |

`setup-status.sh` and `health.sh --prereqs` always exit 0: their answers are in the lines they print.

**Sandbox.** An error `cannot write <path> (blocked by the Claude Code sandbox?)` means Claude Code's Bash sandbox blocked the write. Never retry elsewhere or work around it. Tell the user to turn the sandbox off for setup (`/sandbox`), or to add `~/.config/dvalin` and the archive folder (and, before it exists, its parent folder) to `sandbox.filesystem.allowWrite` in their user settings; then run `/dvalin:setup` again. It resumes.

## Every run starts here

Make exactly one call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/setup-status.sh"`. It prints five lines, each split by tabs; `-` means empty:

```
home      <the user's home folder>
archive   <archive path or ->   cwd | pointer | none | moved
progress  <saved step or ->     <saved archive path or ->
pointer   <saved archive location or ->   valid | stale | none
saved     <every saved answer, as one line of JSON; {} if none>
```

`pointer` says where Dvalin remembers the archive: `valid` means that folder still has `dvalin.json`, `stale` means it doesn't any more. In `saved`, a key that is missing has not been answered yet.

If it also prints a warning that the saved setup progress cannot be read, say so and offer to start over (`config.sh --state clear`).

**Permissions.** In your first message, add one plain line: if Claude Code asks before running a command, answering Yes is fine; auto mode (Shift+Tab) skips those questions.

**Remember the `home` value.** Whenever the user types a path that starts with `~`, replace the `~` with that home path **before** you call any script. Example: with `home` `/Users/ana`, the answer `~/print-archive` becomes `'/Users/ana/print-archive'`.

Then take the first row that matches:

| `archive` line | `progress` line | What you do |
|---|---|---|
| `<path>` `cwd` or `pointer` | any | Say `Archive: <path>`. If it says `pointer`, this session runs outside the archive: suggest `/add-dir <path>`, or starting Claude Code in it with `cd "<path>" && claude`, so later edits there don't ask for permission each time. Go to **Re-run**. |
| `<path>` `moved` | any | Say that the archive at `<path>` was moved or deleted: that folder has no `dvalin.json` any more. If the user knows where it is now, use that folder in step 1 (it is found as an existing archive). Then go on with the row below that matches the `progress` line. |
| `none` or `moved` | `-` | Say `Archive: not set up yet`. A fresh start: go to step 1. |
| `none` or `moved` | `<step>` `<path>` | Setup was interrupted: go to **Resume**. |

### Resume

Show the saved answers from the `saved` line (`init`, `git_identity` if present) and the saved archive path, in plain words. Ask: **continue or start over?**

- Start over: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --state clear`, then step 1.
- Continue: re-check the saved path with `check-location.sh` (step 1).
  - Still `new`: go on at the saved step (with `cloud=yes`, ask for the typed confirmation again). A saved step of 5 or more comes from an older Dvalin version: go on at step 3. Before you go on at step 3 or 4, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/health.sh" --prereqs` once. Go to step 2 first if `git` or `git-lfs` says `fail`, or if `git-identity` says `warn` and `saved` has no `git_identity` with a name and an email (never commit under a guessed identity).
  - Now `archive` and the saved step is 4 or more: setup was interrupted after the archive was created. Go to step 4, after `init-archive.sh` (part C).
  - Anything else: explain what changed and go back to step 1.

### Re-run (an archive exists)

If the `progress` line also shows saved progress: when its step is 4 or more and its path is this archive, setup was interrupted after the archive was created, so go to step 4, after `init-archive.sh` (part C), instead. Otherwise mention it and offer to discard it (`config.sh --state clear`).

Then run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/health.sh" --root '<archive>'`. Each line is `ok|warn|fail<TAB><check><TAB><detail>`. Report them as a short list in plain words (e.g. "Git LFS 3.6 is installed"), then give the concrete repair for each warn or fail. Ask before running any repair.

| Check | Repair |
|---|---|
| `git`, `git-lfs`, `gh` | step 2 and `${CLAUDE_SKILL_DIR}/install.md`. `gh` is only needed for a GitHub remote |
| `lfs-hooks` | `git -C '<archive>' lfs install --local` |
| `structure` | name the missing files; check `git -C '<archive>' status`; if a committed file was deleted, offer `git -C '<archive>' restore <file>`. Never recreate them by hand |
| `cloud` | sync services can corrupt a git repository; suggest moving the archive out of the synced folder (the user moves it), then re-run setup |
| `pointer` | `bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --pointer set '<archive>'`. Offer this only when this check warns; if the `pointer` line of `setup-status.sh` says `valid` and names a different folder, ask whether to replace it |
| `fusion-mcp`, `duplicate-fusion` | step 6 and `${CLAUDE_SKILL_DIR}/fusion-mcp.md` |
| `plain-blobs` | files committed before the LFS rules applied; the line lists every one of them after the colon, separated by `, `. Harmless for now; explain, and only if the user wants it, offer `git -C '<archive>' lfs migrate import --no-rewrite '<file>' '<file>' …` with every name from the line, each in single quotes (leave out a name that contains `'` or `?`, and say so) |
| `lfs-size` | near the free LFS allowance (see step 5): show the user's billing page |
| `remote` | by the first words of its detail. `no upstream`: the backup was set up but its first push never finished; offer `git -C '<archive>' push -u origin HEAD`. `not pushed`: offer `git -C '<archive>' push`. `no origin`: offer step 5 again. If a push fails, show the error in plain words: the archive is still safe on this computer |
| `config-writable` | the sandbox rule above |

If the `remote` line's detail starts with `off`, offer the GitHub backup once (step 5). Then stop: a re-run doesn't repeat the interview.

## The six steps

A new setup has six steps. Announce each one to the user as "Step k of 6: <name>", with exactly these names and numbers:

1. Archive location
2. Tools
3. Your printer
4. Create the archive
5. GitHub backup, optional
6. Connect Fusion, optional

The tour comes after step 6 and has no number. A resumed setup keeps these numbers.

## Step 1 of 6: Archive location

Ask where the archive should live. Default: `~/print-archive`, which is `<home>/print-archive`. One archive per user holds all projects.

Check it with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-location.sh" '<path>'`, the path written out in full (a leading `~` replaced by `home`). A relative path is not accepted: ask for a full path. Output: `<state><TAB><real path><TAB>cloud=yes|no`. From now on use only the **real path**: show it and, if it differs from the path you checked (a symlink, for example), point that out and confirm it.

| State | Action |
|---|---|
| `new` | a new archive goes here. Confirm the real path |
| `archive` | already a Dvalin archive (a second computer, a fresh clone, a deleted `~/.config`, a moved archive): run `health.sh --root`, then set the pointer as in **Re-run**, asking first if the `pointer` line says `valid` and names a different archive. Then continue as a re-run |
| `old-style` | an older archive without `dvalin.json`; Dvalin does not convert it. Say: "This folder already holds an older archive. Dvalin builds a new one in an empty folder; your old files stay where they are." Propose the sibling `<real path>-archive` (check it too), or ask for another path |
| `other-content` | refuse to build the archive in it: it holds other files. Propose the sibling `<real path>-archive` (check it too). If the folder holds the user's models, say: "A later version of Dvalin adds `/dvalin:migrate`, which copies those models into the archive and leaves the originals untouched." |
| `inside-repo` | it is inside another git repository: ask for another path |

If the line says `cloud=yes`, warn that cloud sync can corrupt a git repository, and require the user to **type** `use the synced folder` to go on, or give another path in the same reply.

Once settled, save it:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --state set archive_path - <<'EOF'
<real path>
EOF
```

then `config.sh --state set-json step 2`. Nothing is written into that folder until step 4.

## Step 2 of 6: Tools

Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/health.sh" --prereqs`. It prints one line per check, `ok|warn|fail<TAB><check><TAB><detail>`: `git`, `git-lfs`, `gh`, on macOS `brew` (Homebrew), then `git-identity`, `fusion-app` and `bambu-app`. Report them as a short list in plain words (e.g. "git 2.47 is installed; Git LFS is missing").

**Never compose your own check commands; the script does them.** To check again, for example after an install, run `health.sh --prereqs` again.

If any line is not `ok`, read `${CLAUDE_SKILL_DIR}/install.md` with the Read tool: it has the per-OS commands and official links.

- **`git` or `git-lfs` says `fail`**: install it. Both must be `ok` before step 3.
- **`gh` says `warn`**: it is optional, only needed for the GitHub backup (step 5). Offer to install it now or later.
- **You may run**, each only after the user says yes: `brew install git-lfs gh` (or only the missing one; by the full path from the `brew` line when it says `not on this session's PATH`), `winget install --id <id> -e --accept-package-agreements --accept-source-agreements`, `git lfs install`.
- **The user runs**, in their own Terminal (macOS) or Git Bash (Windows) window, because these need a password, a browser or a dialog: the Homebrew installer, `xcode-select --install`, `gh auth login`, adding the `brew shellenv` line to `~/.zprofile`. Claude Code's exclamation-mark prefix gives no interactive input, so it won't work for these. Print the exact command, ask the user to say when it's done, then run `health.sh --prereqs` again.
- **macOS, by the `brew` line** (install.md has the commands). It matters only when `git-lfs`, or a `gh` the user wants, still has to be installed; otherwise the `brew` line needs no action, whatever it says. Homebrew is recommended but optional: if the user installs another way, give the official links and only verify with `health.sh --prereqs`.
  - `ok` with just a path: you run `brew install git-lfs gh` (only the missing ones), then `git lfs install`, then `health.sh --prereqs` again.
  - `ok`, `<path> (installed, not on this session's PATH)`: Homebrew is there, but this session can't see it, nor the tools it installs. You run `<path> install git-lfs gh` (only the missing ones). The user then adds the `brew shellenv` line with that path to `~/.zprofile`, quits Claude Code, opens a **new** Terminal window, starts Claude Code there and types `/dvalin:setup` again. It resumes here; then `git lfs install` and the check.
  - `warn`, `not found`: the user installs Homebrew with the command from install.md. It needs an administrator account and the Mac password. Then run `health.sh --prereqs` again and follow the `brew` line.
  - `git` says `fail`: the Command Line Tools are missing. A fresh Mac may already have shown a dialog to install them (at the first git call, possibly in step 1): the user clicks Install and waits. Otherwise the user runs `xcode-select --install`. The Homebrew installer also installs them.
- If a tool was installed but `health.sh --prereqs` still doesn't find it, the user quits Claude Code, opens a **new** Terminal (macOS) or terminal (Windows) window, starts Claude Code there and types `/dvalin:setup` again: it resumes here. Restarting Claude Code in the same window keeps the old `PATH`.

**Git identity.** Only when the `git-identity` line says `warn`: ask for a name and an email (never guess). Save each with a heredoc to `git_identity.name` and `git_identity.email`. Say they will be written only into this archive's `.git/config`, before the first commit. When the line says `ok`, just mention the name and email it shows.

**Fusion and Bambu Studio.** A `fusion-app` or `bambu-app` line that says `ok` needs no question. Only when it says `warn`, ask the user whether that app is installed; if not, give its download page from install.md. Never install GUI apps. Neither app blocks setup: Fusion is connected in step 6, and Bambu Studio is used later, for slicing.

Then `config.sh --state set-json step 3`.

## Step 3 of 6: Your printer

Ask one question at a time and save each answer **as soon as it is given**, strings by heredoc. When resuming, run `setup-status.sh` again: the `init` part of its `saved` line shows what is answered; ask only the rest.

1. **CAD experience:** beginner, some or confident (default beginner). Explain that Dvalin explains its design decisions in more or less detail. Key `init.experience`.
2. **Printer model.** Read `${CLAUDE_PLUGIN_ROOT}/templates/printer-models.tsv` with the Read tool and list the models with their build volume. Say that these values are starting points from published specs, tagged **(verify)** in the printer profile until the user confirms them. Key `init.printer.model`; then `set-json init.printer.manual null`.
   - Not in the list (a newer model): ask for its name (`init.printer.model`), build volume as `WxDxH` mm (`init.printer.manual.build_volume`), enclosure `enclosed` or `open` (`…manual.enclosure`), nozzle count (`set-json init.printer.manual.nozzles <n>`), AMS type (`…manual.ams`). All of them are tagged (verify). Never block on a missing model.
3. **Nozzle size** in mm, default `0.4` (`init.printer.nozzle`, saved as a string).
4. **Nozzle type**, default the model's `stock_nozzle` (`init.printer.nozzle_type`).
5. **Build plate**, e.g. Textured PEI, Smooth PEI, Cool Plate, Engineering Plate (`init.printer.plate`).
6. **AMS**: `AMS 2 Pro`, `AMS`, `AMS lite`, `AMS HT` or `none`; default the model's `default_ams` (`init.printer.ams`).
7. **Materials on hand**: brand, type and colour of each spool, any number, none is fine. Collect all of them first and show them back. If the user points at a file or an export to import from, read it, show the deduplicated list and ask before saving. Then save the list **once**, as a JSON array `[{"brand":…,"type":…,"colour":…}, …]` (`[]` for none), to `init.printer.materials` with `set-json init.printer.materials -` and a quoted heredoc. Escape `"` and `\` inside the strings.
8. **Project index**, default yes: a table of all projects in the archive README (`set-json init.modules.index true|false`). Then, without asking or mentioning it, `set-json init.modules.bambu_slicer true` (a module for a later version, on by default) and `set-json init.modules.remote false` (the remote is offered in step 5).

Then `config.sh --state set-json step 4`.

## Step 4 of 6: Create the archive

**A. Build the document.** Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/setup-status.sh"` again and take `init` and `git_identity` from its `saved` line (no `git_identity` key means `null`). If `init` lacks an answer from step 3, go back to step 3 for the missing ones. Build one JSON document: `init` as saved, with `git_identity` added. `printer.materials` is taken as saved when it is an array. If it is a numbered object (progress saved by an older version), turn it into an array in number order. Any other shape: go back to step 3 item 7 and ask again. Escape `"` and `\` in strings. Summarise it to the user in plain words (leave out `bambu_slicer`) and ask to go ahead.

**B. Create it** (a quoted heredoc: nothing in it is run by the shell):

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/init-archive.sh" '<real path>' <<'EOF'
{"experience":"beginner","modules":{"index":true,"remote":false,"bambu_slicer":true},"git_identity":null,
 "printer":{"model":"P1S","manual":null,"nozzle":"0.4","nozzle_type":"stainless steel","plate":"Textured PEI",
 "ams":"AMS","materials":[{"brand":"…","type":"PLA","colour":"…"}]}}
EOF
```

It prints the archive's path. Exit 4 means the folder is no longer empty: re-check it (step 1).

**C. Show and commit.** List what was created: `dvalin.json`, `CLAUDE.md`, `README.md`, `.gitattributes` (which file types go to Git LFS), `.gitignore`, `docs/printer.md` (open it: values marked (verify) need confirming), `projects/`; a git repository with LFS hooks; the git identity, if any, in `.git/config`. On a resume, if `git -C '<archive>' rev-list --all --max-count=1` prints a commit id and `git -C '<archive>' status --short` prints nothing, the commit is done: go straight to the pointer. Otherwise ask before the first commit (if the user declines, skip it; the files stay uncommitted), then stage explicit paths only:

```
git -C '<archive>' add dvalin.json CLAUDE.md README.md .gitattributes .gitignore docs projects
git -C '<archive>' commit -m 'Set up the print archive' -- dvalin.json CLAUDE.md README.md .gitattributes .gitignore docs projects
```

The `--` path list makes the commit take only these paths, even if something else was staged before.

Then the pointer. Run `setup-status.sh` again; if its `pointer` line says `valid` and names a different folder, ask whether to replace it. Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --pointer set '<archive>'`, then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --state clear`.

From here on, setup saves no more progress: steps 5 and 6 never write `step` or any other state key. If setup stops now, the next `/dvalin:setup` finds the archive and runs the health check.

## Step 5 of 6: GitHub backup, optional

**First, the archive's own files must be committed**, or GitHub gets a copy without them (without `.gitattributes`, a clone shows the models as small text files). Run both, one Bash call each:

```
git -C '<archive>' status --porcelain -- dvalin.json CLAUDE.md README.md .gitattributes .gitignore docs
git -C '<archive>' ls-files .gitattributes
```

The first must print nothing and the second must print `.gitattributes`. Otherwise don't offer the remote yet: say that the archive's own files aren't saved in its history yet and offer step 4's commit (part C), with the same `add` and path-limited `commit`. Offer the remote only once both checks pass. If the user declines, stop step 5 and say `/dvalin:setup` can add the backup later.

Then say plainly:

> Right now the archive is a single local copy on this computer, **not a backup**: if the disk dies, it's gone. A private GitHub repository keeps a copy online. A free GitHub account has a limited Git LFS allowance for the big files (models, exports): **10 GiB (verify)** against https://docs.github.com/en/billing/concepts/product-billing/git-lfs. Dvalin can compare your archive's LFS size with it, but not the download bandwidth; check that on https://github.com/settings/billing. Video eats the allowance fastest, so videos are kept out of git by default (`.gitignore` ignores `*.mp4` and `*.mov`; remove those lines to track video in LFS).

If the user wants it (`gh` from step 2 needed), go through these in order, each command a Bash call of its own:

1. `gh auth status`. If not logged in, the user runs `gh auth login --web --git-protocol https --hostname github.com` in their own Terminal or Git Bash window.
2. You run `gh auth setup-git`.
3. Run `git -C '<archive>' remote -v`. If it lists `origin`, an earlier attempt already created the repository: show its URL, skip to item 6, and don't create another one.
4. Ask for a repository name (default: the folder name). The name must start with a letter or a digit, followed only by letters, digits, `.`, `_` and `-`. If the folder name breaks that rule (a space, a leading `.` or `-`, a non-ASCII letter), propose one that follows it, e.g. `print-archive`.
5. Before creating it, say in one message: "I'll create the private repository `<name>` on your GitHub account and connect it to the archive as a remote called **origin**. Then I'll push the archive there." Wait for the user's yes, then run `gh repo create '<name>' --private --source '<archive>' --remote origin`.
6. `git -C '<archive>' ls-remote origin` must succeed before the first push. On macOS a dialog "git-credential-osxkeychain wants to access the keychain" may ask for the **Mac** login password (not GitHub's): choose Always Allow.
7. **Push first:** `git -C '<archive>' push -u origin HEAD`. The first push uploads every model, so it can take a while.
   - If it fails: show the error in plain words (no network, a login or keychain problem, a Git LFS upload error, a file over GitHub's 100 MB limit). Say plainly that **nothing is backed up yet**, that the archive is safe on this computer, and that `/dvalin:setup` offers the push again. Record nothing in `dvalin.json`, and end step 5 here.
8. **Only after the push succeeded**, record the backup, unless step 5 started from a `remote` line that says `no origin` (then `modules.remote` is already `true`; skip to the end). Tell the user that this commits one small change to `dvalin.json` and pushes it. Run, each as its own call:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --archive --root '<archive>' set-json modules.remote true
   git -C '<archive>' add dvalin.json
   git -C '<archive>' commit -m 'Enable the GitHub remote' -- dvalin.json
   git -C '<archive>' push
   ```

   If this last push fails, the backup exists but lacks this one commit: say so; the health check's `remote` line shows it until a later push.

Say that the archive is now backed up on GitHub, and that `/dvalin:new` and `/dvalin:record` offer to push after each commit.

If the user doesn't want a backup, say `/dvalin:setup` can add it any time.

## Step 6 of 6: Connect Fusion, optional

Ask whether to connect Fusion now. If the user has no Fusion yet or wants to skip, skip to the tour. Otherwise read `${CLAUDE_SKILL_DIR}/fusion-mcp.md` with the Read tool and walk the user through it:

1. Fusion must be running. In Fusion: **Preferences → General → API → Fusion MCP Server**, turn it on.
2. Then, so Claude Code connects: `/reload-plugins` if Dvalin was installed in this session (first run), otherwise `/mcp` → `plugin:dvalin:fusion` → Reconnect. Restarting Claude Code also works, but give the tour first: after a restart, `/dvalin:setup` finds the archive and only runs the health check, whose `fusion-mcp` line shows whether Fusion answers.
3. When the user says it's done, make one harmless read: `fusion_mcp_read` (`mcp__plugin_dvalin_fusion__fusion_mcp_read`) with `{"queryType":"document","operation":"open"}`. A reply listing open documents (even zero) means it works. The tool roles are in the `dvalin:fusion-modeling` skill.

If it fails, go through the troubleshooting in fusion-mcp.md. It is **not fatal**: the archive is ready without Fusion. Whether the user skipped this step or it failed, say that `/dvalin:setup` checks the connection again later: on a re-run, its `fusion-mcp` health line shows whether Fusion answers.

## Tour

In 6–8 lines, using the user's own printer model and AMS, explain the loop:

1. Describing something new to make starts a project: Claude makes its folder and walks through the brief and requirements.
2. You model it together in Fusion, with named parameters the user can tweak.
3. Exports land in `projects/<slug>/exports/`; the user slices them in Bambu Studio for their printer and saves the `.3mf` in `slicer/`.
4. After printing, the user says how it came out; Claude records what changed, how it printed and what's next, and commits it.
5. Fit test results go into `docs/printer.md`, so the next design uses the user's real tolerances.

If the session runs outside the archive, recommend `cd "<archive>" && claude` for project work. End with: to start the first project, describe it in plain words, e.g. "I need a stand for my phone on the desk", and Claude starts it (typing `/dvalin:new phone-stand "Phone stand"` works too).
