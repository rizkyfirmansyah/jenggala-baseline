process_bps <- function(cfg) {
  con <- DBI::dbConnect(RSQLite::SQLite(),cfg$sqlite_path,flags=RSQLite::SQLITE_RO); on.exit(DBI::dbDisconnect(con))
  km <- DBI::dbReadTable(con,"kecamatan_metrics")
  dc <- DBI::dbReadTable(con,"district_context_metrics")
  amb <- DBI::dbReadTable(con,"ambiguous_kecamatan_records")
  # Preserve original fields and values; standardization is deliberately conservative.
  km$geographic_level <- "kecamatan"
  dc$geographic_level <- "district"
  km$metric_id <- paste(km$source_file,km$source_sheet,km$metric,sep="::")
  dc$metric_id <- paste(dc$source_file,dc$source_sheet,dc$category,dc$metric,sep="::")
  km$district_canonical <- district_aliases$canonical[match(normalize_admin(km$district),normalize_admin(district_aliases$alias))]
  dc$district_canonical <- district_aliases$canonical[match(normalize_admin(dc$district),normalize_admin(district_aliases$alias))]
  km$district_canonical_label <- cfg$target_districts$canonical_district_label[match(km$district_canonical,cfg$target_districts$district)]
  dc$district_canonical_label <- cfg$target_districts$canonical_district_label[match(dc$district_canonical,cfg$target_districts$district)]
  km$kecamatan_label_normalized <- normalize_admin(km$kecamatan)
  dc$category_label_normalized <- normalize_admin(dc$category)
  km$year <- cfg$bps_reference_year; dc$year <- cfg$bps_reference_year
  km$value_source_type <- ifelse(is.na(km$value_numeric),"text_or_unparsed","numeric")
  dc$value_source_type <- ifelse(is.na(dc$value_numeric),"text_or_unparsed","numeric")
  km$source_raw_value_storage_type <- "TEXT"
  dc$source_raw_value_storage_type <- "TEXT"
  km$source_numeric_value_storage_type <- "REAL"
  dc$source_numeric_value_storage_type <- "REAL"
  metrics <- dplyr::bind_rows(km,dc)
  label_key <- tolower(gsub("[^[:alnum:]]+","_",metrics$metric))
  subsector_map <- c(food_crop="Food Crop",horticulture="Horticulture",estate_crop="Estate Crop",
    livestock="Livestock",fishery="Fishery",aquaculture="Aquaculture",fish_capture="Fish Capture",
    capture_fishery="Capture Fishery",forestry="Forestry",agricultural_services="Agricultural Services",
    agricultural_services_holder="Agricultural Services")
  metrics$subsector <- unname(subsector_map[label_key])
  metrics$gender <- ifelse(label_key %in% c("male","female"),tools::toTitleCase(label_key),NA_character_)
  metrics$age_group <- ifelse(label_key %in% c("0_14","15_24","25_34","35_44","45_54","55_64","65"),
    c("0-14","15-24","25-34","35-44","45-54","55-64","65+")[match(label_key,c("0_14","15_24","25_34","35_44","45_54","55_64","65"))],NA_character_)
  enterprise_map <- c(agricultural_households="Agricultural Household",agricultural_corporation="Agricultural Corporation",
    other_agricultural_holding="Other Agricultural Holding",individual_agricultural_holding="Individual Agricultural Holding",
    agricultural_individual_holder="Individual Agricultural Holder")
  metrics$enterprise_type <- unname(enterprise_map[label_key])
  metrics$commodity <- ifelse(grepl("commodit|cultivat|most_cult",tolower(metrics$source_sheet)),
    ifelse(!is.na(metrics$category),as.character(metrics$category),as.character(metrics$metric)),NA_character_)
  metrics$standardized_category <- ifelse(!is.na(metrics$subsector),metrics$subsector,
    ifelse(!is.na(metrics$gender),metrics$gender,ifelse(!is.na(metrics$age_group),metrics$age_group,
    ifelse(!is.na(metrics$enterprise_type),metrics$enterprise_type,as.character(metrics$category)))))
  metrics$validation_status <- "pending_definition"
  amb_key <- paste(normalize_admin(amb$district),amb$source_file,amb$source_sheet,normalize_admin(amb$kecamatan),sep="::")
  row_key <- paste(normalize_admin(metrics$district),metrics$source_file,metrics$source_sheet,normalize_admin(metrics$kecamatan),sep="::")
  metrics$validation_status[row_key %in% amb_key] <- "ambiguous"
  dict <- unique(metrics[c("metric_id","metric","source_file","source_sheet","geographic_level","year","validation_status","subsector","gender","age_group","enterprise_type","commodity","standardized_category")])
  names(dict)[names(dict)=="metric"] <- "original_metric"
  dict$metric_name <- tolower(gsub("[^a-zA-Z0-9]+","_",dict$original_metric))
  dict$metric_label <- gsub("_"," ",dict$original_metric)
  dict$category <- dict$standardized_category; dict$unit <- "pending source definition"
  dict$definition <- "Not inferred from label alone; verify against source workbook and BPS table notes."
  dict$comparable_across_districts <- "conditional"
  dict$comparability_notes <- "Confirm equivalent source sheet, row/column meaning, coverage, and denominator."
  dict$aggregation_rule <- "non-aggregatable pending definition"
  dict$source_table <- ifelse(dict$geographic_level=="kecamatan","kecamatan_metrics","district_context_metrics")
  dict$year <- cfg$bps_reference_year
  dict$source_database <- basename(cfg$sqlite_path)
  dict <- dict[c("metric_id","metric_name","metric_label","original_metric","source_database","source_table","source_file","source_sheet","geographic_level","subsector","commodity","enterprise_type","age_group","gender","category","unit","year","definition","comparable_across_districts","comparability_notes","aggregation_rule","validation_status")]
  write_csv_safe(dict,file.path(cfg$output_dir,"bps_metric_dictionary.csv"))
  dir.create(cfg$output_dir,recursive=TRUE,showWarnings=FALSE)
  if(requireNamespace("arrow",quietly=TRUE)) {
    arrow::write_parquet(metrics,file.path(cfg$output_dir,"bps_metrics.parquet"))
    arrow::write_parquet(km,file.path(cfg$output_dir,"bps_kecamatan_metrics.parquet"))
    arrow::write_parquet(dc,file.path(cfg$output_dir,"bps_district_metrics.parquet"))
  } else {
    write_csv_safe(metrics,file.path(cfg$output_dir,"bps_metrics.csv"))
    write_csv_safe(km,file.path(cfg$output_dir,"bps_kecamatan_metrics.csv"))
    write_csv_safe(dc,file.path(cfg$output_dir,"bps_district_metrics.csv"))
  }
  # Preserve ambiguity rows exactly as extracted; never resolve/reassign here.
  write_csv_safe(amb,file.path(cfg$qa_dir,"bps_ambiguous_records.csv"))
  numeric_qa <- aggregate(cbind(missing_numeric=is.na(metrics$value_numeric), negative=metrics$value_numeric<0),
    list(table=metrics$geographic_level),sum,na.rm=TRUE)
  write_csv_safe(numeric_qa,file.path(cfg$qa_dir,"bps_numeric_qa.csv"))
  coverage <- dplyr::count(metrics,district_canonical,geographic_level,name="observations")
  district_grid <- expand.grid(district_canonical=cfg$target_districts$district,
    geographic_level=unique(metrics$geographic_level),stringsAsFactors=FALSE)
  coverage <- merge(district_grid,coverage,by=c("district_canonical","geographic_level"),all.x=TRUE)
  coverage$observations[is.na(coverage$observations)] <- 0L
  write_csv_safe(coverage,file.path(cfg$qa_dir,"bps_district_coverage.csv"))
  metric_coverage <- unique(metrics[c("geographic_level","source_sheet","metric","district_canonical")])
  expected_review <- expand.grid(
    key=unique(paste(metric_coverage$geographic_level,metric_coverage$source_sheet,metric_coverage$metric,sep="::")),
    district_canonical=cfg$target_districts$district,stringsAsFactors=FALSE)
  key_parts <- strsplit(expected_review$key,"::",fixed=TRUE)
  expected_review$geographic_level <- vapply(key_parts,`[[`,character(1),1)
  expected_review$source_sheet <- vapply(key_parts,`[[`,character(1),2)
  expected_review$metric <- vapply(key_parts,`[[`,character(1),3)
  expected_review$present <- paste(expected_review$geographic_level,expected_review$source_sheet,expected_review$metric,expected_review$district_canonical,sep="::") %in%
    paste(metric_coverage$geographic_level,metric_coverage$source_sheet,metric_coverage$metric,metric_coverage$district_canonical,sep="::")
  review <- aggregate(present~geographic_level+source_sheet+metric,expected_review,sum)
  names(review)[4] <- "districts_present_of_5"
  review <- review[review$districts_present_of_5<5,]
  review$interpretation <- "review required; source sheets/metric labels may differ by district"
  write_csv_safe(review,file.path(cfg$qa_dir,"bps_metric_coverage_review.csv"))
  duplicates <- metrics[duplicated(metrics[c("geographic_level","district","kecamatan","category","metric_id")]) |
                        duplicated(metrics[c("geographic_level","district","kecamatan","category","metric_id")],fromLast=TRUE),]
  write_csv_safe(duplicates,file.path(cfg$qa_dir,"bps_duplicate_metric_keys.csv"))
  invisible(list(metrics=metrics,dictionary=dict,ambiguities=amb))
}
