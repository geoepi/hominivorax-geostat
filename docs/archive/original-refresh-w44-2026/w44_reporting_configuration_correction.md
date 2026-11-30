# W44 reporting configuration correction

**Qualification timestamp:** 2026-11-30 03:35:50 UTC

**HGE source commit checked on Atlas:** `1351b2951100c115585a7c408fb2a0f4ce2ffad0` (`main`)

**Classification:** Category D configuration and production-path qualification
**Decision:** `W44_SUCCESSOR_CONFIG_QUALIFIED`

## Root cause

The fourth Post-fit run, `20261130_000212_0d583f3d`, received its reporting boundary from the public example preprocessing configuration. The preserved W44 parent candidate

`/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/production.yml`

has SHA-256 `fbfe88a45c47d9f544f714e65d8d3f5398237f26156ac28bdc79f9a3947359d6` and references `/project/disease_ecology/hominivorax-geostat/config/preprocessing.example.yml`. That example contains the relative value `data/private/study_boundary.gpkg`.

The configuration reader resolves the `stage_configs.preprocessing` YAML filename, but `production_orchestration_read_stage_configs()` does not resolve nested path values inside that YAML. In `scripts/run_pipeline.R`, the Post-fit stage passes `contract$settings$stages$preprocessing$inputs$study_boundary` directly as the value of `--boundary`. `scripts/run_postfit_reporting.R` parses that value as supplied. The Slurm job's working directory was the canonical HGE checkout, so the relative path was interpreted under that checkout as `/project/disease_ecology/hominivorax-geostat/data/private/study_boundary.gpkg`; it was not interpreted relative to the secure Atlas configuration directory. The missing path was therefore a configuration-resolution defect. It does not indicate that the authoritative Atlas boundary is missing.

## Authoritative boundary

The existing Atlas file is `/project/disease_ecology/NWScrewworm/data/processed_data/spatial_domain/study_states.gpkg`. It is 2,662,400 bytes with SHA-256 `b2176d82a2d0b4ec44d1c23c5bac5ba43fbe5a53eeede593c4ea0f5cf8924f58`. Layer `study_states` contains 492 non-empty, valid `MULTIPOLYGON` features. Its CRS is a custom Albers Equal Area CRS in kilometres and has no EPSG authority code. The GeoPackage was read in place; it was not rewritten, reprojected, or replaced.

## Versioned correction

The original candidate and all prior requests remain unchanged. The v4 files are in a distinct directory under the existing secure candidate hierarchy:

- Preprocessing: `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/config_versions/reporting-boundary-v4/preprocessing.yml`
  SHA-256: `d5a7ab0a649bd7f838148f7e8ec8f67ff8fda8c13b32d6d876e7f6e0ca756a23`
- Candidate: `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/config_versions/reporting-boundary-v4/production.yml`
  SHA-256: `994199286db626c55429a653613de8ecdb296f2f634cf9b687356eba68eaba53`
- No-dispatch request: `/project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/config_versions/reporting-boundary-v4/adoption_request_preflight.yml`
  SHA-256: `4e0721c7e74b4e35bb635dfedc1e58a64a42f584dda7372a7cecc2df19b313d4`

The successor candidate differs from the parent only in its `stage_configs.preprocessing` reference. It preserves `ORIGINAL_REFRESH_W44_2026`, `ORIGINAL_W44_2026_PRODUCTION`, `original_joint_inla_v1`, the registered fit and Stage 1–3A references, the W44 observations and horizon, the scheduler profile, and the canonical output roots. The v4 preprocessing file uses the repository's canonical `tier1.positive_cellweek_thinning` schema and the qualified Stage 1 value (`enabled: true`, seed `1976`). Its W44 dates, CRS, mesh, extraction, transformation, source paths, and covariates match the qualified Stage 1 configuration. `project.output_directory` is set to the canonical production-runs root. Its covariate manifest remains null to preserve the original manifest-free model identity; no Prepare or Fit stage is requested or enabled by the paired request.

The earlier v2 and v3 draft files were not overwritten. The first draft's sheep raster path was caught by the input audit; v4 uses the verified `sheep_density.tif`. The v3 draft's thinning entry was corrected in v4 to the canonical schema and qualified value. Those intermediate versions are not the qualified successor.

The paired request has operation `adopt`, requests only `postfit`, sets `dispatch_authorized: false`, and disables artifact registration. It binds the v4 candidate hash above. No private configuration contents were added to Git.

## Preservation

All four failed W44 run directories were present after qualification, and none contains the v4 configuration identity. The dry-run ID `20261130_033034_e8d75f2e` has no production-run directory. W39's `/project/disease_ecology/hominivorax-geostat-config/production.yml` remains at SHA-256 `0667d4ab1c6780da0ce435bd3a7e67fa83a2b90d0c8cc8b4658909d3d4f6ea49`. No model, source code, W39 setting, historical run, activation pointer, or product was changed.
