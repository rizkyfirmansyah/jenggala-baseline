#!/usr/bin/env Rscript
# Privacy-preserving Phase 5 workbook audit. Candidate rows stay in memory.
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args) && !startsWith(args[1], "--")) args[1] else getwd()
setwd(root)
for (p in c("readxl", "dplyr", "stringr", "xml2", "sf", "readr")) {
  if (!requireNamespace(p, quietly = TRUE)) stop("Required package missing: ", p)
}
source("R/config.R")
source("R/helpers.R")
cfg <- phase2_config(getwd())
source_path <- cfg$respondent_path
if (!file.exists(source_path)) stop("Expected workbook not found")
expected_name <- "Jenggala_Konsolidasi_Calon_Penerima SN 161126.xlsx"
if (!identical(basename(source_path), expected_name)) stop("Unexpected workbook filename")
out <- file.path(cfg$project_root, "outputs", "phase5")
dir.create(out, recursive = TRUE, showWarnings = FALSE)

# Only workbook structure and aggregate findings are emitted. Never print row data.
md5 <- unname(tools::md5sum(source_path))
fi <- file.info(source_path)
book_sheets <- readxl::excel_sheets(source_path)
sheet_meta <- lapply(book_sheets, function(s) {
  z <- suppressMessages(readxl::read_excel(source_path, sheet = s, .name_repair = "minimal"))
  data.frame(sheet = s, rows = nrow(z), columns = ncol(z), stringsAsFactors = FALSE)
})
sheet_meta <- dplyr::bind_rows(sheet_meta)
# Workbook XML metadata: visibility and cached formula presence, without cell values.
xml_dir <- tempfile("xlsx_audit_"); dir.create(xml_dir)
zip_parts <- utils::unzip(source_path, list = TRUE)$Name
audit_parts <- c("xl/workbook.xml", "xl/_rels/workbook.xml.rels", zip_parts[grepl("^xl/worksheets/[^/]+\\.xml$", zip_parts)])
utils::unzip(source_path, files = audit_parts, exdir = xml_dir)
wb_xml <- xml2::read_xml(file.path(xml_dir, "xl/workbook.xml"))
rel_xml <- xml2::read_xml(file.path(xml_dir, "xl/_rels/workbook.xml.rels"))
sheet_nodes <- xml2::xml_find_all(wb_xml, "//*[local-name()='sheets']/*[local-name()='sheet']")
rels <- xml2::xml_find_all(rel_xml, "//*[local-name()='Relationship']")
rel_ids <- xml2::xml_attr(rels, "Id"); rel_targets <- xml2::xml_attr(rels, "Target")
sheet_meta$hidden <- vapply(sheet_meta$sheet, function(nm) {
  node <- sheet_nodes[xml2::xml_attr(sheet_nodes, "name") == nm]
  length(node) > 0 && identical(xml2::xml_attr(node, "state"), "hidden")
}, logical(1))
sheet_meta$formula_cells <- 0L
sheet_meta$formula_cached_values <- 0L
sheet_meta$hidden_columns <- 0L
for (i in seq_along(sheet_nodes)) {
  nm <- xml2::xml_attr(sheet_nodes[[i]], "name")
  rid <- xml2::xml_attr(sheet_nodes[[i]], "id")
  target <- rel_targets[match(rid, rel_ids)]
  if (is.na(target)) next
  part <- file.path(xml_dir, "xl", sub("^/", "", target))
  if (!file.exists(part)) part <- file.path(xml_dir, "xl", target)
  if (!file.exists(part)) next
  sx <- xml2::read_xml(part)
  f <- xml2::xml_find_all(sx, "//*[local-name()='c'][*[local-name()='f']]")
  row <- match(nm, sheet_meta$sheet)
  sheet_meta$formula_cells[row] <- length(f)
  sheet_meta$formula_cached_values[row] <- sum(vapply(f, function(cell) length(xml2::xml_find_all(cell, "./*[local-name()='v']")) > 0, logical(1)))
  cols <- xml2::xml_find_all(sx, "//*[local-name()='cols']/*[local-name()='col'][@hidden='1']")
  sheet_meta$hidden_columns[row] <- length(cols)
}
unlink(xml_dir, recursive = TRUE)
x <- suppressMessages(readxl::read_excel(source_path, sheet = "Calon_Penerima", .name_repair = "minimal"))
required <- c("Kabupaten", "Desa (dari profil kelompok)", "Kecamatan (dari profil kelompok)",
              "Jenis Kelamin", "Usia", "Kelompok Usia (target 18–29)", "Dihitung?",
              "ID Konsolidasi", "Nama Lengkap", "Nama Kelompok (standar)")
if (!all(required %in% names(x))) stop("Candidate sheet schema differs from audited schema")

blank <- function(v) is.na(v) | !nzchar(trimws(as.character(v)))
age <- suppressWarnings(as.numeric(x[["Usia"]]))
district_raw <- as.character(x[["Kabupaten"]])
district_key <- normalize_admin(district_raw)
alias <- district_aliases
district_std <- alias$canonical[match(district_key, normalize_admin(alias$alias))]
district_lut <- c("kupang"="Kabupaten Kupang", "kabupaten kupang"="Kabupaten Kupang",
                  "nagekeo"="Kabupaten Nagekeo", "kabupaten nagekeo"="Kabupaten Nagekeo",
                  "takalar"="Kabupaten Takalar", "kabupaten takalar"="Kabupaten Takalar",
                  "timor tengah selatan"="Kabupaten Timor Tengah Selatan",
                  "kabupaten timor tengah selatan"="Kabupaten Timor Tengah Selatan",
                  "timor tengah utara"="Kabupaten Timor Tengah Utara",
                  "kabupaten timor tengah utara"="Kabupaten Timor Tengah Utara",
                  "tts"="Kabupaten Timor Tengah Selatan", "ttu"="Kabupaten Timor Tengah Utara")
district_std <- unname(district_lut[district_key])
if (anyNA(district_std)) stop("A candidate district label did not map to target districts")
age_class <- ifelse(is.na(age), "age_unknown", ifelse(age < 18, "outside_proposed_band",
                    ifelse(age <= 29, "proposed_18_29", "outside_proposed_band")))
age_formula_label <- as.character(x[["Kelompok Usia (target 18–29)"]])
formula_to_class <- c("18–29 (target)"="proposed_18_29", "Usia tidak diketahui"="age_unknown",
                      "<18 (di luar target)"="outside_proposed_band", "30+ (di luar target)"="outside_proposed_band")
formula_class <- unname(formula_to_class[age_formula_label])
if (anyNA(formula_class) || any(formula_class != age_class)) stop("Workbook age-band formula cache differs from recomputed age")
candidate_sheet_meta <- sheet_meta[sheet_meta$sheet == "Calon_Penerima", ]
if (candidate_sheet_meta$formula_cells != nrow(x) || candidate_sheet_meta$formula_cached_values != nrow(x)) {
  stop(sprintf("Candidate formula audit mismatch: rows=%d, formulas=%d, cached=%d", nrow(x),
               candidate_sheet_meta$formula_cells, candidate_sheet_meta$formula_cached_values))
}

age_counts <- data.frame(status = c("proposed_18_29", "outside_proposed_band", "age_unknown",
                                    "negative_or_invalid_age", "noninteger_age"),
                         n = c(sum(age_class == "proposed_18_29"), sum(age_class == "outside_proposed_band"),
                               sum(age_class == "age_unknown"), sum(!is.na(age) & age < 0),
                               sum(!is.na(age) & age != floor(age))))
district_counts <- dplyr::count(data.frame(district = district_std), district, name = "n")
gender <- as.character(x[["Jenis Kelamin"]])
gender_group <- ifelse(blank(gender), "missing", tolower(trimws(gender)))
gender_counts <- dplyr::count(data.frame(category = gender_group), category, name = "n")
geo_complete <- !blank(x[["Desa (dari profil kelompok)"]]) & !blank(x[["Kecamatan (dari profil kelompok)"]])
geo_counts <- data.frame(measure = c("records", "missing_desa", "missing_kecamatan", "both_desa_kecamatan_present",
                                     "age_missing", "gender_missing", "group_name_missing", "address_missing",
                                     "phone_missing", "notes_missing", "quality_flag_missing", "computed_yes",
                                     "computed_no", "unique_consolidation_ids", "duplicate_consolidation_ids",
                                     "exact_full_row_duplicates", "rows_with_complete_identity_fields"),
                         n = c(nrow(x), sum(blank(x[["Desa (dari profil kelompok)"]])),
                               sum(blank(x[["Kecamatan (dari profil kelompok)"]])), sum(geo_complete),
                               sum(is.na(age)), sum(blank(gender)), sum(blank(x[["Nama Kelompok (standar)"]])),
                               sum(blank(x[["Alamat (teks bebas)"]])), sum(blank(x[["Telepon"]])),
                               sum(blank(x[["Catatan Tim"]])), sum(blank(x[["Flag Kualitas Data"]])),
                               sum(x[["Dihitung?"]] == "Ya", na.rm = TRUE), sum(x[["Dihitung?"]] == "Tidak", na.rm = TRUE),
                               dplyr::n_distinct(x[["ID Konsolidasi"]]), sum(duplicated(x[["ID Konsolidasi"]])),
                               sum(duplicated(x)), sum(!blank(x[["Nama Lengkap"]]))))
candidate_schema <- data.frame(field = names(x),
  type = vapply(x, function(v) paste(class(v), collapse = "/"), character(1)),
  missing = vapply(x, function(v) as.integer(sum(is.na(v) | (is.character(v) & !nzchar(trimws(v))))), integer(1)),
  stringsAsFactors = FALSE)
# Name-repeat diagnostic only; values are discarded before any output.
norm_name <- stringr::str_squish(stringr::str_to_lower(as.character(x[["Nama Lengkap"]])))
name_repeat_rows <- sum(duplicated(norm_name) | duplicated(norm_name, fromLast = TRUE))
same_district_repeat_rows <- sum(duplicated(paste(district_std, norm_name)) |
                                 duplicated(paste(district_std, norm_name), fromLast = TRUE))
duplicate_summary <- data.frame(measure = c("rows_with_repeated_normalized_name", "rows_with_repeated_normalized_name_within_district"),
                                n = c(name_repeat_rows, same_district_repeat_rows))

# Conservative exact hierarchical name match; source names are held in memory only.
villages <- sf::st_read(file.path(cfg$output_dir, "admin_boundaries.gpkg"),
                        layer = "villages_validated", quiet = TRUE)
norm_geo <- function(v) stringr::str_squish(stringr::str_replace_all(
  stringr::str_to_lower(stringr::str_replace_all(as.character(v), "[^[:alnum:]]+", " ")), "\\b(kabupaten|kab|kecamatan|kec|desa|kelurahan)\\b", " "))
candidate_geo <- data.frame(district = district_std,
  kec = as.character(x[["Kecamatan (dari profil kelompok)"]]),
  desa = as.character(x[["Desa (dari profil kelompok)"]]), stringsAsFactors = FALSE)
candidate_geo$key <- paste(norm_geo(candidate_geo$district), norm_geo(candidate_geo$kec), norm_geo(candidate_geo$desa), sep = "|")
valid_geo <- data.frame(district = villages$canonical_district_label, kec = villages$WADMKC, desa = villages$WADMKD)
valid_geo$key <- paste(norm_geo(valid_geo$district), norm_geo(valid_geo$kec), norm_geo(valid_geo$desa), sep = "|")
valid_keys <- unique(valid_geo$key)
match_status <- ifelse(!geo_complete, "missing", ifelse(candidate_geo$key %in% valid_keys, "exact_normalized_hierarchical_name", "unmatched_exact_name"))
matched_village_units <- length(unique(candidate_geo$key[match_status == "exact_normalized_hierarchical_name"]))
match_counts <- as.data.frame(table(match_status), stringsAsFactors = FALSE)
names(match_counts) <- c("status", "n")
match_counts$matched_reference_village_units <- ifelse(match_counts$status == "exact_normalized_hierarchical_name", matched_village_units, NA_integer_)

# Concentration is descriptive of recorded candidates, not population.
share <- district_counts$n / sum(district_counts$n)
concentration <- data.frame(measure = c("largest_district_share", "district_hhi_0_to_1", "district_gini"),
                             value = c(max(share), sum(share^2),
                               {v <- sort(district_counts$n); n <- length(v); (2*sum(seq_len(n)*v)/(n*sum(v)))-(n+1)/n}))
input_meta <- data.frame(filename = basename(source_path), size_bytes = as.numeric(fi$size),
                         modified_local = format(fi$mtime, "%Y-%m-%d %H:%M:%S %Z"), md5 = md5,
                         records = nrow(x), columns = ncol(x), stringsAsFactors = FALSE)
write.csv(input_meta, file.path(out, "workbook_provenance.csv"), row.names = FALSE)
write.csv(sheet_meta, file.path(out, "workbook_sheets.csv"), row.names = FALSE)
write.csv(candidate_schema, file.path(out, "candidate_schema.csv"), row.names = FALSE)
write.csv(age_counts, file.path(out, "age_audit.csv"), row.names = FALSE)
write.csv(district_counts, file.path(out, "district_counts.csv"), row.names = FALSE)
write.csv(gender_counts, file.path(out, "gender_counts.csv"), row.names = FALSE)
write.csv(geo_counts, file.path(out, "frame_completeness.csv"), row.names = FALSE)
write.csv(duplicate_summary, file.path(out, "duplicate_summary.csv"), row.names = FALSE)
write.csv(match_counts, file.path(out, "geography_match_summary.csv"), row.names = FALSE)
write.csv(concentration, file.path(out, "district_concentration.csv"), row.names = FALSE)
message("Phase 5 aggregate audit written to outputs/phase5; no candidate-level rows were exported.")
