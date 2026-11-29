# W44 same-week RPI extraction diagnostic

## Scope and inputs

- Preserved failed run: /project/disease_ecology/nws-geostat-output/production_runs/20261129_202736_0fe1ec53 (read-only).
- Run ID: 20261129_202736_0fe1ec53; source-fit job 21355414; failed Post-fit job 21364123.
- Bounded read-only extraction audit: Slurm job 21364360; 1 CPU, 32 GiB requested, 15-minute limit; completed in 2:04 with 9,861,500 KiB peak RSS.
- Approved observation SHA-256: 784168081cc1d3206f3537b8731994cbfc34be15be7c515fe06710d4ea9bdaac.
- Registered Stage 2 SHA-256: 1a09657781f6989154d331a7467c6dbc28d7be8011991709d3259e94eac95fe0.
- Observation file: /project/disease_ecology/NWScrewworm/data/processed_data/case_detections/combined_clean_obs_2026-11-13.csv.
- Stage 2 artifact: /project/disease_ecology/nws-geostat-output/production_runs/model_registry/ORIGINAL_W44_2026_PRODUCTION/stage2/joint_model_inputs.rds.
- Structural and masked weekly raster counts: 252 each.
- Modeled week range: 2022-W01 through 2026-W44.
- Historical untransformed helper failure reproduction: YES; no finite masked same-week predictions.
- Root-cause classification: RASTER_EXTRACTION_IMPLEMENTATION_DEFECT; the production helper received EPSG:5070 model coordinates while preserved rasters use a distinct Albers CRS in kilometers.
- Corrected helper finite masked pairs after explicit Stage 2-to-raster CRS transformation: 154926.

## Temporal matching

- Observation date range: 2022-02-10 through 2026-11-13.
- Epiweek keys use production lubridate isoyear(date), isoweek(date), and preprocessing_epiweek_label().
- Raster keys are unique and in filename sort order: TRUE.
- Raster keys match the full contiguous ISO-week sequence: TRUE.
- Observations matching a raster week: 163799 of 164767; inside modeled horizon: 163799.
- Observations beyond the modeled endpoint: 968.

## CRS and spatial support

- Source CRS: EPSG:4326; Stage 2 target CRS: EPSG:5070; raster CRS input: +proj=aea +lat_0=20 +lon_0=-75 +lat_1=10 +lat_2=30 +x_0=0 +y_0=0 +datum=WGS84 +units=km +no_defs; target CRS linear unit: metre.
- Stage 2 spatial_support linear_unit_to_m: 1.
- Stage 2 prediction-grid x range: -2334971.9679 to 5721697.03778; y range: -2180645.44856 to 2221731.38361.
- Stage 2-to-raster CRS and transformed-cell alignment validator: TRUE; transformed cell-coordinate alignment predicate: TRUE.
- Original longitude range: -111.812103 to -77.403; latitude range: 7.2174 to 33.847694.
- Transformed x range: -1530524.88243 to 2238789.20056; y range: -1504704.43936 to 1274530.87062.
- Raster extent xmin,xmax,ymin,ymax: -4361.41088178,  2962.12966365, -2202.99971556,  2835.61878908.
- Stage 2 target-CRS coordinates inside raster extent: 0; after transform to raster CRS: 164767; finite template support: 155863.
- Transformed-to-raster x range: -3541.75592166 to -266.725227022; y range: -1414.75732807 to 1853.8069673.
- The correction uses sf::st_transform from the Stage 2 target CRS to the preserved raster CRS. It does not change raster values or calibration rules.
- Coordinates are transformed with the preserved raster CRS definition; no manual 1000-fold coordinate scaling is applied.
- Observation intersection template: first preserved structural weekly raster; actual same-week finite structural extraction is separately counted.

## Extraction behavior

- Historical untransformed helper finite structural predictions: 0; finite masked predictions: 0.
- Corrected CRS-aware helper finite structural predictions: 154926; finite masked predictions: 154926; masked zeros: 20921; positive values: 134005.
- Matched NA extractions: historical 163799; corrected 8873.
- Extraction return structure: data.frame class=data.frame; columns=ID,layer; ncol=2.
- Sample return structures: data frame [data.frame class=data.frame; columns=ID,layer; ncol=2]; numeric matrix [class=data.frame; columns=layer; ncol=1]; SpatVector [class=data.frame; columns=ID,layer; ncol=2].
- Sample data-frame values equal numeric-matrix extraction: TRUE; equal SpatVector extraction: TRUE.
- Corrected diagnostic-only type-7 quantile 0.10: computable as 0; not a production threshold or acceptance artifact.

## Aggregate extraction and exclusion counts

- total_observations: 164767
- valid_observation_coordinates: 164767
- within_modeled_temporal_horizon: 163799
- matching_raster_week: 163799
- historical_inside_raster_extent: 0
- historical_intersecting_supported_cells: 0
- historical_finite_structural_predictions: 0
- historical_finite_masked_predictions: 0
- historical_zero_masked_predictions: 0
- historical_positive_masked_predictions: 0
- historical_na_extracted_values: 164767
- historical_matched_rows_with_na_extraction: 163799
- historical_outside_spatial_support: 164767
- historical_finite_structural_but_masked_na: 0
- corrected_inside_raster_extent: 164767
- corrected_intersecting_supported_cells: 155863
- corrected_finite_structural_predictions: 154926
- corrected_finite_masked_predictions: 154926
- corrected_zero_masked_predictions: 20921
- corrected_positive_masked_predictions: 134005
- corrected_na_extracted_values: 9841
- corrected_matched_rows_with_na_extraction: 8873
- corrected_outside_spatial_support: 8904
- corrected_finite_structural_but_masked_na: 0
- outside_temporal_support: 968

The complete aggregate and epiweek counts with within-group proportions are in w44_rpi_extraction_audit.csv. Temperature masking remains 16.0 C; zero values are finite. No raster or historical run output was changed.
