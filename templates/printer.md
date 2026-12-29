# Printer profile

Items marked **(verify)** come from the published specs for this model (source date: {{SOURCE_DATE}}) or from manual entry. They are not yet confirmed on this machine.

## {{MODEL}}

| Spec | Value |
|------|-------|
| Build volume (mm) | {{BUILD_VOLUME}} |
| Enclosure | {{ENCLOSURE}} |
| Nozzles | {{NOZZLES}} |
| Stock nozzle | {{STOCK_NOZZLE}} |
| Nozzle in use | {{NOZZLE}} mm, {{NOZZLE_TYPE}} |
| Build plate | {{PLATE}} |

## AMS

- Fitted: {{AMS}}
- Default for this model: {{DEFAULT_AMS}}
{{AMS_NOTES}}

## Materials on hand

| Brand | Type | Colour | Notes |
|-------|------|--------|-------|
{{MATERIALS_ROWS}}

## Calibrated tolerances

Values not listed here fall back to the defaults in the `dvalin:fdm-defaults` skill. Add one row per test-print result.

| Fit | Material | Nozzle | Layer | Walls | Orientation | Nominal | Clearance | Result | Date |
|-----|----------|--------|-------|-------|-------------|---------|-----------|--------|------|

## Print lessons

What earlier prints taught, one line each, at most 20. `/dvalin:record` offers new ones.
