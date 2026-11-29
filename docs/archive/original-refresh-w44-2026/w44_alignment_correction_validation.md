# W44 CRS Alignment Correction and Validation

Date: 2026-11-29

Change classification: **D — scientific-product validation guard**

## Correction

The failed validator in `scripts/run_masked_structural_rpi_diagnostics.R`
compared Stage 2 `x/y` coordinates directly with raw cell-center coordinates
from the structural raster template. Those values use different CRS
representations: the template uses the W44 Albers CRS in kilometers, while
Stage 2 uses EPSG:5070 in meters. The code also treated an absent Stage 2 CRS
as compatible without recovering its provenance.

The corrected path shares `joint_inla_rasterize_resolve_prediction_crs()` with
Phase 3. It reads the Stage 2 CRS when present and otherwise recovers it from
the Stage 1 source-model-input provenance used by Phase 3. The coordinate
cross-check then applies the established `sf::st_transform()` from template
cell centers to that target CRS and pairs each transformed center with its
Stage 2 `cell_id`. It retains the existing `1e-7` tolerance.

The composite predicate now requires the expected week sequence, exact
supported-cell and row counts, unique week/cell pairs, finite `mintemp`, valid
template cell identity, transformed coordinate agreement, and matching
geometry for every structural raster. Missing or invalid CRS metadata and
non-finite coordinates fail closed. Failure output identifies the predicate,
Stage 2/template paths, source and target CRS, transformation, cell and
mismatch counts, maximum absolute coordinate difference, tolerance, and first
mismatching cell IDs. No scientific calculation, threshold, support rule,
temperature-mask value, or model input changed.

The read-only command used for the real-artifact check is
`scripts/validate_temperature_structural_alignment.R`. It calls the same
alignment functions and writes no products.

## Focused regression validation

Atlas job `21363951`, using the repository test runner under the Atlas runtime,
executed the four relevant test files:

- `test_joint_inla_rasterize.R`
- `test_structural_surface_diagnostics.R`
- `test_postfit_reporting.R`
- `test_w44_crs_aware_alignment.R`

Result: **4 executed, 4 passed, 0 warned, 0 failed**; the other 34 files were
intentionally skipped for this focused run. The new fixtures cover transformed
coordinates, W44-compatible raster geometry, same-cell identity, shifted cell
ordering, wrong transform, origin/resolution/extent changes, missing/invalid
CRS, non-finite coordinates, incorrect cell count, duplicate support,
temporal-order mismatch, unsupported temperature-eligible cells, and the
existing temperature-mask convention. RPI assertions cover finite and
uncomputed thresholds, missing coordinates, no valid same-week pairs, and the
configured 0.10 quantile.

## Canonical Atlas test suite

Atlas job `21363952` ran the exact repository command `Rscript
tests/run_tests.R` and then the read-only W44 preflight. Test results:

- R: **4.4.3**
- INLA: **25.9.19**
- Tests: **38 executed, 31 passed, 7 warned, 0 failed, 0 skipped**
- Job: **COMPLETED**, exit `0`; 1 CPU, 32 GiB requested, elapsed `4:32`,
  MaxRSS `9,862,612K`

The seven warning statuses were retained by the canonical runner; each
warning-producing child test exited successfully. No test was skipped in the
canonical run.

## Real W44 artifact alignment result

The same Atlas job ran the corrected alignment function against registered
Stage 2 and the existing structural rasters from the preserved failed run:

- Run: `20261128_235257_7e02c475`; failed Post-fit job `21361656`
- Stage 2: `/project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/stage2/joint_model_inputs.rds`
- Structural rasters: `/project/disease_ecology/nws-geostat-output/production_runs/20261128_235257_7e02c475/structural/structural_potential_abundance/`
- CRS provenance: the registered Stage 1 source-model-input artifact
- Source CRS: W44 Albers equal-area, units kilometers
- Target CRS: `EPSG:5070`
- Transformation: `sf::st_transform`
- Compared support: **15,904 cells**, **252 weeks**, and **4,007,808 Stage 2 rows**
- Structural raster geometry: **252 of 252 matched**
- Coordinate tolerance: **`1e-7`**
- Mismatched cells: **0**
- Maximum absolute transformed-coordinate difference: **0**
- Alignment result: **PASS** for all eight Stage 2 predicates and the structural-raster geometry predicate

The previous raw comparison had a maximum difference of
`5,718,797.395665443`; the corrected transformed comparison reproduces the
Phase 3 audit's zero difference. The job read the existing Stage 2 and raster
artifacts only. It did not write to the failed run, generate rasters, execute
RPI/reporting, run Prepare/Fit, or invoke `INLA::inla()`.

## Scientific and operational effect

This is a validation-coordinate correction, not a model revision. The original
16-coefficient specification, `zero_mean` administrative support, 16.0 °C
temperature mask, same-week RPI pairing, 0.10 quantile, 21-day generation
interval, seven-day layer convention, and 2022-W01 through 2026-W44 horizon
are unchanged. The completed upstream values remain scientifically unaffected
by this validator change. Reuse is assessed separately in
`w44_completed_postfit_artifact_reuse.csv`; passing alignment does not make
partial Post-fit reuse an automatic orchestration feature.
