repo_root <- normalizePath(".", mustWork = TRUE)
if (!file.exists(file.path(repo_root, "R", "structural_surface_diagnostics.R"))) repo_root <- normalizePath("..", mustWork = TRUE)
source(file.path(repo_root, "R", "joint_inla_project.R"))
source(file.path(repo_root, "R", "joint_inla_rasterize.R"))
source(file.path(repo_root, "R", "preprocessing_temporal.R"))
source(file.path(repo_root, "R", "structural_surface_diagnostics.R"))
testthat::local_edition(3)

testthat::test_that("structural coordinate audit records explicit lon/lat projection provenance", {
  testthat::skip_if_not_installed("sf")
  root <- file.path(tempdir(), paste0("structural-coordinates-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  path <- file.path(root, "observations.csv")
  utils::write.csv(data.frame(date = "2026-07-25", host = "CANINO", lon = -75, lat = 20), path, row.names = FALSE)
  target <- "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs"
  object <- structural_read_authoritative_observations(path, target, "lonlat", "EPSG:4326")
  audit <- structural_coordinate_audit(object$data, object$provenance)
  testthat::expect_equal(audit$coordinate_source, "lonlat")
  testthat::expect_equal(audit$source_crs, "EPSG:4326")
  testthat::expect_equal(audit$target_crs, target)
  testthat::expect_equal(audit$coordinate_columns_present, c("lon", "lat", "x", "y"))
  testthat::expect_equal(as.numeric(object$data[c("x", "y")][1, ]), c(0, 0), tolerance = 1e-8)
})

testthat::test_that("coordinate source selection fails closed when ambiguous", {
  testthat::skip_if_not_installed("sf")
  root <- file.path(tempdir(), paste0("structural-coordinate-selection-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  path <- file.path(root, "observations.csv")
  utils::write.csv(data.frame(lon = -75, lat = 20, x = 1, y = 2), path, row.names = FALSE)
  testthat::expect_error(structural_read_authoritative_observations(path, "EPSG:4326", NULL, "EPSG:4326"), "coordinate_source")
  testthat::expect_error(structural_read_authoritative_observations(path, "EPSG:4326", "xy", NULL), "source_crs")
})

testthat::test_that("SPDE-excluded reconstruction is exact and reports nonfinite failures", {
  metrics <- structural_reconstruction_metrics(
    full_eta = c(5, 6, 7), structural_eta = c(1, 2, 3),
    tier2_field = c(2, 2, 2), tier2_copy_field = c(2, 2, 2)
  )
  testthat::expect_true(metrics$pass)
  testthat::expect_equal(metrics$rmse, 0)
  testthat::expect_match(metrics$only_removed, "tier2_field")
  testthat::expect_false(structural_reconstruction_metrics(c(5, NA), c(1, 2), c(2, 2), c(2, 2))$pass)
})

testthat::test_that("structural ETA is written directly and exponentiates to the rasterized intensity", {
  testthat::skip_if_not_installed("terra")
  root <- tempfile(pattern = "structural-eta-direct-")
  dir.create(root, recursive = TRUE)
  template <- terra::rast(nrows = 2, ncols = 3, xmin = 0, xmax = 3, ymin = 0, ymax = 2, crs = "EPSG:4326")
  terra::values(template) <- c(1, NA_real_, NA_real_, 2, NA_real_, 3)
  cell_ids <- c(1L, 4L, 6L)
  eta <- c(-2, 0.25, 1.5)
  surfaces <- structural_tier2_raster_pair(template, cell_ids, eta)
  eta_path <- joint_inla_rasterize_write(surfaces$tier2_eta, file.path(root, "tier2_eta_structural_y2024_w01.tif"))
  intensity_path <- joint_inla_rasterize_write(surfaces$tier2_intensity, file.path(root, "tier2_intensity_structural_y2024_w01.tif"))
  eta_values <- terra::values(terra::rast(eta_path), mat = FALSE)
  intensity_values <- terra::values(terra::rast(intensity_path), mat = FALSE)
  testthat::expect_equal(eta_values[cell_ids], eta, tolerance = 1e-12)
  testthat::expect_true(all(is.na(eta_values[-cell_ids])))
  roundtrip <- joint_inla_rasterize_roundtrip_metrics(
    exp(eta), intensity_values[cell_ids], tolerance = c(rmse = 1e-12, maximum = 1e-10)
  )
  testthat::expect_true(all(roundtrip$pass))
  testthat::expect_error(structural_tier2_raster_pair(template, cell_ids, c(-2, NA_real_, 1.5)), "ETA must be finite")
})

testthat::test_that("temperature mask retains threshold and preserves outside-support NA", {
  result <- structural_apply_temperature_mask(c(1, 2, NA, 4), c(14.4, 14.5, 14.5, NA), 14.5)
  testthat::expect_equal(result, c(0, 2, NA, NA))
  testthat::expect_error(structural_apply_temperature_mask(1, 1, NULL), "finite temperature threshold")
})

testthat::test_that("same-week paired RPI threshold uses finite paired predictions", {
  result <- structural_paired_quantiles(c(0, 1, 2, NA, 4), probabilities = c(.1, .5, .9))
  testthat::expect_equal(as.numeric(result), as.numeric(stats::quantile(c(0, 1, 2, 4), c(.1, .5, .9), names = FALSE, type = 7)))
  testthat::expect_error(structural_paired_quantiles(c(NA_real_, NaN)), "no finite")
})

testthat::test_that("same-week extraction pairs observations to their modeled week", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("lubridate")
  root <- file.path(tempdir(), paste0("structural-same-week-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  template <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2, crs = "EPSG:4326")
  terra::values(template) <- 1:4
  stack <- c(template, template + 10)
  observations <- data.frame(date = c("2024-01-03", "2024-03-01"), x = c(.5, .5), y = c(1.5, 1.5))
  result <- structural_same_week_extract(observations, stack, c("2024-W01", "2024-W02"))
  testthat::expect_true(result$matched[[1L]])
  testthat::expect_false(result$matched[[2L]])
  testthat::expect_equal(result$extracted_value[[1L]], 1)
})

testthat::test_that("temperature alignment accepts both historical and full-horizon week-group sizes", {
  make_grid <- function(n_groups) data.frame(
    epiyear = rep(2024L, n_groups), epiweek = seq_len(n_groups),
    cell_id = seq_len(n_groups), mintemp = rep(10, n_groups)
  )
  testthat::expect_true(structural_validate_temperature_alignment(make_grid(8), 8, 1)$pass)
  testthat::expect_true(structural_validate_temperature_alignment(make_grid(11), 11, 1)$pass)
  bad <- make_grid(11); bad$mintemp[[3L]] <- NA_real_
  testthat::expect_false(structural_validate_temperature_alignment(bad, 11, 1)$pass)
})


testthat::test_that("same-week extraction distinguishes extent, support, and unmatched weeks", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("lubridate")
  root <- file.path(tempdir(), paste0("structural-support-extract-", Sys.getpid()))
  dir.create(root, recursive = TRUE)
  template <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2, crs = "EPSG:4326")
  terra::values(template) <- c(0, NA_real_, 2, NA_real_)
  observations <- data.frame(
    date = c("2024-01-03", "2024-01-03", "2024-01-03", "2024-01-17"),
    x = c(.5, 1.5, 3, .5), y = c(1.5, 1.5, 3, 1.5)
  )
  result <- structural_same_week_extract(observations, template, "2024-W01")
  testthat::expect_true(result$matched[[1L]])
  testthat::expect_equal(result$extracted_value[[1L]], 0)
  testthat::expect_true(is.na(result$extracted_value[[2L]]))
  testthat::expect_true(is.na(result$extracted_value[[3L]]))
  testthat::expect_false(result$matched[[4L]])
  testthat::expect_true(is.na(result$extracted_value[[4L]]))
})

testthat::test_that("same-week extraction maps weeks by explicit layer order", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("lubridate")
  first_layer <- terra::rast(nrows = 1, ncols = 1, xmin = 0, xmax = 1, ymin = 0, ymax = 1, crs = "EPSG:4326")
  terra::values(first_layer) <- 20
  second_layer <- first_layer
  terra::values(second_layer) <- 10
  observations <- data.frame(date = c("2024-01-03", "2024-01-10"), x = c(.5, .5), y = c(.5, .5))
  result <- structural_same_week_extract(observations, c(first_layer, second_layer), c("2024-W02", "2024-W01"))
  testthat::expect_equal(result$week_key, c("2024-W01", "2024-W02"))
  testthat::expect_equal(result$extracted_value, c(10, 20))
})

testthat::test_that("same-week diagnostics persist before the no-finite-pair guard", {
  qa_dir <- file.path(tempdir(), paste0("same-week-persist-", Sys.getpid()))
  dir.create(qa_dir, recursive = TRUE)
  same_week <- data.frame(observation_index = 1:2, week_key = c("2024-W01", "2024-W02"),
                          matched = TRUE, extracted_value = c(NA_real_, NaN))
  metrics <- data.frame(total_observations = 2L, finite_predictions = 0L)
  testthat::expect_error(
    structural_persist_same_week_calibration(same_week, metrics, qa_dir),
    "no finite predictions"
  )
  extraction_path <- file.path(qa_dir, "same_week_masked_structural_extraction.csv")
  metrics_path <- file.path(qa_dir, "same_week_masked_structural_metrics.csv")
  quantiles_path <- file.path(qa_dir, "same_week_masked_quantiles.csv")
  testthat::expect_true(file.exists(extraction_path))
  testthat::expect_true(file.exists(metrics_path))
  testthat::expect_false(file.exists(quantiles_path))
  testthat::expect_equal(nrow(utils::read.csv(extraction_path)), 2L)
  testthat::expect_equal(utils::read.csv(metrics_path)$finite_predictions, 0L)
})

testthat::test_that("finite zero predictions remain eligible for same-week quantiles", {
  qa_dir <- file.path(tempdir(), paste0("same-week-zero-", Sys.getpid()))
  dir.create(qa_dir, recursive = TRUE)
  same_week <- data.frame(week_key = rep("2024-W01", 4), extracted_value = c(0, 1, 2, NA_real_))
  result <- structural_persist_same_week_calibration(
    same_week, data.frame(finite = 3L), qa_dir, probabilities = .10
  )
  testthat::expect_equal(result$paired_values, c(0, 1, 2))
  testthat::expect_equal(result$threshold, as.numeric(stats::quantile(c(0, 1, 2), .10, names = FALSE, type = 7)))
  testthat::expect_true(file.exists(result$paths$quantiles))
})

testthat::test_that("atomic diagnostic CSV writes refuse unintended overwrite", {
  qa_dir <- file.path(tempdir(), paste0("same-week-atomic-", Sys.getpid()))
  dir.create(qa_dir, recursive = TRUE)
  path <- file.path(qa_dir, "audit.csv")
  structural_write_csv_atomic(data.frame(value = 1), path)
  testthat::expect_error(structural_write_csv_atomic(data.frame(value = 2), path), "Refusing to overwrite")
  testthat::expect_equal(utils::read.csv(path)$value, 1)
  structural_write_csv_atomic(data.frame(value = 2), path, overwrite = TRUE)
  testthat::expect_equal(utils::read.csv(path)$value, 2)
})

testthat::test_that("paired quantile inputs reject invalid probabilities", {
  testthat::expect_error(structural_paired_quantiles(c(0, 1), probabilities = c(-.1, .5)), "between 0 and 1")
  testthat::expect_error(structural_paired_quantiles(c(0, 1), probabilities = c(.1, Inf)), "between 0 and 1")
})


testthat::test_that("same-week extraction transforms model coordinates into the raster CRS", {
  testthat::skip_if_not_installed("sf")
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("lubridate")
  target_crs <- "EPSG:5070"
  raster_crs <- "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs"
  source_point <- sf::st_as_sf(data.frame(lon = -75, lat = 20), coords = c("lon", "lat"), crs = "EPSG:4326")
  model_point <- sf::st_transform(source_point, target_crs)
  model_xy <- sf::st_coordinates(model_point)
  raster_point <- sf::st_transform(model_point, raster_crs)
  raster_xy <- sf::st_coordinates(raster_point)
  template <- terra::rast(
    nrows = 1, ncols = 1,
    xmin = raster_xy[1L, 1L] - 1, xmax = raster_xy[1L, 1L] + 1,
    ymin = raster_xy[1L, 2L] - 1, ymax = raster_xy[1L, 2L] + 1,
    crs = raster_crs
  )
  terra::values(template) <- 42
  observations <- data.frame(date = "2024-01-03", x = model_xy[1L, 1L], y = model_xy[1L, 2L])
  historical_untransformed <- structural_same_week_extract(observations, template, "2024-W01")
  transformed <- structural_transform_observations_to_raster_crs(observations, template, target_crs)
  corrected <- structural_same_week_extract(observations, template, "2024-W01", target_crs = target_crs)
  intersection <- structural_observation_intersection_audit(observations, template, template, target_crs = target_crs)
  testthat::expect_true(is.na(historical_untransformed$extracted_value[[1L]]))
  testthat::expect_equal(unname(transformed$x), unname(raster_xy[1L, 1L]), tolerance = 1e-6)
  testthat::expect_equal(unname(transformed$y), unname(raster_xy[1L, 2L]), tolerance = 1e-6)
  testthat::expect_equal(corrected$extracted_value[[1L]], 42)
  testthat::expect_equal(intersection$inside_extent, 1L)
  testthat::expect_equal(intersection$supported, 1L)
  testthat::expect_equal(intersection$finite_potential_extraction, 1L)
})


testthat::test_that("RPI threshold sensitivity transforms observations to the raster CRS", {
  testthat::skip_if_not_installed("sf")
  testthat::skip_if_not_installed("terra")
  target_crs <- "EPSG:5070"
  raster_crs <- "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs"
  source_point <- sf::st_as_sf(data.frame(lon = -75, lat = 20), coords = c("lon", "lat"), crs = "EPSG:4326")
  model_point <- sf::st_transform(source_point, target_crs)
  model_xy <- sf::st_coordinates(model_point)
  raster_point <- sf::st_transform(model_point, raster_crs)
  raster_xy <- sf::st_coordinates(raster_point)
  stack <- terra::rast(
    nrows = 1, ncols = 1, nlyrs = 2,
    xmin = raster_xy[1L, 1L] - 1, xmax = raster_xy[1L, 1L] + 1,
    ymin = raster_xy[1L, 2L] - 1, ymax = raster_xy[1L, 2L] + 1,
    crs = raster_crs
  )
  terra::values(stack) <- c(1, 1)
  observations <- data.frame(x = model_xy[1L, 1L], y = model_xy[1L, 2L])
  result <- structural_rpi_threshold_sensitivity(
    stack, observations, thresholds = 0, target_crs = target_crs
  )
  testthat::expect_equal(result$n_observations, 1L)
  testthat::expect_equal(result$median_rpi, 14 / 21)
  testthat::expect_equal(result$q95_rpi, 14 / 21)
})
