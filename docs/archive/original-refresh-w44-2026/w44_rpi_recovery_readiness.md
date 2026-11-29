# W44 RPI recovery readiness

Date: 2026-11-29

## Decision

W44_RECOVERY_READINESS = COMPLETE_WITH_LIMITATIONS

The demonstrated cause of the third-run calibration failure is corrected and the corrected extraction was checked against the preserved W44 rasters. There are 154,926 finite same-week masked values, so the existing type-7 0.10 quantile is computable as 0. The quantile is diagnostic only; no production threshold, RPI raster, accepted package, or candidate release was created.

The zero threshold follows from 20,921 finite masked zeros (12.7% of observations). Zeros remain finite calibration values under the existing contract. The existing RPI calculation uses strict value > threshold, so zero-valued cells do not count as exceedances when the diagnostic quantile is zero. No calibration or RPI rule was changed.

## Remaining limitations

- 8,873 observations with matched weeks did not yield finite same-week values; 937 observations inside the reference raster support were missing in their actual week. The 968 observations after 2026-W44 were excluded by the established horizon.
- The read-only diagnostic used a 1 CPU / 32 GiB allocation and peaked at 9,861,500 KiB. That is evidence for the diagnostic only, not a resource qualification for full Post-fit. The failed third Post-fit peaked at approximately 75.8 GiB.
- Project-specific remaining storage quota is not established. Existing filesystem/usage evidence supported this bounded audit, but it does not establish remaining quota for a full production output set. Do not repeat privileged quota probes; obtain any future storage evidence only through existing read-only project tools.
- The full Post-fit workflow, its storage allocation, and accepted-product validation were not run or qualified here.

A future full Post-fit attempt is technically justified with respect to the diagnosed extraction defect, conditional on a fresh read-only storage and operational preflight and separate authorization. It is not authorized by this task.

W44_POSTFIT_FOURTH_EXECUTION = NOT_AUTHORIZED

W44_CANDIDATE_ACCEPTANCE = NOT_ATTEMPTED

W44_PRODUCTION_ACTIVATION = NOT_ATTEMPTED
