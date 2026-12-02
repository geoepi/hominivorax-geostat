#!/usr/bin/env Rscript

script_arg <- commandArgs(trailingOnly = FALSE)[grep("^--file=", commandArgs(trailingOnly = FALSE))][1L]
repo_root <- normalizePath(file.path(dirname(sub("^--file=", "", script_arg)), ".."), mustWork = TRUE)
source(file.path(repo_root, "R", "production_orchestration.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "cds_upstream_provenance.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "postfit_reporting.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "production_validation_gates.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "production_refresh_release.R"), local = .GlobalEnv)

args <- commandArgs(trailingOnly = TRUE)
option <- function(name, default = NULL) {
  inline <- args[startsWith(args, paste0("--", name, "="))]
  if (length(inline)) return(sub(paste0("^--", name, "="), "", inline[[1L]]))
  hit <- which(args == paste0("--", name))
  if (length(hit) && hit[[1L]] < length(args)) return(args[[hit[[1L]] + 1L]])
  default
}
flag <- function(name) paste0("--", name) %in% args
eq <- function(name, value) paste0("--", name, "=", value)

mode <- tolower(option("mode", "submit"))
dry_run_requested <- identical(mode, "dry-run") || flag("dry-run")
production_orchestration_assert_runtime_preflight(mode)
config_path <- option("config")
if (is.null(config_path)) stop("Usage: run_pipeline.R --mode submit|stage|direct --config PATH [options]", call. = FALSE)
config_path <- production_orchestration_resolve_path(config_path, getwd())
refresh_request_path <- option("refresh-request")
refresh_request <- if (is.null(refresh_request_path)) NULL else production_release_read_request(
  production_orchestration_resolve_path(refresh_request_path, repo_root), repo_root)
if (!is.null(refresh_request) && identical(refresh_request$operation$mode, "adopt") &&
    !isTRUE(refresh_request$operation$dispatch_authorized) && !dry_run_requested) {
  stop("This adoption request authorizes planning only; scheduler dispatch and artifact registration are disabled.", call. = FALSE)
}
run_id_arg <- option("run-id")
run_root_arg <- option("run-root")
stage_arg <- option("stage")
from_arg <- option("from")
through_arg <- option("through", "postfit")
resume_arg <- option("resume")
fit_job_id_arg <- option("fit-job-id", Sys.getenv("PIPELINE_FIT_JOB_ID", unset = "not-under-scheduler"))
if (is.null(resume_arg) && flag("resume")) resume_arg <- run_id_arg
if (!is.null(refresh_request) && identical(refresh_request$operation$mode, "resume")) {
  requested_resume_id <- as.character(refresh_request$resume$run_id)
  if (!is.null(resume_arg) && !identical(as.character(resume_arg), requested_resume_id)) stop("--resume conflicts with the versioned resume request.", call. = FALSE)
  resume_arg <- requested_resume_id
  run_id_arg <- requested_resume_id
  resume_manifest_path <- production_release_resolve_path(refresh_request$resume$manifest_path, repo_root)
  run_root_arg <- dirname(dirname(resume_manifest_path))
} else if (!is.null(refresh_request) && !is.null(resume_arg)) {
  stop("A refresh request with mode full or adopt may not be combined with --resume.", call. = FALSE)
}
if (!is.null(resume_arg) && is.null(run_id_arg)) run_id_arg <- resume_arg
if (flag("resume") && is.null(run_id_arg)) stop("--resume requires --run-id for the existing run to resume.", call. = FALSE)

print_contract <- function(contract, dry = FALSE) {
  cat(if (dry) "DRY RUN — no jobs submitted\n" else "Production run submitted\n")
  cat("Run ID: ", contract$run_id, "\n", sep = "")
  if (!is.null(contract$refresh_request)) {
    cat("Refresh request: ", contract$refresh_request$request_id, " (", contract$operation_mode, ")\n", sep = "")
    cat("Request SHA256: ", contract$refresh_request$sha256, "\n", sep = "")
  }
  cat("Config: ", contract$config$path, "\nSHA256: ", contract$config$sha256, "\n", sep = "")
  cat("Git commit: ", contract$repository$git_commit, "\nBranch: ", contract$repository$branch, "\n", sep = "")
  cat("Runtime: ", contract$runtime$module_profile, "\nRuntime preflight: ", contract$runtime$preflight, "\n", sep = "")
  cat("Input: ", contract$input$observations, "\nSHA256: ", contract$input$sha256, "\n", sep = "")
  cat("Resolved horizon: ", contract$horizon$configured_start_epiweek, " → ", contract$horizon$resolved_final_complete_epiweek,
      " (", contract$horizon$modeled_weeks, " weeks)\n", sep = "")
  cat("Output root: ", contract$run_root, "\n", sep = "")
  cat("Unseen administrative support policy: ", contract$administrative_support_policy %||% "fail", "\n", sep = "")
  if (!is.null(contract$upstream_provenance)) {
    upstream <- contract$upstream_provenance$cds_datagrab
    cat("CDS provenance: ", upstream$coverage_certificate$status, " through ", upstream$coverage_certificate$validated_through, "\n", sep = "")
    cat("CDS portfolio: ", upstream$coverage_certificate$portfolio_run_id, "\n", sep = "")
    cat("CDS fingerprint: ", upstream$overall_fingerprint, "\n", sep = "")
  }
}

run_command <- function(script, command_args) {
  rscript <- Sys.getenv("RSCRIPT_BIN", unset = "Rscript")
  status <- system2(rscript, c("--vanilla", script, command_args))
  if (!identical(as.integer(status), 0L)) stop("Pipeline command failed (status ", status, "): ", script, call. = FALSE)
  invisible(TRUE)
}

rehydrate_contract <- function(contract) {
  production_orchestration_assert_resume_repository(contract, repo_root)
  chime_execution <- production_orchestration_rehydrate_chime_execution_id(contract)
  contract <- chime_execution$contract
  cfg <- production_orchestration_read_config(config_path, repo_root)
    if (!is.null(contract$refresh_request$path)) {
    stored_request <- production_release_read_request(contract$refresh_request$path, repo_root)
    if (!identical(attr(stored_request, "request_sha256"), as.character(contract$refresh_request$sha256))) stop("Refresh request changed after the run manifest was written.", call. = FALSE)
    if (identical(as.character(contract$operation_mode), "adopt") && identical(as.character(stored_request$configuration$role), "active_deployment")) {
      cfg$input$observations <- attr(stored_request, "resolved")$observations
      cfg$temporal$start_epiweek <- as.character(stored_request$analysis$start_epiweek)
      cfg$temporal$end_rule <- "last_complete_epiweek"
      cfg$project$output_root <- attr(stored_request, "resolved")$output_root
    }
  }
  if (!is.null(contract$config$sha256) && !identical(as.character(contract$config$sha256), production_orchestration_hash_file(config_path))) stop("Resume config SHA does not match the run manifest.", call. = FALSE)
  if (!is.null(contract$input$sha256) && !identical(as.character(contract$input$sha256), production_orchestration_hash_file(cfg$input$observations))) stop("Resume observation-source SHA does not match the run manifest.", call. = FALSE)
  if (length(contract$stage_config_provenance)) {
    for (name in names(contract$stage_config_provenance)) {
      recorded <- contract$stage_config_provenance[[name]]
      current_path <- cfg$stage_configs[[name]]
      if (is.null(current_path) || !identical(normalizePath(current_path, mustWork = TRUE), as.character(recorded$path)) ||
          !identical(production_orchestration_hash_file(current_path), as.character(recorded$sha256))) {
        stop("Resume stage configuration identity does not match the run manifest: ", name, call. = FALSE)
      }
    }
  }
  contract$settings <- list(cfg = cfg, stages = production_orchestration_read_stage_configs(cfg))
  generated <- contract$generated_configs
  recorded_generated_config_provenance <- contract$generated_config_provenance
  if (is.null(generated)) generated <- list()
  if (identical(as.character(contract$operation_mode), "adopt")) {
    contract$generated_configs <- list()
  } else if (!length(generated) || any(!file.exists(unlist(generated, use.names = FALSE)))) {
    contract <- production_orchestration_write_stage_configs(contract)
  } else {
    names(generated) <- sub("\\.yml$", "", basename(unlist(generated, use.names = FALSE)))
    if ("joint_inla_fit" %in% names(generated)) names(generated)[names(generated) == "joint_inla_fit"] <- "fit"
    contract$generated_configs <- generated
  }
  if (length(recorded_generated_config_provenance)) {
    for (name in names(recorded_generated_config_provenance)) {
      recorded <- recorded_generated_config_provenance[[name]]
      generated_path <- contract$generated_configs[[name]]
      if (is.null(generated_path) || !identical(normalizePath(generated_path, mustWork = TRUE), as.character(recorded$path)) ||
          !identical(production_orchestration_hash_file(generated_path), as.character(recorded$sha256))) {
        stop("Resume generated stage configuration identity does not match the run manifest: ", name, call. = FALSE)
      }
    }
  }
  if (isTRUE(chime_execution$bound)) production_orchestration_write_manifest(contract)
  contract
}

load_or_create_contract <- function() {
  if (!is.null(refresh_request)) {
    contract <- production_release_refresh_contract(refresh_request, config_path, repo_root, run_root = run_root_arg,
      allow_blocked_adoption_plan = dry_run_requested)
    if (identical(refresh_request$operation$mode, "resume")) contract <- rehydrate_contract(contract)
    return(contract)
  }
  if (!is.null(resume_arg)) {
    if (is.null(run_id_arg)) run_id_arg <<- resume_arg
    cfg <- production_orchestration_read_config(config_path, repo_root)
    candidate_root <- run_root_arg %||% file.path(cfg$project$output_root, resume_arg)
    manifest <- file.path(candidate_root, "metadata", "run_manifest.yml")
    if (!file.exists(manifest)) stop("Cannot resume without a run manifest: ", manifest, call. = FALSE)
    return(rehydrate_contract(production_orchestration_read_manifest(manifest)))
  }
  production_orchestration_contract(config_path, repo_root, run_id = run_id_arg, run_root = run_root_arg)
}

prepare_contract <- function(contract, write_files = TRUE) {
  if (write_files) {
    if (identical(contract$operation_mode, "adopt")) {
      if (!isTRUE(refresh_request$operation$dispatch_authorized)) stop("This adoption request is approved for planning only; it cannot register artifacts or dispatch Post-fit.", call. = FALSE)
      if (!identical(as.character(refresh_request$configuration$role), "candidate_execution")) stop("Post-fit requires a candidate_execution configuration; the supplied active-deployment configuration is only for reconciliation.", call. = FALSE)
      registered <- production_release_register_adoption(contract, refresh_request, repo_root)
      contract <- registered$contract
      contract$execution_state <- "ADOPTED_POSTFIT_READY"
      dirs <- unlist(contract$paths[c("preflight", "extraction", "validation", "projection", "raster", "structural", "masked", "reporting", "metadata", "logs")], use.names = FALSE)
    } else {
      dirs <- unlist(contract$paths, use.names = FALSE)
      if (is.null(contract$generated_configs)) contract <- production_orchestration_write_stage_configs(contract)
      if (cds_upstream_provenance_configured(contract)) contract <- production_orchestration_attach_cds_provenance(contract, write_files = TRUE)
    }
    invisible(lapply(dirs, dir.create, recursive = TRUE, showWarnings = FALSE))
    if (!is.null(refresh_request)) {
      request_name <- if (identical(refresh_request$operation$mode, "resume")) {
        paste0("resume_request_", refresh_request$request_id, ".yml")
      } else "refresh_request.yml"
      request_archive <- file.path(contract$paths$metadata, request_name)
      request_source <- attr(refresh_request, "request_path")
      if (file.exists(request_archive)) {
        production_release_verify_file(request_archive, attr(refresh_request, "request_sha256"), label = "archived refresh request")
      } else if (!file.copy(request_source, request_archive, overwrite = FALSE)) {
        stop("Unable to archive the immutable refresh request in the run metadata.", call. = FALSE)
      }
      contract$refresh_request_archive <- list(path = normalizePath(request_archive, mustWork = TRUE),
        sha256 = production_release_sha256(request_archive))
      if (identical(refresh_request$operation$mode, "resume")) {
        contract$resume_request <- list(path = contract$refresh_request_archive$path,
          sha256 = contract$refresh_request_archive$sha256,
          document = production_release_request_document(refresh_request))
      } else {
        contract$refresh_request$path <- contract$refresh_request_archive$path
        contract$refresh_request$sha256 <- contract$refresh_request_archive$sha256
      }
    }
    if (!is.null(refresh_request)) {
      statuses <- if (identical(contract$operation_mode, "resume")) status_map(contract) else list()
      plan <- production_release_plan(refresh_request, statuses)
      plan$registered_artifact_path <- contract$artifact_storage$registry_path %||% NA_character_
      plan$registered_artifact_manifest <- contract$artifact_storage$registry_manifest %||% NA_character_
      plan$artifact_registry_target <- plan$artifact_registry_target %||% NA_character_
      plan_stamp <- format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC")
      plan_id <- paste(contract$operation_mode, refresh_request$request_id, plan_stamp,
                       substr(attr(refresh_request, "request_sha256"), 1L, 12L), sep = "_")
      contract$execution_plan_path <- file.path(contract$paths$metadata, paste0("execution_plan_", plan_id, ".yml"))
      contract$execution_plan_sha256 <- production_release_write_plan(plan, contract$execution_plan_path)
      contract$execution_plan <- plan
      if (identical(contract$operation_mode, "adopt")) {
        production_orchestration_write_yaml(contract$adoption_validation, file.path(contract$paths$metadata, "adoption_validation.yml"))
      }
    }
    production_orchestration_write_manifest(contract)
  }
  contract
}

status_map <- function(contract) {
  out <- list()
  for (stage in c("prepare", "fit", "postfit")) {
    path <- file.path(contract$paths$metadata, paste0("status_", stage, ".yml"))
    if (file.exists(path)) out[[stage]] <- production_orchestration_read_manifest(path)
  }
  out
}

record_gate <- function(contract, result) {
  result <- production_gate_write(result, contract$paths$metadata, result$gate)
  gate_field <- paste0(result$gate, "_gate_status")
  contract[[gate_field]] <- result$outcome
  contract$gate_results[[result$gate]] <- list(
    outcome = result$outcome, warning_count = result$warning_count,
    failure_count = result$failure_count, csv = result$csv_path, rds = result$rds_path
  )
  contract$warning_count <- sum(vapply(contract$gate_results, function(x) as.integer(x$warning_count %||% 0L), integer(1L)))
  outcomes <- vapply(contract$gate_results, function(x) as.character(x$outcome), character(1L))
  contract$overall_status <- if (any(outcomes == "FAIL")) "FAIL" else if (any(outcomes == "PASS_WITH_WARNINGS")) "PASS_WITH_WARNINGS" else "PASS"
  production_orchestration_write_manifest(contract)
  production_gate_print(result)
  if (identical(result$outcome, "FAIL")) stop(toupper(result$gate), " gate failed; review ", result$csv_path, call. = FALSE)
  contract
}

stage_prepare <- function(contract) {
  start <- Sys.time()
  production_orchestration_write_status(contract, "prepare", "RUNNING", start_time = start, input_artifact = contract$input$observations)
  tryCatch({
    run_command(file.path(repo_root, "scripts", "run_preprocessing.R"), c("--config", contract$generated_configs$preprocessing, "--repo-root", repo_root))
    run_command(file.path(repo_root, "scripts", "prepare_joint_model.R"), c("--config", contract$generated_configs$joint_model, "--output", contract$paths$stage2))
    run_command(file.path(repo_root, "scripts", "build_joint_inla.R"), c("--config", contract$generated_configs$joint_inla, "--output", contract$paths$stage3a))
    run_command(file.path(repo_root, "scripts", "run_joint_inla.R"), c("--config", contract$generated_configs$fit, "--output", contract$paths$preflight, "--dry-run"))
    contract$dynamic_dimensions <- production_orchestration_dimension_contract(file.path(contract$paths$stage2, "joint_model_inputs.rds"), file.path(contract$paths$stage3a, "joint_inla_build.rds"))
    contract <- record_gate(contract, production_gate_prepare(contract))
    production_orchestration_write_status(contract, "prepare", if (identical(contract$prepare_gate_status, "PASS_WITH_WARNINGS")) "WARNING" else "PASS", start_time = start, input_artifact = contract$input$observations, output_artifact = file.path(contract$paths$stage3a, "joint_inla_build.rds"))
    invisible(contract)
  }, error = function(error) {
    production_orchestration_write_status(contract, "prepare", "FAIL", start_time = start, input_artifact = contract$input$observations, error = error)
    stop(error)
  })
}

stage_fit <- function(contract) {
  start <- Sys.time()
  production_orchestration_write_status(contract, "fit", "RUNNING", start_time = start, input_artifact = file.path(contract$paths$stage3a, "joint_inla_build.rds"))
  tryCatch({
    run_command(file.path(repo_root, "scripts", "run_joint_inla.R"), c("--config", contract$generated_configs$fit, "--output", contract$paths$stage3b))
    run_command(file.path(repo_root, "scripts", "check_joint_inla_fit_health.R"), c(
      eq("repo-root", repo_root), eq("fit", file.path(contract$paths$stage3b, "joint_model_fit.rds")),
      eq("build", file.path(contract$paths$stage3a, "joint_inla_build.rds")),
      eq("stage2", file.path(contract$paths$stage2, "joint_model_inputs.rds")),
      eq("output-dir", contract$paths$fit_health), eq("run-id", contract$run_id),
      eq("stderr", file.path(contract$paths$logs, paste0("fit-", Sys.getenv("SLURM_JOB_ID", unset = ""), ".err")))
    ))
    contract <- record_gate(contract, production_gate_fit(contract))
    production_orchestration_write_status(contract, "fit", if (identical(contract$fit_gate_status, "PASS_WITH_WARNINGS")) "WARNING" else "PASS", start_time = start, input_artifact = file.path(contract$paths$stage3a, "joint_inla_build.rds"), output_artifact = file.path(contract$paths$stage3b, "joint_model_fit.rds"))
    invisible(contract)
  }, error = function(error) {
    production_orchestration_write_status(contract, "fit", "FAIL", start_time = start, input_artifact = file.path(contract$paths$stage3a, "joint_inla_build.rds"), error = error)
    stop(error)
  })
}

stage_postfit <- function(contract, fit_job_id = "not-under-scheduler") {
  start <- Sys.time()
  fit <- production_orchestration_artifact_path(contract, "fit")
  build <- production_orchestration_artifact_path(contract, "stage3a")
  stage2 <- production_orchestration_artifact_path(contract, "stage2")
  production_orchestration_write_status(contract, "postfit", "RUNNING", start_time = start, input_artifact = fit)
  tryCatch({
    dims <- contract$dynamic_dimensions %||% production_orchestration_dimension_contract(stage2, build)
    holdout <- file.path(contract$paths$extraction, paste0("holdout_predictions_", contract$run_id, ".csv"))
    run_command(file.path(repo_root, "scripts", "extract_joint_inla_results.R"), c(
      eq("repo-root", repo_root), eq("build", build), eq("fit", fit), eq("stage2", stage2),
      eq("output-dir", contract$paths$extraction), eq("run-id", contract$run_id)
    ))
    run_command(file.path(repo_root, "scripts", "run_joint_inla_validation.R"), c(
      eq("repo-root", repo_root), eq("acceptance-mode", "production"), eq("build", build), eq("fit", fit),
      eq("holdout", holdout), eq("stage2", stage2), eq("output-dir", contract$paths$validation),
      eq("run-id", contract$run_id), eq("source-fit-job", fit_job_id)
    ))
    run_command(file.path(repo_root, "scripts", "run_joint_inla_projection.R"), c(
      eq("repo-root", repo_root), eq("build", build), eq("fit", fit), eq("stage2", stage2),
      eq("run-manifest", file.path(contract$paths$metadata, "run_manifest.yml")),
      eq("run-id", contract$run_id), eq("output-dir", contract$paths$projection),
      eq("expected-rows", dims$prediction_rows), eq("expected-weeks", dims$modeled_weeks),
      eq("expected-groups", dims$groups$quarter_groups),
      eq("unseen-admin-policy", contract$administrative_support_policy %||% "fail")
    ))
    projection_metadata_path <- file.path(contract$paths$projection, paste0("prediction_projection_metadata_", contract$run_id, ".rds"))
    if (!file.exists(projection_metadata_path)) stop("Projection metadata is missing: ", projection_metadata_path)
    projection_metadata <- readRDS(projection_metadata_path)
    contract$administrative_support_summary <- production_orchestration_administrative_support_summary(
      projection_metadata$administrative_support,
      contract$administrative_support_policy %||% "fail",
      projection_metadata$output_paths$admin_audit %||% NA_character_
    )
    production_orchestration_write_manifest(contract)
    run_command(file.path(repo_root, "scripts", "run_joint_inla_rasterization.R"), c(
      "--repo-root", repo_root, "--phase2-output", contract$paths$projection, "--stage2-artifact", stage2,
      "--output", contract$paths$raster, "--run-id", contract$run_id,
      "--expected-weeks", dims$modeled_weeks, "--expected-rows", dims$prediction_rows, "--no-diagnostics"
    ))
    temperature_threshold <- contract$settings$cfg$reporting$temperature_mask$threshold_c %||% 16.0
    run_command(file.path(repo_root, "scripts", "run_structural_surface_diagnostics.R"), c(
      "--fit", fit, "--build", build, "--stage2", stage2, "--phase2", contract$paths$projection,
      "--phase3", contract$paths$raster, "--observations", contract$input$observations,
      "--output-root", contract$paths$structural, "--run-id", contract$run_id,
      "--expected-weeks", dims$modeled_weeks, "--expected-cells", dims$supported_cells,
      "--coordinate-source", "lonlat", "--source-crs", contract$spatial$observation_crs,
      "--temperature-variable", "mintemp", "--temperature-threshold", temperature_threshold
    ))
    masked_args <- c(
      "--stage2", stage2, "--structural-root", contract$paths$structural, "--observations", contract$input$observations,
      "--output-root", contract$paths$masked, "--run-id", contract$run_id, "--threshold-celsius", temperature_threshold,
      "--expected-weeks", dims$modeled_weeks, "--expected-cells", dims$supported_cells,
      "--coordinate-source", "lonlat", "--source-crs", contract$spatial$observation_crs
    )
    canonical_root <- contract$settings$cfg$reporting$canonical_report_root
    if (!is.null(canonical_root) && nzchar(as.character(canonical_root))) {
      masked_args <- c(masked_args, "--canonical-report-root", production_orchestration_resolve_path(canonical_root, dirname(contract$config$path)))
    }
    run_command(file.path(repo_root, "scripts", "run_masked_structural_rpi_diagnostics.R"), masked_args)
    reporting_args <- c(
      "--repo-root", repo_root, "--run-id", contract$run_id, "--output-root", contract$paths$reporting,
      "--fit", fit, "--build", build, "--stage2", stage2, "--phase2", contract$paths$projection,
      "--phase3-root", contract$paths$raster, "--observation-input", contract$input$observations,
      "--rpi-observations", contract$input$observations, "--rpi-coordinate-source", "lonlat", "--rpi-coordinate-crs", contract$spatial$observation_crs,
      "--structural-root", contract$paths$structural, "--masked-structural-root", contract$paths$masked,
      production_orchestration_reporting_boundary_args(contract),
      "--expected-weeks", dims$modeled_weeks, "--expected-cells", dims$supported_cells,
      "--expected-start-week", dims$horizon_start, "--expected-end-week", dims$horizon_end,
      "--temperature-threshold", temperature_threshold, "--fit-job-id", fit_job_id,
      "--rpi-quantile", contract$settings$cfg$reporting$rpi$quantile %||% 0.10
    )
    run_command(file.path(repo_root, "scripts", "run_postfit_reporting.R"), reporting_args)
    reporting_paths <- production_gate_postfit_reporting_paths(contract)
    threshold_path <- reporting_paths$threshold
    if (!file.exists(threshold_path)) stop("Post-fit reporting did not emit the dynamic RPI threshold artifact.")
    threshold_artifact <- readRDS(threshold_path)
    if (is.null(threshold_artifact$threshold_value) || length(threshold_artifact$threshold_value) != 1L || !is.finite(as.numeric(threshold_artifact$threshold_value))) stop("Dynamic RPI threshold artifact is missing a finite threshold value.")
    reporting_summary_path <- reporting_paths$summary
    if (!file.exists(reporting_summary_path)) stop("Post-fit reporting did not emit its QA summary.")
    reporting_summary <- utils::read.csv(reporting_summary_path, stringsAsFactors = FALSE)
    reporting_status <- toupper(as.character(reporting_summary$status[[1L]]))
    if (identical(reporting_status, "FAIL")) stop("Post-fit reporting QA reported FAIL.")
    contract$dynamic_rpi_threshold <- as.numeric(threshold_artifact$threshold_value)
    contract$final_reporting_path <- normalizePath(reporting_paths$root, mustWork = TRUE)
    contract <- record_gate(contract, production_gate_postfit(contract, dims))
    contract <- production_orchestration_set_stage_terminal_state(contract, "postfit", contract$postfit_gate_status)
    contract$final_summary_path <- production_orchestration_write_final_summary(contract)
    production_orchestration_write_manifest(contract)
    if (!is.null(contract$refresh_request$document)) contract$release_manifest <- production_release_write_model_manifest(contract)
    production_orchestration_write_status(contract, "postfit", if (identical(contract$postfit_gate_status, "PASS_WITH_WARNINGS")) "WARNING" else "PASS", start_time = start, input_artifact = fit, output_artifact = threshold_path)
    invisible(contract)
  }, error = function(error) {
    end_time <- Sys.time()
    job_id <- Sys.getenv("SLURM_JOB_ID", unset = contract$job_ids$postfit %||% "not-under-scheduler")
    production_orchestration_write_status(contract, "postfit", "FAIL", start_time = start, end_time = end_time,
      input_artifact = fit, error = error, job_id = job_id)
    contract <- production_orchestration_set_stage_terminal_state(contract, "postfit", "FAIL",
      error = error, job_id = job_id, end_time = end_time)
    production_orchestration_write_manifest(contract)
    stop(error)
  })
}

execute_stage <- function(contract, stage, fit_job_id = "not-under-scheduler") {
  if (stage == "prepare") return(stage_prepare(contract))
  if (stage == "fit") return(stage_fit(contract))
  if (stage == "postfit") return(stage_postfit(contract, fit_job_id))
  stop("Unsupported stage: ", stage, call. = FALSE)
}

contract <- load_or_create_contract()
if (!is.null(refresh_request) && identical(refresh_request$operation$mode, "adopt")) {
  if (identical(mode, "direct")) stop("Adopt requests cannot run in direct mode; use a governed submit after review or dry-run for planning.", call. = FALSE)
  fit_job_id_arg <- as.character(refresh_request$adoption$source_fit_job_id)
}
if (mode %in% c("submit", "direct", "dry-run")) {
  dry <- dry_run_requested
  if (!dry) contract <- prepare_contract(contract, write_files = TRUE)
  if (dry && is.null(refresh_request) && cds_upstream_provenance_configured(contract)) {
    contract <- production_orchestration_attach_cds_provenance(contract, write_files = FALSE)
  }
  if (!is.null(resume_arg)) {
    contract$resume_artifact_validation <- production_release_validate_resume_artifacts(contract, status_map(contract))
  }
  through <- production_orchestration_stage_alias(through_arg)
  resume_statuses <- if (dry && is.null(resume_arg)) list() else status_map(contract)
  from <- production_orchestration_select_resume_stage(resume_statuses, from_arg, through)
  plan <- NULL
  if (!is.null(refresh_request)) {
    if (!dry && !is.null(contract$execution_plan)) plan <- contract$execution_plan else plan <- production_release_plan(refresh_request, if (identical(refresh_request$operation$mode, "resume")) resume_statuses else list())
    if (identical(refresh_request$operation$mode, "adopt")) {
      plan$requested_scheduler_stages <- plan$scheduler_stages
      blocked <- !toupper(as.character(contract$adoption_validation$outcome)) %in% c("PASS", "PASS_WITH_WARNINGS")
      if (blocked) {
        plan$validation_status <- "BLOCKED"
        plan$blocking_reason <- contract$adoption_validation$reason %||% "Adoption validation did not pass."
        plan$scheduler_stages <- character()
      } else plan$validation_status <- "PASS_WITH_WARNINGS"
      production_release_assert_adoption_plan(plan)
      plan$reused_artifacts <- lapply(contract$adoption_validation$artifact_inputs[c("stage1", "stage2", "stage3a", "fit", "fit_metadata")], function(x) x[c("path", "sha256", "bytes")])
      plan$production_configuration_compatibility <- contract$adoption_validation$deployment_configuration_compatibility
      plan$registry_manifest <- contract$artifact_storage$registry_manifest %||% NA_character_
      plan$registry_manifest_sha256 <- contract$artifact_storage$registry_manifest_sha256 %||% NA_character_
      plan$product_run_root <- contract$run_root
    }
    stages_to_run <- plan$scheduler_stages
  } else {
    stages_to_run <- c("prepare", "fit", "postfit")
    if (!is.null(from)) {
      stages_to_run <- stages_to_run[!(stages_to_run == "prepare" & from != "prepare")]
      stages_to_run <- stages_to_run[!(stages_to_run == "fit" & (through == "prepare" || !from %in% c("prepare", "fit")))]
      stages_to_run <- stages_to_run[!(stages_to_run == "postfit" & through != "postfit")]
    } else stages_to_run <- character()
  }
  adoption_blocked <- !is.null(refresh_request) && identical(refresh_request$operation$mode, "adopt") &&
    !toupper(as.character(contract$adoption_validation$outcome)) %in% c("PASS", "PASS_WITH_WARNINGS")
  if (!length(stages_to_run) && !adoption_blocked) {
    print_contract(contract, dry = dry)
    cat("All requested stages already have accepted status; nothing to run.\n")
    quit(save = "no", status = 0L)
  }
  if (dry) {
    print_contract(contract, dry = TRUE)
    if (!is.null(refresh_request)) {
      cat("Requested execution plan: ", paste(plan$stage_sequence, collapse = " -> "), "\n", sep = "")
      if (identical(refresh_request$operation$mode, "adopt")) {
        cat("Adoption validation: ", plan$validation_status, "\n", sep = "")
        if (adoption_blocked) cat("Blocking reason: ", plan$blocking_reason, "\n", sep = "")
        cat("Historical fit job ID: ", plan$historical_fit_job_id, " (provenance only; no Slurm dependency)\n", sep = "")
        cat("Prepare jobs: none\nFit jobs: none\n")
        if (adoption_blocked) cat("Post-fit jobs: none; requested Post-fit is blocked pending provenance resolution\n")
        cat("Artifact registry destination: ", plan$artifact_registry_target, "\n", sep = "")
        cat("Artifact registration performed: no\n")
        cat("Production configuration compatible with candidate: ", plan$production_configuration_compatibility$matches, "\n", sep = "")
        for (role in names(plan$reused_artifacts)) cat(if (adoption_blocked) "Declared artifact " else "Reuse ", role, ": ", plan$reused_artifacts[[role]]$path, " SHA256=", plan$reused_artifacts[[role]]$sha256, "\n", sep = "")
        cat("Post-fit products would be written under: ", plan$product_run_root, "\n", sep = "")
      }
      cat("Scheduler jobs submitted: 0\n")
    }
    for (stage in stages_to_run) {
      profile <- contract$scheduler[[stage]]
      dependency <- if (!is.null(plan)) plan$dependencies[[stage]] %||% "none" else if (stage == "fit") "afterok:<prepare-job-id>" else if (stage == "postfit") "afterok:<fit-job-id>" else "none"
      cat("Job ", stage, ": account=", contract$scheduler$account, ", partition=", contract$scheduler$partition,
          ", cpus=", profile$cpus, ", mem=", profile$mem, ", time=", profile$time,
          ", dependency=", dependency, "\n", sep = "")
      stage_args <- c("--mode", "stage", "--config", config_path, "--run-id", contract$run_id, "--run-root", contract$run_root, "--stage", stage, "--repo-root", repo_root)
      cat("  command: ", production_orchestration_stage_command(repo_root, stage_args), "\n", sep = "")
    }
    quit(save = "no", status = if (adoption_blocked) 2L else 0L)
  }
  if (identical(mode, "direct")) {
    for (stage in stages_to_run) contract <- execute_stage(contract, stage, fit_job_id_arg)
    print_contract(contract, dry = FALSE)
    quit(save = "no", status = 0L)
  }
  jobs <- list()
  if (!is.null(refresh_request)) {
    current_request_sha <- production_release_sha256(attr(refresh_request, "request_path"))
    if (!identical(current_request_sha, attr(refresh_request, "request_sha256"))) stop("Refresh request changed after planning.", call. = FALSE)
    production_release_validate_request_inputs(refresh_request)
    if (identical(refresh_request$operation$mode, "adopt")) {
      for (artifact in contract$artifact_inputs) production_release_verify_file(artifact$path, artifact$sha256, artifact$bytes, "registered adoption artifact")
      production_release_verify_file(contract$artifact_storage$registry_manifest, contract$artifact_storage$registry_manifest_sha256, label = "registered artifact manifest")
    }
  }
  if (!is.null(resume_arg)) contract$resume_artifact_validation <- production_release_validate_resume_artifacts(contract, status_map(contract))
  for (stage in stages_to_run) {
    profile <- contract$scheduler[[stage]]
    dependency <- if (stage == "fit" && !is.null(jobs$prepare)) paste0("afterok:", jobs$prepare) else if (stage == "postfit" && !is.null(jobs$fit)) paste0("afterok:", jobs$fit) else NULL
    stage_args <- c("--mode", "stage", "--config", config_path, "--run-id", contract$run_id, "--run-root", contract$run_root, "--stage", stage, "--repo-root", repo_root)
    if (stage == "postfit") stage_args <- c(stage_args, "--fit-job-id", jobs$fit %||% fit_job_id_arg)
    wrap <- production_orchestration_stage_command(repo_root, stage_args)
    sbatch_args <- c("--parsable", paste0("--job-name=hominivorax-", stage), paste0("--account=", contract$scheduler$account),
                     paste0("--partition=", contract$scheduler$partition), paste0("--cpus-per-task=", profile$cpus),
                     paste0("--mem=", profile$mem), paste0("--time=", profile$time),
                     paste0("--output=", file.path(contract$paths$logs, paste0(stage, "-%j.out"))),
                     paste0("--error=", file.path(contract$paths$logs, paste0(stage, "-%j.err"))),
                     if (!is.null(dependency)) paste0("--dependency=", dependency),
                     production_orchestration_sbatch_wrap_arg(wrap))
    value <- system2("sbatch", sbatch_args, stdout = TRUE, stderr = TRUE)
    if (!length(value) || !is.null(attr(value, "status"))) stop("Unable to submit ", stage, " job: ", paste(value, collapse = " "), call. = FALSE)
    jobs[[stage]] <- sub(";.*$", "", trimws(value[[length(value)]]))
    contract$job_ids[[stage]] <- jobs[[stage]]
    if (identical(contract$operation_mode, "adopt") && identical(stage, "postfit")) {
      contract$execution_state <- "ADOPTED_POSTFIT_SUBMITTED"
    }
    production_orchestration_write_manifest(contract)
  }
  print_contract(contract, dry = FALSE)
  cat("Prepare job: ", contract$job_ids$prepare, "\nFit job: ", contract$job_ids$fit, "\nPost-fit job: ", contract$job_ids$postfit, "\n", sep = "")
  quit(save = "no", status = 0L)
}

if (identical(mode, "stage")) {
  if (is.null(stage_arg) || is.null(run_root_arg) || is.null(run_id_arg)) stop("Stage mode requires --stage, --run-id, and --run-root.", call. = FALSE)
  contract <- rehydrate_contract(production_orchestration_read_manifest(file.path(run_root_arg, "metadata", "run_manifest.yml")))
  execute_stage(contract, production_orchestration_stage_alias(stage_arg), fit_job_id_arg)
  quit(save = "no", status = 0L)
}

stop("Unknown orchestration mode: ", mode, call. = FALSE)

