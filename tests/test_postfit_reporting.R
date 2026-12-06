repo_root <- normalizePath(".", mustWork = TRUE)
if (!file.exists(file.path(repo_root, "R", "joint_inla_extract.R"))) repo_root <- normalizePath("..", mustWork = TRUE)
source(file.path(repo_root, "R", "joint_inla_extract.R"))
source(file.path(repo_root, "R", "postfit_reporting.R"))
testthat::local_edition(3)

summary_columns <- function(ids, means) {
  data.frame(ID = ids, mean = means, sd = rep(0.2, length(ids)),
             `0.025quant` = means - 0.4, `0.5quant` = means,
             `0.975quant` = means + 0.4, check.names = FALSE)
}

make_reporting_fixture <- function() {
  terms <- c("intercept1", "north", "road_dens", "night_illum",
             "intercept2", "mintemp", "soilmoist", "leafarea", "rhum",
             "cattle", "horses", "pigs", "goats", "sheep",
             "mintemp:soilmoist", "mintemp:leafarea")
  fixed <- data.frame(mean = seq_along(terms) / 10, sd = rep(.2, length(terms)),
                      `0.025quant` = seq_along(terms) / 10 - .4,
                      `0.5quant` = seq_along(terms) / 10,
                      `0.975quant` = seq_along(terms) / 10 + .4,
                      row.names = terms, check.names = FALSE)
  tier1 <- data.frame(
    admin_f = c(1L, 1L, 2L, 2L), timestep = c(1L, 2L, 3L, 1L),
    response_training = c(1, 0, 1, 0), response_observed = c(1, 0, 1, 0)
  )
  tier2 <- data.frame(
    cattle_q = c(1L, 1L, 2L, 2L, 3L, 3L),
    cattle_mid_log1p = c(.1, .1, .5, .5, 1, 1),
    cattle_mid = c(.1, .1, .5, .5, 2, 2),
    response_training = c(1, 2, NA, NA, 3, 4),
    response_observed = c(1, 2, 0, 0, 3, 4),
    timestep = c(1L, 2L, 3L, 1L, 2L, 3L),
    admin_f = c(1L, 1L, 2L, 2L, 1L, 2L)
  )
  stage2 <- list(
    tier1 = tier1, tier2 = tier2,
    temporal_mapping = data.frame(timestep = 1:3, epiyear = 2024L,
                                  epiweek = 1:3,
                                  week_start = as.Date("2024-01-01") + 7 * 0:2),
    admin_mapping = data.frame(admin_u = c("A", "B"), admin_f = 1:2),
    prediction_grid = data.frame(.row_id = 1:2)
  )
  fit <- list(
    summary.fixed = fixed,
    summary.random = list(
      week_steps = summary_columns(1:3, c(.1, .2, .3)),
      tier2_week = summary_columns(1:3, c(.4, .5, .6)),
      cattle_q = summary_columns(1:3, c(1, 2, 3))
    ),
    summary.hyperpar = data.frame(mean = 1, row.names = "theta"),
    dic = list(dic = 10), waic = list(waic = 12),
    mlik = matrix(-4, nrow = 1, dimnames = list("log marginal-likelihood (integration)", NULL))
  )
  build <- list(
    family = c("binomial", "nbinomial"),
    spde = list(tier1 = list(n.spde = 5L), tier2 = list(n.spde = 6L)),
    fields = list(
      tier1 = list(tier1_field.group = c(1L, 2L)),
      tier2 = list(tier2_field.group = c(1L, 2L))
    )
  )
  list(build = build, fit = fit, stage2 = stage2)
}

testthat::test_that("fixed effects are assigned to tiers and preserve summaries", {
  fixture <- make_reporting_fixture()
  fixed <- postfit_reporting_fixed_effects(fixture$fit)
  testthat::expect_equal(nrow(fixed$tier1), 4L)
  testthat::expect_equal(nrow(fixed$tier2), 12L)
  testthat::expect_equal(fixed$tier1$term, c("intercept1", "north", "road_dens", "night_illum"))
  testthat::expect_equal(fixed$tier2$term[1], "intercept2")
  testthat::expect_equal(fixed$tier2$posterior_mean[3], .7)
  testthat::expect_equal(anyDuplicated(fixed$tier1$term), 0L)
  testthat::expect_equal(anyDuplicated(fixed$tier2$term), 0L)
})

testthat::test_that("cattle contribution is weighted and inactive bins remain", {
  fixture <- make_reporting_fixture()
  cattle <- postfit_reporting_cattle_effect(fixture$fit, fixture$stage2)
  testthat::expect_equal(cattle$cattle_mid, c(.1, .5, 2))
  testthat::expect_equal(cattle$active_count, c(2L, 0L, 2L))
  testthat::expect_equal(cattle$posterior_mean, c(.1, 1, 3))
  testthat::expect_equal(cattle$q025, c(.06, .8, 2.6))
  testthat::expect_false(cattle$fitted_level[2] == FALSE)
})

testthat::test_that("temporal object has one ordered row per component and uses mapping dates", {
  fixture <- make_reporting_fixture()
  temporal <- postfit_reporting_temporal_effects(fixture$build, fixture$fit, fixture$stage2)
  testthat::expect_equal(nrow(temporal), 6L)
  testthat::expect_equal(as.integer(table(temporal$component)), c(3L, 3L))
  testthat::expect_equal(temporal$calendar_date[temporal$component == "week_steps"], as.Date("2024-01-01") + 7 * 0:2)
  testthat::expect_equal(temporal$timestep[temporal$component == "tier2_week"], 1:3)
})

testthat::test_that("species composition requires and preserves an explicit denominator", {
  x <- data.frame(host = c("bovine", "bovine", "equine", "unknown"),
                  group = c("livestock", "livestock", "livestock", "unknown"))
  object <- postfit_reporting_species_composition(x, "host", "analysis-eligible submissions", "group")
  testthat::expect_equal(sum(object$table$count), 4L)
  testthat::expect_equal(sum(object$table$percentage), 1)
  testthat::expect_equal(object$table$major_minor[object$table$host_species == "bovine"], "Major Hosts")
  testthat::expect_equal(object$audit$cohort_definition, "analysis-eligible submissions")
})

testthat::test_that("authoritative host composition expands compound records and audits the denominator", {
  x <- data.frame(host = c(
    "BOVINE", "bufalino", "bovino-suino", "ovine", "caprine", "equine",
    "burro", "canine", "feline", "human", "bird", "kinkaju", "perezosos",
    "porcuspin", "lapine", "procyon lotor", "crvido", "lion", "leopard",
    "wild terrestrial", "other", "mystery", NA_character_
  ), stringsAsFactors = FALSE)
  source_path <- tempfile(fileext = ".csv")
  utils::write.csv(x, source_path, row.names = FALSE)
  object <- postfit_reporting_host_composition(x, source_file = source_path)
  testthat::expect_true(all(c("common_name", "broad_group", "count", "prop", "pct", "tier", "denominator", "denominator_type", "source_file", "mapping_version") %in% names(object$table)))
  testthat::expect_equal(object$audit$n_submission_rows, nrow(x))
  testthat::expect_equal(object$audit$n_compound_submission_rows, 2L)
  testthat::expect_equal(object$audit$n_unmatched_submission_rows, 2L)
  testthat::expect_gt(object$audit$n_expanded_host_assignments, object$audit$n_submission_rows)
  testthat::expect_equal(sum(object$table$count), object$audit$n_expanded_host_assignments)
  testthat::expect_true(all(object$table$denominator_type == "expanded_host_assignments"))
  testthat::expect_true(all(c("Cattle", "Pig", "Unreported") %in% object$table$common_name))
  testthat::expect_true(all(c("raw_host", "cleaned_host", "pattern", "common_name", "broad_group") %in% names(object$assignment_table)))
  testthat::expect_true(nrow(object$first_host_sensitivity) >= 1L)
  testthat::expect_equal(object$lookup$mapping_version, rep("historical-host-normalization-v2", nrow(object$lookup)))
  if (requireNamespace("digest", quietly = TRUE)) testthat::expect_false(is.na(object$audit$source_sha256))
})

testthat::test_that("host cleanup resolves only documented unmatched labels", {
  x <- data.frame(host = c("MONKEY", "WILDLIFE", "Buffalino", "Avian", "mystery"), stringsAsFactors = FALSE)
  object <- postfit_reporting_host_composition(x)
  testthat::expect_equal(object$audit$n_unmatched_before_cleanup, 4L)
  testthat::expect_equal(object$audit$n_unmatched_after_cleanup, 1L)
  testthat::expect_equal(object$audit$n_unmatched_submission_rows, 1L)
  testthat::expect_true(all(c("Monkey", "Unspecified Wildlife", "Water Buffalo", "Birds") %in% object$table$common_name))
  testthat::expect_true(all(c("source_row_id", "host_raw", "host_normalized", "match_status", "proposed_mapping", "proposed_common_name", "proposed_broad_group", "mapping_evidence", "action") %in% names(object$unmatched_audit)))
  testthat::expect_equal(sum(object$unmatched_audit$match_status == "resolved_conservative_extension"), 3L)
  testthat::expect_equal(object$unmatched_audit$proposed_common_name[object$unmatched_audit$host_normalized == "mystery"], NA_character_)
})

testthat::test_that("cattle provenance supports explicit units without changing contribution semantics", {
  fixture <- make_reporting_fixture()
  provenance <- postfit_reporting_cattle_provenance(fixture$stage2, cattle_units = "individuals/km²")
  cattle <- postfit_reporting_cattle_effect(fixture$fit, fixture$stage2, units = provenance$cattle_density_units)
  testthat::expect_equal(provenance$cattle_density_units, "individuals/km²")
  testthat::expect_equal(provenance$units_status, "PASS")
  testthat::expect_equal(cattle$units, rep("individuals/km²", nrow(cattle)))
  testthat::expect_equal(cattle$posterior_mean, c(.1, 1, 3))
})

testthat::test_that("host composition retains the minor-host tier", {
  x <- data.frame(host = c(rep("bovine", 100), "feline"), stringsAsFactors = FALSE)
  object <- postfit_reporting_host_composition(x)
  testthat::expect_equal(object$table$tier[object$table$common_name == "Cat"], "Minor Hosts (<1%)")
  testthat::expect_equal(object$table$denominator[1], 101L)
})

testthat::test_that("maps use deterministic weeks and unchanged raster values", {
  testthat::skip_if_not_installed("terra")
  root <- file.path(tempdir(), paste0("postfit-map-", Sys.getpid()))
  dir.create(file.path(root, "tier1_probability"), recursive = TRUE)
  dir.create(file.path(root, "tier2_intensity"), recursive = TRUE)
  dir.create(file.path(root, "qa"), recursive = TRUE)
  manifest <- data.frame(time_index = 1:4, epiyear = 2024L, epiweek = 1:4,
                         tier1_probability = character(4), tier2_intensity = character(4))
  for (i in 1:4) {
    r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2,
                     crs = "+proj=longlat +datum=WGS84")
    terra::values(r) <- c(i, i + 1, i + 2, NA)
    p1 <- file.path(root, "tier1_probability", sprintf("tier1_prob_y2024_w%02d.tif", i))
    p2 <- file.path(root, "tier2_intensity", sprintf("tier2_intensity_y2024_w%02d.tif", i))
    terra::writeRaster(r, p1, overwrite = TRUE)
    terra::writeRaster(r * 10, p2, overwrite = TRUE)
    manifest$tier1_probability[i] <- p1
    manifest$tier2_intensity[i] <- p2
  }
  utils::write.csv(manifest, file.path(root, "qa", "temporal_manifest.csv"), row.names = FALSE)
  read_manifest <- postfit_reporting_map_manifest(root)
  selected <- postfit_reporting_select_map_weeks(read_manifest, 4L)
  object <- postfit_reporting_selected_map_values(selected, root)
  testthat::expect_equal(selected$week, paste(2024, sprintf("W%02d", 1:4), sep = "-"))
  testthat::expect_equal(object$values$value[object$values$layer == "tier1_probability" & object$values$week == "2024-W01"], c(1, 2, 3))
  testthat::expect_equal(object$raster_value_semantics, "Values are direct Phase 3 cell assignments; no resampling or display rescaling was applied.")
})

testthat::test_that("cell area, potential abundance, and RPI semantic gate are explicit", {
  testthat::skip_if_not_installed("terra")
  root <- file.path(tempdir(), paste0("postfit-rpi-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  template <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 4, ymin = 0, ymax = 6, crs = "+proj=aea +lat_1=10 +lat_2=30 +lat_0=20 +lon_0=-75 +datum=WGS84 +units=km")
  terra::values(template) <- 1
  template_path <- file.path(root, "template.tif")
  terra::writeRaster(template, template_path, overwrite = TRUE)
  area <- postfit_reporting_trace_cell_area(template_path)
  testthat::expect_equal(area$nominal_average_raster_cell_area, 6)
  intensity_path <- file.path(root, "intensity.tif")
  terra::values(template) <- 2
  terra::writeRaster(template, intensity_path, overwrite = TRUE)
  abundance <- postfit_reporting_potential_abundance(intensity_path, area, file.path(root, "abundance"))
  testthat::expect_equal(as.numeric(terra::global(terra::rast(abundance$paths), "mean", na.rm = TRUE)[1, 1]), 12)
  observation_path <- file.path(root, "observations.csv")
  utils::write.csv(data.frame(x = 1, y = 1), observation_path, row.names = FALSE)
  gate <- postfit_reporting_rpi_audit("standardized_potential_abundance", observation_path, 4L)
  testthat::expect_true(gate$enabled)
  testthat::expect_equal(gate$status, "READY")
  testthat::expect_equal(postfit_reporting_rpi_audit("tier2_intensity", observation_path, 4L)$status, "BLOCKED")
})

testthat::test_that("cell-area audit resolves the accepted structural grid when no explicit template is supplied", {
  testthat::skip_if_not_installed("terra")
  root <- file.path(tempdir(), paste0("postfit-cell-area-fallback-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  template <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 4, ymin = 0, ymax = 6,
                          crs = "+proj=aea +lat_1=10 +lat_2=30 +lat_0=20 +lon_0=-75 +datum=WGS84 +units=km")
  terra::values(template) <- 1
  template_path <- file.path(root, "structural_potential_abundance_y2026_w39.tif")
  terra::writeRaster(template, template_path, overwrite = TRUE)
  manifest <- data.frame(structural_potential_abundance_path = template_path, stringsAsFactors = FALSE)
  resolved <- postfit_reporting_resolve_cell_area_template(NULL, manifest)
  testthat::expect_equal(resolved, normalizePath(template_path, mustWork = TRUE))
  audit <- postfit_reporting_trace_cell_area(resolved)
  testthat::expect_identical(audit$status, "PASS")
  testthat::expect_equal(audit$nominal_average_raster_cell_area, 6)
})

testthat::test_that("cell-area audit remains unresolved for geographic units", {
  testthat::skip_if_not_installed("terra")
  root <- file.path(tempdir(), paste0("postfit-cell-area-geographic-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  template <- terra::rast(nrows = 2, ncols = 2, xmin = -1, xmax = 1, ymin = -1, ymax = 1,
                          crs = "EPSG:4326")
  terra::values(template) <- 1
  template_path <- file.path(root, "geographic.tif")
  terra::writeRaster(template, template_path, overwrite = TRUE)
  audit <- postfit_reporting_trace_cell_area(template_path)
  testthat::expect_identical(audit$status, "UNRESOLVED")
})


testthat::test_that("RPI reader projects authoritative lon/lat observations to raster CRS", {
  testthat::skip_if_not_installed("sf")
  root <- file.path(tempdir(), paste0("postfit-rpi-lonlat-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  path <- file.path(root, "observations.csv")
  utils::write.csv(data.frame(date = "2026-07-25", host = "CANINO", lon = -75, lat = 20), path, row.names = FALSE)
  target_crs <- "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs"
  object <- postfit_reporting_read_rpi_observations(path, target_crs = target_crs,
                                                    coordinate_source = "lonlat", source_crs = "EPSG:4326")
  testthat::expect_true(all(c("date", "host", "lon", "lat", "x", "y") %in% names(object$data)))
  testthat::expect_equal(as.numeric(object$data[1, c("x", "y")]), c(0, 0), tolerance = 1e-8)
  testthat::expect_equal(object$provenance$coordinate_transform$source_crs, "EPSG:4326")
  testthat::expect_equal(object$provenance$coordinate_transform$target_crs, target_crs)
})

testthat::test_that("RPI coordinate source is explicit and ambiguous input fails closed", {
  testthat::skip_if_not_installed("sf")
  root <- file.path(tempdir(), paste0("postfit-rpi-coordinate-source-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  target_crs <- "EPSG:4326"
  lonlat_path <- file.path(root, "lonlat.csv")
  utils::write.csv(data.frame(lon = -75, lat = 20, x = 1, y = 2), lonlat_path, row.names = FALSE)
  testthat::expect_error(postfit_reporting_read_rpi_observations(lonlat_path, target_crs = target_crs), "coordinate_source must be explicit")
  object <- postfit_reporting_read_rpi_observations(lonlat_path, target_crs = target_crs,
                                                    coordinate_source = "lonlat", source_crs = "EPSG:4326")
  testthat::expect_equal(object$provenance$coordinate_source, "lonlat")
  xy_path <- file.path(root, "xy.csv")
  utils::write.csv(data.frame(x = 1, y = 2), xy_path, row.names = FALSE)
  testthat::expect_error(postfit_reporting_read_rpi_observations(xy_path, target_crs = target_crs, coordinate_source = "xy"), "source_crs must be explicit")
})

testthat::test_that("run-specific output roots cannot collide", {
  base <- file.path(tempdir(), paste0("postfit-output-", Sys.getpid()))
  paths_a <- postfit_reporting_output_paths(base, "reference_20725437")
  paths_b <- postfit_reporting_output_paths(base, "production_20742007")
  testthat::expect_false(identical(paths_a$root, paths_b$root))
  dir.create(paths_a$root, recursive = TRUE)
  file.create(file.path(paths_a$root, "sentinel"))
  testthat::expect_error(postfit_reporting_assert_output_isolated(base, "reference_20725437"), "non-empty")
})

testthat::test_that("reporting accepts an arbitrary future run identifier", {
  future <- postfit_reporting_output_paths(tempdir(), "arbitrary_new_run")
  testthat::expect_match(future$root, "arbitrary_new_run")
  testthat::expect_false(grepl("20725437", future$root, fixed = TRUE))
  testthat::expect_true(all(c("fixed_effects_tier1", "species_composition", "cattle_effect", "selected_week_maps", "model_summary", "potential_abundance", "tier2_eta_structural", "tier2_intensity_structural", "structural_potential_abundance", "structural_potential_abundance_temp_masked", "random_effect_summaries", "rpi_dynamic_threshold", "rpi", "rpi_class_summary", "rpi_class_map", "rpi_readiness") %in% postfit_reporting_product_names()))
})

testthat::test_that("dynamic RPI calibration is same-week, masked-stack, and reproducible", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("sf")
  root <- file.path(tempdir(), paste0("postfit-dynamic-rpi-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  template <- terra::rast(nrows = 1, ncols = 3, xmin = 0, xmax = 3, ymin = 0, ymax = 1, crs = "EPSG:4326")
  terra::values(template) <- c(0, 1, NA)
  stack <- c(template, template + 2, template + 4)
  observations <- data.frame(
    date = c("2024-01-03", "2024-01-10", "2024-01-17", "2024-01-17", "2027-01-01"),
    lon = c(.5, .5, .5, 2.5, .5), lat = rep(.5, 5), host = "CANINO",
    x = c(.5, .5, .5, 2.5, .5), y = rep(.5, 5), stringsAsFactors = FALSE
  )
  calibration <- postfit_reporting_dynamic_rpi_calibration(stack, observations, c("2024-W01", "2024-W02", "2024-W03"), .10)
  testthat::expect_equal(calibration$threshold, .4)
  testthat::expect_true(is.finite(calibration$threshold))
  testthat::expect_equal(calibration$cut_quant, .10)
  testthat::expect_equal(calibration$metrics$total_observations, 5L)
  testthat::expect_equal(calibration$metrics$outside_modeled_horizon, 1L)
  testthat::expect_equal(calibration$metrics$unsupported_or_ocean, 1L)
  testthat::expect_equal(calibration$metrics$n_values_used_for_quantile, 3L)
  testthat::expect_true(identical(calibration$source_product, "structural_potential_abundance_temp_masked"))
  rpi <- postfit_reporting_calc_rpi_at_threshold(stack, calibration$threshold)
  testthat::expect_true(all(is.finite(terra::values(rpi$stability_class, mat = FALSE))[1:2]))
  testthat::expect_error(postfit_reporting_calc_rpi_at_threshold(stack, NA_real_), "finite numeric value")
  testthat::expect_error(postfit_reporting_calc_rpi_at_threshold(stack, Inf), "finite numeric value")
  testthat::expect_error(
    postfit_reporting_dynamic_rpi_calibration(stack, data.frame(date = "2024-01-03"), c("2024-W01", "2024-W02", "2024-W03")),
    "projected x and y"
  )
  no_pairs <- observations[0, , drop = FALSE]
  testthat::expect_error(
    postfit_reporting_dynamic_rpi_calibration(stack, no_pairs, c("2024-W01", "2024-W02", "2024-W03")),
    "No finite same-week masked structural predictions"
  )
  rpi_audit <- postfit_reporting_rpi_audit(
    "masked_structural_potential_abundance", observed_source = tempfile(),
    time_span_weeks = 3L, cut_quant = .10
  )
  testthat::expect_equal(rpi_audit$parameters$cut_quant, .10)
})

testthat::test_that("canonical RPI cartography uses the reference palette and projected boundary", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("sf")
  testthat::skip_if_not_installed("ggplot2")
  testthat::skip_if_not_installed("ggspatial")
  cartography <- postfit_reporting_rpi_cartography()
  testthat::expect_equal(unname(postfit_reporting_rpi_class_palette()), c("#f0f0f0", "#d4b487", "#fdae61", "#1a9850"))
  testthat::expect_equal(cartography$plot_crs, "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs")
  raster <- terra::rast(nrows = 2, ncols = 2, xmin = -100, xmax = -98, ymin = 20, ymax = 22, crs = cartography$plot_crs)
  terra::values(raster) <- c(0, 1, 2, 3)
  boundary <- sf::st_sf(id = 1L, geometry = sf::st_sfc(sf::st_polygon(list(matrix(c(-100, 20, -98, 20, -98, 22, -100, 22, -100, 20), ncol = 2, byrow = TRUE))), crs = cartography$plot_crs))
  plot <- postfit_reporting_plot_rpi(raster, boundary = boundary, title = NULL)
  testthat::expect_true(inherits(plot, "ggplot"))
  testthat::expect_false(any(vapply(plot$layers, function(layer) inherits(layer$geom, "GeomRaster"), logical(1L))))
  testthat::expect_true(any(vapply(plot$layers, function(layer) inherits(layer$geom, "GeomSf"), logical(1L))))
  testthat::expect_equal(attr(plot, "postfit_reporting_rpi_cartography")$boundary_layer, "study_states")
})

testthat::test_that("canonical RPI audit requires masked structural semantics and manifest records roles", {
  observed_source <- tempfile(); file.create(observed_source)
  testthat::expect_true(postfit_reporting_rpi_audit("masked_structural_potential_abundance", observed_source, 133L)$enabled)
  testthat::expect_false(grepl("0\\.6834011847|0\\.6627025|0\\.6771058099", paste(readLines(file.path(repo_root, "scripts", "run_postfit_reporting.R")), collapse = "\\n")))
  root <- file.path(tempdir(), paste0("postfit-manifest-semantics-", Sys.getpid()))
  paths <- postfit_reporting_output_paths(root, "run")
  dir.create(file.path(paths$spatial, "structural_potential_abundance_temp_masked"), recursive = TRUE)
  dir.create(file.path(paths$spatial, "potential_abundance"), recursive = TRUE)
  writeBin(as.raw(1), file.path(paths$spatial, "structural_potential_abundance_temp_masked", "one.tif"))
  writeBin(as.raw(1), file.path(paths$spatial, "potential_abundance", "one.tif"))
  dir.create(paths$metadata, recursive = TRUE)
  dir.create(paths$objects, recursive = TRUE)
  existing_products <- c("structural_potential_abundance_temp_masked", "potential_abundance")
  for (name in setdiff(postfit_reporting_product_names(), existing_products)) {
    writeBin(charToRaw(name), file.path(paths$objects, paste0(name, ".rds")))
  }
  manifest <- postfit_reporting_write_manifest(paths, "run")
  masked <- manifest[manifest$logical_product_name == "structural_potential_abundance_temp_masked", , drop = FALSE]
  fitted <- manifest[manifest$logical_product_name == "potential_abundance", , drop = FALSE]
  testthat::expect_equal(masked$product_role, "derived physiologically masked ecological potential abundance")
  testthat::expect_false(masked$spde_terms_included)
  testthat::expect_equal(masked$temperature_variable, "mintemp")
  testthat::expect_equal(masked$temperature_threshold_celsius, 16.0)
  testthat::expect_true(fitted$spde_terms_included)
  historical_manifest <- postfit_reporting_write_manifest(paths, "run", temperature_threshold_celsius = 15.0)
  historical_masked <- historical_manifest[historical_manifest$logical_product_name == "structural_potential_abundance_temp_masked", , drop = FALSE]
  testthat::expect_equal(historical_masked$temperature_threshold_celsius, 15.0)
})

testthat::test_that("accepted structural and masked products promote with support and week contracts", {
  testthat::skip_if_not_installed("terra")
  root <- file.path(tempdir(), paste0("postfit-structural-promotion-", Sys.getpid()))
  structural_root <- file.path(root, "accepted-structural")
  masked_root <- file.path(root, "accepted-masked")
  dir.create(file.path(structural_root, "structural_eta"), recursive = TRUE)
  dir.create(file.path(structural_root, "structural_intensity"), recursive = TRUE)
  dir.create(file.path(structural_root, "structural_potential_abundance"), recursive = TRUE)
  dir.create(file.path(masked_root, "structural_potential_abundance_temp_masked"), recursive = TRUE)
  raster <- terra::rast(nrows = 1, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 1, crs = "EPSG:4326")
  terra::values(raster) <- c(1, 2)
  eta_raster <- raster
  terra::values(eta_raster) <- c(0, log(2))
  terra::writeRaster(eta_raster, file.path(structural_root, "structural_eta", "tier2_eta_structural_y2024_w01.tif"), overwrite = TRUE, datatype = "FLT8S")
  terra::writeRaster(raster, file.path(structural_root, "structural_intensity", "tier2_intensity_structural_y2024_w01.tif"), overwrite = TRUE, datatype = "FLT8S")
  terra::writeRaster(raster * 3, file.path(structural_root, "structural_potential_abundance", "structural_potential_abundance_y2024_w01.tif"), overwrite = TRUE)
  terra::writeRaster(raster * 0, file.path(masked_root, "structural_potential_abundance_temp_masked", "structural_potential_abundance_temp_masked_2024_W01.tif"), overwrite = TRUE)
  promoted <- postfit_reporting_prepare_structural_products(structural_root, masked_root, file.path(root, "canonical"), expected_weeks = 1L, expected_cells = 2L, expected_end_week = "2024-W01")
  testthat::expect_equal(promoted$weeks, 1L)
  testthat::expect_equal(promoted$support_cells, 2L)
  testthat::expect_equal(promoted$nonfinite_supported, 0L)
  testthat::expect_equal(promoted$manifest$week, "2024-W01")
  testthat::expect_true(file.exists(promoted$manifest$tier2_eta_structural_path[[1L]]))
  testthat::expect_equal(promoted$eta_intensity_roundtrip$maximum_absolute_error, 0, tolerance = 1e-12)
  testthat::expect_false(promoted$semantics$structural_potential_abundance_temp_masked$spde_terms_included)
})

testthat::test_that("structural promotion rejects missing, wrong-week, and wrong-geometry ETA families", {
  testthat::skip_if_not_installed("terra")
  make_fixture <- function(root, include_eta = TRUE, eta_week = "2024_01", eta_geometry = "same") {
    structural_root <- file.path(root, "structural")
    masked_root <- file.path(root, "masked")
    dirs <- c("structural_eta", "structural_intensity", "structural_potential_abundance")
    for (directory in dirs) dir.create(file.path(structural_root, directory), recursive = TRUE, showWarnings = FALSE)
    dir.create(file.path(masked_root, "structural_potential_abundance_temp_masked"), recursive = TRUE)
    raster <- terra::rast(nrows = 1, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 1, crs = "EPSG:4326")
    terra::values(raster) <- c(1, 2)
    eta_raster <- raster
    if (identical(eta_geometry, "wrong")) eta_raster <- terra::rast(nrows = 1, ncols = 2, xmin = 0, xmax = 4, ymin = 0, ymax = 1, crs = "EPSG:4326")
    terra::values(eta_raster) <- c(0, log(2))
    terra::writeRaster(raster, file.path(structural_root, "structural_intensity", "tier2_intensity_structural_y2024_w01.tif"), overwrite = TRUE)
    terra::writeRaster(raster * 3, file.path(structural_root, "structural_potential_abundance", "structural_potential_abundance_y2024_w01.tif"), overwrite = TRUE)
    terra::writeRaster(raster * 0, file.path(masked_root, "structural_potential_abundance_temp_masked", "structural_potential_abundance_temp_masked_2024_W01.tif"), overwrite = TRUE)
    if (isTRUE(include_eta)) {
      parts <- strsplit(eta_week, "_", fixed = TRUE)[[1L]]
      eta_path <- file.path(structural_root, "structural_eta", paste0("tier2_eta_structural_y", parts[[1L]], "_w", parts[[2L]], ".tif"))
      terra::writeRaster(eta_raster, eta_path, overwrite = TRUE)
    }
    list(structural = structural_root, masked = masked_root)
  }
  missing <- make_fixture(tempfile(pattern = "missing-eta-"), include_eta = FALSE)
  testthat::expect_error(postfit_reporting_prepare_structural_products(missing$structural, missing$masked, tempfile(), expected_weeks = 1L, expected_cells = 2L), "exactly 1 weekly rasters")
  wrong_week <- make_fixture(tempfile(pattern = "wrong-week-"), eta_week = "2024_02")
  testthat::expect_error(postfit_reporting_prepare_structural_products(wrong_week$structural, wrong_week$masked, tempfile(), expected_weeks = 1L, expected_cells = 2L), "expected temporal horizon")
  wrong_geometry <- make_fixture(tempfile(pattern = "wrong-geometry-"), eta_geometry = "wrong")
  testthat::expect_error(postfit_reporting_prepare_structural_products(wrong_geometry$structural, wrong_geometry$masked, tempfile(), expected_weeks = 1L, expected_cells = 2L), "exact raster geometry")
})

testthat::test_that("reporting product manifest requires all 18 checksum-backed categories", {
  make_manifest <- function(run_id, omit = character()) {
    paths <- postfit_reporting_output_paths(tempfile(pattern = "product-manifest-"), run_id)
    dir.create(paths$objects, recursive = TRUE)
    dir.create(paths$metadata, recursive = TRUE)
    products <- setdiff(postfit_reporting_product_names(), omit)
    for (name in products) writeBin(charToRaw(paste0(name, "\n")), file.path(paths$objects, paste0(name, ".rds")))
    list(paths = paths, products = products)
  }
  complete <- make_manifest("complete")
  manifest <- postfit_reporting_write_manifest(complete$paths, "complete")
  testthat::expect_setequal(unique(manifest$logical_product_name), postfit_reporting_product_names())
  required <- manifest[manifest$logical_product_name %in% postfit_reporting_product_names(), , drop = FALSE]
  testthat::expect_true(all(grepl("^[[:xdigit:]]{64}$", required$checksum_sha256)))
  testthat::expect_true(all(is.finite(required$bytes) & required$bytes > 0))
  incomplete <- make_manifest("missing_eta", "tier2_eta_structural")
  testthat::expect_error(postfit_reporting_write_manifest(incomplete$paths, "missing_eta"), "tier2_eta_structural")
})

testthat::test_that("the first upward cattle crossing uses the plotted density support", {
  points <- data.frame(cattle_mid = c(7, 1, 5, 3, 9), posterior_mean = c(-1, -3, 1, -1, 1))
  testthat::expect_equal(postfit_reporting_cattle_zero_crossing(points), 4)

  points$posterior_mean <- c(0, -3, 0, -1, 1)
  testthat::expect_equal(postfit_reporting_cattle_zero_crossing(points), 5)

  points$posterior_mean <- c(NA, -3, NA, -1, 1)
  testthat::expect_true(is.na(postfit_reporting_cattle_zero_crossing(points)))
  points$posterior_mean <- rep(1, nrow(points))
  testthat::expect_true(is.na(postfit_reporting_cattle_zero_crossing(points)))
})

testthat::test_that("selected week maps use the same zero-based scale for each variable", {
  testthat::skip_if_not_installed("ggplot2")
  weeks <- c("2026-W45", "2026-W46")
  object <- list(
    values = data.frame(
      week = rep(weeks, each = 2L), layer = rep(c("tier1_probability", "tier2_intensity"), 2L),
      x = 1, y = 1, value = c(0.2, 2, 0.7, 5)
    ),
    selected_weeks = data.frame(week = weeks),
    scale_limits = list(tier1_probability = c(0.2, 0.7), tier2_intensity = c(2, 5)),
    boundary = NULL
  )
  plot <- postfit_reporting_plot_selected_maps(object)
  for (pair in plot$plots) {
    tier1 <- pair$tier1$scales$get_scales("fill")
    tier2 <- pair$tier2$scales$get_scales("fill")
    testthat::expect_equal(tier1$get_limits(), c(0, 1))
    testthat::expect_equal(tier2$get_limits(), c(0, 5))
    for (scale in list(tier1, tier2)) {
      colours <- grDevices::col2rgb(scale$palette(c(0, 1)))
      testthat::expect_true(all(colours[, 1L] > colours[, 2L]))
    }
  }
  testthat::expect_identical(plot$object$values, object$values)
})

testthat::test_that("mask titles preserve the configured threshold precision", {
  testthat::expect_equal(postfit_reporting_temperature_mask_label(16), "16.0 \u00b0C masked")
  testthat::expect_equal(postfit_reporting_temperature_mask_label(14.55), "14.55 \u00b0C masked")
})

testthat::test_that("temporal axes label years and quarters, including partial starting years", {
  full <- postfit_reporting_temporal_axis(as.Date(c("2022-01-03", "2026-11-09")))
  testthat::expect_equal(full$labels[1:5], c("2022", "Apr", "Jul", "Oct", "2023"))
  testthat::expect_equal(tail(full$labels, 4L), c("2026", "Apr", "Jul", "Oct"))

  partial <- postfit_reporting_temporal_axis(as.Date(c("2024-06-24", "2025-09-08")))
  testthat::expect_equal(partial$breaks[1], as.Date("2024-06-24"))
  testthat::expect_equal(partial$labels, c("Jun\n2024", "Oct", "2025", "Apr", "Jul"))

  late_december <- postfit_reporting_temporal_axis(as.Date(c("2024-12-30", "2025-04-14")))
  testthat::expect_equal(late_december$breaks, as.Date(c("2024-12-30", "2025-01-01", "2025-04-01")))
  testthat::expect_equal(late_december$labels, c("\n2024", "2025", "Apr"))
})

testthat::test_that("the continuous structural palette includes the maximum after terra rounds cells", {
  maximum <- 5.1234567890126
  plot_range <- postfit_reporting_structural_plot_range(maximum)
  testthat::expect_equal(plot_range, c(0, round(maximum, 12L)), tolerance = 0)
  breaks <- seq(plot_range[[1L]], plot_range[[2L]], length.out = 129L)
  index <- cut(round(maximum, 12L), breaks, include.lowest = TRUE, right = FALSE, labels = FALSE)
  testthat::expect_equal(index, 128L)
  testthat::expect_identical(postfit_reporting_structural_plot_range(3.125), c(0, 3.125))
})
