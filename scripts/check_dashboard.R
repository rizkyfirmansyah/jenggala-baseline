# Phase 3 QA checks for the BPS component now embedded in the unified dashboard.
source("R/dashboard_data.R")
x <- load_dashboard_data(normalizePath("."))
map <- dashboard_table_map()
expected_districts <- c("Kabupaten Kupang", "Kabupaten Nagekeo", "Kabupaten Takalar",
                        "Kabupaten Timor Tengah Selatan", "Kabupaten Timor Tengah Utara")
stopifnot(nrow(map) == 7L, !anyDuplicated(map$table_id))
stopifnot(setequal(unique(x$district), expected_districts))
stopifnot(is.numeric(x$value), all(is.finite(x$value)))
stopifnot(all(x$value == suppressWarnings(as.numeric(x$value_numeric))))
stopifnot(all(!is.na(x$metric_id) & nzchar(x$metric_id)))

coverage <- do.call(rbind, lapply(seq_len(nrow(map)), function(i) {
  z <- dashboard_section_data(x, map$table_id[i])
  stopifnot(nrow(z) > 0L)
  data.frame(table_id = map$table_id[i], table_label = map$table_label[i],
             numeric_rows = nrow(z), metric_ids = length(unique(z$metric_id)),
             districts = length(unique(z$district)), source_sheets = length(unique(z$source_sheet)),
             stringsAsFactors = FALSE)
}))
cat("Data checks passed for", nrow(map), "table families and", nrow(x), "numeric records.\n")
print(coverage, row.names = FALSE)

# In-process Shiny checks: render each mapped section, then exercise shared filters.
bps_env <- new.env(parent = globalenv())
sys.source("dashboard/modules/data_story_bps.R", envir = bps_env)
categories_all <- bps_env$categories_all
metric_inputs <- setNames(vapply(seq_len(nrow(map)), function(i) {
  z <- dashboard_section_data(x, map$table_id[i])
  z$metric_id[1]
}, character(1)), paste0(map$table_id, "_metric"))
shiny::testServer(bps_env$server, {
  args <- c(list(districts = expected_districts, level = "All levels", category = "All categories"), as.list(metric_inputs))
  names(args) <- c("districts", "level", "category", names(metric_inputs))
  do.call(session$setInputs, args)
  session$flushReact()
  stopifnot(nchar(output$coverage_snapshot) > 0L)
  for (id in map$table_id) {
    stopifnot(nchar(output[[paste0(id, "_coverage")]]) > 0L)
    stopifnot(nchar(output[[paste0(id, "_story")]]) > 0L)
    stopifnot(nchar(output[[paste0(id, "_plot")]]) > 0L)
    stopifnot(nchar(output[[paste0(id, "_table")]]) > 0L)
  }
  coverage_all_categories <- output$coverage_snapshot
  chosen_category <- categories_all[1]
  session$setInputs(category = chosen_category)
  session$flushReact()
  stopifnot(identical(input$category, chosen_category))
  stopifnot(!identical(output$coverage_snapshot, coverage_all_categories))
  session$setInputs(districts = expected_districts[1], level = "kecamatan", category = "All categories")
  session$flushReact()
  stopifnot(identical(input$districts, expected_districts[1]), identical(input$level, "kecamatan"))
  stopifnot(nchar(output$table_5_3_coverage) > 0L)
})
cat("Shiny reactive output checks passed for all seven sections and the single-district/kecamatan filters.\n")
