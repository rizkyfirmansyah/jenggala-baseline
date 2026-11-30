process_gis_layers <- function(cfg) {
  files <- list.files(cfg$raw_dir,pattern="\\.shp$",recursive=TRUE,full.names=TRUE)
  district_sf <- sf::st_make_valid(sf::st_read(cfg$district_layer,quiet=TRUE))
  district_sf <- district_sf[district_sf$WADMKK %in% cfg$target_districts$district,]
  qa <- list(); out <- file.path(cfg$output_dir,"thematic_layers.gpkg")
  if(file.exists(out)) unlink(out)
  used <- character()
  for(i in seq_along(files)) {
    x <- tryCatch(sf::st_read(files[i],quiet=TRUE),error=function(e) NULL)
    if(is.null(x)) next
    nm <- gsub("[^A-Za-z0-9_]","_",tools::file_path_sans_ext(basename(files[i])))
    if(nm %in% used) nm <- paste0(nm,"_",i)
    used <- c(used,nm)
    valid <- sf::st_is_valid(x); empty <- sf::st_is_empty(x)
    repaired <- sf::st_make_valid(x)
    intersections <- if(nrow(x)) sf::st_intersects(sf::st_transform(repaired,3857),
      sf::st_transform(district_sf,3857),sparse=TRUE) else list()
    qa[[length(qa)+1]] <- data.frame(source=substring(files[i],nchar(cfg$raw_dir)+2),layer=nm,
      n_before=nrow(x),n_after=nrow(repaired),crs=sf::st_crs(x)$input,
      geometry_type=paste(unique(as.character(sf::st_geometry_type(x))),collapse=";"),
      invalid_before=sum(!valid,na.rm=TRUE),empty=sum(empty),invalid_after=sum(!sf::st_is_valid(repaired),na.rm=TRUE),
      duplicate_geometries=sum(duplicated(sf::st_as_binary(sf::st_geometry(x)))),
      features_intersecting_study_area=sum(lengths(intersections)>0),
      missing_geometry=sum(sf::st_is_empty(x)|is.na(sf::st_geometry(x))),
      missing_attributes=sum(is.na(sf::st_drop_geometry(x))),
      bbox=if(nrow(x)) paste(round(sf::st_bbox(x),5),collapse=", ") else "NA",stringsAsFactors=FALSE)
    if(nrow(repaired)) {
      repaired <- sf::st_transform(repaired,4326)
      if("fid" %in% names(repaired)) names(repaired)[names(repaired)=="fid"] <- "source_fid"
      sf::st_write(repaired,out,layer=nm,append=file.exists(out),quiet=TRUE)
    }
  }
  qa <- dplyr::bind_rows(qa)
  write_csv_safe(qa,file.path(cfg$qa_dir,"geospatial_layer_qa.csv"))
  # Paddy area via geodesic s2 calculation; source-area units are not presumed.
  paddy <- sf::st_read(cfg$paddy_layer,quiet=TRUE) |> sf::st_make_valid() |> sf::st_transform(4326)
  paddy$area_calc_ha <- as.numeric(sf::st_area(paddy))/10000
  paddy$area_source <- suppressWarnings(as.numeric(paddy$luas_polyg))
  paddy$area_delta <- paddy$area_calc_ha-paddy$area_source
  write_csv_safe(sf::st_drop_geometry(paddy)[c("wadmpr","wadmkk","q_name19","luas_polyg","area_calc_ha","area_source","area_delta")],
                 file.path(cfg$qa_dir,"paddy_area_comparison.csv"))
  paddy_summary <- aggregate(cbind(area_calc_ha,area_source)~wadmkk,
    paddy[paddy$wadmkk %in% cfg$target_districts$district,],FUN=function(z)sum(z,na.rm=TRUE))
  paddy_summary$canonical_district_label <- cfg$target_districts$canonical_district_label[match(paddy_summary$wadmkk,cfg$target_districts$district)]
  write_csv_safe(paddy_summary,file.path(cfg$output_dir,"paddy_area_by_district.csv"))
  invisible(list(qa=qa,paddy=paddy_summary,gpkg=out))
}
