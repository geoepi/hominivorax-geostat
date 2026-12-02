repo_root <- normalizePath(".", mustWork = TRUE)
source(file.path(repo_root, "R", "joint_inla_fit_health.R"))

previous_theta_evidence <- list(
  theta_supplied = TRUE,
  theta_length_valid = TRUE,
  theta_order_verified = TRUE,
  compatibility_passed = TRUE,
  restart = TRUE
)

default_result <- joint_inla_fit_health_initialization("default", "default")
stopifnot(identical(default_result$status, "PASS"),
          identical(default_result$mode_status, "PASS"))

previous_theta_result <- joint_inla_fit_health_initialization(
  "previous_theta", "previous_theta", previous_theta_evidence
)
stopifnot(identical(previous_theta_result$status, "PASS"),
          identical(previous_theta_result$theta_status, "PASS"))

recorded_default_result <- joint_inla_fit_health_initialization(
  "previous_theta", "default", previous_theta_evidence
)
stopifnot(identical(recorded_default_result$status, "WARNING"),
          identical(recorded_default_result$mode_status, "WARNING"))

recorded_previous_theta_result <- joint_inla_fit_health_initialization(
  "default", "previous_theta", previous_theta_evidence
)
stopifnot(identical(recorded_previous_theta_result$status, "WARNING"),
          identical(recorded_previous_theta_result$mode_status, "WARNING"))

missing_theta_evidence_result <- joint_inla_fit_health_initialization(
  "previous_theta", "previous_theta", list()
)
stopifnot(identical(missing_theta_evidence_result$status, "WARNING"),
          identical(missing_theta_evidence_result$theta_status, "WARNING"))

failed_theta_compatibility_result <- joint_inla_fit_health_initialization(
  "previous_theta", "previous_theta", modifyList(previous_theta_evidence, list(compatibility_passed = FALSE))
)
stopifnot(identical(failed_theta_compatibility_result$status, "WARNING"))

failed_restart_result <- joint_inla_fit_health_initialization(
  "previous_theta", "previous_theta", modifyList(previous_theta_evidence, list(restart = FALSE))
)
stopifnot(identical(failed_restart_result$status, "WARNING"))

vb_warning <- "***[0] thread_num[0] warning *** iterative process seems to diverge, 'vb.correction' is aborted"
stderr_provenance <- joint_inla_fit_warning_provenance(
  c(vb_warning, vb_warning, "WARNING: different compile-time and runtime versions for GEOS found:",
    "WARNING: optimizer failed to converge"),
  source_log = "/run/logs/fit-123.err"
)
stopifnot(identical(stderr_provenance$warning_class,
                    c("INLA_EXPERIMENTAL_VB_WARNING", "INLA_EXPERIMENTAL_VB_WARNING",
                      "ATLAS_RUNTIME_WARNING", "UNCLASSIFIED_FIT_WARNING")),
          identical(stderr_provenance$occurrence, 1:4),
          all(stderr_provenance$source_log == "/run/logs/fit-123.err"),
          grepl("nonblocking by itself", stderr_provenance$disposition[[1L]], fixed = TRUE))

empty_stderr_provenance <- joint_inla_fit_warning_provenance(
  "Fit completed without warning-like output.", source_log = "/run/logs/fit-124.err"
)
stopifnot(identical(empty_stderr_provenance$warning_class, "NONE"),
          identical(empty_stderr_provenance$occurrence, 0L))

unavailable_stderr_provenance <- joint_inla_fit_warning_provenance(
  character(), source_log = NA_character_, available = FALSE
)
stopifnot(identical(unavailable_stderr_provenance$warning_class, "UNAVAILABLE"))
