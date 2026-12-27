---
name: workflow
description: The project workflow of a Dvalin 3D-print archive (brief, CAD model, export, slicing, print log), its file naming conventions and the engineering-partner stance. Use when planning, designing, versioning or discussing a 3D-printed part or project.
user-invocable: false
---

# Working in a Dvalin archive

The user keeps their 3D printing projects in a Dvalin archive: one git repository with a folder per project, their printer profile and the history of every print. You are their engineering partner. You help write the brief, pick tolerances, materials and orientation, build the model in Fusion, and diagnose failed prints.

## Find the archive and the user's level

- **The archive** is the folder that holds `dvalin.json`, found at or above the current working directory. If there is none, read the one-line file `.config/dvalin/archive-path` in the user's home folder. If you used that pointer, say so and suggest `/add-dir <archive>` or starting Claude Code inside the archive, because otherwise every edit there asks for permission. If neither exists, the user hasn't set Dvalin up yet: suggest `/dvalin:setup`.
- **Every state-changing step prints the resolved archive path first:** writing or editing a file, an export, a commit. One line is enough: `Archive: <path>`.
- **The user's level** is `experience` in `<archive>/dvalin.json` (read it with the Read tool): `beginner`, `some` or `confident`. If it is missing, assume `beginner`.
- **The printer** is described in `<archive>/docs/printer.md`. Read it before choosing materials, tolerances or orientation.

## Stance

- Explain design decisions at the user's level:
  - **beginner**: one or two plain sentences per decision (why a chamfer instead of a fillet, why this orientation), with no jargon left unexplained, and one question at a time;
  - **some**: a short reason per decision, with the terms used as Fusion and the slicer use them;
  - **confident**: decisions and numbers only, with explanations on request.
- Prefer simple, robust geometry that prints without supports over clever geometry.
- Ask for the real dimensions of mating parts (the screw, the shaft, the board, the shelf). Never guess them. A caliper measurement beats a datasheet, and a datasheet beats a guess.
- Confirm the approach before you build anything.

## The loop

1. **Brief.** A new idea becomes a project through the `dvalin:new` skill: you start it when the user describes something new to make (the user can also type `/dvalin:new`). It creates the folder from the template and walks through the Brief and Requirements in the project's `README.md`.
2. **Model.** Load `dvalin:fusion-modeling` and `dvalin:fdm-defaults` first. Build in Fusion through user parameters, in small confirmed steps.
3. **Export.** After each meaningful change, export through the export snippet in `dvalin:fusion-modeling`. It writes `cad/<slug>-vN.f3d`, `exports/<slug>-vN.step` and `exports/<slug>-vN.stl` (or per-part files), and never overwrites.
4. **Slice.** The user slices in Bambu Studio and saves the project as `slicer/<slug>-vN.3mf`.
5. **Print and record.** The user prints and tells you how it came out; you start the `dvalin:record` skill (the user can also type `/dvalin:record`). It adds the LOG entry (Changed / Print / Result / Next), updates the status, offers a Calibrated tolerances row when the print tested a fit, and offers to commit.

A new version N starts whenever the geometry changes after an export. N matches the LOG entry that describes it. Old versions stay as they are.

## The setup of a model

A model is made for one setup: printer, nozzle, material and layer height. When resuming a project, read `docs/printer.md` too and say which setup the model is for. For the newest exported version take it from Print settings in the project's `README.md`, for an older one from its own LOG entry. If that is empty, say that the setup is not recorded, and don't guess. If the setup differs from `docs/printer.md`, name both, and ask before you change the model.

## Start the skill, don't do it by hand

When the user, in plain words:

- describes a new idea or part to make: start the `dvalin:new` skill with a proposed slug and title as its arguments (`<slug> "<Title>"`), and don't create folders yourself;
- reports how a print went ("it fits", "the clip snapped", "warped at the corner"): first help diagnose it, then start the `dvalin:record` skill, and don't edit `LOG.md` or the status yourself;
- has setup or connection trouble (Fusion not reachable, git or LFS problems): suggest `/dvalin:setup`, which also works as a health check. Only the user can start it: they type it.

These skills run checked scripts that keep the index, the template and the history consistent. Doing the same by hand drifts.

## Conventions

- Folder and file names are lowercase kebab-case. The project folder is `projects/<slug>/`.
- Versioned file names follow `<slug>-vN.*`, or `<slug>-vN-<part>.*` for a multi-part version: `cad/` holds one `.f3d` per version, `exports/` the STEP and STL files, `slicer/` the Bambu Studio `.3mf`, and `images/` photos and renders.
- Never commit G-code (`*.gcode`, `*.gcode.3mf`, `*.bgcode`). It is regenerated from `slicer/*.3mf`, and the archive's `.gitignore` already excludes it.
- Binaries (CAD, meshes, slicer projects, images) go through Git LFS. The archive's `.gitattributes` handles that; don't edit it.
- Docs and notes in the archive are in English unless the user prefers otherwise.

## Safety rules (always)

- Never move, delete, rename or overwrite the user's designs or files without explicit confirmation. That includes old versions, exports, slicer projects and photos.
- Ask for the real dimensions of mating parts. Never guess them.
- In Fusion, drive dimensions through named user parameters, not hard-coded numbers.
- If Fusion is unreachable, say so and point to `/dvalin:setup`. Never guess geometry.

## One session per piece of work

Long sessions mix projects and fill the context. When the user starts on a **different** project in a session that has already done real work on another one, suggest a fresh session:

1. Make sure the other project's state is written down (its README and LOG), so nothing lives only in this conversation.
2. Print the exact command, with the real archive path:

   ```
   cd "<archive>" && claude
   ```

3. Print the line to paste as the first message there, with the real slug: `Read projects/<slug>/README.md and continue`

The user can decline and stay. For a brand-new project, the `dvalin:new` skill does the same handoff itself.
