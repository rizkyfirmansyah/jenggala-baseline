phase2_config <- function(project_root = normalizePath(getwd(), mustWork = TRUE)) {
  root <- normalizePath(project_root, mustWork = TRUE)
  data_root <- normalizePath(file.path(root, "..", "..", "data"), mustWork = TRUE)
  db_candidates <- file.path(root, c("agricultural_villages.sqlite",
                                     "agricultural_villages_bak.sqlite"))
  db_path <- db_candidates[file.exists(db_candidates)][1]
  if (is.na(db_path)) stop("SQLite source not found in project root (expected agricultural_villages.sqlite or _bak.sqlite).")
  list(
    project_root = root,
    raw_dir = file.path(data_root, "raw"),
    processed_source_dir = file.path(data_root, "processed"),
    sqlite_path = db_path,
    respondent_path = file.path(data_root, "processed", "Jenggala_Konsolidasi_Calon_Penerima SN 161126.xlsx"),
    gdb_path = file.path(Sys.getenv("HOME"), "GEODATA", "Administrative", "BATAS_DESA_2026.gdb"),
    district_layer = file.path(data_root, "raw", "districts.shp"),
    dukcapil_layer = file.path(data_root, "raw", "dukcapil_desa.shp"),
    paddy_layer = file.path(data_root, "raw", "lahan_baku_sawah.shp"),
    roads_layer = file.path(data_root, "raw", "osm_roads.shp"),
    output_dir = file.path(root, "data", "processed"),
    qa_dir = file.path(root, "outputs", "qa"),
    spatial_dir = file.path(root, "outputs", "spatial"),
    target_districts = data.frame(
      district_id = c("73.05", "53.16", "53.02", "53.03", "53.01"),
      district = c("Takalar", "Nagekeo", "Timor Tengah Selatan", "Timor Tengah Utara", "Kupang"),
      canonical_district_label = c("Kabupaten Takalar", "Kabupaten Nagekeo", "Kabupaten Timor Tengah Selatan", "Kabupaten Timor Tengah Utara", "Kabupaten Kupang"),
      stringsAsFactors = FALSE
    ),
    target_crs = 4326L,
    area_crs_by_district = c(Takalar = 32750, Nagekeo = 32751,
                             `Timor Tengah Selatan` = 32751,
                             `Timor Tengah Utara` = 32751, Kupang = 32751),
    privacy = list(minimum_public_cell = 5L, respondent_raw_never_publish = TRUE),
    bps_reference_year = 2023L
  )
}
