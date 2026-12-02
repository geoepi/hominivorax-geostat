cds_upstream_provenance_required_products <- c(
  mintemp = "era5_mintemp",
  soilmoist = "era5_soilmoist",
  leafarea = "era5_lai_low",
  rhum = "agera5_relhum_min"
)

cds_upstream_provenance_require <- function(packages = c("digest", "jsonlite")) {
  missing <- packages[!vapply(packages, requireNamespace, logical(1L), quietly = TRUE)]
  if (length(missing)) stop("CDS upstream provenance requires: ", paste(missing, collapse = ", "), call. = FALSE)
  invisible(TRUE)
}

cds_upstream_provenance_scalar <- function(value) {
  if (is.null(value) || !length(value)) return(NA_character_)
  if (is.list(value)) value <- unlist(value, use.names = FALSE)
  if (!length(value) || is.na(value[[1L]])) return(NA_character_)
  value <- trimws(as.character(value[[1L]]))
  if (!nzchar(value)) NA_character_ else value
}

cds_upstream_provenance_values <- function(value) {
  if (is.null(value) || !length(value)) return(character())
  if (is.list(value)) value <- unlist(value, use.names = FALSE)
  value <- trimws(as.character(value))
  value[!is.na(value) & nzchar(value)]
}

cds_upstream_provenance_first <- function(object, fields) {
  for (field in fields) {
    if (!is.null(object[[field]])) {
      value <- cds_upstream_provenance_scalar(object[[field]])
      if (!is.na(value)) return(value)
    }
  }
  NA_character_
}

cds_upstream_provenance_field_values <- function(object, fields) {
  values <- unlist(lapply(fields, function(field) cds_upstream_provenance_values(object[[field]])), use.names = FALSE)
  sort(unique(values))
}

cds_upstream_provenance_json_vector <- function(values) {
  cds_upstream_provenance_require("jsonlite")
  values <- sort(unique(cds_upstream_provenance_values(values)))
  if (!length(values)) return("")
  as.character(jsonlite::toJSON(values, auto_unbox = FALSE, null = "null"))
}

cds_upstream_provenance_week_key <- function(label) {
  parsed <- production_orchestration_parse_week(label)
  paste(parsed$year, parsed$week, sep = "-")
}

cds_upstream_provenance_week_order <- function(label) {
  parsed <- production_orchestration_parse_week(label)
  parsed$year * 100L + parsed$week
}

cds_upstream_provenance_normalize_week <- function(value, object = NULL) {
  value <- cds_upstream_provenance_scalar(value)
  if (!is.na(value) && grepl("^20[0-9]{2}-W[0-9]{1,2}$", value, ignore.case = TRUE)) {
    return(production_orchestration_parse_week(value)$label)
  }
  if (!is.null(object)) {
    year <- cds_upstream_provenance_first(object, c("epiyear", "iso_year", "year"))
    week <- cds_upstream_provenance_first(object, c("epiweek", "iso_week", "week"))
    if (!is.na(year) && !is.na(week)) {
      return(production_orchestration_parse_week(sprintf("%s-W%s", year, week))$label)
    }
  }
  NA_character_
}

cds_upstream_provenance_json_read <- function(path) {
  cds_upstream_provenance_require("jsonlite")
  if (!file.exists(path)) stop("Required CDS provenance sidecar does not exist: ", path, call. = FALSE)
  value <- tryCatch(
    jsonlite::fromJSON(path, simplifyVector = FALSE),
    error = function(error) stop("CDS provenance sidecar is not parseable JSON: ", path, " (", conditionMessage(error), ")", call. = FALSE)
  )
  if (!is.list(value) || is.null(names(value))) stop("CDS provenance sidecar must contain a JSON object: ", path, call. = FALSE)
  value
}

cds_upstream_provenance_configured <- function(contract) {
  cfg <- contract$settings$cfg %||% list()
  preprocessing <- contract$settings$stages$preprocessing %||% list()
  operator_dynamic <- cfg$environmental_data$dynamic_covariates %||% list()
  stage_dynamic <- preprocessing$dynamic_covariates %||% list()
  dynamic <- if (length(operator_dynamic)) operator_dynamic else stage_dynamic
  paths <- unname(as.character(unlist(dynamic, use.names = FALSE)))
  supplied <- !is.null(cfg$upstream$cds_datagrab) || !is.null(preprocessing$upstream$cds_datagrab)
  native_v2 <- identical(suppressWarnings(as.integer(cfg$workflow_config_version)), 2L) &&
    identical(as.character(cfg$environmental_data$root), production_orchestration_environment_root())
  supplied || native_v2 || any(grepl("cds-datagrab-output", paths, fixed = TRUE))
}

cds_upstream_provenance_dynamic_specs <- function(contract) {
  cfg <- contract$settings$cfg %||% list()
  preprocessing <- contract$settings$stages$preprocessing %||% list()
  operator_dynamic <- cfg$environmental_data$dynamic_covariates %||% list()
  stage_dynamic <- preprocessing$dynamic_covariates %||% list()
  dynamic <- if (length(operator_dynamic)) operator_dynamic else stage_dynamic
  if ((!is.list(dynamic) && !is.character(dynamic)) || is.null(names(dynamic))) stop("CDS provenance requires named preprocessing dynamic_covariates.", call. = FALSE)
  required <- names(cds_upstream_provenance_required_products)
  aliases <- c(mintemp = "minimum_temperature", soilmoist = "soil_moisture", leafarea = "leaf_area_low", rhum = "relative_humidity")
  source_names <- ifelse(required %in% names(dynamic), required, unname(aliases[required]))
  if (!all(source_names %in% names(dynamic))) {
    stop("CDS provenance is missing required model covariates: ", paste(required[!(source_names %in% names(dynamic))], collapse = ", "), call. = FALSE)
  }
  paths <- vapply(required, function(name) {
    value <- dynamic[[unname(source_names[required == name])]]
    if (length(value) != 1L || is.na(value) || !nzchar(as.character(value))) stop("CDS provenance dynamic covariate path is missing for ", name, ".", call. = FALSE)
    normalizePath(as.character(value), mustWork = FALSE)
  }, character(1L))
  names(paths) <- required
  paths
}

cds_upstream_provenance_portfolio_roots <- function(contract, dynamic_paths) {
  cfg <- contract$settings$cfg %||% list()
  preprocessing <- contract$settings$stages$preprocessing %||% list()
  supplied <- cfg$upstream$cds_datagrab %||% preprocessing$upstream$cds_datagrab %||% list()
  configured <- supplied$portfolio_manifest_root %||% supplied$portfolio_root %||% supplied$portfolio_manifest
  configured <- if (is.null(configured) || !length(configured)) character() else normalizePath(as.character(configured), mustWork = FALSE)
  inferred <- unique(vapply(dynamic_paths, function(path) {
    normalizePath(file.path(dirname(dirname(dirname(dirname(path)))), "runs", "production", "_portfolio"), mustWork = FALSE)
  }, character(1L)))
  unique(c(configured, inferred))
}

cds_upstream_provenance_manifest_candidates <- function(roots) {
  files <- character()
  for (root in roots) {
    if (file.exists(root) && !dir.exists(root)) {
      files <- c(files, root)
    } else if (dir.exists(root)) {
      files <- c(files, list.files(root, pattern = "portfolio_manifest\\.json$", recursive = TRUE, full.names = TRUE, ignore.case = TRUE))
    }
  }
  sort(unique(normalizePath(files, mustWork = FALSE)))
}

cds_upstream_provenance_date <- function(value) {
  value <- cds_upstream_provenance_scalar(value)
  if (is.na(value)) return(as.Date(NA))
  parsed <- suppressWarnings(as.Date(value, tryFormats = c("%Y-%m-%d", "%Y-%m-%dT%H:%M:%SZ", "%Y-%m-%dT%H:%M:%OSZ")))
  if (is.na(parsed)) as.Date(NA) else parsed
}

cds_upstream_provenance_complete_weeks <- function(portfolio) {
  validation <- portfolio$validation %||% list()
  values <- cds_upstream_provenance_values(validation$expected_iso_weeks)
  if (!length(values)) values <- cds_upstream_provenance_values(portfolio$expected_iso_weeks)
  if (!length(values)) return(character())
  parsed <- vapply(values, function(value) production_orchestration_parse_week(value)$label, character(1L))
  parsed[order(vapply(parsed, cds_upstream_provenance_week_order, numeric(1L)))]
}

cds_upstream_provenance_portfolio_endpoint <- function(portfolio, fallback_week = NULL) {
  for (field in c("effective_requested_end", "portfolio_inventory_end", "known_observed_end", "requested_end", "requested_through")) {
    endpoint <- cds_upstream_provenance_date(portfolio[[field]])
    if (!is.na(endpoint)) return(endpoint)
  }
  if (!is.null(fallback_week) && length(fallback_week) && !is.na(fallback_week[[1L]])) {
    parsed <- production_orchestration_parse_week(fallback_week[[1L]])
    return(production_orchestration_week_start(parsed$year, parsed$week) + 6L)
  }
  as.Date(NA)
}

cds_upstream_provenance_assert_horizon_alignment <- function(model_horizon, cds_validated_through) {
  model <- tryCatch(
    production_orchestration_parse_week(model_horizon),
    error = function(error) stop("Model horizon evidence is malformed: ", conditionMessage(error), call. = FALSE)
  )
  cds_value <- cds_upstream_provenance_scalar(cds_validated_through)
  if (is.na(cds_value)) stop("CDS validated-through horizon evidence is missing.", call. = FALSE)
  cds <- tryCatch(
    production_orchestration_parse_week(cds_value),
    error = function(error) stop("CDS validated-through horizon evidence is malformed: ", conditionMessage(error), call. = FALSE)
  )
  if (cds_upstream_provenance_week_order(model$label) > cds_upstream_provenance_week_order(cds$label)) {
    stop(
      "Geostat horizon ", model$label,
      " exceeds validated CDS complete-week horizon ", cds$label, ".",
      call. = FALSE
    )
  }
  list(
    model_horizon_end = model$label,
    cds_validated_through = cds$label,
    alignment_status = if (identical(model$label, cds$label)) "equal" else "within_cds_horizon"
  )
}

cds_upstream_provenance_portfolio_product <- function(portfolio, product_id) {
  products <- portfolio$products %||% list()
  product <- products[[product_id]]
  if (is.null(product) || !is.list(product)) stop("CDS portfolio manifest lacks product record: ", product_id, call. = FALSE)
  product
}

cds_upstream_provenance_validate_portfolio <- function(portfolio, manifest_path, required_products, horizon_end) {
  if (!identical(tolower(cds_upstream_provenance_scalar(portfolio$status)), "success")) return(NULL)
  products <- portfolio$products %||% list()
  if (!all(required_products %in% names(products))) return(NULL)
  complete_weeks <- cds_upstream_provenance_complete_weeks(portfolio)
  if (!length(complete_weeks)) return(NULL)
  for (product_id in required_products) {
    product <- products[[product_id]]
    if (!is.list(product) || !identical(tolower(cds_upstream_provenance_scalar(product$status)), "success")) return(NULL)
    missing <- cds_upstream_provenance_values(product$weekly_missing)
    if (length(missing)) return(NULL)
    if (length(cds_upstream_provenance_values(product$weekly_sidecars_missing)) || length(cds_upstream_provenance_values(product$weekly_sidecars_invalid))) return(NULL)
    if (!is.null(product$weekly_validation_valid) && !isTRUE(as.logical(product$weekly_validation_valid[[1L]]))) return(NULL)
    weekly_present <- suppressWarnings(as.numeric(cds_upstream_provenance_scalar(product$weekly_present)))
    weekly_expected <- suppressWarnings(as.numeric(cds_upstream_provenance_scalar(product$weekly_expected)))
    if (is.na(weekly_present) || is.na(weekly_expected) || weekly_present < weekly_expected || weekly_expected < length(complete_weeks)) return(NULL)
  }
  validated_through <- complete_weeks[[length(complete_weeks)]]
  alignment <- tryCatch(
    cds_upstream_provenance_assert_horizon_alignment(horizon_end, validated_through),
    error = function(error) NULL
  )
  if (is.null(alignment)) return(NULL)
  endpoint <- cds_upstream_provenance_portfolio_endpoint(portfolio, validated_through)
  if (is.na(endpoint)) return(NULL)
  list(
    portfolio = portfolio,
    manifest_path = normalizePath(manifest_path, mustWork = TRUE),
    validated_through = validated_through,
    endpoint_date = endpoint,
    alignment_status = alignment$alignment_status
  )
}

cds_upstream_provenance_select_portfolio <- function(contract, dynamic_paths) {
  required_products <- unname(cds_upstream_provenance_required_products)
  roots <- cds_upstream_provenance_portfolio_roots(contract, dynamic_paths)
  candidates <- cds_upstream_provenance_manifest_candidates(roots)
  if (!length(candidates)) stop("No CDS portfolio manifest was found in: ", paste(roots, collapse = "; "), call. = FALSE)
  horizon_end <- contract$horizon$resolved_final_complete_epiweek
  valid <- lapply(candidates, function(path) {
    portfolio <- tryCatch(cds_upstream_provenance_json_read(path), error = function(error) NULL)
    if (is.null(portfolio)) return(NULL)
    tryCatch(cds_upstream_provenance_validate_portfolio(portfolio, path, required_products, horizon_end), error = function(error) NULL)
  })
  valid <- Filter(Negate(is.null), valid)
  if (!length(valid)) stop("No successful CDS portfolio manifest provides complete coverage through ", horizon_end, ".", call. = FALSE)
  endpoint <- as.numeric(vapply(valid, function(x) x$endpoint_date, as.Date(NA)))
  completed <- vapply(valid, function(x) cds_upstream_provenance_scalar(x$portfolio$completed_at %||% x$portfolio$started_at), character(1L))
  paths <- vapply(valid, function(x) x$manifest_path, character(1L))
  selected <- valid[[order(endpoint, completed, paths, decreasing = TRUE)[[1L]]]]
  selected$manifest_sha256 <- production_orchestration_hash_file(selected$manifest_path)
  selected
}

cds_upstream_provenance_weekly_index <- function(path, expected_labels) {
  if (!dir.exists(path)) stop("CDS weekly raster directory does not exist: ", path, call. = FALSE)
  files <- list.files(path, pattern = "\\.(tif|grd)$", full.names = TRUE, ignore.case = TRUE)
  if (!length(files)) stop("No CDS weekly rasters found in: ", path, call. = FALSE)
  match <- regexec("(?i)(?:^|[^0-9])(20[0-9]{2})[^0-9]+(?:w(?:eek)?[-_ ]*)?([0-9]{1,2})(?=[^0-9]|$)", basename(files), perl = TRUE)
  groups <- regmatches(basename(files), match)
  year <- vapply(groups, function(x) if (length(x) >= 3L) as.integer(x[[2L]]) else NA_integer_, integer(1L))
  week <- vapply(groups, function(x) if (length(x) >= 3L) as.integer(x[[3L]]) else NA_integer_, integer(1L))
  if (anyNA(year) || anyNA(week)) stop("Every CDS weekly raster must encode an ISO year and week: ", path, call. = FALSE)
  if (any(week < 1L | week > 53L)) stop("CDS weekly raster contains an invalid ISO week: ", path, call. = FALSE)
  keys <- paste(year, week, sep = "-")
  if (anyDuplicated(keys)) stop("Duplicate CDS weekly raster year-week keys: ", path, call. = FALSE)
  expected_keys <- vapply(expected_labels, cds_upstream_provenance_week_key, character(1L))
  missing <- setdiff(expected_keys, keys)
  if (length(missing)) stop("CDS weekly raster directory lacks required weeks in ", path, ": ", paste(missing, collapse = ", "), call. = FALSE)
  data.frame(file = normalizePath(files, mustWork = TRUE), key = keys, stringsAsFactors = FALSE)
}

cds_upstream_provenance_source_workflow_id <- function(portfolio, product_id) {
  ids <- portfolio$source_workflow_ids
  if (is.list(ids) && !is.null(names(ids)) && product_id %in% names(ids)) return(cds_upstream_provenance_scalar(ids[[product_id]]))
  ids <- cds_upstream_provenance_values(ids)
  product_ids <- cds_upstream_provenance_values(portfolio$product_ids)
  if (length(ids) && length(product_ids) == length(ids) && product_id %in% product_ids) return(ids[[match(product_id, product_ids)]])
  NA_character_
}

cds_upstream_provenance_row <- function(contract, product_id, model_covariate, workflow_id, epiweek, raster_path, sidecar_path, sidecar) {
  product_in_sidecar <- cds_upstream_provenance_first(sidecar, c("product_id", "variable_id", "product", "variable"))
  if (is.na(product_in_sidecar) || !identical(product_in_sidecar, product_id)) stop("CDS sidecar product does not match expected product for ", raster_path, call. = FALSE)
  week_in_sidecar <- cds_upstream_provenance_normalize_week(sidecar$week_id %||% sidecar$epiweek, sidecar)
  if (is.na(week_in_sidecar) || !identical(week_in_sidecar, epiweek)) stop("CDS sidecar week does not match expected week for ", raster_path, call. = FALSE)
  output_sha <- cds_upstream_provenance_first(sidecar, c("output_sha256", "output_sha", "sha256"))
  if (is.na(output_sha) || !grepl("^[A-Fa-f0-9]{64}$", output_sha)) stop("CDS sidecar lacks an authoritative 64-character output_sha256 for ", raster_path, call. = FALSE)
  input_fingerprint <- cds_upstream_provenance_first(sidecar, c("input_fingerprint", "reuse_input_fingerprint"))
  if (is.na(input_fingerprint)) stop("CDS sidecar lacks input_fingerprint for ", raster_path, call. = FALSE)
  request_hashes <- cds_upstream_provenance_field_values(sidecar, c("source_request_hashes", "source_request_hash", "request_hashes", "request_hash"))
  data.frame(
    workflow_id = if (is.na(workflow_id)) "" else workflow_id,
    product_id = product_id,
    model_covariate = model_covariate,
    epiweek = epiweek,
    input_raster_path = normalizePath(raster_path, mustWork = TRUE),
    sidecar_path = normalizePath(sidecar_path, mustWork = TRUE),
    sidecar_sha256 = production_orchestration_hash_file(sidecar_path),
    output_sha256 = tolower(output_sha),
    input_fingerprint = input_fingerprint,
    source_family_id = cds_upstream_provenance_first(sidecar, c("source_family_id", "source_family")) %||% "",
    source_request_hashes = cds_upstream_provenance_json_vector(request_hashes),
    variable_spec_hash = cds_upstream_provenance_first(sidecar, c("variable_spec_hash", "spec_hash")) %||% "",
    aggregation_algorithm_version = cds_upstream_provenance_first(sidecar, c("aggregation_algorithm_version", "aggregation_version")) %||% "",
    weekly_statistic = cds_upstream_provenance_first(sidecar, c("weekly_statistic", "statistic")) %||% "",
    template_sha256 = cds_upstream_provenance_first(sidecar, c("template_sha256", "template_checksum")) %||% "",
    intermediate_artifact_path = normalizePath(file.path(contract$paths$stage1, "model_inputs.rds"), mustWork = FALSE),
    stringsAsFactors = FALSE
  )
}

cds_upstream_provenance_canonical_text <- function(data) {
  cds_upstream_provenance_require("jsonlite")
  columns <- c("workflow_id", "product_id", "model_covariate", "epiweek", "input_raster_path", "sidecar_path", "sidecar_sha256", "output_sha256", "input_fingerprint", "source_family_id", "source_request_hashes", "variable_spec_hash", "aggregation_algorithm_version", "weekly_statistic", "template_sha256")
  data <- data[order(data$product_id, data$model_covariate, data$epiweek), columns, drop = FALSE]
  if (!nrow(data)) return("")
  paste(vapply(seq_len(nrow(data)), function(i) as.character(jsonlite::toJSON(as.list(data[i, columns, drop = FALSE]), auto_unbox = TRUE, null = "null", digits = NA)), character(1L)), collapse = "\n")
}

cds_upstream_provenance_fingerprint <- function(data) {
  cds_upstream_provenance_require("digest")
  digest::digest(cds_upstream_provenance_canonical_text(data), algo = "sha256", serialize = FALSE)
}

cds_upstream_provenance_product_summary <- function(rows, product_id, model_covariate, validated_through) {
  selected <- rows[rows$product_id == product_id, , drop = FALSE]
  list(
    product_id = product_id,
    model_covariate = model_covariate,
    weeks = nrow(selected),
    first_epiweek = selected$epiweek[[1L]],
    last_epiweek = selected$epiweek[[nrow(selected)]],
    fingerprint = cds_upstream_provenance_fingerprint(selected),
    validated_through = validated_through
  )
}

cds_upstream_provenance_build <- function(contract) {
  cds_upstream_provenance_require()
  dynamic_paths <- cds_upstream_provenance_dynamic_specs(contract)
  expected_labels <- contract$horizon$modeled_week_labels
  selected <- cds_upstream_provenance_select_portfolio(contract, dynamic_paths)
  rows <- list()
  index <- 0L
  for (model_covariate in names(cds_upstream_provenance_required_products)) {
    product_id <- unname(cds_upstream_provenance_required_products[[model_covariate]])
    weekly <- cds_upstream_provenance_weekly_index(dynamic_paths[[model_covariate]], expected_labels)
    workflow_id <- cds_upstream_provenance_source_workflow_id(selected$portfolio, product_id)
    for (epiweek in expected_labels) {
      raster_path <- weekly$file[weekly$key == cds_upstream_provenance_week_key(epiweek)]
      if (length(raster_path) != 1L) stop("CDS weekly raster selection is not unique for ", product_id, " ", epiweek, call. = FALSE)
      sidecar_path <- paste0(raster_path, ".json")
      sidecar <- cds_upstream_provenance_json_read(sidecar_path)
      index <- index + 1L
      rows[[index]] <- cds_upstream_provenance_row(contract, product_id, model_covariate, workflow_id, epiweek, raster_path, sidecar_path, sidecar)
    }
  }
  rows <- do.call(rbind, rows)
  rows <- rows[order(rows$product_id, rows$model_covariate, rows$epiweek), , drop = FALSE]
  rownames(rows) <- NULL
  product_summaries <- lapply(names(cds_upstream_provenance_required_products), function(model_covariate) {
    cds_upstream_provenance_product_summary(rows, unname(cds_upstream_provenance_required_products[[model_covariate]]), model_covariate, selected$validated_through)
  })
  names(product_summaries) <- unname(cds_upstream_provenance_required_products)
  list(
    rows = rows,
    selected = selected,
    product_summaries = product_summaries,
    overall_fingerprint = cds_upstream_provenance_fingerprint(rows),
    horizon_start = expected_labels[[1L]],
    horizon_end = expected_labels[[length(expected_labels)]],
    dynamic_paths = dynamic_paths
  )
}

production_orchestration_attach_cds_provenance <- function(contract, write_files = TRUE) {
  built <- cds_upstream_provenance_build(contract)
  alignment <- cds_upstream_provenance_assert_horizon_alignment(contract$horizon$resolved_final_complete_epiweek, built$selected$validated_through)
  metadata <- contract$paths$metadata
  artifact_path <- file.path(metadata, "upstream_cds_provenance.csv")
  certificate_path <- file.path(metadata, "cds_coverage_certificate.yml")
  certificate <- list(
    provider = "cds-datagrab",
    status = "PASS",
    portfolio_run_id = cds_upstream_provenance_scalar(built$selected$portfolio$run_id),
    portfolio_manifest_path = built$selected$manifest_path,
    portfolio_manifest_sha256 = built$selected$manifest_sha256,
    horizon_start = built$horizon_start,
    horizon_end = built$horizon_end,
    validated_through = built$selected$validated_through,
    model_horizon_end = alignment$model_horizon_end,
    cds_validated_through = alignment$cds_validated_through,
    alignment_status = alignment$alignment_status,
    required_products = lapply(built$product_summaries, function(summary) summary[c("product_id", "model_covariate", "weeks", "first_epiweek", "last_epiweek", "validated_through")]),
    coverage_result = "all required CDS products cover the geostat horizon"
  )
  if (isTRUE(write_files)) {
    dir.create(metadata, recursive = TRUE, showWarnings = FALSE)
    utils::write.csv(built$rows, artifact_path, row.names = FALSE, na = "", quote = TRUE)
    production_orchestration_write_yaml(certificate, certificate_path)
    persisted <- yaml::read_yaml(certificate_path)
    persisted_alignment <- cds_upstream_provenance_assert_horizon_alignment(persisted$model_horizon_end %||% persisted$horizon_end, persisted$cds_validated_through %||% persisted$validated_through)
    if (!identical(persisted_alignment$alignment_status, alignment$alignment_status)) stop("Persisted CDS coverage certificate alignment status does not match the validated contract.", call. = FALSE)
  }
  artifact_sha <- if (isTRUE(write_files)) production_orchestration_hash_file(artifact_path) else NA_character_
  certificate_sha <- if (isTRUE(write_files)) production_orchestration_hash_file(certificate_path) else NA_character_
  provenance <- list(
    provider = "cds-datagrab",
    model_covariates = as.list(cds_upstream_provenance_required_products),
    consumer = list(stage = "preprocessing", script = "scripts/run_preprocessing.R", intermediate_artifact = normalizePath(file.path(contract$paths$stage1, "model_inputs.rds"), mustWork = FALSE)),
    detail_artifact = list(path = normalizePath(artifact_path, mustWork = FALSE), sha256 = artifact_sha, rows = nrow(built$rows)),
    overall_fingerprint = built$overall_fingerprint,
    product_fingerprints = lapply(built$product_summaries, function(summary) summary[c("product_id", "model_covariate", "weeks", "first_epiweek", "last_epiweek", "fingerprint", "validated_through")]),
    coverage_certificate = list(path = normalizePath(certificate_path, mustWork = FALSE), sha256 = certificate_sha, portfolio_run_id = certificate$portfolio_run_id, portfolio_manifest_path = certificate$portfolio_manifest_path, portfolio_manifest_sha256 = certificate$portfolio_manifest_sha256, status = certificate$status, validated_through = certificate$validated_through, model_horizon_end = certificate$model_horizon_end, cds_validated_through = certificate$cds_validated_through, alignment_status = certificate$alignment_status, result = certificate$coverage_result)
  )
  contract$upstream_provenance <- list(cds_datagrab = provenance)
  contract
}
