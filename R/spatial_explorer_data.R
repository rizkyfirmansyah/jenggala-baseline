spatial_target_districts <- data.frame(
  district = c("Takalar", "Timor Tengah Selatan", "Timor Tengah Utara", "Nagekeo", "Kupang"),
  district_label = c("Kabupaten Takalar", "Kabupaten Timor Tengah Selatan", "Kabupaten Timor Tengah Utara", "Kabupaten Nagekeo", "Kabupaten Kupang"),
  epsg = c(32750L, 32751L, 32751L, 32751L, 32751L), stringsAsFactors = FALSE
)

spatial_layer_manifest <- function() {
  data.frame(
    dataset_id = c(
      "districts", "villages", "paddy", "osm_roads",
      "agriladang_nagekeo", "agriladang_takalar", "agriladang_tts", "agriladang_ttu",
      "agrikebun_takalar", "agrikebun_tts", "agrikebun_ttu", "mixed_nagekeo",
      "local_roads_kupang", "local_roads_nagekeo", "local_roads_takalar", "local_roads_tts", "local_roads_ttu",
      "settlements_kupang", "settlements_nagekeo", "settlements_takalar", "settlements_tts", "settlements_ttu",
      "buildings_kupang", "buildings_nagekeo", "buildings_takalar", "buildings_tts", "buildings_ttu",
      "government_kupang", "government_nagekeo", "government_takalar", "government_tts", "government_ttu",
      "irrigation_kupang", "rivers"
    ),
    dataset_name = c(
      "Validated district boundaries", "Validated village boundaries", "Mapped paddy polygons (lahan_baku_sawah)", "OpenStreetMap road lines",
      rep("AGRILADANG source polygons (definition unverified)", 4),
      rep("AGRIKEBUN source polygons (definition unverified)", 3), "AGRITANAMCAMPUR source polygon (definition unverified)",
      rep("District-specific JALAN source lines", 5), rep("PEMUKIMAN source polygons", 5), rep("BANGUNAN source polygons", 5),
      rep("PEMERINTAHAN source points", 5), "IRIGASI source line layer", "River/water network"
    ),
    category = c(
      "Administrative", "Administrative", "Agriculture", "Transport",
      rep("Agriculture", 8), rep("Transport", 5), rep("Settlement", 5), rep("Built environment", 5), rep("Facilities", 5), "Water", "Water"
    ),
    gpkg = c(rep("admin_boundaries.gpkg", 2), rep("thematic_layers.gpkg", 32)),
    source_layer = c(
      "districts_validated", "villages_validated", "lahan_baku_sawah", "osm_roads",
      "AGRILADANG_AR_25K", "AGRILADANG_AR_50K", "AGRILADANG_AR_25K_23", "AGRILADANG_AR_25K_29",
      "AGRIKEBUN_AR_50K", "AGRIKEBUN_AR_25K", "AGRIKEBUN_AR_25K_28", "AGRITANAMCAMPUR_AR_25K",
      "JALAN_LN_25K", "JALAN_LN_25K_12", "JALAN_LN_50K", "JALAN_LN_25K_25", "JALAN_LN_25K_31",
      "PEMUKIMAN_AR_25K", "PEMUKIMAN_AR_25K_14", "PEMUKIMAN_AR_50K", "PEMUKIMAN_AR_25K_27", "PEMUKIMAN_AR_25K_33",
      "BANGUNAN_AR_25K", "BANGUNAN_AR_25K_11", "BANGUNAN_AR_50K", "BANGUNAN_AR_25K_24", "BANGUNAN_AR_25K_30",
      "PEMERINTAHAN_PT_25K", "PEMERINTAHAN_PT_25K_13", "PEMERINTAHAN_PT_50K", "PEMERINTAHAN_PT_25K_26", "PEMERINTAHAN_PT_25K_32",
      "IRIGASI_LN_25K", NA_character_
    ),
    district = c(NA, NA, NA, NA, "Nagekeo", "Takalar", "Timor Tengah Selatan", "Timor Tengah Utara",
      "Takalar", "Timor Tengah Selatan", "Timor Tengah Utara", "Nagekeo",
      "Kupang", "Nagekeo", "Takalar", "Timor Tengah Selatan", "Timor Tengah Utara",
      "Kupang", "Nagekeo", "Takalar", "Timor Tengah Selatan", "Timor Tengah Utara",
      "Kupang", "Nagekeo", "Takalar", "Timor Tengah Selatan", "Timor Tengah Utara",
      "Kupang", "Nagekeo", "Takalar", "Timor Tengah Selatan", "Timor Tengah Utara", "Kupang", NA),
    source_year = c("2026 GDB", "2026 GDB", "Unverified; q_name19 field present", "Unknown",
      rep("Unknown; source metadata incomplete", 29), "Not present in inspected source inventory"),
    stringsAsFactors = FALSE
  )
}

canonical_district_from_source <- function(x) {
  y <- trimws(as.character(x))
  y <- sub("^Kabupaten[[:space:]]+", "", y, ignore.case = TRUE)
  y[y == "" | is.na(y)] <- NA_character_
  y
}

build_spatial_coverage <- function(root = normalizePath(".")) {
  if (!requireNamespace("sf", quietly = TRUE)) stop("Package 'sf' is required.")
  manifest <- spatial_layer_manifest()
  gpkg_admin <- file.path(root, "data/processed/admin_boundaries.gpkg")
  gpkg_theme <- file.path(root, "data/processed/thematic_layers.gpkg")
  qa_geo <- read.csv(file.path(root, "outputs/qa/geospatial_layer_qa.csv"), stringsAsFactors = FALSE)
  qa_admin <- read.csv(file.path(root, "outputs/qa/geometry_qa.csv"), stringsAsFactors = FALSE)
  rows <- list()
  admin <- sf::st_read(gpkg_admin, layer = "districts_validated", quiet = TRUE)
  villages <- sf::st_read(gpkg_admin, layer = "villages_validated", quiet = TRUE)
  theme_layers <- sf::st_layers(gpkg_theme)$name
  districts <- sf::st_transform(admin, 4326)
  for (i in seq_len(nrow(manifest))) {
    m <- manifest[i, ]
    exists <- if (is.na(m$source_layer)) FALSE else m$source_layer %in% if (m$gpkg == "admin_boundaries.gpkg") sf::st_layers(gpkg_admin)$name else theme_layers
    layer <- if (exists) {
      sf::st_read(if (m$gpkg == "admin_boundaries.gpkg") gpkg_admin else gpkg_theme, layer = m$source_layer, quiet = TRUE)
    } else NULL
    for (j in seq_len(nrow(spatial_target_districts))) {
      d <- spatial_target_districts$district[j]
      n <- 0L
      if (!is.null(layer) && nrow(layer)) {
        if (m$dataset_id == "districts") n <- sum(admin$WADMKK == d, na.rm = TRUE)
        else if (m$dataset_id == "villages") n <- sum(villages$WADMKK == d, na.rm = TRUE)
        else if (!is.na(m$district)) {
          if (m$district == d) {
            boundary <- districts[districts$WADMKK == d, ]
            n <- sum(lengths(sf::st_intersects(sf::st_transform(layer, 4326), boundary, sparse = TRUE)) > 0L)
          } else n <- 0L
        }
        else {
          boundary <- districts[districts$WADMKK == d, ]
          hit <- sf::st_intersects(sf::st_transform(layer, 4326), boundary, sparse = TRUE)
          n <- sum(lengths(hit) > 0L)
          if (m$dataset_id == "paddy" && "wadmkk" %in% names(layer)) n <- sum(canonical_district_from_source(layer$wadmkk) == d, na.rm = TRUE)
        }
      }
      source_known <- exists || any(qa_geo$layer == m$source_layer, na.rm = TRUE)
      if (m$dataset_id %in% c("rivers") || !source_known) status <- "not_available"
      else if (m$dataset_id == "districts") status <- "complete"
      else if (n == 0L) status <- if (!is.na(m$district) && m$district == d) "unknown" else "not_available"
      else if (m$dataset_id == "villages") status <- "partial"
      else status <- if (m$dataset_id %in% c("paddy", "osm_roads")) "unknown" else "partial"
      qrow <- if (source_known) qa_geo[qa_geo$layer == m$source_layer, , drop = FALSE] else qa_geo[0, , drop = FALSE]
      notes <- if (m$dataset_id == "villages") "2026 GDB extract; village crosswalk/overlap exceptions remain under review." else
        if (m$dataset_id == "paddy") "Source attribute wadmkk used for district grouping; q_name19 labels features Sawah; source date and inventory completeness are unverified." else
          if (m$dataset_id == "osm_roads") "OSM vintage and completeness are unknown; mapped length is not accessibility." else
            if (m$dataset_id == "rivers") "No river/water network layer was found in the inspected Phase 2 source inventory." else
              if (m$dataset_id == "irrigation_kupang") "Source file exists but contains zero features; this is not evidence of no irrigation." else
                if (exists && !is.na(m$district)) "District-specific source layer exists; completeness, attributes, and semantic definition are unverified." else
                  if (status == "not_available") "No corresponding source layer was found for this district in the inspected inventory." else "Target district boundary from validated Phase 2 output."
      geom_label <- if (exists && nrow(layer)) paste(unique(as.character(sf::st_geometry_type(layer))), collapse = ";") else if (nrow(qrow)) as.character(qrow$geometry_type[1]) else NA_character_
      crs_label <- if (exists && !is.null(layer)) sf::st_crs(layer)$input else if (nrow(qrow)) as.character(qrow$crs[1]) else NA_character_
      count_basis <- if (!source_known) "no source layer" else if (m$dataset_id %in% c("districts", "villages")) "source WADMKK" else if (m$dataset_id == "paddy") "source wadmkk" else "spatial intersection with district boundary"
      quality_label <- if (m$dataset_id %in% c("districts", "villages")) {
        qa <- qa_admin[qa_admin$dataset == m$dataset_id, , drop = FALSE]
        if (nrow(qa)) paste0("invalid before: ", qa$invalid_before[1], "; repaired: ", qa$repaired[1], "; invalid after: ", qa$invalid_after[1], "; duplicate: ", qa$duplicates[1]) else "not assessed"
      } else if (nrow(qrow)) paste0("invalid repaired: ", qrow$invalid_before[1], "; empty: ", qrow$empty[1], "; exact geometry duplicates: ", qrow$duplicate_geometries[1]) else "not assessed: source absent"
      rows[[length(rows) + 1L]] <- data.frame(dataset_id = m$dataset_id, dataset_name = m$dataset_name,
        category = m$category, district = d, source = ifelse(is.na(m$source_layer), "Not available in inspected sources", m$source_layer),
        source_year = m$source_year, source_feature_count = if (!is.null(layer)) nrow(layer) else if (nrow(qrow)) qrow$n_before[1] else 0L,
        feature_count = n, feature_count_basis = count_basis, geometry_type = geom_label,
        crs = crs_label, coverage_status = status,
        coverage_notes = notes, comparability_status = if (m$dataset_id == "districts") "high within this GDB extract" else "limited or unverified",
        quality_status = quality_label,
        stringsAsFactors = FALSE)
    }
  }
  do.call(rbind, rows)
}

read_spatial_source <- function(dataset_id, root = normalizePath(".")) {
  m <- spatial_layer_manifest()
  groups <- spatial_group_ids()
  dataset_ids <- unique(unlist(lapply(dataset_id, function(z) if (z %in% names(groups)) groups[[z]] else z), use.names = FALSE))
  rows <- m[m$dataset_id %in% dataset_ids, , drop = FALSE]
  rows <- rows[!is.na(rows$source_layer), , drop = FALSE]
  if (!nrow(rows)) return(NULL)
  root <- normalizePath(root, mustWork = TRUE)
  out <- list()
  for (i in seq_len(nrow(rows))) {
    path <- file.path(root, "data/processed", rows$gpkg[i])
    available <- sf::st_layers(path)$name
    if (!rows$source_layer[i] %in% available) next
    x <- sf::st_read(path, layer = rows$source_layer[i], quiet = TRUE)
    if (!nrow(x)) next
    x <- sf::st_transform(x, 4326)
    x$source_layer <- rows$source_layer[i]
    x$dataset_name <- rows$dataset_name[i]
    x$source_district <- rows$district[i]
    if (rows$dataset_id[i] == "paddy" && "wadmkk" %in% names(x)) x$map_district <- canonical_district_from_source(x$wadmkk)
    else x$map_district <- rows$district[i]
    if (rows$dataset_id[i] %in% c("districts", "villages") && "WADMKK" %in% names(x)) x$map_district <- as.character(x$WADMKK)
    x$spatial_id <- paste0(rows$dataset_id[i], "_", rows$source_layer[i], "_", seq_len(nrow(x)))
    cast_type <- if (any(dataset_id %in% c("districts", "villages", "agriculture", "settlements", "buildings"))) "MULTIPOLYGON" else
      if (any(dataset_id %in% c("osm_roads", "local_roads"))) "MULTILINESTRING" else NULL
    if (!is.null(cast_type)) x <- sf::st_cast(x, cast_type, warn = FALSE)
    out[[length(out) + 1L]] <- x
  }
  if (!length(out)) return(NULL)
  geom <- do.call(c, lapply(out, sf::st_geometry))
  attr_list <- lapply(out, function(z) {
    a <- sf::st_drop_geometry(z)
    a[] <- lapply(a, as.character)
    a
  })
  cols <- unique(unlist(lapply(attr_list, names)))
  attr_list <- lapply(attr_list, function(a) {
    for (nm in setdiff(cols, names(a))) a[[nm]] <- NA_character_
    a[, cols, drop = FALSE]
  })
  attrs <- do.call(rbind, attr_list)
  result <- sf::st_sf(attrs, geometry = geom, crs = 4326)
  if (!"map_district" %in% names(result)) result$map_district <- NA_character_
  result
}

spatial_dataset_choices <- function() {
  data.frame(
    choice = c("districts", "villages", "paddy", "osm_roads", "agriculture", "local_roads", "settlements", "buildings", "government"),
    label = c("District boundaries", "Village boundaries", "Mapped paddy polygons", "OpenStreetMap roads", "District-specific agricultural source polygons", "District-specific roads", "Settlement source polygons", "Building source polygons", "Government/administrative source points"),
    stringsAsFactors = FALSE
  )
}

spatial_group_ids <- function() {
  list(
    districts = "districts", villages = "villages", paddy = "paddy", osm_roads = "osm_roads",
    agriculture = c("agriladang_nagekeo", "agriladang_takalar", "agriladang_tts", "agriladang_ttu",
      "agrikebun_takalar", "agrikebun_tts", "agrikebun_ttu", "mixed_nagekeo"),
    local_roads = c("local_roads_kupang", "local_roads_nagekeo", "local_roads_takalar", "local_roads_tts", "local_roads_ttu"),
    settlements = c("settlements_kupang", "settlements_nagekeo", "settlements_takalar", "settlements_tts", "settlements_ttu"),
    buildings = c("buildings_kupang", "buildings_nagekeo", "buildings_takalar", "buildings_tts", "buildings_ttu"),
    government = c("government_kupang", "government_nagekeo", "government_takalar", "government_tts", "government_ttu")
  )
}

build_spatial_summaries <- function(root = normalizePath(".")) {
  gpkg_admin <- file.path(root, "data/processed/admin_boundaries.gpkg")
  gpkg_theme <- file.path(root, "data/processed/thematic_layers.gpkg")
  bounds <- sf::st_read(gpkg_admin, layer = "districts_validated", quiet = TRUE)
  paddy <- sf::st_read(gpkg_theme, layer = "lahan_baku_sawah", quiet = TRUE)
  osm <- sf::st_read(gpkg_theme, layer = "osm_roads", quiet = TRUE)
  out <- list(); area_qa <- list()
  for (i in seq_len(nrow(spatial_target_districts))) {
    d <- spatial_target_districts$district[i]
    ep <- spatial_target_districts$epsg[i]
    b <- bounds[bounds$WADMKK == d, ]
    pp <- paddy[canonical_district_from_source(paddy$wadmkk) == d, ]
    pprojected <- sf::st_transform(pp, ep)
    area_sum <- sum(as.numeric(sf::st_area(pprojected)), na.rm = TRUE) / 10000
    osm_d <- osm[lengths(sf::st_intersects(osm, b)) > 0L, ]
    road_km <- sum(as.numeric(sf::st_length(sf::st_transform(osm_d, ep))), na.rm = TRUE) / 1000
    out[[i]] <- data.frame(district = d, district_label = spatial_target_districts$district_label[i],
      paddy_source_feature_count = nrow(pp), paddy_polygon_area_sum_ha = area_sum,
      paddy_area_crs = paste0("EPSG:", ep), osm_road_source_feature_count_intersecting = nrow(osm_d),
      osm_length_intersecting_segments_km = road_km, road_length_crs = paste0("EPSG:", ep),
      stringsAsFactors = FALSE)
    area_qa[[i]] <- data.frame(district = d, source_polygon_features = nrow(pp),
      polygon_area_sum_ha = area_sum, union_area_ha = NA_real_, overlap_excess_ha = NA_real_,
      source_area_attribute_sum = sum(suppressWarnings(as.numeric(pp$luas_polyg)), na.rm = TRUE),
      source_area_attribute_units = "unverified", stringsAsFactors = FALSE)
  }
  list(summary = do.call(rbind, out), paddy_area_qa = do.call(rbind, area_qa))
}

spatial_public_attributes <- function(x) {
  if (is.null(x)) return(data.frame())
  d <- sf::st_drop_geometry(x)
  keep <- intersect(c("spatial_id", "map_district", "source_district", "source_layer", "dataset_name", "source_fid", "objectid", "WADMKK", "WADMKC", "WADMKD", "KDEPUM", "wadmkk", "q_name19", "luas_polyg", "fclass", "name", "ref", "osm_id", "NAMOBJ", "NAMRJL", "KONRJL", "MATRJL", "JNSLDG", "TNMLDG", "TIPLDG", "JNSKBN", "JNSSWH", "FCODE", "REMARK"), names(d))
  d[, keep, drop = FALSE]
}

write_spatial_csv <- function(x, path) {
  if (is.null(x) || !nrow(x)) stop("No spatial features are available for the filtered CSV export.")
  utils::write.csv(spatial_public_attributes(x), path, row.names = FALSE, na = "")
  invisible(path)
}

write_spatial_gpkg <- function(x, path, layer = "filtered_source_features") {
  if (is.null(x) || !nrow(x)) stop("No spatial features are available for the filtered GeoPackage export.")
  sf::st_write(x, path, layer = layer, delete_dsn = TRUE, quiet = TRUE)
  invisible(path)
}
