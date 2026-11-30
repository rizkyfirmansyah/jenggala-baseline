#!/usr/bin/env Rscript
project_root <- normalizePath(getwd(), mustWork = TRUE)
app_path <- file.path(project_root, "dashboard", "app.R")
app_lines <- readLines(app_path, warn = FALSE)
app_text <- paste(app_lines, collapse = "\n")

# The unified app must use aggregate Phase 5 outputs and never load a respondent roster.
forbidden <- c("read_excel", "respondent_path", "candidate_workbook", "select_psus\\(",
               "select_respondents\\(", "respondent_coordinates", "candidate_coordinates")
if (any(vapply(forbidden, grepl, logical(1), x = app_text, ignore.case = TRUE))) {
  stop("The unified app references respondent-level input or selection code")
}
stopifnot(length(regmatches(app_text, gregexpr('tabPanel\\("(Data Story|Sampling Decisions)"', app_text))[[1]]) == 2L)
stopifnot(file.exists(file.path(project_root, "outputs/phase5/frame_completeness.csv")),
          file.exists(file.path(project_root, "data/processed/admin_boundaries.gpkg")))

app <- shiny::shinyAppDir(file.path(project_root, "dashboard"))
source(file.path(project_root, "R", "spatial_explorer_data.R"))
spatial_map <- stats::setNames(spatial_target_districts$district, spatial_target_districts$district_label)
expected <- c("Kabupaten Kupang", "Kabupaten Nagekeo", "Kabupaten Takalar",
              "Kabupaten Timor Tengah Selatan", "Kabupaten Timor Tengah Utara")
shiny::testServer(app, {
  spatial_keys <- unname(spatial_map[expected])
  session$setInputs(global_districts = expected, districts = expected, sp_districts = spatial_keys)
  session$flushReact()
  stopifnot(setequal(input$global_districts, expected), setequal(input$districts, expected),
            setequal(input$sp_districts, spatial_keys))
  stopifnot(length(output$unified_frame_districts) > 0L,
            length(output$unified_frame_quality) > 0L,
            length(output$unified_feasibility) > 0L,
            length(output$unified_decision_register) > 0L,
            length(output$district_summary) > 0L,
            length(output$coverage_snapshot) > 0L)
  session$setInputs(global_districts = expected[1], districts = expected[1],
                    sp_districts = unname(spatial_map[expected[1]]))
  session$flushReact()
  stopifnot(identical(input$global_districts, expected[1]), identical(input$districts, expected[1]))
  session$setInputs(unified_run_spacing = 1)
  session$flushReact()
  stopifnot(length(output$unified_spacing_table) > 0L)
})
cat("Unified dashboard checks passed: two primary panels, aggregate-only inputs, synchronized filters, embedded components and spacing output.\n")
