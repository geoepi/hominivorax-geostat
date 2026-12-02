suppressPackageStartupMessages(library(testthat))

repo_candidates <- unique(c(getwd(), normalizePath(file.path(getwd(), ".."), mustWork = FALSE)))
repo_root <- repo_candidates[file.exists(file.path(repo_candidates, "R", "production_orchestration.R"))][[1L]]
source(file.path(repo_root, "R", "production_orchestration.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "cds_upstream_provenance.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "postfit_reporting.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "production_validation_gates.R"), local = .GlobalEnv)

testthat::test_that("post-fit gate uses only canonical run-scoped reporting artifact paths", {
  root <- tempfile(pattern = "postfit-reporting-paths-")
  reporting_root <- file.path(root, "reporting")
  run_id <- "w44_path_fixture"
  contract <- list(paths = list(reporting = reporting_root), run_id = run_id)
  paths <- production_gate_postfit_reporting_paths(contract)
  expected <- postfit_reporting_output_paths(reporting_root, run_id)
  testthat::expect_identical(paths$root, expected$root)
  testthat::expect_identical(paths$manifest, expected$manifest)
  testthat::expect_identical(paths$summary, file.path(expected$qa, "reporting_qa_summary.csv"))
  testthat::expect_identical(paths$threshold, file.path(expected$objects, "rpi_dynamic_threshold.rds"))
  testthat::expect_identical(paths$threshold_reproducibility, file.path(expected$qa, "rpi_dynamic_threshold_reproducibility.csv"))
  testthat::expect_identical(paths$rpi_class, file.path(expected$objects, "rpi_class_summary.rds"))
  testthat::expect_identical(paths$metadata, expected$metadata_rds)
  parent_threshold <- file.path(reporting_root, "objects", "rpi_dynamic_threshold.rds")
  dir.create(dirname(parent_threshold), recursive = TRUE)
  writeBin(as.raw(1), parent_threshold)
  testthat::expect_false(file.exists(paths$threshold))
  testthat::expect_match(paths$root, run_id, fixed = TRUE)
})

make_stage2_fixture <- function(path, quarter_groups = 8L, noncontiguous = FALSE) {
  n_weeks <- quarter_groups * 2L
  weeks <- data.frame(
    epiyear = rep(2024L, n_weeks), epiweek = seq_len(n_weeks), time_index = seq_len(n_weeks),
    timestep_2wk = rep(seq_len(ceiling(n_weeks / 2)), each = 2L)[seq_len(n_weeks)],
    quarter_index = rep(seq_len(quarter_groups), each = 2L),
    sixmo_index = rep(seq_len(max(1L, ceiling(quarter_groups / 2))), length.out = n_weeks),
    year_index = 1L, stringsAsFactors = FALSE
  )
  if (noncontiguous) weeks$quarter_index[weeks$quarter_index == quarter_groups] <- quarter_groups + 1L
  grid <- do.call(rbind, lapply(seq_len(n_weeks), function(i) data.frame(
    epiyear = weeks$epiyear[[i]], epiweek = weeks$epiweek[[i]], time_index = i,
    cell_id = 1:2, x = c(0, 1), y = c(0, 1), quarter_index = weeks$quarter_index[[i]],
    stringsAsFactors = FALSE
  )))
  saveRDS(list(prediction_grid = grid, temporal_mapping = weeks), path)
  invisible(path)
}

with_chime_execution_id <- function(value, code) {
  previous <- Sys.getenv("CHIME_EXECUTION_ID", unset = NA_character_)
  on.exit({
    if (is.na(previous)) Sys.unsetenv("CHIME_EXECUTION_ID") else Sys.setenv(CHIME_EXECUTION_ID = previous)
  }, add = TRUE)
  if (is.null(value)) Sys.unsetenv("CHIME_EXECUTION_ID") else Sys.setenv(CHIME_EXECUTION_ID = value)
  force(code)
}

make_production_contract_fixture <- function(repo_root) {
  root <- file.path(tempdir(), paste0("production_orchestration_chime_", as.integer(Sys.time()), "_", sample.int(1000000L, 1L)))
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  observations_path <- file.path(root, "observations.csv")
  utils::write.csv(data.frame(
    date = as.character(as.Date(c("2024-01-01", "2024-01-14"))),
    lon = c(-90, -91), lat = c(30, 31)
  ), observations_path, row.names = FALSE)
  config_path <- file.path(root, "production.yml")
  yaml::write_yaml(list(
    project = list(output_root = file.path(root, "runs")),
    input = list(observations = observations_path),
    temporal = list(start_epiweek = "2024-W01", end_rule = "last_complete_epiweek"),
    stage_configs = list(
      preprocessing = file.path(repo_root, "config", "preprocessing.example.yml"),
      joint_model = file.path(repo_root, "config", "joint_model.example.yml"),
      joint_inla = file.path(repo_root, "config", "joint_inla.example.yml"),
      fit = file.path(repo_root, "config", "joint_inla_fit.example.yml")
    )
  ), config_path)
  list(root = root, config_path = config_path)
}

make_consolidated_production_fixture <- function(repo_root, end_epiweek = "2024-W03", observations_name = "observations.csv") {
  root <- tempfile(pattern = "consolidated-production-config-")
  data_root <- file.path(root, "data")
  dir.create(data_root, recursive = TRUE)
  observations_path <- file.path(data_root, observations_name)
  utils::write.csv(data.frame(
    date = as.character(as.Date(c("2024-01-01", "2024-01-14"))),
    lon = c(-90, -91), lat = c(30, 31)
  ), observations_path, row.names = FALSE)
  for (name in c("study_boundary.gpkg", "template.tif", "cattle.tif", "horses.tif", "pigs.tif", "sheep.tif", "goats.tif", "roads.tif", "night.tif")) {
    file.create(file.path(data_root, name))
  }
  static_paths <- c(
    cattle = "data/cattle.tif", horses = "data/horses.tif", pigs = "data/pigs.tif",
    sheep = "data/sheep.tif", goats = "data/goats.tif", road_density = "data/roads.tif",
    night_illumination = "data/night.tif"
  )
  config <- list(
    workflow_config_version = 2L,
    project = list(output_root = "runs"),
    input = list(
      observations = file.path("data", observations_name), observation_mode = "raw",
      study_boundary = "data/study_boundary.gpkg",
      template_raster = "data/template.tif"
    ),
    temporal = list(start_epiweek = "2024-W01", end_epiweek = end_epiweek),
    environmental_data = list(
      root = production_orchestration_environment_root(), retrieval = FALSE,
      static_covariates = as.list(static_paths)
    ),
    spatial = list(
      observation_crs = "EPSG:4326", model_crs = production_orchestration_model_crs(),
      environmental_raster_crs = "from_source_metadata", geographic_output_crs = "EPSG:4326"
    ),
    projection = list(unseen_admin_policy = "fail"),
    scheduler = list(account = "test", partition = "test",
      prepare = list(cpus = 1, mem = "2G", time = "00:10:00"),
      fit = list(cpus = 1, mem = "2G", time = "00:10:00"),
      postfit = list(cpus = 1, mem = "2G", time = "00:10:00"))
  )
  config_path <- file.path(root, "production.yml")
  yaml::write_yaml(config, config_path)
  list(root = root, config_path = config_path, document = config, repo_root = repo_root)
}

test_that("v2 operator configuration drives CDS provenance coverage checks", {
  fixture <- make_consolidated_production_fixture(repo_root)
  contract <- production_orchestration_contract(fixture$config_path, repo_root, run_id = "cds-contract")
  expect_true(cds_upstream_provenance_configured(contract))
  expect_identical(cds_upstream_provenance_dynamic_specs(contract), c(
    mintemp = file.path(production_orchestration_environment_root(), "era5_mintemp", "weekly"),
    soilmoist = file.path(production_orchestration_environment_root(), "era5_soilmoist", "weekly"),
    leafarea = file.path(production_orchestration_environment_root(), "era5_lai_low", "weekly"),
    rhum = file.path(production_orchestration_environment_root(), "agera5_relhum_min", "weekly")
  ))
})

test_that("v2 effective boundary is used by post-fit reporting arguments", {
  fixture <- make_consolidated_production_fixture(repo_root)
  contract <- production_orchestration_contract(fixture$config_path, repo_root, run_id = "effective-boundary")
  boundary <- normalizePath(file.path(fixture$root, "data", "study_boundary.gpkg"))
  expect_identical(contract$settings$stages$preprocessing$inputs$study_boundary, boundary)
  expect_identical(production_orchestration_reporting_boundary_args(contract), c("--boundary", boundary))
})

test_that("generated stage YAML preserves full-precision model initialization values", {
  fixture <- make_consolidated_production_fixture(repo_root)
  contract <- production_orchestration_contract(fixture$config_path, repo_root, run_id = "full-precision-yaml")
  expected_theta <- contract$settings$stages$joint_inla$fit_reference$control_mode$theta
  contract <- production_orchestration_write_stage_configs(contract)
  generated <- yaml::read_yaml(contract$generated_configs$joint_inla)
  expect_identical(generated$fit_reference$control_mode$theta, expected_theta)
})

test_that("explicit stage config paths do not fall back to the repository root", {
  fixture <- make_consolidated_production_fixture(repo_root)
  fixture$document$stage_configs <- list(
    preprocessing = "config/preprocessing.example.yml",
    joint_model = "config/joint_model.example.yml",
    joint_inla = "config/joint_inla.example.yml",
    fit = "config/joint_inla_fit.example.yml"
  )
  yaml::write_yaml(fixture$document, fixture$config_path)
  expect_error(
    production_orchestration_read_config(fixture$config_path, repo_root),
    "Stage config does not exist"
  )
})

test_that("v2 config rejects missing selected file inputs before execution", {
  fixture <- make_consolidated_production_fixture(repo_root)
  unlink(file.path(fixture$root, "data", "roads.tif"))
  expect_error(
    production_orchestration_read_config(fixture$config_path, repo_root),
    "static_covariates.road_density"
  )
})

test_that("horizon resolves the last complete epiweek from current observations", {
  observations <- data.frame(date = as.character(as.Date(c("2024-01-01", "2024-01-14", "2024-01-22"))))
  horizon <- production_orchestration_resolve_horizon(observations, "2024-W01")
  expect_identical(horizon$resolved_final_complete_epiweek, "2024-W03")
  expect_identical(horizon$modeled_weeks, 3L)
  expect_identical(horizon$observations_excluded_after_final_complete_week, 1L)
})

test_that("consolidated production config resolves operator paths and explicit weeks from its own directory", {
  fixture <- make_consolidated_production_fixture(repo_root)
  other_wd <- tempfile(pattern = "unrelated-working-directory-")
  dir.create(other_wd)
  previous_wd <- getwd()
  setwd(other_wd)
  on.exit(setwd(previous_wd), add = TRUE)

  cfg <- production_orchestration_read_config(fixture$config_path, repo_root)
  expect_identical(cfg$input$observations, normalizePath(file.path(fixture$root, "data", "observations.csv")))
  expect_identical(cfg$input$study_boundary, normalizePath(file.path(fixture$root, "data", "study_boundary.gpkg")))
  expect_identical(cfg$input$admin_boundary, cfg$input$study_boundary)
  expect_identical(cfg$stage_configs$joint_model, normalizePath(file.path(repo_root, "config", "joint_model.example.yml")))
  expect_identical(cfg$environmental_data$dynamic_covariates[["minimum_temperature"]],
    file.path(production_orchestration_environment_root(), "era5_mintemp", "weekly"))

  contract <- production_orchestration_contract(fixture$config_path, repo_root, run_id = "explicit-window")
  expect_identical(contract$horizon$resolution_mode, "explicit_epiweek")
  expect_identical(contract$horizon$resolved_final_complete_epiweek, "2024-W03")
  expect_identical(contract$spatial$model_reference_crs, production_orchestration_model_crs())
  expect_identical(contract$spatial$observation_crs, "EPSG:4326")
  expect_identical(contract$spatial$environmental_raster_crs, "from_source_metadata")
  expect_identical(contract$spatial$geographic_output_crs, "EPSG:4326")
  expect_identical(contract$environmental_data$retrieval, "disabled")

  contract <- production_orchestration_write_stage_configs(contract)
  preprocessing <- yaml::read_yaml(contract$generated_configs$preprocessing)
  expect_identical(preprocessing$temporal$start_week, "2024-W01")
  expect_identical(preprocessing$temporal$end_week, "2024-W03")
  expect_null(preprocessing$temporal$end_rule)
  expect_identical(preprocessing$study$projected_crs, production_orchestration_model_crs())
  expect_identical(preprocessing$dynamic_covariates[["minimum_temperature"]],
    file.path(production_orchestration_environment_root(), "era5_mintemp", "weekly"))
})

test_that("the model specification identity does not vary with observation file or analysis window", {
  first <- make_consolidated_production_fixture(repo_root, "2024-W02", "first.csv")
  second <- make_consolidated_production_fixture(repo_root, "2024-W03", "second.csv")
  utils::write.csv(data.frame(
    date = as.character(as.Date(c("2024-01-01", "2024-01-21"))),
    lon = c(-90, -91), lat = c(30, 31)
  ), file.path(second$root, "data", "second.csv"), row.names = FALSE)
  first_contract <- production_orchestration_contract(first$config_path, repo_root, run_id = "first-window")
  second_contract <- production_orchestration_contract(second$config_path, repo_root, run_id = "second-window")
  expect_identical(first_contract$model_specification, second_contract$model_specification)
  expect_false(identical(first_contract$input$sha256, second_contract$input$sha256))
  expect_false(identical(first_contract$horizon$resolved_final_complete_epiweek, second_contract$horizon$resolved_final_complete_epiweek))
})

test_that("consolidated production config rejects alternate CRS, CDS retrieval, and conflicting windows", {
  fixture <- make_consolidated_production_fixture(repo_root)
  invalid <- fixture$document
  invalid$spatial$model_crs <- "EPSG:5070"
  yaml::write_yaml(invalid, fixture$config_path)
  expect_error(production_orchestration_read_config(fixture$config_path, repo_root), "approved custom Albers")

  invalid <- fixture$document
  invalid$environmental_data$retrieval <- TRUE
  yaml::write_yaml(invalid, fixture$config_path)
  expect_error(production_orchestration_read_config(fixture$config_path, repo_root), "retrieval must be false")

  invalid <- fixture$document
  invalid$temporal$end_rule <- "last_complete_epiweek"
  yaml::write_yaml(invalid, fixture$config_path)
  expect_error(production_orchestration_read_config(fixture$config_path, repo_root), "Set exactly one")

  invalid <- fixture$document
  invalid$environmental_data$root <- "/tmp/other-environmental-data"
  yaml::write_yaml(invalid, fixture$config_path)
  expect_error(production_orchestration_read_config(fixture$config_path, repo_root), "fixed local CDS production root")
})

test_that("ordinary full runs qualify only after all three native gates pass", {
  root <- tempfile(pattern = "native-qualified-run-")
  dir.create(root)
  contract <- list(
    operation_mode = "full", overall_status = "PASS_WITH_WARNINGS",
    prepare_gate_status = "PASS", fit_gate_status = "PASS_WITH_WARNINGS", postfit_gate_status = "NOT_RUN",
    job_ids = list(prepare = "1", fit = "2", postfit = "3"), paths = list(metadata = root),
    repository = list(git_commit = "test-commit"), run_id = "ordinary-qualified-run",
    chime_execution_id = NA_character_, administrative_support_policy = "fail",
    dynamic_dimensions = list(modeled_weeks = 3L, supported_cells = 2L, prediction_rows = 6L),
    dynamic_rpi_threshold = 0, final_reporting_path = file.path(root, "reporting"), warning_count = 1L,
    spatial = list(model_reference_crs = production_orchestration_model_crs()),
    model_specification = list(identifier = "joint_spatiotemporal_geostatistical_model")
  )
  contract <- production_orchestration_set_stage_terminal_state(contract, "postfit", "PASS")
  expect_identical(contract$qualification$status, "HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED")
  expect_identical(contract$qualification$outcome, "PASS_WITH_WARNINGS")
  expect_null(contract$refresh_request)
  expect_null(contract$artifact_storage)
  summary_path <- production_orchestration_write_final_summary(contract)
  manifest_path <- file.path(root, "run_manifest.yml")
  production_orchestration_write_manifest(contract, manifest_path)
  summary <- yaml::read_yaml(summary_path)
  manifest <- yaml::read_yaml(manifest_path)
  expect_identical(summary$qualification$status, "HGE_ROUTINE_PRODUCTION_WORKFLOW_QUALIFIED")
  expect_identical(manifest$qualification$required_gates$fit, "PASS_WITH_WARNINGS")

  contract$fit_gate_status <- "NOT_RUN"
  contract <- production_orchestration_set_stage_terminal_state(contract, "postfit", "PASS")
  expect_identical(contract$qualification$status, "NOT_QUALIFIED")
})

test_that("dynamic dimension contract accepts historical 8-group and full-horizon 11-group structures", {
  for (groups in c(8L, 11L)) {
    path <- file.path(tempdir(), paste0("stage2_", groups, ".rds"))
    make_stage2_fixture(path, groups)
    contract <- production_orchestration_dimension_contract(path)
    expect_identical(contract$groups$quarter_groups, groups)
    expect_identical(contract$groups$levels$quarter, seq_len(groups))
    expect_identical(contract$prediction_rows, contract$modeled_weeks * contract$supported_cells)
  }
})

test_that("dynamic dimension contract rejects noncontiguous group levels", {
  path <- file.path(tempdir(), "stage2_noncontiguous.rds")
  make_stage2_fixture(path, 11L, noncontiguous = TRUE)
  expect_error(production_orchestration_dimension_contract(path), "not positive and contiguous")
})

test_that("production config generation preserves source residency and writes run-specific paths", {
  root <- file.path(tempdir(), "production_orchestration_fixture")
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  observations_path <- file.path(root, "observations.csv")
  utils::write.csv(data.frame(date = as.character(as.Date(c("2024-01-01", "2024-01-14"))), lon = c(-90, -91), lat = c(30, 31)), observations_path, row.names = FALSE)
  config_path <- file.path(root, "production.yml")
  yaml::write_yaml(list(
    project = list(output_root = file.path(root, "runs")),
    input = list(observations = observations_path),
    temporal = list(start_epiweek = "2024-W01", end_rule = "last_complete_epiweek"),
    stage_configs = list(
      preprocessing = file.path(repo_root, "config", "preprocessing.example.yml"),
      joint_model = file.path(repo_root, "config", "joint_model.example.yml"),
      joint_inla = file.path(repo_root, "config", "joint_inla.example.yml"),
      fit = file.path(repo_root, "config", "joint_inla_fit.example.yml")
    )
  ), config_path)
  contract <- production_orchestration_contract(config_path, repo_root, run_id = "test_run")
  dir.create(contract$paths$stage1, recursive = TRUE, showWarnings = FALSE)
  contract <- production_orchestration_write_stage_configs(contract)
  generated <- lapply(contract$generated_configs, yaml::read_yaml)
  expect_identical(normalizePath(generated$preprocessing$inputs$observations), normalizePath(observations_path))
  expect_identical(normalizePath(generated$preprocessing$project$output_directory), normalizePath(contract$paths$stage1, mustWork = FALSE))
  expect_true(all(vapply(generated, function(cfg) !any(grepl("2024-01-01", capture.output(str(cfg))), na.rm = TRUE), logical(1L))))
  rscript <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
  dry_run <- system2(rscript, c("--vanilla", file.path(repo_root, "scripts", "run_pipeline.R"), "--mode", "dry-run", "--config", config_path), stdout = TRUE, stderr = TRUE)
  expect_true(any(grepl("DRY RUN", dry_run, fixed = TRUE)))
  expect_true(any(grepl("Runtime: atlas-r44-spatial-v1", dry_run, fixed = TRUE)))
  expect_true(any(grepl("Runtime preflight: NOT_RUN", dry_run, fixed = TRUE)))
  expect_true(any(grepl("run_pipeline_atlas.sh", dry_run, fixed = TRUE)))
  expect_true(any(grepl("dependency=afterok:<prepare-job-id>", dry_run, fixed = TRUE)))
  expect_false(file.exists(file.path(root, "runs", "test_run", "observations.csv")))
})

test_that("CHIME execution correlation is optional and persists in the run manifest", {
  fixture <- make_production_contract_fixture(repo_root)
  uncorrelated <- with_chime_execution_id(NULL, production_orchestration_contract(fixture$config_path, repo_root, run_id = "uncorrelated"))
  expect_true(is.na(uncorrelated$chime_execution_id))
  dir.create(uncorrelated$paths$metadata, recursive = TRUE, showWarnings = FALSE)
  production_orchestration_write_manifest(uncorrelated)
  uncorrelated_manifest <- production_orchestration_read_manifest(file.path(uncorrelated$paths$metadata, "run_manifest.yml"))
  expect_true(is.null(uncorrelated_manifest$chime_execution_id) || is.na(uncorrelated_manifest$chime_execution_id))

  correlated <- with_chime_execution_id("  test-execution-123  ", production_orchestration_contract(fixture$config_path, repo_root, run_id = "correlated"))
  expect_identical(correlated$chime_execution_id, "test-execution-123")
  dir.create(correlated$paths$metadata, recursive = TRUE, showWarnings = FALSE)
  production_orchestration_write_manifest(correlated)
  correlated_manifest <- production_orchestration_read_manifest(file.path(correlated$paths$metadata, "run_manifest.yml"))
  expect_identical(correlated_manifest$chime_execution_id, "test-execution-123")
})

test_that("CHIME execution correlation survives rehydration and handles resume conflicts", {
  preserved <- production_orchestration_rehydrate_chime_execution_id(list(chime_execution_id = "stored-id"), NA_character_)
  expect_identical(preserved$contract$chime_execution_id, "stored-id")
  expect_false(preserved$bound)

  same <- production_orchestration_rehydrate_chime_execution_id(list(chime_execution_id = "stored-id"), " stored-id ")
  expect_identical(same$contract$chime_execution_id, "stored-id")
  expect_false(same$bound)

  added <- production_orchestration_rehydrate_chime_execution_id(list(), " new-id ")
  expect_identical(added$contract$chime_execution_id, "new-id")
  expect_true(added$bound)

  expect_error(
    production_orchestration_rehydrate_chime_execution_id(list(chime_execution_id = "stored-id"), "different-id"),
    "CHIME execution ID conflict on resume"
  )
})

test_that("resume requires the recorded repository commit to match the current checkout", {
  current <- production_orchestration_git_commit(repo_root)
  expect_true(nzchar(current))
  expect_silent(production_orchestration_assert_resume_repository(list(repository = list(git_commit = current)), repo_root))
  expect_error(
    production_orchestration_assert_resume_repository(list(repository = list(git_commit = paste0(current, "-different"))), repo_root),
    "Resume repository SHA does not match"
  )
  expect_error(
    production_orchestration_assert_resume_repository(list(repository = list(git_commit = NA_character_)), repo_root),
    "does not record a repository git commit"
  )
})

test_that("named unseen administrative support policy is summarized without exposing payloads", {
  audit <- data.frame(check = c("prediction_only_levels", "prediction_rows_affected", "prediction_cells_affected", "prediction_weeks_affected", "prediction_only_admin_ids"), observed = c("2", "10", "3", "4", "admin-a,admin-b"), stringsAsFactors = FALSE)
  path <- file.path(tempdir(), paste0("admin_support_", sample.int(1000000L, 1L), ".csv"))
  utils::write.csv(audit, path, row.names = FALSE)
  summary <- production_orchestration_administrative_support_summary(audit, "zero_mean", path)
  expect_true(summary$unseen_support_used)
  expect_identical(summary$affected_admin_level_count, 2L)
  expect_identical(summary$affected_prediction_rows, 10L)
  expect_identical(summary$affected_admin_levels, c("admin-a", "admin-b"))
  expect_error(production_orchestration_administrative_support_summary(audit, "invalid"), "Unsupported")
})

test_that("production summary includes the persisted CHIME execution ID", {
  fixture <- make_production_contract_fixture(repo_root)
  contract <- with_chime_execution_id("test-execution-123", production_orchestration_contract(fixture$config_path, repo_root, run_id = "summary"))
  contract$dynamic_dimensions <- list(modeled_weeks = 2L, supported_cells = 2L, prediction_rows = 4L)
  dir.create(contract$paths$metadata, recursive = TRUE, showWarnings = FALSE)
  summary_path <- production_orchestration_write_final_summary(contract)
  summary <- yaml::read_yaml(summary_path)
  expect_identical(summary$chime_execution_id, "test-execution-123")
  expect_identical(summary$runtime$module_profile, "atlas-r44-spatial-v1")
})

test_that("historical manifests without CHIME execution correlation remain readable", {
  path <- file.path(tempdir(), paste0("legacy_manifest_", sample.int(1000000L, 1L), ".yml"))
  yaml::write_yaml(list(run_id = "legacy-run", overall_status = "PASS"), path)
  manifest <- production_orchestration_read_manifest(path)
  expect_identical(manifest$run_id, "legacy-run")
  expect_true(is.null(manifest$chime_execution_id))
  expect_true(is.na(production_orchestration_resolve_chime_execution_id(manifest$chime_execution_id, NA_character_)$value))
})

test_that("CHIME execution correlation does not alter scientific or operational contract fields", {
  fixture <- make_production_contract_fixture(repo_root)
  baseline <- with_chime_execution_id(NULL, production_orchestration_contract(fixture$config_path, repo_root, run_id = "invariance"))
  correlated <- with_chime_execution_id("test-execution-123", production_orchestration_contract(fixture$config_path, repo_root, run_id = "invariance"))
  for (field in c("run_id", "repository", "config", "input", "horizon", "scheduler", "paths")) {
    expect_identical(correlated[[field]], baseline[[field]])
  }
})

test_that("resume selection skips passed stages and supports explicit stage ranges", {
  statuses <- list(prepare = list(status = "PASS"), fit = list(status = "FAIL"))
  expect_identical(production_orchestration_select_resume_stage(statuses, through = "postfit"), "fit")
  expect_identical(production_orchestration_select_resume_stage(list(prepare = list(status = "PASS"), fit = list(status = "PASS"), postfit = list(status = "PASS")), through = "postfit"), NULL)
  expect_identical(production_orchestration_select_resume_stage(statuses, from = "postfit", through = "postfit"), "postfit")
})

test_that("Slurm wrap commands are protected as one argument", {
  command <- production_orchestration_command_text("Rscript", "scripts/run_pipeline.R", c("--mode", "stage", "--stage", "prepare"))
  wrapped <- production_orchestration_sbatch_wrap_arg(command)
  expect_match(wrapped, "^--wrap=")
  expect_gt(nchar(wrapped), nchar(paste0("--wrap=", command)))
  expect_true(grepl("^--wrap='", wrapped) || grepl('^--wrap="', wrapped))
})

test_that("Atlas runtime identity and preflight guard are explicit", {
  previous_profile <- Sys.getenv("ATLAS_RUNTIME_PROFILE", unset = NA_character_)
  previous_preflight <- Sys.getenv("ATLAS_RUNTIME_PREFLIGHT", unset = NA_character_)
  on.exit({
    if (is.na(previous_profile)) Sys.unsetenv("ATLAS_RUNTIME_PROFILE") else Sys.setenv(ATLAS_RUNTIME_PROFILE = previous_profile)
    if (is.na(previous_preflight)) Sys.unsetenv("ATLAS_RUNTIME_PREFLIGHT") else Sys.setenv(ATLAS_RUNTIME_PREFLIGHT = previous_preflight)
  }, add = TRUE)
  Sys.setenv(ATLAS_RUNTIME_PROFILE = "atlas-r44-spatial-v1", ATLAS_RUNTIME_PREFLIGHT = "PASS")
  runtime <- production_orchestration_runtime_identity()
  expect_identical(runtime$module_profile, "atlas-r44-spatial-v1")
  expect_identical(runtime$platform, "atlas")
  expect_identical(runtime$preflight, "PASS")
  expect_true(length(runtime$inla_version) == 1L)
  expect_true(all(c("sf", "terra", "units") %in% names(runtime$geospatial_package_versions)))
  if (requireNamespace("INLA", quietly = TRUE)) {
    expect_identical(runtime$inla_version, as.character(utils::packageVersion("INLA")))
  } else {
    expect_true(is.na(runtime$inla_version))
  }
  expect_true(all(c("udunits/2.2.28", "gdal/3.8.5", "r/4.4.3") %in% runtime$modules))
  expect_silent(production_orchestration_assert_runtime_preflight("submit"))
  Sys.unsetenv("ATLAS_RUNTIME_PREFLIGHT")
  expect_error(production_orchestration_assert_runtime_preflight("submit"), "runtime preflight is required")
  expect_silent(production_orchestration_assert_runtime_preflight("direct"))
})

test_that("submission refuses to proceed when runtime preflight is absent", {
  previous_profile <- Sys.getenv("ATLAS_RUNTIME_PROFILE", unset = NA_character_)
  previous_preflight <- Sys.getenv("ATLAS_RUNTIME_PREFLIGHT", unset = NA_character_)
  on.exit({
    if (is.na(previous_profile)) Sys.unsetenv("ATLAS_RUNTIME_PROFILE") else Sys.setenv(ATLAS_RUNTIME_PROFILE = previous_profile)
    if (is.na(previous_preflight)) Sys.unsetenv("ATLAS_RUNTIME_PREFLIGHT") else Sys.setenv(ATLAS_RUNTIME_PREFLIGHT = previous_preflight)
  }, add = TRUE)
  Sys.unsetenv("ATLAS_RUNTIME_PROFILE")
  Sys.unsetenv("ATLAS_RUNTIME_PREFLIGHT")
  rscript <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
  output <- system2(
    rscript,
    c("--vanilla", file.path(repo_root, "scripts", "run_pipeline.R"), "--mode", "submit", "--config", file.path(tempdir(), "not-used.yml")),
    stdout = TRUE,
    stderr = TRUE
  )
  expect_identical(as.integer(attr(output, "status")), 1L)
  expect_true(any(grepl("runtime preflight is required", output, fixed = TRUE)))
})

test_that("all stages use the central Atlas runtime wrapper without changing resources or dependencies", {
  fixture <- make_production_contract_fixture(repo_root)
  previous_profile <- Sys.getenv("ATLAS_RUNTIME_PROFILE", unset = NA_character_)
  previous_preflight <- Sys.getenv("ATLAS_RUNTIME_PREFLIGHT", unset = NA_character_)
  on.exit({
    if (is.na(previous_profile)) Sys.unsetenv("ATLAS_RUNTIME_PROFILE") else Sys.setenv(ATLAS_RUNTIME_PROFILE = previous_profile)
    if (is.na(previous_preflight)) Sys.unsetenv("ATLAS_RUNTIME_PREFLIGHT") else Sys.setenv(ATLAS_RUNTIME_PREFLIGHT = previous_preflight)
  }, add = TRUE)
  Sys.setenv(ATLAS_RUNTIME_PROFILE = "atlas-r44-spatial-v1", ATLAS_RUNTIME_PREFLIGHT = "PASS")
  contract <- production_orchestration_contract(fixture$config_path, repo_root, run_id = "runtime")
  expect_identical(contract$scheduler$prepare$cpus, 4L)
  expect_identical(contract$scheduler$fit$cpus, 12L)
  expect_identical(contract$scheduler$postfit$cpus, 4L)
  for (stage in c("prepare", "fit", "postfit")) {
    command <- production_orchestration_stage_command(repo_root, c("--mode", "stage", "--stage", stage))
    expect_true(grepl("run_pipeline_atlas.sh", command, fixed = TRUE))
    expect_true(grepl("bash", command, fixed = TRUE))
  }
  wrapper_text <- paste(readLines(file.path(repo_root, "scripts", "run_pipeline_atlas.sh"), warn = FALSE), collapse = "\n")
  runtime_text <- paste(readLines(file.path(repo_root, "scripts", "atlas_runtime.sh"), warn = FALSE), collapse = "\n")
  expect_true(grepl("atlas_runtime_preflight", wrapper_text, fixed = TRUE))
  expect_true(grepl("module purge", runtime_text, fixed = TRUE))
  expect_true(grepl("module load udunits proj geos/3.12.1 gdal/3.8.5", runtime_text, fixed = TRUE))
})

test_that("compact gate results use stable schema and failure semantics", {
  pass <- production_gate_row("fit", "fit_ok", "BLOCKING", "PASS", "fit completed")
  warning <- production_gate_row("fit", "dic", "WARNING", "WARN", "historical diagnostic changed")
  provenance <- production_gate_row("fit", "theta_source", "PROVENANCE", "INFO", "previous theta recorded")
  result <- production_gate_finalize(rbind(pass, warning, provenance))
  expect_identical(result$outcome, "PASS_WITH_WARNINGS")
  expect_identical(names(result$audit), c("gate", "check", "severity", "status", "message", "artifact", "expected", "observed"))
  expect_equal(result$warning_count, 1L)
  expect_identical(production_gate_finalize(pass)$outcome, "PASS")
  expect_identical(production_gate_finalize(production_gate_row("fit", "fit_ok", "BLOCKING", "FAIL"))$outcome, "FAIL")
})

test_that("historical diagnostics and dynamic provenance do not fail production", {
  rows <- rbind(
    production_gate_row("postfit", "historical_rpi", "WARNING", "WARN", "threshold differs from old report"),
    production_gate_row("postfit", "rpi_threshold", "BLOCKING", "PASS", "current threshold reproduces"),
    production_gate_row("postfit", "artifact_sha", "PROVENANCE", "INFO", "sha recorded")
  )
  expect_identical(production_gate_finalize(rows)$outcome, "PASS_WITH_WARNINGS")
})

test_that("missing artifacts, nonfinite required outputs, and provenance mismatch remain blocking", {
  result <- production_gate_finalize(rbind(
    production_gate_row("prepare", "missing_artifact", "BLOCKING", "FAIL", "required artifact missing"),
    production_gate_row("prepare", "finite_design", "BLOCKING", "FAIL", "required design is nonfinite"),
    production_gate_row("prepare", "parent_sha", "BLOCKING", "FAIL", "parent SHA mismatch")
  ))
  expect_identical(result$outcome, "FAIL")
  expect_equal(result$failure_count, 3L)
})

test_that("fit provenance and projection dimensions use authoritative dynamic fields", {
  metadata <- list(provenance = list(chain = list(stage3a = list(artifact_sha256 = "stage3a-sha"))))
  expect_identical(production_gate_fit_stage3a_shas(list(), metadata), "stage3a-sha")
  expect_identical(production_gate_projection_row_count(data.frame(week = 1:2, rows = c(2L, 3L))), 5L)
})

test_that("validation inventory records blocking, warning, and provenance policy", {
  inventory <- production_validation_inventory()
  expect_true(all(c("gate", "check_name", "current_location", "current_severity", "proposed_severity", "reason", "upstream_duplicate", "historical_only", "dynamic_or_hardcoded", "action") %in% names(inventory)))
  expect_true(any(inventory$check_name == "theta_compatibility" & inventory$proposed_severity == "BLOCKING"))
  expect_true(any(inventory$check_name == "dic_waic_comparison" & inventory$proposed_severity == "WARNING"))
  expect_true(any(inventory$check_name == "artifact_shas" & inventory$proposed_severity == "PROVENANCE"))
})


test_that("successful Post-fit terminal state records completion and adopted stage semantics", {
  root <- file.path(tempdir(), paste0("postfit-success-state-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  contract <- list(
    operation_mode = "adopt", overall_status = "SUBMITTED",
    prepare_gate_status = "NOT_RUN", fit_gate_status = "NOT_RUN", postfit_gate_status = "NOT_RUN",
    job_ids = list(postfit = "21364342"), paths = list(metadata = root),
    adoption_validation = list(outcome = "PASS_WITH_WARNINGS"),
    repository = list(git_commit = "test-commit"), run_id = "successful-adopted-postfit",
    chime_execution_id = NA_character_, administrative_support_policy = "zero_mean",
    dynamic_dimensions = list(modeled_weeks = 252L, supported_cells = 15904L, prediction_rows = 4007808L),
    dynamic_rpi_threshold = 0, final_reporting_path = file.path(root, "reporting"),
    warning_count = 1L
  )
  contract <- production_orchestration_set_stage_terminal_state(contract, "postfit", "PASS_WITH_WARNINGS")
  contract$final_summary_path <- production_orchestration_write_final_summary(contract)
  manifest_path <- file.path(root, "run_manifest.yml")
  production_orchestration_write_manifest(contract, manifest_path)
  manifest <- production_orchestration_read_manifest(manifest_path)
  summary <- yaml::read_yaml(manifest$final_summary_path)
  expect_identical(manifest$overall_status, "PASS_WITH_WARNINGS")
  expect_identical(manifest$postfit_gate_status, "PASS_WITH_WARNINGS")
  expect_identical(manifest$execution_state, "ADOPTED_POSTFIT_COMPLETE")
  expect_identical(summary$stages$prepare, "NOT_EXECUTED_BY_THIS_RUN")
  expect_identical(summary$stages$fit, "NOT_EXECUTED_BY_THIS_RUN")
  expect_identical(summary$stages$postfit, "PASS_WITH_WARNINGS")
})

test_that("failed Post-fit terminal state finalizes manifest and preserves stage provenance", {
  root <- file.path(tempdir(), paste0("postfit-failed-state-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  contract <- list(
    operation_mode = "adopt", overall_status = "SUBMITTED",
    prepare_gate_status = "NOT_RUN", fit_gate_status = "NOT_RUN", postfit_gate_status = "NOT_RUN",
    job_ids = list(postfit = "21364123"), paths = list(metadata = root),
    adoption_validation = list(outcome = "PASS_WITH_WARNINGS", source_fit_job_id = "21355414"),
    artifact_inputs = list(fit = list(path = "preserved-fit.rds", sha256 = "fit-sha")),
    repository = list(git_commit = "test-commit"), run_id = "failed-adopted-postfit"
  )
  failure <- simpleError("Same-week paired values contain no finite predictions.")
  production_orchestration_write_status(contract, "postfit", "FAIL", error = failure, job_id = "21364123")
  contract <- production_orchestration_set_stage_terminal_state(
    contract, "postfit", "FAIL", error = failure, job_id = "21364123"
  )
  manifest_path <- file.path(root, "run_manifest.yml")
  production_orchestration_write_manifest(contract, manifest_path)
  manifest <- production_orchestration_read_manifest(manifest_path)
  stage <- production_orchestration_read_manifest(file.path(root, "status_postfit.yml"))
  expect_identical(manifest$overall_status, "FAIL")
  expect_identical(manifest$postfit_gate_status, "FAIL")
  expect_identical(manifest$execution_state, "ADOPTED_POSTFIT_FAILED")
  expect_identical(manifest$stage_failure$reason, conditionMessage(failure))
  expect_identical(manifest$stage_failure$job_id, "21364123")
  expect_identical(manifest$job_ids$postfit, "21364123")
  expect_identical(manifest$adoption_validation$source_fit_job_id, "21355414")
  expect_identical(stage$status, "FAIL")
  expect_identical(stage$job_id, "21364123")
  expect_identical(stage$error, conditionMessage(failure))
})
