library(shiny)
library(bslib)
library(sf)
library(leaflet)
library(DT)

project_root <- getOption("jenggala.project_root")
if (is.null(project_root)) project_root <- if (file.exists(file.path(getwd(), "R", "spatial_explorer_data.R"))) normalizePath(getwd(), mustWork = TRUE) else normalizePath("../..", mustWork = TRUE)
source(file.path(project_root, "R/spatial_explorer_data.R"), local = environment())
coverage_path <- file.path(project_root, "data/processed/spatial_coverage.csv")
metrics_path <- file.path(project_root, "outputs/spatial/spatial_metrics_by_district.csv")
if (!file.exists(coverage_path) || !file.exists(metrics_path)) stop("Spatial explorer outputs are missing. Run Rscript scripts/build_spatial_explorer_data.R from the project root.")
coverage_data <- read.csv(coverage_path, stringsAsFactors = FALSE, check.names = FALSE)
district_metrics <- read.csv(metrics_path, stringsAsFactors = FALSE, check.names = FALSE)
district_boundaries <- sf::st_read(file.path(project_root, "data/processed/admin_boundaries.gpkg"), layer = "districts_validated", quiet = TRUE)
cache_layers <- new.env(parent = emptyenv())
district_choices <- spatial_target_districts$district
district_labels <- stats::setNames(spatial_target_districts$district_label, district_choices)
sp_choices <- spatial_dataset_choices()
sp_choice_labels <- stats::setNames(sp_choices$label, sp_choices$choice)
map_layer_choices <- sp_choice_labels[names(sp_choice_labels) != "districts"]
sp_palette <- c("#5B3FD0", "#167D8D", "#C17B18", "#A94A65", "#467A49", "#626E7B", "#9B6A9F", "#6E8C5D", "#BE6F3A")
names(sp_palette) <- sp_choices$choice

get_cached_source <- function(choice) {
  if (identical(choice, "villages") && exists("shared_villages", envir = environment(), inherits = TRUE)) return(get("shared_villages", envir = environment(), inherits = TRUE))
  if (!exists(choice, envir = cache_layers, inherits = FALSE)) assign(choice, read_spatial_source(choice, project_root), envir = cache_layers)
  get(choice, envir = cache_layers, inherits = FALSE)
}

filter_source_features <- function(x, selected) {
  if (is.null(x) || !nrow(x) || !length(selected)) return(x[0, , drop = FALSE])
  known <- !is.na(x$map_district) & nzchar(x$map_district)
  keep <- rep(FALSE, nrow(x))
  keep[known] <- x$map_district[known] %in% selected
  if (any(!known)) {
    bounds <- district_boundaries[district_boundaries$WADMKK %in% selected, ]
    if (nrow(bounds)) keep[!known] <- lengths(sf::st_intersects(x[!known, ], bounds)) > 0L
  }
  # Exclude source features outside the selected administrative geometry from the map/table view.
  possible <- which(keep)
  if (length(possible)) {
    known_values <- unique(x$map_district[possible][!is.na(x$map_district[possible]) & nzchar(x$map_district[possible])])
    for (d in known_values) {
      idx <- possible[x$map_district[possible] == d]
      bounds <- district_boundaries[district_boundaries$WADMKK == d, ]
      keep[idx] <- if (nrow(bounds)) lengths(sf::st_intersects(x[idx, ], bounds)) > 0L else FALSE
    }
    unknown_idx <- possible[is.na(x$map_district[possible]) | !nzchar(x$map_district[possible])]
    if (length(unknown_idx)) {
      bounds <- district_boundaries[district_boundaries$WADMKK %in% selected, ]
      keep[unknown_idx] <- lengths(sf::st_intersects(x[unknown_idx, ], bounds)) > 0L
    }
  }
  x[keep, , drop = FALSE]
}

bind_attribute_rows <- function(xs) {
  xs <- Filter(function(z) !is.null(z) && nrow(z), xs)
  if (!length(xs)) return(data.frame())
  all_cols <- unique(unlist(lapply(xs, names), use.names = FALSE))
  xs <- lapply(xs, function(z) {
    for (nm in setdiff(all_cols, names(z))) z[[nm]] <- NA_character_
    z[, all_cols, drop = FALSE]
  })
  do.call(rbind, xs)
}

simplify_for_map <- function(x, selected) {
  if (is.null(x) || !nrow(x)) return(x)
  pieces <- list(); used_ids <- character()
  for (d in selected) {
    idx <- which(!is.na(x$map_district) & x$map_district == d)
    unknown <- which(is.na(x$map_district) | !nzchar(x$map_district))
    if (length(unknown)) {
      b <- district_boundaries[district_boundaries$WADMKK == d, ]
      idx <- unique(c(idx, unknown[lengths(sf::st_intersects(x[unknown, ], b)) > 0L]))
    }
    idx <- setdiff(idx, used_ids)
    if (!length(idx)) next
    used_ids <- c(used_ids, as.character(idx))
    epsg <- spatial_target_districts$epsg[match(d, spatial_target_districts$district)]
    y <- sf::st_transform(x[idx, ], epsg)
    y <- suppressWarnings(sf::st_simplify(y, dTolerance = 8, preserveTopology = TRUE))
    pieces[[length(pieces) + 1L]] <- sf::st_transform(y, 4326)
  }
  if (!length(pieces)) return(x[0, , drop = FALSE])
  do.call(rbind, pieces)
}

map_labels <- function(x) {
  choose <- function(nms) {
    nm <- nms[nms %in% names(x)][1]
    if (length(nm) && !is.na(nm)) as.character(x[[nm]]) else rep(NA_character_, nrow(x))
  }
  feature <- choose(c("WADMKD", "NAMOBJ", "NAMRJL", "name", "fclass", "q_name19", "JNSKBN", "JNSLDG"))
  district <- choose(c("map_district"))
  paste0(ifelse(is.na(feature) | !nzchar(feature), x$dataset_name, feature),
         ifelse(is.na(district) | !nzchar(district), "", paste0(" · ", district)),
         " · ", x$source_layer)
}

ui <- page_navbar(
  title = "Jenggala | Spatial explorer",
  id = "spatial_tabs",
  theme = bs_theme(version = 5, bg = "#F7F7FA", fg = "#252525", primary = "#5B3FD0", base_font = font_collection("system-ui")),
  header = tagList(
    tags$style(HTML("body{background:#F7F7FA}.navbar{background:#252525!important}.navbar-brand,.nav-link{color:white!important}.card,.tab-content{background:white}.coverage-note{padding:.8rem 1rem;background:#F3F1FA;border-left:4px solid #5B3FD0;margin:.6rem 0}.map-note{padding:.8rem 1rem;background:#FFF7E8;border-left:4px solid #C17B18;margin:.7rem 0}.spatial-details{padding:.8rem 1rem;background:#F3F1FA;border-radius:6px;margin:.6rem 0}")),
    div(class = "container-fluid", h1("Spatial Agricultural and Environmental Explorer"),
      p("Explore validated boundaries and mapped agricultural/infrastructure source layers. Mapped features describe available data coverage, not a complete census of real-world conditions."),
      fluidRow(
        column(4, selectizeInput("sp_districts", "Kabupaten", choices = district_choices, selected = district_choices, multiple = TRUE, options = list(plugins = list("remove_button")))),
        column(4, checkboxGroupInput("map_layers", "Source overlays", choices = map_layer_choices, selected = character(), inline = TRUE)),
        column(2, selectInput("basemap", "Basemap", choices = c("CartoDB Positron" = "CartoDB.Positron", "OpenStreetMap" = "OpenStreetMap.Mapnik"))),
        column(2, sliderInput("layer_opacity", "Layer opacity", min = .15, max = 1, value = .72, step = .05))
      ), actionButton("sp_reset", "Reset view", class = "btn-outline-secondary"),
      span(" · Mapped polygons, roads, points and administrative boundaries remain separate source layers.", class = "text-muted")
    )
  ),
  tabPanel("Overview", value = "sp_overview",
    h2("Spatial context and data availability"),
    p("District and village boundaries are from Ministry of Home Affairs, 2026; thematic data retain their source worksheet/layer identity."),
    fluidRow(column(3, card(card_header("Study districts"), h3("5"))),
      column(3, card(card_header("Catalogued source layers"), h3(textOutput("layer_count", inline = TRUE)))),
      column(3, card(card_header("Paddy-source records"), h3(textOutput("paddy_total", inline = TRUE)))),
      column(3, card(card_header("OSM road segments intersecting study area"), h3(textOutput("road_total", inline = TRUE))))),
    div(class = "map-note", strong("Coverage warning: "), "Missing or empty mapped layers are not evidence that the real-world feature is absent. No river network was found. The Kupang irrigation source layer is empty."),
    h3("District context"), DTOutput("district_summary"),
    h3("Coverage matrix"), p("Status values: complete, partial, unknown, not_available."),
    DTOutput("coverage_table")
  ),
  tabPanel("Interactive map", value = "sp_map_tab",
    p(class = "coverage-note", "Select one or more districts and turn on source layers. Large source layers are simplified for display only; the underlying source features remain unchanged for tables and downloads."),
    leafletOutput("spatial_map", height = "690px"),
    h3("Selected feature"), uiOutput("feature_details")
  ),
  tabPanel("Data explorer", value = "sp_data_tab",
    fluidRow(column(6, selectInput("data_source", "Source layer family", choices = sp_choice_labels, selected = "paddy")),
      column(6, p("The table is limited to features intersecting the selected district geometries. Original source attributes are retained where available."))),
    downloadButton("download_spatial_csv", "Download filtered CSV"),
    downloadButton("download_spatial_gpkg", "Download filtered GeoPackage"),
    DTOutput("spatial_data_table"),
    h3("Coverage records for this selection"), DTOutput("selected_coverage")
  ),
  # footer = p("Phase 4 · Descriptive spatial exploration · No spatial inference or respondent mapping", class = "text-muted")
)

server <- function(input, output, session) {
  observeEvent(input$sp_reset, {
    updateSelectizeInput(session, "sp_districts", selected = district_choices)
    updateCheckboxGroupInput(session, "map_layers", selected = character())
    updateSliderInput(session, "layer_opacity", value = .72)
  })
  selected_districts <- reactive(if (length(input$sp_districts)) input$sp_districts else character())
  selected_bounds <- reactive(district_boundaries[district_boundaries$WADMKK %in% selected_districts(), ])
  selected_layers <- reactive({
    ids <- input$map_layers %||% character()
    lapply(ids, function(id) filter_source_features(get_cached_source(id), selected_districts())) |> stats::setNames(ids)
  })
  output$layer_count <- renderText(length(unique(coverage_data$dataset_id)))
  output$paddy_total <- renderText(format(max(coverage_data$source_feature_count[coverage_data$dataset_id == "paddy"], na.rm = TRUE), big.mark = ","))
  output$road_total <- renderText({
    x <- filter_source_features(get_cached_source("osm_roads"), selected_districts())
    length(unique(x$spatial_id))
  })
  output$district_summary <- renderDT({
    z <- district_metrics[district_metrics$district %in% selected_districts(), c("district_label", "paddy_source_feature_count", "paddy_polygon_area_sum_ha", "paddy_area_crs", "osm_road_source_feature_count_intersecting", "osm_length_intersecting_segments_km", "road_length_crs"), drop = FALSE]
    names(z) <- c("Kabupaten", "Paddy source records (wadmkk)", "Area sum by source district (ha; not clipped)", "Area CRS", "OSM segments intersecting", "Length of full intersecting segments (km)", "Length CRS")
    datatable(z, rownames = FALSE, options = list(dom = "tip", pageLength = 5, scrollX = TRUE))
  })
  output$coverage_table <- renderDT({
    z <- coverage_data[coverage_data$district %in% selected_districts(), c("dataset_name", "category", "district", "source_year", "source_feature_count", "feature_count", "feature_count_basis", "geometry_type", "coverage_status", "comparability_status", "coverage_notes", "quality_status"), drop = FALSE]
    names(z) <- c("Dataset", "Category", "Kabupaten", "Source year", "Source features", "District count", "Count basis", "Geometry", "Coverage", "Comparability", "Coverage notes", "Quality status")
    datatable(z, rownames = FALSE, filter = "top", options = list(pageLength = 12, scrollX = TRUE))
  })
  output$spatial_map <- renderLeaflet({
    selected <- selected_districts()
    validate(need(length(selected) > 0, "Select at least one district."))
    bd <- selected_bounds()
    provider <- input$basemap %||% "CartoDB.Positron"
    map <- leaflet(options = leafletOptions(preferCanvas = TRUE, minZoom = 4)) |>
      addProviderTiles(provider, group = "Basemap")
    layers <- selected_layers()
    legend_cols <- character(); legend_labels <- character()
    for (i in seq_along(layers)) {
      id <- names(layers)[i]; x <- layers[[i]]
      if (is.null(x) || !nrow(x)) next
      x$map_label <- map_labels(x)
      x <- simplify_for_map(x, selected)
      if (!nrow(x)) next
      color <- unname(sp_palette[id])
      group <- sp_choice_labels[id]
      if (any(sf::st_geometry_type(x) %in% c("POLYGON", "MULTIPOLYGON", "GEOMETRY"))) {
        map <- map |> addPolygons(data = x, group = group, layerId = ~spatial_id, label = ~map_label,
          color = color, weight = 1, opacity = .9, fillColor = color, fillOpacity = input$layer_opacity %||% .72,
          popup = ~htmltools::htmlEscape(map_label), highlightOptions = highlightOptions(weight = 2, bringToFront = TRUE))
      } else if (any(sf::st_geometry_type(x) %in% c("LINESTRING", "MULTILINESTRING", "GEOMETRY"))) {
        map <- map |> addPolylines(data = x, group = group, layerId = ~spatial_id, label = ~map_label,
          color = color, weight = 2, opacity = input$layer_opacity %||% .72, popup = ~htmltools::htmlEscape(map_label))
      } else {
        map <- map |> addCircleMarkers(data = x, group = group, layerId = ~spatial_id, label = ~map_label,
          radius = 4, color = color, fillColor = color, fillOpacity = input$layer_opacity %||% .72,
          popup = ~htmltools::htmlEscape(map_label))
      }
      legend_cols <- c(legend_cols, color); legend_labels <- c(legend_labels, unname(group))
    }
    if (length(legend_cols)) map <- map |> addLegend(position = "bottomright", colors = legend_cols, labels = legend_labels, title = "Visible source layers", opacity = 1)
    # Administrative outlines are always shown as a geographic reference.
    if (nrow(bd)) map <- map |> addPolygons(data = bd, group = "Target district boundaries", layerId = ~paste0("district_", WADMKK),
      label = ~canonical_district_label, fill = FALSE, color = "#252525", weight = 2, opacity = .85)
    map <- map |> addLayersControl(overlayGroups = c(unname(sp_choice_labels[input$map_layers %||% character()]), "Target district boundaries"),
      options = layersControlOptions(collapsed = TRUE))
    bb <- sf::st_bbox(bd)
    map |> fitBounds(bb[["xmin"]], bb[["ymin"]], bb[["xmax"]], bb[["ymax"]])
  })
  clicked_id <- reactive({
    a <- input$spatial_map_shape_click$id
    b <- input$spatial_map_marker_click$id
    if (!is.null(a) && nzchar(a)) a else b
  })
  current_map_features <- reactive({
    xs <- selected_layers()
    bind_attribute_rows(lapply(xs, spatial_public_attributes))
  })
  output$feature_details <- renderUI({
    id <- clicked_id(); x <- current_map_features()
    if (is.null(id) || !nrow(x) || !"spatial_id" %in% names(x)) return(div(class = "spatial-details", "Click a mapped source feature to inspect its available attributes."))
    row <- x[x$spatial_id == id, , drop = FALSE]
    if (!nrow(row)) return(div(class = "spatial-details", "The selected item is an administrative boundary. Select a source feature to inspect attributes."))
    tableOutput("selected_feature_table")
  })
  output$selected_feature_table <- renderTable({
    id <- clicked_id(); x <- current_map_features()
    if (is.null(id) || !nrow(x) || !"spatial_id" %in% names(x)) return(NULL)
    row <- x[x$spatial_id == id, , drop = FALSE]
    if (!nrow(row)) return(NULL)
    as.data.frame(t(row[1, , drop = FALSE]), stringsAsFactors = FALSE)
  }, rownames = TRUE, colnames = FALSE)
  explorer_source <- reactive(filter_source_features(get_cached_source(input$data_source %||% "paddy"), selected_districts()))
  explorer_attributes <- reactive(spatial_public_attributes(explorer_source()))
  output$spatial_data_table <- renderDT({
    z <- explorer_attributes()
    validate(need(nrow(z) > 0, "No source records intersect the selected district(s)."))
    datatable(z, rownames = FALSE, filter = "top", options = list(pageLength = 15, scrollX = TRUE, deferRender = TRUE))
  }, server = TRUE)
  output$selected_coverage <- renderDT({
    z <- coverage_data[coverage_data$dataset_id %in% spatial_group_ids()[[input$data_source %||% "paddy"]] & coverage_data$district %in% selected_districts(),
      c("district", "source_feature_count", "feature_count", "feature_count_basis", "coverage_status", "coverage_notes"), drop = FALSE]
    datatable(z, rownames = FALSE, options = list(dom = "tip", pageLength = 8, scrollX = TRUE))
  })
  output$download_spatial_csv <- downloadHandler(
    filename = function() paste0(input$data_source %||% "spatial", "_filtered.csv"),
    content = function(file) write_spatial_csv(explorer_source(), file)
  )
  output$download_spatial_gpkg <- downloadHandler(
    filename = function() paste0(input$data_source %||% "spatial", "_filtered.gpkg"),
    content = function(file) write_spatial_gpkg(explorer_source(), file)
  )
}

shinyApp(ui, server)
