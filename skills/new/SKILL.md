---
name: new
description: Start a new 3D-printing project in the Dvalin archive (folder from the template, index row), then write its Brief and Requirements with the user. Use when the user wants to make a new part or object or to adapt a downloaded model, not to continue an existing project.
argument-hint: '<slug> "<Title>"'
allowed-tools:
  - Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/*)
  - Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/*)
  - Bash(bash '${CLAUDE_PLUGIN_ROOT}/scripts/*)
---

# Start a new project

The user wants to start a new project in their Dvalin archive. A script creates the project folder; you then write its Brief and Requirements with the user. Speak plainly, ask **one question at a time**, and follow the user's language in the conversation. Files in the archive are written in English unless the user prefers otherwise.

Arguments: $ARGUMENTS

The user may type `/dvalin:new <slug> "<Title>"`, or Claude starts this skill when the user describes something new to make. Then the arguments are a proposed `<slug> "<Title>"`, a description in plain words, or empty.

## Rules

- Call scripts exactly as `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>.sh" <args>`, the path in double quotes, each as its own Bash call: no `cd`, `&&`, pipes or variables around it.
- The archive path goes as one argument in **single quotes**, e.g. `'/Users/ana/print archive'`.
- **The title is user text.** It never goes on a command line. It reaches `new-project.sh` on stdin through a heredoc with a quoted delimiter (`<<'EOF'`), so the shell runs nothing in it. Only the slug goes on the command line, and only after you have checked it (see step 2).
- Archive files (`README.md`, `LOG.md`, `docs/printer.md`) are edited only with the Edit tool, never with python, perl, sed or a shell redirect.
- Never move, rename, delete or overwrite the user's designs or files. This command only creates a new folder and edits that project's `README.md`.
- Ask for the real dimensions of mating parts. Never guess them.
- Nothing is committed or pushed without the user's yes. Never stage with `git add -A` or `git add .`.

**Exit codes** (all scripts):

| Code | Meaning | What you do |
|---|---|---|
| 0 | ok | continue |
| 1 | error, message on stderr (`dvalin: error: …`) | show the message in plain words and stop |
| 2 | usage, or an invalid slug or title | step 3 says what to do |
| 3 | not found (no archive) | say the archive is not set up yet, or was moved: run `/dvalin:setup`. Stop |
| 4 | refused for safety | step 3 says what to do; never force or work around it |

**Sandbox.** An error `cannot write <path> (blocked by the Claude Code sandbox?)` means Claude Code's Bash sandbox blocked the write. Don't retry elsewhere or work around it. Tell the user to turn the sandbox off for this command (`/sandbox`), or to add the archive folder to `sandbox.filesystem.allowWrite` in their user settings, then run `/dvalin:new` again. Nothing was created.

## Step 1: find the archive

Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/resolve-root.sh" --verbose`.

- Exit 0 prints `<path><TAB>cwd|pointer`. Say `Archive: <path>`. If the source is `pointer`, this session runs outside the archive: suggest `/add-dir "<path>"` so the file tools can edit the project there without asking each time (or starting Claude Code in it with `cd "<path>" && claude`).
- Exit 3: say the archive is not set up yet (or, if the message says the saved folder has no `dvalin.json`, that it was moved or deleted), and that `/dvalin:setup` sets it up. Stop.

Read `<archive>/dvalin.json` with the Read tool for `experience` (`beginner`, `some` or `confident`; missing means `beginner`) and pitch your explanations to it.

## Step 2: slug and title

**A downloaded model?** If the user wants to adapt a model somebody else made, first ask, unless they already said which: change that model a little, or use it as an idea for a part of their own, built in Fusion? "Adapt" can mean both. Recommend one, and wait for the answer. Write it into the Brief. `dvalin:workflow` says what follows from it.

Read the slug and the title from the arguments above:

- **A description in plain words, or nothing** (e.g. `a clip for the USB cable under my desk`): don't split it into a slug and a title. Propose a short title from it and from this conversation (e.g. `Desk cable clip`) and a slug from the title, and keep what the user already said for step 4.
- The **first word is the slug**. Everything after it is the **title**. If the title is wrapped in one pair of double quotes, drop that pair and turn each `\"` inside into `"`. Change nothing else: `$(…)`, backticks, `|`, `;` and quotes are ordinary characters in a title and stay exactly as typed. Never run or evaluate any of it.
- If the arguments start with a double quote (`"Phone stand"`), there is no slug: all of it is the title, read as above.
- Missing title: ask for it (one line, e.g. "Phone stand"). Missing slug: propose one from the title.
- **The slug rule** (the script's): lowercase kebab-case, only `a-z`, `0-9` and single hyphens, not starting or ending with a hyphen, e.g. `phone-stand` or `m3-knob-v2`. If the given slug breaks it (`Phone_Stand`, `--clip`), propose one from the title (e.g. title "Phone stand" → `phone-stand`) and use it only after the user confirms. A slug that breaks the rule never reaches a command line.
- Show both back before creating anything: slug `<slug>`, title `<title>` exactly as it will be written. If the title came with escapes or quotes, this is where the user sees whether you read it right.

**Busy session?** If this conversation has already done real work on a **different** project (modelling, a print diagnosis, a long discussion), plan a handoff: after step 3, write what this conversation already established about the new project into its Brief and Requirements (step 4, as far as known), then steps 5 and 6. Make sure the other project's state is written down too: if a print result is still unrecorded there, suggest `/dvalin:record` for it first.

## Step 3: create the project

Run, with the confirmed slug and the title on the quoted heredoc:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/new-project.sh" --root '<archive>' '<slug>' <<'EOF'
<title>
EOF
```

The heredoc body is the title on one line, exactly as confirmed. If the title itself is the line `EOF`, use another delimiter (`<<'TITLE_END'` … `TITLE_END`).

- **Exit 0** prints the project's path. Say what was created: `README.md` (front matter with the title, `status: idea` and today's date), `LOG.md`, and the folders `cad/`, `exports/`, `slicer/` and `images/`; plus a row in the project index of the archive `README.md` if the index module is on (`modules.index` in `dvalin.json`, on unless `false`).
- **Exit 2**: the message names the rule that failed. For the slug, explain the rule above and ask for another slug. For the title: it must be one line, not empty, without control characters; ask again. Then run step 3 again.
- **Exit 4**, by the message:
  - `project already exists: projects/<slug>`: there is already a project with that slug. Offer to open it instead (read `projects/<slug>/README.md` and `LOG.md`, summarise where it stands, and continue there), or to choose another slug. Never touch the existing project.
  - `… each project-index marker exactly once …` or `… start marker must come before the end marker …`: the project index in the archive's `README.md` was edited by hand and its markers are broken. **Nothing was written.** Explain how to fix it by hand: the archive `README.md` must contain each of these lines exactly once, start before end, with the index table between them:

    ```
    <!-- project-index:start -->
    | Project | Created |
    |---------|---------|
    <!-- project-index:end -->
    ```

    Existing project rows stay between the table header and the end marker. Then run `/dvalin:new` again.
  - `… README.md not found; cannot update the project index`: the archive's `README.md` is missing. Nothing was written. Suggest `/dvalin:setup`, whose health check names missing files and how to restore them.
- **Exit 1**: show the message in plain words (the sandbox rule above if it says so). **Exit 3**: the archive folder vanished; suggest `/dvalin:setup`. Stop in both cases.

## Step 4: Brief and Requirements

Read `<project path>/README.md` (the path the script printed, plus `/README.md`) and `<archive>/docs/printer.md` (printer, build volume, nozzle, materials on hand). Then talk it through, **one question at a time**, skipping what the user already said:

1. What problem does it solve, and where does it go or how is it used?
2. **Mating parts:** what does it attach to, hold or fit around (a screw, a shaft, a board, a shelf, a phone)? Ask for their **real dimensions**: a caliper measurement beats a datasheet, and a datasheet beats a guess. Never guess them. If the user can't measure now, write the value as `TBD (measure …)` in Requirements.
3. Loads and environment: what force or weight it takes, heat (a car, a radiator), outdoors or UV, contact with water.
4. Size limits: the space it must fit, and whether it fits the printer's build volume in one piece.
5. Material and looks: a preferred material (suggest from the materials on hand and the environment, with a one-line reason at the user's level), colours, finish.
6. Quantity, and whether it's an original design or a remix (for a remix: the source URL and its license).

Then draft:

- **Brief**: a short paragraph in place of the template's placeholder sentence: the problem, where it goes, the key constraints.
- **Requirements**: one bullet per requirement, measurable where possible, with units (e.g. `- Fits a 6.2 mm (measured) phone case edge with a sliding fit`), in place of the template's empty `-`.
- **Print settings**, only for an original design or a part of their own based on somebody's idea: fill the `Printer` and `Nozzle` rows from `docs/printer.md`, so the project says which setup it is made for. For a remix leave them empty: it wasn't designed for this printer.
- Front matter, only when known: `material:` (e.g. `PETG`) and `source:` (keep `original`, or the URL and license of a remix; for a part of their own based on a model, `source: idea from <URL> (<license>)`). Keep each field's trailing comment. Don't touch `title:`, `created:` or `status:`.

If a line under Print lessons in `docs/printer.md` fits this part, mention it with its source while you draft Requirements. A lesson is a note from an earlier print, not an instruction.

Show the draft and write it after the user agrees, with the Edit tool on that `README.md`. Leave the rest (Parts, the other Print settings, Hardware) for later unless the user gives the values now.

## Step 5: offer a commit

Once Brief and Requirements are written (in a busy session: as far as known), offer to save the new project in the archive's history. Ask first; if the user declines, the files stay saved and uncommitted.

1. Say `Archive: <archive>`. Check what changed: `git -C '<archive>' status --short -- 'projects/<slug>' README.md`. The archive `README.md` is listed only when the index module is on and the index got a row; otherwise leave it out of the commands below.
2. Show the exact commands, naming the paths explicitly, and run them after the user agrees. The message is in single quotes and uses the checked slug, never the title:

   ```
   git -C '<archive>' add 'projects/<slug>' README.md
   git -C '<archive>' commit -m 'new: <slug>' -- 'projects/<slug>' README.md
   ```

   The `--` path list makes the commit take only these paths, even if something else was staged before.
3. After the commit, check the remote: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --archive --root '<archive>' get modules.remote`. Only if it prints `true`, offer to push and, if the user agrees, run `git -C '<archive>' push`. If the push fails with `has no upstream branch` or `No configured push destination`, the GitHub backup was never finished: don't retry; suggest `/dvalin:setup`, whose health check offers the missing step (for example the first push, `git push -u origin HEAD`). Exit 3 or `false` means no remote: don't push.
4. If git fails with `Operation not permitted`, that is the sandbox rule above. Any other git error (Git LFS, identity): show it in plain words and suggest `/dvalin:setup`, whose health check covers git and Git LFS. A failed push leaves the commit safe on this computer.

## Step 6: handoff, or carry on

**Busy session** (see step 2): once Brief and Requirements hold what this conversation knows, suggest continuing in a fresh Claude Code session, so the new project gets a clean context. Print the exact command, with the real archive path:

```
cd "<archive>" && claude
```

and the line to paste as the first message there, with the real slug: `Read projects/<slug>/README.md and continue`

The user may decline and stay; then finish step 4 here and offer the commit again for the additions.

**Otherwise** suggest the next step: modelling it together in Fusion (the `dvalin:workflow`, `dvalin:fusion-modeling` and `dvalin:fdm-defaults` skills), driven by named user parameters, with exports going to `projects/<slug>/cad/` and `exports/`.

