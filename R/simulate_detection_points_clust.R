
library(spatstat)

#' Simulate spatially distributed detection points
#'
#' @description
#' Simulates weekly detection locations from raster-derived spatial
#' probability surfaces. Cluster centers are sampled from the
#' underlying probability surface, and clustered detections are
#' distributed around centers using a raster-weighted Gaussian kernel.
#'
#' @param raster_stack Raster stack containing weekly probability
#'   surfaces with layer names containing yYYYY_wWW.
#' @param obs_df Data frame containing year, week, and count columns.
#' @param rseed Integer base random seed.
#' @param cluster_fraction Numeric between 0 and 1. Proportion of
#'   weekly detections allocated to spatial clusters.
#' @param cluster_size Integer. Target number of detections per
#'   cluster. Actual cluster sizes may vary with weekly counts.
#' @param cluster_sigma Numeric. Standard deviation of the Gaussian
#'   clustering kernel, expressed in raster coordinate units.
#' @param raster_power Numeric. Exponent applied to raster values
#'   before calculating spatial sampling probabilities.
#'
#' @return Data frame containing x, y, year, and week columns.
#'   Returns NULL if no detection points are generated.
#'
#' @details
#' Setting cluster_fraction = 0 disables explicit spatial clustering.
#' Cluster centers are independently generated for each observation
#' row. Cluster centers themselves are not returned as detections.
#' Projected metric coordinates are recommended.
#'
simulate_detection_points_clust <- function(
    raster_stack,
    obs_df,
    rseed = 1976,
    cluster_fraction = 0.6,
    cluster_size = 8,
    cluster_sigma = 1000,
    raster_power = 1.5
) {
  
  stopifnot(
    all(c("year", "week", "count") %in% names(obs_df)),
    length(rseed) == 1L,
    is.finite(rseed),
    rseed == floor(rseed),
    length(cluster_fraction) == 1L,
    is.finite(cluster_fraction),
    cluster_fraction >= 0,
    cluster_fraction <= 1,
    length(cluster_size) == 1L,
    is.finite(cluster_size),
    cluster_size >= 2,
    cluster_size == floor(cluster_size),
    length(cluster_sigma) == 1L,
    is.finite(cluster_sigma),
    cluster_sigma > 0,
    length(raster_power) == 1L,
    is.finite(raster_power),
    raster_power > 0
  )
  
  all_points_list <- list()
  stk_names <- names(raster_stack)
  list_idx <- 1L
  
  for (i in seq_len(nrow(obs_df))) {
    
    num_points <- obs_df$count[i]
    
    if (is.na(num_points) || num_points <= 0) {
      next
    }
    
    if (!is.finite(num_points) ||
        num_points != floor(num_points)) {
      stop("Detection counts must be finite integers.")
    }
    
    target_year <- obs_df$year[i]
    target_week <- obs_df$week[i]
    
    if (!is.finite(target_year) ||
        target_year != floor(target_year) ||
        !is.finite(target_week) ||
        target_week != floor(target_week) ||
        target_week < 1 ||
        target_week > 53) {
      stop("Invalid year or week in obs_df.")
    }
    
    target_pattern <- sprintf(
      "y%d_w%02d",
      target_year,
      target_week
    )
    
    match_idx <- grep(target_pattern, stk_names)
    
    if (length(match_idx) == 0L) {
      warning(paste("No raster found for", target_pattern))
      next
    }
    
    if (length(match_idx) > 1L) {
      warning(paste(
        "Multiple rasters found for",
        target_pattern,
        "- using first match."
      ))
    }
    
    lyr <- raster_stack[[match_idx[1L]]]
    
    r_df <- as.data.frame(
      lyr,
      xy = TRUE,
      na.rm = TRUE
    )
    
    if (nrow(r_df) == 0L) {
      next
    }
    
    r_df <- r_df[
      is.finite(r_df[[3L]]) & r_df[[3L]] >= 0,
      ,
      drop = FALSE
    ]
    
    if (nrow(r_df) == 0L) {
      next
    }
    
    max_weight <- max(r_df[[3L]])
    
    if (max_weight <= 0) {
      next
    }
    
    r_df[[3L]] <- (
      r_df[[3L]] / max_weight
    )^raster_power
    
    names(r_df)[1:3] <- c("x", "y", "weight")
    
    # raster weights to a spatstat pixel image
    prob_im <- spatstat.geom::as.im(r_df)
    
    weekly_seed <- as.integer(
      (
        as.double(rseed) +
          as.double(target_year) * 100 +
          as.double(target_week)
      ) %% .Machine$integer.max
    )
    
    set.seed(weekly_seed)
    
    n_clustered <- as.integer(
      round(num_points * cluster_fraction)
    )
    
    if (n_clustered < 2L) {
      n_clustered <- 0L
    }
    
    n_independent <- num_points - n_clustered
    
    point_groups <- list()
    group_idx <- 1L
    
    if (n_independent > 0L) {
      
      independent_ppp <- spatstat.random::rpoint(
        n = n_independent,
        f = prob_im
      )
      
      point_groups[[group_idx]] <- data.frame(
        x = independent_ppp$x,
        y = independent_ppp$y
      )
      
      group_idx <- group_idx + 1L
    }
    
    if (n_clustered > 0L) {
      
      n_centers <- max(
        1L,
        min(
          ceiling(n_clustered / cluster_size),
          floor(n_clustered / 2L)
        )
      )
      
      centers_ppp <- spatstat.random::rpoint(
        n = n_centers,
        f = prob_im
      )
      
      membership <- rep(
        seq_len(n_centers),
        length.out = n_clustered
      )
      
      membership <- membership[
        sample.int(length(membership))
      ]
      
      cluster_counts <- tabulate(
        membership,
        nbins = n_centers
      )
      
      valid_pixels <- which(
        is.finite(prob_im$v) & prob_im$v > 0
      )
      
      log_weights <- log(prob_im$v[valid_pixels])
      
      for (j in seq_len(n_centers)) {
        
        center_x <- centers_ppp$x[j]
        center_y <- centers_ppp$y[j]
        
        distance_squared <- outer(
          (prob_im$yrow - center_y)^2,
          (prob_im$xcol - center_x)^2,
          "+"
        )
        
        local_log_weights <- log_weights -
          distance_squared[valid_pixels] /
          (2 * cluster_sigma^2)
        
        # normalize relative to the largest log weight
        local_weights <- exp(
          local_log_weights - max(local_log_weights)
        )
        
        local_im <- prob_im
        
        local_im$v[!is.na(local_im$v)] <- 0
        
        local_im$v[valid_pixels] <- local_weights
        
         cluster_ppp <- spatstat.random::rpoint(
          n = cluster_counts[j],
          f = local_im
        )
        
        point_groups[[group_idx]] <- data.frame(
          x = cluster_ppp$x,
          y = cluster_ppp$y
        )
        
        group_idx <- group_idx + 1L
      }
    }
    
    week_df <- do.call(rbind, point_groups)
    
    if (nrow(week_df) != num_points) {
      stop(paste(
        "Simulated detection count does not match",
        "observed count for",
        target_pattern
      ))
    }
    
    week_df <- week_df[
      sample.int(nrow(week_df)),
      ,
      drop = FALSE
    ]
    
    week_df$year <- target_year
    week_df$week <- target_week
    
    rownames(week_df) <- NULL
    
    all_points_list[[list_idx]] <- week_df
    
    list_idx <- list_idx + 1L
  }
  

  if (length(all_points_list) == 0L) {
    return(NULL)
  }
  
  final_df <- do.call(rbind, all_points_list)
  
  rownames(final_df) <- NULL
  
  return(final_df)
}
