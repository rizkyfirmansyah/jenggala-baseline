#!/usr/bin/env Rscript
project_root <- normalizePath(getwd(), mustWork = TRUE)
source(file.path(project_root, "R", "sampling_design.R"))
if (!requireNamespace("testthat", quietly = TRUE)) stop("testthat is required for Phase 6 validation")
testthat::test_dir(file.path(project_root, "tests", "testthat"), reporter = "summary")
app <- shiny::shinyAppDir(file.path(project_root, "dashboard", "sampling_design"))
app_source <- readLines(file.path(project_root, "dashboard", "sampling_design", "app.R"), warn = FALSE)
if (any(grepl("respondent_path|read_excel|select_psus\\(|select_respondents", app_source))) {
  stop("Sampling dashboard must not load respondent files or execute selection")
}
shiny::testServer(app, {
  session$setInputs(N = 4000, confidence = "0.95", margin = .05, p = .5, deff = 1.5,
    nonresponse = .10, allocation_total = 20, allocation_method = "equal", minimum_each = 0,
    den_1 = 10, den_2 = 20, den_3 = 30, den_4 = 40, den_5 = 50,
    design_version = "synthetic-qa", cluster_size = 10, denominator_basis = "synthetic fixture",
    sex_method = "50_50", sex_L = 30, sex_P = 40, sex_basis = "synthetic fixture",
    start_date = "2026-12-01", enumerators = 5, daily_rate = 2,
    sunday_work = FALSE, sensitivity_axis = "margin_error")
  stopifnot(current_calc()$completed_interview_target == 526L,
            sum(allocation()$allocation) == 20L,
            sum(sex_allocation()$target) == 20L,
            sum(calendar()$planned_interviews) == current_calc()$selected_contact_target,
            all(as.integer(format(calendar()$date, "%u")) %in% 1:6))
  session$setInputs(allocation_method = "minimum_plus_proportional", minimum_each = 1)
  stopifnot(sum(allocation()$allocation) == 20L, all(allocation()$allocation >= 1L))
  session$setInputs(allocation_method = "custom", custom_1 = 1, custom_2 = 2, custom_3 = 3, custom_4 = 6, custom_5 = 8)
  stopifnot(sum(allocation()$allocation) == 20L, all(allocation()$method == "custom"))
  invisible(output$sample_size_table)
  invisible(output$size_warning)
  invisible(output$sensitivity_plot)
  invisible(output$allocation_table)
  invisible(output$sex_allocation_table)
  invisible(output$feasibility_table)
  invisible(output$calendar_table)
  invisible(output$status_taxonomy)
  invisible(output$assumptions_table)
})
cat("Phase 6 synthetic validation complete. No project respondent or PSU frame was loaded.\n")
