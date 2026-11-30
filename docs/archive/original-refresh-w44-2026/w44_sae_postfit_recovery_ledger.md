# W44 SAE Post-fit Recovery Ledger

Status: in progress
Date: 2026-11-30
Canonical HGE base: 04b99d0f92454d3398b38395794db8b827f40227
Canonical CHIME baseline: c17ca876732aecdc00a0013d68a68ec75f1c5677
Qualified candidate configuration: /project/disease_ecology/hominivorax-geostat-config/candidates/ORIGINAL_W44_2026_PRODUCTION/config_versions/reporting-boundary-v4/production.yml
Qualified candidate SHA-256: 994199286db626c55429a653613de8ecdb296f2f634cf9b687356eba68eaba53

## Frozen scope

The campaign preserves the registered W44 original joint INLA model, its upstream artifacts and observation release, the 16-coefficient specification, 2022-W01 through 2026-W44 horizon, 16.0 C temperature mask, same-week RPI pairing, type-7 q=0.10 calibration, and the existing product definitions. No Prepare, Fit, model refit, posterior sampling, W39 change, activation, cleanup, or historical-run rewrite is authorized.

All campaign outputs and logs are kept under /project/disease_ecology. The recovery worktree is /project/disease_ecology/worktrees/hominivorax-geostat-postfit-recovery on branch fix/w44-postfit-artifact-contracts. Validation scratch is in that worktree's .tmp/validation directory.

## Fifth-run diagnosis

Historical run 20261130_150127_c167c0c1 (Slurm 21365106) remains a failed, immutable run. Read-only inspection found the reporting helper writes under reporting/<run_id>/, while the pipeline and Post-fit gate expected threshold, QA, metadata, class, and manifest files directly under reporting/. The resulting path mismatch caused false-negative completion checks. The pipeline and gate now use the canonical postfit_reporting_output_paths helper through a shared path bundle.

The run's structural metadata declared tier2_eta_structural, and its producer computed the structural ETA vector, but it wrote no ETA raster family. No ETA TIFF existed in the preserved run, and its product manifest had no tier2_eta_structural rows. Recovery would require unsupported reconstruction of the historical run's products or release record, so no historical status or manifest was changed and no package was accepted.

## Supervising decision and real-artifact evidence

The SAE supervisor approved the narrow Level 2 correction: persist ETA directly from the already calculated structural non-SPDE predictor; do not derive ETA by logging intensity. Require the ETA family in structural promotion, geometry, week, support, finite-value, and exp(ETA)-to-intensity validation; require all 18 product categories with artifact identities; keep the production gate blocking when a category is absent. Reuse is allowed only after the approved full-run workflow validates the new outputs. The fifth run is not recoverable under the current release contract.

A bounded one-week diagnostic recomputed 2026-W44 ETA from the registered fit and Stage 1-3A/Stage 2 inputs and compared the product to the preserved intensity raster without writing into the historical run:
- Slurm job 21365266; completed 2026-11-30 in 4:17; peak RSS 55.5 GiB; 2 CPUs.
- Registered fit SHA-256: e9409c37ca88dedb0441d65c184c2c5cae9ca1dcf923aeb52db03bf8e451605c.
- Stage 2 SHA-256: 1a09657781f6989154d331a7467c6dbc28d7be8011991709d3259e94eac95fe0.
- Stage 3A SHA-256: 74dc75e578474712cc06c62634b50c26631779003c8e804bbd2f7ff62bbb74a5.
- Preserved W44 intensity SHA-256: dd1021f0183dee997dedca0f5b20045b5300630b33fd44780586bad948bb29e8.
- 15,904 supported cells; structural reconstruction RMSE/max absolute error = 0/0; exact support and geometry; raster round-trip RMSE = 1e-12, maximum absolute error = 0.
- Diagnostic CSV: .tmp/validation/w44_eta_real_artifact_diagnostic.csv. Diagnostic stdout/stderr and Slurm script are preserved beside it.
- Atlas runtime: R 4.4.3. Existing sf/terra GEOS compile/runtime version warnings were observed; the diagnostic completed with exit code 0.

## Implemented corrections

The current uncommitted worktree diff adds:
1. Canonical nested reporting output paths to pipeline completion and Post-fit gate checks.
2. Direct structural ETA raster output for every modeled week, with the same cell IDs and rasterization path as intensity.
3. Structural promotion checks for exact week horizon, geometry, support, finite values, and the existing raster round-trip tolerance (RMSE <= 1e-12; maximum absolute error <= 1e-10).
4. A blocking requirement for all 18 Post-fit logical product categories with nonempty paths, SHA-256 identities, and positive byte sizes.
5. Regression tests for nested paths, ETA raster production/promotion, and missing ETA/product categories.
6. The validation-simplification audit now sources the shared reporting helper. ETA product metadata describes the direct structural predictor accurately.

No scientific calculation, model parameter, or acceptance threshold has been changed.

## Validation completed so far

Four focused HGE test files passed under the Atlas R 4.4 environment:
- tests/test_structural_surface_diagnostics.R
- tests/test_postfit_reporting.R
- tests/test_production_orchestration.R
- tests/test_production_refresh_release.R

The full canonical HGE suite was launched using scripts/atlas_runtime.sh, atlas_runtime_load atlas-r44-spatial-v1, and atlas_runtime_preflight. Its logs are in .tmp/validation/full-test.log and .tmp/validation/full-test-logs. Initial test files have passed; suite is still running. A first invocation that sourced the helper without calling atlas_runtime_load exited before running tests with 'Rscript: command not found'; it did not run any tests.

## Outstanding

- Finish and review the canonical HGE suite.
- Run focused CHIME adapter tests and read-only discovery checks.
- Review final diff, run git diff --check, commit and merge under repository policy, and verify canonical sync.
- Perform only the approved lightweight dispatch checks, then submit one new Post-fit attempt if every gate passes. The campaign allows at most two additional full Post-fit attempts after fixes; do not run concurrent attempts or retry automatically.
- Monitor a submitted production job to terminal state, evaluate all products and scientific qualification, and register an accepted package only if every existing gate passes. Keep W44 inactive.

## Validation update

- Canonical HGE command: `Rscript tests/run_tests.R --log-dir .tmp/validation/full-test-logs`, run with the Atlas `atlas-r44-spatial-v1` bootstrap (R 4.4.3); 38 files executed, 22 PASS, 16 WARN, 0 FAIL, 0 skipped.
- Warnings were existing Atlas RTC/GEOS runtime notices and intentional negative preflight/submission tests. The changed orchestration, release, reporting, and structural diagnostics files passed.
- CHIME commit c17ca876732aecdc00a0013d68a68ec75f1c5677 was unchanged and clean. Focused adapter suite: 65 passed in 14.98 seconds using `.venv/bin/python -m pytest -q -p no:cacheprovider` over the run-ID, stage-aware reconciliation, Geostat discovery, and guarded-execution tests.
- Read-only discovery of 20261130_150127_c167c0c1: manifest readable; lifecycle `failed`, native overall and Post-fit status `FAIL`; adoption verified with `PASS_WITH_WARNINGS`; historical source Fit job 21355414 and release ORIGINAL_W44_2026_PRODUCTION preserved; Prepare/Fit `NOT_EXECUTED_BY_THIS_RUN`.
- CHIME reports the latest accepted package separately: `postfit_acceptance_20260930_20260929_215846_92f79165_fit20791392`, sourced from run `20260929_215846_92f79165`; it is unrelated to W44. The failed W44 run has no accepted package. CHIME emitted only the expected historical-run warning that no chime_execution_id was recorded.
- Full-suite log: `.tmp/validation/full-test.log`; per-test summary: `.tmp/validation/full-test-logs/run-1de82532bfe041/summary.tsv`.
