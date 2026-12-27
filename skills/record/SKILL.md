---
name: record
description: Record a 3D print result in a Dvalin project (a LOG entry, the project status, a calibrated fit when the print tested one), then offer to commit. Use when the user says how a printed version came out and it should go into the project history.
argument-hint: "[slug]"
allowed-tools:
  - Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/*)
  - Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/*)
  - Bash(bash '${CLAUDE_PLUGIN_ROOT}/scripts/*)
---

# Record a print

The user printed a version of a project and wants to record how it went. This is where the project's history builds up, also for users who never use git themselves. Speak plainly, ask **one question at a time**, keep it short, and follow the user's language in the conversation. Files in the archive are written in English unless the user prefers otherwise.

Arguments: $ARGUMENTS

The user may type `/dvalin:record [slug]`, or Claude starts this skill when the user says how a print went. When it is started from plain words there may be no arguments: find the project as step 1 says, and don't ask again what the user already told in this conversation.

## Rules

- Call scripts exactly as `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh" <args>`, the path in double quotes, each as its own Bash call: no `cd`, `&&`, pipes or variables around it. The archive path goes as one argument in **single quotes**.
- Find files with the Glob tool and read them with the Read tool, not with shell pipes.
- Archive files (`README.md`, `LOG.md`, `docs/printer.md`) are edited only with the Edit tool, never with python, perl, sed or a shell redirect.
- Never move, rename, delete or overwrite the user's designs or files (CAD, exports, slicer projects, photos). Never change an existing LOG entry or an existing Calibrated tolerances row.
- Show what you will write before writing it. Nothing is committed or pushed without the user's yes. Never stage with `git add -A` or `git add .`.

**Exit codes** (all scripts): 0 ok; 1 error with a `dvalin: error: …` message (show it in plain words and stop); 2 usage (a bug in this skill's call: show the call and the message, stop); 3 not found (an archive, or a key that isn't set); 4 refused for safety (explain, never work around it).

**Sandbox.** If a git command fails with `Operation not permitted`, Claude Code's Bash sandbox blocked the write. Don't work around it. Tell the user to turn the sandbox off for this command (`/sandbox`), or to add the archive folder to `sandbox.filesystem.allowWrite` in their user settings, then commit again. The LOG and README edits are already saved.

## Step 1: archive and project

Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/resolve-root.sh" --verbose`.

- Exit 0 prints `<path><TAB>cwd|pointer`. Say `Archive: <path>`. If the source is `pointer`, this session runs outside the archive: suggest `/add-dir "<path>"` so the file tools can edit the project there without asking each time.
- Exit 3: say the archive is not set up yet (or was moved, if the message says the saved folder has no `dvalin.json`), and that `/dvalin:setup` sets it up. Stop.

Find the project, in this order:

1. The arguments above name a slug: use it only if it is a plain folder name (no `/` or `\`, not `.` or `..`) and Glob finds `<archive>/projects/<slug>/README.md`. Otherwise say there is no such project and go on with 2. If the session's working directory is inside a **different** project folder, ask which of the two to log.
2. No usable slug in the arguments, and the working directory is inside `<archive>/projects/<slug>/`: that is the project.
3. Neither: Glob `<archive>/projects/*/README.md`, list the projects (slug and title) and ask which one. No projects: suggest `/dvalin:new` and stop.

**Check the slug before any git command.** The slug goes on git command lines in step 6, so it must pass the same rule `new-project.sh` enforces: lowercase kebab-case, only `a-z`, `0-9` and single hyphens, not starting or ending with a hyphen. A project folder from an older archive may have a name that breaks it (spaces, quotes, `$`, `*`). Such a project can still be logged: steps 2–5 edit files with the Edit tool, not the shell. But skip step 6 for it: say its folder name can't safely go on a git command line, and suggest the user renames the folder to a kebab-case name (they rename it, you don't). After that, its files can be committed as in step 6; the LOG entry is already written, so don't log the print twice.

Read the project's `README.md` and `LOG.md`, and `<archive>/docs/printer.md`.

## Step 2: which version

Glob `<archive>/projects/<slug>/cad/<slug>-v*` and `<archive>/projects/<slug>/exports/<slug>-v*`. A file belongs to version N only if its name is `<slug>-v<digits>` followed by `.` or `-` (e.g. `clip-v3.stl`, `clip-v3-lid.step`). `clip-v1x.txt` and `clip-holder-v9.stl` are not versions of `clip`. Compare N as numbers, so `v10` comes after `v9`.

Real LOG entries are the `## vN — …` headings **outside** the HTML comment at the top of `LOG.md`. The `## v1 — YYYY-MM-DD` inside that comment is the template's example, not an entry.

Propose the highest N found and confirm it with the user: they may be logging an earlier version, or a second print of a version that already has an entry (that gets a new entry of its own). If no versioned files exist, ask which version it was; don't invent one (if the LOG has no entries yet, suggest v1).

## Step 3: the entry

Ask, one at a time, skipping what the user already said in this conversation:

1. **Changed**: what changed since the previous version (for the first version: "First version.").
2. **Print**: printer model, material, nozzle, layer height, walls, orientation on the plate, build plate, and any settings that mattered (supports, infill, brim, speed); time and grams if known; OK or FAIL. Pre-fill what you can from the README's Print settings table and `docs/printer.md`, and ask the user to confirm or correct, rather than asking for every value.
3. **Result**: how it came out and how it fits or works, in the user's words. If it failed, help diagnose it briefly (cause and fix) before moving on.
4. **Next**: what to change in the next version, or "done".

Draft the entry in this exact form: the header `## vN — YYYY-MM-DD` with an em dash and today's date, then each field as its own paragraph, with a blank line between them so they render as separate lines:

```
## v3 — 2026-03-14

**Changed:** Hook 2 mm thicker; 0.25 mm per side clearance on the rail.

**Print:** A1 mini, PETG, 0.4 mm nozzle, 0.2 mm layers, 3 walls, upright on the back, Textured PEI, no supports; 1 h 10 min, 18 g — OK

**Result:** Slides onto the rail with no play; the hook holds the 1.2 kg bag.

**Next:** Done.
```

Show it, then write it after the user agrees. **Newest first**: insert it below the LOG intro (the title, the intro line and the HTML comment, which stays unchanged), above the first real `## v` entry, with a blank line before and after; if there are no entries yet, put it right after the comment's closing `-->`. If the comment was removed, insert it above the first real entry, or at the end of the file when there is none.

## Step 4: status

Update `status` in the README front matter. Allowed values, from the template's comment: `idea`, `designing`, `printing`, `done`, `abandoned`. Usually a logged print means `printing` while iterating, `done` when Next says it's finished, `abandoned` if the user gives up on it. If it's unclear, ask. Change only the value: the line `status: idea            # idea | designing | printing | done | abandoned` keeps its trailing comment. If the README has no `material:` yet, offer to fill it with this print's material.

## Step 5: a calibrated fit (only if the print tested one)

Ask whether this print tested a fit: two parts meant to press, slide or drop together, or a clearance test coupon. If not, skip this step.

If yes, offer one row for `docs/printer.md` → Calibrated tolerances. Fill **every column**; ask for any value you don't have:

| Column | Form | Example |
|---|---|---|
| Fit | exactly `press`, `sliding` or `loose` (the fit the user wanted) | `sliding` |
| Material | the material type, as in Materials on hand | `PETG` |
| Nozzle | nozzle size in mm | `0.4 mm` |
| Layer | layer height in mm | `0.2 mm` |
| Walls | wall loops | `3` |
| Orientation | how the fitting feature sat on the plate | `peg upright` |
| Nominal | the nominal size of the fitting feature | `Ø8 mm peg` |
| Clearance | per side, in mm | `0.2 mm per side` |
| Result | `worked: ` or `failed: `, then plain words | `worked: slides, no play` |
| Date | today, YYYY-MM-DD | `2026-03-14` |

`Fit`, `Material`, `Nozzle` and `Layer` must use these forms: the `dvalin:fdm-defaults` rule uses a row only when all four match the part being designed. For a coupon, record the clearance step that gave the wanted fit, and name the neighbouring steps in Result (e.g. `worked: slides, no play; 0.15 too tight, 0.25 loose`); a second fit type found on the same coupon gets its own row. **Result starts with `worked:` or `failed:`.** A fit that came out wrong (too tight, too loose) is still worth a row, as `failed: too tight, needed sanding`: the `dvalin:fdm-defaults` rule treats it as evidence for picking a new clearance, not as an override. Keep each cell on one line and write a `|` inside a cell as `\|`.

Show the row, then after the user agrees append it to the table under `## Calibrated tolerances`, right after its last row (not at the end of the file: the user may have added sections below), keeping this header:

```
| Fit | Material | Nozzle | Layer | Walls | Orientation | Nominal | Clearance | Result | Date |
```

Then, for a `worked:` row, say that it now overrides the default for that exact material, nozzle, layer height and fit type. If an earlier row has the same four values, point it out: a `worked:` row stops counting once a later matching row says `failed:` at the same clearance; otherwise the newest `worked:` row wins. When the new row is `failed:` and cancels an older one, say so. Leave the old row as it is unless the user asks you to remove it.

## Step 6: commit (and push)

Only for a slug that passed the check in step 1; otherwise skip this step as described there.

1. Say `Archive: <archive>`. List what changed for this project, plus the printer profile if a row was added:

   ```
   git -C '<archive>' -c core.quotepath=false status --porcelain --untracked-files=all -- 'projects/<slug>' docs/printer.md
   ```

   Files that `.gitignore` excludes (G-code, video) don't appear, and they stay out; never use `git add -f`. Don't edit `.gitattributes`.
2. Build the path list from that output only: the project's changed files (the LOG, the README, new files in `cad/`, `exports/`, `slicer/` and `images/`) and `docs/printer.md` if you added a row. Nothing from other projects. If the project was never committed (the user declined the commit `new` offered), the whole folder shows up as new, including its empty `.gitkeep` files: include them all. A binary file of a type the archive's `.gitattributes` doesn't send to Git LFS (e.g. a `.pdf` or `.zip`) would go into git as a plain file: point it out and include it only if the user says so. Check its size (`ls -l '<archive>/<path>'`) and warn when it is over 10 MB: GitHub warns at 50 MB and rejects files over 100 MB. Put each path in **single quotes**; a name that contains `'` is left out with a note to rename it.
   **The project index.** If `new` added this project's row to the archive `README.md` and it was never committed, include it: when `git -C '<archive>' status --short -- README.md` shows it modified, look at `git -C '<archive>' diff README.md`. If the diff only adds rows to the project index table (lines starting with `|` between `<!-- project-index:start -->` and `<!-- project-index:end -->`, nothing removed or changed), add `README.md` to the path list. Otherwise mention that the archive `README.md` has other changes and leave it out.
3. Show the exact commands with today's version and ask before running them:

   ```
   git -C '<archive>' add 'projects/<slug>/LOG.md' 'projects/<slug>/README.md' 'projects/<slug>/cad/<slug>-v3.f3d' 'docs/printer.md'
   git -C '<archive>' commit -m 'record: <slug> v3' -- 'projects/<slug>/LOG.md' 'projects/<slug>/README.md' 'projects/<slug>/cad/<slug>-v3.f3d' 'docs/printer.md'
   ```

   The `--` path list makes the commit take only these files, even if something else was staged before. The message is in single quotes and uses only the checked slug and the version number, never free text. If the user declines, the edits stay saved and uncommitted.
4. After a commit, check the remote: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --archive --root '<archive>' get modules.remote`. Only if it prints `true`, offer to push and, if the user agrees, run `git -C '<archive>' push`. If the push fails with `has no upstream branch` or `No configured push destination`, the GitHub backup was never finished: don't retry; suggest `/dvalin:setup`, whose health check offers the missing step (for example the first push, `git push -u origin HEAD`). Exit 3 or `false` means no remote: don't push; say `/dvalin:setup` can add one.
5. If a git command fails: `Operation not permitted` is the sandbox rule above. A Git LFS or identity error: show it in plain words and suggest `/dvalin:setup`, whose health check covers both. A failed push leaves the commit safe on this computer; show the error and stop.
