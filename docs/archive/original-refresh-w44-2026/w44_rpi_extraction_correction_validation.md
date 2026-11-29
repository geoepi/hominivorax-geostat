# W44 RPI extraction correction validation

Date: 2026-11-29

## Root cause and correction

The third adopted W44 Post-fit run (20261129_202736_0fe1ec53; job 21364123) failed because same-week observation extraction passed coordinates in the Stage 2 target CRS (EPSG:5070, metres) directly to preserved rasters in the custom Albers CRS (kilometres). Temporal matching and raster layer selection were correct. The historical helper reproduced zero finite values; after transforming observations from the Stage 2 CRS into each raster stack CRS with sf::st_transform(), the preserved rasters yielded 154,926 finite same-week predictions.

The implementation now transforms observation coordinates before same-week extraction, support intersection, threshold-sensitivity sampling, and the related full-stack threshold audit. The threshold sensitivity plot uses transformed coordinates too. The no-finite-prediction guard remains. Same-week extraction and metrics are atomically written before quantile validation, so a failed calibration retains its diagnostics without becoming a successful stage. The observation/raster coordinate extraction return columns were checked using a data frame, a numeric matrix, and a SpatVector; values agreed.

No raster, model artifact, temperature mask, model setting, or historical run file was changed. The 16.0 C mask, same-week rule, type-7 0.10 quantile, strict value > threshold RPI rule, 21-day generation interval, seven-day layers, and original model specification remain unchanged.

## Preserved W44 artifact validation

The bounded audit read the preserved run 20261129_202736_0fe1ec53, its 252 structural and 252 temperature-masked weekly rasters, the registered Stage 2 artifact, and the approved observation file. The observation checksum matched 784168081cc1d3206f3537b8731994cbfc34be15be7c515fe06710d4ea9bdaac; the Stage 2 checksum was 1a09657781f6989154d331a7467c6dbc28d7be8011991709d3259e94eac95fe0.

- 164,767 observations had valid longitude/latitude coordinates; 163,799 matched a modeled ISO week and 968 were after the W44 endpoint.
- Before correction: 0 observations were inside the raster extent, 0 intersected finite template support, and 0 yielded finite structural or masked values.
- After CRS transformation: 164,767 were inside the raster extent; 155,863 intersected finite support in the reference structural raster; 154,926 had finite same-week structural and masked predictions.
- Corrected same-week values included 20,921 finite zeros and 134,005 positive values. There were 8,873 matched observations without a finite extraction; the other 968 missing values were outside the modeled temporal endpoint.
- The diagnostic-only type-7 0.10 quantile was computable and equaled 0. This is not a production threshold or acceptance artifact.

The complete aggregate and epiweek counts and proportions are in w44_rpi_extraction_audit.csv. No RPI production raster was generated.

## Validation

- Focused canonical-runner tests: 3 executed, 1 PASS, 2 WARN, 0 FAIL; 35 unrelated files skipped. The two changed suites and existing W44 CRS alignment suite all exited 0.
- Full canonical HGE suite: 38 scripts executed, 22 PASS, 16 WARN, 0 FAIL; process exit 0. The warning classification includes the Atlas RTC timezone notice, existing INLA deprecations, the installed GEOS compile/runtime mismatch, and expected negative-path diagnostics. No changed test failed.
- Runtime: R 4.4.3, INLA 25.9.19, sf 1.0.21, terra 1.7.78, units 0.8.7; GEOS 3.12.1, GDAL 3.8.5, PROJ 9.2.1.
- Full-suite logs: run-32d56360f20179/; focused logs: run-32d2a47db0f488/; both remain under this W44 documentation directory.
- Bounded audit job 21364360 used 1 CPU and 32 GiB requested memory with a 15-minute limit; it completed in 2:04 with 9,861,500 KiB peak RSS.

This validates the extraction correction against the preserved W44 files. It does not qualify a complete Post-fit execution, accept products, or authorize a further Post-fit job.
