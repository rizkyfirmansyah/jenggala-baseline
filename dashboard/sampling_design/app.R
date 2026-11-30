library(shiny)
library(bslib)
library(DT)
library(ggplot2)

app_dir <- normalizePath(getwd(), mustWork = TRUE)
project_root <- getOption("jenggala.project_root")
if (is.null(project_root)) project_root <- if (basename(app_dir) == "sampling_design") normalizePath(file.path(app_dir, "..", ".."), mustWork = TRUE) else app_dir
source(file.path(project_root, "R", "sampling_design.R"))
phase5_dir <- file.path(project_root, "outputs", "phase5")
if (!file.exists(file.path(phase5_dir, "frame_completeness.csv"))) stop("Run scripts/audit_candidate_respondents.R first")
phase5_completeness <- read.csv(file.path(phase5_dir, "frame_completeness.csv"), stringsAsFactors = FALSE)
phase5_districts <- read.csv(file.path(phase5_dir, "district_counts.csv"), stringsAsFactors = FALSE)
phase5_age <- read.csv(file.path(phase5_dir, "age_audit.csv"), stringsAsFactors = FALSE)
phase5_match <- read.csv(file.path(phase5_dir, "geography_match_summary.csv"), stringsAsFactors = FALSE)
metric <- function(name) phase5_completeness$n[match(name, phase5_completeness$measure)]

ui <- page_navbar(
  title = "Jenggala | Sampling Design Workbench",
  id = "phase6_nav",
  theme = bs_theme(version = 5, bg = "#F7F7FA", fg = "#252525", primary = "#315C72", base_font = font_collection("system-ui")),
  header = tagList(tags$style(HTML("body{background:#F7F7FA}.risk{padding:1rem;background:#FFF4E5;border-left:4px solid #C17B18;margin:1rem 0}.verified{padding:1rem;background:#EDF5F1;border-left:4px solid #467A49;margin:1rem 0}.small-note{color:#555;font-size:.92rem}.card{margin-bottom:.8rem}")),
    div(class = "container-fluid", h1("Sampling design workbench"),
      div(class = "risk", strong("Design status: DRAFT — selection disabled."),
        " No approved eligibility frame, complete PSU geography, or verified size measure exists. This workbench performs scenario calculations only."),
      fluidRow(column(3, textInput("design_version", "Scenario/design version", "draft-v1")),
        column(9, p(class = "small-note", "Scenario exports retain this version label and draft status. This field does not approve or lock a design."))))),
  tabPanel("Overview", value = "overview",
    fluidRow(column(4, card(card_header("Candidate frame"), h2(format(metric("records"), big.mark = ",")), p("records; not a verified eligible population"))),
      column(4, card(card_header("Geography incomplete"), h2(sprintf("%s / %s", metric("missing_kecamatan"), metric("records"))), p("records lack subdistrict assignment"))),
      column(4, card(card_header("Exact name matching"), h2(sprintf("%s matched", phase5_match$n[phase5_match$status == "exact_normalized_hierarchical_name"])), p("92 candidate records / seven village units; name-only, not code-validated")))),
    div(class = "risk", h3("Frame feasibility: blocked")),
    h3("District candidate-record counts (not population allocation)"), DTOutput("district_table"),
    p(class = "small-note", "These are candidate records only. They are not district population counts, eligible counts, or recommended sample allocations.")),
  tabPanel("Sample size & sensitivity", value = "size",
    sidebarLayout(sidebarPanel(width = 3,
      h4("Editable scenario assumptions"),
      numericInput("N", "Target population N (provisional)", 4000, min = 1, step = 100),
      selectInput("confidence", "Confidence level", choices = c("90%"=.90, "95%"=.95, "99%"=.99), selected = .95),
      numericInput("margin", "Margin of error", .05, min = .001, max = .5, step = .005),
      numericInput("p", "Expected proportion p", .5, min = .001, max = .999, step = .01),
      numericInput("deff", "Design effect", 1.5, min = 1, step = .1),
      numericInput("nonresponse", "Nonresponse rate", .10, min = 0, max = .95, step = .01),
      numericInput("cluster_size", "Respondents per PSU (scenario)", 10, min = 1, step = 1),
      p(class = "small-note", "Defaults are provisional planning values from Phase 5 discussions. The N=4,000 assumption is not verified.")),
      mainPanel(width = 9,
        div(class = "verified", strong("Calculation order"), p("SRS proportion formula → finite population correction → DEFF → completed interview target (ceiling) → nonresponse-adjusted contact target (ceiling). Nonresponse is applied once.")),
        uiOutput("size_warning"), DTOutput("sample_size_table"), h3("Sensitivity grid"),
        selectInput("sensitivity_axis", "Chart dimension", choices = c("Margin of error"="margin_error", "DEFF"="deff", "Nonresponse"="nonresponse")),
        plotOutput("sensitivity_plot", height = 360), DTOutput("sensitivity_table"),
        downloadButton("download_sensitivity", "Download scenario grid")))),
  tabPanel("Allocation scenarios", value = "allocation",
    p("Enter an independently verified denominator for each domain. The app does not populate these from candidate counts or unresolved BPS proxies."),
    fluidRow(column(2, numericInput("allocation_total", "Scenario completed sample total", 526, min = 0, step = 1)),
      column(3, selectInput("allocation_method", "Allocation method", choices = c("Proportional"="proportional", "Equal"="equal", "Minimum + remainder"="minimum_plus_proportional", "Custom"="custom"))),
      column(2, numericInput("minimum_each", "Minimum per district", 0, min = 0, step = 1)),
      column(2, actionButton("use_size_for_allocation", "Use calculator target")),
      column(3, downloadButton("download_allocation", "Download allocation scenario"))),
    textInput("denominator_basis", "Scenario denominator source/basis (name, year, definition)", "UNVERIFIED — replace with a reviewed scenario basis"),
    fluidRow(column(6, lapply(seq_len(nrow(phase5_districts)), function(i) numericInput(paste0("den_", i),
      paste0(phase5_districts$district[i], " verified denominator"), 0, min = 0, step = 100)))),
    conditionalPanel("input.allocation_method == 'custom'",
      p("Custom district sample counts; they must sum exactly to the scenario total."),
      fluidRow(column(6, lapply(seq_len(nrow(phase5_districts)), function(i) numericInput(paste0("custom_", i),
        paste0(phase5_districts$district[i], " custom allocation"), 0, min = 0, step = 1))))),
    DTOutput("allocation_table"),
    div(class = "risk", strong("Sex allocation is not estimated from the incomplete candidate frame."),
      " 170 candidate gender values are missing; frame distribution is not population truth. Any sex allocation requires an approved estimand and verified eligible-frame counts."),
    h4("Sex-category allocation scenario"),
    fluidRow(column(4, selectInput("sex_method", "Allocation", choices = c("Proportional verified counts"="proportional", "50:50"="50_50", "60:40"="60_40"))),
      column(4, numericInput("sex_L", "Verified eligible L count", 0, min = 0, step = 10)),
      column(4, numericInput("sex_P", "Verified eligible P count", 0, min = 0, step = 10))),
    textInput("sex_basis", "Eligible category-count source/basis", "UNVERIFIED — replace with a reviewed source and definition"),
    DTOutput("sex_allocation_table"),
    h3("Scenario feasibility"), DTOutput("feasibility_table")),
  tabPanel("Fieldwork planning", value = "fieldwork",
    p("Planning arithmetic only. No travel times, routes, enumerator assignments, or respondent roster are inferred."),
    fluidRow(column(3, dateInput("start_date", "Scenario start date", value = Sys.Date() + 7)),
      column(3, numericInput("enumerators", "Enumerators", 10, min = 1, step = 1)),
      column(3, numericInput("daily_rate", "Interviews / enumerator / working day", 2, min = .1, step = .1)),
      column(3, checkboxInput("sunday_work", "Include Sunday", FALSE))),
    h4("Operational capacity"), textOutput("fieldwork_summary"), DTOutput("calendar_table"),
    downloadButton("download_calendar", "Download calendar scenario"),
    h3("Monitoring and reserve rules"),
    p("Monitoring statuses are controlled by the project’s approved field protocol. A blank template can be exported; no sample identifiers are preloaded."),
    DTOutput("status_taxonomy"), downloadButton("download_monitoring", "Download blank monitoring template")),
  tabPanel("Methodology & decisions", value = "method",
    h3("Approval gate"),
    p("The sampling functions require a design object with status `approved`, `locked = TRUE`, and a non-empty approval identifier. The workbench does not create approvals or call selection functions. This is a transparent workflow guard, not an authentication system; approval must be recorded through the project's authorized review process."),
    h3("Current unapproved parameters"),
    DTOutput("assumptions_table"),
    h3("BPS variable suitability"),
    p("No current BPS indicator is approved as a PSU size measure or stratum. Agricultural-household definitions, units, comparability, and aggregation remain pending; household counts are not youth-farmer counts."),
    h3("Spatial coverage"),
    p("No candidate PSU coverage optimization, Moran’s I, or LISA is shown. Incomplete candidate geography and unresolved name-only matching make those outputs invalid at present."),
    p("See `docs/phase6_initial_audit.md`, the Phase 5 reports, and the Phase 6 decision package for evidence and limitations."))
)

server <- function(input, output, session) {
  observeEvent(input$use_size_for_allocation, updateNumericInput(session, "allocation_total", value = current_calc()$completed_interview_target))
  output$district_table <- renderDT(datatable(phase5_districts, rownames = FALSE, options = list(dom = "t", paging = FALSE)))
  current_calc <- reactive({
    req(input$N, input$confidence, input$margin, input$p, input$deff, input$nonresponse)
    validate(need(nzchar(trimws(input$design_version)), "Enter a scenario/design version."))
    x <- calculate_sample_size(N = input$N, confidence = as.numeric(input$confidence), margin_error = input$margin,
      p = input$p, deff = input$deff, nonresponse = input$nonresponse)
    x$respondents_per_psu <- input$cluster_size
    x$estimated_psu_count <- ceiling(x$completed_interview_target / input$cluster_size)
    x$scenario_version <- input$design_version
    x$approval_status <- "draft"
    x
  })
  output$size_warning <- renderUI({
    x <- current_calc()
    if (x$completed_interview_target > input$N || x$selected_contact_target > input$N) {
      div(class = "risk", strong("Population feasibility warning: "), "The requested completed/contact target exceeds N. Review finite-population and census implications; the calculator does not cap the result.")
    } else NULL
  })
  output$sample_size_table <- renderDT({
    x <- current_calc()
    labels <- c("population_N"="Target population N (scenario)", "confidence"="Confidence", "margin_error"="Margin of error",
      "expected_proportion"="Expected proportion", "z_critical"="Z critical", "srs_unadjusted"="SRS n0",
      "srs_fpc"="SRS with finite population correction", "deff_adjusted_completes"="DEFF-adjusted completes (unrounded)",
      "completed_interview_target"="Completed interview target", "nonresponse_rate"="Nonresponse rate",
      "selected_contact_target"="Selected/contact target", "expected_completes_at_rate"="Expected completes at assumed rate", "deff"="DEFF",
      "respondents_per_psu"="Respondents per PSU (scenario)", "estimated_psu_count"="Estimated PSU count (scenario)",
      "scenario_version"="Scenario version", "approval_status"="Approval status")
    datatable(data.frame(Measure = unname(labels[names(x)]), Value = as.character(unlist(x[1, ]))),
      rownames = FALSE, options = list(dom = "t", paging = FALSE))
  })
  sensitivity <- reactive({
    x <- build_sensitivity_grid(N = input$N, confidences = as.numeric(input$confidence),
      margins = c(.04, .05, .06), proportions = input$p, deffs = c(1.3, 1.5, 2),
      nonresponses = c(.05, .10, .15), respondents_per_psu = input$cluster_size)
    x$scenario_version <- input$design_version; x$approval_status <- "draft"; x
  })
  output$sensitivity_table <- renderDT(datatable(sensitivity(), rownames = FALSE, options = list(pageLength = 9, scrollX = TRUE)))
  output$sensitivity_plot <- renderPlot({
    x <- sensitivity(); x[[input$sensitivity_axis]] <- as.factor(x[[input$sensitivity_axis]])
    ggplot(x, aes(x = .data[[input$sensitivity_axis]], y = selected_contact_target, color = factor(deff), group = factor(deff))) +
      geom_line() + geom_point(size = 2) + facet_wrap(~nonresponse, labeller = label_both) +
      labs(x = input$sensitivity_axis, y = "Selected/contact target", color = "DEFF", title = "Illustrative assumptions; not an approved target") +
      theme_minimal(base_size = 12)
  })
  output$download_sensitivity <- downloadHandler(filename = function() "phase6_sample_size_sensitivity.csv", content = function(file) write.csv(sensitivity(), file, row.names = FALSE))
  allocation <- reactive({
    den <- vapply(seq_len(nrow(phase5_districts)), function(i) input[[paste0("den_", i)]] %||% 0, numeric(1))
    names(den) <- phase5_districts$district
    validate(need(sum(den, na.rm = TRUE) > 0, "Enter verified scenario denominators above zero for at least one district."))
    method <- input$allocation_method
    validate(need(nzchar(trimws(input$denominator_basis)) && !grepl("^UNVERIFIED", input$denominator_basis), "Replace the unverified scenario basis with a reviewed denominator source/definition."))
    if (method == "minimum_plus_proportional") ans <- allocate_sample(input$allocation_total, den, method, minimum = input$minimum_each)
    else if (method == "custom") {
      custom <- vapply(seq_len(nrow(phase5_districts)), function(i) input[[paste0("custom_", i)]] %||% 0, numeric(1))
      names(custom) <- phase5_districts$district
      ans <- allocate_sample(input$allocation_total, den, method, custom = custom)
    } else ans <- allocate_sample(input$allocation_total, den, method)
    ans$denominator_basis <- input$denominator_basis
    ans$scenario_version <- input$design_version; ans$approval_status <- "draft"; ans
  })
  output$allocation_table <- renderDT(datatable(allocation(), rownames = FALSE, options = list(dom = "t", paging = FALSE)))
  output$download_allocation <- downloadHandler(filename = function() "phase6_allocation_scenario.csv", content = function(file) write.csv(allocation(), file, row.names = FALSE))
  sex_allocation <- reactive({
    validate(need(input$sex_L + input$sex_P > 0, "Enter verified eligible-frame counts for L and P to assess feasibility."))
    validate(need(nzchar(trimws(input$sex_basis)) && !grepl("^UNVERIFIED", input$sex_basis), "Replace the unverified category-count basis with a reviewed source/definition."))
    ans <- allocate_sex(input$allocation_total, c(L = input$sex_L, P = input$sex_P), input$sex_method)
    ans$frame_count_basis <- input$sex_basis
    ans$scenario_version <- input$design_version; ans$approval_status <- "draft"; ans
  })
  output$sex_allocation_table <- renderDT(datatable(sex_allocation(), rownames = FALSE, options = list(dom = "t", paging = FALSE)))
  output$feasibility_table <- renderDT(datatable(data.frame(
    Scenario = c("Candidate-count PPS", "BPS total population PPS", "Agricultural-household PPS", "District/gender strata", "Spatially dispersed PSU design"),
    Status = c("Blocked", "Not ready", "Context only", "Diagnostic only", "Blocked"),
    Reason = c("Incomplete candidate geography and no approved target eligibility", "No verified target denominator", "Definition/unit/comparability/aggregation pending", "Age and gender missingness; parameters unapproved", "Only seven name-matched village units; no valid complete surface")),
    rownames = FALSE, options = list(pageLength = 5)))
  work_target <- reactive(current_calc()$selected_contact_target)
  calendar <- reactive({
    days <- if (isTRUE(input$sunday_work)) 1:7 else 1:6
    ans <- build_fieldwork_calendar(work_target(), input$start_date, input$daily_rate, input$enumerators, days)
    ans$scenario_version <- input$design_version; ans$approval_status <- "draft"; ans
  })
  output$fieldwork_summary <- renderText({ x <- calendar(); sprintf("Scenario: %d selected/contact slots over %d working days; capacity %s interviews per working day. Assumptions are editable and unapproved.", work_target(), nrow(x), format(input$enumerators * input$daily_rate, digits = 3)) })
  output$calendar_table <- renderDT(datatable(calendar(), rownames = FALSE, options = list(dom = "t", paging = FALSE)))
  output$download_calendar <- downloadHandler(filename = function() "phase6_fieldwork_calendar_scenario.csv", content = function(file) write.csv(calendar(), file, row.names = FALSE))
  status_taxonomy <- data.frame(Status = c("selected", "contact_attempted", "contacted", "interview_started", "completed", "refused", "not_contacted", "temporarily_unavailable", "ineligible", "replacement_activated", "reserve_selected", "pending_verification"), Meaning = c("Approved initial draw", "Attempt logged", "Reached respondent", "Interview started", "Complete", "Refusal", "No contact after protocol attempts", "Temporarily unavailable", "Eligibility failed under approved criteria", "Approved reserve activated", "Selected reserve", "Supervisor review required"))
  output$status_taxonomy <- renderDT(datatable(status_taxonomy, rownames = FALSE, options = list(dom = "t", paging = FALSE)))
  output$download_monitoring <- downloadHandler(filename = function() "phase6_blank_fieldwork_monitoring_template.csv", content = function(file) write.csv(new_fieldwork_monitoring_template(), file, row.names = FALSE))
  output$assumptions_table <- renderDT(datatable(data.frame(Parameter = c("Target population N", "Confidence", "Margin error", "Expected proportion", "DEFF", "Nonresponse", "Age band", "PSU measure", "Sex allocation", "Approval"),
    Current_value = c("4,000 illustrative", "95% provisional", "5% provisional", "0.5 conservative planning", "1.5 provisional", "10% scenario default", "18–29 unapproved", "None validated", "None approved", "Draft; not locked"), Status = rep("Requires review", 10)), rownames = FALSE, options = list(dom = "t", paging = FALSE)))
}

shinyApp(ui, server)
