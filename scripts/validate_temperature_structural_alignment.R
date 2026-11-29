# Read-only validation for the Stage 2 / structural-raster alignment contract.
# This entry point does not create products or run masking, RPI, or reporting.

script_arg <- commandArgs(trailingOnly = FALSE)[grep("^--file=", commandArgs(trailingOnly = FALSE))][1L]
repo_root <- normalizePath(file.path(dirname(sub("^--file=", "", script_arg)), ".."), mustWork = TRUE)
source(file.path(repo_root, "R", "joint_inla_rasterize.R"), local = .GlobalEnv)
source(file.path(repo_root, "R", "structural_surface_diagnostics.R"), local = .GlobalEnv)

parse_args <- function(args) {
  values <- list()
  i <- 1L
  while (i <= length(args)) {
    key <- args[[i]]
    if (key %in% c("--help", "-h")) {
      cat(paste(
        "Usage: Rscript scripts/validate_temperature_structural_alignment.R",
        "--stage2 PATH --structural-root PATH --expected-weeks N --expected-cells N\n",
        "Read-only CRS-aware alignment check; no products are generated.\n"
      ))
      quit(save = "no", status = 0L)
    }
    if (!grepl("^--", key) || i == length(args) || grepl("^--", args[[i + 1L]])) {
      stop("Each option requires a value: ", key, call. = FALSE)
    }
    name <- sub("^--", "", key)
    if (!name %in% c("stage2", "structural-root", "expected-weeks", "expected-cells")) {
      stop("Unknown option: ", key, call. = FALSE)
    }
    values[[name]] <- args[[i + 1L]]
    i <- i + 2L
  }
  required <- c("stage2", "structural-root", "expected-weeks", "expected-cells")
  missing <- required[vapply(required, function(name) is.null(values[[name]]) || !nzchar(values[[name]]), logical(1L))]
  if (length(missing)) stop("Supply explicit arguments: ", paste(paste0("--", missing), collapse = ", "), call. = FALSE)
  values
}

args <- parse_args(commandArgs(trailingOnly = TRUE))
stage2_path <- normalizePath(args[["stage2"]], mustWork = TRUE)
structural_root <- normalizePath(args[["structural-root"]], mustWork = TRUE)
expected_weeks <- as.integer(args[["expected-weeks"]])
expected_cells <- as.integer(args[["expected-cells"]])
if (length(expected_weeks) != 1L || is.na(expected_weeks) || expected_weeks < 1L ||
    length(expected_cells) != 1L || is.na(expected_cells) || expected_cells < 1L) {
  stop("Expected week and supported-cell counts must be positive integers.", call. = FALSE)
}

structural_files <- sort(list.files(
  file.path(structural_root, "structural_potential_abundance"),
  pattern = "^structural_potential_abundance_y[0-9]{4}_w[0-9]{2}\\.tif$", full.names = TRUE
))
if (length(structural_files) != expected_weeks) {
  stop("Structural raster count mismatch: expected ", expected_weeks, ", found ", length(structural_files), call. = FALSE)
}
week_keys <- sub("^structural_potential_abundance_y([0-9]{4})_w([0-9]{2})\\.tif$", "\\1-W\\2", basename(structural_files))
if (anyDuplicated(week_keys)) stop("Structural raster week keys are duplicated.", call. = FALSE)

template_path <- structural_files[[1L]]
template <- terra::rast(template_path)
geometry_matches <- vapply(structural_files, function(path) {
  joint_inla_rasterize_geometry_equal(terra::rast(path), template)
}, logical(1L))
stage2 <- readRDS(stage2_path)
if (!is.data.frame(stage2$prediction_grid)) stop("Stage 2 artifact does not contain prediction_grid.", call. = FALSE)
grid <- stage2$prediction_grid
target_crs_info <- tryCatch(
  joint_inla_rasterize_resolve_prediction_crs(stage2, stage2_path = stage2_path, repo_root = repo_root),
  error = function(e) stop("Prediction CRS provenance failed: ", conditionMessage(e), call. = FALSE)
)
alignment <- structural_validate_temperature_structural_alignment(
  grid, template, week_keys, target_crs_info$crs,
  expected_weeks = expected_weeks, expected_cells = expected_cells, tolerance = 1e-7
)

coordinate <- if (is.null(alignment$coordinate) || inherits(alignment$coordinate, "error")) NULL else alignment$coordinate$summary
cat("CRS_AWARE_TEMPERATURE_STRUCTURAL_ALIGNMENT\n")
cat("R_version=", R.version.string, "\n", sep = "")
inla_version <- if (requireNamespace("INLA", quietly = TRUE)) as.character(utils::packageVersion("INLA")) else "unavailable"
cat("INLA_version=", inla_version, "\n", sep = "")
cat("stage2_path=", stage2_path, "\n", sep = "")
cat("structural_template_path=", template_path, "\n", sep = "")
cat("crs_provenance=", target_crs_info$source, "\n", sep = "")
cat("source_crs=", alignment$source_crs, "\n", sep = "")
cat("target_crs=", alignment$target_crs, "\n", sep = "")
cat("transformation=", alignment$transformation, "\n", sep = "")
cat("compared_cell_count=", alignment$cells, "\n", sep = "")
cat("expected_cell_count=", alignment$expected_cells, "\n", sep = "")
cat("structural_raster_count=", length(structural_files), "\n", sep = "")
cat("structural_geometry_matches=", sum(geometry_matches), "\n", sep = "")
cat("tolerance=", alignment$tolerance, "\n", sep = "")
if (!is.null(coordinate)) {
  cat("mismatched_cell_count=", coordinate$mismatched_cells[[1L]], "\n", sep = "")
  cat("maximum_absolute_coordinate_difference=", coordinate$maximum_absolute_difference[[1L]], "\n", sep = "")
  cat("first_mismatching_cell_ids=", coordinate$first_mismatching_cell_ids[[1L]], "\n", sep = "")
} else {
  cat("mismatched_cell_count=NA\nmaximum_absolute_coordinate_difference=NA\nfirst_mismatching_cell_ids=\n")
}
for (name in names(alignment$predicates)) {
  cat("predicate.", name, "=", if (isTRUE(alignment$predicates[[name]])) "PASS" else "FAIL", "\n", sep = "")
}
cat("predicate.structural_raster_geometry=", if (all(geometry_matches)) "PASS" else "FAIL", "\n", sep = "")
if (!isTRUE(alignment$pass) || !all(geometry_matches)) {
  failed <- c(alignment$failed_predicates, if (!all(geometry_matches)) "structural_raster_geometry")
  stop("CRS-aware alignment failed; failing_predicate(s)=", paste(unique(failed), collapse = ","), call. = FALSE)
}
cat("alignment_status=PASS\n")
