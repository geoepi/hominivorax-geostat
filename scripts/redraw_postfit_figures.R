#!/usr/bin/env Rscript

# Draw the four report figures from an existing reporting directory.
script_path <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[[1L]])
repo_root <- normalizePath(file.path(dirname(script_path), ".."), mustWork = TRUE)
source(file.path(repo_root, "R", "postfit_reporting.R"))

main <- function(args) {
  if (length(args) != 2L || any(args %in% c("-h", "--help"))) {
    cat("Usage: Rscript scripts/redraw_postfit_figures.R REPORTING_DIR NEW_OUTPUT_DIR\n")
    if (!any(args %in% c("-h", "--help"))) quit(status = 2L)
    return(invisible(NULL))
  }
  reporting <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
  output_parent <- normalizePath(dirname(args[[2L]]), winslash = "/", mustWork = TRUE)
  output <- file.path(output_parent, basename(args[[2L]]))
  if (file.exists(output) || startsWith(output, paste0(reporting, "/"))) {
    stop("The output must be a new directory outside the source reporting directory.")
  }

  read_object <- function(name) readRDS(file.path(reporting, "objects", paste0(name, ".rds")))
  read_table <- function(name) {
    utils::read.csv(file.path(reporting, "metadata", paste0(name, ".csv")), stringsAsFactors = FALSE)
  }
  cattle <- read_object("cattle_effect")
  cattle_provenance <- read_table("cattle_effect_provenance")
  cattle_units <- cattle_provenance$value[cattle_provenance$field == "cattle_density_units"]
  temporal <- read_object("temporal_effects")
  map_values <- read_object("selected_map_values")
  selected <- read_table("selected_structural_masked_weeks")
  manifest <- read_table(paste0("manifest_", basename(reporting)))
  threshold <- unique(manifest$temperature_threshold_celsius[
    manifest$logical_product_name == "structural_potential_abundance_temp_masked"
  ])
  if (length(threshold) != 1L || !is.finite(threshold)) stop("The source manifest must record one finite mask threshold.")

  staging <- tempfile(pattern = ".figures-", tmpdir = output_parent)
  if (!dir.create(staging)) stop("Could not create the figure staging directory.")
  on.exit(unlink(staging, recursive = TRUE), add = TRUE)
  paths <- list(figures = staging)
  postfit_reporting_save_plot(postfit_reporting_plot_cattle(cattle, cattle_units), "cattle_effect", paths,
                              width = 8, height = 5, save_object = FALSE)
  postfit_reporting_save_plot(postfit_reporting_plot_temporal(temporal), "temporal_effects", paths,
                              width = 10, height = 8, save_object = FALSE)
  postfit_reporting_save_plot(postfit_reporting_plot_selected_maps(map_values), "selected_week_maps", paths,
                              width = 12, height = 10, save_object = FALSE)
  postfit_reporting_write_structural_masked_figure(
    selected$structural_potential_abundance_path,
    selected$structural_potential_abundance_temp_masked_path,
    selected$week,
    file.path(staging, "selected_structural_vs_masked_potential.png"),
    file.path(staging, "selected_structural_vs_masked_potential.pdf"),
    temperature_threshold_c = threshold
  )
  if (file.exists(output) || !file.rename(staging, output)) stop("Could not publish the new figure directory.")
  cat(list.files(output, full.names = TRUE), sep = "\n")
}

main(commandArgs(trailingOnly = TRUE))
