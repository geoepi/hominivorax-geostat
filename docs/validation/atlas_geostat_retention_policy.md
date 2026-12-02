# HGE operational retention policy

Policy revision: 2026-12-02

This policy governs operational retention in the Hominivorax GeoStat (HGE)
project. It supersedes discretionary retention rules introduced during the
W44 refresh and release-framework development. HGE retains successful
scientific results, the reproducibility evidence needed for their intended
use, current source code, and operationally required inputs. HGE does not
routinely retain the history of every development activity.

## Successful qualified executions

Retain the fitted models, essential inputs or stable input references,
scientific outputs, validation results, configuration identity, and
reproducibility provenance needed for the result's intended use. Preserve
independent scientific model identities and the evidence required to reproduce
and compare retained results. Do not replace a fitted artifact in place or
silently alter its provenance.

Retention needed for a publication, funder, data license, institutional
policy, law, contract, or other applicable external data-management obligation
must be followed. Record and distinguish those applicable external
requirements from discretionary HGE governance; do not invent a project
expiration period when no external requirement applies.

## Failed, incomplete, and experimental executions

Failed, incomplete, or experimental executions, superseded working
configurations, temporary analyses, debugging artifacts, and abandoned
worktrees may be retired after confirming all of the following:

1. No current execution, active job, or operational consumer refers to them.
2. They contain no unique successful scientific result designated for
   retention.
3. They are not needed to reproduce a retained qualified result.
4. Their deletion does not violate an applicable external requirement.

These checks protect active dependencies, successful results, reproducibility,
and external obligations. A historical troubleshooting investigation,
root-cause closure, elapsed time, or number of later refreshes is not a
prerequisite for routine disposition.

## Routine lifecycle cleanup

Cleanup is a normal part of completing engineering work. At workflow
completion, retain successful outputs and necessary provenance; remove
disposable failed attempts, temporary worktrees, and generated debugging
material; and consolidate authoritative configuration and documentation
without accumulating redundant historical files.

The implementing engineer is responsible for routine operational cleanup
after the four disposition checks pass. The project owner retains authority
over disposal of scientific outputs and exceptions. Preserve source-code
regression tests that protect current functionality; remove only obsolete or
generated testing artifacts.

The cleanup eligibility report is read-only. It recommends routine cleanup
only for explicitly classified disposable material when all four disposition
checks are affirmatively clear. A false, missing, or unrecognized check leaves
the candidate unresolved. Qualified results, scientific outputs, source code,
regression tests, and retained evidence are protected. The report performs no
deletion. It does not require a replacement artifact unless that artifact is
needed to reproduce a retained qualified result; that need is captured by the
provenance check.

## Evidence and external requirements

The report's `reviewed_on` field records when the eligibility review was
prepared; it does not affect eligibility. Its inventory records the artifact
path, classification, the four disposition checks, and optional size and
supporting evidence. Historical job identifiers, closed incidents, and
historical path references are provenance and do not block cleanup by
themselves. Current references must still be affirmatively cleared.

This policy does not establish a recurring retention-monitoring system,
additional registry, schedule, or administrative approval layer.