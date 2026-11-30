library(shiny)
library(bslib)
library(dplyr)
library(ggplot2)
library(plotly)
library(DT)

project_root <- getOption("jenggala.project_root")
if (is.null(project_root)) project_root <- if (file.exists(file.path(getwd(), "R", "dashboard_data.R"))) normalizePath(getwd(), mustWork = TRUE) else normalizePath("..", mustWork = TRUE)
source(file.path(project_root, "R/dashboard_data.R"), local = environment())
dashboard_data <- load_dashboard_data(project_root)
table_map <- dashboard_table_map()
districts_all <- sort(unique(dashboard_data$district))
categories_all <- sort(unique(na.omit(dashboard_data$category)))
district_palette <- c("#5B3FD0", "#167D8D", "#C17B18", "#A94A65", "#467A49")
names(district_palette) <- districts_all

table_ui <- function(id, title, subtitle) {
  tabPanel(title, value = id,
    p(class = "section-intro", subtitle),
    uiOutput(paste0(id, "_coverage")),
    selectInput(paste0(id, "_metric"), "Indicator", choices = character()),
    plotlyOutput(paste0(id, "_plot"), height = "440px"),
    uiOutput(paste0(id, "_story")),
    h3("Underlying records"),
    downloadButton(paste0(id, "_download"), "Download filtered CSV"),
    DTOutput(paste0(id, "_table")),
    tags$details(class = "definition-note", tags$summary("Definitions, units and cautions"),
      p("District comparisons are conditional on matching indicator labels, source sheets and geographic coverage. The faceted view retains the district dimension so differing kecamatan counts are visible."))
  )
}

ui <- page_navbar(
  title = "Jenggala | Agricultural context",
  id = "dashboard_tabs",
  theme = bs_theme(version = 5, bg = "#F7F7FA", fg = "#252525", primary = "#5B3FD0", base_font = font_collection("system-ui")),
  header = tagList(tags$style(HTML("body{background:#F7F7FA}.navbar{background:#252525!important}.navbar-brand,.nav-link{color:white!important}.card,.tab-content{background:white}.section-intro{color:#555;max-width:1000px}.definition-note{margin:1rem 0;padding:1rem;background:#F3F1FA;border-left:4px solid #5B3FD0}.coverage{padding:.8rem 1rem;margin:.7rem 0;background:#F3F1FA;border-radius:6px}.story{padding:.8rem 1rem;margin:.8rem 0;border-left:3px solid #5B3FD0;background:#FAF9FD}.dataTables_wrapper{margin-top:.8rem}")),
    div(class = "container-fluid", h1("Agricultural structure across five districts"),
      p("Exploratory views of the 2023 BPS-related. Select districts and geographic level; each section preserves its source-sheet lineage."),
      fluidRow(column(4, selectizeInput("districts", "Kabupaten", choices = districts_all, selected = districts_all, multiple = TRUE, options = list(plugins = list("remove_button")))),
        column(4, selectInput("level", "Geographic level", choices = c("All levels", "district", "kecamatan"), selected = "All levels")),
        column(4, selectInput("category", "Indicator category", choices = c("All categories", categories_all), selected = "All categories"))),
      actionButton("reset", "Reset filters", class = "btn-outline-secondary"),
      p("Reference year: 2023.", class = "text-muted")
    )
  ),
  tabPanel("Overview", value = "overview", h2("How to use this dashboard"),
    p("Choose one or more districts, a geographic level, and optionally an indicator category. Open a table section to select a reported metric, inspect its geographic pattern, and download the filtered records."),
    p("These are descriptive context indicators. Counts are not normalized by population, agricultural area, or another denominator unless the source explicitly provides that measure. Do not add overlapping entity or subsector counts."),
    h3("Coverage snapshot"), tableOutput("coverage_snapshot"),
    p("The source archive has incomplete and uneven worksheet coverage. A blank district in a section means no corresponding numeric record was available in that mapped sheet family; it does not mean zero."),
    h3("Source and interpretation"), p("The inputs are data/processed/bps_kecamatan_metrics.parquet, bps_district_metrics.parquet and bps_metric_dictionary.csv. The prepared workbook metrics are not a direct official BPS microdata feed. See the dashboard methodology and indicator catalogue in docs/.")
  ),
  table_ui("table_1_1", "Holdings & commodities", "Individual agricultural holdings and cultivated commodity records. The available prepared sheets are not guaranteed to contain the complete commodity universe."),
  table_ui("table_5_3", "Land users & gurem", "Reported agricultural land use and Petani Gurem indicators. Household, holding and farmer counts are distinct measures."),
  table_ui("table_2_1_5", "Enterprise types", "Agricultural households, corporations and other agricultural holdings by the source workbook categories."),
  table_ui("table_2_1_6", "Holdings by subsector", "Individual agricultural holdings by reported subsector. Do not sum subsector values unless the source definitions establish mutually exclusive categories."),
  table_ui("table_3_1", "Holders by age", "Agricultural holder/manager counts by age group where represented in the prepared sheets."),
  table_ui("table_3_2", "Holders by gender", "Agricultural holder/manager counts by gender where represented in the prepared sheets."),
  table_ui("table_1_1_commodities", "Top commodities", "Commodity rankings are shown only for records present in the mapped prepared sheets; no claim is made that these are exhaustive district top-ten lists."),
  # footer = p("Jenggala research dashboard", class = "text-muted")
)

server <- function(input, output, session) {
  observeEvent(input$reset, {
    updateSelectizeInput(session, "districts", selected = districts_all)
    updateSelectInput(session, "level", selected = "All levels")
    updateSelectInput(session, "category", selected = "All categories")
  })
  filtered_base <- reactive({
    x <- dashboard_data
    if (length(input$districts)) x <- x[x$district %in% input$districts, , drop = FALSE] else x <- x[0, , drop = FALSE]
    if (!is.null(input$level) && input$level != "All levels") x <- x[tolower(x$geographic_level) == tolower(input$level), , drop = FALSE]
    if (!is.null(input$category) && input$category != "All categories") x <- x[x$category == input$category, , drop = FALSE]
    x
  })
  output$coverage_snapshot <- renderTable({
    do.call(rbind, lapply(seq_len(nrow(table_map)), function(i) {
      x <- dashboard_section_data(filtered_base(), table_map$table_id[i])
      data.frame(Section = table_map$table_label[i], `Numeric records` = nrow(x), Districts = length(unique(x$district)), `Source sheets` = length(unique(x$source_sheet)), check.names = FALSE)
    }))
  }, striped = TRUE, bordered = FALSE, spacing = "s")

  for (i in seq_len(nrow(table_map))) local({
    id <- table_map$table_id[i]
    section_label <- table_map$table_label[i]
    section <- reactive(dashboard_section_data(filtered_base(), id))
    observe({
      x <- section()
      if (!nrow(x)) {
        updateSelectInput(session, paste0(id, "_metric"), choices = character(), selected = character())
      } else {
        labels <- ifelse(!is.na(x$metric_label) & nzchar(x$metric_label), x$metric_label, x$metric)
        labels[is.na(labels) | !nzchar(labels)] <- "Unlabeled metric"
        pairs <- unique(data.frame(metric_id = x$metric_id, display = paste0(labels, "  [", x$source_sheet, " :: ", x$metric, "]"), stringsAsFactors = FALSE))
        pairs <- pairs[!is.na(pairs$metric_id) & nzchar(pairs$metric_id), , drop = FALSE]
        choices <- stats::setNames(pairs$metric_id, pairs$display)
        updateSelectInput(session, paste0(id, "_metric"), choices = choices, selected = if (length(choices)) unname(choices[1]) else character())
      }
    })
    selected <- reactive({
      x <- section()
      metric_id <- input[[paste0(id, "_metric")]]
      if (is.null(metric_id) || !nzchar(metric_id)) return(x[0, , drop = FALSE])
      x[x$metric_id == metric_id, , drop = FALSE]
    })
    output[[paste0(id, "_coverage")]] <- renderUI({
      x <- section()
      if (!nrow(x)) return(div(class = "coverage", strong("No numeric records match the current filters."), " Missing coverage is not treated as zero."))
      div(class = "coverage", strong(paste(length(unique(x$district)), "of", length(districts_all), "selected districts represented")),
          sprintf(" · %s numeric records · %s source sheets · %s geographic levels", nrow(x), length(unique(x$source_sheet)), paste(sort(unique(x$geographic_level)), collapse = ", ")))
    })
    output[[paste0(id, "_plot")]] <- renderPlotly({
      x <- selected()
      validate(need(nrow(x) > 0, "No records for this selection."))
      level_label <- ifelse(tolower(x$geographic_level) == "kecamatan", x$kecamatan, x$district)
      x$geo_label <- ifelse(is.na(level_label) | !nzchar(level_label), x$district, level_label)
      x <- x[order(x$value, decreasing = TRUE), , drop = FALSE]
      if (nrow(x) > 150) x <- x[seq_len(150), , drop = FALSE]
      y_title <- unique(na.omit(x$unit))[1]
      if (!length(y_title) || is.na(y_title) || !nzchar(y_title)) y_title <- "Reported numeric value"
      p <- ggplot(x, aes(x = reorder(geo_label, value), y = value, color = district,
                         text = paste0("District: ", district, "<br>Geography: ", geo_label,
                                       "<br>Value: ", format(value, big.mark = ",", scientific = FALSE),
                                       "<br>Source sheet: ", source_sheet, "<br>Metric: ", metric))) +
        geom_point(size = 2.7, alpha = .85) + coord_flip() +
        facet_wrap(~district, scales = "free_y") +
        scale_color_manual(values = district_palette, drop = FALSE) +
        labs(x = NULL, y = y_title, color = "Kabupaten") +
        theme_minimal(base_size = 12) + theme(legend.position = "none", panel.grid.minor = element_blank(), strip.text = element_text(face = "bold"))
      ggplotly(p, tooltip = "text")
    })
    output[[paste0(id, "_story")]] <- renderUI({
      x <- selected()
      if (!nrow(x)) return(div(class = "story", "Select an indicator with numeric coverage to see its data summary."))
      top <- x[which.max(x$value), , drop = FALSE]
      low <- x[which.min(x$value), , drop = FALSE]
      div(class = "story", strong("Observed range: "),
        sprintf("%s (%s) is highest at %s; %s (%s) is lowest at %s. These are reported values, not rates. Only records available in the selected source sheets are included.",
          top$district[1], ifelse(is.na(top$kecamatan[1]), "district level", top$kecamatan[1]), format(top$value[1], big.mark = ",", scientific = FALSE),
          low$district[1], ifelse(is.na(low$kecamatan[1]), "district level", low$kecamatan[1]), format(low$value[1], big.mark = ",", scientific = FALSE)))
    })
    table_data <- reactive({
      x <- selected()
      cols <- intersect(c("district", "geographic_level", "kecamatan", "metric_id", "source_table", "source_file", "source_sheet", "metric", "metric_label", "category", "subsector", "commodity", "enterprise_type", "age_group", "gender", "value", "unit", "year", "denominator", "definition", "aggregation_rule", "validation_status", "comparable_across_districts", "comparability_notes"), names(x))
      x[, cols, drop = FALSE]
    })
    output[[paste0(id, "_table")]] <- renderDT({
      tbl <- table_data()
      labels <- c(district = "Kabupaten", geographic_level = "Level", kecamatan = "Kecamatan", metric_id = "Indicator ID", source_table = "Source table", source_file = "Source file", source_sheet = "Source sheet", metric = "Original metric", metric_label = "Label", category = "Category", subsector = "Subsector", commodity = "Commodity", enterprise_type = "Enterprise type", age_group = "Age group", gender = "Gender", value = "Reported value", unit = "Unit", year = "Reference year", denominator = "Denominator", definition = "Definition", aggregation_rule = "Aggregation", validation_status = "Validation", comparable_across_districts = "Comparability", comparability_notes = "Comparability note")
      names(tbl) <- unname(labels[names(tbl)])
      datatable(tbl, rownames = FALSE, filter = "top", options = list(pageLength = 10, scrollX = TRUE, dom = "tip"))
    })
    output[[paste0(id, "_download")]] <- downloadHandler(
      filename = function() paste0(id, "_filtered.csv"),
      content = function(file) write.csv(table_data(), file, row.names = FALSE, na = "")
    )
  })
}

shinyApp(ui, server)
