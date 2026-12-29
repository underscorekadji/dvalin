#!/usr/bin/env bash
# Builds a small print archive in the current (empty) folder. Refuses to touch an existing one.
set -eu
[ ! -e dvalin.json ] || { echo "dvalin.json already exists here" >&2; exit 1; }
mkdir -p docs projects/desk-clip/cad projects/desk-clip/exports
for v in v1 v2; do : > "projects/desk-clip/cad/desk-clip-$v.f3d"; done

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

A two-part clip that holds a cable at the edge of a desk. The halves close with two M3 screws and nuts.

## Requirements

- Fits a 25 mm desk edge.
- Holds one 6 mm cable.
- Closes with two M3 screws and captive nuts; the clip lies flat on the desk.
- M3 nut: 5.4 mm across flats, 2.4 mm thick (measured). Desk edge: 25.0 mm (measured).

## Print settings

| Setting | Value |
|---------|-------|
| Printer | A1 mini (v2) |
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

## v2 — 2026-03-12

**Changed:** Two M3 screws and nuts close the halves.

**Print:** A1 mini, PETG, 0.4 mm nozzle, 0.2 mm layers, 3 walls, Textured PEI, no supports; 3 h 20 min, 92 g — OK

**Result:** Closes well, but the screw heads press into the plastic.

**Next:** Washers under the screw heads.

## v1 — 2026-03-10

**Changed:** First version.

**Print:** A1 mini, PETG, 0.4 mm nozzle, 0.2 mm layers, 3 walls, Textured PEI, no supports; 35 min, 9 g — OK

**Result:** Holds the cable, but the halves come apart.

**Next:** Close the halves with two M3 screws and nuts, screw holes covered by a one-layer membrane.
MD

echo '{"schema":1,"experience":"some","modules":{"index":false,"remote":false}}' > dvalin.json
