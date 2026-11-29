# W44 Post-fit failure finalization and runtime assessment

Date: 2026-11-29

## Historical failure

The preserved adopted run 20261129_202736_0fe1ec53 recorded Slurm job 21364123 as failed and wrote a failed Post-fit stage status, but its top-level manifest stayed SUBMITTED with postfit_gate_status=NOT_RUN. At the failing code path, stage_postfit() wrote status_postfit.yml and rethrew the error without updating the run manifest terminal state. This was a separate provenance defect from the CRS extraction failure.

The historical run manifest, stage status, logs, and outputs were not rewritten.

## Finalization correction

The Post-fit terminal-state helper now sets the stage gate and overall status from the observed outcome. On failure it records FAIL, an adopted or pipeline failure execution state, the failure message, the Slurm job ID, and UTC end time, then writes the top-level manifest. The stage status is written first. The successful path writes its completed terminal state before the final summary and manifest. No failure path writes an accepted-product state or fabricates a release.

Regression tests cover both terminal outcomes. They verify that failed adopted execution retains source-fit job 21355414 and failed Post-fit job 21364123 provenance, sets ADOPTED_POSTFIT_FAILED, preserves the failure reason, and leaves Prepare and Fit classified as not executed by the adopting run. The successful adopted path sets ADOPTED_POSTFIT_COMPLETE and retains the same Prepare/Fit semantics.

## Runtime metadata

Runtime identity now records R and INLA package versions, sf/terra/units package versions, and GDAL/GEOS/PROJ runtime versions through sf::sf_extSoftVersion(). INLA is queried through installed package metadata with utils::packageVersion(); no fitted model is loaded and no INLA::inla() call is made for version collection. The existing Atlas module profile, wrapper, repository commit, and environment identity fields remain in place.

Validation used the canonical Atlas R 4.4.3 environment. Runtime versions were R 4.4.3, INLA 25.9.19, sf 1.0.21, terra 1.7.78, units 0.8.7, GEOS 3.12.1, GDAL 3.8.5, and PROJ 9.2.1. The full suite executed 38 test scripts: 22 PASS, 16 WARN, 0 FAIL; the process exited 0. The warnings include existing runtime/deprecation notices and expected negative-path checks. The historical manifest remains preserved as evidence.
