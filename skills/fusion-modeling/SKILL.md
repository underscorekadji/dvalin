---
name: fusion-modeling
description: Rules for building, inspecting and exporting 3D-print models in Autodesk Fusion through its MCP server in a Dvalin print archive. Use before any Fusion modelling, model inspection or STL/STEP/f3d export.
user-invocable: false
allowed-tools:
  - Read(/${CLAUDE_PLUGIN_ROOT}/**)
  - mcp__plugin_dvalin_fusion__fusion_mcp_read
---

# Modelling in Fusion

Fusion is the user's CAD. You drive it through the `fusion` MCP server, which the Dvalin plugin connects. Work in small, confirmed steps, and keep the design editable by the user: named parameters, named things, no surprises.

Before the first script of a session, read `${CLAUDE_SKILL_DIR}/pitfalls.md` with the Read tool. It has the units rule and the API traps.

## The tools, by role

Claude Code shows them as `mcp__plugin_dvalin_fusion__<tool>`. If a name has changed, pick the tool by its role.

| Role | Tool | Use |
|---|---|---|
| Read documents and docs | `fusion_mcp_read` | Open, recent or searched documents (`queryType: "document"`), projects, API documentation (`apiDocumentation`), a screenshot of the viewport, the active command. It does **not** return geometry. |
| Inspect the model | `fusion_mcp_execute` | `featureType: "script"` with `readOnly: true`: a Python script that prints components, bodies, user parameters, sizes. |
| Change the model | `fusion_mcp_execute` | `featureType: "script"` without `readOnly`: a normal script that changes the design. |
| Undo / redo | `fusion_mcp_update` | Roll back the last change script. |

This skill pre-approves only `fusion_mcp_read`. `fusion_mcp_execute` and `fusion_mcp_update` go through Claude Code's normal permissions: in manual mode Claude Code asks the user to approve each call; in auto mode its classifier decides. Before a change script, say in one line what it will do.

Every script defines `def run(_context: str)` and reports with `print()`. Don't catch exceptions inside `run`; let them propagate so the error comes back to you. The only exception is the export snippet below.

The `document` feature type of `fusion_mcp_execute` can save and close documents. Never save, close or rename a document unless the user asks for it.

## Check the record and the setup first

If the user said how the last version printed and `LOG.md` has no entry for it, start `dvalin:record` before you change the model.

Before you change an existing model, read Print settings in the project's `README.md` and the printer in `<archive>/docs/printer.md`. If the printer or nozzle differs, name both setups and ask which one the new version is for. If no printer is recorded, say so and ask the same. Do this even if Fusion can't be reached.

## Measured or guessed

Before you build or export a full part, look at the sizes of bought and mating parts that this change relies on (screw length, head, washer, nut, the device it holds). Each one is measured, from a datasheet for that exact part, or a guess. A standard size is a guess: real washers and screws differ from it.

- Ask only about sizes that Requirements in the project's `README.md` doesn't mark as measured or datasheet and that haven't fitted in an earlier print, all in one short message. Write the answers there with their source.
- Don't call a version ready to print while a guess is open. If the user can't or won't measure, say once what fails if the guess is wrong, mark it `(guess)` in Requirements, and go on. Then it is no longer open.
- If a joint or a fit has never been printed, and the whole part takes much longer to print than that spot, suggest a small test piece first: only that spot, a few minutes and grams. The user may skip it. A test piece gets its own version number and is exported as part `test`, so nobody takes it for the whole part.

Say this even if Fusion can't be reached.

## Check the connection first

Make one harmless call: `fusion_mcp_read` with `{"queryType":"document","operation":"open"}`. It lists the open documents.

If the call fails or the tools are missing, say so plainly and stop modelling. Never guess or describe geometry you couldn't read. Tell the user:

1. Fusion must be running, with **Preferences → General → API → Fusion MCP Server** turned on.
2. If Fusion was started after this Claude Code session, run `/mcp`, pick the `fusion` server (listed as `plugin:dvalin:fusion`) and choose Reconnect. A server that failed at session start stays failed until then.
3. If that doesn't help, `/dvalin:setup` re-runs the checks and has the troubleshooting steps.

## Inspect before you change

Before changing an existing design, run a `readOnly` script that prints what is there: components, their bodies, and the user parameters with their expressions. Values from the API are in cm and radians, so convert them before you quote them. Ask which design to work on if more than one document is open.

## Modelling rules

- **Confirm the approach first.** Describe the plan in a few lines (parts, main features, key dimensions, print orientation) and wait for the user's go-ahead before generating geometry.
- **Named user parameters** drive every dimension that matters (`wall_thickness`, `clip_gap`, `screw_d`), with units and a comment, so the user can tweak them in Change Parameters. Features reference parameter names through `createByString`, not hard-coded numbers.
- **Name everything meaningfully:** components, bodies and sketches (`Lid`, `Lid Body`, `Lid Profile`). Names are how the export snippet and the user find them.
- **One component per printed part.** A part that needs its own STEP needs its own component.
- **Ask for the real dimensions of mating parts.** Never guess a screw, a shaft, a board or a wall you can't measure; take tolerances from `dvalin:fdm-defaults`.
- **Never delete, overwrite or rename** the user's existing designs, components, bodies or parameters without explicit confirmation. When in doubt, add a new component or ask.
- **Small steps.** One feature or one parameter group per change script, then a quick `readOnly` check or a screenshot.

## Export after every meaningful change

Exports always go through the fixed snippet, never free-form export code:

1. Print the resolved archive path and the project folder you are exporting to.
2. Read `${CLAUDE_SKILL_DIR}/export_snippet.py` with the Read tool.
3. Fill in its `CONFIG` block:
   - `project_dir`: the absolute path of `<archive>/projects/<slug>`, with forward slashes (`C:/Users/…` or `/Users/…`);
   - `slug`;
   - `version`: the N of this version;
   - `parts`: empty for a single-part version whose design holds exactly one body, otherwise one entry per part (`part`, `body`, `component`). Give each part its own `component` for its STEP; only a design with exactly one body may leave it out. The snippet refuses rather than export more than the named part.
4. Send the whole file as the script of `fusion_mcp_execute` with `featureType: "script"` (not `readOnly`).
5. Read the JSON it prints. Its `document` is the name of the Fusion document that was active when the snippet ran (Fusion may add its own version to the name, e.g. `Clip v3`).
   - `"ok": true`: first compare `document` with the design you worked on. If it names a different design, the files of version N came from the wrong document: don't report success. Tell the user, ask before removing those files, and export again once the right design's tab is active in Fusion. If it matches, list the files and sizes for the user.
   - `"refused": "no-design"`: the active Fusion tab is not a design (a drawing, or no document open; `document` names it or is `null`). Nothing was written. Ask the user to switch to the design's tab, then send the same snippet again.
   - `"refused": "exists"`: version N already has files. Nothing was written. Tell the user, and ask whether to export as `next_free_version` instead. Never delete or rename the old files to make room.
   - `"refused": "config"` or `"lookup"`: fix the `CONFIG` (a name or a path) and try again.
   - errors after export: name each failed file. Ask before removing any partial files.

File names follow the archive conventions (see `dvalin:workflow`):

- single-part versions: `exports/<slug>-vN.stl` and `exports/<slug>-vN.step`;
- multi-part versions: `exports/<slug>-vN-<part>.stl` and `exports/<slug>-vN-<part>.step`;
- one `cad/<slug>-vN.f3d` per version.

After a successful export, write the setup this version was designed for into Print settings in the project's `README.md` with the Edit tool: `Nozzle`, `Layer height`, and `Printer` with the version (e.g. `A1 mini (v3)`; add the row if an older project has none). Write only values that the user or a file gave, and leave the rest empty. If a value there would change, show it and ask first. Tell the user which setup that is. `dvalin:record` commits the change later.

The next steps are the user's: slice in Bambu Studio and save the project as `slicer/<slug>-vN.3mf`, print, then say how it came out, so Claude records it with the `dvalin:record` skill.
