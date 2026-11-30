library(shiny)
library(bslib)
library(DT)
library(ggplot2)
library(sf)

# One project root, one startup, one cached copy of each shared geography.
app_root <- normalizePath(getwd(), mustWork = TRUE)
project_root <- if (basename(app_root) == "dashboard") normalizePath("..", mustWork = TRUE) else app_root
options(jenggala.project_root = project_root)
source(file.path(project_root, "R", "spatial_diagnostics.R"), local = environment())

load_component <- function(path) {
  env <- new.env(parent = globalenv())
  sys.source(path, envir = env)
  list(env = env, ui = env$ui, server = env$server)
}
extract_page_content <- function(page) {
  body <- page[[5]][[1]]
  fragment <- body$children[vapply(body$children, inherits, logical(1), what = "bslib_fragment")][[1]]
  # page_navbar's fragment holds its local navigation and page content. Reuse both
  # without nesting another HTML document or loading a second Shiny application.
  shiny::tagList(fragment[[1]], fragment[[2]])
}

bps <- load_component(file.path(project_root, "dashboard", "modules", "data_story_bps.R"))
spatial <- load_component(file.path(project_root, "dashboard", "spatial", "app.R"))
sampling <- load_component(file.path(project_root, "dashboard", "sampling_design", "app.R"))

phase5_dir <- file.path(project_root, "outputs", "phase5")
phase5_completeness <- read.csv(file.path(phase5_dir, "frame_completeness.csv"), stringsAsFactors = FALSE)
phase5_districts <- read.csv(file.path(phase5_dir, "district_counts.csv"), stringsAsFactors = FALSE)
phase5_age <- read.csv(file.path(phase5_dir, "age_audit.csv"), stringsAsFactors = FALSE)
phase5_gender <- read.csv(file.path(phase5_dir, "gender_counts.csv"), stringsAsFactors = FALSE)
phase5_geo <- read.csv(file.path(phase5_dir, "geography_match_summary.csv"), stringsAsFactors = FALSE)
spatial_coverage_path <- file.path(project_root, "data/processed/spatial_coverage.csv")
spatial_coverage_data <- if (file.exists(spatial_coverage_path)) read.csv(spatial_coverage_path, stringsAsFactors = FALSE, check.names = FALSE) else NULL
shared_villages <- sf::st_read(file.path(project_root, "data/processed/admin_boundaries.gpkg"),
  layer = "villages_validated", quiet = TRUE)
assign("shared_villages", shared_villages, envir = spatial$env)
spatial_nav_content <- extract_page_content(spatial$ui)
bps_nav_content <- extract_page_content(bps$ui)
sampling_nav_content <- extract_page_content(sampling$ui)

phase5_n <- function(key) phase5_completeness$n[match(key, phase5_completeness$measure)]
all_districts <- sort(unique(as.character(bps$env$districts_all)))
spatial_label_to_key <- stats::setNames(spatial$env$spatial_target_districts$district,
  spatial$env$spatial_target_districts$district_label)

frame_story_ui <- tagList(
  h2("Respondent frame (Phase 5 aggregate audit)"),
  p("Candidate records describe the current source list, not the target population or confirmed eligible beneficiaries."),
  fluidRow(
    column(3, card(card_header("Candidate records"), h2(format(phase5_n("records"), big.mark = ",")), p("All eligibility remains undetermined"))),
    column(3, card(card_header("Age missing"), h2(phase5_n("age_missing")), p("No date-of-birth/reference-date field"))),
    column(3, card(card_header("Gender missing"), h2(phase5_n("gender_missing")), p("No imputation"))),
    column(3, card(card_header("Subdistrict missing"), h2(phase5_n("missing_kecamatan")), p("No respondent-level map")))
  ),
  fluidRow(column(6, h3("Candidate records by district"), DTOutput("unified_frame_districts")),
    column(6, h3("Provisional age classification"), plotOutput("unified_frame_age", height = 320))),
  div(class = "notice", strong("Geographic matching: "),
    sprintf("215 records have both village and subdistrict text; %s records match seven reference villages by strict name matching. %s complete text pairs remain unresolved. These are not code-validated matches.",
      phase5_geo$n[phase5_geo$status == "exact_normalized_hierarchical_name"],
      phase5_geo$n[phase5_geo$status == "unmatched_exact_name"])),
  p("The source has no defensible farmer-status field or approved eligibility criteria. Candidate counts must not be presented as population coverage or used as a PPS size measure."),
  # p("Full assessment: docs/respondent_frame_assessment.md.")
)

quality_story_ui <- tagList(
  h2("Data coverage and quality"),
  p("Coverage and missingness are shown separately from real-world absence. `Unknown`, `not available`, `unmatched`, and `missing` do not mean zero."),
  h3("Candidate-frame completeness measures"), DTOutput("unified_frame_quality"),
  h3("Spatial source coverage"), DTOutput("unified_spatial_coverage"),
  p("Spatial boundaries use the 2026 GDB reference extract. Agricultural and infrastructure source layers have uneven coverage and unverified vintages; see the Phase 4 coverage report."),
  p("Related reports: docs/data_quality_report.md and docs/spatial_coverage_report.md.")
)

sampling_overview_ui <- tagList(
  h2("Sampling decisions: current evidence"),
  div(class = "notice warning", strong("Selection status: blocked."),
    " No verified eligible-respondent roster, complete code-based candidate geography, or target-compatible PSU size measure is available. This dashboard provides diagnostics and scenarios only."),
  h3("Geographic assignment coverage"),
  fluidRow(column(4, card(card_header("Candidate rows"), h3(format(phase5_n("records"), big.mark = ",")))),
    column(4, card(card_header("Both village and subdistrict present"), h3(phase5_n("both_desa_kecamatan_present")))),
    column(4, card(card_header("Strict name-match records"), h3(phase5_geo$n[phase5_geo$status == "exact_normalized_hierarchical_name"])) )),
  p("These indicators describe the recorded candidate list. Candidate location missingness does not imply zero candidates in any administrative unit."),
  h3("Candidate-list and PSU feasibility"),
  DTOutput("unified_feasibility"),
  h3("Decision implication"),
  p("Do not use candidate-count PPS until the target population is approved and the frame is deduplicated, eligibility-screened, geographically resolved, and supplemented for undercoverage. Current BPS agricultural-household values remain context-only while definitions, units, comparability, and aggregation are pending."),
)

spatial_decision_ui <- tagList(
  h2("Spatial dispersion of administrative PSU geography"),
  p("This diagnostic measures spacing between validated village polygon centroids within each district. It describes administrative geography, not candidate locations, selected PSUs, travel distance, or target-population coverage."),
  actionButton("unified_run_spacing", "Calculate village-unit spacing"),
  p(class = "small-note", "Runs on request in district-specific projected CRSs; no respondent coordinates are used."),
  DTOutput("unified_spacing_table"),
  h3("Moran's I and LISA availability"),
  div(class = "notice", strong("No project indicator currently passes the spatial-statistics gate."),
    " Candidate village counts are unavailable for most units, and the seven name-matched units are too incomplete to form a defensible surface. District-level totals provide only five observations. Project Moran's I/LISA are therefore not estimated. Validated generic methods are covered by synthetic QA."),
  p("Methods are documented in docs/spatial_autocorrelation_methodology.md and docs/spatial_dispersion_methodology.md.")
)

decision_register <- data.frame(
  Decision = c("Target population and eligibility", "PSU definition/geographic frame", "PSU size measure", "Stratification and allocation", "Spatial diagnostics", "Final selection and weights"),
  Evidence = c("No approved target/farmer criteria; 201 age values missing", "Only 215/998 rows have full village/subdistrict text", "No verified target-compatible denominator", "Candidate counts are not population totals; gender missing in 170 rows", "Candidate Moran/LISA prerequisites fail", "No approved design or verified inclusion probabilities"),
  Recommendation = c("Approve criteria and age reference date", "Build complete code-validated PSU frame", "Validate eligible population counts by PSU", "Review district domains and feasible strata after frame repair", "Reassess after frame/indicator validation", "Keep execution blocked until authorized approval"),
  Status = c("Requires review", "Requires review", "Deferred", "Requires review", "Deferred", "Blocked"), stringsAsFactors = FALSE)

ui <- page_navbar(
  title = "Jenggala Baseline Youth",
  id = "jenggala_unified_nav",
  theme = bs_theme(version = 5, bg = "#F7F7FA", fg = "#252525", primary = "#5B3FD0", base_font = font_collection("system-ui")),
  header = tagList(
    tags$style(HTML("body{background:#F7F7FA}.navbar{background:#252525!important}.navbar-brand,.nav-link{color:white!important}.notice{padding:1rem;background:#F3F1FA;border-left:4px solid #5B3FD0;margin:.8rem 0}.notice.warning{background:#FFF4E5;border-color:#C17B18}.small-note{color:#555;font-size:.92rem}.card{margin-bottom:.8rem}div.form-group:has(#districts),div.form-group:has(#sp_districts){display:none!important}")),
    div(class = "container-fluid", h1(""),
      p("Data Story describes the evidence. Sampling Decisions evaluates its implications for a defensible baseline design."),
      fluidRow(column(6, selectizeInput("global_districts", "Shared district filter", choices = all_districts,
        selected = all_districts, multiple = TRUE, options = list(plugins = list("remove_button")))),
        column(6, p(class = "small-note", "District selection is synchronized across the BPS and landscape explorers. Clear all districts to inspect the empty state.")))
    )
  ),
  tabPanel("Data Story", value = "data_story",
    navset_card_tab(id = "data_story_sections",
      nav_panel("Overview", tagList(
        h2("Five-district agricultural and demographic context"),
        p("Explore source-traceable BPS-related indicators and mapped agricultural/infrastructure layers. The prepared BPS tables have uneven source-sheet coverage and pending definitions for many measures."),
        fluidRow(column(3, card(card_header("Project districts"), h2("5"))),
          column(3, card(card_header("Validated village boundaries"), h2("874"), p("2026 GDB reference extract"))),
          column(3, card(card_header("Candidate records"), h2(format(phase5_n("records"), big.mark = ",")), p("Not an eligible population"))),
          column(3, card(card_header("Full candidate geography"), h2(phase5_n("both_desa_kecamatan_present")), p("Village and subdistrict text present")))),
        p("Population/youth-farmer denominators, irrigation completeness, and directly comparable socioeconomic measures are not asserted where the validated data do not support them."),
      )),
      nav_panel("Agricultural & socioeconomic context", bps_nav_content),
      nav_panel("Agricultural landscape", spatial_nav_content),
      nav_panel("Respondent frame", frame_story_ui),
      nav_panel("Coverage & quality", quality_story_ui)
    )
  ),
  tabPanel("Sampling Decisions", value = "sampling_decisions",
    navset_card_tab(id = "sampling_decision_sections",
      nav_panel("Overview", sampling_overview_ui),
      nav_panel("Spatial distribution & dispersion", spatial_decision_ui),
      nav_panel("Scenarios & fieldwork", sampling_nav_content),
      nav_panel("Decision register", tagList(h2("Sampling design decision register"),
        p("Recommendations below are provisional or require review; none are approvals."),
        DTOutput("unified_decision_register"),
        p("Full decision rationale: docs/sampling_design_decisions.md.")))
    )
  ),
)

server <- function(input, output, session) {
  # Preserve each validated child server's outputs while sharing one Shiny session.
  bps$server(input, output, session)
  spatial$server(input, output, session)
  sampling$server(input, output, session)

  to_spatial <- function(labels) unname(spatial_label_to_key[labels])
  sync_all <- function(labels) {
    labels <- intersect(as.character(labels), all_districts)
    updateSelectizeInput(session, "global_districts", selected = labels)
    updateSelectizeInput(session, "districts", selected = labels)
    updateSelectizeInput(session, "sp_districts", selected = to_spatial(labels))
  }
  observeEvent(input$global_districts, {
    updateSelectizeInput(session, "districts", selected = input$global_districts)
    updateSelectizeInput(session, "sp_districts", selected = to_spatial(input$global_districts))
  }, ignoreInit = TRUE)
  observeEvent(input$districts, {
    if (!identical(sort(input$districts %||% character()), sort(input$global_districts %||% character()))) sync_all(input$districts %||% character())
  }, ignoreInit = TRUE)
  observeEvent(input$sp_districts, {
    labels <- names(spatial_label_to_key)[match(input$sp_districts %||% character(), spatial_label_to_key)]
    labels <- labels[!is.na(labels)]
    if (!identical(sort(labels), sort(input$global_districts %||% character()))) sync_all(labels)
  }, ignoreInit = TRUE)

  output$unified_frame_districts <- renderDT(datatable(phase5_districts, rownames = FALSE, options = list(dom = "tip", pageLength = 5)))
  output$unified_frame_quality <- renderDT(datatable(phase5_completeness, rownames = FALSE, options = list(pageLength = 9)))
  output$unified_spatial_coverage <- renderDT({
    validate(need(!is.null(spatial_coverage_data), "Phase 4 spatial coverage table is not available."))
    datatable(spatial_coverage_data, rownames = FALSE, filter = "top", options = list(pageLength = 8, scrollX = TRUE))
  })
  output$unified_frame_age <- renderPlot({
    labels <- c(proposed_18_29 = "18–29 proposed", outside_proposed_band = "Outside proposed band", age_unknown = "Age unknown")
    z <- phase5_age[phase5_age$status %in% names(labels), ]
    z$group <- factor(unname(labels[z$status]), levels = unname(labels))
    ggplot(z, aes(group, n, fill = group)) + geom_col(show.legend = FALSE) +
      labs(x = NULL, y = "Candidate records", title = "Proposed age range is not an approved eligibility rule") + theme_minimal(base_size = 12)
  })
  output$unified_feasibility <- renderDT(datatable(data.frame(
    Diagnostic = c("Eligible respondents", "Candidate subdistrict assignment", "Strict name match", "Verified PSU size measure", "Spatial candidate surface"),
    Finding = c("Not classified; eligibility criteria unapproved", "215 records have both village/subdistrict text; 783 missing subdistrict", "92 records / seven units; name-only", "None established", "Not available; missing geography is not zero"),
    `Design status` = c("Blocked", "Incomplete", "Unresolved", "Not ready", "Not estimable"), check.names = FALSE),
    rownames = FALSE, options = list(dom = "t", paging = FALSE)))
  output$unified_decision_register <- renderDT(datatable(decision_register, rownames = FALSE, options = list(pageLength = 6, scrollX = TRUE)))

  spacing_result <- eventReactive(input$unified_run_spacing, {
    withProgress(message = "Calculating administrative-unit spacing", value = 0, {
      incProgress(.25, detail = "Projecting validated village polygons by district")
      selected <- names(spatial_label_to_key)[match(input$global_districts, spatial_label_to_key)]
      selected <- selected[!is.na(selected)]
      z <- shared_villages[shared_villages$WADMKK %in% selected, , drop = FALSE]
      incProgress(.55, detail = "Computing nearest centroid distances")
      out <- village_spacing_by_district(z, district_col = "WADMKK")
      incProgress(.2, detail = "Summarizing km by district")
      out
    })
  }, ignoreInit = TRUE)
  output$unified_spacing_table <- renderDT({
    validate(need(!is.null(spacing_result()), "Select districts and run the diagnostic. This is spacing of administrative units, not candidate dispersion."))
    datatable(spacing_result(), rownames = FALSE, options = list(dom = "t", paging = FALSE))
  })
}

shinyApp(ui, server)
