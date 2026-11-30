validate_sources <- function(cfg) {
  check_sources(cfg)
  con <- DBI::dbConnect(RSQLite::SQLite(), cfg$sqlite_path, flags=RSQLite::SQLITE_RO)
  on.exit(DBI::dbDisconnect(con))
  integrity <- DBI::dbGetQuery(con, "PRAGMA integrity_check")[[1]][1]
  if (!identical(integrity, "ok")) stop("SQLite integrity check failed: ", integrity)
  tables <- DBI::dbListTables(con)
  required <- c("village_data", "kecamatan_metrics", "district_context_metrics",
                "ambiguous_kecamatan_records", "source_manifest")
  if (!all(required %in% tables)) stop("SQLite missing tables: ", paste(setdiff(required,tables),collapse=", "))
  table_counts <- do.call(rbind, lapply(tables, function(t) data.frame(
    table=t, rows=DBI::dbGetQuery(con, paste0('SELECT COUNT(*) n FROM "',t,'"'))$n,
    stringsAsFactors=FALSE)))
  write_csv_safe(table_counts, file.path(cfg$qa_dir,"sqlite_table_counts.csv"))
  raw_files <- list.files(cfg$raw_dir, recursive=TRUE, full.names=TRUE, all.files=TRUE)
  raw_files <- raw_files[!basename(raw_files) %in% c(".","..",".DS_Store") & !dir.exists(raw_files)]
  gdb_files <- list.files(cfg$gdb_path, recursive=TRUE, full.names=TRUE, all.files=TRUE)
  gdb_files <- gdb_files[!basename(gdb_files) %in% c(".","..",".DS_Store") & !dir.exists(gdb_files)]
  manifest <- source_hashes(c(raw_files, cfg$sqlite_path, cfg$respondent_path, gdb_files))
  write_csv_safe(manifest, file.path(cfg$qa_dir,"source_hashes.csv"))
  invisible(list(tables=table_counts, source_hashes=manifest))
}
