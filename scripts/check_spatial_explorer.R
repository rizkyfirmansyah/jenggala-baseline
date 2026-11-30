# Spatial source, coverage, summary, and Shiny checks.
source("R/spatial_explorer_data.R")
root <- normalizePath(".")
admin_path <- file.path(root, "data/processed/admin_boundaries.gpkg")
theme_path <- file.path(root, "data/processed/thematic_layers.gpkg")
stopifnot(file.exists(admin_path), file.exists(theme_path))
admin <- sf::st_read(admin_path, layer = "districts_validated", quiet = TRUE)
villages <- sf::st_read(admin_path, layer = "villages_validated", quiet = TRUE)
stopifnot(nrow(admin) == 5L, nrow(villages) == 874L)
stopifnot(all(sf::st_is_valid(admin)), all(sf::st_is_valid(villages)))
stopifnot(all(sf::st_crs(admin) == sf::st_crs(4326)), all(sf::st_crs(villages) == sf::st_crs(4326)))

coverage <- read.csv("data/processed/spatial_coverage.csv", stringsAsFactors = FALSE)
stopifnot(nrow(coverage) == 170L, setequal(unique(coverage$district), spatial_target_districts$district))
stopifnot(all(coverage$coverage_status %in% c("complete", "partial", "unknown", "not_available", "not_applicable")))
stopifnot(all(coverage$coverage_status[coverage$dataset_id == "rivers"] == "not_available"))
stopifnot(coverage$coverage_status[coverage$dataset_id == "irrigation_kupang" & coverage$district == "Kupang"] == "unknown")

paddy <- sf::st_read(theme_path, layer = "lahan_baku_sawah", quiet = TRUE)
osm <- sf::st_read(theme_path, layer = "osm_roads", quiet = TRUE)
stopifnot(nrow(paddy) == 9936L, nrow(osm) == 23963L)
paddy_empty <- sum(sf::st_is_empty(paddy))
stopifnot(paddy_empty == 35L)
stopifnot(all(sf::st_is_valid(paddy[!sf::st_is_empty(paddy), ])), all(sf::st_is_valid(osm)))
summary <- read.csv("outputs/spatial/spatial_metrics_by_district.csv", stringsAsFactors = FALSE)
stopifnot(nrow(summary) == 5L, all(summary$paddy_polygon_area_sum_ha > 0), all(summary$osm_length_intersecting_segments_km > 0))
stopifnot(all(summary$paddy_area_crs[summary$district == "Takalar"] == "EPSG:32750"))
stopifnot(all(summary$paddy_area_crs[summary$district != "Takalar"] == "EPSG:32751"))

# Exercise the live app server in-process, including two map overlays and a district-filtered table.
source("dashboard/spatial/app.R")
shiny::testServer(server, {
  session$setInputs(sp_districts = "Kupang", map_layers = c("paddy", "osm_roads"),
    basemap = "CartoDB.Positron", layer_opacity = .65, data_source = "local_roads")
  session$flushReact()
  stopifnot(nchar(output$coverage_table) > 0L)
  stopifnot(nchar(output$district_summary) > 0L)
  stopifnot(nchar(output$paddy_total) > 0L, nchar(output$road_total) > 0L)
  stopifnot(nchar(output$spatial_map) > 0L)
  stopifnot(nchar(output$spatial_data_table) > 0L)
  stopifnot(nchar(output$selected_coverage) > 0L)
  session$setInputs(sp_districts = c("Takalar", "Kupang"), map_layers = "villages", data_source = "paddy")
  session$flushReact()
  stopifnot(nchar(output$spatial_map) > 0L, nchar(output$spatial_data_table) > 0L)
  map_cases <- list(agriculture = "Nagekeo", local_roads = "Kupang", settlements = "Nagekeo",
                    buildings = "Nagekeo", government = "Kupang")
  for (layer_id in names(map_cases)) {
    session$setInputs(sp_districts = map_cases[[layer_id]], map_layers = layer_id)
    session$flushReact()
    stopifnot(nchar(output$spatial_map) > 0L)
  }
})

# Verify filtered CSV/GeoPackage export inputs preserve source rows and geometry.
filtered <- read_spatial_source("paddy", root)
filtered <- filtered[filtered$map_district == "Kupang" & !sf::st_is_empty(filtered), ]
stopifnot(nrow(filtered) > 0L, nrow(spatial_public_attributes(filtered)) == nrow(filtered))
tmp_gpkg <- tempfile(fileext = ".gpkg")
write_spatial_gpkg(filtered[1:2, ], tmp_gpkg, layer = "filtered_features")
roundtrip <- sf::st_read(tmp_gpkg, layer = "filtered_features", quiet = TRUE)
stopifnot(nrow(roundtrip) == 2L, all(sf::st_is_valid(roundtrip)))
unlink(tmp_gpkg)
tmp_csv <- tempfile(fileext = ".csv")
write_spatial_csv(filtered[1:2, ], tmp_csv)
stopifnot(nrow(read.csv(tmp_csv, stringsAsFactors = FALSE)) == 2L)
unlink(tmp_csv)
cat("Spatial source, coverage, CRS/geometry, summary, Shiny map/filter/table, and CSV/GeoPackage export checks passed.\n")
