# Phase 3 dashboard data access and table mapping.
# Inputs are Phase 2 Parquet outputs only; respondent and raw candidate files are excluded.

dashboard_table_map <- function() {
  data.frame(
    table_id = c("table_1_1", "table_5_3", "table_2_1_5", "table_2_1_6", "table_3_1", "table_3_2", "table_1_1_commodities"),
    table_label = c(
      "Individual holdings cultivating commodities",
      "Land users and Petani Gurem",
      "Agricultural households, corporations, and other holdings",
      "Individual agricultural holdings by subsector",
      "Agricultural holders by age group",
      "Agricultural holders by gender",
      "Ten most common agricultural commodities"
    ),
    source_table = c(
      "kecamatan_metrics; district_context_metrics", "kecamatan_metrics",
      "district_context_metrics; kecamatan_metrics", "kecamatan_metrics",
      "kecamatan_metrics", "kecamatan_metrics", "district_context_metrics; kecamatan_metrics"
    ),
    source_sheets = I(list(
      c("num_indv_agr_holder_subsector", "num_indv_agr_holders_subsector", "indv_agr_holding_most_cult"),
      c("agr_gurem_utilising_land", "agr_holdings_gurem_subsector", "agr_holdings_utilising_land", "agr_holding_utilising_land", "num_agr_holdings_gurem_utilised", "num_farmers_utilising_land", "num_farmers_utilizing_land", "num_agr_holdings_utilised", "num_agr_hh_utilising_land"),
      c("agr_hh_corporation_subsector", "num_agr_hh_corp_subsector_type", "agr_corporation_subsector", "num_agr_hh_corp_other"),
      c("num_indv_agr_holder_subsector", "num_indv_agr_holders_subsector", "indv_agr_holdings_subsector", "indv_agr_holding_most_cult"),
      c("agr_holder_age", "indv_agr_holder_age", "num_agr_holder_age", "num_indv_agr_holder_age", "num_agr_hh_heads_age"),
      c("agr_holder_gender", "indv_agr_holder_gender", "num_agr_holder_gender", "num_indv_agr_holder_gender", "num_agr_hh_heads_gender"),
      c("agr_most_cultivated", "num_agr_holding_most_cultivated")
    )),
    stringsAsFactors = FALSE
  )
}

load_dashboard_data <- function(root = normalizePath(".")) {
  if (!requireNamespace("arrow", quietly = TRUE)) stop("Package 'arrow' is required to read Phase 2 Parquet data.")
  k_path <- file.path(root, "data/processed/bps_kecamatan_metrics.parquet")
  d_path <- file.path(root, "data/processed/bps_district_metrics.parquet")
  dict_path <- file.path(root, "data/processed/bps_metric_dictionary.csv")
  if (!all(file.exists(c(k_path, d_path, dict_path)))) stop("Required Phase 2 BPS analytical files are missing.")
  k <- as.data.frame(arrow::read_parquet(k_path))
  d <- as.data.frame(arrow::read_parquet(d_path))
  for (x in c("kecamatan", "kecamatan_key", "kecamatan_label_normalized")) if (!x %in% names(d)) d[[x]] <- NA_character_
  all_cols <- union(names(k), names(d))
  for (nm in setdiff(all_cols, names(k))) k[[nm]] <- NA
  for (nm in setdiff(all_cols, names(d))) d[[nm]] <- NA
  x <- rbind(k[, all_cols, drop = FALSE], d[, all_cols, drop = FALSE])
  x$district <- ifelse(!is.na(x$district_canonical_label) & nzchar(x$district_canonical_label), x$district_canonical_label, x$district)
  x$value <- suppressWarnings(as.numeric(x$value_numeric))
  x$year <- as.character(x$year)
  x <- x[!is.na(x$value) & is.finite(x$value), , drop = FALSE]
  dictionary <- read.csv(dict_path, stringsAsFactors = FALSE, check.names = FALSE)
  x <- merge(x, dictionary[, intersect(c("metric_id", "metric_label", "source_table", "unit", "definition", "comparable_across_districts", "comparability_notes", "aggregation_rule", "validation_status", "subsector", "commodity", "enterprise_type", "age_group", "gender"), names(dictionary)), drop = FALSE], by = "metric_id", all.x = TRUE, sort = FALSE)
  x$denominator <- "Not documented in Phase 2 dictionary"
  map <- dashboard_table_map()
  x$dashboard_table <- NA_character_
  for (i in seq_len(nrow(map))) {
    sheets <- map$source_sheets[[i]]
    hit <- x$source_sheet %in% sheets
    x$dashboard_table[hit & is.na(x$dashboard_table)] <- map$table_id[i]
  }
  # A sheet can support more than one requested table. Preserve all applicable mappings.
  x$dashboard_tables <- vapply(x$source_sheet, function(s) {
    ids <- map$table_id[vapply(map$source_sheets, function(z) s %in% z, logical(1))]
    paste(ids, collapse = ";")
  }, character(1))
  x
}

dashboard_section_data <- function(data, table_id, districts = NULL, level = "All levels") {
  x <- data[grepl(paste0("(^|;)", table_id, "(;|$)"), data$dashboard_tables), , drop = FALSE]
  if (!is.null(districts) && length(districts)) x <- x[x$district %in% districts, , drop = FALSE]
  if (!identical(level, "All levels")) x <- x[tolower(x$geographic_level) == tolower(level), , drop = FALSE]
  x
}
