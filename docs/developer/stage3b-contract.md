# Stage 3B contract

`scripts/run_joint_inla.R` performs preflight, version checks, and the fit. It writes the fit, audit, metadata, and `joint_model_theta_init.rds` from `fit$mode$theta`. Theta reuse is opt-in and fails closed when verified names/order, formula, family, SPDE, copy-field, effect/prior structure, hyperparameter count, or INLA compatibility metadata are missing or inconsistent. The source Stage 3A checksum is retained as provenance and is not itself a data-identity compatibility gate.

## Fit warning provenance

The September 24, 2026 project handoff classifies the INLA message `iterative process seems to diverge, 'vb.correction' is aborted` as `INLA_EXPERIMENTAL_VB_WARNING`. Retain each exact stderr line, occurrence, source log, and classification in Fit audit provenance and qualification reports.

This warning is nonblocking by itself when the established Fit completion, convergence, numerical, and fit-health criteria pass. It does not waive any existing check: a scheduler failure, unsuccessful fit status, convergence failure, non-finite required output, fit-health failure, or other independent numerical failure remains blocking. Do not modify model settings or repeat fitting solely because this adjudicated warning appears.

Classify Atlas geospatial runtime notices separately as `ATLAS_RUNTIME_WARNING`; retain any other warning-like line as `UNCLASSIFIED_FIT_WARNING` for review. Warning classification records provenance and does not change the established fit-health acceptance criteria.
