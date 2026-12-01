# Routine production workflow refactor

## Scope and decisions

This is a Category D change because it changes production configuration, spatial reference handling, run provenance, resume identity checks, and native workflow qualification. The joint INLA model and its scientific defaults remain unchanged.

The ordinary Prepare → Fit → Post-fit path now reads one operator configuration. The operator selects a CSV and analysis weeks explicitly; last_complete_epiweek remains an explicit alternative. Relative input paths resolve from the configuration file. The workflow uses existing environmental products under /project/disease_ecology/cds-datagrab-output/data/production and does not retrieve CDS data. Run-specific stage YAMLs are generated under the run metadata directory and hashed.

The approved spatial roles remain separate:

- Observations and geographic outputs use EPSG:4326.
- Model coordinates use +proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs.
- Environmental rasters retain their source CRS metadata.

Existing kilometre-based mesh, search-radius, area, exposure, and SPDE prior conversions remain in place. Regression coverage now exercises the approved kilometre CRS through spatial support, area/exposure, nearest-cell search, raster-template coordinate checks, and observation transforms.

A routine full run receives HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED only when Prepare, Fit, and Post-fit gates all pass or pass with warnings. This native status is separate from release registration and activation. CHIME is updated to discover native qualification and to require the version 2 consolidated configuration before requesting a guarded production run.

## Workflow

~~~mermaid
flowchart TD
    A[Operator config: CSV, inputs, weeks] --> B[Resolve config-relative paths]
    A --> C[Fixed local CDS root; retrieval disabled]
    B --> D[Prepare: Stages 1–3A and pre-fit gate]
    C --> D
    D --> E[Fit: Stage 3B and fit-health gate]
    E --> F[Post-fit products and gate]
    F --> G{All three gates pass?}
    G -->|Yes| H[Native routine-workflow qualification]
    G -->|No| I[Keep run unqualified]
    H --> J[CHIME product availability]
    H -. separate governance .-> K[Release registration and activation]
~~~

## Validation record

- Repository validation classification: Category D.
- Source commit validated: c663ba0.
- An initial Atlas run exposed two test-fixture defects and a generated dynamic-covariate serialization issue. Those were corrected; the focused orchestration regression passed before the final suite.
- git diff --check: passed.
- Focused tests/test_production_orchestration.R on Atlas R 4.4.3: passed.
- Canonical Rscript tests/run_tests.R on Atlas R 4.4.3 using atlas-r44-spatial-v1: 38 executed, 0 skipped, 22 PASS, 16 WARN, 0 FAIL.
- Atlas spatial preflight: PASS.
- The warning statuses came from existing INLA deprecation notices, geometry notices, Atlas time-zone notices, and tests that intentionally exercise failed preflight paths. Atlas also reported a GEOS compile/runtime version mismatch while the configured spatial preflight passed.
- No production run, Slurm submission, or full INLA fit was performed. No production qualification is claimed by these source-level checks.

## W44 and historical evidence

The W44 run 20261130_193911_ed7cf3fb, its qualified artifact registry, and acceptance package postfit_acceptance_20261130T205551Z_20261130_193911_ed7cf3fb_fit21355414 remain historical evidence. The acceptance package remains ACCEPTED with PASS_WITH_WARNINGS; its release status remains QUALIFIED_NOT_ACTIVE.

The W44 fit metadata is a small 2,376-byte record and contains no spatial CRS fields. EPSG:5070 is inferred from its Stage 1 configuration lineage, not directly confirmed in the fit metadata. The new custom Albers CRS must therefore not be attributed to W44. W44 artifacts are not reprojected, relabeled, reused across CRS specifications, or activated by this refactor. Numerical equivalence between W44 and the new CRS is not asserted.

The W39 run 20261017_230310_33098504, all W44 attempts, and the separate older W29 acceptance directory remain preserved. The accompanying CSV is a proposed disposition only; it performs no cleanup.

## Remaining production gates

The secure Atlas configuration was not changed because no replacement CSV or analysis window was selected. Operators must populate the version 2 configuration with the intended source files and window. CHIME readiness will reject the legacy configuration until that migration is complete.

Any production qualification remains gated on the authorized operator configuration, current local environmental coverage, and the normal three-stage workflow gates. Any W44 refit or artifact reuse decision remains outside this change and requires a separate comparability and resource plan.