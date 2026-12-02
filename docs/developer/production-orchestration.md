# Production orchestration

The production entry point is:

    ./scripts/submit_full_pipeline.sh --config config/production.yml

The command creates one run directory and submits three dependent SLURM jobs:

    Prepare (Stage 1 -> Stage 2 -> Stage 3A -> pre-fit gate)
      afterok -> Fit (Stage 3B -> fit-health gate)
                    afterok -> Post-fit (extraction -> validation -> projection
                                    -> rasterization -> structural products
                                    -> 16.0 C mask -> dynamic RPI -> reporting)

The fit profile is 12 CPUs, 280 GB, and 36 hours. Prepare and Post-fit use
smaller configurable profiles. Scheduler IDs are recorded in
metadata/run_manifest.yml.

## Runtime contracts

The single operator config records the observation CSV, study and template
inputs, static covariates, fixed local CDS root, and start/end epiweeks. Relative
operator paths resolve from that config's directory, regardless of the current
working directory. Ordinary runs use the explicitly configured end epiweek;
`last_complete_epiweek` remains an explicit alternate. The orchestrator records
the raw maximum observation date, endpoint, observations after that endpoint,
modeled weeks, temporal group counts, supported cells, and expected prediction
rows.

The model-stage YAMLs are tracked specifications and are not edited by the
operator. The orchestrator generates deterministic run-specific stage configs
under `metadata/generated_configs/`. Those configs carry the selected inputs,
window, and output directories while preserving the model specification across
datasets and periods. Resume checks repository, operator config, observation,
stage-specification, and generated-config identities.

The model/reference CRS is fixed to the approved Albers Equal Area definition
with kilometre units. Observation and geographic-coordinate output CRS remain
EPSG:4326; environmental raster CRS is read from source metadata. Mesh
distances, search radii, and physical spatial priors continue to use the
existing kilometre-to-coordinate-unit conversion. The run manifest records
these CRS roles and the model-config checksums. Stage 2 and Stage 3A artifacts
remain authoritative for downstream dimensions. The RPI config stores the
calibration quantile (0.10); the computed threshold is written to run metadata
and final reporting outputs.

The ordinary run records
`HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED` only after Prepare, Fit, and
Post-fit gates pass. This native run status is independent of release
registration and active-model state. `PASS_WITH_WARNINGS` qualification keeps
the warnings and outcome in the manifest and production summary.

## Run and resume controls

    ./scripts/submit_full_pipeline.sh --config config/production.yml --dry-run
    ./scripts/submit_full_pipeline.sh --config config/production.yml --through prepare
    ./scripts/submit_full_pipeline.sh --config config/production.yml --from postfit --resume RUN_ID

Resume reads stage statuses and the run manifest, skips accepted stages, and
resumes at the first incomplete stage. Direct development execution uses the
same contract:

    Rscript scripts/run_pipeline.R --mode direct --config config/production.yml --through prepare

## Data residency and artifacts

The authoritative observation file is never copied, archived, bundled, or
rsynced into a run directory. Generated stage configs contain paths and rules,
not source rows. Existing Stage 1/2 model-ready representations remain intact
for backward compatibility; their future minimization is tracked separately.

Each major stage writes metadata/status_<stage>.yml. The run manifest is the
primary provenance entry point and records source/config hashes, dynamic
dimensions, scheduler IDs, artifact paths, and final status.

## Versioned refresh operations

The optional `--refresh-request PATH` argument adds a schema-versioned request
contract without replacing this Prepare → Fit → Post-fit scheduler pipeline.
It supports three operation modes:

- `full` requests Prepare, Fit, and Post-fit in canonical order.
- `resume` binds a compatible existing run ID and run-manifest SHA-256; accepted
  stages are reused only after their inputs and outputs are rehashed.
- `adopt` validates a separately completed fit, imports it as historical
  provenance, and plans Post-fit with no dependency on the historical Slurm
  job ID. Prepare and Fit are prohibited for this mode.

Run planning with `--mode dry-run`. For an adoption request, the dry-run
prints the source artifacts and checksums, deployment-configuration
compatibility, intended stable registry destination, and Post-fit output root.
It submits no jobs, registers no artifacts, and writes no production run
directory. A blocked provenance check yields no Post-fit job. The request
document is archived by hash with an actual run; the request is rehashed before
dispatch. See [refresh and release framework](refresh-release-framework.md)
for the request schema, adoption rules, and release controls.

The `scripts/manage_model_release_atlas.sh` interface exposes read-only
`reconcile` and `verify-active` actions, plus separately invoked `activate` and
`rollback` actions. Activation is independent of Git merge and scheduler
completion. It requires a complete, checksummed release manifest, an existing
active-state pointer, and caller-supplied compare-and-swap generation and
state SHA-256. No active-state pointer is bootstrapped from the current config
alone because the current W39 fit identity has not been established.

## Canonical storage and release operations

Production execution directories remain under
`/project/disease_ecology/nws-geostat-output/production_runs`; accepted
reporting packages remain under its sibling
`/project/disease_ecology/nws-geostat-output/postfit_acceptance`. The registry
is `production_runs/model_registry`. Applications should follow a validated
release manifest and its product manifest, not a worktree name or Slurm job
ID. Existing run and CHIME package naming conventions remain in place.

An accepted package can be recorded in a new immutable release manifest after
its acceptance summary, source run, historical Fit job, and product manifest
pass validation:

```bash
./scripts/manage_model_release_atlas.sh \
  --action register-accepted-package \
  --release-manifest /project/disease_ecology/nws-geostat-output/production_runs/<run-id>/model-release.yml \
  --accepted-package /project/disease_ecology/nws-geostat-output/postfit_acceptance/<package> \
  --acceptance-summary /project/disease_ecology/nws-geostat-output/postfit_acceptance/<package>/<summary.yml> \
  --product-manifest /project/disease_ecology/nws-geostat-output/postfit_acceptance/<package>/<manifest.csv>
```

The command writes `model-release-accepted.yml` beside the run manifest. It
does not activate the release or change the active pointer.

Cleanup review is metadata-only. The inventory must include `path`,
`classification`, `current_references_clear`,
`retained_scientific_results_clear`,
`retained_qualified_provenance_clear`, and
`external_requirements_clear`. The `bytes` and `evidence` columns are
optional. Routine-cleanup classifications are
`FAILED_EXECUTION`, `INCOMPLETE_EXECUTION`, `EXPERIMENTAL_EXECUTION`,
`TEMPORARY_WORKTREE`, `TEMPORARY_CONFIGURATION`,
`SUPERSEDED_WORKING_CONFIGURATION`, `TEMPORARY_ANALYSIS`,
`DEBUGGING_ARTIFACT`, and `GENERATED_TEST_ARTIFACT`.

```bash
./scripts/manage_model_release_atlas.sh \
  --action cleanup-report \
  --candidate-inventory /path/to/reviewed-candidates.csv \
  --report-output /path/to/cleanup-eligibility.csv \
  --as-of 2026-12-02
```

The four checks must each be explicitly true for a routine-cleanup candidate to
be eligible: no current execution, active job, or operational consumer
references the artifact; it contains no unique successful result designated
for retention; it is not needed to reproduce a retained qualified result; and
no applicable external retention requirement prevents disposal. False,
missing, or unrecognized checks leave the candidate unresolved. Successful
qualified results, scientific outputs, source code, regression tests, and
retained evidence are protected. Historical job identifiers and closed
incidents do not block disposition by themselves. `--as-of` sets the report
review date only. The report shows eligibility and estimated recoverable
bytes, and never deletes files.
