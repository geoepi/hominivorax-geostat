# W44 Post-fit Recovery Execution Recommendation

Date: 2026-11-29

## Recommendation

For a future, separately authorized attempt, use a new run ID and execute the
complete Post-fit workflow from the registered W44 fit and upstream artifacts.
Use the established adoption path so Prepare and Fit remain historical stages
and are not resubmitted. Rerun the Post-fit sequence from extraction through
reporting under the corrected CRS-aware alignment gate.

This is the lowest-risk option for reproducibility. It creates a complete,
run-scoped record and avoids implementing an unqualified partial-stage reuse
mechanism. The existing fit remains identified by source job `21355414` and
SHA-256 `e9409c37ca88dedb0441d65c184c2c5cae9ca1dcf923aeb52db03bf8e451605c`.

## Option A — Fresh Post-fit execution

Use the registered fit and upstream artifacts with a new run ID. Adoption
validates their identities and provenance, then runs Post-fit as one
orchestrated stage: extraction, production validation, projection,
rasterization, structural reconstruction, temperature masking, RPI
calibration, and reporting.

Advantages:

- Uses the established execution and provenance contract.
- Leaves the two failed historical runs and their outputs unchanged.
- Produces a complete run manifest with all Post-fit outputs bound to one run.
- Does not require Prepare, Fit, or `INLA::inla()`.

Cost:

- Repeats completed extraction, validation, projection, rasterization, and
  structural calculations even though the alignment correction does not
  change their scientific values.

## Option B — Reuse or continue prior Post-fit outputs

The failed run contains completed extraction, validation, projection,
rasterization, and structural products. Several products have manifests and
checksums that can be checked, and the CRS correction is confined to a later
validation predicate. This supports a scientific-validity and artifact
integrity assessment; it does not make the outputs automatically reusable by
the orchestrator.

The repository supports resume across the top-level Prepare, Fit, and Post-fit
stages. Post-fit itself is one stage containing extraction through reporting;
there is no supported checkpoint that imports selected completed Post-fit
substeps into a different run. Continuing the failed run would also reuse its
run-scoped output location. Manually copying files into a new run would bypass
the current orchestration identity and status checks.

For these reasons, Option B is not recommended. The updated artifact reuse
assessment separately reports scientific validity, integrity evidence, and
operational reuse support.

## Preconditions and boundary

Before any future Post-fit submission, confirm the correction is integrated,
the canonical Atlas tests pass, the read-only W44 alignment preflight passes,
and the candidate configuration and registered artifact identities still
match their approved checksums. The production run must calculate its own
same-week masked-stack threshold at quantile `0.10`; the absent threshold in
the failed run must not be filled from a hard-coded value.

This recommendation does not authorize another Post-fit job, raster
generation, acceptance, or activation. No historical run or output is
modified by this assessment.
