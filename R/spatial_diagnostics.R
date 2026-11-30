# Spatial analysis helpers. Project data are supplied explicitly; no source files are loaded here.

build_spatial_weights <- function(geographies, method = c("queen", "rook", "distance", "knn"),
                                  k = NULL, distance_threshold = NULL, row_standardize = TRUE,
                                  snap = NULL) {
  if (!requireNamespace("sf", quietly = TRUE) || !requireNamespace("spdep", quietly = TRUE)) stop("sf and spdep are required")
  method <- match.arg(method)
  if (!inherits(geographies, "sf") || nrow(geographies) < 3L) stop("Provide at least three polygon/point observations")
  if (any(sf::st_is_empty(geographies)) || any(!sf::st_is_valid(geographies))) stop("Spatial units must have nonempty valid geometry")
  if (method %in% c("queen", "rook")) {
    if (!all(sf::st_geometry_type(geographies) %in% c("POLYGON", "MULTIPOLYGON"))) stop("Contiguity weights require polygons")
    nb <- spdep::poly2nb(geographies, queen = method == "queen", snap = snap)
    weights_description <- paste0(if (method == "queen") "Queen" else "Rook", " contiguity")
  } else {
    if (sf::st_is_longlat(geographies)) stop("Distance and kNN weights require an explicitly projected CRS")
    pts <- if (all(sf::st_geometry_type(geographies) %in% c("POLYGON", "MULTIPOLYGON"))) suppressWarnings(sf::st_centroid(geographies)) else geographies
    coords <- sf::st_coordinates(pts)
    if (method == "knn") {
      if (length(k) != 1L || is.na(k) || k < 1 || k >= nrow(geographies) || k != floor(k)) stop("k must be an integer from 1 to n-1")
      nb <- spdep::knn2nb(spdep::knearneigh(coords, k = as.integer(k)), sym = TRUE)
      weights_description <- paste0("Symmetrized ", k, "-nearest neighbours")
    } else {
      if (length(distance_threshold) != 1L || !is.finite(distance_threshold) || distance_threshold <= 0) stop("Set a positive distance_threshold in CRS units")
      nb <- spdep::dnearneigh(coords, d1 = 0, d2 = distance_threshold, row.names = row.names(geographies), longlat = FALSE)
      weights_description <- paste0("Distance band 0–", distance_threshold, " CRS units")
    }
  }
  listw <- spdep::nb2listw(nb, style = if (row_standardize) "W" else "B", zero.policy = TRUE)
  components <- spdep::n.comp.nb(nb)$nc
  degree <- spdep::card(nb)
  list(nb = nb, listw = listw, description = weights_description, n = length(nb),
       components = components, islands = sum(degree == 0L), minimum_neighbours = min(degree),
       maximum_neighbours = max(degree), row_standardized = row_standardize)
}

with_spatial_seed <- function(seed, expr) {
  if (length(seed) != 1L || is.na(seed) || seed < 0 || seed != as.integer(seed)) stop("seed must be a non-negative integer")
  has <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (has) old <- get(".Random.seed", envir = .GlobalEnv)
  on.exit(if (has) assign(".Random.seed", old, envir = .GlobalEnv) else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) rm(".Random.seed", envir = .GlobalEnv), add = TRUE)
  set.seed(as.integer(seed)); eval(substitute(expr), parent.frame())
}

global_moran_diagnostic <- function(x, weights, nsim = 999L, seed = 1L, alpha = .05) {
  if (!requireNamespace("spdep", quietly = TRUE)) stop("spdep is required")
  if (length(x) != weights$n || any(!is.finite(x))) stop("Indicator must be complete, finite, and align with spatial weights")
  if (length(x) < 8L) stop("At least eight valid spatial units are required for this diagnostic")
  if (stats::sd(x) == 0) stop("Indicator has zero variance")
  if (weights$islands > 0L) stop("Weights contain islands; resolve or document them before Moran's I")
  if (length(nsim) != 1L || nsim < 99 || nsim != floor(nsim)) stop("Use at least 99 permutations")
  analytic <- spdep::moran.test(x, weights$listw, randomisation = TRUE, zero.policy = FALSE)
  perm <- with_spatial_seed(seed, spdep::moran.mc(x, weights$listw, nsim = as.integer(nsim),
    zero.policy = FALSE, alternative = "two.sided"))
  est <- analytic$estimate
  I <- unname(est[["Moran I statistic"]]); expected <- unname(est[["Expectation"]]); variance <- unname(est[["Variance"]])
  z <- unname(analytic$statistic)
  p_perm <- perm$p.value
  interpretation <- if (p_perm < alpha && I > expected) "positive spatial autocorrelation" else
    if (p_perm < alpha && I < expected) "negative spatial autocorrelation" else "no statistically significant spatial autocorrelation"
  data.frame(n = length(x), moran_i = I, expected_i = expected, variance_i = variance, z_score = z,
    analytic_p = analytic$p.value, permutation_p = p_perm, permutations = as.integer(nsim), seed = as.integer(seed),
    weights = weights$description, components = weights$components, islands = weights$islands,
    neighbours_min = weights$minimum_neighbours, neighbours_max = weights$maximum_neighbours,
    interpretation = interpretation, alpha = alpha, stringsAsFactors = FALSE)
}

local_moran_diagnostic <- function(x, weights, ids = seq_along(x), nsim = 999L, seed = 1L, alpha = .05,
                                   adjust_method = "BH") {
  if (!requireNamespace("spdep", quietly = TRUE)) stop("spdep is required")
  if (length(x) != weights$n || length(ids) != length(x) || any(!is.finite(x))) stop("Indicator/IDs must be complete and align with spatial weights")
  if (length(x) < 8L || stats::sd(x) == 0 || weights$islands > 0L) stop("LISA prerequisites fail: need >=8 variable observations and no islands")
  local <- spdep::localmoran_perm(x, weights$listw, nsim = as.integer(nsim), zero.policy = FALSE,
                                  alternative = "two.sided", iseed = as.integer(seed))
  cols <- colnames(local)
  p_col <- grep("Pr\\(z != E\\(z\\)\\)", cols, value = TRUE)
  if (!length(p_col)) p_col <- grep("Pr", cols, value = TRUE)[1]
  p <- local[, p_col[1]]
  z <- as.numeric(scale(x)); lag_z <- as.numeric(spdep::lag.listw(weights$listw, z, zero.policy = FALSE))
  cluster <- ifelse(z >= 0 & lag_z >= 0, "High-High", ifelse(z < 0 & lag_z < 0, "Low-Low", ifelse(z >= 0 & lag_z < 0, "High-Low", "Low-High")))
  adjusted <- stats::p.adjust(p, method = adjust_method)
  cluster[adjusted >= alpha] <- "Not significant"
  data.frame(unit_id = ids, local_i = local[, "Ii"], expected_i = local[, "E.Ii"],
    variance_i = local[, "Var.Ii"], z_score = local[, "Z.Ii"], p_value = p,
    p_adjusted = adjusted, cluster = cluster, weights = weights$description,
    permutations = as.integer(nsim), seed = as.integer(seed), stringsAsFactors = FALSE)
}

village_spacing_by_district <- function(villages, district_col = "WADMKK") {
  if (!requireNamespace("sf", quietly = TRUE)) stop("sf is required")
  if (!inherits(villages, "sf") || !district_col %in% names(villages)) stop("Validated village polygons and district labels are required")
  districts <- unique(as.character(villages[[district_col]]))
  if (!length(districts)) return(data.frame(district = character(), units = integer(), mean_nearest_km = numeric(), median_nearest_km = numeric()))
  epsg <- c("Takalar" = 32750L, "Kabupaten Takalar" = 32750L,
    "Timor Tengah Selatan" = 32751L, "Kabupaten Timor Tengah Selatan" = 32751L,
    "Timor Tengah Utara" = 32751L, "Kabupaten Timor Tengah Utara" = 32751L,
    "Nagekeo" = 32751L, "Kabupaten Nagekeo" = 32751L,
    "Kupang" = 32751L, "Kabupaten Kupang" = 32751L)
  do.call(rbind, lapply(districts, function(d) {
    z <- villages[as.character(villages[[district_col]]) == d, , drop = FALSE]
    if (nrow(z) < 2L || is.na(epsg[d])) return(data.frame(district = d, units = nrow(z), mean_nearest_km = NA_real_, median_nearest_km = NA_real_))
    pts <- suppressWarnings(sf::st_centroid(sf::st_transform(z, epsg[d])))
    dm <- as.matrix(sf::st_distance(pts)); diag(dm) <- Inf
    nearest <- apply(dm, 1, min) / 1000
    data.frame(district = d, units = nrow(z), mean_nearest_km = mean(nearest),
      median_nearest_km = stats::median(nearest), stringsAsFactors = FALSE)
  }))
}
