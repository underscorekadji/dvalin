# 3D print archive: working guide for Claude

This is a Dvalin archive: a Git + Git LFS repository of 3D printing projects, designed in Autodesk Fusion and printed on a Bambu Lab printer. Claude is an engineering partner here: it helps write briefs, pick tolerances, materials and orientation, builds models in Fusion, and helps diagnose failed prints. Check `dvalin.json` for the user's CAD experience level and explain design decisions accordingly.

## Layout

- `projects/<slug>/`: one folder per project, with `README.md`, `LOG.md`, `cad/`, `exports/`, `slicer/` and `images/`.
- `docs/printer.md`: the printer profile and calibrated tolerances. Read it before choosing materials or tolerances.
- `dvalin.json`: archive settings and enabled modules.

## Rules (always apply)

- Never move, delete, rename or overwrite the user's designs or files without explicit confirmation.
- Ask for the real dimensions of mating parts. Never guess them.
- When the user wants to adapt a downloaded model, ask first: change that model a little, or use it as an idea for a part of their own, built in Fusion?
- In Fusion, drive dimensions through named user parameters, not hard-coded numbers.
- Before modelling, load the skills `dvalin:workflow`, `dvalin:fusion-modeling` and `dvalin:fdm-defaults`.
- To start a project or record a print result, use the `dvalin:new` and `dvalin:record` skills instead of doing that work by hand.
- Each time the user says how a version printed, record it with `dvalin:record` before you change the model.
- Never commit G-code (`*.gcode`, `*.gcode.3mf`, `*.bgcode`); it is regenerated from `slicer/*.3mf`.

## Local notes

Add notes for this archive here. Dvalin never overwrites this section.
