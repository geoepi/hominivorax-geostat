# Canonical post-fit reporting objects and deterministic renderers.
#
# This module consumes validated Stage 3B, Stage 2, Phase 2, and Phase 3
# artifacts.  It does not fit, validate, project, or rasterize a model.

`%||%` <- function(x, y) if (is.null(x)) y else x

postfit_reporting_require <- function(packages = character()) {
  missing <- packages[!vapply(packages, requireNamespace, logical(1L), quietly = TRUE)]
  if (length(missing)) stop("Post-fit reporting requires missing package(s): ", paste(missing, collapse = ", "))
  invisible(TRUE)
}

postfit_reporting_iso_timestamp <- function(value = Sys.time()) {
  format(value, "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC")
}

postfit_reporting_validate_run_id <- function(run_id) {
  if (length(run_id) != 1L || is.na(run_id) || !nzchar(as.character(run_id)) ||
      grepl("[/\\\\]", as.character(run_id)) || as.character(run_id) %in% c(".", "..")) {
    stop("run_id must be a single non-empty path-safe identifier.")
  }
  as.character(run_id)
}

postfit_reporting_output_paths <- function(output_root, run_id) {
  run_id <- postfit_reporting_validate_run_id(run_id)
  root <- normalizePath(file.path(output_root, run_id), mustWork = FALSE)
  list(
    root = root,
    objects = file.path(root, "objects"),
    tables = file.path(root, "tables"),
    figures = file.path(root, "figures"),
    spatial = file.path(root, "spatial"),
    metadata = file.path(root, "metadata"),
    qa = file.path(root, "qa"),
    manifest = file.path(root, "metadata", paste0("manifest_", run_id, ".csv")),
    metadata_rds = file.path(root, "metadata", paste0("reporting_metadata_", run_id, ".rds")),
    metadata_yml = file.path(root, "metadata", paste0("reporting_metadata_", run_id, ".yml"))
  )
}

postfit_reporting_product_names <- function() {
  c(
    "fixed_effects_tier1", "fixed_effects_tier2", "species_composition",
    "cattle_effect", "temporal_effects", "selected_week_maps", "model_summary",
    "potential_abundance", "tier2_eta_structural", "tier2_intensity_structural",
    "structural_potential_abundance", "structural_potential_abundance_temp_masked",
    "random_effect_summaries", "rpi_dynamic_threshold", "rpi", "rpi_class_summary",
    "rpi_class_map", "rpi_readiness"
  )
}

postfit_reporting_validate_product_manifest <- function(manifest) {
  if (!is.data.frame(manifest) ||
      !all(c("logical_product_name", "path", "checksum_sha256", "bytes") %in% names(manifest))) {
    stop("Post-fit product manifest lacks required artifact identity columns.")
  }
  required <- postfit_reporting_product_names()
  observed <- unique(as.character(manifest$logical_product_name))
  missing <- setdiff(required, observed)
  if (length(missing)) {
    stop("Post-fit product manifest is missing required categories: ", paste(missing, collapse = ", "))
  }
  required_rows <- manifest[as.character(manifest$logical_product_name) %in% required, , drop = FALSE]
  checksums <- as.character(required_rows$checksum_sha256)
  bytes <- suppressWarnings(as.numeric(required_rows$bytes))
  identity_ok <- nrow(required_rows) > 0L &&
    all(!is.na(required_rows$path) & nzchar(as.character(required_rows$path))) &&
    all(!is.na(checksums) & grepl("^[[:xdigit:]]{64}$", checksums)) &&
    all(is.finite(bytes) & bytes > 0)
  if (!identity_ok) stop("Post-fit product manifest contains invalid checksum or byte-size identities.")
  invisible(manifest)
}

postfit_reporting_spde_unit_audit <- function(build) {
  metadata <- build$spde_metadata
  if (!is.list(metadata) || !is.list(metadata$tier1) || !is.list(metadata$tier2)) {
    stop("Stage 3A metadata must expose tier1 and tier2 SPDE parameterization before spatial ranges can be reported.")
  }
  unit_to_m <- vapply(metadata[c("tier1", "tier2")], function(x) as.numeric(x$coordinate_unit_to_m %||% NA_real_), numeric(1L))
  prior_range <- vapply(metadata[c("tier1", "tier2")], function(x) as.numeric(x$prior_range_km %||% NA_real_), numeric(1L))
  if (any(!is.finite(unit_to_m)) || any(unit_to_m <= 0) || any(!is.finite(prior_range)) || any(prior_range <= 0)) {
    stop("Stage 3A SPDE metadata does not establish finite coordinate units and prior ranges for both tiers.")
  }
  list(
    status = "PASS",
    units = "km",
    coordinate_unit_to_m = unit_to_m,
    range_coordinate_units_to_km = unit_to_m / 1000,
    prior_range_km = prior_range,
    evidence = "Stage 3A spde_metadata records coordinate_unit_to_m and prior_range_km; posterior ranges are converted from mesh coordinate units to km using that metadata."
  )
}

postfit_reporting_hyperparameter_semantics <- function(parameter) {
  value <- tolower(as.character(parameter))
  if (grepl("range.*(tier1|tier1_field)|(tier1|tier1_field).*range", value)) return(c(component = "Tier 1 SPDE", parameter = "range", units = "km", scale = "spatial correlation distance"))
  if (grepl("stdev|standard.?deviation", value) && grepl("tier1|tier1_field", value)) return(c(component = "Tier 1 SPDE", parameter = "stdev", units = "latent scale", scale = "latent standard deviation"))
  if (grepl("precision", value) && grepl("week_steps|tier1.*week|weekly", value)) return(c(component = "Tier 1 weekly RW1", parameter = "precision", units = "inverse latent variance", scale = "RW1 precision"))
  if (grepl("precision", value) && grepl("admin", value)) return(c(component = "Tier 1 administrative IID", parameter = "precision", units = "inverse latent variance", scale = "IID precision"))
  if (grepl("range.*(tier2|tier2_field)|(tier2|tier2_field).*range", value)) return(c(component = "Tier 2 SPDE", parameter = "range", units = "km", scale = "spatial correlation distance"))
  if (grepl("stdev|standard.?deviation", value) && grepl("tier2|tier2_field", value)) return(c(component = "Tier 2 SPDE", parameter = "stdev", units = "latent scale", scale = "latent standard deviation"))
  if (grepl("copy|beta", value) && grepl("tier2|shared", value)) return(c(component = "Tier 2 copy/shared field", parameter = "copy coefficient", units = "coefficient", scale = "copy coefficient"))
  if (grepl("precision", value) && grepl("tier2.*week|tier2_week", value)) return(c(component = "Tier 2 weekly RW1", parameter = "precision", units = "inverse latent variance", scale = "RW1 precision"))
  if (grepl("precision", value) && grepl("cattle", value)) return(c(component = "Cattle RW2", parameter = "precision", units = "inverse latent variance", scale = "RW2 precision"))
  if (grepl("size|dispersion|nbinomial|negative.?binomial", value)) return(c(component = "Negative-binomial likelihood", parameter = "size/dispersion", units = "count-dispersion parameter", scale = "negative-binomial size"))
  c(component = "INLA hyperparameter", parameter = as.character(parameter), units = "model scale", scale = "reported INLA scale")
}

postfit_reporting_random_effect_summaries <- function(fit_artifact, build) {
  fit <- if (exists("joint_inla_extract_fit", mode = "function")) joint_inla_extract_fit(fit_artifact) else if (is.list(fit_artifact) && !is.null(fit_artifact$fit)) fit_artifact$fit else fit_artifact
  hyper <- as.data.frame(fit$summary.hyperpar, stringsAsFactors = FALSE)
  if (!nrow(hyper)) stop("The fit does not expose summary.hyperpar; random-effect summaries cannot be restored.")
  parameters <- rownames(hyper)
  if (is.null(parameters) || any(!nzchar(parameters))) {
    if ("parameter" %in% names(hyper)) parameters <- as.character(hyper$parameter) else stop("INLA hyperparameter names are unavailable; refusing to invent random-effect labels.")
  }
  unit_audit <- postfit_reporting_spde_unit_audit(build)
  rows <- lapply(seq_len(nrow(hyper)), function(i) {
    semantics <- postfit_reporting_hyperparameter_semantics(parameters[[i]])
    mean <- postfit_reporting_summary_value(hyper[i, , drop = FALSE], c("mean", "Mean"), "hyperparameter mean")[[1L]]
    sd <- postfit_reporting_summary_value(hyper[i, , drop = FALSE], c("sd", "SD"), "hyperparameter sd")[[1L]]
    q025 <- postfit_reporting_summary_value(hyper[i, , drop = FALSE], c("0.025quant", "q025", "quant0.025"), "hyperparameter 2.5% quantile")[[1L]]
    median <- postfit_reporting_summary_value(hyper[i, , drop = FALSE], c("0.5quant", "median", "q50"), "hyperparameter median")[[1L]]
    q975 <- postfit_reporting_summary_value(hyper[i, , drop = FALSE], c("0.975quant", "q975", "quant0.975"), "hyperparameter 97.5% quantile")[[1L]]
    mode <- postfit_reporting_summary_value(hyper[i, , drop = FALSE], c("mode", "Mode"), "hyperparameter mode", required = FALSE)[[1L]]
    scale_factor <- if (identical(semantics[["units"]], "km")) unit_audit$range_coordinate_units_to_km[[if (grepl("Tier 1", semantics[["component"]])) 1L else 2L]] else 1
    data.frame(component = unname(semantics[["component"]]), parameter = unname(semantics[["parameter"]]),
               mean = mean * scale_factor, sd = sd * scale_factor, q025 = q025 * scale_factor,
               median = median * scale_factor, q975 = q975 * scale_factor, mode = mode * scale_factor,
               units = unname(semantics[["units"]]), scale = unname(semantics[["scale"]]),
               source = "fit$summary.hyperpar", stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  attr(out, "spde_unit_audit") <- unit_audit
  out
}

postfit_reporting_random_effect_comparison <- function(reference, production,
                                                        reference_run = "reference", production_run = "production",
                                                        statistic = "mean") {
  required <- c("component", "parameter", statistic)
  if (!is.data.frame(reference) || !is.data.frame(production) || length(setdiff(required, names(reference))) || length(setdiff(required, names(production)))) {
    stop("Reference and production random-effect summaries must contain component, parameter, and the requested statistic.")
  }
  ref <- reference[, c("component", "parameter", statistic), drop = FALSE]
  prod <- production[, c("component", "parameter", statistic), drop = FALSE]
  names(ref)[3L] <- paste0("reference_", reference_run)
  names(prod)[3L] <- paste0("production_", production_run)
  out <- merge(ref, prod, by = c("component", "parameter"), all = FALSE)
  out$absolute_difference <- out[[paste0("production_", production_run)]] - out[[paste0("reference_", reference_run)]]
  out$ratio_or_fold_change <- ifelse(out[[paste0("reference_", reference_run)]] == 0, NA_real_, out[[paste0("production_", production_run)]] / out[[paste0("reference_", reference_run)]])
  out[, c("component", "parameter", paste0("reference_", reference_run), paste0("production_", production_run), "absolute_difference", "ratio_or_fold_change"), drop = FALSE]
}

postfit_reporting_assert_output_isolated <- function(output_root, run_id, overwrite = FALSE) {
  paths <- postfit_reporting_output_paths(output_root, run_id)
  if (dir.exists(paths$root) && length(list.files(paths$root, all.files = TRUE, recursive = TRUE, no.. = TRUE)) && !isTRUE(overwrite)) {
    stop("Refusing to write to non-empty reporting output root without explicit overwrite=TRUE: ", paths$root)
  }
  invisible(paths)
}

postfit_reporting_hash_file <- function(path) {
  if (is.null(path) || length(path) != 1L || is.na(path) || !file.exists(path)) return(NA_character_)
  if (!requireNamespace("digest", quietly = TRUE)) return(NA_character_)
  tryCatch(digest::digest(file = path, algo = "sha256"), error = function(e) NA_character_)
}

postfit_reporting_file_format <- function(path) {
  ext <- tolower(tools::file_ext(path))
  if (!nzchar(ext)) "file" else ext
}

postfit_reporting_summary_column <- function(data, candidates, label, required = TRUE) {
  found <- candidates[candidates %in% names(data)]
  if (!length(found)) {
    if (required) stop(label, " is missing; expected one of: ", paste(candidates, collapse = ", "))
    return(NULL)
  }
  found[[1L]]
}

postfit_reporting_summary_value <- function(data, candidates, label, required = TRUE) {
  column <- postfit_reporting_summary_column(data, candidates, label, required)
  if (is.null(column)) return(rep(NA_real_, nrow(data)))
  as.numeric(data[[column]])
}

postfit_reporting_effect_label <- function(term) {
  labels <- c(
    intercept1 = "Intercept",
    north = "Northing",
    road_dens = "Road density",
    night_illum = "Night illumination",
    intercept2 = "Intercept",
    mintemp = "Minimum temperature",
    soilmoist = "Soil moisture",
    leafarea = "Leaf area",
    rhum = "Relative humidity",
    cattle = "Cattle linear term",
    horses = "Horses",
    pigs = "Pigs",
    goats = "Goats",
    sheep = "Sheep",
    `mintemp:soilmoist` = "Minimum temperature × soil moisture",
    `mintemp:leafarea` = "Minimum temperature × leaf area"
  )
  value <- unname(labels[term])
  if (length(value) != 1L || is.na(value)) term else value
}

postfit_reporting_effect_source <- function(term) {
  sources <- c(
    intercept1 = "intercept1", north = "northing_km_s|northing_z", road_dens = "road_dens_s|road_density_log1p",
    night_illum = "night_illum_s|night_illumination_log1p", intercept2 = "intercept2",
    mintemp = "mintemp_s|mintemp_z", soilmoist = "soilmoist_s|soilmoist_z",
    leafarea = "leafarea_s|leafarea_z", rhum = "rhum_s|rhum_z", cattle = "cattle_log1p",
    horses = "horses_log1p", pigs = "pigs_log1p", goats = "goats_log1p", sheep = "sheep_log1p",
    `mintemp:soilmoist` = "mintemp_s × soilmoist_s", `mintemp:leafarea` = "mintemp_s × leafarea_s"
  )
  value <- unname(sources[term])
  if (length(value) != 1L || is.na(value)) term else value
}

postfit_reporting_effect_note <- function(term) {
  if (grepl("intercept", term, fixed = TRUE)) return("Model intercept on the component linear-predictor scale.")
  if (term %in% c("cattle", "horses", "pigs", "goats", "sheep")) return("Stage 2 log1p livestock feature; see source artifact for transformation details.")
  if (grepl(":", term, fixed = TRUE)) return("Interaction of Stage 2 transformed covariates.")
  if (term %in% c("north", "road_dens", "night_illum", "mintemp", "soilmoist", "leafarea", "rhum")) return("Stage 2 transformed or standardized covariate; see source artifact for units.")
  NA_character_
}

postfit_reporting_registry_value <- function(registry, term, field, default = NA_character_) {
  if (is.null(registry) || is.null(registry$covariates[[term]])) return(default)
  entry <- registry$covariates[[term]]
  value <- switch(
    field,
    source_units = entry$source$physical_units %||% entry$source$source_units,
    stored_units = entry$source$stored_mapped_units %||% entry$source$processed_value_units,
    transformation = entry$transformation$method,
    model_units = entry$transformation$output_units,
    source_path = entry$source$path,
    source_sha256 = entry$source$sha256,
    temporal_support = entry$temporal_support,
    reporting_label = entry$reporting_label,
    data_column = entry$transformation$output_column,
    coefficient_interpretation = entry$transformation$coefficient_interpretation,
    NULL
  )
  if (is.null(value) || !length(value) || is.na(value[[1L]])) default else as.character(value[[1L]])
}

postfit_reporting_fixed_effects <- function(fit_artifact, tier_terms = NULL) {
  if (!exists("joint_inla_extract_fixed_effects", mode = "function")) stop("Source R/joint_inla_extract.R before extracting fixed effects.")
  raw <- joint_inla_extract_fixed_effects(fit_artifact)
  if (!nrow(raw)) stop("The fit contains no fixed-effect summary rows.")
  build <- if (is.list(fit_artifact)) fit_artifact$build else NULL
  registry <- if (is.list(build)) build$covariate_registry else NULL
  registry_order <- registry$configuration$fixed_effects$reporting_order
  if (is.null(tier_terms) && !is.null(registry_order)) {
    tier_terms <- list(
      tier1 = as.character(unlist(registry_order$tier1, use.names = FALSE)),
      tier2 = as.character(unlist(registry_order$tier2, use.names = FALSE))
    )
  }
  tier_terms <- tier_terms %||% list(
    tier1 = c("intercept1", "north", "road_dens", "night_illum"),
    tier2 = c("intercept2", "mintemp", "soilmoist", "leafarea", "rhum", "cattle", "horses", "pigs", "goats", "sheep", "mintemp:soilmoist", "mintemp:leafarea")
  )
  all_terms <- unlist(tier_terms, use.names = FALSE)
  if (anyDuplicated(all_terms)) stop("tier_terms contains duplicate fixed-effect terms.")
  raw$term <- as.character(raw$term)
  raw$tier <- unname(vapply(raw$term, function(term) {
    hits <- names(tier_terms)[vapply(tier_terms, function(terms) term %in% terms, logical(1L))]
    if (length(hits) != 1L) NA_character_ else hits[[1L]]
  }, character(1L)))
  unexpected <- raw$term[is.na(raw$tier)]
  if (length(unexpected)) stop("Fitted fixed effects could not be assigned to exactly one reporting tier: ", paste(unexpected, collapse = ", "))
  raw$term_order <- match(raw$term, all_terms)
  raw <- raw[order(raw$tier, raw$term_order, raw$term), , drop = FALSE]
  raw$posterior_mean <- postfit_reporting_summary_value(raw, c("mean", "Mean"), "fixed-effect mean")
  raw$posterior_sd <- postfit_reporting_summary_value(raw, c("sd", "SD"), "fixed-effect SD")
  raw$q025 <- postfit_reporting_summary_value(raw, c("0.025quant", "Q0.025", "q025"), "fixed-effect 2.5% quantile")
  raw$median <- postfit_reporting_summary_value(raw, c("0.5quant", "Q0.5", "median"), "fixed-effect median")
  raw$q975 <- postfit_reporting_summary_value(raw, c("0.975quant", "Q0.975", "q975"), "fixed-effect 97.5% quantile")
  out <- data.frame(
    tier = raw$tier,
    term = raw$term,
    label = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "reporting_label", postfit_reporting_effect_label(term)), character(1L)),
    posterior_mean = raw$posterior_mean,
    posterior_sd = raw$posterior_sd,
    q025 = raw$q025,
    median = raw$median,
    q975 = raw$q975,
    effect_scale = ifelse(raw$tier == "tier1", "latent logit-scale deviation", "latent log-intensity deviation"),
    source_model_variable = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "data_column", postfit_reporting_effect_source(term)), character(1L)),
    units_transformation_note = vapply(raw$term, function(term) {
      interpretation <- postfit_reporting_registry_value(registry, term, "coefficient_interpretation")
      if (!is.na(interpretation)) paste0("Identity transformation; coefficient ", interpretation, ".") else postfit_reporting_effect_note(term)
    }, character(1L)),
    source_units = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "source_units"), character(1L)),
    stored_units = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "stored_units"), character(1L)),
    model_units = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "model_units"), character(1L)),
    transformation = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "transformation"), character(1L)),
    coefficient_interpretation = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "coefficient_interpretation"), character(1L)),
    temporal_support = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "temporal_support"), character(1L)),
    source_path = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "source_path"), character(1L)),
    source_sha256 = vapply(raw$term, function(term) postfit_reporting_registry_value(registry, term, "source_sha256"), character(1L)),
    stringsAsFactors = FALSE
  )
  rownames(out) <- NULL
  split(out, out$tier)
}

postfit_reporting_weight_summary <- function(mean, sd, q025, median, q975, weight) {
  if (!is.finite(weight)) return(c(mean = NA_real_, sd = NA_real_, q025 = NA_real_, median = NA_real_, q975 = NA_real_))
  if (weight >= 0) {
    c(mean = mean * weight, sd = abs(weight) * sd, q025 = q025 * weight, median = median * weight, q975 = q975 * weight)
  } else {
    c(mean = mean * weight, sd = abs(weight) * sd, q025 = q975 * weight, median = median * weight, q975 = q025 * weight)
  }
}

postfit_reporting_cattle_provenance <- function(stage2, cattle_units = NULL) {
  source_model_inputs <- stage2$provenance$source_model_inputs %||% NA_character_
  source_model_inputs <- if (length(source_model_inputs) == 1L) as.character(source_model_inputs) else NA_character_
  model_inputs <- NULL
  if (!is.na(source_model_inputs) && file.exists(source_model_inputs)) {
    model_inputs <- tryCatch(readRDS(source_model_inputs), error = function(e) NULL)
  }
  configuration <- model_inputs$configuration %||% list()
  static_covariates <- configuration$static_covariates %||% list()
  cattle_source_path <- static_covariates$cattle %||% NA_character_
  cattle_source_path <- if (length(cattle_source_path) == 1L) as.character(cattle_source_path) else NA_character_
  source_layer <- NA_character_
  source_crs <- NA_character_
  source_resolution <- c(NA_real_, NA_real_)
  if (!is.na(cattle_source_path) && file.exists(cattle_source_path) && requireNamespace("terra", quietly = TRUE)) {
    raster <- tryCatch(terra::rast(cattle_source_path), error = function(e) NULL)
    if (!is.null(raster)) {
      source_layer <- names(raster)[[1L]] %||% NA_character_
      source_crs <- terra::crs(raster, proj = TRUE)
      source_resolution <- as.numeric(terra::res(raster))
    }
  }
  derived_units <- if (!is.na(cattle_source_path) && grepl("cattle_density\\.tif$", cattle_source_path, ignore.case = TRUE) &&
                        identical(source_layer, "GLW4-2020.D-DA.CTL")) "individuals/km²" else NA_character_
  resolved_units <- if (!is.null(cattle_units) && length(cattle_units) == 1L && !is.na(cattle_units) && nzchar(cattle_units)) as.character(cattle_units) else derived_units
  units_status <- if (is.na(resolved_units)) "WARNING" else "PASS"
  units_evidence <- if (!is.na(cattle_units %||% NA_character_)) {
    "Explicit reporting input supplied by the caller."
  } else if (!is.na(derived_units)) {
    paste0("Stage 1 configuration points to ", cattle_source_path, "; the source band is ", source_layer,
           "; the raster CRS uses kilometres and the source variable is cattle density.")
  } else {
    "Exact cattle-density units were not established from the supplied Stage 2/Stage 1 provenance."
  }
  specification <- stage2$feature_metadata$specifications$cattle %||% list()
  bins <- specification$effective_bins %||% specification$requested_bins %||% NA_integer_
  transformation <- specification$transformation %||% "log1p(midpoint)"
  mid_definition <- paste0(
    "Midpoint of the ", bins, " Stage 2 Tier 2-fitted type-7 quantile bins on raw cattle density; ",
    "cattle_mid_log1p = log1p(cattle_mid), and cattle_q indexes the fitted support."
  )
  list(
    cattle_density_units = resolved_units,
    units_status = units_status,
    units_evidence = units_evidence,
    cattle_source_variable = "cattle",
    cattle_source_path = cattle_source_path,
    cattle_source_layer = source_layer,
    cattle_source_crs = source_crs,
    cattle_source_resolution = source_resolution,
    cattle_transformation = transformation,
    cattle_mid_definition = mid_definition,
    cattle_contribution_definition = "Weighted cattle_q RW2 posterior summary: latent RW2 summary multiplied by cattle_mid_log1p; raw latent summaries are retained separately."
  )
}

postfit_reporting_cattle_effect <- function(fit_artifact, stage2, units = NA_character_) {
  if (!exists("joint_inla_extract_cattle_effects", mode = "function")) stop("Source R/joint_inla_extract.R before extracting cattle effects.")
  raw <- joint_inla_extract_cattle_effects(fit_artifact, stage2)
  raw$cattle_q <- as.integer(raw$cattle_q)
  latent_mean <- postfit_reporting_summary_value(raw, c("mean", "Mean"), "cattle RW2 posterior mean")
  latent_sd <- postfit_reporting_summary_value(raw, c("sd", "SD"), "cattle RW2 posterior SD")
  latent_q025 <- postfit_reporting_summary_value(raw, c("0.025quant", "Q0.025", "q025"), "cattle RW2 2.5% quantile")
  latent_median <- postfit_reporting_summary_value(raw, c("0.5quant", "Q0.5", "median"), "cattle RW2 median")
  latent_q975 <- postfit_reporting_summary_value(raw, c("0.975quant", "Q0.975", "q975"), "cattle RW2 97.5% quantile")
  weighted <- t(vapply(seq_len(nrow(raw)), function(i) postfit_reporting_weight_summary(
    latent_mean[[i]], latent_sd[[i]], latent_q025[[i]], latent_median[[i]], latent_q975[[i]], raw$cattle_mid_log1p[[i]]
  ), numeric(5L)))
  out <- data.frame(
    model_index = raw$model_index,
    cattle_q = raw$cattle_q,
    cattle_mid = as.numeric(raw$cattle_mid),
    cattle_mid_log1p = as.numeric(raw$cattle_mid_log1p),
    active_count = as.integer(raw$active_count),
    full_count = as.integer(raw$full_count),
    observed_positive_count = as.integer(raw$observed_positive_count),
    fitted_level = as.logical(raw$fitted_level),
    active_bin = as.integer(raw$active_count) > 0L,
    support_status = ifelse(as.integer(raw$active_count) > 0L, "active_training_support", "inactive_training_support"),
    rw2_latent_mean = latent_mean,
    rw2_latent_sd = latent_sd,
    rw2_latent_q025 = latent_q025,
    rw2_latent_median = latent_median,
    rw2_latent_q975 = latent_q975,
    posterior_mean = weighted[, "mean"],
    posterior_sd = weighted[, "sd"],
    q025 = weighted[, "q025"],
    median = weighted[, "median"],
    q975 = weighted[, "q975"],
    units = rep(as.character(units), nrow(raw)),
    contribution_definition = "posterior cattle_q RW2 summary multiplied by cattle_mid_log1p, matching f(cattle_q, cattle_mid_log1p, model='rw2')",
    stringsAsFactors = FALSE
  )
  out[order(out$cattle_q), , drop = FALSE]
}

postfit_reporting_as_date <- function(x) {
  if (inherits(x, "Date")) return(x)
  if (inherits(x, c("POSIXct", "POSIXlt"))) return(as.Date(x))
  suppressWarnings(as.Date(as.character(x)))
}

postfit_reporting_temporal_effects <- function(build, fit_artifact, stage2) {
  if (!exists("joint_inla_extract_temporal_effects", mode = "function")) stop("Source R/joint_inla_extract.R before extracting temporal effects.")
  raw <- joint_inla_extract_temporal_effects(build, fit_artifact, stage2)
  raw$timestep <- as.integer(raw$timestep)
  raw$component <- as.character(raw$component)
  raw$tier <- ifelse(raw$component == "week_steps", "tier1", ifelse(raw$component == "tier2_week", "tier2", NA_character_))
  if (anyNA(raw$tier)) stop("Temporal extraction returned an unsupported component.")
  raw$posterior_mean <- postfit_reporting_summary_value(raw, c("mean", "Mean"), "temporal posterior mean")
  raw$posterior_sd <- postfit_reporting_summary_value(raw, c("sd", "SD"), "temporal posterior SD")
  raw$q025 <- postfit_reporting_summary_value(raw, c("0.025quant", "Q0.025", "q025"), "temporal 2.5% quantile")
  raw$median <- postfit_reporting_summary_value(raw, c("0.5quant", "Q0.5", "median"), "temporal median")
  raw$q975 <- postfit_reporting_summary_value(raw, c("0.975quant", "Q0.975", "q975"), "temporal 97.5% quantile")
  mapping <- stage2$temporal_mapping
  date_column <- postfit_reporting_summary_column(mapping, c("week_start", "date", "calendar_date"), "Stage 2 calendar-date mapping", required = FALSE)
  calendar_date <- if (is.null(date_column)) as.Date(rep(NA_character_, nrow(raw))) else postfit_reporting_as_date(mapping[[date_column]][match(raw$timestep, mapping$timestep)])
  out <- data.frame(
    timestep = raw$timestep,
    epiyear = as.integer(raw$epiyear),
    epiweek = as.integer(raw$epiweek),
    calendar_date = calendar_date,
    posterior_mean = raw$posterior_mean,
    posterior_sd = raw$posterior_sd,
    q025 = raw$q025,
    median = raw$median,
    q975 = raw$q975,
    component = raw$component,
    tier = raw$tier,
    scale_semantics = ifelse(raw$tier == "tier1", "latent logit-scale deviation", "latent log-intensity deviation"),
    stringsAsFactors = FALSE
  )
  out <- out[order(out$tier, out$timestep), , drop = FALSE]
  if (anyDuplicated(out[c("component", "timestep")])) stop("Temporal reporting object contains duplicate component/timestep rows.")
  out
}

postfit_reporting_host_cleanup_proposals <- function() {
  data.frame(
    host_normalized = c("monkey", "wildlife", "buffalino", "avian"),
    pattern = c("monkey", "wildlife", "buffal", "avian"),
    classification = c(
      "genuine additional identifiable host",
      "obvious spelling/format variant of an existing mapped host",
      "obvious spelling/format variant of an existing mapped host",
      "obvious spelling/format variant of an existing mapped host"
    ),
    proposed_common_name = c("Monkey", "Unspecified Wildlife", "Water Buffalo", "Birds"),
    proposed_broad_group = c("Wildlife", "Wildlife", "Livestock", "Birds"),
    mapping_evidence = c(
      "The existing preprocessing legacy_host_standardization() explicitly recognizes monkey as wildlife; the raw label is an identifiable host.",
      "The raw broad wildlife label is semantically covered by the existing Unspecified Wildlife reporting category; no species-level guess is made.",
      "The existing reporting lookup maps the bufal prefix to Water Buffalo, and legacy_host_standardization() explicitly lists buffalino as a bovine spelling variant; the doubled-f form is a conservative extension of that reporting lookup.",
      "Avian is a direct language variant of the existing Birds category; the existing lookup already recognizes bird/ave/aviar/ardeid labels."
    ),
    action = c(
      "Add the canonical monkey pattern under Wildlife.",
      "Add the wildlife pattern to the existing Unspecified Wildlife category.",
      "Add the doubled-f buffalo pattern to the existing Water Buffalo / Livestock category.",
      "Add the avian pattern to the existing Birds category."
    ),
    stringsAsFactors = FALSE
  )
}

postfit_reporting_host_lookup <- function(mapping_version = "historical-host-normalization-v2", include_cleanup = TRUE) {
  base <- data.frame(
    pattern = c(
      "bovin", "bufal|buffal", "suin|porc", "(?<!b)ovin", "caprin",
      "equin", "burro", "canin|carin", "felin", "human",
      "bird|ave|aviar|ardeid", "kinkaju", "sloth|perezos",
      "porcupin|porcuspin", "rabbit|lapine|leporid", "procyonlotor",
      "deer|crvido", "leon|lion", "leopard", "wildterrestrial|faunasilvestre",
      "other|unknown"
    ),
    common_name = c(
      "Cattle", "Water Buffalo", "Pig", "Sheep", "Goat", "Horse", "Donkey",
      "Dog", "Cat", "Human", "Birds", "Kinkajou", "Sloth", "Porcupine",
      "Rabbit/Hare", "Raccoon", "Deer", "Lion", "Leopard", "Unspecified Wildlife",
      "Unreported"
    ),
    broad_group = c(
      rep("Livestock", 5L), rep("Equids", 2L), rep("Companion Animals", 2L),
      "Human", "Birds", rep("Wildlife", 9L), "Unreported"
    ),
    mapping_version = mapping_version,
    stringsAsFactors = FALSE
  )
  if (!isTRUE(include_cleanup)) return(base)
  cleanup <- postfit_reporting_host_cleanup_proposals()
  extra <- cleanup[cleanup$host_normalized != "buffalino", c("pattern", "proposed_common_name", "proposed_broad_group"), drop = FALSE]
  names(extra) <- c("pattern", "common_name", "broad_group")
  extra$mapping_version <- mapping_version
  rbind(base, extra)
}

postfit_reporting_clean_host <- function(value) {
  value <- tolower(as.character(value))
  value[is.na(value)] <- ""
  gsub("[^a-z]", "", value, perl = TRUE)
}

postfit_reporting_host_composition_table <- function(assignments, denominator, denominator_type,
                                                      source_file, mapping_version,
                                                      major_threshold_pct = 1) {
  if (!nrow(assignments)) {
    return(data.frame(
      common_name = character(), broad_group = character(), count = integer(), prop = numeric(),
      pct = numeric(), tier = character(), denominator = integer(), denominator_type = character(),
      source_file = character(), mapping_version = character(), stringsAsFactors = FALSE
    ))
  }
  counts <- stats::aggregate(
    assignments$submission_row,
    by = list(common_name = assignments$common_name, broad_group = assignments$broad_group),
    FUN = length
  )
  names(counts)[names(counts) == "x"] <- "count"
  counts$prop <- counts$count / denominator
  counts$pct <- 100 * counts$prop
  counts$tier <- ifelse(counts$pct >= major_threshold_pct, "Major Hosts", "Minor Hosts (<1%)")
  counts$denominator <- denominator
  counts$denominator_type <- denominator_type
  counts$source_file <- source_file
  counts$mapping_version <- mapping_version
  broad_order <- c("Livestock", "Equids", "Companion Animals", "Human", "Wildlife", "Birds", "Unreported")
  counts$.broad_order <- match(counts$broad_group, broad_order)
  counts <- counts[order(counts$.broad_order, -counts$pct, counts$common_name), , drop = FALSE]
  counts$.broad_order <- NULL
  rownames(counts) <- NULL
  counts[, c("common_name", "broad_group", "count", "prop", "pct", "tier", "denominator", "denominator_type", "source_file", "mapping_version"), drop = FALSE]
}

postfit_reporting_host_unmatched_audit <- function(data, host_column = "host", source_file = NA_character_,
                                                   mapping_version = "historical-host-normalization-v2") {
  if (!is.data.frame(data)) stop("Host audit source must be a data frame.")
  if (length(host_column) != 1L || !host_column %in% names(data)) stop("Host audit source is missing host column: ", host_column)
  baseline <- postfit_reporting_host_lookup(mapping_version, include_cleanup = FALSE)
  proposals <- postfit_reporting_host_cleanup_proposals()
  raw_host <- as.character(data[[host_column]])
  normalized <- postfit_reporting_clean_host(raw_host)
  matched_baseline <- vapply(normalized, function(value) {
    nzchar(value) && any(vapply(baseline$pattern, function(pattern) grepl(pattern, value, perl = TRUE), logical(1L)))
  }, logical(1L))
  unmatched <- which(!matched_baseline)
  if (!length(unmatched)) {
    return(data.frame(
      source_row_id = integer(), host_raw = character(), host_normalized = character(),
      match_status = character(), proposed_mapping = character(), proposed_common_name = character(),
      proposed_broad_group = character(), classification = character(), mapping_evidence = character(),
      action = character(), source_file = character(), mapping_version = character(),
      stringsAsFactors = FALSE
    ))
  }
  rows <- lapply(unmatched, function(i) {
    proposal <- proposals[match(normalized[[i]], proposals$host_normalized), , drop = FALSE]
    has_proposal <- nrow(proposal) == 1L && !is.na(proposal$proposed_common_name[[1L]])
    data.frame(
      source_row_id = as.integer(i),
      host_raw = raw_host[[i]],
      host_normalized = normalized[[i]],
      match_status = if (has_proposal) "resolved_conservative_extension" else "unresolved",
      proposed_mapping = if (has_proposal) proposal$pattern[[1L]] else NA_character_,
      proposed_common_name = if (has_proposal) proposal$proposed_common_name[[1L]] else NA_character_,
      proposed_broad_group = if (has_proposal) proposal$proposed_broad_group[[1L]] else NA_character_,
      classification = if (has_proposal) proposal$classification[[1L]] else "truly unknown/unreported",
      mapping_evidence = if (has_proposal) proposal$mapping_evidence[[1L]] else "No conservative mapping was established from the raw label or repository documentation.",
      action = if (has_proposal) proposal$action[[1L]] else "Retain as Unreported; do not guess.",
      source_file = if (length(source_file) == 1L) as.character(source_file) else NA_character_,
      mapping_version = mapping_version,
      stringsAsFactors = FALSE
    )
  })
  do.call(rbind, rows)
}

postfit_reporting_host_composition <- function(data, host_column = "host", source_file = NA_character_,
                                               mapping_version = "historical-host-normalization-v2",
                                               major_threshold_pct = 1) {
  if (!is.data.frame(data)) stop("Host-composition source must be a data frame.")
  if (length(host_column) != 1L || !host_column %in% names(data)) stop("Host-composition source is missing host column: ", host_column)
  if (length(mapping_version) != 1L || is.na(mapping_version) || !nzchar(mapping_version)) stop("mapping_version must be a non-empty string.")
  if (length(major_threshold_pct) != 1L || !is.finite(major_threshold_pct) || major_threshold_pct <= 0) stop("major_threshold_pct must be positive.")

  lookup <- postfit_reporting_host_lookup(mapping_version)
  unmatched_audit <- postfit_reporting_host_unmatched_audit(data, host_column, source_file, mapping_version)
  raw_host <- as.character(data[[host_column]])
  cleaned_host <- postfit_reporting_clean_host(raw_host)
  matched_patterns <- lapply(cleaned_host, function(value) {
    if (!nzchar(value)) return(integer())
    which(vapply(lookup$pattern, function(pattern) grepl(pattern, value, perl = TRUE), logical(1L)))
  })
  n_matches <- lengths(matched_patterns)
  assignment_rows <- vector("list", length(raw_host))
  for (i in seq_along(raw_host)) {
    matches <- matched_patterns[[i]]
    if (!length(matches)) {
      assignment_rows[[i]] <- data.frame(
        submission_row = i, raw_host = raw_host[[i]], cleaned_host = cleaned_host[[i]],
        pattern = "unmatched", common_name = "Unreported", broad_group = "Unreported",
        match_count = 0L, matched = FALSE, stringsAsFactors = FALSE
      )
    } else {
      assignment_rows[[i]] <- data.frame(
        submission_row = rep.int(i, length(matches)), raw_host = rep.int(raw_host[[i]], length(matches)),
        cleaned_host = rep.int(cleaned_host[[i]], length(matches)), pattern = lookup$pattern[matches],
        common_name = lookup$common_name[matches], broad_group = lookup$broad_group[matches],
        match_count = rep.int(length(matches), length(matches)), matched = TRUE,
        stringsAsFactors = FALSE
      )
    }
  }
  assignments <- if (length(assignment_rows)) do.call(rbind, assignment_rows) else data.frame()
  rownames(assignments) <- NULL
  denominator <- nrow(assignments)
  primary <- postfit_reporting_host_composition_table(
    assignments, denominator, "expanded_host_assignments", source_file, mapping_version,
    major_threshold_pct = major_threshold_pct
  )

  first_rows <- lapply(seq_along(raw_host), function(i) {
    matches <- matched_patterns[[i]]
    if (!length(matches)) matches <- NA_integer_ else matches <- matches[[1L]]
    data.frame(
      submission_row = i, raw_host = raw_host[[i]], cleaned_host = cleaned_host[[i]],
      pattern = if (is.na(matches)) "unmatched" else lookup$pattern[[matches]],
      common_name = if (is.na(matches)) "Unreported" else lookup$common_name[[matches]],
      broad_group = if (is.na(matches)) "Unreported" else lookup$broad_group[[matches]],
      match_count = n_matches[[i]], matched = !is.na(matches), stringsAsFactors = FALSE
    )
  })
  first_assignments <- if (length(first_rows)) do.call(rbind, first_rows) else data.frame()
  first_table <- postfit_reporting_host_composition_table(
    first_assignments, nrow(data), "submission_rows_first_host", source_file, mapping_version,
    major_threshold_pct = major_threshold_pct
  )
  sensitivity <- merge(
    primary[, c("common_name", "broad_group", "count", "pct"), drop = FALSE],
    first_table[, c("common_name", "broad_group", "count", "pct"), drop = FALSE],
    by = c("common_name", "broad_group"), all = TRUE, suffixes = c("_expanded", "_first_host")
  )
  for (column in c("count_expanded", "pct_expanded", "count_first_host", "pct_first_host")) {
    sensitivity[[column]][is.na(sensitivity[[column]])] <- 0
  }
  sensitivity$pct_difference <- sensitivity$pct_expanded - sensitivity$pct_first_host
  sensitivity <- sensitivity[order(-sensitivity$pct_expanded, sensitivity$common_name), , drop = FALSE]
  rownames(sensitivity) <- NULL

  raw_trimmed <- trimws(raw_host)
  source_path <- if (length(source_file) == 1L && !is.na(source_file)) as.character(source_file) else NA_character_
  audit <- list(
    status = "PASS",
    source_role = "authoritative descriptive observation source; separate from fit provenance and RPI observations",
    source_file = source_path,
    source_sha256 = postfit_reporting_hash_file(source_path),
    source_row_count = nrow(data),
    source_column_names = paste(names(data), collapse = "|"),
    host_column = host_column,
    n_missing_or_blank_host = sum(is.na(raw_host) | !nzchar(raw_trimmed)),
    n_unique_raw_host = length(unique(raw_host)),
    n_submission_rows = nrow(data),
    n_expanded_host_assignments = denominator,
    n_compound_submission_rows = sum(n_matches > 1L),
    n_unmatched_submission_rows = sum(n_matches == 0L),
    n_assignments_unreported = sum(assignments$broad_group == "Unreported"),
    n_unmatched_before_cleanup = nrow(unmatched_audit),
    n_unmatched_after_cleanup = sum(n_matches == 0L),
    denominator_type = "expanded_host_assignments",
    denominator_discrepancy = denominator != nrow(data),
    mapping_version = mapping_version,
    major_threshold_pct = major_threshold_pct
  )
  list(
    table = primary,
    audit = audit,
    lookup = lookup,
    assignment_table = assignments,
    first_host_assignment_table = first_assignments,
    first_host_table = first_table,
    first_host_sensitivity = sensitivity,
    unmatched_audit = unmatched_audit
  )
}

postfit_reporting_host_audit_table <- function(host_object) {
  audit <- host_object$audit
  data.frame(
    metric = names(audit),
    value = vapply(audit, function(value) paste(as.character(value), collapse = "|"), character(1L)),
    stringsAsFactors = FALSE
  )
}

postfit_reporting_species_composition <- function(data, species_column, cohort_definition,
                                                   category_column = NULL, major_threshold = 0.01,
                                                   standardize = NULL) {
  if (!is.data.frame(data)) stop("Species source must be a data frame.")
  if (!species_column %in% names(data)) stop("Species source is missing species column: ", species_column)
  if (length(cohort_definition) != 1L || !nzchar(as.character(cohort_definition))) stop("cohort_definition must explicitly identify the denominator cohort.")
  if (length(major_threshold) != 1L || !is.finite(major_threshold) || major_threshold <= 0 || major_threshold >= 1) stop("major_threshold must be between 0 and 1.")
  species <- as.character(data[[species_column]])
  species[is.na(species) | !nzchar(trimws(species))] <- "unreported"
  if (!is.null(standardize)) species <- as.character(standardize(species))
  if (is.null(category_column)) {
    category <- rep("unreported", length(species))
  } else {
    if (!category_column %in% names(data)) stop("Species source is missing category column: ", category_column)
    category <- as.character(data[[category_column]])
    category[is.na(category) | !nzchar(trimws(category))] <- "unreported"
  }
  counts <- as.data.frame(table(species), stringsAsFactors = FALSE)
  names(counts) <- c("host_species", "count")
  category_map <- data.frame(host_species = species, broad_category = category, stringsAsFactors = FALSE)
  category_map <- category_map[!duplicated(category_map$host_species), , drop = FALSE]
  counts <- merge(counts, category_map, by = "host_species", all.x = TRUE, sort = FALSE)
  counts <- counts[order(-counts$count, counts$host_species), , drop = FALSE]
  counts$percentage <- counts$count / sum(counts$count)
  counts$major_minor <- ifelse(counts$percentage >= major_threshold, "Major Hosts", "Minor Hosts (<1%)")
  counts$major_threshold <- major_threshold
  counts$denominator_n <- sum(counts$count)
  counts$cohort_definition <- as.character(cohort_definition)
  counts <- counts[, c("host_species", "count", "percentage", "broad_category", "major_minor", "major_threshold", "denominator_n", "cohort_definition"), drop = FALSE]
  rownames(counts) <- NULL
  list(table = counts, audit = list(status = "PASS", cohort_definition = cohort_definition, denominator_n = sum(counts$count), species_column = species_column, category_column = category_column, major_threshold = major_threshold))
}

theme_hominivorax_report <- function(base_size = 11, base_family = "sans") {
  postfit_reporting_require("ggplot2")
  ggplot2::`%+replace%`(ggplot2::theme_minimal(base_size = base_size, base_family = base_family),
    ggplot2::theme(
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major = ggplot2::element_line(linewidth = 0.25, colour = "grey85"),
      panel.background = ggplot2::element_rect(fill = "white", colour = NA),
      plot.background = ggplot2::element_rect(fill = "white", colour = NA),
      legend.background = ggplot2::element_rect(fill = "white", colour = NA),
      plot.title = ggplot2::element_text(face = "bold", colour = "grey15"),
      plot.subtitle = ggplot2::element_text(colour = "grey30"),
      axis.title = ggplot2::element_text(colour = "grey15"),
      legend.position = "bottom",
      plot.margin = ggplot2::margin(8, 10, 8, 10)
    ))
}

postfit_reporting_plot_species <- function(species_object) {
  postfit_reporting_require("ggplot2")
  data <- species_object$table %||% species_object
  if ("pct" %in% names(data)) {
    data$host_species <- data$common_name
    data$broad_category <- data$broad_group
    data$percentage <- data$pct / 100
    data$major_minor <- data$tier
    x_label <- "Percentage of expanded host assignments (%)"
    subtitle <- "Compound submissions counted once per identified species; Unreported retained"
  } else {
    x_label <- "Percentage of stated cohort"
    subtitle <- "Major hosts and hosts contributing less than 1% of the stated cohort"
  }
  data$host_species <- stats::reorder(data$host_species, data$count)
  ggplot2::ggplot(data, ggplot2::aes(x = percentage, y = host_species, fill = broad_category)) +
    ggplot2::geom_col(width = 0.75, colour = "white", linewidth = 0.15) +
    ggplot2::facet_wrap(~major_minor, scales = "free_y", ncol = 1, drop = FALSE) +
    ggplot2::scale_x_continuous(labels = function(x) paste0(round(100 * x), "%"), expand = ggplot2::expansion(mult = c(0, 0.05))) +
    ggplot2::scale_fill_viridis_d(option = "D", end = 0.9, name = "Broad host category") +
    ggplot2::labs(x = x_label, y = NULL, title = "Host composition", subtitle = subtitle) +
    theme_hominivorax_report()
}

postfit_reporting_cattle_zero_crossing <- function(data) {
  data <- data[order(data$cattle_mid), , drop = FALSE]
  means <- data$posterior_mean
  nonzero <- which(!is.finite(means) | means != 0)
  left <- head(nonzero, -1L)
  right <- tail(nonzero, -1L)
  crossing <- which(is.finite(means[left]) & is.finite(means[right]) &
                      means[left] < 0 & means[right] > 0 &
                      is.finite(data$cattle_mid[left]) & is.finite(data$cattle_mid[right]))[1L]
  if (is.na(crossing)) return(NA_real_)
  lower <- left[[crossing]]
  upper <- right[[crossing]]
  if (upper > lower + 1L) return(data$cattle_mid[[lower + 1L]])
  data$cattle_mid[[lower]] + (-means[[lower]]) *
    (data$cattle_mid[[upper]] - data$cattle_mid[[lower]]) / (means[[upper]] - means[[lower]])
}

postfit_reporting_plot_cattle <- function(cattle_object, cattle_units = NULL) {
  postfit_reporting_require("ggplot2")
  data <- cattle_object
  x_label <- if (is.null(cattle_units)) "Cattle density (Stage 2 units)" else paste0("Cattle density (", cattle_units, ")")
  plot <- ggplot2::ggplot(data, ggplot2::aes(x = cattle_mid, y = posterior_mean)) +
    ggplot2::geom_hline(yintercept = 0, colour = "grey50", linewidth = 0.35) +
    ggplot2::geom_ribbon(ggplot2::aes(ymin = q025, ymax = q975), alpha = 0.22, fill = "#2C7FB8", na.rm = TRUE) +
    ggplot2::geom_line(colour = "#225EA8", linewidth = 0.7, na.rm = TRUE) +
    ggplot2::geom_point(ggplot2::aes(size = active_count), colour = "#225EA8", na.rm = TRUE) +
    ggplot2::scale_size_continuous(name = "Active support", guide = ggplot2::guide_legend(order = 2)) +
    ggplot2::labs(x = x_label, y = "Partial contribution to Tier 2 log-intensity", title = "Cattle nonlinear effect", subtitle = "RW2 posterior contribution weighted by cattle_mid_log1p") +
    theme_hominivorax_report()
  crossing <- postfit_reporting_cattle_zero_crossing(data)
  if (!is.finite(crossing)) return(plot)
  units <- cattle_units %||% unique(stats::na.omit(data$units))
  units <- if (length(units) == 1L && !is.na(units) && nzchar(units)) units else "Stage 2 units"
  label <- paste("Zero crossing:", format(signif(crossing, 4L), trim = TRUE), units)
  label_justification <- if (crossing <= mean(range(data$cattle_mid, finite = TRUE))) -0.08 else 1.08
  plot +
    ggplot2::geom_vline(xintercept = crossing, colour = "#B2182B", linetype = "dashed", linewidth = 0.35) +
    ggplot2::annotate("text", x = crossing, y = Inf, label = label, hjust = label_justification,
                      vjust = 1.5, size = 3, colour = "#B2182B")
}

postfit_reporting_compose_two <- function(first, second) {
  if (requireNamespace("patchwork", quietly = TRUE)) return(first / second)
  if (requireNamespace("cowplot", quietly = TRUE)) return(cowplot::plot_grid(first, second, ncol = 1, align = "v", axis = "l"))
  structure(
    list(plots = list(list(first), list(second)), nrow = 2L, ncol = 1L, composition = "grid"),
    class = "postfit_reporting_panel_grid"
  )
}

postfit_reporting_temporal_axis <- function(dates) {
  first <- min(dates)
  first_january <- as.Date(format(first, "%Y-01-01"))
  breaks <- seq(first_january, max(dates), by = "3 months")
  partial_first_year <- first > first_january + 7L
  close_january <- FALSE
  if (partial_first_year) {
    january <- format(breaks, "%m") == "01"
    close_january <- any(january & breaks > first & breaks < first + 14L)
    # Keep annual ticks and leave room around the first label for quarterly ticks.
    breaks <- c(first, breaks[breaks > first & (january | breaks >= first + 14L)])
  }
  labels <- ifelse(format(breaks, "%m") == "01", format(breaks, "%Y"), format(breaks, "%b"))
  if (partial_first_year) labels[[1L]] <- format(first, if (close_january) "\n%Y" else "%b\n%Y")
  list(breaks = breaks, labels = labels)
}

postfit_reporting_plot_temporal <- function(temporal_object) {
  postfit_reporting_require("ggplot2")
  data <- temporal_object
  dates <- postfit_reporting_as_date(data$calendar_date)
  if (!length(dates)) dates <- rep(as.Date(NA), nrow(data))
  missing <- is.na(dates)
  if (any(missing) && all(c("epiyear", "epiweek") %in% names(data))) {
    jan4 <- as.Date(sprintf("%04d-01-04", data$epiyear[missing]), format = "%Y-%m-%d")
    dates[missing] <- jan4 - (as.integer(format(jan4, "%u")) - 1L) + 7L * (data$epiweek[missing] - 1L)
  }
  use_dates <- length(dates) > 0L && !anyNA(dates)
  data$calendar_date <- dates
  if (use_dates) axis <- postfit_reporting_temporal_axis(dates)

  make_plot <- function(tier, title, y_label) {
    x <- data[data$tier == tier, , drop = FALSE]
    x_axis <- if (use_dates) ggplot2::aes(x = calendar_date) else ggplot2::aes(x = timestep)
    plot <- ggplot2::ggplot(x, x_axis) +
      ggplot2::geom_hline(yintercept = 0, colour = "grey50", linewidth = 0.35) +
      ggplot2::geom_ribbon(ggplot2::aes(ymin = q025, ymax = q975), alpha = 0.22, fill = "#2C7FB8") +
      ggplot2::geom_line(ggplot2::aes(y = posterior_mean), colour = "#225EA8", linewidth = 0.6) +
      ggplot2::labs(title = title, x = NULL, y = y_label) +
      theme_hominivorax_report()
    if (use_dates) {
      plot <- plot + ggplot2::scale_x_date(
        breaks = axis$breaks, labels = axis$labels
      ) + ggplot2::theme(axis.text.x = ggplot2::element_text(size = 8))
    }
    plot
  }
  postfit_reporting_compose_two(
    make_plot("tier1", "Tier 1 weekly temporal effect", "Latent logit-scale deviation"),
    make_plot("tier2", "Tier 2 weekly temporal effect", "Latent log-intensity deviation")
  )
}

postfit_reporting_map_manifest <- function(raster_root, manifest_path = NULL) {
  postfit_reporting_require(c("terra", "digest"))
  raster_root <- normalizePath(raster_root, mustWork = TRUE)
  manifest_path <- manifest_path %||% file.path(raster_root, "qa", "temporal_manifest.csv")
  if (file.exists(manifest_path)) {
    manifest <- utils::read.csv(manifest_path, stringsAsFactors = FALSE, check.names = FALSE)
    required <- c("epiyear", "epiweek")
    if (length(setdiff(required, names(manifest)))) stop("Phase 3 temporal manifest is missing: ", paste(setdiff(required, names(manifest)), collapse = ", "))
    find_path <- function(value, family) {
      candidates <- unique(c(as.character(value), file.path(raster_root, as.character(value)), file.path(raster_root, family, basename(as.character(value)))))
      candidates <- candidates[file.exists(candidates)]
      if (!length(candidates)) NA_character_ else normalizePath(candidates[[1L]], mustWork = TRUE)
    }
    tier1_col <- postfit_reporting_summary_column(manifest, c("tier1_probability", "tier1_probability_plugin"), "Tier 1 probability raster path", required = FALSE)
    tier2_col <- postfit_reporting_summary_column(manifest, c("tier2_intensity", "tier2_intensity_plugin"), "Tier 2 intensity raster path", required = FALSE)
    if (is.null(tier1_col) || is.null(tier2_col)) stop("Phase 3 temporal manifest must contain Tier 1 probability and Tier 2 intensity paths.")
    out <- data.frame(
      time_index = if ("time_index" %in% names(manifest)) as.integer(manifest$time_index) else seq_len(nrow(manifest)),
      epiyear = as.integer(manifest$epiyear), epiweek = as.integer(manifest$epiweek),
      tier1_probability_path = vapply(manifest[[tier1_col]], find_path, character(1L), family = "tier1_probability"),
      tier2_intensity_path = vapply(manifest[[tier2_col]], find_path, character(1L), family = "tier2_intensity"),
      stringsAsFactors = FALSE
    )
  } else {
    find <- function(family, prefix) {
      paths <- list.files(file.path(raster_root, family), pattern = paste0("^", prefix, "_y[0-9]{4}_w[0-9]{2}\\.tif$"), full.names = TRUE)
      parsed <- regexec("_y([0-9]{4})_w([0-9]{2})\\.tif$", basename(paths), ignore.case = TRUE)
      matches <- regmatches(basename(paths), parsed)
      data.frame(path = paths, epiyear = as.integer(vapply(matches, `[[`, character(1L), 2L)), epiweek = as.integer(vapply(matches, `[[`, character(1L), 3L)), stringsAsFactors = FALSE)
    }
    one <- find("tier1_probability", "tier1_prob"); two <- find("tier2_intensity", "tier2_intensity")
    out <- merge(one, two, by = c("epiyear", "epiweek"), suffixes = c("_tier1", "_tier2"), sort = FALSE)
    names(out)[names(out) == "path_tier1"] <- "tier1_probability_path"
    names(out)[names(out) == "path_tier2"] <- "tier2_intensity_path"
    out$time_index <- seq_len(nrow(out))
  }
  if (anyNA(out$tier1_probability_path) || anyNA(out$tier2_intensity_path)) stop("Phase 3 map manifest contains missing raster paths.")
  out$week <- paste(out$epiyear, sprintf("W%02d", out$epiweek), sep = "-")
  out <- out[order(out$time_index, out$epiyear, out$epiweek), , drop = FALSE]
  rownames(out) <- NULL
  out
}

postfit_reporting_select_map_weeks <- function(manifest, n = 4L) {
  if (!nrow(manifest)) stop("Cannot select map weeks from an empty Phase 3 manifest.")
  n <- min(as.integer(n), nrow(manifest))
  indices <- unique(round(seq(1, nrow(manifest), length.out = n)))
  selected <- manifest[indices, , drop = FALSE]
  selected$selection_rule <- "first, approximately one-third, approximately two-thirds, and final modeled week"
  selected$selection_position <- indices
  selected
}

postfit_reporting_selected_map_values <- function(selected_manifest, raster_root = NULL, boundary = NULL) {
  postfit_reporting_require(c("terra", "digest"))
  if (!"week" %in% names(selected_manifest)) selected_manifest$week <- paste(selected_manifest$epiyear, sprintf("W%02d", selected_manifest$epiweek), sep = "-")
  rows <- vector("list", nrow(selected_manifest) * 2L)
  k <- 0L
  geometry <- NULL
  for (i in seq_len(nrow(selected_manifest))) {
    for (layer in c("tier1_probability", "tier2_intensity")) {
      path <- selected_manifest[[paste0(layer, "_path")]][[i]]
      if (!file.exists(path) && !is.null(raster_root)) path <- file.path(raster_root, layer, basename(path))
      if (!file.exists(path)) stop("Selected Phase 3 raster does not exist: ", path)
      raster <- terra::rast(path)
      if (terra::nlyr(raster) != 1L) stop("Selected raster is not a single layer: ", path)
      current_geometry <- list(extent = c(terra::xmin(raster), terra::xmax(raster), terra::ymin(raster), terra::ymax(raster)), resolution = as.numeric(terra::res(raster)), crs = terra::crs(raster, proj = TRUE), nrow = terra::nrow(raster), ncol = terra::ncol(raster))
      if (is.null(geometry)) geometry <- current_geometry else if (!isTRUE(all.equal(geometry, current_geometry, check.attributes = FALSE))) stop("Selected rasters do not share exact geometry.")
      cells <- which(!is.na(terra::values(raster, mat = FALSE)))
      if (!length(cells)) next
      xy <- terra::xyFromCell(raster, cells)
      k <- k + 1L
      rows[[k]] <- data.frame(
        time_index = selected_manifest$time_index[[i]], epiyear = selected_manifest$epiyear[[i]], epiweek = selected_manifest$epiweek[[i]], week = selected_manifest$week[[i]],
        layer = layer, cell_id = cells, x = xy[, 1L], y = xy[, 2L], value = terra::values(raster, mat = FALSE)[cells], source_path = normalizePath(path, mustWork = TRUE),
        stringsAsFactors = FALSE
      )
    }
  }
  if (!k) stop("Selected Phase 3 rasters contain no non-NA cells.")
  values <- do.call(rbind, rows[seq_len(k)])
  if (!is.null(boundary)) {
    postfit_reporting_require("sf")
    if (!inherits(boundary, c("sf", "sfc"))) stop("boundary must be an sf or sfc object.")
    boundary_crs <- sf::st_crs(boundary)
    raster_crs <- sf::st_crs(geometry$crs)
    if (!is.na(boundary_crs) && !is.na(raster_crs)) boundary <- sf::st_transform(boundary, raster_crs)
  }
  list(values = values, selected_weeks = selected_manifest, geometry = geometry, boundary = boundary,
       scale_limits = lapply(split(values$value, values$layer), range, na.rm = TRUE),
       raster_value_semantics = "Values are direct Phase 3 cell assignments; no resampling or display rescaling was applied.")
}

postfit_reporting_map_colours <- c("#EFF6FC", "#9ECAE1", "#4292C6", "#084594")

postfit_reporting_plot_selected_maps <- function(map_object) {
  postfit_reporting_require("ggplot2")
  values <- map_object$values
  tier2_max <- max(values$value[values$layer == "tier2_intensity" & is.finite(values$value)], 0)
  tier2_colours <- if (tier2_max == 0) rep(postfit_reporting_map_colours[[1L]], 2L) else postfit_reporting_map_colours
  plots <- lapply(seq_len(nrow(map_object$selected_weeks)), function(i) {
    week <- map_object$selected_weeks$week[[i]]
    data <- values[values$week == week, , drop = FALSE]
    add_context <- function(plot) {
      if (is.null(map_object$boundary)) return(plot + ggplot2::coord_equal(expand = FALSE))
      plot + ggplot2::geom_sf(data = map_object$boundary, inherit.aes = FALSE, fill = NA, colour = "grey25", linewidth = 0.2) + ggplot2::coord_sf(expand = FALSE)
    }
    p1 <- add_context(ggplot2::ggplot(data[data$layer == "tier1_probability", , drop = FALSE], ggplot2::aes(x = x, y = y, fill = value)) + ggplot2::geom_raster()) +
      ggplot2::scale_fill_gradientn(colours = postfit_reporting_map_colours, limits = c(0, 1), name = "Probability", na.value = "transparent") +
      ggplot2::labs(title = paste0(week, " - Tier 1"), x = NULL, y = NULL) + theme_hominivorax_report() + ggplot2::theme(axis.text = ggplot2::element_blank(), axis.ticks = ggplot2::element_blank())
    p2 <- add_context(ggplot2::ggplot(data[data$layer == "tier2_intensity", , drop = FALSE], ggplot2::aes(x = x, y = y, fill = value)) + ggplot2::geom_raster()) +
      ggplot2::scale_fill_gradientn(colours = tier2_colours, limits = c(0, tier2_max), name = "Intensity", na.value = "transparent") +
      ggplot2::labs(title = paste0(week, " - Tier 2"), x = NULL, y = NULL) + theme_hominivorax_report() + ggplot2::theme(axis.text = ggplot2::element_blank(), axis.ticks = ggplot2::element_blank())
    list(tier1 = p1, tier2 = p2)
  })
  structure(list(plots = plots, nrow = length(plots), ncol = 2L, composition = "grid", object = map_object), class = "postfit_reporting_map_grid")
}

postfit_reporting_temperature_mask_label <- function(threshold_c) {
  if (is.null(threshold_c)) return("Temperature-masked")
  threshold <- format(threshold_c, digits = 15L, nsmall = 1L, trim = TRUE, scientific = FALSE)
  paste(threshold, "\u00b0C masked")
}

postfit_reporting_structural_plot_range <- function(maximum) {
  # terra rounds cells to 12 decimals before assigning continuous fill colors.
  c(0, max(maximum, round(maximum, 12L)))
}

postfit_reporting_write_structural_masked_figure <- function(structural_paths, masked_paths, weeks, png_path, pdf_path,
                                                            temperature_threshold_c = NULL) {
  postfit_reporting_require("terra")
  if (length(structural_paths) != length(masked_paths) || length(structural_paths) != length(weeks) || !length(weeks)) stop("Structural/masked figure inputs must have equal non-zero lengths.")
  structural <- lapply(structural_paths, terra::rast)
  masked <- lapply(masked_paths, terra::rast)
  if (!all(mapply(postfit_reporting_geometry_equal, structural, masked))) stop("Structural and masked selected rasters do not share geometry.")
  extrema <- lapply(c(structural, masked), function(raster) range(terra::values(raster, mat = FALSE), finite = TRUE))
  limits <- c(0, max(vapply(extrema, function(extent) extent[[2L]], numeric(1L))))
  if (!is.finite(limits[[2L]]) || limits[[2L]] < 0) stop("Structural/masked panels require finite, nonnegative potential abundance.")
  zero_only <- limits[[2L]] == 0
  plot_range <- postfit_reporting_structural_plot_range(limits[[2L]])
  colours <- if (zero_only) postfit_reporting_map_colours[[1L]] else
    grDevices::colorRampPalette(postfit_reporting_map_colours, space = "Lab")(128L)
  masked_label <- postfit_reporting_temperature_mask_label(temperature_threshold_c)
  draw_panel <- function(raster, title) {
    if (zero_only) {
      terra::plot(raster, col = colours, type = "classes", axes = FALSE, main = title)
    } else {
      terra::plot(raster, col = colours, range = plot_range, type = "continuous", axes = FALSE, main = title)
    }
  }
  draw <- function(device, path, raster_device = FALSE) {
    if (isTRUE(raster_device)) device(path, width = 12, height = 3 * length(weeks), units = "in", res = 160) else device(path, width = 12, height = 3 * length(weeks))
    on.exit(grDevices::dev.off(), add = TRUE)
    graphics::par(mfrow = c(length(weeks), 2L), mar = c(2, 2, 3, 4))
    for (i in seq_along(weeks)) {
      draw_panel(structural[[i]], paste("Structural", weeks[[i]]))
      draw_panel(masked[[i]], paste(masked_label, weeks[[i]]))
    }
    invisible(path)
  }
  draw(grDevices::png, png_path, raster_device = TRUE)
  draw(grDevices::pdf, pdf_path, raster_device = FALSE)
  c(png = normalizePath(png_path, mustWork = TRUE), pdf = normalizePath(pdf_path, mustWork = TRUE))
}

postfit_reporting_trace_cell_area <- function(template_path = NULL, cell_area = NULL, units = NULL, source_document = "local/results_summary.qmdx") {
  if (!is.null(cell_area)) {
    value <- as.numeric(cell_area)
    if (length(value) != 1L || !is.finite(value) || value <= 0) stop("cell_area must be one positive finite number.")
    if (is.null(units) || !nzchar(as.character(units))) stop("Explicit cell_area requires explicit units.")
    return(list(status = "PASS", nominal_average_raster_cell_area = value, units = as.character(units), formula = "explicit audited input", template_path = template_path %||% NA_character_, source_document = source_document, provenance = "Caller supplied an audited conversion constant."))
  }
  if (is.null(template_path) || !file.exists(template_path)) return(list(status = "UNRESOLVED", reason = "No cell-area template or explicit audited constant was supplied.", source_document = source_document))
  postfit_reporting_require("terra")
  raster <- terra::rast(template_path)
  resolution <- terra::res(raster)
  value <- prod(resolution)
  crs_text <- tolower(terra::crs(raster, proj = TRUE))
  source_text <- if (file.exists(source_document)) paste(readLines(source_document, warn = FALSE), collapse = " ") else as.character(source_document)
  units_out <- if (grepl("units=km|units=kilomet", crs_text) || grepl("units\\s*=\\s*km|units\\s*=\\s*kilomet", source_text, ignore.case = TRUE)) "km^2" else if (grepl("units=m", crs_text)) "m^2" else NA_character_
  if (is.na(units_out)) return(list(status = "UNRESOLVED", reason = "Template resolution is known but coordinate units are not established.", resolution = resolution, template_path = normalizePath(template_path, mustWork = TRUE), source_document = source_document))
  if (identical(units_out, "m^2")) {
    value <- value / 1e6
    units_out <- "km^2"
  }
  list(status = "PASS", nominal_average_raster_cell_area = value, units = units_out, resolution = resolution, formula = "prod(terra::res(template_raster)) with m-to-km conversion when required", template_path = normalizePath(template_path, mustWork = TRUE), source_document = source_document, provenance = "Legacy reporting code defines cell_area <- prod(res(r_template)); template and resolution were recorded.")
}

postfit_reporting_potential_abundance <- function(tier2_paths, cell_area_info, output_dir, overwrite = FALSE) {
  if (!identical(cell_area_info$status, "PASS")) stop("Potential abundance is blocked until the cell-area audit passes.")
  postfit_reporting_require(c("terra", "digest"))
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  paths <- vapply(tier2_paths, function(path) {
    raster <- terra::rast(path)
    output <- file.path(output_dir, paste0(tools::file_path_sans_ext(basename(path)), "_potential_abundance.tif"))
    if (file.exists(output) && !isTRUE(overwrite)) stop("Refusing to overwrite potential-abundance raster: ", output)
    terra::writeRaster(raster * cell_area_info$nominal_average_raster_cell_area, output, overwrite = TRUE, datatype = "FLT8S")
    normalizePath(output, mustWork = TRUE)
  }, character(1L))
  list(
    paths = unname(paths),
    definition = "potential_abundance = tier2_intensity_plugin × nominal_average_raster_cell_area",
    quantity_label = "standardized potential abundance for a nominal raster cell",
    source_quantity = "tier2_intensity_plugin",
    conversion_type = "nominal_average_cell_area",
    cell_area_km2 = unname(cell_area_info$nominal_average_raster_cell_area),
    spde_terms_included = TRUE,
    role = "fitted/model-reconstruction product",
    direct_model_output = FALSE,
    cell_area = cell_area_info
  )
}

postfit_reporting_parse_week_paths <- function(paths, prefix, style = c("year_week", "year_W")) {
  style <- match.arg(style)
  pattern <- if (identical(style, "year_week")) {
    paste0("^", prefix, "_y([0-9]{4})_w([0-9]{2})\\.tif$")
  } else {
    paste0("^", prefix, "_([0-9]{4})_W([0-9]{2})\\.tif$")
  }
  parsed <- regexec(pattern, basename(paths), ignore.case = TRUE)
  matches <- regmatches(basename(paths), parsed)
  if (any(vapply(matches, length, integer(1L)) != 3L)) stop("Structural product filenames do not expose year/week metadata for prefix: ", prefix)
  data.frame(path = paths, epiyear = as.integer(vapply(matches, `[[`, character(1L), 2L)), epiweek = as.integer(vapply(matches, `[[`, character(1L), 3L)), stringsAsFactors = FALSE)
}

postfit_reporting_geometry_equal <- function(x, y) {
  postfit_reporting_require("terra")
  if (!inherits(x, "SpatRaster")) x <- terra::rast(x)
  if (!inherits(y, "SpatRaster")) y <- terra::rast(y)
  extent_vector <- function(raster) {
    extent <- terra::ext(raster)
    c(extent$xmin, extent$xmax, extent$ymin, extent$ymax)
  }
  isTRUE(terra::same.crs(x, y)) && identical(terra::nrow(x), terra::nrow(y)) && identical(terra::ncol(x), terra::ncol(y)) &&
    isTRUE(all.equal(as.numeric(terra::res(x)), as.numeric(terra::res(y)), tolerance = 0, check.attributes = FALSE)) &&
    isTRUE(all.equal(extent_vector(x), extent_vector(y), tolerance = 0, check.attributes = FALSE)) &&
    isTRUE(all.equal(as.numeric(terra::origin(x)), as.numeric(terra::origin(y)), tolerance = 0, check.attributes = FALSE))
}

postfit_reporting_prepare_structural_products <- function(structural_root, masked_root, output_spatial,
                                                           expected_weeks = NULL, expected_cells = NULL,
                                                           threshold_celsius = 16.0, overwrite = FALSE,
                                                           expected_start_week = NULL, expected_end_week = NULL) {
  postfit_reporting_require(c("terra", "digest"))
  required <- c(structural_root, masked_root)
  if (any(!dir.exists(required))) stop("Accepted structural product root(s) do not exist: ", paste(required[!dir.exists(required)], collapse = "; "))
  structural_eta <- sort(list.files(file.path(structural_root, "structural_eta"), pattern = "^tier2_eta_structural_y[0-9]{4}_w[0-9]{2}\\.tif$", full.names = TRUE))
  structural_intensity <- sort(list.files(file.path(structural_root, "structural_intensity"), pattern = "^tier2_intensity_structural_y[0-9]{4}_w[0-9]{2}\\.tif$", full.names = TRUE))
  structural_potential <- sort(list.files(file.path(structural_root, "structural_potential_abundance"), pattern = "^structural_potential_abundance_y[0-9]{4}_w[0-9]{2}\\.tif$", full.names = TRUE))
  masked_potential <- sort(list.files(file.path(masked_root, "structural_potential_abundance_temp_masked"), pattern = "^structural_potential_abundance_temp_masked_[0-9]{4}_W[0-9]{2}\\.tif$", full.names = TRUE))
  if (is.null(expected_weeks)) expected_weeks <- length(structural_intensity)
  if (length(expected_weeks) != 1L || is.na(expected_weeks) || expected_weeks < 1L) stop("expected_weeks must be a positive integer.")
  if (any(length(structural_eta) != expected_weeks, length(structural_intensity) != expected_weeks, length(structural_potential) != expected_weeks, length(masked_potential) != expected_weeks)) stop("Accepted structural products must contain exactly ", expected_weeks, " weekly rasters in each required family.")
  eta_manifest <- postfit_reporting_parse_week_paths(structural_eta, "tier2_eta_structural", "year_week")
  intensity_manifest <- postfit_reporting_parse_week_paths(structural_intensity, "tier2_intensity_structural", "year_week")
  potential_manifest <- postfit_reporting_parse_week_paths(structural_potential, "structural_potential_abundance", "year_week")
  masked_manifest <- postfit_reporting_parse_week_paths(masked_potential, "structural_potential_abundance_temp_masked", "year_W")
  eta_week <- paste(eta_manifest$epiyear, sprintf("W%02d", eta_manifest$epiweek), sep = "-")
  week <- paste(intensity_manifest$epiyear, sprintf("W%02d", intensity_manifest$epiweek), sep = "-")
  potential_week <- paste(potential_manifest$epiyear, sprintf("W%02d", potential_manifest$epiweek), sep = "-")
  masked_week <- paste(masked_manifest$epiyear, sprintf("W%02d", masked_manifest$epiweek), sep = "-")
  if (is.null(expected_start_week)) expected_start_week <- week[[1L]]
  if (is.null(expected_end_week)) expected_end_week <- week[[length(week)]]
  if (!identical(week, eta_week) || !identical(week, potential_week) || !identical(week, masked_week) || !identical(week[[1L]], expected_start_week) || !identical(week[[length(week)]], expected_end_week)) stop("Accepted structural products do not share the expected temporal horizon.")
  eta_stack <- terra::rast(structural_eta)
  intensity_stack <- terra::rast(structural_intensity)
  potential_stack <- terra::rast(structural_potential)
  masked_stack <- terra::rast(masked_potential)
  if (!postfit_reporting_geometry_equal(intensity_stack[[1L]], eta_stack[[1L]]) || !postfit_reporting_geometry_equal(intensity_stack[[1L]], potential_stack[[1L]]) || !postfit_reporting_geometry_equal(intensity_stack[[1L]], masked_stack[[1L]])) stop("Accepted structural products do not share exact raster geometry and CRS.")
  support <- !is.na(terra::values(intensity_stack[[1L]], mat = FALSE))
  eta_support <- !is.na(terra::values(eta_stack[[1L]], mat = FALSE))
  if (!identical(support, eta_support)) stop("Structural ETA and intensity products have different spatial support.")
  if (is.null(expected_cells)) expected_cells <- sum(support)
  if (length(expected_cells) != 1L || is.na(expected_cells) || expected_cells < 1L) stop("expected_cells must be a positive integer.")
  if (sum(support) != expected_cells) stop("Accepted structural support contains ", sum(support), " cells; expected ", expected_cells, ".")
  masked_values <- terra::values(masked_stack, mat = TRUE)
  nonfinite_supported <- sum(!is.finite(masked_values[support, drop = FALSE]))
  outside_support_non_na <- sum(!is.na(masked_values[!support, drop = FALSE]))
  if (nonfinite_supported || outside_support_non_na) stop("Accepted masked structural products do not preserve finite supported values and NA outside support.")
  eta_values <- terra::values(eta_stack, mat = TRUE)
  intensity_values <- terra::values(intensity_stack, mat = TRUE)
  eta_supported <- eta_values[support, , drop = FALSE]
  intensity_supported <- intensity_values[support, , drop = FALSE]
  if (any(!is.finite(eta_supported)) || any(!is.finite(intensity_supported)) ||
      any(!is.na(eta_values[!support, , drop = FALSE]))) {
    stop("Accepted structural ETA and intensity values must be finite on support and NA outside support.")
  }
  intensity_from_eta <- exp(eta_supported)
  if (any(!is.finite(intensity_from_eta))) stop("Exponentiated structural ETA is non-finite.")
  eta_intensity_error <- intensity_from_eta - intensity_supported
  eta_intensity_rmse <- sqrt(colMeans(eta_intensity_error^2))
  eta_intensity_maximum <- apply(abs(eta_intensity_error), 2L, max)
  if (any(!is.finite(eta_intensity_rmse)) || any(!is.finite(eta_intensity_maximum)) ||
      any(eta_intensity_rmse > 1e-12) || any(eta_intensity_maximum > 1e-10)) {
    stop("Structural intensity does not match exp(structural ETA) within the established raster round-trip tolerances.")
  }
  target_dirs <- c(
    tier2_eta_structural = file.path(output_spatial, "tier2_eta_structural"),
    tier2_intensity_structural = file.path(output_spatial, "tier2_intensity_structural"),
    structural_potential_abundance = file.path(output_spatial, "structural_potential_abundance"),
    structural_potential_abundance_temp_masked = file.path(output_spatial, "structural_potential_abundance_temp_masked")
  )
  invisible(lapply(target_dirs, dir.create, recursive = TRUE, showWarnings = FALSE))
  copy_family <- function(source, target_dir) {
    target <- file.path(target_dir, basename(source))
    if (any(file.exists(target)) && !isTRUE(overwrite)) stop("Refusing to overwrite canonical structural product: ", target)
    ok <- file.copy(source, target, overwrite = TRUE, copy.date = TRUE)
    if (any(!ok)) stop("Failed to promote accepted structural product(s) into canonical reporting output.")
    normalizePath(target, mustWork = TRUE)
  }
  promoted_eta <- vapply(structural_eta, copy_family, character(1L), target_dir = target_dirs[["tier2_eta_structural"]])
  promoted_intensity <- vapply(structural_intensity, copy_family, character(1L), target_dir = target_dirs[["tier2_intensity_structural"]])
  promoted_potential <- vapply(structural_potential, copy_family, character(1L), target_dir = target_dirs[["structural_potential_abundance"]])
  promoted_masked <- vapply(masked_potential, copy_family, character(1L), target_dir = target_dirs[["structural_potential_abundance_temp_masked"]])
  list(
    manifest = data.frame(week = week, epiyear = intensity_manifest$epiyear, epiweek = intensity_manifest$epiweek,
                          tier2_eta_structural_path = promoted_eta, time_index = seq_along(week), tier2_intensity_structural_path = promoted_intensity,
                          structural_potential_abundance_path = promoted_potential,
                          structural_potential_abundance_temp_masked_path = promoted_masked,
                          supported_cells = expected_cells, stringsAsFactors = FALSE),
    intensity_stack = intensity_stack, potential_stack = potential_stack, masked_stack = masked_stack,
    support_cells = expected_cells, weeks = length(week), nonfinite_supported = nonfinite_supported,
    outside_support_non_na = outside_support_non_na,
    eta_intensity_roundtrip = list(rmse_max = max(eta_intensity_rmse), maximum_absolute_error = max(eta_intensity_maximum)),
    source = list(structural_root = normalizePath(structural_root, mustWork = TRUE), masked_root = normalizePath(masked_root, mustWork = TRUE),
                  structural_metadata = file.path(structural_root, "metadata", "structural_surface_metadata.rds"),
                  masked_metadata = file.path(masked_root, "metadata", "masked_structural_rpi_diagnostics_metadata.rds")),
    semantics = list(
      tier2_eta_structural = list(name = "tier2_eta_structural", spde_terms_included = FALSE, role = "structural ecological prediction", representation = "direct structural ETA after removing Tier 2 spatial and copy fields"),
      tier2_intensity_structural = list(name = "tier2_intensity_structural", spde_terms_included = FALSE, role = "structural ecological prediction", definition = "exp(tier2_eta_structural)"),
      structural_potential_abundance = list(name = "structural_potential_abundance", spde_terms_included = FALSE, role = "structural ecological potential abundance", definition = "tier2_intensity_structural × nominal_average_cell_area"),
      structural_potential_abundance_temp_masked = list(name = "structural_potential_abundance_temp_masked", spde_terms_included = FALSE, role = "derived physiologically masked ecological potential abundance", temperature_variable = "mintemp", temperature_threshold_celsius = threshold_celsius, temperature_units = "degrees Celsius", mask_operator = ">=", threshold_role = "lower developmental thermal threshold", threshold_source = "Gutierrez & Ponti 2014", application = "post-fit physiological mask")
    )
  )
}

postfit_reporting_resolve_cell_area_template <- function(explicit_template = NULL, structural_manifest = NULL) {
  if (!is.null(explicit_template) && length(explicit_template) && !is.na(explicit_template[[1L]]) &&
      nzchar(as.character(explicit_template[[1L]]))) {
    path <- normalizePath(as.character(explicit_template[[1L]]), mustWork = TRUE)
    return(path)
  }
  if (!is.data.frame(structural_manifest) ||
      !"structural_potential_abundance_path" %in% names(structural_manifest)) {
    stop("Cannot resolve cell-area template without an accepted structural product manifest.")
  }
  candidates <- as.character(structural_manifest$structural_potential_abundance_path)
  candidates <- candidates[!is.na(candidates) & nzchar(candidates)]
  if (!length(candidates) || !file.exists(candidates[[1L]])) {
    stop("Accepted structural product manifest does not contain an existing cell-area template.")
  }
  normalizePath(candidates[[1L]], mustWork = TRUE)
}

postfit_reporting_read_rpi_observations <- function(path, target_crs = NULL,
                                                    coordinate_source = NULL,
                                                    source_crs = NULL) {
  if (is.null(path) || length(path) != 1L || is.na(path) || !file.exists(path)) stop("RPI cleaned-observation input does not exist: ", path)
  ext <- tolower(tools::file_ext(path))
  object <- if (identical(ext, "rds")) readRDS(path) else if (identical(ext, "csv")) utils::read.csv(path, stringsAsFactors = FALSE, check.names = FALSE) else stop("RPI observation input must be a cleaned CSV or RDS representation.")
  provenance <- list(path = normalizePath(path, mustWork = TRUE), sha256 = postfit_reporting_hash_file(path), role = "cleaned observations for RPI threshold calibration")
  if (is.list(object) && !is.data.frame(object)) {
    data <- object$data %||% object$observations
    provenance <- c(provenance, object$provenance %||% list())
  } else data <- object
  if (!is.data.frame(data)) stop("RPI cleaned observations must be a data frame.")
  inherited_source <- provenance$coordinate_source %||% NULL
  coordinate_source <- coordinate_source %||% inherited_source
  if (is.null(coordinate_source) || length(coordinate_source) != 1L || is.na(coordinate_source) || !nzchar(as.character(coordinate_source))) {
    stop("RPI coordinate_source must be explicit: use 'lonlat' or 'xy'.")
  }
  coordinate_source <- tolower(as.character(coordinate_source))
  if (!coordinate_source %in% c("lonlat", "xy")) stop("RPI coordinate_source must be 'lonlat' or 'xy'.")
  source_crs <- source_crs %||% provenance$source_crs %||% provenance$coordinate_transform$source_crs %||% NULL
  if (is.null(source_crs) || length(source_crs) != 1L || is.na(source_crs) || !nzchar(as.character(source_crs))) {
    stop("RPI source_crs must be explicit for coordinate projection.")
  }
  source_columns <- if (identical(coordinate_source, "lonlat")) c("lon", "lat") else c("x", "y")
  if (!all(source_columns %in% names(data))) {
    stop("RPI observations are missing the explicitly selected coordinate columns: ", paste(source_columns, collapse = "/"), ".")
  }
  if (is.null(target_crs) || length(target_crs) != 1L || is.na(target_crs) || !nzchar(as.character(target_crs))) {
    stop("RPI observations require the target projected CRS from the source raster.")
  }
  postfit_reporting_require("sf")
  coordinates <- data[, source_columns, drop = FALSE]
  coordinates[[1L]] <- as.numeric(coordinates[[1L]])
  coordinates[[2L]] <- as.numeric(coordinates[[2L]])
  if (any(!is.finite(as.matrix(coordinates)))) stop("RPI observations contain invalid coordinates.")
  if (identical(coordinate_source, "lonlat") && (any(coordinates[[1L]] < -180 | coordinates[[1L]] > 180) || any(coordinates[[2L]] < -90 | coordinates[[2L]] > 90))) {
    stop("RPI lon/lat observations contain invalid coordinates.")
  }
  points <- sf::st_as_sf(coordinates, coords = source_columns, crs = source_crs, remove = FALSE)
  projected <- sf::st_transform(points, target_crs)
  xy <- sf::st_coordinates(projected)
  data$x <- xy[, 1L]
  data$y <- xy[, 2L]
  provenance$coordinate_source <- coordinate_source
  provenance$source_crs <- as.character(source_crs)
  provenance$coordinate_transform <- list(
    source_columns = source_columns, source_crs = as.character(source_crs),
    target_crs = as.character(target_crs), method = "sf::st_transform"
  )
  coordinates <- data[, c("x", "y"), drop = FALSE]
  coordinates$x <- as.numeric(coordinates$x); coordinates$y <- as.numeric(coordinates$y)
  if (!nrow(coordinates) || any(!is.finite(as.matrix(coordinates)))) stop("RPI cleaned observations must contain at least one finite location.")
  data$x <- coordinates$x
  data$y <- coordinates$y
  list(data = data, provenance = provenance)
}

postfit_reporting_observation_week_keys <- function(observations) {
  if ("date" %in% names(observations)) {
    postfit_reporting_require("lubridate")
    date <- as.Date(as.character(observations$date))
    if (any(is.na(date))) stop("RPI observations contain an invalid date.")
    epiyear <- lubridate::isoyear(date)
    epiweek <- lubridate::isoweek(date)
  } else if (all(c("epiyear", "epiweek") %in% names(observations))) {
    epiyear <- as.integer(observations$epiyear)
    epiweek <- as.integer(observations$epiweek)
  } else {
    stop("Dynamic RPI calibration requires date or epiyear/epiweek observation fields.")
  }
  paste(as.integer(epiyear), sprintf("W%02d", as.integer(epiweek)), sep = "-")
}

postfit_reporting_dynamic_rpi_calibration <- function(count_stk, observations, week_keys, cut_quant = 0.10) {
  postfit_reporting_require(c("terra", "lubridate"))
  if (!inherits(count_stk, "SpatRaster")) count_stk <- terra::rast(count_stk)
  if (!is.data.frame(observations) || !all(c("x", "y") %in% names(observations))) stop("Dynamic RPI observations must contain projected x and y columns.")
  if (length(week_keys) != terra::nlyr(count_stk)) stop("Dynamic RPI week metadata do not match the supplied stack.")
  observation_week <- postfit_reporting_observation_week_keys(observations)
  layer <- match(observation_week, as.character(week_keys))
  matched_week <- !is.na(layer)
  values <- rep(NA_real_, nrow(observations))
  if (any(matched_week)) {
    for (index in sort(unique(layer[matched_week]))) {
      rows <- which(layer == index)
      extracted <- terra::extract(count_stk[[index]], observations[rows, c("x", "y"), drop = FALSE])
      values[rows] <- as.numeric(extracted[, 2L])
    }
  }
  ext <- terra::ext(count_stk)
  inside_extent <- observations$x >= ext$xmin & observations$x <= ext$xmax & observations$y >= ext$ymin & observations$y <= ext$ymax
  supported <- rep(FALSE, nrow(observations))
  if (any(inside_extent)) supported[inside_extent] <- !is.na(terra::extract(count_stk[[1L]], observations[inside_extent, c("x", "y"), drop = FALSE])[, 2L])
  finite <- is.finite(values)
  paired <- data.frame(
    observation_index = seq_len(nrow(observations)), week_key = observation_week, modeled_layer = layer,
    matched_week = matched_week, inside_extent = inside_extent, inside_supported = supported,
    extracted_value = values, eligible_for_quantile = finite, stringsAsFactors = FALSE
  )
  if (!any(finite)) stop("No finite same-week masked structural predictions are available for dynamic RPI calibration.")
  threshold <- as.numeric(stats::quantile(values[finite], probs = cut_quant, names = FALSE, type = 7))
  metrics <- data.frame(
    total_observations = nrow(observations), inside_raster_extent = sum(inside_extent), inside_supported_mask = sum(supported),
    outside_raster_extent = sum(!inside_extent), unsupported_or_ocean = sum(inside_extent & !supported),
    successfully_transformed = sum(is.finite(observations$x) & is.finite(observations$y)),
    outside_modeled_horizon = sum(!matched_week), successfully_same_week_matched = sum(finite),
    masked_to_zero = sum(finite & values == 0), finite_nonzero = sum(finite & values > 0),
    n_values_used_for_quantile = sum(finite), stringsAsFactors = FALSE
  )
  list(threshold = threshold, cut_quant = cut_quant, paired = paired, metrics = metrics,
       coordinate_source = "lonlat", same_week_matching = TRUE,
       source_product = "structural_potential_abundance_temp_masked")
}

postfit_reporting_rpi_audit <- function(count_stack_semantics, observed_source = NULL, time_span_weeks = NULL,
                                        gen_days = 21, days_per_layer = 7, cut_quant = 0.10,
                                        class_boundaries = c(3, 8, 15)) {
  checks <- data.frame(
    check = c("count_stack_semantics", "observed_source", "continuous_time_span", "threshold_convention", "class_boundaries"),
    status = c(
      if (count_stack_semantics %in% c("standardized_potential_abundance", "masked_structural_potential_abundance")) "PASS" else "FAIL",
      if (!is.null(observed_source) && file.exists(observed_source)) "PASS" else "FAIL",
      if (!is.null(time_span_weeks) && as.integer(time_span_weeks) >= 1L) "PASS" else "UNRESOLVED",
      if (length(cut_quant) == 1L && is.finite(cut_quant) && cut_quant >= 0 && cut_quant <= 1) "PASS" else "FAIL",
      if (identical(as.numeric(class_boundaries), c(3, 8, 15))) "PASS" else "WARNING"
    ),
    details = c(
      if (identical(count_stack_semantics, "masked_structural_potential_abundance")) "RPI receives the configured temperature-masked structural potential-abundance stack." else "RPI must receive the standardized potential-abundance stack, not raw Tier 2 intensity.",
      "Observation locations are required for threshold calibration.",
      "The supplied Phase 3 stack is evaluated as one ordered continuous stack.",
      if (identical(count_stack_semantics, "masked_structural_potential_abundance")) paste0("Threshold is the lower quantile (p=", cut_quant, ") of same-week observation-paired masked structural values and suitability is value > threshold.") else paste0("Threshold is the lower quantile (p=", cut_quant, ") of values extracted at observation locations and suitability is value > threshold."),
      "Classes use <3, 3–8, 8–15, and >=15 generations; boundary behavior is retained from R/calc_RPI.R."
    ), stringsAsFactors = FALSE
  )
  enabled <- all(checks$status == "PASS")
  list(status = if (enabled) "READY" else "BLOCKED", enabled = enabled, checks = checks,
       parameters = list(gen_days = gen_days, days_per_layer = days_per_layer, cut_quant = cut_quant, class_boundaries = class_boundaries),
       source_function = "R/calc_RPI.R", semantic_note = "RPI is READY when cleaned observations and standardized potential abundance are available; it becomes COMPLETED after canonical outputs are written.")
}

postfit_reporting_max_consecutive_suitable <- function(x, threshold) {
  if (all(is.na(x))) return(NA_real_)
  suitable <- x > threshold; suitable[is.na(suitable)] <- FALSE
  runs <- rle(suitable)
  if (!any(runs$values)) return(0)
  max(runs$lengths[runs$values])
}

postfit_reporting_rpi_classify <- function(rpi) {
  postfit_reporting_require("terra")
  terra::classify(rpi, rcl = matrix(c(-Inf, 3, 0, 3, 8, 1, 8, 15, 2, 15, Inf, 3), ncol = 3, byrow = TRUE), right = FALSE)
}

postfit_reporting_calc_rpi <- function(count_stk, nws_obs, gen_days = 21, days_per_layer = 7, cut_quant = 0.10) {
  postfit_reporting_require("terra")
  if (!inherits(count_stk, "SpatRaster")) stop("count_stk must be a terra SpatRaster.")
  required <- c("x", "y")
  if (!is.data.frame(nws_obs) || length(setdiff(required, names(nws_obs)))) stop("nws_obs must contain x and y columns.")
  obs_pts <- terra::vect(nws_obs, geom = c("x", "y"), crs = terra::crs(count_stk))
  extracted <- terra::extract(count_stk, obs_pts)
  values <- as.matrix(extracted[, setdiff(names(extracted), "ID"), drop = FALSE])
  if (!length(values) || !any(is.finite(values))) stop("RPI observation locations do not intersect finite potential-abundance values.")
  threshold <- as.numeric(stats::quantile(as.numeric(values), cut_quant, na.rm = TRUE, names = FALSE))
  output <- postfit_reporting_calc_rpi_at_threshold(count_stk, threshold, gen_days = gen_days, days_per_layer = days_per_layer)
  output$parameters$cut_quant <- cut_quant
  output
}

postfit_reporting_calc_rpi_at_threshold <- function(count_stk, threshold, gen_days = 21, days_per_layer = 7) {
  postfit_reporting_require("terra")
  if (!inherits(count_stk, "SpatRaster")) stop("count_stk must be a terra SpatRaster.")
  if (length(threshold) != 1L || !is.finite(threshold)) stop("RPI threshold must be one finite numeric value.")
  max_run_weeks <- terra::app(count_stk, fun = function(x) postfit_reporting_max_consecutive_suitable(x, threshold))
  rpi <- (max_run_weeks * days_per_layer) / gen_days
  classes <- postfit_reporting_rpi_classify(rpi)
  names(classes) <- "rpi_class"
  list(rpi = rpi, stability_class = classes, calibrated_threshold = threshold,
       parameters = list(gen_days = gen_days, days_per_layer = days_per_layer),
       semantics = "Copied from R/calc_RPI.R with explicit terra namespace; suitability is value > the 10th percentile and class boundaries are <3, 3 to <8, 8 to <15, and >=15 generations.")
}

postfit_reporting_rpi_class_area <- function(stability_class, cell_area_info, labels = c("Transient/Sink", "Seasonal", "Multi-Season", "Endemic Core")) {
  if (!identical(cell_area_info$status, "PASS")) stop("RPI class area requires a passed cell-area audit.")
  postfit_reporting_require("terra")
  values <- terra::values(stability_class, mat = FALSE)
  values <- values[is.finite(values)]
  counts <- table(factor(as.integer(values), levels = 0:3))
  supported <- sum(as.integer(counts))
  area <- as.integer(counts) * cell_area_info$nominal_average_raster_cell_area
  data.frame(class_id = 0:3, class_label = labels, cell_count = as.integer(counts), area_km2 = area,
             proportion_of_supported_cells = if (supported) as.integer(counts) / supported else NA_real_,
             class_code = 0:3, area = area, area_units = cell_area_info$units, stringsAsFactors = FALSE)
}

postfit_reporting_rpi_class_labels <- function() {
  c("Transient/Sink", "Seasonal", "Multi-Season", "Endemic Core")
}

postfit_reporting_rpi_class_palette <- function(labels = postfit_reporting_rpi_class_labels()) {
  canonical <- c("Transient/Sink" = "#f0f0f0", "Seasonal" = "#d4b487", "Multi-Season" = "#fdae61", "Endemic Core" = "#1a9850")
  labels <- as.character(labels)
  if (anyDuplicated(labels) || !setequal(labels, names(canonical))) stop("RPI class labels must be the canonical four classes.")
  canonical[labels]
}

postfit_reporting_rpi_cartography <- function() {
  list(
    plot_crs = "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs",
    datum_crs = "EPSG:4326",
    extent = c(xmin = -5000, xmax = 3500, ymin = -2600, ymax = 3300),
    axis_breaks = list(longitude = c(-100, -80, -60), latitude = c(0, 10, 20, 30, 40)),
    boundary_layer = "study_states",
    dimensions = c(width = 11, height = 8.5, dpi = 300),
    raster_rendering = "sf polygons from categorical raster; no interpolation or cell outlines",
    annotations = list(north_arrow = "ggspatial::annotation_north_arrow(which_north = 'grid', location = 'bl')", scale_bar = "ggspatial::annotation_scale(plot_unit = 'km', width_hint = 0.25, location = 'bl')")
  )
}

postfit_reporting_plot_rpi <- function(stability_class, labels = postfit_reporting_rpi_class_labels(), boundary = NULL, title = "Reproductive Persistence Index classes") {
  postfit_reporting_require(c("terra", "sf", "ggplot2"))
  if (!inherits(stability_class, "SpatRaster")) stability_class <- terra::rast(stability_class)
  if (terra::nlyr(stability_class) != 1L) stop("RPI class plotting requires a single-layer categorical raster.")
  cartography <- postfit_reporting_rpi_cartography()
  polygons <- sf::st_as_sf(terra::as.polygons(stability_class, dissolve = FALSE, na.rm = TRUE))
  value_col <- setdiff(names(polygons), attr(polygons, "sf_column"))[[1L]]
  class_code <- suppressWarnings(as.integer(round(polygons[[value_col]])))
  if (any(!is.finite(class_code) | !class_code %in% 0:3)) stop("RPI class raster contains values outside the canonical 0:3 class codes.")
  polygons$class_label <- factor(as.character(labels[class_code + 1L]), levels = labels)
  polygons <- sf::st_transform(polygons, sf::st_crs(cartography$plot_crs))
  boundary_layer <- NULL
  if (!is.null(boundary)) {
    if (is.character(boundary)) {
      if (length(boundary) != 1L || !file.exists(boundary)) stop("Canonical RPI boundary path does not exist.")
      boundary <- sf::st_read(boundary, quiet = TRUE)
    }
    if (!inherits(boundary, c("sf", "sfc"))) stop("boundary must be an sf object, sfc object, or existing path.")
    if (is.na(sf::st_crs(boundary))) stop("Canonical RPI boundary must carry CRS metadata; refusing an implicit CRS assignment.")
    boundary_layer <- sf::st_transform(sf::st_make_valid(boundary), sf::st_crs(cartography$plot_crs))
  }
  postfit_reporting_require("ggspatial")
  p <- ggplot2::ggplot() + ggplot2::geom_sf(data = polygons, ggplot2::aes(fill = class_label), colour = NA)
  if (!is.null(boundary_layer)) p <- p + ggplot2::geom_sf(data = boundary_layer, inherit.aes = FALSE, fill = NA, colour = "#8a8a8a", linewidth = 0.18)
  p <- p +
    ggplot2::scale_fill_manual(values = postfit_reporting_rpi_class_palette(labels), limits = labels, breaks = labels, drop = FALSE, name = "RPI Class") +
    ggplot2::coord_sf(crs = sf::st_crs(cartography$plot_crs), datum = sf::st_crs(cartography$datum_crs), xlim = cartography$extent[c("xmin", "xmax")], ylim = cartography$extent[c("ymin", "ymax")], expand = FALSE) +
    ggplot2::labs(title = title, x = "Longitude", y = "Latitude") +
    ggplot2::theme_bw(base_size = 13) +
    ggplot2::theme(panel.grid = ggplot2::element_blank(), panel.background = ggplot2::element_rect(fill = "white", colour = NA), plot.background = ggplot2::element_rect(fill = "white", colour = NA), legend.position = "right", legend.title = ggplot2::element_text(face = "bold"), axis.title = ggplot2::element_text(face = "bold"), axis.text = ggplot2::element_text(colour = "#4d4d4d"), plot.margin = ggplot2::margin(6, 6, 6, 6)) +
    ggspatial::annotation_north_arrow(location = "bl", which_north = "grid", style = ggspatial::north_arrow_orienteering, height = grid::unit(1.0, "cm"), width = grid::unit(1.0, "cm"), pad_x = grid::unit(0.65, "cm"), pad_y = grid::unit(0.85, "cm")) +
    ggspatial::annotation_scale(location = "bl", plot_unit = "km", width_hint = 0.25, text_cex = 0.8, bar_cols = c("black", "white"), line_width = 0.7, pad_x = grid::unit(1.55, "cm"), pad_y = grid::unit(0.35, "cm"))
  attr(p, "postfit_reporting_rpi_cartography") <- cartography
  p
}

postfit_reporting_model_summary <- function(build, fit_artifact, stage2) {
  fit <- if (is.list(fit_artifact) && !is.null(fit_artifact$fit)) fit_artifact$fit else fit_artifact
  mapping <- stage2$temporal_mapping
  rows <- c(tier1 = if (is.data.frame(stage2$tier1)) nrow(stage2$tier1) else NA_integer_, tier2 = if (is.data.frame(stage2$tier2)) nrow(stage2$tier2) else NA_integer_)
  holdouts <- c(tier1 = if (is.data.frame(stage2$tier1) && "is_test_point" %in% names(stage2$tier1)) sum(stage2$tier1$is_test_point %in% TRUE, na.rm = TRUE) else NA_integer_, tier2 = if (is.data.frame(stage2$tier2) && "is_test_point" %in% names(stage2$tier2)) sum(stage2$tier2$is_test_point %in% TRUE, na.rm = TRUE) else NA_integer_)
  groups <- unique(unlist(lapply(build$fields %||% list(), function(x) x[["tier1_field.group"]] %||% x[["tier2_field.group"]]), use.names = FALSE))
  groups <- groups[is.finite(as.numeric(groups))]
  marginal <- if (exists("joint_inla_extract_marginal_log_likelihood", mode = "function")) joint_inla_extract_marginal_log_likelihood(fit) else data.frame()
  model_signature <- build$model_signature %||% list()
  registry <- build$covariate_registry
  list(
    model_specification_id = if (is.null(registry)) "frozen_reference" else as.character(registry$configuration$id),
    model_specification_version = if (is.null(registry)) NA_character_ else as.character(registry$configuration$version),
    covariate_manifest = build$provenance$covariate_manifest %||% NULL,
    fixed_effect_terms = model_signature$fixed_effect_formula_order %||% character(),
    likelihood_families = as.character(build$family %||% NA_character_),
    tier_rows = rows, holdout_counts = holdouts,
    mesh_vertices = c(tier1 = build$spde$tier1$n.spde %||% NA_integer_, tier2 = build$spde$tier2$n.spde %||% NA_integer_),
    temporal_weeks = if (is.data.frame(mapping)) nrow(mapping) else NA_integer_, spatial_groups = length(unique(groups)),
    fitted_fixed_effect_count = if (!is.null(fit$summary.fixed)) nrow(fit$summary.fixed) else NA_integer_,
    fitted_hyperparameter_count = if (!is.null(fit$summary.hyperpar)) nrow(fit$summary.hyperpar) else NA_integer_,
    DIC = fit$dic$dic %||% NA_real_, WAIC = fit$waic$waic %||% NA_real_,
    log_marginal_likelihood = if (nrow(marginal)) marginal$value[[1L]] else NA_real_
  )
}

postfit_reporting_write_table <- function(object, object_name, paths) {
  if (is.data.frame(object)) {
    data <- object
  } else if (is.list(object) && is.data.frame(object$table)) {
    data <- object$table
  } else stop("Canonical table object must be a data frame or list containing table.")
  rds <- file.path(paths$objects, paste0(object_name, ".rds")); csv <- file.path(paths$tables, paste0(object_name, ".csv"))
  saveRDS(object, rds); utils::write.csv(data, csv, row.names = FALSE, na = "")
  list(rds = rds, csv = csv, rows = nrow(data))
}

postfit_reporting_metadata_table <- function(object) {
  if (!is.list(object)) stop("Metadata object must be a list.")
  data.frame(field = names(object), value = vapply(object, function(value) {
    if (is.null(value)) return(NA_character_)
    if (length(value) == 1L && (is.atomic(value) || is.factor(value))) return(as.character(value))
    paste(as.character(unlist(value, use.names = FALSE)), collapse = "|")
  }, character(1L)), stringsAsFactors = FALSE)
}

postfit_reporting_save_plot <- function(plot, object_name, paths, width = 8, height = 5, dpi = 160, save_object = TRUE) {
  postfit_reporting_require("ggplot2")
  rds <- if (save_object) file.path(paths$objects, paste0("plot_", object_name, ".rds")) else NULL
  pdf <- file.path(paths$figures, paste0(object_name, ".pdf"))
  png <- file.path(paths$figures, paste0(object_name, ".png"))
  if (save_object) saveRDS(plot, rds)
  if (inherits(plot, c("postfit_reporting_map_grid", "postfit_reporting_panel_grid"))) {
    draw <- function(device_path, device_fun) {
      if (identical(device_fun, grDevices::pdf)) device_fun(device_path, width = width, height = height) else device_fun(device_path, width = width, height = height, units = "in", res = 160)
      on.exit(grDevices::dev.off(), add = TRUE)
      grid::grid.newpage(); grid::pushViewport(grid::viewport(layout = grid::grid.layout(plot$nrow, plot$ncol)))
      for (i in seq_len(plot$nrow)) for (j in seq_len(plot$ncol)) {
        grid::pushViewport(grid::viewport(layout.pos.row = i, layout.pos.col = j)); grid::grid.draw(ggplot2::ggplotGrob(plot$plots[[i]][[j]])); grid::popViewport()
      }
      grid::popViewport()
    }
    draw(pdf, grDevices::pdf); draw(png, grDevices::png)
  } else {
    ggplot2::ggsave(pdf, plot = plot, width = width, height = height, units = "in", device = grDevices::pdf)
    ggplot2::ggsave(png, plot = plot, width = width, height = height, units = "in", dpi = dpi)
  }
  list(rds = rds, pdf = pdf, png = png)
}

postfit_reporting_write_manifest <- function(paths, source_run, generated_at = postfit_reporting_iso_timestamp(), temperature_threshold_celsius = 16.0) {
  if (length(temperature_threshold_celsius) != 1L || !is.finite(temperature_threshold_celsius)) stop("temperature_threshold_celsius must be one finite number.")
  files <- list.files(paths$root, recursive = TRUE, full.names = TRUE, all.files = FALSE)
  files <- files[!dir.exists(files)]
  files <- files[normalizePath(files, mustWork = FALSE) != normalizePath(paths$manifest, mustWork = FALSE)]
  manifest <- do.call(rbind, lapply(files, function(path) {
    relative <- gsub("\\\\", "/", substring(normalizePath(path, mustWork = FALSE), nchar(paths$root) + 2L))
    info <- file.info(path)
    type <- if (grepl("^tables/", relative)) "table" else if (grepl("^figures/", relative)) "figure" else if (grepl("^spatial/", relative)) "spatial" else if (grepl("^metadata/", relative)) "metadata" else if (grepl("^qa/", relative)) "qa" else "object"
    stem <- tools::file_path_sans_ext(basename(relative))
    product_name <- stem
    if (type == "object" && grepl("^plot_", product_name)) product_name <- sub("^plot_", "", product_name)
    if (identical(product_name, "rpi_readiness_audit")) product_name <- "rpi_readiness"
    if (identical(product_name, "rpi_continuous")) product_name <- "rpi"
    if (identical(product_name, "rpi_class")) product_name <- "rpi_class_map"
    if (grepl("^spatial/tier2_eta_structural/", relative)) product_name <- "tier2_eta_structural"
    if (grepl("^spatial/tier2_intensity_structural/", relative)) product_name <- "tier2_intensity_structural"
    if (grepl("^spatial/structural_potential_abundance/", relative)) product_name <- "structural_potential_abundance"
    if (grepl("^spatial/structural_potential_abundance_temp_masked/", relative)) product_name <- "structural_potential_abundance_temp_masked"
    if (grepl("^spatial/potential_abundance/", relative)) product_name <- "potential_abundance"
    role <- if (identical(product_name, "potential_abundance")) "fitted/model-reconstruction product" else if (product_name %in% c("tier2_eta_structural", "tier2_intensity_structural")) "structural ecological prediction" else if (identical(product_name, "structural_potential_abundance")) "derived structural ecological potential abundance" else if (identical(product_name, "structural_potential_abundance_temp_masked")) "derived physiologically masked ecological potential abundance" else if (product_name %in% c("rpi_dynamic_threshold", "rpi", "rpi_class_map", "rpi_class_summary")) "derived RPI product" else NA_character_
    spde_terms <- if (product_name %in% c("potential_abundance")) TRUE else if (product_name %in% c("tier2_eta_structural", "tier2_intensity_structural", "structural_potential_abundance", "structural_potential_abundance_temp_masked")) FALSE else NA
    temperature_variable <- if (identical(product_name, "structural_potential_abundance_temp_masked")) "mintemp" else NA_character_
    temperature_threshold <- if (identical(product_name, "structural_potential_abundance_temp_masked")) as.numeric(temperature_threshold_celsius) else NA_real_
    rpi_calibration <- if (identical(product_name, "rpi")) "same-week observation-paired dynamic threshold" else NA_character_
    object <- if (type == "table") file.path("objects", paste0(stem, ".rds")) else if (type == "figure") file.path("objects", paste0("plot_", stem, ".rds")) else if (type == "object") relative else NA_character_
    data.frame(artifact_type = type, logical_product_name = product_name, product_role = role, spde_terms_included = spde_terms, temperature_variable = temperature_variable, temperature_threshold_celsius = temperature_threshold, rpi_threshold_calibration = rpi_calibration, path = relative, file_format = postfit_reporting_file_format(path), source_object = gsub("\\\\", "/", object), source_run = source_run, checksum_sha256 = postfit_reporting_hash_file(path), generated_at_utc = generated_at, bytes = as.numeric(info$size), stringsAsFactors = FALSE)
  }))
  if (is.null(manifest)) manifest <- data.frame()
  utils::write.csv(manifest, paths$manifest, row.names = FALSE, na = "")
  postfit_reporting_validate_product_manifest(manifest)
  manifest
}

postfit_reporting_write_metadata <- function(paths, metadata) {
  saveRDS(metadata, paths$metadata_rds)
  if (requireNamespace("yaml", quietly = TRUE)) try(yaml::write_yaml(metadata, paths$metadata_yml), silent = TRUE)
  invisible(metadata)
}
