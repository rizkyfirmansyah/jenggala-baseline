# Rebuild the complete metric-level catalogue for all dashboard source-series choices.
source("R/dashboard_data.R")
x <- load_dashboard_data(normalizePath("."))
map <- dashboard_table_map()
associations <- do.call(rbind, lapply(seq_len(nrow(map)), function(i) {
  z <- dashboard_section_data(x, map$table_id[i])
  data.frame(table_id = map$table_id[i], table_label = map$table_label[i],
             metric_id = unique(z$metric_id), stringsAsFactors = FALSE)
}))
associations <- unique(associations)
metadata <- x[!duplicated(x$metric_id), , drop = FALSE]
catalogue <- merge(associations, metadata, by = "metric_id", all.x = TRUE, sort = FALSE)
catalogue$indicator_name <- ifelse(!is.na(catalogue$metric_label) & nzchar(catalogue$metric_label), catalogue$metric_label, catalogue$metric)
catalogue$indicator_category <- ifelse(!is.na(catalogue$category) & nzchar(catalogue$category), catalogue$category, "Uncategorized in source extract")
catalogue$description <- ifelse(!is.na(catalogue$definition) & nzchar(catalogue$definition), catalogue$definition, "Definition not supplied in Phase 2 dictionary")
catalogue$denominator <- "Not documented in Phase 2 dictionary"
catalogue$aggregation_method <- ifelse(!is.na(catalogue$aggregation_rule) & nzchar(catalogue$aggregation_rule), catalogue$aggregation_rule, "No dashboard aggregation")
catalogue$visualization_type <- "Faceted interactive dot chart; searchable table; filtered CSV"
catalogue$comparison_allowed <- ifelse(is.na(catalogue$comparable_across_districts), "conditional", catalogue$comparable_across_districts)
catalogue$data_quality_note <- paste(ifelse(is.na(catalogue$validation_status), "validation status not recorded", catalogue$validation_status), ifelse(is.na(catalogue$comparability_notes), "", catalogue$comparability_notes), sep = "; ")
cols <- c("table_id", "table_label", "metric_id", "indicator_name", "indicator_category", "description", "source_table", "source_file", "source_sheet", "geographic_level", "unit", "year", "denominator", "aggregation_method", "visualization_type", "comparison_allowed", "data_quality_note")
out <- catalogue[, cols, drop = FALSE]
out <- out[order(out$table_id, out$source_sheet, out$metric_id), , drop = FALSE]
write.csv(out, "docs/dashboard_indicator_catalogue.csv", row.names = FALSE, na = "")
cat("Wrote", nrow(out), "metric-family catalogue entries to docs/dashboard_indicator_catalogue.csv\n")
