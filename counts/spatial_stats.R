# R/02_spatial_stats.R
library(sf)
library(spdep)
library(dplyr)

eval_spatial_skew <- function(sf_obj, var_name) {
  # Queen contiguity; if islands/disconnected polygons exist (e.g., Semau/coastal/islands),
  # switch to k-nearest neighbors (knearneigh + knn2nb)
  coords <- st_coordinates(st_centroid(st_make_valid(sf_obj)))
  knn_nb <- knn2nb(knearneigh(coords, k = 4))
  lw <- nb2listw(knn_nb, style = "W")

  x <- sf_obj[[var_name]]
  x[is.na(x)] <- 0

  g_moran <- moran.test(x, lw, zero.policy = TRUE)
  lisa <- localmoran(x, lw, zero.policy = TRUE)

  x_std <- as.numeric(scale(x))
  lag_std <- lag.listw(lw, x_std, zero.policy = TRUE)

  sf_obj |>
    mutate(
      moran_i_local = lisa[, "Ii"],
      moran_p_local = lisa[, "Pr(z != E(Ii))"],
      lisa_type = case_when(
        moran_p_local <= 0.05 & x_std > 0 & lag_std > 0 ~ "High-High (Skewed Hotspot)",
        moran_p_local <= 0.05 & x_std < 0 & lag_std < 0 ~ "Low-Low (Coldspot)",
        moran_p_local <= 0.05 & x_std > 0 & lag_std < 0 ~ "High-Low Outlier",
        moran_p_local <= 0.05 & x_std < 0 & lag_std > 0 ~ "Low-High Outlier",
        TRUE ~ "Not Significant (p > 0.05)"
      ),
      global_moran_I = unname(g_moran$estimate["Moran I statistic"]),
      global_moran_p = g_moran$p.value
    )
}