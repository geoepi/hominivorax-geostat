# W44 RPI Threshold Readiness

Date: 2026-11-29

## Decision

`RPI_THRESHOLD_NOT_YET_COMPUTED_EXPECTED`

The `NA` recorded in the preserved structural QA is not a failed calculation of
the W44 production threshold. The file
`/project/disease_ecology/nws-geostat-output/production_runs/20261128_235257_7e02c475/structural/qa/canonical_rpi_threshold_audit.csv`
records `status=NOT_SUPPLIED` and states that no canonical unmasked
potential-abundance stack was supplied to that separate comparison audit. Its
reproduced and accepted-metadata threshold fields are therefore `NA`.

The run-specific W44 threshold is a separate value. It is calculated from
same-week observations paired with the temperature-masked structural stack.
The second Post-fit run stopped in the alignment validator before its masked
outputs were written and before reporting began. Its `reporting/` directory is
empty, and no dynamic-threshold or RPI metadata artifact was generated.

## Calculation inputs and control flow

`postfit_reporting_dynamic_rpi_calibration()` in
`R/postfit_reporting.R` requires:

- the completed masked structural raster stack;
- one week key for each stack layer;
- cleaned observations with projected `x` and `y` coordinates; and
- a date or epidemiological year/week for same-week layer matching.

It extracts each observation from its matching week, keeps finite extracted
values, and calculates a type-7 quantile at the configured `cut_quant` of
`0.10`. It stops explicitly if no finite same-week masked prediction is
available. The current implementation does not specify a larger minimum pair
count, so this assessment does not introduce one.

In `scripts/run_pipeline.R`, the masked structural/RPI diagnostic precedes the
reporting stage. `scripts/run_postfit_reporting.R` calls the dynamic
calibration before writing the paired-calibration table and threshold
metadata. The threshold artifact and `rpi_metadata.rds` are written only after
calibration returns successfully. Thus the failed alignment gate prevented
the required masked input from being produced for that run and reporting never
reached threshold calculation or persistence.

No valid W44 dynamic threshold artifact exists elsewhere in the preserved run.
The structural-stage `canonical_rpi_threshold_audit.csv` is only a comparison
against optional canonical unmasked metadata; its warning does not supply or
replace the candidate run's dynamic masked-stack threshold.

## Regression evidence

Focused Atlas tests passed for `test_postfit_reporting.R`, including finite
same-week calibration, preservation of the `0.10` quantile, rejection of
missing projected coordinates, rejection when no finite same-week pairs are
available, and rejection of `NA` or infinite thresholds by the RPI calculation
guard. The test also confirms the finite calibration threshold is passed to
the existing RPI calculation. The full canonical test and real-artifact
alignment results are recorded in
`w44_alignment_correction_validation.md`.

No RPI calculations, threshold substitutions, quantile changes, or reporting
products were run or generated during this diagnosis.

## Remaining limitation

The W44 dynamic threshold cannot be confirmed numerically until a future
authorized Post-fit execution produces the corrected masked stack and
calculates its same-week calibration. The separate canonical-reference audit
will remain unavailable unless its unmasked reference stack and metadata are
provided; that is not a prerequisite for the configured dynamic W44
calibration.
