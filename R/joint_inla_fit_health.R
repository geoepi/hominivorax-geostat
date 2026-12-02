# Pure post-fit provenance checks for the Stage 3B fit-health audit.

joint_inla_fit_health_initialization <- function(configured_mode, recorded_mode,
                                                theta_evidence = NULL) {
  if (is.null(theta_evidence)) theta_evidence <- list()
  normalize_modes <- function(value) {
    value <- tolower(trimws(as.character(value)))
    value <- value[!is.na(value) & nzchar(value)]
    unique(value)
  }

  supported_modes <- c("default", "previous_theta", "historical")
  configured <- normalize_modes(configured_mode)
  recorded <- normalize_modes(recorded_mode)
  # Initialization is provenance.  It must not be used as a fit-health
  # acceptance criterion merely because a run used a non-default source.
  # Internal contradictions are retained as a warning for operator review;
  # fit completion, convergence, finite summaries, and dimensions remain the
  # substantive blocking checks.
  mode_status <- "PASS"
  mode_details <- "Recorded initialization mode agrees with the configured supported mode."

  if (length(configured) != 1L || length(recorded) != 1L) {
    mode_status <- "WARNING"
    mode_details <- "Initialization configuration or recorded provenance is missing or internally contradictory."
  } else if (!configured %in% supported_modes || !recorded %in% supported_modes) {
    mode_status <- "WARNING"
    mode_details <- paste0("Unsupported initialization mode; supported modes are ", paste(supported_modes, collapse = ", "), ".")
  } else if (!identical(configured, recorded)) {
    mode_status <- "WARNING"
    mode_details <- "Recorded initialization mode does not match the mode recorded in the runtime configuration."
  }

  theta_status <- "PASS"
  theta_details <- "Theta initialization evidence is not required for this initialization mode."
  if (identical(recorded, "previous_theta")) {
    required <- c("theta_supplied", "theta_length_valid", "theta_order_verified", "compatibility_passed", "restart")
    evidence <- theta_evidence[required]
    missing <- required[vapply(evidence, is.null, logical(1L))]
    if (length(missing) || !all(vapply(evidence, isTRUE, logical(1L)))) {
      theta_status <- "WARNING"
      theta_details <- if (length(missing)) {
        paste0("Previous-theta provenance is incomplete; missing: ", paste(missing, collapse = ", "), ".")
      } else {
        "Previous-theta provenance is internally inconsistent or records a failed compatibility/restart check."
      }
    } else {
      theta_details <- "Previous-theta source, length/order, compatibility, and restart provenance are internally consistent."
    }
  }

  list(
    configured_mode = if (length(configured) == 1L) configured else NA_character_,
    recorded_mode = if (length(recorded) == 1L) recorded else NA_character_,
    supported_modes = supported_modes,
    mode_status = mode_status,
    mode_details = mode_details,
    theta_status = theta_status,
    theta_details = theta_details,
    status = if (mode_status == "WARNING" || theta_status == "WARNING") "WARNING" else "PASS"
  )
}

# Classify warning-like lines without changing fit acceptance criteria.
# Keep the exact stderr line and log path as audit provenance.
joint_inla_fit_warning_provenance <- function(lines = character(), source_log = NA_character_,
                                              available = TRUE) {
  source_log <- if (length(source_log)) as.character(source_log[[1L]]) else NA_character_
  if (!isTRUE(available)) {
    return(data.frame(
      warning_class = "UNAVAILABLE",
      occurrence = 0L,
      source_log = source_log,
      exact_message = NA_character_,
      disposition = "Fit stderr log unavailable; warning classification was not performed.",
      stringsAsFactors = FALSE
    ))
  }

  lines <- as.character(lines)
  lines <- lines[!is.na(lines)]
  warning_lines <- lines[grepl("warning|reinstall|vb\\.correction", lines, ignore.case = TRUE)]
  if (!length(warning_lines)) {
    return(data.frame(
      warning_class = "NONE",
      occurrence = 0L,
      source_log = source_log,
      exact_message = "No warning-like lines found.",
      disposition = "No stderr warnings detected.",
      stringsAsFactors = FALSE
    ))
  }

  warning_classes <- vapply(warning_lines, function(line) {
    if (grepl("iterative process seems to diverge.*vb\\.correction.*is aborted",
              line, ignore.case = TRUE)) {
      return("INLA_EXPERIMENTAL_VB_WARNING")
    }
    if (grepl("GEOS|GDAL|PROJ|terra|sf|reinstall", line, ignore.case = TRUE)) {
      return("ATLAS_RUNTIME_WARNING")
    }
    "UNCLASSIFIED_FIT_WARNING"
  }, character(1L))
  disposition <- ifelse(
    warning_classes == "INLA_EXPERIMENTAL_VB_WARNING",
    "Retained under the September 24, 2026 project handoff; nonblocking by itself when established Fit and fit-health criteria pass.",
    ifelse(warning_classes == "ATLAS_RUNTIME_WARNING",
      "Retained as Atlas runtime context.",
      "Retained for operator review; assess against the established Fit and fit-health criteria.")
  )

  data.frame(
    warning_class = warning_classes,
    occurrence = seq_along(warning_lines),
    source_log = rep(source_log, length(warning_lines)),
    exact_message = trimws(warning_lines),
    disposition = disposition,
    stringsAsFactors = FALSE
  )
}
