# Fusion API pitfalls

Reference for `dvalin:fusion-modeling`. Read it before the first script of a session. Each item was learned the hard way in real modelling sessions.

## Script shape

- Every script defines `def run(_context: str)`. Fusion calls it and returns what it prints, so report results with `print()`. Returning a value is not enough.
- Get the design like this:

  ```python
  import adsk.core, adsk.fusion

  def run(_context: str):
      app = adsk.core.Application.get()
      design = adsk.fusion.Design.cast(app.activeProduct)
      root = design.rootComponent
      print(root.name)
  ```

- Don't wrap the body of `run` in `try`/`except`. Fusion's own guidance is to let exceptions propagate, so the error and its line come back to you. A swallowed exception looks like success. The export snippet is the one exception: it catches per file so that one failed export doesn't hide the others, and it reports every failure.
- Inspection runs with `readOnly: true`. Fusion enforces it (a write fails), and a read-only script runs even while a command dialog is open in Fusion. Every change is a normal script without `readOnly`.
- Keep each change script small: one feature or one parameter group per call. A failure then points at one step, and an undo with `fusion_mcp_update` is easy to reason about (check what it rolled back with a `readOnly` script).
- Never save, close or rename a document unless the user asks. Exporting an `.f3d` copy with the export snippet is not a save.

## Units

- Fusion works internally in **centimetres and radians**, whatever the document's display units are.
- `adsk.core.ValueInput.createByReal(x)` takes cm (lengths) or radians (angles). `createByReal(5)` is 50 mm, not 5 mm.
- `adsk.core.ValueInput.createByString("5 mm")` uses expression units, exactly as typed in the Fusion UI. Prefer strings with explicit units, or the name of a user parameter (`createByString("wall_thickness")`), so the feature stays linked to the parameter.
- Values read back from the API (`parameter.value`, point coordinates, bounding boxes, measurements) are in cm and radians. Convert before you report them: multiply lengths by 10 for mm, convert radians to degrees.
- When you create a user parameter, give it units: `design.userParameters.add("wall_thickness", adsk.core.ValueInput.createByString("1.6 mm"), "mm", "Outer wall")`.

## Parameters and features

- Angle parameters need the `deg` unit (`"deg"` as the unit, `"30 deg"` as the expression). Without it the feature that uses the parameter fails or gets the wrong angle.
- An extrude can't have a distance of 0. A parameter that drives an extrude therefore can't be set to 0 to "turn the feature off". Suppress the feature, or model the optional part as its own body or feature that the user can delete.
- Name user parameters in `snake_case` with their meaning (`wall_thickness`, `clip_gap`, `screw_d`). Add a comment to each so the user can find it in Change Parameters.

## Components and assembly context

- `MoveFeatureInput.defineAsRotate` and `measureManager.measureMinimumDistance` inside a sub-component need assembly-context proxies. Call `entity.createForAssemblyContext(occurrence)` for **every** entity you pass (the bodies, the axis, the faces), not only the first. A mix of native and proxy entities fails or measures the wrong thing.
- STEP export works per component (`createSTEPExportOptions(path, occurrence.component)`), and the STEP is written in the component's own origin. A part that needs its own STEP needs its own component.
- `design.allComponents.itemByName(name)` and `component.bRepBodies.itemByName(name)` find things by name. That is why meaningful names on components and bodies matter.

## Documents and files

- To open a local `.f3d` that was never saved to the cloud, import it into a new document with `importManager.createFusionArchiveImportOptions(path)`. Ask the user before you do this, and never import into the user's open design.
- Exports go through the export snippet only (`export_snippet.py`): STL per body with mesh refinement High (`createSTLExportOptions(body, path)` plus `MeshRefinementSettings.MeshRefinementHigh`), STEP per component, and one `.f3d` per version (`createFusionArchiveExportOptions(path)`).

## Hardware

- Screw length: for button-head and socket-cap screws the stated length is measured **under the head**. For countersunk screws the length **includes the head**. Model the hole depth and the counterbore or countersink to match.

## Connection

- The server address is `127.0.0.1:27182`. `localhost` gets `403 Invalid Host header`.
- If port 27182 was busy when Fusion started, Fusion quietly binds another port and the connection fails. Free the port and restart Fusion.
- If the server was unreachable when the Claude Code session started (Fusion not yet running, or the MCP Server preference off), it stays failed for the rest of the session even after Fusion comes up. The user reconnects it with `/mcp`, choosing the `fusion` server (listed as `plugin:dvalin:fusion`) and Reconnect.
