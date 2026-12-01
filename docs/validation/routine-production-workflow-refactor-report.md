# Routine production workflow refactor

## Scope and decisions

This is a Category D change because it changes production configuration, spatial reference handling, run provenance, resume identity checks, and native workflow qualification. The joint INLA model and its scientific defaults remain unchanged.

The ordinary Prepare → Fit → Post-fit path reads one operator configuration. The operator selects a CSV and analysis weeks explicitly; `last_complete_epiweek` remains an explicit alternative. Relative input paths resolve from the configuration file. The workflow uses existing environmental products under `/project/disease_ecology/cds-datagrab-output/data/production` and does not retrieve CDS data. Run-specific stage YAMLs are generated under the run metadata directory and hashed.

The approved spatial roles remain separate:

- Observations and geographic outputs use EPSG:4326.
- Model coordinates use `+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs`.
- Environmental rasters retain their source CRS metadata.

Existing kilometre-based mesh, search-radius, area, exposure, and SPDE prior conversions remain in place. Regression coverage exercises the approved kilometre CRS through spatial support, area/exposure, nearest-cell search, raster-template coordinate checks, and observation transforms.

A routine full run receives `HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED` only when Prepare, Fit, and Post-fit gates all pass or pass with warnings. This native status is separate from release registration and activation. CHIME recognizes native qualification and requires the version 2 consolidated configuration before guarded production readiness.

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
- Canonical test source commit: `89eb3723c2ed4ce0adc63d6b7047f459bc62357e`.
- The first full-suite attempt inherited `ATLAS_RUNTIME_PREFLIGHT=PASS`, producing one orchestration assertion mismatch. With that marker unset, the focused orchestration regression exited 0, and the canonical `Rscript tests/run_tests.R` completed: 38 executed, 0 skipped, 22 PASS, 16 WARN, 0 FAIL.
- Atlas bootstrap and spatial preflight passed on R 4.4.3 with the `atlas-r44-spatial-v1` runtime profile.
- WARN statuses reflect the Atlas local-RTC notice, the existing GEOS compile/runtime mismatch, geometry notices, INLA deprecation notices, and intentional negative preflight cases. The tests themselves exited successfully.
- `git diff --check` passed before this final report update.
- No hosted CI statuses or pull-request reviews were present at the latest check.

A bounded W44 Prepare-only Slurm job (job 21385106) completed PASS from pre-correction source commit `82d55787a8a4961f60b68579e7db52ebbfdcfe88`. It used 4 CPUs and 64 GB, ran for 46m06s, and reached 39.3 GiB peak RSS. Its Prepare gate had no warnings; its 172-check fit dry-run preflight had zero failures and two non-blocking warnings. `INLA::inla()` was not called. No Fit or Post-fit job was submitted.

That earlier run is comparison evidence only. It predates the effective v2 stage-mapping, resume-artifact revalidation, and full-precision YAML serialization fixes. Its Stage 3A build must not be resumed or used as input to Fit. The report-bearing source revision is committed before the final-source Prepare so that its run manifest can pin the exact source and configuration identities; the new Prepare outcome is recorded in that run's manifest and summarized on the pull request.

## W44 and historical evidence

The qualified W44 run `20261130_193911_ed7cf3fb`, its artifact registry, and acceptance package `postfit_acceptance_20261130T205551Z_20261130_193911_ed7cf3fb_fit21355414` remain unchanged. The acceptance package remains ACCEPTED with PASS_WITH_WARNINGS; its release status remains QUALIFIED_NOT_ACTIVE.

The historical fit metadata does not contain spatial CRS fields. EPSG:5070 is inferred from the historical Stage 1 configuration lineage, not directly confirmed in the fit metadata. The custom-Albers Prepare run used the approved CRS and was not a relabeling or reprocessing of historical EPSG:5070 artifacts.

The pre-correction custom-Albers Prepare audit covered 252 weeks (2022-W01–2026-W44), 15,899 supported cells, 4,006,548 prediction rows, and 13,449 mesh vertices. Its Stage 1 tier 1 had 3,436,819 rows and Stage 2 tier 2 had 2,750,076 rows; the Stage 1 matrix was 3,436,819 × 268,980. The historical W44 Stage 3A audit recorded 15,904 supported cells, 4,007,808 prediction rows, 13,507 mesh vertices, 3,451,435 Stage 1 tier 1 rows, 2,749,320 Stage 2 tier 2 rows, and a 3,451,435 × 270,140 Stage 1 matrix. Both audits recorded 252 weeks and 20 quarter groups. The small differences are spatial-support and mesh differences; they do not demonstrate fitted-model equivalence.

The historic model lineage and generated custom-Albers configuration retained the approved model formula, likelihoods, priors, and spatial-range settings. The earlier generated YAML rounded `fit_reference$control_mode$theta`; the writer now uses 17-digit precision and has a regression for exact numeric round-trip. This fix preserves the configured values and does not alter model defaults.

The W39 run, all historical W44 attempts, and the separate older W29 acceptance directory remain preserved. The accompanying CSV is a proposed disposition only; it performs no cleanup.

## Remaining production gates

The final-source Prepare must pass on the report-bearing revision using a separate output directory and the same real W44 observations and verified environmental products. Its manifest and gate audits must be reviewed before any Fit request.

A single W44 Fit and dependent Post-fit attempt is the maximum authorized qualification path. Before submission, the final Prepare dimensions and coverage, model/CRS comparability, available storage, and historical resource evidence must be reconciled at the HPC approval gate. No Fit, Post-fit, production activation, or historical cleanup has been authorized by this report.

The historically qualified W44 artifacts remain unchanged. No numerical equivalence between the custom-Albers run and the historical EPSG:5070 lineage is asserted, and the campaign is not yet classified `HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED`.
