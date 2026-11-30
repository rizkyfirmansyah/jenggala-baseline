# Build spatial coverage and district-specific descriptive summary outputs from Phase 2 GeoPackages.
source("R/spatial_explorer_data.R")
dir.create("outputs/spatial", recursive = TRUE, showWarnings = FALSE)
coverage <- build_spatial_coverage(normalizePath("."))
write.csv(coverage, "data/processed/spatial_coverage.csv", row.names = FALSE, na = "")
wide <- reshape(coverage[c("dataset_id", "dataset_name", "district", "feature_count", "feature_count_basis", "coverage_status", "coverage_notes")],
               idvar = c("dataset_id", "dataset_name"), timevar = "district", direction = "wide")
write.csv(wide, "docs/spatial_coverage_matrix.csv", row.names = FALSE, na = "")
metrics <- build_spatial_summaries(normalizePath("."))
write.csv(metrics$summary, "outputs/spatial/spatial_metrics_by_district.csv", row.names = FALSE, na = "")
write.csv(metrics$paddy_area_qa, "outputs/spatial/paddy_area_validation.csv", row.names = FALSE, na = "")
cat("Coverage rows:", nrow(coverage), "\n")
cat("Wrote spatial_coverage.csv, spatial_coverage_matrix.csv, spatial_metrics_by_district.csv, and paddy_area_validation.csv\n")
print(metrics$summary, row.names = FALSE)
