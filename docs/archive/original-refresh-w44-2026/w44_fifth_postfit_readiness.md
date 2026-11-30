# W44 fifth Post-fit readiness

**Decision timestamp:** 2026-11-30 03:35:50 UTC

## Decision

**W44 is ready for a separately authorized fifth Post-fit execution using the v4 successor configuration.** This qualification does not authorize dispatch. The v4 request used here is explicitly no-dispatch and artifact registration is disabled.

## Readiness evidence

- Root cause was isolated to a relative boundary path in the public example preprocessing config. The corrected secure preprocessing file supplies the authoritative absolute Atlas boundary.
- The immutable v4 candidate and request are bound by their recorded checksums. The original candidate and W39 production configuration checksums are unchanged.
- The authoritative boundary's checksum, layer, feature count, geometry validity, and custom CRS were verified.
- Registered Stage 1–3A and fit identities match the qualified W44 registry. The observation file matches the approved release SHA-256 and W44 endpoint.
- The repository's preprocessing validator accepted the v4 file with required Atlas inputs. The effective reporting arguments were constructed directly from the canonical `run_pipeline.R` expression and contain the correct boundary, observations, registered fit/build/Stage 2 artifacts, W44 dimensions, 16.0 C mask, and 0.10 RPI quantile.
- The complete input inventory records which paths are active for Post-fit and which are Prepare-only. No active Post-fit argument resolves through a public example path, nonexistent private relative path, W39 source, or unrelated worktree.
- Focused production orchestration and refresh/release tests exited 0 with no failures. The canonical adoption dry-run returned `PASS_WITH_WARNINGS`, planned only Post-fit, submitted zero jobs, performed no artifact registration, and created no run directory.
- The Atlas queue was empty before and after the dry-run. All four failed W44 run directories remain present; the v4 configuration identity is absent from their metadata.

## Warnings and limits

The dry-run reports the existing incomplete final line in the W44 source-provenance reconciliation JSON. The Atlas runtime also reports sf/terra GEOS compile/runtime version warnings and a local-RTC warning; the spatial runtime preflight passed. These warnings are recorded, not suppressed.

No production reporting stage ran, so RPI threshold/classification, raster outputs, reporting QA, product integrity, scientific interpretation, and package acceptance remain untested by this configuration qualification. The dynamic threshold remains unset in configuration. No fifth execution, candidate acceptance, or activation occurred.

## Independent classifications

| Classification | Result |
| --- | --- |
| `W44_CONFIG_ROOT_CAUSE` | `IDENTIFIED_AND_CORRECTED` |
| `W44_AUTHORITATIVE_BOUNDARY` | `PASS` |
| `W44_PREPROCESSING_CONFIG_VERSIONED` | `PASS` — v4, immutable path and checksum |
| `W44_SUCCESSOR_CANDIDATE_CONFIG` | `PASS` — parent preserved; successor binds v4 preprocessing |
| `W44_EFFECTIVE_REPORTING_ARGUMENTS` | `PASS` — exact absolute boundary and registered artifacts |
| `W44_EXTERNAL_INPUT_INVENTORY` | `PASS_WITH_WARNINGS` — all required inputs resolved; runtime/provenance warnings retained |
| `W44_SCIENTIFIC_CONFIGURATION_IDENTITY` | `PASS` — original model/release and scientific settings retained |
| `W44_NO_JOB_PREFLIGHT` | `PASS_WITH_WARNINGS` — zero jobs and no run directory |
| `W44_FIFTH_EXECUTION_READINESS` | `READY_FOR_SEPARATE_AUTHORIZATION` |
| `W44_FIFTH_POSTFIT_EXECUTION` | `NOT_AUTHORIZED` |
| `W44_CANDIDATE_ACCEPTANCE` | `NOT_ATTEMPTED` |
| `W44_PRODUCTION_ACTIVATION` | `NOT_ATTEMPTED` |

A future execution must use a newly reviewed dispatch request bound to the v4 candidate. This no-dispatch request must not be repurposed by editing it in place.
