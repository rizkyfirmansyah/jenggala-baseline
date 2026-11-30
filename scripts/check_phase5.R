#!/usr/bin/env Rscript
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args) && !startsWith(args[1], "--")) args[1] else getwd()
setwd(root)
source("R/config.R")
cfg <- phase2_config(getwd())
audit <- file.path("scripts", "audit_candidate_respondents.R")
status <- system2(file.path(R.home("bin"), "Rscript"), c(audit, shQuote(normalizePath(getwd()))))
if (!identical(status, 0L)) stop("Candidate audit pipeline failed")
out <- file.path("outputs", "phase5")
read_out <- function(n) read.csv(file.path(out, n), stringsAsFactors = FALSE, check.names = FALSE)
prov <- read_out("workbook_provenance.csv")
stopifnot(prov$records == 998L, prov$columns == 18L,
          prov$md5 == "6669813b98d638820fa9fc360fead65a")
age <- read_out("age_audit.csv")
expected_age <- c(proposed_18_29 = 666L, outside_proposed_band = 131L, age_unknown = 201L,
                  negative_or_invalid_age = 0L, noninteger_age = 0L)
stopifnot(identical(stats::setNames(age$n, age$status)[names(expected_age)], expected_age))
district <- read_out("district_counts.csv")
stopifnot(sum(district$n) == 998L,
          district$n[district$district == "Kabupaten Timor Tengah Utara"] == 19L)
complete <- read_out("frame_completeness.csv")
get_n <- function(key) complete$n[complete$measure == key]
stopifnot(get_n("missing_desa") == 778L, get_n("missing_kecamatan") == 783L,
          get_n("both_desa_kecamatan_present") == 215L, get_n("gender_missing") == 170L,
          get_n("age_missing") == 201L, get_n("exact_full_row_duplicates") == 0L,
          get_n("duplicate_consolidation_ids") == 0L)
match <- read_out("geography_match_summary.csv")
stopifnot(match$n[match$status == "exact_normalized_hierarchical_name"] == 92L,
          match$n[match$status == "unmatched_exact_name"] == 123L,
          match$n[match$status == "missing"] == 783L)
sheet <- read_out("workbook_sheets.csv")
stopifnot(nrow(sheet) == 6L,
          sheet$formula_cells[sheet$sheet == "Calon_Penerima"] == 998L,
          sheet$formula_cached_values[sheet$sheet == "Calon_Penerima"] == 998L,
          sum(sheet$hidden) == 3L, sum(sheet$hidden_columns) == 0L)
schema <- read_out("candidate_schema.csv")
stopifnot(nrow(schema) == 18L, all(schema$missing >= 0L), all(nzchar(schema$type)))
# Reject row-level or identifying output fields; only aggregate audit tables are allowed.
csvs <- list.files(out, pattern = "\\.csv$", full.names = TRUE)
allowed_headers <- list(
  workbook_provenance = c("filename", "size_bytes", "modified_local", "md5", "records", "columns"),
  workbook_sheets = c("sheet", "rows", "columns", "hidden", "formula_cells", "formula_cached_values", "hidden_columns"),
  candidate_schema = c("field", "type", "missing"),
  age_audit = c("status", "n"), district_counts = c("district", "n"),
  gender_counts = c("category", "n"), frame_completeness = c("measure", "n"),
  duplicate_summary = c("measure", "n"),
  geography_match_summary = c("status", "n", "matched_reference_village_units"),
  district_concentration = c("measure", "value"))
for (f in csvs) {
  z <- read.csv(f, nrows = 2, check.names = FALSE)
  expected <- allowed_headers[[tools::file_path_sans_ext(basename(f))]]
  if (is.null(expected) || !identical(names(z), expected)) stop("Unexpected aggregate output schema in ", basename(f))
  forbidden <- grepl("(^|_)(name|phone|address|person|respondent_id|record_id|source_row|latitude|longitude)(_|$)",
                     tolower(names(z)))
  if (any(forbidden)) stop("Potential identifying output field found in ", basename(f))
}
ignore <- readLines(".gitignore", warn = FALSE)
if (!all(c("/outputs/", "/data/private/") %in% ignore)) stop("Sensitive output/private paths are not ignored")
if (!file.exists(file.path(cfg$output_dir, "bps_district_metrics.parquet")) ||
    !file.exists(file.path(cfg$output_dir, "bps_metric_dictionary.csv"))) stop("Validated BPS products missing")
if (!requireNamespace("arrow", quietly = TRUE) || !requireNamespace("sf", quietly = TRUE)) stop("Required QA packages unavailable")
bps <- arrow::read_parquet(file.path(cfg$output_dir, "bps_district_metrics.parquet"))
dict <- utils::read.csv(file.path(cfg$output_dir, "bps_metric_dictionary.csv"), check.names = FALSE)
if (!nrow(bps) || !all(c("metric_id", "year", "geographic_level", "district_canonical_label") %in% names(bps)) ||
    !all(c("definition", "unit", "aggregation_rule", "validation_status") %in% names(dict))) stop("BPS metadata schema failed")
villages <- sf::st_read(file.path(cfg$output_dir, "admin_boundaries.gpkg"), layer = "villages_validated", quiet = TRUE)
if (nrow(villages) != 874L || any(sf::st_is_empty(villages)) || any(!sf::st_is_valid(villages))) stop("Validated village geometry check failed")
cat("Phase 5 QA passed: source integrity, aggregates, formula caches, geography matching, privacy output schema, BPS metadata, and village geometry. Spatial statistics and probability selection remain gated by documented prerequisites.\n")
