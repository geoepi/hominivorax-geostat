# W44 Temperature/Structural Alignment Fix Proposal

## Diagnosis

`VALIDATION_PREDICATE_DEFECT` is reproduced for run `20261128_235257_7e02c475`. In `scripts/run_masked_structural_rpi_diagnostics.R`, the Stage 2 coordinates are compared directly with raw raster-template cell centers. The existing Phase 3 coordinate checker transforms template centers to the Stage 2 target coordinate system first and passed all 15,904 cells with zero coordinate difference. The detailed evidence is in [`w44_temperature_structural_alignment_diagnostic.md`](w44_temperature_structural_alignment_diagnostic.md).

## Narrow correction

**File:** `scripts/run_masked_structural_rpi_diagnostics.R`

**Current behavior:** `terra::xyFromCell(template, ids)` is compared directly with `cells$x/y`; the CRS predicate accepts a missing Stage 2 CRS as compatible.
**Required behavior:** recover the target CRS using the existing Stage 1/Stage 2 provenance fallback in `R/joint_inla_rasterize.R`; transform template cell centers from `terra::crs(template, proj=TRUE)` into that target CRS with `sf::st_transform()`; compare the transformed coordinates with `cells$x/y` using the existing `1e-7` tolerance. Reusing the existing `joint_inla_rasterize_coordinate_crosscheck()` helper is preferred if its inputs and ordering match this call site.

Fail closed if the target CRS cannot be recovered. Record the recovered source and target CRS and each composite predicate in the diagnostic output so a failure identifies the actual condition. Preserve the existing week, cell-count, cell-ID, `mintemp` completeness, duplicate-pair, and geometry-tolerance requirements.

## Scientific and compatibility effects

The correction changes only how the validator compares coordinates. It does not alter raster coordinates or values, Stage 2 inputs, the model fit, temperature threshold, structural support, RPI calibration, or output definitions. The existing output rasters remain candidates for later reuse because the independent Phase 3 coordinate audit passes and the structural and temperature-mask checks reproduce their documented contracts. Their checksum and run-identity requirements still need to be satisfied before any future orchestration reuses them.

The existing CRS-provenance fallback preserves compatibility with Stage 2 artifacts that carry their projection through the referenced Stage 1 model-input artifact. It also makes missing or unrecoverable CRS provenance an explicit failure.

## Focused regression tests

1. **Different source and target CRS, same cell locations:** transform the template centers with the Stage 1/Stage 2 target CRS; require a pass at the existing tolerance. Include the observed W44 coordinate cross-check fixture.
2. **Same CRS:** verify coordinates remain aligned and the predicate passes without changing values.
3. **Material cell displacement:** shift a transformed coordinate beyond `1e-7`; require a geometry failure with the failing predicate reported.
4. **Missing or invalid target CRS:** require a provenance/CRS error; do not treat missing CRS as compatible.
5. **Temporal and support invariants:** retain tests for exact week order, one row per supported cell/week, duplicate week/cell pairs, finite `mintemp`, and cell IDs inside the template.
6. **Temperature-mask semantics:** at `16.0 °C`, retain the structural value; below `16.0 °C`, write zero; for missing temperature, write `NA`; keep eligible values numerically unchanged.

No full Post-fit execution is needed for these tests. A focused validator suite should run before any future production-scale Post-fit attempt. The current `canonical_rpi_threshold` audit is `NA`; resolving that separate RPI-readiness limitation remains necessary before a complete Post-fit release.

## Approval boundary

This document is a proposal only. No implementation, test change, full Post-fit run, product generation, acceptance publication, or activation was performed.
