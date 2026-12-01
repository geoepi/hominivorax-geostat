# Running the production workflow

## Configure one run

Copy the tracked template to a private deployment file:

```bash
cp config/production.example.yml config/production.yml
```

Edit `config/production.yml` to select the observation CSV, study boundary,
template raster, static covariate rasters, and analysis window. The CSV must
contain `date`, `lon`, and `lat` columns. Set both `temporal.start_epiweek` and
`temporal.end_epiweek` in `YYYY-Www` form for an ordinary production run. The
alternate `temporal.end_rule: last_complete_epiweek` is available when an
operator explicitly chooses the latest complete week in the selected CSV.
Set only one endpoint field.

The weekly environmental products are read from the fixed local root
`/project/disease_ecology/cds-datagrab-output/data/production`. The workflow
checks product coverage and provenance there; it does not retrieve data. Keep
the approved spatial references distinct: observations and geographic output
use EPSG:4326, environmental rasters retain the CRS recorded in each source,
and model coordinates use:

```text
+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs
```

The tracked model-stage specifications are read-only inputs. The orchestrator
generates run-specific stage configs under `metadata/generated_configs/`; do
not edit those generated files.

## Review and submit

On Atlas, use the canonical runtime wrapper. A dry run validates the selected
configuration and prints the stage plan without submitting jobs:

```bash
./scripts/submit_full_pipeline.sh --config /path/to/production.yml --dry-run
```

Submit the ordinary Prepare → Fit → Post-fit run after reviewing that plan:

```bash
./scripts/submit_full_pipeline.sh --config /path/to/production.yml
```

The run does not require a refresh request, fit adoption, artifact registration,
or release activation. Prepare builds Stages 1–3A and runs the pre-fit gate. Fit
runs Stage 3B and the fit-health gate. Post-fit creates extraction,
validation, projection, raster, structural, temperature-masked, RPI, and
reporting outputs, then runs the post-fit gate.

## Check results

The run directory is printed at submission and contains:

| Purpose | Location |
| --- | --- |
| Run, source, CRS, and model provenance | `metadata/run_manifest.yml` |
| Final status and qualification | `metadata/production_summary.yml` |
| Stage statuses and gate audits | `metadata/status_*.yml`, `metadata/` |
| Model diagnostics and logs | `fit_health/`, `logs/` |
| Holdout validation | `extraction/`, `validation/` |
| Predictions and rasters | `projection/`, `raster/` |
| Structural products and RPI | `structural/`, `masked_structural_rpi/`, `reporting/` |

`PASS` means required checks passed. `PASS_WITH_WARNINGS` means required
checks passed with non-blocking findings; review those findings before use.
`FAIL` means a blocking check failed. A run is recorded as
`HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED` only after Prepare, Fit, and Post-fit
gates all pass; warnings remain visible in the qualification outcome. The
qualification status does not set an active model pointer.

## Resume an incomplete run

Use the same private config and run ID so the manifest, source files, and
generated stage configs can be checked against their recorded identities:

```bash
./scripts/submit_full_pipeline.sh \
  --config /path/to/production.yml \
  --resume <run_id>
```

See the [production orchestration guide](developer/production-orchestration.md)
for stage ranges and scheduler behavior. See the
[Atlas deployment guide](developer/atlas-deployment.md) for canonical code,
configuration, runtime, and output paths.
