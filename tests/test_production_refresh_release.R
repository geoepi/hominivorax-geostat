suppressPackageStartupMessages(library(testthat))

repo_candidates <- unique(c(getwd(), normalizePath(file.path(getwd(), ".."), mustWork = FALSE)))
repo_root <- repo_candidates[file.exists(file.path(repo_candidates, "R", "production_orchestration.R"))][[1L]]
source(file.path(repo_root, "R", "production_orchestration.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "postfit_reporting.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "production_validation_gates.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "production_refresh_release.R"), local = .GlobalEnv)

fixture_hash <- function(path) digest::digest(file = path, algo = "sha256")
fixture_write <- function(path, text = "fixture\n") {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  writeLines(text, path, useBytes = TRUE)
  normalizePath(path, mustWork = TRUE)
}

fixture_write_csv <- function(data, path, ...) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(data, path, ...)
  normalizePath(path, mustWork = TRUE)
}

make_adoption_fixture <- function(metadata_commit = NULL, record_stage1_metadata = TRUE, include_provenance_reconciliation = FALSE) {
  root <- tempfile(pattern = "refresh_adoption_fixture_")
  dir.create(root, recursive = TRUE)
  source_root <- file.path(root, "source")
  output_root <- file.path(root, "production_runs")
  observation_path <- fixture_write(file.path(root, "observations.csv"), c("date,lon,lat", "2024-01-01,-90,30", "2024-01-14,-91,31"))
  environmental_path <- fixture_write(file.path(root, "environmental-identity.yml"), "availability_endpoint: 2024-W03\n")
  formula_reference <- "R/joint_inla_spec.R::make_joint_formula with covariate_registry=null"
  commit <- paste(rep("a", 40L), collapse = "")
  report_commit <- paste(rep("b", 40L), collapse = "")
  metadata_commit <- metadata_commit %||% commit

  artifact_paths <- list(
    stage1 = file.path(source_root, "outputs/stage1/model_inputs.rds"),
    stage1_audit = file.path(source_root, "outputs/stage1/stage1_reuse_audit.csv"),
    stage2 = file.path(source_root, "outputs/stage2/joint_model_inputs.rds"),
    stage2_audit = file.path(source_root, "outputs/stage2/joint_model_preparation_audit.csv"),
    stage3a = file.path(source_root, "outputs/stage3a/joint_inla_build.rds"),
    formula_audit = file.path(source_root, "outputs/validation/formula_audit.csv"),
    fit = file.path(source_root, "outputs/stage3b/joint_model_fit.rds"),
    fit_metadata = file.path(source_root, "outputs/stage3b/joint_model_fit_metadata.rds"),
    fit_stdout = file.path(source_root, "original-refresh-fit-12345.out"),
    fit_stderr = file.path(source_root, "original-refresh-fit-12345.err"),
    fit_health = file.path(source_root, "outputs/stage3b/fit_health.csv"),
    extraction_audit = file.path(source_root, "outputs/extraction/extraction_audit.csv"),
    validation_metrics = file.path(source_root, "outputs/validation/metrics.csv"),
    validation_audit = file.path(source_root, "outputs/validation/validation_audit.csv")
  )
  fixture_write(artifact_paths$stage1, "stage1 artifact\n")
  fixture_write(artifact_paths$stage2, "stage2 artifact\n")
  fixture_write(artifact_paths$stage3a, "stage3a artifact\n")
  fixture_write(artifact_paths$fit, "fit artifact\n")
  fixture_write(artifact_paths$stage2_audit, c("stage,scope,metric,value", "Stage 2,rows,count,2"))
  fixture_write(artifact_paths$validation_metrics, "metric,value\nscore,1\n")
  fixture_write(artifact_paths$fit_stderr, "")

  stage1_checks <- c("reused_stage1_sha256", "approved_observation_checksum", "temporal_window", "original_predictor_schema")
  fixture_write_csv(data.frame(check = stage1_checks, status = "PASS", observed = "ok", expected = "ok"), artifact_paths$stage1_audit, row.names = FALSE)
  formula_checks <- c("fixed_effect_names", "fixed_effect_order", "fixed_effect_count", "no_c1_only_terms", "manifest_free_original_formula", "joint_likelihoods", "fit_not_executed", "frozen_reference_formula_regeneration")
  formula_audit <- data.frame(check = formula_checks, status = "PASS", observed = "ok", expected = "ok", stringsAsFactors = FALSE)
  formula_audit$observed[formula_audit$check == "fixed_effect_count"] <- "16"
  formula_audit$expected[formula_audit$check == "fixed_effect_count"] <- "16 including both tier intercepts"
  fixture_write_csv(formula_audit, artifact_paths$formula_audit, row.names = FALSE)
  fit_health_checks <- c("fit_artifact_exists", "likelihood_families", "fit_completion_status", "fit_internal_ok")
  fixture_write_csv(data.frame(section = "fit_health", check = fit_health_checks, status = "PASS", observed = "ok", expected = "ok"), artifact_paths$fit_health, row.names = FALSE)
  extraction_checks <- c("disjoint_exhaustive_indices", "predictor_layout", "tier_row_counts")
  fixture_write_csv(data.frame(section = "fit", check = extraction_checks, status = "PASS", observed = "ok", expected = "ok"), artifact_paths$extraction_audit, row.names = FALSE)
  validation_checks <- c("stage2_holdout_counts", "holdout_rows_are_test_points", "holdout_response_finite")
  fixture_write_csv(data.frame(section = "inputs", check = validation_checks, status = "PASS", observed = "ok", expected = "ok", blocking = TRUE), artifact_paths$validation_audit, row.names = FALSE)
  fixture_write(artifact_paths$fit_stdout, c(paste0("Original refresh Stage 3B job: 12345"), paste0("Repository: ", commit), "Fit config SHA-256: fixture"))

  identity_path <- file.path(source_root, "config/original/identity.yml")
  stage2_config_path <- file.path(source_root, "config/original/joint_model.yml")
  stage3a_config_path <- file.path(source_root, "config/original/joint_inla.yml")
  fit_config_path <- file.path(source_root, "config/original/joint_inla_fit.yml")
  dir.create(dirname(identity_path), recursive = TRUE, showWarnings = FALSE)
  yaml::write_yaml(list(model = list(identifier = "ORIGINAL_REFRESH_W44_2026", specification_revision = "original_joint_inla_v1", frozen_specification_reference = formula_reference),
                        source = list(observation_sha256 = fixture_hash(observation_path))), identity_path)
  yaml::write_yaml(list(inputs = list(model_inputs = "outputs/stage1/model_inputs.rds"), covariate_manifest = NULL), stage2_config_path)
  yaml::write_yaml(list(inputs = list(joint_model_inputs = "outputs/stage2/joint_model_inputs.rds")), stage3a_config_path)
  yaml::write_yaml(list(inputs = list(stage3a_build = "outputs/stage3a/joint_inla_build.rds")), fit_config_path)
  artifact_paths$config_identity <- identity_path
  artifact_paths$config_stage2 <- stage2_config_path
  artifact_paths$config_stage3a <- stage3a_config_path
  artifact_paths$config_fit <- fit_config_path

  stage1_sha <- fixture_hash(artifact_paths$stage1)
  stage2_sha <- fixture_hash(artifact_paths$stage2)
  stage3a_sha <- fixture_hash(artifact_paths$stage3a)
  fit_sha <- fixture_hash(artifact_paths$fit)
  stage1_metadata_path <- if (isTRUE(record_stage1_metadata)) artifact_paths$stage1 else NA_character_
  metadata <- list(
    provenance = list(
      chain = list(
        stage1 = list(artifact_path = stage1_metadata_path),
        stage2 = list(artifact_path = artifact_paths$stage2, artifact_sha256 = stage2_sha),
        stage3a = list(artifact_path = artifact_paths$stage3a, artifact_sha256 = stage3a_sha, executed_fit = FALSE),
        stage3b = list(config_path = fit_config_path, output_fit = artifact_paths$fit)
      ),
      runtime = list(git_commit = metadata_commit)
    ),
    audit = list(
      fit_status = "success", git_commit = metadata_commit, start_timestamp = "2024-01-01T00:00:00Z", end_timestamp = "2024-01-01T00:01:00Z",
      stage1_artifact_path = stage1_metadata_path, stage2_artifact_path = artifact_paths$stage2,
      stage2_artifact_sha256 = stage2_sha, stage3a_artifact_path = artifact_paths$stage3a,
      stage3a_artifact_sha256 = stage3a_sha, stage3b_config_path = fit_config_path
    )
  )
  saveRDS(metadata, artifact_paths$fit_metadata)

  artifact_manifest_path <- file.path(root, "artifact_manifest.csv")
  inventory <- data.frame(role = names(artifact_paths), path = unname(unlist(artifact_paths)),
    sha256 = vapply(artifact_paths, fixture_hash, character(1L)),
    bytes = vapply(artifact_paths, function(path) as.numeric(file.info(path)$size), numeric(1L)),
    stringsAsFactors = FALSE)
  fixture_write_csv(inventory, artifact_manifest_path, row.names = FALSE, quote = TRUE)

  canonical_path <- file.path(root, "canonical-tests.tsv")
  utils::write.table(data.frame(test_file = "test_fixture.R", status = "PASS", exit_status = 0L),
    canonical_path, sep = "\t", quote = FALSE, row.names = FALSE)
  qualification_report <- fixture_write(file.path(root, "qualification-report.md"), "Final qualification: ORIGINAL_REFRESH_W44_QUALIFIED_WITH_LIMITATIONS\n")
  superseded_qualification_path <- fixture_write(file.path(root, "historical-qualification.json"), "{\"historical\":true}\n")
  qualification_path <- file.path(root, "qualification.json")
  formula_sha <- fixture_hash(artifact_paths$formula_audit)
  provenance_reconciliation_path <- NULL
  if (isTRUE(include_provenance_reconciliation)) {
    provenance_reconciliation_path <- file.path(root, "source-provenance-reconciliation.json")
    tree_id <- paste(rep("c", 40L), collapse = "")
    fixture_reconciliation <- list(
      schema_version = 1L, record_id = "fixture-source-reconciliation-v1",
      fit = list(job_id = "12345", launch_commit = commit, metadata_runtime_commit = metadata_commit,
                 metadata_audit_commit = metadata_commit, launch_commit_recorded_at = "2024-01-01T00:00:00Z",
                 metadata_commit_recorded_at = "2024-01-01T00:00:30Z", audit_start_utc = "2024-01-01T00:00:00Z",
                 audit_end_utc = "2024-01-01T00:01:00Z"),
      comparison = list(
        changed_paths = c("docs/archive/configuration-c-1-2026/assessment.md", "docs/archive/configuration-c-1-2026/summary.csv"),
        documentation_paths = "docs/archive/configuration-c-1-2026/assessment.md",
        archived_scientific_evidence_paths = "docs/archive/configuration-c-1-2026/summary.csv",
        test_only_paths = character(), executable_paths = character(), model_specification_paths = character(),
        configuration_paths = character(), runtime_setting_paths = character(),
        launch_tree_ids = list(R = tree_id, scripts = tree_id, config = tree_id, tests = tree_id),
        metadata_tree_ids = list(R = tree_id, scripts = tree_id, config = tree_id, tests = tree_id),
        fit_relevant_trees_identical = TRUE, model_behavior_changed = FALSE, executable_source_changes = 0L, test_file_changes = 0L,
        configuration_file_changes = 0L, model_definition_changes = 0L, likelihood_or_runtime_setting_changes = 0L,
        classification = "NON_EXECUTABLE_C1_ARCHIVE_ONLY"),
      metadata_discrepancy = "The W44 worktree HEAD was updated during the fit audit window by a commit adding C-1 archive reports only; the model execution commit from the Slurm launch remains authoritative.",
      decision = list(status = "RECONCILED_NON_EXECUTABLE_METADATA_DRIFT", source_identity = "launch_commit",
        governance_mode = "HGE", authorization_basis = "USER_TASK_CONDITIONAL_PROVENANCE_RECONCILIATION",
        production_activation_authorized = FALSE))
    jsonlite::write_json(fixture_reconciliation, provenance_reconciliation_path, auto_unbox = TRUE, pretty = TRUE, digits = NA)
  }
  qualification <- list(
    evidence_schema_version = 2L,
    supersedes = list(path = superseded_qualification_path, sha256 = fixture_hash(superseded_qualification_path)),
    decision_status = "W44_PRODUCTION_PROMOTION_BLOCKED",
    review_date = "2026-11-27",
    historical_model_preservation = list(),
    active_production_snapshot = list(),
    deployment_manifest_reconciliation = list(),
    activation = list(),
    integration = list(),
    candidate_model = list(
      model_id = "ORIGINAL_REFRESH_W44_2026", proposed_production_id = "ORIGINAL_W44_2026_PRODUCTION", active_in_production = FALSE,
      qualification_status = "ORIGINAL_REFRESH_W44_QUALIFIED_WITH_LIMITATIONS",
      formula_identity = "original_joint_inla_v1", formula_reference = list(path = formula_reference, fixed_effect_count_including_intercepts = 16L),
      data_release = list(release_id = "2026-11-13", observations_sha256 = fixture_hash(observation_path), analysis_start_epiweek = "2024-W01", analysis_end_epiweek = "2024-W03"),
      fit = list(slurm_job_id = "12345", artifact_path = artifact_paths$fit, artifact_bytes = file.info(artifact_paths$fit)$size, artifact_sha256 = fit_sha),
      repository = list(fit_source_commit = commit, metadata_runtime_commit = metadata_commit, report_generation_commit = report_commit),
      runtime = list(environment = "fixture"),
      stages = list(list(stage = "1", path = artifact_paths$stage1, sha256 = stage1_sha),
                    list(stage = "2", path = artifact_paths$stage2, sha256 = stage2_sha),
                    list(stage = "3A", path = artifact_paths$stage3a, sha256 = stage3a_sha)),
      supporting_records = c(list(artifact_manifest = "artifact_manifest.csv", formula_audit = "source/outputs/validation/formula_audit.csv", qualification_report = "qualification-report.md"),
        if (is.null(provenance_reconciliation_path)) list() else list(source_provenance_reconciliation = provenance_reconciliation_path)),
      supporting_record_checksums = c(list(artifact_manifest_sha256 = fixture_hash(artifact_manifest_path), formula_audit_sha256 = formula_sha, qualification_report_sha256 = fixture_hash(qualification_report)),
        if (is.null(provenance_reconciliation_path)) list() else list(source_provenance_reconciliation_sha256 = fixture_hash(provenance_reconciliation_path))),
      qualification_evidence = list(fit_health_pass = 4L, fit_health_fail = 0L, extraction_pass = 3L, extraction_fail = 0L,
        validation_pass = 3L, validation_warning = 0L, validation_fail = 0L, tier1_holdouts = 10L, tier2_holdouts = 10L,
        holdout_identity_match_with_c1 = TRUE, tier1_area_weighted_pb_auc = 0.9, tier1_area_weighted_cbi = 0.9,
        tier2_mae = 1, tier2_rmse = 1, tier2_pearson = 0.9, tier2_spearman = 0.9, tier2_calibration_mean_ratio = 1,
        tier2_mae_difference_refreshed_minus_c1 = 0, tier2_mae_difference_interpretation = "fixture",
        limitations = c("fixture limitation"), fit_stderr_inla_experimental_vb_warning_occurrences = 0L,
        fit_stderr_unclassified_warning_lines = 0L, rasters_generated = FALSE, posterior_sampling_performed = FALSE)
    ),
    canonical_tests = list(summary_path = "canonical-tests.tsv", summary_sha256 = fixture_hash(canonical_path))
  )
  jsonlite::write_json(qualification, qualification_path, auto_unbox = TRUE, pretty = TRUE, digits = NA, null = "null")

  execution_config_path <- file.path(root, "production.yml")
  yaml::write_yaml(list(project = list(output_root = output_root), input = list(observations = observation_path),
    temporal = list(start_epiweek = "2024-W01", end_rule = "last_complete_epiweek")), execution_config_path)
  request_path <- file.path(root, "refresh_request.yml")
  request <- list(
    schema_version = 1L, request_id = "fixture-w44", operation = list(mode = "adopt", requested_stages = "postfit", dispatch_authorized = FALSE),
    configuration = list(role = "candidate_execution", path = execution_config_path, sha256 = fixture_hash(execution_config_path),
      identity_id = "ORIGINAL_REFRESH_W44_2026", identity_path = identity_path, identity_sha256 = fixture_hash(identity_path)),
    model = list(candidate_id = "ORIGINAL_REFRESH_W44_2026", production_id = "ORIGINAL_W44_2026_PRODUCTION",
      specification_id = "original_joint_inla_v1", formula_identity = "original_joint_inla_v1"),
    data = list(release_id = "2026-11-13", availability_endpoint = "2024-W03", observations_path = observation_path, observations_sha256 = fixture_hash(observation_path)),
    environmental_data = list(availability_endpoint = "2024-W03", identity_path = environmental_path, identity_sha256 = fixture_hash(environmental_path)),
    covariate_registry = list(identifier = "manifest-free-original", sha256 = NULL, mode = "manifest_free_original", path = NULL),
    analysis = list(start_epiweek = "2024-W01", requested_endpoint = "2024-W03"),
    output = list(root = output_root),
    qualification = list(status = "ORIGINAL_REFRESH_W44_QUALIFIED_WITH_LIMITATIONS", required_gates = c("adoption", "postfit"), evidence_manifest = qualification_path, evidence_manifest_sha256 = fixture_hash(qualification_path)),
    reporting = list(temperature_mask_threshold_c = 16.0, rpi_calibration = "same_week_observation_pairs", rpi_quantile = 0.10,
      required_products = c("structural_potential_abundance_temp_masked", "rpi_dynamic_threshold", "rpi")),
    resume = NULL,
    adoption = list(artifact_manifest = artifact_manifest_path, artifact_manifest_sha256 = fixture_hash(artifact_manifest_path),
      source_fit_job_id = "12345", fit_sha256 = fit_sha, fit_source_commit = commit, report_generation_commit = report_commit,
      provenance_reconciliation = if (is.null(provenance_reconciliation_path)) NULL else list(path = provenance_reconciliation_path, sha256 = fixture_hash(provenance_reconciliation_path)),
      lineage = list(stage1_to_stage2_sha256 = stage1_sha, stage2_to_stage3a_sha256 = stage2_sha, stage3a_to_fit_sha256 = stage3a_sha))
  )
  yaml::write_yaml(request, request_path)
  list(root = root, source_root = source_root, request_path = request_path,
       request = production_release_read_request(request_path, root), inventory_path = artifact_manifest_path,
       artifact_paths = artifact_paths, qualification_path = qualification_path, execution_config_path = execution_config_path,
       observation_path = observation_path, output_root = output_root)
}

make_release_fixture <- function(root, production_id) {
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  write_path <- function(name, text = "release fixture\n") fixture_write(file.path(root, name), text)
  config <- write_path("production.yml", "candidate configuration\n")
  identity <- write_path("identity.yml", "model identity\n")
  evidence <- write_path("qualification.yml", "decision: QUALIFIED\n")
  observation_source <- write_path("observations.csv", "date,lon,lat\n2026-01-01,-90,30\n")
  environmental_identity <- write_path("environmental-identity.yml", "availability_endpoint: 2026-W01\n")
  request_archive <- write_path("refresh_request.yml", "schema_version: 1\nrequest_id: fixture\n")
  fit <- write_path("fit.rds", "fit artifact\n")
  stage1 <- write_path("stage1.rds", "stage1\n")
  stage2 <- write_path("stage2.rds", "stage2\n")
  stage3a <- write_path("stage3a.rds", "stage3a\n")
  run_manifest <- write_path("run_manifest.yml", "run_id: fixture\n")
  report_root <- file.path(root, "reporting")
  product_names <- postfit_reporting_product_names()
  product_paths <- file.path(report_root, "objects", paste0(product_names, ".csv"))
  for (i in seq_along(product_paths)) fixture_write(product_paths[[i]], paste0("product ", i, "\n"))
  product_manifest_path <- file.path(report_root, "metadata", "manifest_fixture.csv")
  dir.create(dirname(product_manifest_path), recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(data.frame(
    logical_product_name = product_names,
    path = file.path("objects", paste0(product_names, ".csv")),
    checksum_sha256 = vapply(product_paths, fixture_hash, character(1L)),
    bytes = vapply(product_paths, function(path) as.numeric(file.info(path)$size), numeric(1L)),
    temperature_variable = ifelse(product_names == "structural_potential_abundance_temp_masked", "mintemp", NA_character_),
    temperature_threshold_celsius = ifelse(product_names == "structural_potential_abundance_temp_masked", 16, NA_real_),
    rpi_threshold_calibration = ifelse(product_names == "rpi", "same-week observation-paired dynamic threshold", NA_character_),
    stringsAsFactors = FALSE), product_manifest_path, row.names = FALSE, na = "")
  product_manifest <- fixture_hash(product_manifest_path)
  manifest <- list(
    schema_version = 1L, status = "READY_FOR_REVIEW", candidate_id = paste0("candidate-", production_id), production_id = production_id,
    specification_id = "original_joint_inla_v1", formula_identity = "original_joint_inla_v1",
    configuration = list(role = "candidate_execution", path = config, sha256 = fixture_hash(config), identity_path = identity, identity_sha256 = fixture_hash(identity)),
    request_archive = list(path = request_archive, sha256 = fixture_hash(request_archive)),
    data = list(observations_path = observation_source, observations_sha256 = fixture_hash(observation_source)),
    environmental_data = list(identity_path = environmental_identity, identity_sha256 = fixture_hash(environmental_identity)),
    covariate_registry = list(identifier = "original_joint_inla_v1", mode = "manifest_free_original", path = NULL, sha256 = NULL),
    qualification = list(scientific_status = "QUALIFIED", evidence_manifest = evidence, evidence_manifest_sha256 = fixture_hash(evidence)),
    gates = list(prepare = "PASS", fit = "PASS", postfit = "PASS"),
    upstream_artifacts = list(stage1 = list(path = stage1, bytes = file.info(stage1)$size, sha256 = fixture_hash(stage1)),
      stage2 = list(path = stage2, bytes = file.info(stage2)$size, sha256 = fixture_hash(stage2)),
      stage3a = list(path = stage3a, bytes = file.info(stage3a)$size, sha256 = fixture_hash(stage3a))),
    fit = list(path = fit, bytes = file.info(fit)$size, sha256 = fixture_hash(fit)),
    run_manifest = list(path = run_manifest, sha256 = fixture_hash(run_manifest)),
    products = list(manifest_path = product_manifest_path, manifest_sha256 = product_manifest),
    reporting = list(temperature_mask_threshold_c = 16, rpi_calibration = "same_week_observation_pairs", required_products = product_names)
  )
  manifest_path <- file.path(root, "model-release.yml")
  yaml::write_yaml(manifest, manifest_path)
  list(manifest_path = manifest_path, config = config, production_id = production_id, product_paths = product_paths)
}

test_that("versioned refresh request modes are strict and full runs preserve Prepare-Fit-Post-fit order", {
  fixture <- make_adoption_fixture()
  request <- fixture$request
  expect_identical(production_release_validate_request(request), "adopt")

  full <- request
  full$operation$mode <- "full"
  full$operation$requested_stages <- c("prepare", "fit", "postfit")
  full["adoption"] <- list(NULL)
  full["resume"] <- list(NULL)
  expect_identical(production_release_validate_request(full), "full")
  full_plan <- production_release_plan(full)
  expect_identical(full_plan$scheduler_stages, c("prepare", "fit", "postfit"))
  expect_identical(full_plan$dependencies[["fit"]], "afterok:<prepare-job-id>")
  expect_identical(full_plan$dependencies[["postfit"]], "afterok:<fit-job-id>")

  invalid <- request
  invalid$operation$requested_stages <- c("fit", "postfit")
  expect_error(production_release_validate_request(invalid), "may not request Prepare or Fit")
  invalid <- request
  invalid$operation$mode <- "ADOPT"
  expect_error(production_release_validate_request(invalid), "operation.mode")
  invalid <- request
  invalid$analysis$requested_endpoint <- "2024-W04"
  expect_error(production_release_validate_request(invalid), "exceeds a declared observation or environmental availability endpoint")
})

test_that("an explicit requested horizon remains fixed when the source has later dates", {
  observations <- data.frame(date = c("2026-11-01", "2026-11-13"), stringsAsFactors = FALSE)
  horizon <- production_orchestration_resolve_requested_horizon(observations, "2022-W01", "2026-W44")
  expect_identical(horizon$resolved_final_complete_epiweek, "2026-W44")
  expect_identical(horizon$resolved_final_complete_week_end, "2026-11-01")
  expect_identical(horizon$raw_max_observation_date, "2026-11-13")
  expect_identical(horizon$observations_excluded_after_final_complete_week, 1L)
})

test_that("resume starts at each first incomplete stage and reuses accepted upstream stages", {
  fixture <- make_adoption_fixture()
  request <- fixture$request
  request$operation$mode <- "resume"
  request$operation$requested_stages <- c("prepare", "fit", "postfit")
  request["adoption"] <- list(NULL)
  request$resume <- list(run_id = "existing-run", manifest_path = "run_manifest.yml", manifest_sha256 = paste(rep("c", 64L), collapse = ""))
  expect_identical(production_release_validate_request(request), "resume")
  expect_identical(production_release_plan(request, list())$scheduler_stages, c("prepare", "fit", "postfit"))
  expect_identical(production_release_plan(request, list(prepare = list(status = "PASS")))$scheduler_stages, c("fit", "postfit"))
  expect_identical(production_release_plan(request, list(prepare = list(status = "PASS"), fit = list(status = "WARNING")))$scheduler_stages, "postfit")
  expect_length(production_release_plan(request, list(prepare = list(status = "PASS"), fit = list(status = "PASS"), postfit = list(status = "PASS")))$scheduler_stages, 0L)
})

test_that("resume artifact validation rejects missing and changed accepted stage artifacts", {
  root <- tempfile(pattern = "resume-artifact-validation-")
  input_dir <- file.path(root, "input")
  stage2_dir <- file.path(root, "stage2")
  stage3a_dir <- file.path(root, "stage3a")
  dir.create(input_dir, recursive = TRUE)
  dir.create(stage2_dir, recursive = TRUE)
  dir.create(stage3a_dir, recursive = TRUE)
  observations <- file.path(input_dir, "observations.csv")
  stage2 <- file.path(stage2_dir, "joint_model_inputs.rds")
  build <- file.path(stage3a_dir, "joint_inla_build.rds")
  writeLines("observations", observations)
  writeLines("stage2", stage2)
  writeLines("build", build)

  contract <- list(
    input = list(observations = observations),
    paths = list(stage2 = stage2_dir, stage3a = stage3a_dir),
    artifact_inputs = list(),
    dynamic_dimensions = list(
      stage2_sha256 = production_release_sha256(stage2),
      build_sha256 = production_release_sha256(build)
    )
  )
  statuses <- list(prepare = list(
    status = "PASS",
    input_artifact = observations,
    input_sha = production_release_sha256(observations),
    output_artifact = build,
    output_sha = production_release_sha256(build)
  ))
  expect_identical(
    production_release_validate_resume_artifacts(contract, statuses)$accepted_stages_rehashed,
    "prepare"
  )

  missing <- statuses
  missing$prepare$output_artifact <- file.path(stage3a_dir, "missing_build.rds")
  expect_error(
    production_release_validate_resume_artifacts(contract, missing),
    "accepted prepare output is missing or not a file"
  )

  writeLines("changed stage2", stage2)
  expect_error(
    production_release_validate_resume_artifacts(contract, statuses),
    "accepted Stage 2 SHA-256 mismatch"
  )
})

test_that("adoption validates checksums, formula, stage lineage, audits, and metadata without loading a fit", {
  fixture <- make_adoption_fixture()
  result <- production_release_validate_adoption(fixture$request, fixture$root, verify_files = TRUE)
  expect_identical(result$outcome, "PASS_WITH_WARNINGS")
  expect_identical(result$fit_provenance$launch_commit, fixture$request$adoption$fit_source_commit)
  expect_true(all(c("stage1", "stage2", "stage3a", "fit", "fit_metadata") %in% names(result$artifact_inputs)))

  wrong_fit <- fixture$request
  wrong_fit$adoption$fit_sha256 <- paste(rep("0", 64L), collapse = "")
  expect_error(production_release_validate_adoption(wrong_fit, fixture$root), "Fit checksum or historical Slurm job identity")

  wrong_upstream <- fixture$request
  wrong_upstream$adoption$lineage$stage2_to_stage3a_sha256 <- paste(rep("1", 64L), collapse = "")
  expect_error(production_release_validate_adoption(wrong_upstream, fixture$root), "Declared direct stage lineage")

  wrong_formula <- fixture$request
  wrong_formula$model$formula_identity <- "different_formula"
  expect_error(production_release_validate_adoption(wrong_formula, fixture$root), "Formula identity")

  wrong_qualification <- fixture$request
  wrong_qualification$qualification$status <- "APPROVED"
  expect_error(production_release_validate_adoption(wrong_qualification, fixture$root), "qualification status does not match")

  wrong_evidence_checksum <- fixture$request
  wrong_evidence_checksum$qualification$evidence_manifest_sha256 <- paste(rep("0", 64L), collapse = "")
  expect_error(production_release_validate_adoption(wrong_evidence_checksum, fixture$root), "Qualification manifest is missing or has a different SHA-256")

  file.remove(fixture$artifact_paths$stage3a)
  expect_error(production_release_validate_adoption(fixture$request, fixture$root), "does not exist|missing")
})

test_that("fit metadata commit mismatch blocks adoption even when Slurm completed", {
  fixture <- make_adoption_fixture(metadata_commit = paste(rep("d", 40L), collapse = ""))
  expect_error(production_release_validate_adoption(fixture$request, fixture$root), "Fit source commit mismatch")
})

test_that("a checksummed non-executable provenance reconciliation preserves both fit commits", {
  metadata_commit <- paste(rep("d", 40L), collapse = "")
  fixture <- make_adoption_fixture(metadata_commit = metadata_commit, include_provenance_reconciliation = TRUE)
  result <- production_release_validate_adoption(fixture$request, fixture$root, verify_files = TRUE)
  expect_identical(result$fit_provenance$launch_commit, fixture$request$adoption$fit_source_commit)
  expect_identical(result$fit_provenance$metadata_runtime_commit, metadata_commit)
  expect_identical(result$fit_provenance$provenance_reconciliation$status, "RECONCILED_NON_EXECUTABLE_METADATA_DRIFT")
  expect_false(result$fit_provenance$provenance_reconciliation$production_activation_authorized %||% FALSE)
  expect_error(production_release_validate_source_reconciliation(
    fixture$request$adoption$provenance_reconciliation, fixture$root, "12345",
    fixture$request$adoption$fit_source_commit, metadata_commit,
    "2024-01-01T00:00:01Z", "2024-01-01T00:01:00Z"),
    "audit timestamps do not match the fit metadata")

  inconsistent_evidence <- jsonlite::fromJSON(fixture$qualification_path, simplifyVector = FALSE)
  inconsistent_evidence$candidate_model$repository$metadata_runtime_commit <- paste(rep("e", 40L), collapse = "")
  jsonlite::write_json(inconsistent_evidence, fixture$qualification_path, auto_unbox = TRUE, pretty = TRUE, digits = NA, null = "null")
  inconsistent_request <- fixture$request
  inconsistent_request$qualification$evidence_manifest_sha256 <- fixture_hash(fixture$qualification_path)
  expect_error(production_release_validate_adoption(inconsistent_request, fixture$root),
    "metadata runtime commit does not match fit metadata")
})

test_that("versioned qualification JSON is strict, complete, checksummed, and preserves the historical record", {
  fixture <- make_adoption_fixture()
  evidence <- production_release_read_qualification_manifest(fixture$qualification_path, fixture$root)
  expect_identical(as.integer(evidence$evidence_schema_version), 2L)
  expect_identical(evidence$candidate_model$qualification_status, "ORIGINAL_REFRESH_W44_QUALIFIED_WITH_LIMITATIONS")

  duplicate_path <- fixture_write(file.path(fixture$root, "duplicate-keys.json"),
    c("{", "  \"candidate_model\": {", "    \"qualification_status\": \"QUALIFIED\",",
      "    \"qualification_status\": \"BLOCKED\"", "  }", "}"))
  expect_error(production_release_read_qualification_manifest(duplicate_path, fixture$root), "Duplicate map key")

  missing_status <- jsonlite::fromJSON(fixture$qualification_path, simplifyVector = FALSE)
  missing_status$candidate_model$qualification_status <- NULL
  missing_status_path <- file.path(fixture$root, "missing-status.json")
  jsonlite::write_json(missing_status, missing_status_path, auto_unbox = TRUE, pretty = TRUE, digits = NA, null = "null")
  expect_error(production_release_read_qualification_manifest(missing_status_path, fixture$root), "missing required fields: qualification_status")

  missing_evidence <- jsonlite::fromJSON(fixture$qualification_path, simplifyVector = FALSE)
  missing_evidence$candidate_model$qualification_evidence <- NULL
  missing_evidence_path <- file.path(fixture$root, "missing-evidence.json")
  jsonlite::write_json(missing_evidence, missing_evidence_path, auto_unbox = TRUE, pretty = TRUE, digits = NA, null = "null")
  expect_error(production_release_read_qualification_manifest(missing_evidence_path, fixture$root), "missing required fields: qualification_evidence")

  historical_path <- file.path(repo_root, "docs", "archive", "original-refresh-w44-2026", "original_refresh_w44_2026_production_manifest.json")
  expect_identical(fixture_hash(historical_path), "eed2d7cda3d8aa562f545b9d9e423e8d3495481d4e2f39626cd92a3da17c9786")
})

test_that("legacy fit metadata may omit Stage 1 path when the checked Stage 2 config supplies that edge", {
  fixture <- make_adoption_fixture(record_stage1_metadata = FALSE)
  result <- production_release_validate_adoption(fixture$request, fixture$root, verify_files = TRUE)
  expect_false(result$fit_provenance$stage1_metadata_reference_recorded)
  expect_identical(result$fit_provenance$stage1_link_source, "verified Stage 2 configuration input and Stage 1 audit")
  expect_match(result$limitations[[2L]], "omits the Stage 1 path")
})

test_that("specification digest classifies refreshes independently of model names", {
  fixture <- make_adoption_fixture()
  descriptor <- list(
    likelihood = list(tier1 = "binomial", tier2 = "nbinomial"),
    fixed_effects = list(order = c("intercept1", "intercept2", "north", "road_dens"), interactions = c("mintemp:soilmoist", "mintemp:leafarea")),
    random_effects = list(tier1 = "spde", tier2 = "spde", temporal = "rw1", livestock = "rw2", shared_field = "estimated_copy"),
    priors = list(spatial_range = c(150, 90), spatial_sigma = c(0.5, 1), temporal = "pc_rw", livestock_sigma = 0.5),
    spatial_temporal = list(grouping = "quarter_index", group_model = "iid", temporal_constraint = TRUE),
    transformations = list(temperature_hinge = 12, dynamic_missing_policy = "fail", livestock_missing_policy = "impute_zero"),
    product_semantics = list(
      temperature_mask_threshold_c = fixture$request$reporting$temperature_mask_threshold_c,
      rpi_calibration = fixture$request$reporting$rpi_calibration,
      rpi_quantile = fixture$request$reporting$rpi_quantile,
      required_products = unlist(fixture$request$reporting$required_products, use.names = FALSE)
    )
  )
  digest <- production_release_specification_digest(descriptor)
  reordered <- descriptor[c("product_semantics", "transformations", "spatial_temporal", "priors", "random_effects", "fixed_effects", "likelihood")]
  expect_identical(production_release_specification_digest(reordered), digest)
  expect_identical(production_release_classify_specification(descriptor, digest)$release_class, "ROUTINE_REFRESH")

  request <- fixture$request
  request$release <- list(
    release_class = "ROUTINE_REFRESH",
    data_release_id = request$data$release_id,
    comparison_specification_id = request$model$specification_id,
    comparison_specification_sha256 = digest,
    specification_descriptor = descriptor,
    specification_sha256 = digest,
    analysis_period = list(start_epiweek = request$analysis$start_epiweek,
                           end_epiweek = request$analysis$requested_endpoint),
    accepted_products_root = file.path(dirname(request$output$root), "postfit_acceptance"),
    previous_release_id = NULL
  )
  expect_identical(production_release_validate_request(request), "adopt")

  revision <- request
  revision$release$specification_descriptor$transformations$temperature_hinge <- 13
  revision$release$specification_sha256 <- production_release_specification_digest(revision$release$specification_descriptor)
  revision$release$release_class <- "MODEL_REVISION"
  revision$model$specification_id <- "original_joint_inla_v2"
  expect_identical(production_release_validate_request(revision), "adopt")
  expect_identical(production_release_classify_specification(
    revision$release$specification_descriptor, digest
  )$release_class, "MODEL_REVISION")

  invalid <- request
  invalid$release$release_class <- "MODEL_REVISION"
  expect_error(production_release_validate_request(invalid), "does not agree with verified scientific specification digests")
  invalid <- request
  invalid$release$specification_sha256 <- paste(rep("0", 64L), collapse = "")
  expect_error(production_release_validate_request(invalid), "does not match its descriptor")
  invalid <- request
  invalid$reporting$rpi_quantile <- 0.20
  expect_error(production_release_validate_request(invalid), "product semantics do not match")
  invalid <- request
  invalid$release$accepted_products_root <- file.path(fixture$root, "reporting-source")
  expect_error(production_release_validate_request(invalid), "canonical postfit_acceptance")
})

test_that("effective specification descriptor includes model structure and transformations", {
  signature <- list(
    formula = "Y ~ -1 + intercept1 + north + f(week_steps, model='rw1')",
    fixed_effect_names = c("intercept1", "north"),
    fixed_effect_formula_order = c("intercept1", "north"),
    fixed_effect_tiers = list(intercept1 = "tier1", north = "tier1"),
    family = c("binomial", "nbinomial"),
    spde_structure = list(tier1 = list(range = 150), tier2 = list(range = 90)),
    shared_field = list(source = "tier1_field", target = "tier2_copy_field"),
    hyperparameter_count = 10L,
    theta_order = c("tier1_field:range", "family:nbinomial:size"),
    effect_structure = list(tier1 = "spde", temporal = "rw1"),
    prior_structure = list(spatial = list(prior = "pc"), temporal = list(model = "rw1"))
  )
  descriptor <- production_release_specification_descriptor_from_signature(
    signature,
    transformations = list(temperature_hinge = 12, livestock_missing_policy = "impute_zero"),
    product_semantics = list(mask_threshold_c = 16, rpi_quantile = 0.10),
    covariate_registry = list(covariates = list(north = list(
      model_term = "north", tier = "tier1", input_section = "static",
      temporal_support = "static", transformation = list(method = "identity", output_column = "north"),
      missing_policy = "fail", reporting_label = "North"
    )))
  )
  expect_true(production_release_is_sha256(production_release_specification_digest(descriptor)))
  expect_identical(descriptor$transformations$covariates$north$transformation$method, "identity")
  expect_false("manifest_sha256" %in% names(descriptor$transformations$covariates$north))
})

test_that("adopted execution IDs use CHIME's timestamp and hexadecimal format", {
  run_id <- production_release_adoption_run_id("adopt-original-refresh-w44-2026-adoption",
                                                as.POSIXct("2026-11-27 23:59:58", tz = "UTC"))
  expect_match(run_id, "^20[0-9]{6}_[0-9]{6}_[0-9a-f]{8}$")
  expect_false(grepl("^adopt-", run_id))
})

test_that("canonical directories preserve accepted products and separate the registry", {
  root <- file.path(tempdir(), "nws-geostat-output", "production_runs")
  paths <- production_release_canonical_directories(root)
  expect_identical(paths$production_runs, normalizePath(root, mustWork = FALSE))
  expect_identical(paths$accepted_products, file.path(dirname(root), "postfit_acceptance"))
  expect_identical(paths$model_registry, file.path(root, "model_registry"))
  expect_false(identical(paths$accepted_products, paths$model_registry))
  expect_error(production_release_canonical_directories(dirname(root)), "production_runs")
})

cleanup_inventory <- function(classification = "FAILED_EXECUTION", n = length(classification),
                             current = rep(TRUE, n), scientific = rep(TRUE, n),
                             provenance = rep(TRUE, n), external = rep(TRUE, n),
                             bytes = rep(1024, n), path = paste0("/archive/candidate-", seq_len(n))) {
  data.frame(
    path = path,
    classification = classification,
    current_references_clear = current,
    retained_scientific_results_clear = scientific,
    retained_qualified_provenance_clear = provenance,
    external_requirements_clear = external,
    bytes = bytes,
    stringsAsFactors = FALSE
  )
}

test_that("cleanup eligibility requires the four disposition checks and is report-only", {
  temporary <- tempfile()
  writeLines("disposable candidate fixture", temporary)
  on.exit(unlink(temporary), add = TRUE)

  candidates <- cleanup_inventory(
    classification = c("FAILED_EXECUTION", "INCOMPLETE_EXECUTION", "EXPERIMENTAL_EXECUTION"),
    n = 3L
  )
  candidates$path[[1L]] <- temporary
  candidates$retention_start_date <- c("2030-01-01", "2020-01-01", NA)
  candidates$subsequent_qualified_refreshes <- c(0L, 99L, NA)
  candidates$historical_job_references <- c("closed-job-1", "closed-job-2", "none")
  candidates$closed_incident_ids <- c("incident-1", "none", "incident-3")

  before <- file.exists(temporary)
  report <- production_release_cleanup_eligibility(candidates, as_of = as.Date("2026-12-02"))
  expect_identical(report$cleanup_eligible, c(TRUE, TRUE, TRUE))
  expect_identical(report$disposition, rep("ELIGIBLE_ROUTINE_CLEANUP", 3L))
  expect_identical(report$estimated_recoverable_bytes, c(1024, 1024, 1024))
  expect_identical(report$reviewed_on, rep("2026-12-02", 3L))
  expect_identical(file.exists(temporary), before)
})

test_that("false and unresolved disposition checks block each routine-cleanup class", {
  fields <- c(
    "current_references_clear",
    "retained_scientific_results_clear",
    "retained_qualified_provenance_clear",
    "external_requirements_clear"
  )
  blocked <- do.call(rbind, lapply(fields, function(field) {
    candidate <- cleanup_inventory()
    candidate[[field]] <- FALSE
    candidate
  }))
  unresolved <- do.call(rbind, lapply(fields, function(field) {
    candidate <- cleanup_inventory()
    candidate[[field]] <- "unknown"
    candidate
  }))
  unresolved$current_references_clear[1L] <- "unrecognized"

  blocked_report <- production_release_cleanup_eligibility(blocked)
  unresolved_report <- production_release_cleanup_eligibility(unresolved)
  expect_false(any(blocked_report$cleanup_eligible))
  expect_false(any(unresolved_report$cleanup_eligible))
  expect_true(all(blocked_report$disposition == "UNRESOLVED"))
  expect_true(all(unresolved_report$disposition == "UNRESOLVED"))
  expect_true(all(nzchar(blocked_report$blocking_conditions)))
  expect_true(all(nzchar(unresolved_report$blocking_conditions)))
})

test_that("qualified results, source code, and regression tests remain protected", {
  candidates <- cleanup_inventory(
    classification = c(
      "ROUTINE_REFRESH_SUPERSEDED", "MODEL_REVISION", "QUALIFIED_OUTPUT",
      "SOURCE_CODE", "REGRESSION_TEST"
    ),
    n = 5L
  )
  report <- production_release_cleanup_eligibility(candidates)
  expect_false(any(report$cleanup_eligible))
  expect_identical(report$disposition, rep("PROTECTED", 5L))
  expect_true(all(grepl("protected", report$blocking_conditions, fixed = TRUE)))
})

test_that("unknown classifications stay unresolved and size is only an estimate", {
  candidates <- cleanup_inventory(classification = c("UNCLASSIFIED", "FAILED_EXECUTION", "FAILED_EXECUTION"), n = 3L)
  candidates$bytes <- c(NA, "invalid", 1024)
  candidates$path[[3L]] <- ""
  report <- production_release_cleanup_eligibility(candidates)
  expect_identical(report$disposition, c("UNRESOLVED", "ELIGIBLE_ROUTINE_CLEANUP", "UNRESOLVED"))
  expect_identical(report$cleanup_eligible, c(FALSE, TRUE, FALSE))
  expect_true(is.na(report$estimated_recoverable_bytes[[2L]]))
  expect_match(report$blocking_conditions[[3L]], "artifact path is missing")
})

test_that("cleanup inventory requires explicit review fields and report date does not gate eligibility", {
  candidates <- cleanup_inventory()
  candidates$retention_start_date <- "2099-12-31"
  candidates$subsequent_qualified_refreshes <- 0L
  early <- production_release_cleanup_eligibility(candidates, as_of = as.Date("2020-01-01"))
  late <- production_release_cleanup_eligibility(candidates, as_of = as.Date("2099-12-31"))
  expect_identical(early$cleanup_eligible, TRUE)
  expect_identical(late$cleanup_eligible, TRUE)
  expect_identical(early$reviewed_on, "2020-01-01")
  expect_identical(late$reviewed_on, "2099-12-31")
  expect_error(
    production_release_cleanup_eligibility(candidates[, c("path", "classification")]),
    "required disposition review fields"
  )
})

test_that("production configuration compatibility reports output mismatches", {
  fixture <- make_adoption_fixture()
  compatible <- production_release_configuration_compatibility(fixture$request, fixture$root)
  expect_true(compatible$matches)
  mismatched <- fixture$request
  mismatched$output$root <- file.path(fixture$root, "different-output")
  expect_false(production_release_configuration_compatibility(mismatched, fixture$root)$matches)
})

test_that("adoption plans are post-fit only and never depend on the historical fit job", {
  fixture <- make_adoption_fixture()
  plan <- production_release_plan(fixture$request)
  expect_identical(plan$scheduler_stages, "postfit")
  expect_identical(plan$dependencies[["postfit"]], "none")
  expect_false(plan$historical_fit_is_scheduler_dependency)
  expect_identical(plan$historical_fit_job_id, "12345")
  expect_silent(production_release_assert_adoption_plan(plan))
  bad_plan <- plan
  bad_plan$scheduler_stages <- c("fit", "postfit")
  expect_error(production_release_assert_adoption_plan(bad_plan), "prohibited Prepare or Fit")
  bad_plan <- plan
  bad_plan$dependencies[["postfit"]] <- "afterok:12345"
  expect_error(production_release_assert_adoption_plan(bad_plan), "Historical fit job ID")
})

test_that("accepted-package registration is immutable, canonical, and does not activate", {
  root <- file.path(tempdir(), paste0("accepted_package_fixture_", Sys.getpid()))
  fixture <- make_release_fixture(root, "accepted-model")
  manifest <- yaml::read_yaml(fixture$manifest_path)
  production_runs <- file.path(root, "nws-geostat-output", "production_runs")
  run_root <- file.path(production_runs, "fixture-run")
  dir.create(file.path(run_root, "metadata"), recursive = TRUE)
  run_manifest_path <- file.path(run_root, "metadata", "run_manifest.yml")
  yaml::write_yaml(list(run_id = "fixture-run", job_ids = list(fit = "fixture-fit-job")), run_manifest_path)
  manifest$schema_version <- 2L
  manifest$output_root <- run_root
  manifest$data$release_id <- "2026-11-13"
  manifest$run_manifest <- list(path = run_manifest_path, sha256 = fixture_hash(run_manifest_path))
  manifest$products$manifest_path <- file.path(root, "reporting", "metadata", "manifest_fixture.csv")
  manifest$products$manifest_sha256 <- fixture_hash(manifest$products$manifest_path)
  descriptor <- list(
    likelihood = list(tier1 = "binomial", tier2 = "nbinomial"),
    fixed_effects = list(formula = "Y ~ x", names = c("intercept1", "x"), order = c("intercept1", "x"), tiers = list(tier1 = c("intercept1", "x"))),
    random_effects = list(effects = list(spatial = "spde")),
    priors = list(spatial = "pc"),
    spatial_temporal = list(spatial = "spde", temporal = "rw1"),
    transformations = list(preprocessing = list(temperature_hinge = 12), covariates = NULL),
    product_semantics = list(
      temperature_mask_threshold_c = manifest$reporting$temperature_mask_threshold_c,
      rpi_calibration = manifest$reporting$rpi_calibration,
      rpi_quantile = 0.10,
      required_products = manifest$reporting$required_products
    )
  )
  specification_sha256 <- production_release_specification_digest(descriptor)
  accepted_root <- file.path(root, "nws-geostat-output", "postfit_acceptance")
  manifest$release <- list(
    release_class = "ROUTINE_REFRESH",
    model_specification_id = manifest$specification_id,
    specification_sha256 = specification_sha256,
    specification_descriptor = descriptor,
    comparison_specification_id = manifest$specification_id,
    comparison_specification_sha256 = specification_sha256,
    data_release_id = manifest$data$release_id,
    analysis_period = list(start_epiweek = "2022-W01", end_epiweek = "2026-W44"),
    code_commit = "fixture",
    configuration_sha256 = manifest$configuration$sha256,
    qualification_status = "QUALIFIED",
    fit_artifact = manifest$fit,
    product_categories = manifest$reporting$required_products,
    accepted_products_root = accepted_root,
    accepted_package = list(status = "AWAITING_ACCEPTANCE_REGISTRATION"),
    current_release_status = "QUALIFIED_NOT_ACTIVE",
    previous_release_id = "prior-release"
  )
  manifest_path <- file.path(run_root, "model-release.yml")
  yaml::write_yaml(manifest, manifest_path)

  package <- file.path(accepted_root, "fixture-run")
  product_root <- file.path(package, "objects")
  metadata_root <- file.path(package, "metadata")
  dir.create(product_root, recursive = TRUE)
  dir.create(metadata_root, recursive = TRUE)
  product_names <- as.character(manifest$reporting$required_products)
  product_paths <- vapply(product_names, function(name) fixture_write(file.path(product_root, paste0(name, ".csv")), paste(name, "\n")), character(1L))
  product_manifest_path <- file.path(metadata_root, "manifest_fixture.csv")
  utils::write.csv(data.frame(
    logical_product_name = product_names,
    path = file.path("objects", paste0(product_names, ".csv")),
    checksum_sha256 = vapply(product_paths, fixture_hash, character(1L)),
    bytes = vapply(product_paths, function(path) as.numeric(file.info(path)$size), numeric(1L)),
    temperature_variable = ifelse(product_names == "structural_potential_abundance_temp_masked", "mintemp", NA_character_),
    temperature_threshold_celsius = ifelse(product_names == "structural_potential_abundance_temp_masked", 16, NA_real_),
    rpi_threshold_calibration = ifelse(product_names == "rpi", "same-week observation-paired dynamic threshold", NA_character_),
    stringsAsFactors = FALSE
  ), product_manifest_path, row.names = FALSE, na = "")
  manifest_without_eta <- utils::read.csv(product_manifest_path, stringsAsFactors = FALSE)
  manifest_without_eta <- manifest_without_eta[manifest_without_eta$logical_product_name != "tier2_eta_structural", , drop = FALSE]
  manifest_without_eta_path <- file.path(metadata_root, "manifest_missing_eta.csv")
  utils::write.csv(manifest_without_eta, manifest_without_eta_path, row.names = FALSE, na = "")
  expect_error(
    production_release_validate_product_manifest(manifest_without_eta_path, manifest$reporting),
    "tier2_eta_structural"
  )
  summary_path <- file.path(metadata_root, "acceptance-summary.yml")
  yaml::write_yaml(list(status = "ACCEPTED", source_run_id = "fixture-run",
                        fit_job_id = "fixture-fit-job"), summary_path)

  registered <- production_release_register_accepted_package(
    manifest_path, package, summary_path, product_manifest_path
  )
  expect_identical(registered$status, "QUALIFIED_NOT_ACTIVE")
  expect_true(file.exists(registered$path))
  accepted_manifest <- production_release_read_model_manifest(registered$path, verify_artifact = FALSE)$manifest
  expect_identical(accepted_manifest$release$accepted_package$status, "ACCEPTED")
  expect_identical(accepted_manifest$release$accepted_package$path, normalizePath(package))
  outside_path <- file.path(root, "outside-accepted-manifest.yml")
  expect_error(production_release_register_accepted_package(
    manifest_path, package, summary_path, product_manifest_path, output_path = outside_path
  ), "must remain inside its execution run directory")
  expect_false(file.exists(outside_path))
})

test_that("registry copy is checksum verified, immutable, idempotent, and preserves source artifacts", {
  root <- tempfile(pattern = "model_registry_fixture_")
  dir.create(root)
  source <- fixture_write(file.path(root, "source", "fit.rds"), "historical fit\n")
  source_sha <- fixture_hash(source)
  artifact <- list(fit = list(path = source, sha256 = source_sha, bytes = file.info(source)$size))
  target <- file.path(root, "registry", "model-v1")
  first <- production_release_copy_bundle(artifact, target)
  expect_false(first$reused)
  expect_identical(fixture_hash(source), source_sha)
  expect_identical(fixture_hash(first$artifacts$fit$path), source_sha)
  second <- production_release_copy_bundle(artifact, target)
  expect_true(second$reused)
  expect_identical(second$manifest_sha256, first$manifest_sha256)

  legacy_manifest <- yaml::read_yaml(first$manifest)
  legacy_manifest$artifacts$fit$bytes <- as.numeric(artifact$fit$bytes) - 2
  production_release_atomic_yaml(legacy_manifest, first$manifest, replace = TRUE)
  legacy_manifest_sha <- fixture_hash(first$manifest)
  third <- production_release_copy_bundle(artifact, target)
  expect_true(third$reused)
  expect_identical(as.numeric(third$artifacts$fit$bytes), as.numeric(artifact$fit$bytes))
  expect_identical(fixture_hash(first$manifest), legacy_manifest_sha)

  changed <- fixture_write(file.path(root, "source", "different.rds"), "different fit\n")
  changed_bundle <- list(fit = list(path = changed, sha256 = fixture_hash(changed), bytes = file.info(changed)$size))
  expect_error(production_release_copy_bundle(changed_bundle, target), "differs for artifact")
  partial_target <- file.path(root, "registry", "partial")
  partial <- list(valid = artifact$fit, missing = list(path = file.path(root, "missing.rds"), sha256 = source_sha, bytes = 1))
  expect_error(suppressWarnings(production_release_copy_bundle(partial, partial_target)), "Failed to stage model artifact")
  expect_false(dir.exists(partial_target))
  expect_identical(fixture_hash(source), source_sha)
})

test_that("registry manifest serialization preserves exact large byte counts", {
  root <- tempfile(pattern = "precise_registry_manifest_")
  dir.create(root)
  path <- file.path(root, "manifest.yml")
  byte_count <- 6634772026

  production_release_atomic_yaml(
    list(artifacts = list(fit = list(bytes = byte_count))),
    path,
    replace = FALSE,
    precision = 17
  )

  parsed <- yaml::read_yaml(path)
  expect_identical(as.numeric(parsed$artifacts$fit$bytes), as.numeric(byte_count))
})

test_that("canonical registry references avoid a second durable payload", {
  root <- tempfile(pattern = "model_registry_reference_fixture_")
  production_root <- file.path(root, "production_runs")
  source <- fixture_write(file.path(production_root, "20261127_190000_aaaaaaaa", "stage3b", "fit.rds"), "large fit fixture\n")
  target <- file.path(production_root, "model_registry", "model-v1")
  artifact <- list(fit = list(path = source, sha256 = fixture_hash(source),
                              bytes = file.info(source)$size, storage_policy = "reference"))
  first <- production_release_copy_bundle(artifact, target, production_root = production_root)
  expect_identical(first$storage_policy, "reference")
  expect_identical(first$artifacts$fit$storage_type, "reference")
  expect_identical(normalizePath(first$artifacts$fit$path), normalizePath(source))
  expect_false(file.exists(file.path(target, "fit", basename(source))))
  second <- production_release_copy_bundle(artifact, target, production_root = production_root)
  expect_true(second$reused)
  external <- fixture_write(file.path(root, "development", "fit.rds"), "external fit\n")
  external_bundle <- list(fit = list(path = external, sha256 = fixture_hash(external),
                                     bytes = file.info(external)$size, storage_policy = "reference"))
  expect_error(production_release_copy_bundle(external_bundle, file.path(production_root, "model_registry", "bad"),
                                               production_root = production_root),
               "restricted to existing artifacts under canonical production_runs")
})

test_that("release activation and rollback are atomic, compare-and-swap guarded, and append audited history", {
  skip_on_os("windows")
  root <- tempfile(pattern = "model_activation_fixture_")
  dir.create(root)
  old_release <- make_release_fixture(file.path(root, "old"), "old-model")
  new_release <- make_release_fixture(file.path(root, "new"), "new-model")
  active_path <- file.path(root, "secure-config", "active-release.yml")
  dir.create(dirname(active_path), recursive = TRUE)
  initial <- list(schema_version = 1L, generation = 1L, production_id = "old-model", candidate_id = "candidate-old-model",
    manifest_path = old_release$manifest_path, manifest_sha256 = fixture_hash(old_release$manifest_path),
    configuration_path = old_release$config, configuration_sha256 = fixture_hash(old_release$config), event_id = "bootstrap")
  production_release_atomic_yaml(initial, active_path, replace = FALSE)
  initial_state <- yaml::read_yaml(active_path)
  initial_sha <- fixture_hash(active_path)
  events <- file.path(root, "activation-events")

  activated <- production_release_activate(active_path, new_release$manifest_path, initial_state$generation, initial_sha, events)
  expect_identical(activated$production_id, "new-model")
  activation_event <- activated$event_path
  activation <- yaml::read_yaml(activation_event)
  expect_identical(activation$previous_state$production_id, "old-model")
  expect_identical(production_release_verify_active(active_path)$status, "PASS")
  discovered <- production_release_discover_active(active_path)
  expect_identical(discovered$status, "ACTIVE_RELEASE_VERIFIED")
  expect_identical(discovered$production_id, "new-model")
  expect_identical(fixture_hash(active_path), production_release_sha256(active_path))

  active_state <- yaml::read_yaml(active_path)
  active_sha <- fixture_hash(active_path)
  rolled_back <- production_release_rollback(active_path, activation_event, active_state$generation, active_sha, events)
  expect_identical(rolled_back$production_id, "old-model")
  expect_identical(yaml::read_yaml(active_path)$generation, 3L)
  expect_identical(yaml::read_yaml(activation_event)$action, "ACTIVATED")
  expect_true(length(list.files(events, pattern = "^rollback-.*\\.yml$")) == 1L)
  expect_true(file.exists(new_release$product_paths[[1L]]))
})

test_that("activation verification failure restores the prior pointer and records failure", {
  skip_on_os("windows")
  root <- tempfile(pattern = "model_activation_failure_fixture_")
  old_release <- make_release_fixture(file.path(root, "old"), "old-model")
  new_release <- make_release_fixture(file.path(root, "new"), "new-model")
  active_path <- file.path(root, "secure-config", "active-release.yml")
  dir.create(dirname(active_path), recursive = TRUE)
  old <- list(schema_version = 1L, generation = 4L, production_id = "old-model", candidate_id = "candidate-old-model",
    manifest_path = old_release$manifest_path, manifest_sha256 = fixture_hash(old_release$manifest_path),
    configuration_path = old_release$config, configuration_sha256 = fixture_hash(old_release$config), event_id = "bootstrap")
  production_release_atomic_yaml(old, active_path, replace = FALSE)
  events <- file.path(root, "events")
  original_verifier <- production_release_verify_active
  assign("production_release_verify_active", function(...) stop("FORCED_VERIFIER_FAILURE", call. = FALSE), envir = .GlobalEnv)
  on.exit(assign("production_release_verify_active", original_verifier, envir = .GlobalEnv), add = TRUE)
  expect_error(production_release_activate(active_path, new_release$manifest_path, 4L, fixture_hash(active_path), events), "prior active release was restored")
  restored <- yaml::read_yaml(active_path)
  expect_identical(restored$production_id, "old-model")
  expect_identical(as.integer(restored$generation), 4L)
  failure_events <- list.files(events, pattern = "^activate-.*\\.yml$", full.names = TRUE)
  expect_length(failure_events, 1L)
  expect_identical(yaml::read_yaml(failure_events[[1L]])$action, "ACTIVATION_FAILED_ROLLED_BACK")
})

test_that("incomplete releases cannot activate", {
  skip_on_os("windows")
  root <- tempfile(pattern = "model_activation_incomplete_fixture_")
  old_release <- make_release_fixture(file.path(root, "old"), "old-model")
  bad_release <- make_release_fixture(file.path(root, "bad"), "bad-model")
  bad_manifest <- yaml::read_yaml(bad_release$manifest_path)
  bad_manifest$gates$postfit <- "FAIL"
  yaml::write_yaml(bad_manifest, bad_release$manifest_path)
  active_path <- file.path(root, "secure-config", "active-release.yml")
  dir.create(dirname(active_path), recursive = TRUE)
  old <- list(schema_version = 1L, generation = 1L, production_id = "old-model", candidate_id = "candidate-old-model",
    manifest_path = old_release$manifest_path, manifest_sha256 = fixture_hash(old_release$manifest_path),
    configuration_path = old_release$config, configuration_sha256 = fixture_hash(old_release$config), event_id = "bootstrap")
  production_release_atomic_yaml(old, active_path, replace = FALSE)
  expect_error(production_release_activate(active_path, bad_release$manifest_path, 1L, fixture_hash(active_path), file.path(root, "events")), "Post-fit gate")
  expect_identical(yaml::read_yaml(active_path)$production_id, "old-model")
})

test_that("adopted artifacts can be registered with dispatch disabled and no stages", {
  fixture <- make_adoption_fixture()
  dir.create(fixture$output_root, recursive = TRUE, showWarnings = FALSE)
  request <- yaml::read_yaml(fixture$request_path)
  request$operation$requested_stages <- character()
  request$operation$artifact_registration_authorized <- TRUE
  request$operation$dispatch_authorized <- FALSE
  yaml::write_yaml(request, fixture$request_path)

  first <- production_release_register_adoption_artifacts(fixture$request_path, fixture$root)
  expect_identical(first$status, "ARTIFACTS_REGISTERED_NO_DISPATCH")
  expect_identical(first$operation_mode, "adopt")
  expect_identical(first$dispatch_authorized, FALSE)
  expect_false(first$reused_existing_registry)
  expect_true(file.exists(first$registry_manifest))
  expect_true(grepl("model_registry/ORIGINAL_W44_2026_PRODUCTION$", first$registry_path))
  expect_identical(list.files(fixture$output_root), "model_registry")

  registry_manifest <- yaml::read_yaml(first$registry_manifest)
  expect_identical(registry_manifest$artifacts$fit$sha256, fixture_hash(fixture$artifact_paths$fit))
  expect_identical(registry_manifest$artifacts$fit$source_path, normalizePath(fixture$artifact_paths$fit))
  expect_identical(registry_manifest$artifacts$fit$path,
                   file.path(first$registry_path, "fit", basename(fixture$artifact_paths$fit)))
  expect_identical(fixture_hash(fixture$artifact_paths$fit),
                   registry_manifest$artifacts$fit$sha256)

  second <- production_release_register_adoption_artifacts(fixture$request_path, fixture$root)
  expect_true(second$reused_existing_registry)
  expect_identical(second$registry_manifest_sha256, first$registry_manifest_sha256)
  expect_identical(list.files(fixture$output_root), "model_registry")
})

test_that("artifact-only adoption registration rejects missing authorization and execution stages", {
  fixture <- make_adoption_fixture()
  request <- yaml::read_yaml(fixture$request_path)
  request$operation$requested_stages <- character()
  yaml::write_yaml(request, fixture$request_path)
  expect_error(production_release_register_adoption_artifacts(fixture$request_path, fixture$root),
               "does not authorize artifact-only registration")
  expect_false(dir.exists(fixture$output_root))

  request$operation$artifact_registration_authorized <- TRUE
  request$operation$requested_stages <- "postfit"
  yaml::write_yaml(request, fixture$request_path)
  expect_error(production_release_read_request(fixture$request_path, fixture$root),
               "request no execution stages")
  expect_false(dir.exists(fixture$output_root))

  request$operation$requested_stages <- character()
  request$operation$dispatch_authorized <- TRUE
  yaml::write_yaml(request, fixture$request_path)
  expect_error(production_release_read_request(fixture$request_path, fixture$root),
               "request no execution stages")
  expect_false(dir.exists(fixture$output_root))
})

make_projection_identity_fixture <- function() {
  fixture <- make_adoption_fixture()
  dir.create(fixture$output_root, recursive = TRUE, showWarnings = FALSE)
  request <- yaml::read_yaml(fixture$request_path)
  request$operation$requested_stages <- character()
  request$operation$artifact_registration_authorized <- TRUE
  request$operation$dispatch_authorized <- FALSE
  yaml::write_yaml(request, fixture$request_path)
  registration <- production_release_register_adoption_artifacts(fixture$request_path, fixture$root)
  registry_manifest <- yaml::read_yaml(registration$registry_manifest)
  build <- list(
    provenance = list(source_artifact = fixture$artifact_paths$stage2,
                      source_artifact_sha256 = fixture_hash(fixture$artifact_paths$stage2)),
    config = list(inputs = list(joint_model_inputs = fixture$artifact_paths$stage2))
  )
  run_root <- file.path(fixture$output_root, "20261128_192153_a0465759")
  metadata_root <- file.path(run_root, "metadata")
  dir.create(metadata_root, recursive = TRUE)
  run_manifest_path <- file.path(metadata_root, "run_manifest.yml")
  artifact_inputs <- lapply(registry_manifest$artifacts, function(record) {
    record[c("path", "bytes", "sha256", "source_path", "storage_type")]
  })
  run_manifest <- list(
    run_id = basename(run_root), operation_mode = "adopt",
    refresh_request = list(mode = "adopt", path = fixture$request_path,
                           sha256 = fixture_hash(fixture$request_path), request_id = request$request_id),
    artifact_storage = list(policy = registration$storage_policy,
                            registry_path = registration$registry_path,
                            registry_manifest = registration$registry_manifest,
                            registry_manifest_sha256 = registration$registry_manifest_sha256),
    artifact_inputs = artifact_inputs
  )
  yaml::write_yaml(run_manifest, run_manifest_path)
  list(fixture = fixture, request = request, registration = registration,
       registry_manifest = registry_manifest, run_manifest = run_manifest,
       run_manifest_path = run_manifest_path, build = build,
       stage2_path = registry_manifest$artifacts$stage2$path,
       stage3a_path = registry_manifest$artifacts$stage3a$path)
}

test_that("projection accepts a canonical copy only when qualified lineage and registry identity agree", {
  fixture <- make_projection_identity_fixture()
  original <- production_release_validate_stage2_projection_identity(
    fixture$fixture$artifact_paths$stage2, fixture$fixture$artifact_paths$stage3a,
    fixture$build, repo_root = fixture$fixture$root
  )
  expect_identical(original$verification, "DECLARED_PATH_MATCH")

  registered <- production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    run_manifest_path = fixture$run_manifest_path, repo_root = fixture$fixture$root
  )
  expect_identical(registered$verification, "REGISTERED_COPY_VERIFIED")
  expect_identical(registered$historical_source_path, normalizePath(fixture$fixture$artifact_paths$stage2))
  expect_identical(registered$registered_artifact_path, normalizePath(fixture$stage2_path))
  expect_identical(registered$stage2_sha256, fixture_hash(fixture$fixture$artifact_paths$stage2))
})

test_that("projection rejects unregistered, altered, or unanchored Stage 2 copies", {
  fixture <- make_projection_identity_fixture()
  expect_error(production_release_validate_stage2_projection_identity(
    file.path(fixture$fixture$root, "missing-stage2.rds"), fixture$stage3a_path,
    fixture$build, fixture$run_manifest_path, fixture$fixture$root
  ))
  alternate <- fixture_write(file.path(fixture$fixture$root, "alternate-stage2.rds"), "alternate\n")
  expect_error(production_release_validate_stage2_projection_identity(
    alternate, fixture$stage3a_path, fixture$build, fixture$run_manifest_path, fixture$fixture$root
  ), "not the registered qualified artifact")

  writeLines("wrongx artifact\n", fixture$stage2_path)
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "SHA-256 mismatch")
})

test_that("projection rejects missing registry evidence and incorrect release locations", {
  fixture <- make_projection_identity_fixture()
  unlink(fixture$registration$registry_manifest)
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "missing or not a file")

  fixture <- make_projection_identity_fixture()
  manifest <- yaml::read_yaml(fixture$run_manifest_path)
  manifest$artifact_storage$registry_path <- file.path(fixture$fixture$output_root, "model_registry", "OTHER_RELEASE")
  yaml::write_yaml(manifest, fixture$run_manifest_path)
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "wrong release identity")
})

test_that("projection rejects registry byte mismatches and storage outside canonical roots", {
  fixture <- make_projection_identity_fixture()
  registry <- yaml::read_yaml(fixture$registration$registry_manifest)
  registry$artifacts$stage2$bytes <- as.numeric(registry$artifacts$stage2$bytes) + 1
  yaml::write_yaml(registry, fixture$registration$registry_manifest)
  manifest <- yaml::read_yaml(fixture$run_manifest_path)
  manifest$artifact_storage$registry_manifest_sha256 <- fixture_hash(fixture$registration$registry_manifest)
  yaml::write_yaml(manifest, fixture$run_manifest_path)
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "Registered stage2 identity")

  fixture <- make_projection_identity_fixture()
  manifest <- yaml::read_yaml(fixture$run_manifest_path)
  manifest$artifact_storage$registry_path <- file.path(fixture$fixture$root, "outside-registry")
  yaml::write_yaml(manifest, fixture$run_manifest_path)
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "outside the canonical model registry")
})

test_that("legacy run and registry byte counts allow only anchored serialization rounding", {
  expect_true(production_release_legacy_bytes_compatible(697271350, 697271352))
  expect_true(production_release_legacy_bytes_compatible(2634681800, 2634681832))
  expect_false(production_release_legacy_bytes_compatible(697260000, 697271352))
  expect_false(production_release_legacy_bytes_compatible(2634680000, 2634681832))

  fixture <- make_projection_identity_fixture()
  manifest <- yaml::read_yaml(fixture$run_manifest_path)
  manifest$artifact_inputs$stage2$bytes <- manifest$artifact_inputs$stage2$bytes + 1
  yaml::write_yaml(manifest, fixture$run_manifest_path)
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "Run manifest stage2 identity")
})

test_that("projection rejects conflicting Stage 3A lineage and missing qualified lineage evidence", {
  fixture <- make_projection_identity_fixture()
  bad_build <- fixture$build
  bad_build$provenance$source_artifact_sha256 <- paste(rep("0", 64L), collapse = "")
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, bad_build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "Stage 3A provenance/configuration does not identify")

  fixture <- make_projection_identity_fixture()
  request <- yaml::read_yaml(fixture$fixture$request_path)
  request$adoption$lineage$stage2_to_stage3a_sha256 <- paste(rep("0", 64L), collapse = "")
  yaml::write_yaml(request, fixture$fixture$request_path)
  manifest <- yaml::read_yaml(fixture$run_manifest_path)
  manifest$refresh_request$sha256 <- fixture_hash(fixture$fixture$request_path)
  yaml::write_yaml(manifest, fixture$run_manifest_path)
  expect_error(production_release_validate_stage2_projection_identity(
    fixture$stage2_path, fixture$stage3a_path, fixture$build,
    fixture$run_manifest_path, fixture$fixture$root
  ), "Adoption lineage checksum does not match")
})


make_model_manifest_writer_fixture <- function(registry_mode = "manifest_free_original") {
  root <- tempfile(pattern = "model_manifest_writer_")
  fixture_root <- file.path(root, "fixture")
  fixture <- make_release_fixture(fixture_root, "ORIGINAL_W44_2026_PRODUCTION")
  base <- yaml::read_yaml(fixture$manifest_path)

  output_root <- file.path(root, "nws-geostat-output", "production_runs")
  dir.create(output_root, recursive = TRUE, showWarnings = FALSE)
  canonical <- production_release_canonical_directories(output_root)
  run_root <- file.path(output_root, "writer-fixture")
  metadata_root <- file.path(run_root, "metadata")
  dir.create(metadata_root, recursive = TRUE, showWarnings = FALSE)
  run_manifest_path <- file.path(metadata_root, "run_manifest.yml")
  yaml::write_yaml(list(
    run_id = basename(run_root),
    overall_status = "PASS_WITH_WARNINGS",
    prepare_gate_status = "NOT_RUN",
    fit_gate_status = "NOT_RUN",
    postfit_gate_status = "PASS_WITH_WARNINGS"
  ), run_manifest_path)

  reporting <- list(
    temperature_mask_threshold_c = 16.0,
    rpi_calibration = "same_week_observation_pairs",
    rpi_quantile = 0.10,
    required_products = as.character(base$reporting$required_products)
  )
  descriptor <- list(
    likelihood = list(tier1 = "binomial", tier2 = "nbinomial"),
    fixed_effects = list(
      formula = "Y ~ x", names = c("intercept1", "x"), order = c("intercept1", "x"),
      tiers = list(tier1 = c("intercept1", "x"))
    ),
    random_effects = list(effects = list(spatial = "spde")),
    priors = list(spatial = "pc"),
    spatial_temporal = list(spatial = "spde", temporal = "rw1"),
    transformations = list(preprocessing = list(temperature_hinge = 12), covariates = NULL),
    product_semantics = reporting
  )
  specification_sha256 <- production_release_specification_digest(descriptor)

  covariate_registry <- list(
    identifier = "original_joint_inla_v1",
    mode = registry_mode,
    path = NULL,
    sha256 = NULL
  )
  registered_registry_path <- NULL
  if (identical(registry_mode, "manifest")) {
    registry_dir <- file.path(canonical$model_registry, "ORIGINAL_W44_2026_PRODUCTION")
    dir.create(registry_dir, recursive = TRUE, showWarnings = FALSE)
    source_registry <- fixture_write(file.path(root, "covariate_registry_source.yml"), "registry: fixture\n")
    registered_registry_path <- fixture_write(
      file.path(registry_dir, "covariate_registry.yml"), "registry: fixture\n"
    )
    registry_sha256 <- fixture_hash(registered_registry_path)
    covariate_registry <- list(
      identifier = "fixture-covariate-registry",
      mode = "manifest",
      path = source_registry,
      sha256 = registry_sha256
    )
  }

  request <- list(
    configuration = list(
      role = "candidate_execution",
      path = base$configuration$path,
      sha256 = base$configuration$sha256,
      identity_id = "ORIGINAL_REFRESH_W44_2026",
      identity_path = base$configuration$identity_path,
      identity_sha256 = base$configuration$identity_sha256
    ),
    environmental_data = base$environmental_data,
    covariate_registry = covariate_registry,
    model = list(
      candidate_id = "ORIGINAL_REFRESH_W44_2026",
      production_id = "ORIGINAL_W44_2026_PRODUCTION",
      specification_id = "original_joint_inla_v1",
      formula_identity = "original_joint_inla_v1"
    ),
    data = list(
      release_id = "2026-11-13",
      availability_endpoint = "2026-W44",
      observations_path = base$data$observations_path,
      observations_sha256 = base$data$observations_sha256
    ),
    analysis = list(start_epiweek = "2022-W01", requested_endpoint = "2026-W44"),
    output = list(root = output_root),
    qualification = list(
      status = base$qualification$scientific_status,
      required_gates = c("adoption", "postfit"),
      evidence_manifest = base$qualification$evidence_manifest,
      evidence_manifest_sha256 = base$qualification$evidence_manifest_sha256
    ),
    reporting = reporting,
    release = list(
      release_class = "ROUTINE_REFRESH",
      data_release_id = "2026-11-13",
      comparison_specification_id = "original_joint_inla_v1",
      comparison_specification_sha256 = specification_sha256,
      specification_descriptor = descriptor,
      specification_sha256 = specification_sha256,
      analysis_period = list(start_epiweek = "2022-W01", end_epiweek = "2026-W44"),
      accepted_products_root = canonical$accepted_products,
      previous_release_id = "previous-qualified-release"
    )
  )
  request_path <- file.path(root, "refresh_request.yml")
  yaml::write_yaml(request, request_path)

  artifacts <- base$upstream_artifacts
  artifact_inputs <- list(
    stage1 = artifacts$stage1,
    stage2 = artifacts$stage2,
    stage3a = artifacts$stage3a,
    fit = base$fit,
    config_identity = list(path = base$configuration$identity_path),
    environmental_identity = list(path = base$environmental_data$identity_path),
    qualification_manifest = list(path = base$qualification$evidence_manifest)
  )
  if (!is.null(registered_registry_path)) {
    artifact_inputs$covariate_registry <- list(
      path = registered_registry_path,
      sha256 = fixture_hash(registered_registry_path)
    )
  }

  contract <- list(
    operation_mode = "adopt",
    refresh_request = list(
      document = request,
      path = request_path,
      sha256 = fixture_hash(request_path),
      request_id = "fixture-adopted-model-manifest"
    ),
    refresh_request_archive = base$request_archive,
    adoption_validation = list(outcome = "PASS_WITH_WARNINGS"),
    postfit_gate_status = "PASS_WITH_WARNINGS",
    artifact_inputs = artifact_inputs,
    artifact_storage = list(
      policy = "registered model artifact registry",
      registry_path = if (is.null(registered_registry_path)) file.path(canonical$model_registry, "ORIGINAL_W44_2026_PRODUCTION") else dirname(registered_registry_path),
      registry_manifest = NA_character_,
      registry_manifest_sha256 = NA_character_
    ),
    repository = list(root = fixture_root, git_commit = paste(rep("a", 40L), collapse = "")),
    config = list(path = base$configuration$path, sha256 = base$configuration$sha256),
    input = list(observations = base$data$observations_path, sha256 = base$data$observations_sha256),
    horizon = list(configured_start_epiweek = "2022-W01", resolved_final_complete_epiweek = "2026-W44"),
    paths = list(reporting = file.path(fixture_root, "reporting"), metadata = metadata_root),
    run_root = run_root
  )
  list(
    contract = contract,
    registry_path = registered_registry_path,
    registry_sha256 = if (is.null(registered_registry_path)) NULL else fixture_hash(registered_registry_path)
  )
}

test_that("adopted manifest-free model-release writing does not require a global registry binding", {
  expect_false(exists("covariate_registry", envir = .GlobalEnv, inherits = FALSE))
  fixture <- make_model_manifest_writer_fixture("manifest_free_original")
  written <- production_release_write_model_manifest(fixture$contract)
  validated <- production_release_read_model_manifest(
    written$path, expected_sha256 = written$sha256, verify_artifact = TRUE
  )
  manifest <- validated$manifest

  expect_identical(as.integer(manifest$schema_version), 2L)
  expect_identical(manifest$gates$prepare, "NOT_EXECUTED_BY_THIS_RUN")
  expect_identical(manifest$gates$fit, "NOT_EXECUTED_BY_THIS_RUN")
  expect_identical(manifest$gates$adoption, "PASS_WITH_WARNINGS")
  expect_identical(manifest$gates$postfit, "PASS_WITH_WARNINGS")
  expect_identical(manifest$covariate_registry$mode, "manifest_free_original")
  expect_null(manifest$covariate_registry$path)
  expect_null(manifest$covariate_registry$sha256)
  products <- production_release_validate_product_manifest(
    manifest$products$manifest_path, manifest$reporting
  )
  expect_identical(as.integer(products$product_count), 18L)
})

test_that("adopted model-release writing preserves the registered covariate registry identity", {
  expect_false(exists("covariate_registry", envir = .GlobalEnv, inherits = FALSE))
  fixture <- make_model_manifest_writer_fixture("manifest")
  written <- production_release_write_model_manifest(fixture$contract)
  validated <- production_release_read_model_manifest(
    written$path, expected_sha256 = written$sha256, verify_artifact = TRUE
  )
  registry <- validated$manifest$covariate_registry

  expect_identical(registry$mode, "manifest")
  expect_identical(registry$path, normalizePath(fixture$registry_path, mustWork = TRUE))
  expect_identical(registry$sha256, fixture$registry_sha256)
  products <- production_release_validate_product_manifest(
    validated$manifest$products$manifest_path, validated$manifest$reporting
  )
  expect_identical(as.integer(products$product_count), 18L)
})

test_that("adopted model-release writing rejects failed gates and immutable overwrite", {
  fixture <- make_model_manifest_writer_fixture("manifest_free_original")
  failed_adoption <- fixture$contract
  failed_adoption$adoption_validation$outcome <- "FAIL"
  expect_error(
    production_release_write_model_manifest(failed_adoption),
    "Adoption validation did not pass"
  )

  failed_postfit <- fixture$contract
  failed_postfit$postfit_gate_status <- "FAIL"
  expect_error(
    production_release_write_model_manifest(failed_postfit),
    "Post-fit gate did not pass"
  )

  manifest_path <- file.path(fixture$contract$run_root, "model-release.yml")
  writeLines("preserve-existing-release", manifest_path)
  expect_error(
    production_release_write_model_manifest(fixture$contract),
    "Refusing to overwrite immutable file"
  )
  expect_identical(readLines(manifest_path, warn = FALSE), "preserve-existing-release")
})
