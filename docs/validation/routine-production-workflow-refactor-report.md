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

## SAE decision ledger and remaining qualification

The September 24, 2026 project handoff adjudicates the exact INLA message `iterative process seems to diverge, 'vb.correction' is aborted` as `INLA_EXPERIMENTAL_VB_WARNING`. It is retained in computational provenance and is nonblocking by itself when the established Fit and fit-health criteria pass. This decision does not override any independent convergence, numerical, provenance, finite-value, or fit-health failure. No Fit rerun or model change is warranted solely by this warning.

For run `20261201_043020_f703117f`, Fit job `21386758` completed with exit code `0:0` in 9h54m24s. The pinned source was `f703117f34e0d9df9b84ac122271a10f1b7ac320`; operator configuration SHA-256 was `54963bcee4b8e2887511dc30a92f24ef9733d24aed70c66c4e9fd51e79087815`. The fit artifact SHA-256 `9496c2588d6404ab8617c93ffd9fd6669eb160c2d1e17ae641902e64a4421312` was reverified. Automated fit health recorded 21 PASS, 0 WARNING, and 0 FAIL; the Fit gate was `PASS_WITH_WARNINGS`.

The preserved Slurm stderr log `logs/fit-21386758.err` contains two occurrences of `INLA_EXPERIMENTAL_VB_WARNING`. The other warning-like lines are Atlas GEOS/SF/Terra runtime notices and are classified separately; no independent numerical failure is evident in the recorded Fit audit, health checks, or stderr. The exact warning text and counts remain in the run log. Future automated Fit-health audits will write a companion warning-provenance CSV and metadata record; qualification reports use the same classifier. The two authorized preflight warnings about prior-supported cattle RW2 levels and the absence of a required historical fit artifact remain separately retained.

Post-fit job `21393523` completed with exit code `0:0` after 48m41s using the authorized 4 CPU / 128G / 12h allocation. The Post-fit gate is `PASS_WITH_WARNINGS`; all blocking checks passed, and all 18 required product categories passed checksum and positive-size validation. The final run manifest records `HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED` with outcome `PASS_WITH_WARNINGS`. The gate retains one warning for configured zero posterior-mean support used for 11 unseen administrative levels (3,528 prediction rows across 14 cells and 252 weeks); the reporting QA separately records 136 unmatched host-mapping rows. The exact INLA experimental VB warning remains in Fit provenance under the September 24 decision above. No production activation or historical cleanup has been performed.

## Integration closeout (2026-12-02)

| Repository | PR | Merge commit | Canonical Atlas `main` |
|---|---:|---|---|
| HGE | #24 | `3e528afdb05ba7fd2bec0226fe599f4097019f99` | `3e528afdb05ba7fd2bec0226fe599f4097019f99` |
| CHIME | #51 | `4e458ea6235f3520ef00f0a12593c8cb69703189` | `4e458ea6235f3520ef00f0a12593c8cb69703189` |

The HGE canonical checkout was fast-forwarded to integrated `main`; its four untracked W44 diagnostic files and the separate local documentation branch containing commit `3207142` were preserved. The commit’s report content matches integrated `main`. The clean CHIME canonical checkout was fast-forwarded to its merge commit.

Validation evidence: the HGE canonical suite completed 38 tests (22 PASS, 16 WARN, 0 FAIL); the focused warning-provenance suite completed 6 tests (4 PASS, 2 WARN, 0 FAIL; 32 unrelated files skipped). The final six-file CHIME tree passed 65 focused tests on Atlas using Python 3.12.13. No Prepare, Fit, Post-fit, or CDS retrieval was repeated.

Read-only Slurm accounting showed Prepare `21385199`, Fit `21386758`, and Post-fit `21393523` all `COMPLETED` with exit `0:0`. The fit artifact checksum matched the recorded SHA-256 `9496c2588d6404ab8617c93ffd9fd6669eb160c2d1e17ae641902e64a4421312`; all 21 fit-health checks passed, all blocking Post-fit checks passed, and all 18 reporting product categories had checksum- and size-backed artifacts. The recorded qualification remains `HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED`, `PASS_WITH_WARNINGS`, under the approved custom Albers CRS.

CHIME’s read-only status returned `current`, with run `20261201_043020_f703117f` as the latest successful `completed_warnings` run and native qualification available. The status notes that this standalone run has no CHIME execution ID (valid for standalone provenance) and that the separate legacy acceptance package is not authoritatively linked to this run; neither changes the native qualification. The two unseen-administrative-level warning (11 levels; 3,528 prediction rows) and the reporting QA warning (136 unmatched host-mapping rows) remain documented. Two experimental VB-correction messages remain classified as `INLA_EXPERIMENTAL_VB_WARNING` under the September 24, 2026 handoff; separate Atlas runtime notices are retained, and no independent numerical failure was found. The merged Fit audit and reporting code write warning-provenance records using this classifier.

No hosted status checks or formal GitHub review submissions were reported for either PR. The final SAE Category D review completed, and GitHub accepted both merges. The private CHIME ruleset endpoint was unavailable to the GitHub connection. Production activation was not attempted; historical cleanup remains deferred.
