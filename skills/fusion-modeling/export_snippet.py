"""Dvalin export snippet: the single way to export a project version from Fusion.

How to use: fill in CONFIG below, then send this whole file as the script of a
fusion_mcp_execute call with featureType "script" (not readOnly: it writes files).
It prints one JSON summary and changes nothing in the design. It does not save,
close or rename the document. Once Fusion is reached, the summary's "document" is the
name of the active Fusion document (null if none is open), so the caller can check that
the right design was exported.

What it does, in order:
  1. Checks CONFIG and the project folder. Nothing is written if anything is wrong.
  2. Refuses if any <slug>-vN.* or <slug>-vN-<part>.* already exists in cad/ or
     exports/, and reports the next free version instead (max existing N + 1).
  3. Looks up every named component and body in the active design.
  4. Exports STL per part (mesh refinement High) and STEP per part into exports/,
     and one <slug>-vN.f3d for the whole design into cad/.
  5. Checks that every file exists and is non-empty, and prints the summary.
Each export is tried on its own, so one failure is reported without hiding the rest.
"""

# ---------------------------------------------------------------- CONFIG -----
CONFIG = {
    # Absolute path of the project folder <archive>/projects/<slug>, with forward
    # slashes: "C:/Users/Anna/print archive/projects/desk-clip" or
    # "/Users/anna/print archive/projects/desk-clip". Never backslashes.
    "project_dir": "",
    # The project slug: lowercase kebab-case, the same as the folder name.
    "slug": "",
    # The version number N to write. The snippet refuses if N is taken.
    "version": 0,
    # What to export. Leave empty for a single-part version when the design has
    # exactly one body: <slug>-vN.stl from that body and <slug>-vN.step from the
    # root component. With more bodies the snippet refuses and lists them.
    # Otherwise one entry per printed part:
    #   "body":      name of the body to export as STL (required)
    #   "component": name of the part's own component, exported as STEP; also
    #                narrows the body search to that component. Required for a
    #                STEP unless the whole design holds exactly one body (then
    #                the root component is used); otherwise the snippet refuses
    #   "part":      part name for the file suffix (<slug>-vN-<part>.*), turned
    #                into kebab-case; required when there is more than one entry,
    #                leave out for a single-part version
    #   "step":      False to skip the STEP for this part on purpose
    # Example: [{"part": "lid", "body": "Lid", "component": "Lid"},
    #           {"part": "base", "body": "Base", "component": "Base"}]
    "parts": [],
}
# ------------------------------------------------------------------------------

import json
import os
import re
import traceback

SLUG_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")


def kebab(name):
    """Lowercase ASCII kebab-case of a Fusion name: 'Lid Body (v2)' -> 'lid-body-v2'."""
    return re.sub(r"[^a-z0-9]+", "-", str(name).lower()).strip("-")


def _say(summary):
    print(json.dumps(summary, indent=1))


def _versions(project_dir, slug):
    """{N: [relative paths]} for every <slug>-vN[-<part>].* in cad/ and exports/."""
    pat = re.compile(r"^" + re.escape(slug) + r"-v(\d+)(-[a-z0-9-]+)?\.[^.]", re.IGNORECASE)
    found = {}
    for sub in ("cad", "exports"):
        folder = os.path.join(project_dir, sub)
        if not os.path.isdir(folder):
            continue
        for name in sorted(os.listdir(folder)):
            m = pat.match(name)
            if m:
                found.setdefault(int(m.group(1)), []).append(sub + "/" + name)
    return found


def _plan(cfg):
    """Validate CONFIG. Returns (plan, errors); plan is a list of part dicts."""
    errors = []
    project_dir = str(cfg.get("project_dir") or "").rstrip("/")
    slug = cfg.get("slug") or ""
    version = cfg.get("version")
    parts = cfg.get("parts") or []
    if "\\" in project_dir:
        errors.append("project_dir must use forward slashes, not backslashes")
    if not os.path.isabs(project_dir):
        errors.append("project_dir must be an absolute path")
    elif not os.path.isdir(project_dir):
        errors.append("project_dir does not exist: " + project_dir)
    if not SLUG_RE.match(slug):
        errors.append("slug must be lowercase kebab-case: %r" % slug)
    elif os.path.basename(project_dir) != slug:
        errors.append("project_dir must end in the slug folder projects/" + slug)
    if not isinstance(version, int) or isinstance(version, bool) or version < 1:
        errors.append("version must be a whole number from 1: %r" % (version,))
    if not isinstance(parts, list):
        errors.append("parts must be a list")
        parts = []

    plan = []
    suffixes = set()
    components = set()
    for i, p in enumerate(parts):
        if not isinstance(p, dict) or not p.get("body"):
            errors.append("parts[%d] needs the name of a body" % i)
            continue
        raw = p.get("part")
        suffix = kebab(raw) if raw else ""
        if len(parts) > 1 and not suffix:
            errors.append("parts[%d] needs a part name (more than one part)" % i)
        if raw and not suffix:
            errors.append("parts[%d] part name %r gives an empty file name" % (i, raw))
        if suffix and suffix in suffixes:
            errors.append("part name %r is used twice" % suffix)
        suffixes.add(suffix)
        want_step = p.get("step", True) is not False
        comp = p.get("component") or ""
        if want_step and suffix and not comp:
            errors.append("part %r has no component: STEP per part needs each part in its own"
                          " component (move the body into one, or set \"step\": False)" % suffix)
        if want_step and comp:
            if comp in components:
                errors.append("component %r is used by two parts; each part needs its own" % comp)
            components.add(comp)
        plan.append({"suffix": suffix, "body": p.get("body") or "", "component": comp,
                     "step": want_step})
    if not parts:
        plan.append({"suffix": "", "body": "", "component": "", "step": True})
    return plan, errors


def _find_body(design, comp_name, body_name):
    """(body, error). Search one component, or every component when none is named."""
    if comp_name:
        comp = design.allComponents.itemByName(comp_name)
        if comp is None:
            return None, "no component named %r" % comp_name
        body = comp.bRepBodies.itemByName(body_name)
        if body is None:
            return None, "no body named %r in component %r" % (body_name, comp_name)
        return body, None
    hits = []
    for i in range(design.allComponents.count):
        b = design.allComponents.item(i).bRepBodies.itemByName(body_name)
        if b is not None:
            hits.append(b)
    if len(hits) != 1:
        return None, "%d bodies named %r; name the component too" % (len(hits), body_name)
    return hits[0], None


def run(_context: str):
    cfg = CONFIG
    summary = {"ok": False, "project_dir": cfg.get("project_dir"), "slug": cfg.get("slug"),
               "version": cfg.get("version"), "files": [], "errors": []}

    # 1. CONFIG and folder checks: nothing is written when any fails.
    plan, errors = _plan(cfg)
    if errors:
        summary["refused"] = "config"
        summary["errors"] = errors
        _say(summary)
        return
    project_dir = cfg["project_dir"].rstrip("/")
    slug, n = cfg["slug"], cfg["version"]

    # 2. Never overwrite: refuse when version N already has files.
    taken = _versions(project_dir, slug)
    if n in taken:
        summary["refused"] = "exists"
        summary["existing"] = taken[n]
        summary["next_free_version"] = max(taken) + 1
        summary["errors"] = ["version %d already has files; nothing was written" % n]
        _say(summary)
        return

    # 3. Resolve components and bodies in the active design.
    import adsk.core
    import adsk.fusion
    app = adsk.core.Application.get()
    doc = app.activeDocument
    summary["document"] = doc.name if doc is not None else None
    design = adsk.fusion.Design.cast(app.activeProduct)
    if design is None:
        summary["refused"] = "no-design"
        summary["errors"] = ["the active document is not a Fusion design"]
        _say(summary)
        return
    # Every body in the design, as (label, body). The root component stands in for a
    # part only when the design holds exactly one body, so a STEP or STL never
    # silently carries more than the named part.
    all_bodies = []
    for i in range(design.allComponents.count):
        c = design.allComponents.item(i)
        for j in range(c.bRepBodies.count):
            b = c.bRepBodies.item(j)
            all_bodies.append(("%s/%s" % (c.name, b.name), b))
    only_one = len(all_bodies) == 1
    listing = ", ".join(label for label, _ in all_bodies) or "none"
    jobs = []  # (kind, relative path, geometry)
    for p in plan:
        stem = "%s-v%d%s" % (slug, n, "-" + p["suffix"] if p["suffix"] else "")
        if p["component"]:
            comp = design.allComponents.itemByName(p["component"])
            if comp is None:
                errors.append("no component named %r" % p["component"])
                continue
        else:
            comp = design.rootComponent
        if p["body"]:
            stl_geom, err = _find_body(design, p["component"], p["body"])
            if err:
                errors.append(err)
                continue
        elif only_one:
            stl_geom = all_bodies[0][1]
        else:
            errors.append("the design has %d bodies (%s); list the parts to export in"
                          " CONFIG parts" % (len(all_bodies), listing))
            continue
        if p["step"] and not p["component"] and not only_one:
            errors.append("no component given for %s: a STEP of the whole design would hold"
                          " %d bodies (%s); name the part's own component, or set"
                          " \"step\": False" % (stem, len(all_bodies), listing))
            continue
        jobs.append(("stl", "exports/" + stem + ".stl", stl_geom))
        if p["step"]:
            jobs.append(("step", "exports/" + stem + ".step", comp))
    jobs.append(("f3d", "cad/%s-v%d.f3d" % (slug, n), None))
    if errors:
        summary["refused"] = "lookup"
        summary["errors"] = errors
        _say(summary)
        return

    # 4. Export, each file on its own, then 5. verify.
    for sub in ("cad", "exports"):
        os.makedirs(os.path.join(project_dir, sub), exist_ok=True)
    em = design.exportManager
    for kind, rel, geom in jobs:
        path = project_dir + "/" + rel
        try:
            if kind == "stl":
                opts = em.createSTLExportOptions(geom, path)
                opts.meshRefinement = adsk.fusion.MeshRefinementSettings.MeshRefinementHigh
            elif kind == "step":
                opts = em.createSTEPExportOptions(path, geom)
            else:
                opts = em.createFusionArchiveExportOptions(path)
            if em.execute(opts) is False:
                errors.append({"file": rel, "error": "exportManager.execute returned False"})
                continue
        except Exception:
            errors.append({"file": rel, "error": traceback.format_exc().strip().splitlines()[-1]})
            continue
        if not os.path.isfile(path):
            errors.append({"file": rel, "error": "file missing after export"})
        elif os.path.getsize(path) == 0:
            errors.append({"file": rel, "error": "file is empty after export"})
            summary["files"].append({"path": path, "bytes": 0})
        else:
            summary["files"].append({"path": path, "bytes": os.path.getsize(path)})

    summary["errors"] = errors
    summary["ok"] = not errors
    _say(summary)
