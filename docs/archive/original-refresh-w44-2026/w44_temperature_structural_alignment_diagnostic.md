# W44 Temperature/Structural Support Alignment Diagnostic

Date: 2026-11-29

Run: `20261128_235257_7e02c475`

Primary diagnosis: `VALIDATION_PREDICATE_DEFECT` (high confidence)

## Decision

The failed Post-fit run stopped because the alignment validator compared Stage 2 cell coordinates with raw raster-template cell centers before applying the existing transform into the Stage 2 prediction coordinate system. The existing Phase 3 coordinate audit performs that transform and reports an exact match for all 15,904 cells. The structural and temperature-mask products are geometrically consistent with the raster template, and the 16.0 °C mask follows the documented zero-for-excluded convention.

The cause is established without a scientific or configuration change. No correction was implemented, no Post-fit stage was rerun, and no production product was modified.

## Execution and source identity

| Item | Recorded value |
|---|---|
| Failed Slurm job | `21361656`, `FAILED`, exit `1:0`, elapsed `37:07` |
| Execution commit | `eee0500e495f712256db802bc1255447f9bb1e21` |
| Requested production allocation | 4 CPUs, 128 GiB, 12 hours |
| Observed production MaxRSS | `79,555,592K` (about 75.9 GiB) |
| Candidate configuration | `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/production.yml`, SHA-256 `fbfe88a45c47d9f544f714e65d8d3f5398237f26156ac28bdc79f9a3947359d6` |
| Stage 2 input | `/project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/stage2/joint_model_inputs.rds`, 697,271,352 bytes, SHA-256 `1a09657781f6989154d331a7467c6dbc28d7be8011991709d3259e94eac95fe0` |
| Fit provenance | `/project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/fit/joint_model_fit.rds`, source job `21355414`, SHA-256 `e9409c37ca88dedb0441d65c184c2c5cae9ca1dcf923aeb52db03bf8e451605c` |
| Observation input | `/project/disease_ecology/NWScrewworm/data/processed_data/case_detections/combined_clean_obs_2026-11-13.csv`, SHA-256 `784168081cc1d3206f3537b8731994cbfc34be15be7c515fe06710d4ea9bdaac` |

The preserved run manifest is `/project/disease_ecology/nws-geostat-output/production_runs/20261128_235257_7e02c475/metadata/run_manifest.yml`. Its Post-fit status records no output artifact or output checksum. The failed script created empty directories beneath `masked_structural_rpi`; it produced no RPI or reporting products.

## Exact failed predicate and call path

The top-level check is in [`scripts/run_masked_structural_rpi_diagnostics.R`](../../../scripts/run_masked_structural_rpi_diagnostics.R#L68-L92), called by [`scripts/run_pipeline.R`](../../../scripts/run_pipeline.R#L307-L317). Its inputs were the Stage 2 `prediction_grid`, the 252 files under the run’s `structural/structural_potential_abundance/` directory, the authoritative observation file, and the expected 252 weeks and 15,904 supported cells. The first structural raster, `structural_potential_abundance_y2022_w01.tif`, supplied the raster template and `target_crs`.

The composite condition requires the week count, cell count, `mintemp` audit, CRS compatibility, finite cell-center error at most `1e-7`, and no duplicate week/cell pairs. The reproduced results are:

| Predicate | Expected | Observed | Result |
|---|---:|---:|---|
| Structural weeks | 252 | 252 (`2022-W01`–`2026-W44`) | PASS |
| Unique Stage 2 cells | 15,904 | 15,904 | PASS |
| Stage 2 rows | 4,007,808 | 4,007,808 | PASS |
| Cell IDs | Within raster template | `1..59092`; template has 59,186 cells | PASS |
| Ordered week labels | Match Stage 2 | Exact match | PASS |
| Rows per week | 15,904 | 15,904 for all 252 weeks | PASS |
| Finite `mintemp` values | All finite | 4,007,808; 0 missing/non-finite | PASS |
| Duplicate week/cell pairs | 0 | 0 | PASS |
| CRS predicate | Equal, or Stage 2 CRS absent | `TRUE`; the Stage 2 CRS field read by this script was absent | PASS by the script’s null-allowed branch |
| Direct cell-center coordinate difference | At most `1e-7` | `5,718,797.395665443` | **FAIL** |

The error is raised at line 92 after the Boolean is assembled at lines 83–90. It is specifically the `geometry_error <= 1e-7` constituent. The separate structural-file count, Stage 2 support size, cell-ID range, and ordered-week checks had already passed.

## Coordinate evidence

The failing code obtains `template_xy` with `terra::xyFromCell()` and compares those raw template coordinates directly with `prediction_grid$x/y` (lines 73–76). It does not transform the template coordinates into the Stage 2 prediction coordinate system. The Stage 2 CRS lookup is absent for this artifact, and the validator treats that absence as compatible.

The existing Phase 3 implementation in [`R/joint_inla_rasterize.R`](../../../R/joint_inla_rasterize.R#L244-L263) creates points in the template CRS, applies `sf::st_transform()` to the recovered target CRS, and compares transformed coordinates to Stage 2 `x/y`. When the target CRS is absent from Stage 2, the rasterizer recovers it from the Stage 1 source-model-input provenance (lines 455–462). Its preserved QA file, `raster/qa/coordinate_cross_check_summary.csv`, reports `n=15904`, mean absolute x/y differences `0`, maximum absolute x/y differences `0`, tolerance `1e-7`, and `pass=TRUE`.

For the cell with the largest raw discrepancy, cell ID `56547`:

| Coordinate | X | Y |
|---|---:|---:|
| Stage 2 `x/y` and transformed Phase 3 expected center | 5,721,697.03778178 | -922,779.896422185 |
| Raw template center before transformation | 2,899.642116337163 | -1,966.034983902999 |
| Raw absolute difference | 5,718,797.395665443 | 920,813.861438282 |
| Difference after the established CRS transform | 0 | 0 |

The preserved `raster/qa/coordinate_cross_check_cells.csv` row for cell `56547` records identical expected and observed transformed coordinates and `dx=dy=0`. All 15,904 cell centers fail the untransformed comparison; all 15,904 pass the established transformed comparison. This is a CRS-coordinate comparison defect, not a small floating-point tolerance discrepancy.

The raster template CRS is `+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs`. All 252 structural potential rasters and all 252 structural-stage temperature-masked rasters match the template’s CRS, dimensions, extent, resolution, and origin. Template dimensions are 202 rows × 293 columns (59,186 total cells); resolution is 24.9950189263776 × 24.9436559635669; extent is x `[-4361.41088177553, 2962.12966365311]`, y `[-2202.99971555688, 2835.61878908363]`. Each structural potential layer has 15,904 finite modeled cells and 43,282 non-finite cells. Per-week file paths, byte sizes, geometry, support, and mask checks are in [`w44_temperature_structural_alignment_summary.csv`](w44_temperature_structural_alignment_summary.csv).

The failed alignment script reads the **unmasked** `structural_potential_abundance` stack for this gate. The 252 temperature-masked TIFFs were generated earlier by the structural reconstruction script; they are not inputs to the failing composite predicate.

## Structural and temperature support

Let `S` be the finite structural-prediction cells and `T` the Stage 2 cells with finite `mintemp >= 16.0 °C`. Across all 252 week/cell combinations:

| Measure | Result |
|---|---:|
| Structural support, `S` | 4,007,808 cell-weeks |
| Temperature-eligible support, `T` | 2,194,839 cell-weeks |
| Intersection, `S ∩ T` | 2,194,839 cell-weeks |
| Structural cells below threshold, `S \ T` | 1,812,969 cell-weeks |
| Temperature-eligible cells outside structural support, `T \ S` | 0 |
| Mean weekly Jaccard similarity | 0.5476408 |

The temperature-eligible set is a subset of structural support in every week. The sub-16 °C count is the expected mask exclusion, not missing structural support.

The repository contract in [`R/structural_surface_diagnostics.R`](../../../R/structural_surface_diagnostics.R#L165-L173) keeps eligible values unchanged, encodes finite sub-threshold cells as zero, and uses `NA` for missing temperature. The final bounded diagnostic compared all 252 existing temperature-masked layers to that contract: eligible-value mismatches `0`, nonzero below-threshold cells `0`, missing-temperature cells incorrectly made non-`NA` `0`, and maximum absolute difference from the expected mask values `0`. Temperature-mask completeness and values therefore do not explain the failure.

## Root-cause classification

**`VALIDATION_PREDICATE_DEFECT` — high confidence.** The later validator compares coordinates in different CRS/coordinate-unit representations without applying the transformation already used and passed by the Phase 3 rasterization workflow. Independent raster geometry, support, temporal identity, temperature completeness, and masked-value checks pass. The threshold and the tolerance need no change.

The scientific spatial-alignment and temperature-mask contracts are verified for these preserved outputs. The structural QA still records `canonical_rpi_threshold=NA` with a warning. This diagnostic does not establish canonical RPI calibration or RPI readiness.

## Diagnostic method and limits

The successful targeted diagnostic used Atlas job `21363805` on `bigmem` with 1 CPU and 32 GiB requested. It completed in `1:12`, with MaxRSS `9,262,724K`. It read the registered Stage 2 artifact and each existing raster one layer at a time; it did not execute Prepare, Fit, projection, raster regeneration, RPI calculation, or reporting. Preliminary diagnostic attempts encountered a node-local temporary-file issue and a summary-script construction error; a malformed setup submission was cancelled. None changed a W44 run artifact. An exploratory finite-cell comparison was discarded because this repository encodes finite sub-threshold mask cells as zero. The final CSV uses the code-defined zero-for-excluded temperature-mask semantics.

The structural raster manifest lists all weekly paths but contains no per-file SHA-256 column. No structural TIFF checksums were calculated. Existing checksums were reused for the Stage 2 input and for the Phase 2/Phase 3 manifests; no historical files were modified.

## Final classifications

| Decision | Status |
|---|---|
| `W44_ALIGNMENT_ROOT_CAUSE` | COMPLETE — `VALIDATION_PREDICATE_DEFECT` |
| `W44_ALIGNMENT_PREDICATE_REPRODUCED` | COMPLETE — only raw cell-center comparison failed |
| `W44_SCIENTIFIC_CONTRACT_VERIFIED` | COMPLETE_WITH_LIMITATIONS — spatial and temperature-mask contracts pass; canonical RPI threshold remains `NA` |
| `W44_CORRECTION_DESIGN_READY` | COMPLETE — proposal is in the companion document |
| `W44_COMPLETED_ARTIFACT_REUSE_ASSESSED` | COMPLETE_WITH_LIMITATIONS — see the companion CSV; no automatic reuse is authorized |
| `W44_POSTFIT_REEXECUTION` | NOT_AUTHORIZED |
| `W44_PRODUCTION_ACTIVATION` | NOT_ATTEMPTED |
