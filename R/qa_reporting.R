md_table <- function(x) {
  if(!nrow(x)) return("_No rows._\n")
  x[] <- lapply(x,function(z) ifelse(is.na(z),"",as.character(z)))
  h <- paste0("| ",paste(names(x),collapse=" | ")," |")
  sep <- paste0("| ",paste(rep("---",ncol(x)),collapse=" | ")," |")
  rows <- apply(x,1,function(r) paste0("| ",paste(gsub("\\|","/",r),collapse=" | ")," |"))
  paste(c(h,sep,rows),collapse="\n")
}
generate_qa_report <- function(cfg) {
  readq <- function(n) utils::read.csv(file.path(cfg$qa_dir,n),stringsAsFactors=FALSE,check.names=FALSE)
  geo <- readq("geometry_qa.csv"); cov <- readq("boundary_coverage.csv")
  match <- readq("administrative_match_rates.csv"); bps <- readq("bps_numeric_qa.csv")
  bps_coverage <- readq("bps_district_coverage.csv")
  district_pairs <- readq("district_pair_overlaps.csv")
  resp <- readq("respondent_data_quality.csv"); layers <- readq("geospatial_layer_qa.csv")
  paddy <- utils::read.csv(file.path(cfg$output_dir,"paddy_area_by_district.csv"),stringsAsFactors=FALSE)
  districts <- utils::read.csv(file.path(cfg$output_dir,"district_crosswalk.csv"),stringsAsFactors=FALSE)
  writeLines(c("# Administrative crosswalk report","",
    "Generated from source records by the Phase 2 pipeline. Codes are kept as text. Exact-code and exact-name matches are distinguished; duplicated blank-code rows stay unresolved.","",
    "## Match counts","",md_table(match),"",
    "## Interpretation","",
    "SQLite village_data and the 2026 GDB have 871 exact KDEPUM code matches and one exact hierarchical name match. Two Takalar records remain ambiguous: their KDEPUM is blank and the hierarchical label is duplicated. The exported crosswalk preserves the two SQLite rows and the two reference features separately to avoid a many-to-many join.","",
    "Within the target area, 856 GDB–Dukcapil village names match one-to-one. Duplicate-name relationships leave 3 GDB features and 4 Dukcapil records ambiguous; 15 GDB features have no Dukcapil name match. The remaining 113 Dukcapil features carry district labels outside the five target aliases. See `administrative_name_relationships.csv` and the review CSVs for exact rows. Name matches remain pending code/vintage review; they are not official-code validation.","",
    "Dukcapil’s concatenated 10-character `kode_desa_` is retained as text. Its separate DBF component fields are numeric, so crosswalk code components are split from the full string rather than used as join keys.","",
    "## District codes","",md_table(districts[c("WADMKK","canonical_district_label","KDPKAB","canonical_code","canonical_code_check","match_status")]),"",
    "The raw boundary label `Kupang` with district code `53.01` is represented as canonical `Kabupaten Kupang`. A generic `Kupang` name remains ambiguous without its source context or code; `Kota Kupang` is not in the target alias map.","",
    "`district_crosswalk.csv`, `kecamatan_crosswalk.csv`, `village_crosswalk.csv`, `dukcapil_unmatched_review.csv`, and `village_crosswalk_name_only_and_exceptions.csv` preserve source labels and statuses. No fuzzy matches are performed.",""),file.path(cfg$project_root,"docs","administrative_crosswalk_report.md"))
  writeLines(c("# Data quality report","",
    paste0("Generated: ",format(Sys.time(),tz="Asia/Jakarta",usetz=TRUE)),"",
    "## Administrative geometries","",md_table(geo),"",md_table(cov),"",
    paste0("The 5 district polygons were invalid before repair and valid after `st_make_valid`; feature count stayed at 5. Among 874 2026 GDB village polygons, 1 was invalid before repair, none after, and feature count stayed 874. Coverage flags use positive-area polygon overlap; boundary-only contact is not counted as overlap. Check `boundary_coverage.csv` and `village_boundary_assignment_review.csv` for cross-district overlap or outside features. Positive-area overlaps among district polygons: ",nrow(district_pairs),". A full-study gap test is not reported because the five districts are geographically separated; coverage checks focus on village assignments to target district polygons."),"",
    "No pre/post area delta is reported: invalid input geometries do not provide a reliable baseline for interpreting repair-area changes. Geometry types remained MULTIPOLYGON in the two administrative layers.","",
    "## GIS layers","",paste0("Processed ",nrow(layers)," shapefile sources. Empty layers are retained in QA but omitted from the thematic GeoPackage. See `outputs/qa/geospatial_layer_qa.csv` for per-layer geometry/coverage counts."),"",
    "## Paddy area comparison","",md_table(paddy),"",
    "Calculated geometry area is converted from square metres to hectares. The source `luas_polyg` unit has not been independently confirmed, so the numeric comparison is diagnostic only and is not treated as an approved area estimate.","",
    "## BPS metrics","",md_table(bps),"",md_table(bps_coverage),"",
    paste0("Duplicate-key rows flagged: ",nrow(readq("bps_duplicate_metric_keys.csv")),". Negative values are review flags, not automatically errors: some source metrics may represent change or difference. The source SQLite file was opened read-only by the pipeline and is not rewritten."),"",
    paste0("Candidate missing district-by-metric rows for review: ",nrow(readq("bps_metric_coverage_review.csv")),". This is a diagnostic only; source-sheet names and metric labels can differ across districts, so it is not a confirmed missingness count."),"",
    "## Candidate workbook (aggregate only)","",md_table(resp),"",
    "No row-level candidate fields are written. Public cell output uses a threshold of 5; location outputs are review-only. The proposed age range 18–29 is a flag, not a determination of eligibility.","",
    "## Unresolved","",
    "- Two Takalar code-less village records have duplicate hierarchy labels.",
    "- Dukcapil exact name matches still need code/vintage validation; 14 target GDB village features have no Dukcapil name match, and ambiguous/unmatched records remain in review CSVs.",
    "- Several district village polygons have positive-area overlap/outside flags; investigate against authoritative boundary vintage.",
    "- BPS metric definitions, units, comparable aggregation rules, and negative values require source workbook/table-note review.",
    "- No probability sampling design or frame weights were inferred.",""),file.path(cfg$project_root,"docs","data_quality_report.md"))
  dict <- utils::read.csv(file.path(cfg$output_dir,"bps_metric_dictionary.csv"),stringsAsFactors=FALSE)
  writeLines(c("# Data dictionary","",
    "## Processed administrative data","",
    "`admin_boundaries.gpkg` contains raw `districts`, repaired `districts_validated`, source-vintage `villages`, and repaired `villages_validated`. Codes such as `KDEPUM` remain character strings. The 2026 GDB was used as the village polygon reference because it is the boundary source already used by the existing pipeline and exactly aligns to the 874-row SQLite geography except the explicitly unresolved blank-code records.","",
    "`thematic_layers.gpkg` contains valid-repaired copies of non-empty raw shapefiles. Attribute fields are retained, except source `fid` is renamed `source_fid` to avoid GeoPackage primary-key conflict. Coordinate data remain EPSG:4326.","",
    "## BPS metric dictionary","",
    "`bps_metric_dictionary.csv` has one entry per source-file/sheet/category/metric combination. `metric_name` is a mechanical slug only; it does not assert semantic equivalence. `subsector`, gender, age-group, and enterprise-type dimensions are populated only by exact label maps; commodity values retain source labels pending a reviewed commodity crosswalk. `unit`, `definition`, and `aggregation_rule` remain pending source metadata. `year` is set to the project reference year 2023 and still requires source-metadata confirmation. `validation_status` marks the known TTS ambiguous source keys and all other observations as pending definition review.","",
    paste0("Dictionary rows: ",nrow(dict),"; rows with mapped subsector labels: ",sum(!is.na(dict$subsector)&nzchar(dict$subsector)),"; commodity source labels: ",sum(!is.na(dict$commodity)&nzchar(dict$commodity)),". See the CSV for source lineage and comparability status."),"",
    "## BPS long-form data","",
    "`bps_metrics.parquet` combines district and kecamatan metric observations while retaining original district/kecamatan labels and keys, normalized display labels, source filename/sheet, source table, original metric, `value_text` (SQLite TEXT), `value_numeric` (SQLite REAL), parse status, and source level. Separate district/kecamatan Parquet files are also emitted. No village BPS layer is generated because field-level geography and metric definitions have not been certified; values repeated across villages are not treated as village estimates.","",
    "## Candidate aggregates","",
    "`respondent_aggregates/` contains only aggregate district, location-review, age, gender, and completeness tables. Cells below 5 are suppressed. It contains no names, phones, addresses, internal notes, IDs, or source-row values. The raw workbook remains outside this project’s public output.",""),file.path(cfg$project_root,"docs","data_dictionary.md"))
  writeLines(c("# Methodology","",
    "## Sources and reproducibility","",
    "Run scripts from the project root. The configuration resolves data sources relative to this project, uses the SQLite source in the project root, and locates the 2026 boundary GDB under `~/GEODATA/Administrative`. Source files are hashed for provenance; the SQLite source is read-only in processing code.","",
    "## Administrative matching","",
    "Names are normalized by case, whitespace, and punctuation only. District aliases are explicit. Matching uses exact codes first and exact hierarchical names only when unique within district. No automatic fuzzy matching or centroid assignment is used. Duplicate blank-code Takalar labels remain ambiguous. Unmatched rows are retained.","",
    "## Geometry and CRS","",
    "`sf::st_make_valid()` is applied only to in-memory copies before writing processed GeoPackages. Raw layers remain untouched. Original WGS 84 CRS is preserved in outputs. For area summaries, `sf::st_area()` computes geodesic area on WGS 84 and divides square metres by 10,000. The `luas_polyg` field is compared but its units are not assumed. District-specific UTM settings are defined centrally for future distance work; one projected CRS is not applied across Takalar and NTT.","",
    "## BPS metrics","",
    "Source records retain original labels, text values, numeric parses, source table/file/sheet, and geographic keys. Metric slugs are mechanical only. Units, definitions, comparability, and aggregation remain conditional until source workbook definitions are checked. Negative values are flagged for review, not discarded. The two TTS Amanuban Selatan source ambiguities are retained and marked.","",
    "## Candidate privacy","",
    "The respondent workbook is read only in memory. No row-level output, pseudonymous identifier, direct identifier, free-text address, or exact household point is created. Output is restricted to aggregates; cells below five are suppressed. Ages 18–29 are reported as a proposed target age band, not confirmed eligibility. Village/geography labels are not inferred from address or group names.","",
    "## Limitations","",
    "The Dukcapil source vintage is unconfirmed; therefore name matching remains pending. District-village spatial intersections reveal review cases. Current GIS coverage is uneven, and missing agricultural polygons are not interpreted as absence. This phase does not calculate spatial autocorrelation, sampling selection, weights, or representativeness."),file.path(cfg$project_root,"docs","methodology.md"))
  run <- data.frame(timestamp=format(Sys.time(),tz="Asia/Jakarta",usetz=TRUE),R=as.character(getRversion()),
    sf=as.character(utils::packageVersion("sf")),GDAL=sf::sf_extSoftVersion()[["GDAL"]],
    PROJ=sf::sf_extSoftVersion()[["PROJ"]],GEOS=sf::sf_extSoftVersion()[["GEOS"]],
    sqlite_source=basename(cfg$sqlite_path),stringsAsFactors=FALSE)
  write_csv_safe(run,file.path(cfg$qa_dir,"run_metadata.csv"))
  invisible(TRUE)
}
