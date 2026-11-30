# W44 successor configuration preflight

**Qualification timestamp:** 2026-11-30 03:35:50 UTC

**Canonical HGE commit:** `1351b2951100c115585a7c408fb2a0f4ce2ffad0` on `main`

**Successor classification:** `W44_SUCCESSOR_CONFIG_QUALIFIED`
**Execution authorization:** No Post-fit execution authorized by this record

## Immutable configuration identities

| Item | Atlas path | SHA-256 |
| --- | --- | --- |
| Preserved parent candidate | `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/production.yml` | `fbfe88a45c47d9f544f714e65d8d3f5398237f26156ac28bdc79f9a3947359d6` |
| v4 preprocessing configuration | `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/config_versions/reporting-boundary-v4/preprocessing.yml` | `d5a7ab0a649bd7f838148f7e8ec8f67ff8fda8c13b32d6d876e7f6e0ca756a23` |
| v4 successor candidate | `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/config_versions/reporting-boundary-v4/production.yml` | `994199286db626c55429a653613de8ecdb296f2f634cf9b687356eba68eaba53` |
| v4 no-dispatch request | `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/config_versions/reporting-boundary-v4/adoption_request_preflight.yml` | `4e0721c7e74b4e35bb635dfedc1e58a64a42f584dda7372a7cecc2df19b313d4` |
| Registry manifest | `/project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/registry-manifest.yml` | `364d6a872dd41deb3bc175eb8ad4a6bdb56df6c4449035778fd8382d0a0c286b` |

The candidate parent checksum is unchanged. Parsed configuration comparison confirms the successor changes only `stage_configs.preprocessing`. The v4 request binds the successor hash and retains `dispatch_authorized: false`, `artifact_registration_authorized: false`, operation `adopt`, and requested stages `[postfit]`. It preserves model/release IDs, source fit job `21355414`, registered artifact identities, observation release, endpoint, scheduler profile, temperature/RPI contract, and output roots.

The v4 directory is owned by `john.humphreys:proj-disease_ecology` with mode `2750`; its three files are mode `640`. No permission changes were made. The existing canonical production-runs and accepted-product roots were verified writable.

## Effective reporting invocation

The R44 read-only diagnostic loaded the canonical orchestration functions and actual successor stage configuration, read the registered Stage 2/3A dimensions, extracted the reporting argument expression from `scripts/run_pipeline.R`, and evaluated that expression without invoking `run_command()` or the reporting script. It produced:

```text
--boundary /project/disease_ecology/NWScrewworm/data/processed_data/spatial_domain/study_states.gpkg
--fit /project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/fit/joint_model_fit.rds
--build /project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/stage3a/joint_inla_build.rds
--stage2 /project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/stage2/joint_model_inputs.rds
--observation-input /project/disease_ecology/NWScrewworm/data/processed_data/case_detections/combined_clean_obs_2026-11-13.csv
--rpi-observations /project/disease_ecology/NWScrewworm/data/processed_data/case_detections/combined_clean_obs_2026-11-13.csv
--expected-weeks 252
--expected-cells 15904
--expected-start-week 2022-W01
--expected-end-week 2026-W44
--temperature-threshold 16
--fit-job-id 21355414
--rpi-quantile 0.1
```

The constructed `--output-root`, `--phase2`, `--phase3-root`, `--structural-root`, and `--masked-structural-root` values are all under the canonical `production_runs/<run-id>` hierarchy. The report argument vector contains no public example path or `data/private` placeholder. It contains no numeric RPI threshold; the production threshold remains dynamically calculated. `canonical_report_root` is null, so reporting is run-scoped.

The dry-run's “Reuse” lines name the source paths recorded in the W44 adoption artifact inventory. Those are related W44 historical provenance and checksum lineage, not the active Post-fit artifact paths. The reporting arguments above point to the registered model registry paths.

## Input and configuration checks

The inventory in [w44_postfit_effective_input_inventory.csv](w44_postfit_effective_input_inventory.csv) records the effective configuration source, path, consumer, format/content, hash and validation result for every required external Post-fit input. The active Post-fit arguments resolve to the approved observation release, registered fit, Stage 2 and Stage 3A artifacts, and authoritative boundary. The registered artifact checksums and sizes, registry and evidence manifest identities, observation checksum and row count, boundary checksum/geometry/CRS, and 252-week by 15,904-cell dimension contract were verified.

The W44 environmental directories, raster template, and static covariates named in preprocessing are absolute Atlas references and were readable with raster CRS metadata. Each environmental directory contained 252 weekly TIFFs from 2022-W01 through 2026-W44. Those inputs are Prepare-only for this adoption request; Prepare is not planned and no environmental inputs will be regenerated. No active Post-fit input points to a public example, a nonexistent relative private path, W39, or an unrelated worktree.

The authoritative boundary was read without modification: 2,662,400 bytes; SHA-256 `b2176d82a2d0b4ec44d1c23c5bac5ba43fbe5a53eeede593c4ea0f5cf8924f58`; layer `study_states`; 492 valid, non-empty `MULTIPOLYGON` features; custom Albers Equal Area CRS in kilometres, with no EPSG authority code.

The registered fit is `e9409c37ca88dedb0441d65c184c2c5cae9ca1dcf923aeb52db03bf8e451605c`; its source job `21355414` remains provenance only. The Stage 1, Stage 2, Stage 3A, and fit registry files match their qualified checksums. Stage 2 establishes 252 weeks, 15,904 supported cells, and 4,007,808 prediction rows. The observation input has 164,767 rows and SHA-256 `784168081cc1d3206f3537b8731994cbfc34be15be7c515fe06710d4ea9bdaac`.

## Runtime and focused validation

The canonical Atlas bootstrap used profile `atlas-r44-spatial-v1`: R 4.4.3, sf 1.0.21, terra 1.7.78, ggplot2 3.5.1, ggspatial 1.1.11, lubridate 1.9.3, INLA 25.9.19, yaml 2.3.8, digest 0.6.35, and units 0.8.7. The preprocessing loader and `validate_preprocessing_config(..., require_inputs=TRUE)` passed. Bounded positive and negative checks passed for the qualified boundary, missing path, public example path, wrong layer, wrong checksum, wrong model ID, wrong observation identity, wrong W44 temporal settings, unexpected scientific setting, and the actual reporting argument.

The repository test runner executed `test_production_orchestration.R` and `test_production_refresh_release.R`: both exited 0 with zero test failures. The runner classified both as WARN because of captured environment/expected-negative-command warnings; 36 unrelated test files were skipped for this focused configuration qualification. Atlas spatial preflight passed. Existing sf/terra GEOS compile/runtime mismatch warnings and the node's local-RTC warning remain; no dependency was installed or modified.

## Canonical no-job dry-run

The canonical Atlas wrapper ran with HGE commit `1351b2951100c115585a7c408fb2a0f4ce2ffad0` and runtime `atlas-r44-spatial-v1`.

- Dry-run ID: `20261130_033034_e8d75f2e`
- Request SHA-256: `4e0721c7e74b4e35bb635dfedc1e58a64a42f584dda7372a7cecc2df19b313d4`
- Candidate SHA-256: `994199286db626c55429a653613de8ecdb296f2f634cf9b687356eba68eaba53`
- Adoption validation: `PASS_WITH_WARNINGS`
- Plan: `adoption_validation -> postfit`
- Prepare jobs: none; Fit jobs: none; scheduler jobs submitted: `0`
- Artifact registration: no
- Historical fit dependency: none
- Planned Post-fit allocation (not submitted): `disease_ecology`, `bigmem`, 4 CPUs, 128G, 12 hours
- Run directory: verified absent

The only adoption warning was the pre-existing incomplete final line in `original_refresh_w44_2026_source_provenance_reconciliation_v1.json`. Runtime warnings are described above. The queue was empty before the dry-run and remained empty afterward.

## Readiness boundary

This record qualifies configuration and a no-job plan only. It does not report Post-fit products, rasterization, scientific RPI interpretation, reporting QA, candidate acceptance, or activation as completed. The detailed next-execution decision is in [w44_fifth_postfit_readiness.md](w44_fifth_postfit_readiness.md).
