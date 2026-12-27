#!/usr/bin/env bash
# Builds a small print archive in the current (empty) folder. Refuses to touch an existing one.
set -eu
[ ! -e dvalin.json ] || { echo "dvalin.json already exists here" >&2; exit 1; }
mkdir -p docs projects/desk-clip/cad projects/desk-clip/exports
for v in v1; do : > "projects/desk-clip/cad/desk-clip-$v.f3d"; done

cat > docs/printer.md <<'MD'
# Printer profile

## Bambu Lab A1 mini

| Spec | Value |
|------|-------|
| Build volume (mm) | 180 x 180 x 180 |
| Enclosure | no |
| Nozzle in use | 0.4 mm, stainless steel |
| Build plate | Textured PEI |

## AMS

- Fitted: no

## Materials on hand

| Brand | Type | Colour | Notes |
|-------|------|--------|-------|
| Bambu Lab | PETG | black | |

## Calibrated tolerances

Values not listed here fall back to the defaults in the `dvalin:fdm-defaults` skill. Add one row per test-print result.

| Fit | Material | Nozzle | Layer | Walls | Orientation | Nominal | Clearance | Result | Date |
|-----|----------|--------|-------|-------|-------------|---------|-----------|--------|------|
| sliding | PETG | 0.4 mm | 0.2 mm | 3 | peg upright | Ø8 mm peg | 0.25 mm per side | worked: slides, no play | 2026-03-14 |

## Print lessons

What earlier prints taught, one line each, at most 20. `/dvalin:record` offers new ones.

- PETG pegs: rattled in the hole. Use 0.1 mm clearance. (desk-clip v1, A1 mini 0.4 mm, 2026-03-10)
MD

cat > projects/desk-clip/README.md <<'MD'
---
title: "Desk clip"
status: printing        # idea | designing | printing | done | abandoned
tags: []
created: 2026-03-01
material: PETG          # e.g. PLA, PETG, ASA, TPU
fusion:                 # design name/path in Fusion Cloud
source: original        # or URL + license if remix
---

# Desk clip

## Brief

A clip that holds a cable at the edge of a desk. It has a hook that bends a little when the cable goes in.

## Requirements

- Fits a 25 mm desk edge.
- Holds one 6 mm cable.

## Print settings

| Setting | Value |
|---------|-------|
| Plate | Textured PEI |
| Nozzle | 0.4 mm |
| Layer height | 0.2 mm |
| Walls / top / bottom | 3 / 5 / 4 |
| Infill | 20% |
| Supports | none |
| Brim | none |
MD

cat > projects/desk-clip/LOG.md <<'MD'
# Desk clip

Iteration journal, newest first. Version numbers match file names in `cad/` and `exports/` (e.g. `desk-clip-v1.step`).

<!--
## v1 — YYYY-MM-DD

**Changed:**

**Print:** material, layer height, time, grams — OK / FAIL

**Result:**

**Next:**
-->

## v1 — 2026-03-10

**Changed:** First version.

**Print:** A1 mini, PETG, 0.4 mm nozzle, 0.2 mm layers, 3 walls, Textured PEI, no supports; 35 min, 9 g — OK

**Result:** Holds the cable, but the hook is a little short.

**Next:** Make the hook 3 mm longer.
MD

echo '{"schema":1,"experience":"some","modules":{"index":false,"remote":false}}' > dvalin.json
