repo_root <- normalizePath(".", mustWork = TRUE)
if (!file.exists(file.path(repo_root, "R", "joint_inla_rasterize.R"))) repo_root <- normalizePath("..", mustWork = TRUE)
source(file.path(repo_root, "R", "joint_inla_rasterize.R"))
source(file.path(repo_root, "R", "preprocessing_temporal.R"))
source(file.path(repo_root, "R", "structural_surface_diagnostics.R"))
testthat::local_edition(3)

testthat::test_that("W44 alignment transforms template centers and preserves cell identity", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("sf")
  template <- terra::rast(nrows = 2, ncols = 2, xmin = -75.2, xmax = -74.8,
                          ymin = 19.8, ymax = 20.2, crs = "EPSG:4326")
  terra::values(template) <- 1:4
  target_crs <- "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs"
  ids <- 1:4
  source_xy <- terra::xyFromCell(template, ids)
  points <- sf::st_as_sf(data.frame(x = source_xy[, 1L], y = source_xy[, 2L]),
                         coords = c("x", "y"), crs = terra::crs(template, proj = TRUE))
  projected_xy <- sf::st_coordinates(sf::st_transform(points, target_crs))
  grid <- do.call(rbind, lapply(1:3, function(week) data.frame(
    epiyear = 2024L, epiweek = week, cell_id = ids,
    x = projected_xy[, 1L], y = projected_xy[, 2L], mintemp = c(15, 16, 18, 20),
    stringsAsFactors = FALSE
  )))
  keys <- sprintf("2024-W%02d", 1:3)

  valid <- structural_validate_temperature_structural_alignment(
    grid, template, keys, target_crs, expected_weeks = 3L, expected_cells = 4L
  )
  testthat::expect_true(valid$pass)
  testthat::expect_equal(valid$coordinate$summary$maximum_absolute_difference, 0, tolerance = 1e-7)
  testthat::expect_equal(valid$coordinate$summary$mismatched_cells, 0L)
  testthat::expect_equal(valid$coordinate$summary$transformation, "sf::st_transform")

  reordered <- grid
  reorder <- c(2L, 1L, 3L, 4L)
  reordered$x[1:4] <- projected_xy[reorder, 1L]
  reordered$y[1:4] <- projected_xy[reorder, 2L]
  testthat::expect_false(structural_validate_temperature_structural_alignment(
    reordered, template, keys, target_crs, 3L, 4L
  )$pass)

  w44_template <- terra::rast(
    nrows = 202, ncols = 293, xmin = -4361.41088177553, xmax = 2962.12966365311,
    ymin = -2202.99971555688, ymax = 2835.61878908363,
    crs = "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs"
  )
  w44_values <- rep(NA_real_, terra::ncell(w44_template))
  w44_values[[56547L]] <- 1
  terra::values(w44_template) <- w44_values
  w44_grid <- data.frame(
    epiyear = 2022L, epiweek = 1L, cell_id = 56547L,
    x = 5721697.03778178, y = -922779.896422185, mintemp = 20
  )
  w44 <- structural_validate_temperature_structural_alignment(
    w44_grid, w44_template, "2022-W01", "EPSG:5070", 1L, 1L
  )
  testthat::expect_true(w44$pass)
  testthat::expect_equal(w44$coordinate$summary$maximum_absolute_difference, 0, tolerance = 1e-7)
})

testthat::test_that("W44 alignment rejects changed raster geometry, CRS, coordinates, and support", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("sf")
  template <- terra::rast(nrows = 3, ncols = 4, xmin = -75.4, xmax = -74.6,
                          ymin = 19.7, ymax = 20.3, crs = "EPSG:4326")
  terra::values(template) <- 1:12
  target_crs <- "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs"
  ids <- 1:4
  xy <- terra::xyFromCell(template, ids)
  source <- sf::st_as_sf(data.frame(x = xy[, 1L], y = xy[, 2L]), coords = c("x", "y"),
                         crs = terra::crs(template, proj = TRUE))
  projected <- sf::st_coordinates(sf::st_transform(source, target_crs))
  grid <- do.call(rbind, lapply(1:2, function(week) data.frame(
    epiyear = 2024L, epiweek = week, cell_id = ids,
    x = projected[, 1L], y = projected[, 2L], mintemp = c(15, 16, 17, 18)
  )))
  keys <- c("2024-W01", "2024-W02")
  validate <- function(g = grid, t = template, k = keys, n = 4L, crs = target_crs) {
    structural_validate_temperature_structural_alignment(g, t, k, crs, length(k), n)
  }

  shifted_origin <- terra::rast(template); terra::ext(shifted_origin) <- terra::ext(-75.39, -74.59, 19.7, 20.3); terra::values(shifted_origin) <- 1:12
  changed_resolution <- terra::rast(template); terra::res(changed_resolution) <- terra::res(template) * 1.1; terra::values(changed_resolution) <- 1:12
  changed_extent <- terra::rast(template); terra::ext(changed_extent) <- terra::ext(-75.4, -74.5, 19.7, 20.3); terra::values(changed_extent) <- 1:12
  testthat::expect_false(validate(t = shifted_origin)$pass)
  testthat::expect_false(validate(t = changed_resolution)$pass)
  testthat::expect_false(validate(t = changed_extent)$pass)

  wrong_transform <- sf::st_coordinates(sf::st_transform(source, "EPSG:3857"))
  wrong_crs_grid <- grid
  wrong_crs_grid$x <- rep(wrong_transform[, 1L], 2L)
  wrong_crs_grid$y <- rep(wrong_transform[, 2L], 2L)
  testthat::expect_false(validate(g = wrong_crs_grid)$pass)
  testthat::expect_error(joint_inla_rasterize_coordinate_crosscheck(template, grid[1:4, c("cell_id", "x", "y")], "not a CRS"), "invalid crs|target CRS")

  no_crs <- terra::rast(template); terra::crs(no_crs) <- ""
  terra::values(no_crs) <- 1:12
  testthat::expect_error(joint_inla_rasterize_coordinate_crosscheck(no_crs, grid[1:4, c("cell_id", "x", "y")], target_crs), "source CRS is missing")
  nonfinite <- grid; nonfinite$x[[1L]] <- Inf
  testthat::expect_false(validate(g = nonfinite)$pass)
  testthat::expect_false(validate(n = 5L)$pass)
  duplicate <- rbind(grid, grid[1L, ])
  testthat::expect_false(validate(g = duplicate)$pass)
  testthat::expect_false(validate(k = rev(keys))$pass)

  unsupported <- terra::rast(template)
  unsupported_values <- rep(NA_real_, terra::ncell(unsupported))
  unsupported_values[ids] <- 1
  terra::values(unsupported) <- unsupported_values
  outside_support <- rbind(grid, transform(grid[1L, ], cell_id = 5L, x = 0, y = 0, mintemp = 18))
  testthat::expect_false(validate(g = outside_support, t = unsupported, n = 4L)$pass)
})

testthat::test_that("Stage 1 provenance resolves missing Stage 2 CRS and temperature exclusions remain unchanged", {
  testthat::skip_if_not_installed("terra")
  testthat::skip_if_not_installed("sf")
  target_crs <- "+proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs"
  stage1_path <- tempfile(fileext = ".rds")
  saveRDS(list(configuration = list(study = list(projected_crs = target_crs))), stage1_path)
  on.exit(unlink(stage1_path), add = TRUE)
  resolved <- joint_inla_rasterize_resolve_prediction_crs(
    list(provenance = list(source_model_inputs = stage1_path)), stage1_path
  )
  testthat::expect_equal(resolved$crs, target_crs)
  testthat::expect_equal(resolved$source, stage1_path)

  masked <- structural_apply_temperature_mask(c(2, 3, 4), c(15.9, 16, NA), 16.0)
  testthat::expect_equal(masked, c(0, 3, NA_real_))
})
