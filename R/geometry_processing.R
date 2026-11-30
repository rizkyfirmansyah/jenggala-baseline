process_boundaries <- function(cfg) {
  dir.create(cfg$spatial_dir,recursive=TRUE,showWarnings=FALSE)
  districts <- sf::st_read(cfg$district_layer,quiet=TRUE)
  villages <- sf::st_read(cfg$gdb_path,query=paste0(
    "SELECT KDEPUM,WADMKC,WADMKD,WADMKK FROM WADM_DESA_INA_062026 WHERE WADMKK IN (",
    paste(sprintf("'%s'",cfg$target_districts$district),collapse=","),")"),quiet=TRUE)
  qa_one <- function(x,nm) {
    valid <- sf::st_is_valid(x)
    repaired <- sf::st_make_valid(x)
    after <- sf::st_is_valid(repaired)
    data.frame(dataset=nm,features_before=nrow(x),features_after=nrow(repaired),
      crs=sf::st_crs(x)$input,geometry_type=paste(unique(as.character(sf::st_geometry_type(x))),collapse=";"),
      geometry_type_after=paste(unique(as.character(sf::st_geometry_type(repaired))),collapse=";"),
      invalid_before=sum(!valid,na.rm=TRUE),empty_before=sum(sf::st_is_empty(x)),
      repaired=sum(!valid & after,na.rm=TRUE),invalid_after=sum(!after,na.rm=TRUE),
      duplicates=sum(duplicated(sf::st_as_binary(sf::st_geometry(x)))),
      stringsAsFactors=FALSE)
  }
  qa <- rbind(qa_one(districts,"districts"),qa_one(villages,"villages"))
  write_csv_safe(qa,file.path(cfg$qa_dir,"geometry_qa.csv"))
  districts_valid <- sf::st_make_valid(districts)
  villages_valid <- sf::st_make_valid(villages)
  districts_valid$canonical_district_label <- cfg$target_districts$canonical_district_label[match(districts_valid$WADMKK,cfg$target_districts$district)]
  villages$canonical_district_label <- cfg$target_districts$canonical_district_label[match(villages$WADMKK,cfg$target_districts$district)]
  villages_valid$canonical_district_label <- cfg$target_districts$canonical_district_label[match(villages_valid$WADMKK,cfg$target_districts$district)]
  districts_valid <- sf::st_transform(districts_valid,cfg$target_crs)
  villages_valid <- sf::st_transform(villages_valid,cfg$target_crs)
  out <- file.path(cfg$output_dir,"admin_boundaries.gpkg")
  if(file.exists(out)) unlink(out)
  sf::st_write(districts,out,layer="districts",quiet=TRUE)
  sf::st_write(districts_valid,out,layer="districts_validated",append=TRUE,quiet=TRUE)
  sf::st_write(villages,out,layer="villages",append=TRUE,quiet=TRUE)
  sf::st_write(villages_valid,out,layer="villages_validated",append=TRUE,quiet=TRUE)
  # Audit overlap and district assignment; no centroid-based reassignment.
  district_wgs <- sf::st_transform(districts_valid,4326)
  hit <- sf::st_intersects(villages_valid,district_wgs)
  area_overlap <- sf::st_relate(sf::st_transform(villages_valid,3857),
                                sf::st_transform(district_wgs,3857),pattern="2********")
  multi <- which(lengths(area_overlap)>1)
  nohit <- which(lengths(hit)==0)
  expected <- as.character(villages_valid$WADMKK)
  matched_names <- lapply(hit,function(ix) as.character(district_wgs$WADMKK[ix]))
  mismatch <- which(vapply(seq_along(matched_names),function(i)
    length(matched_names[[i]])>0 && !expected[i] %in% matched_names[[i]],logical(1)))
  review_idx <- sort(unique(c(multi,nohit,mismatch)))
  if(length(review_idx)) {
    review <- sf::st_drop_geometry(villages_valid[review_idx,c("KDEPUM","WADMKC","WADMKD","WADMKK")])
    review$intersected_districts <- vapply(hit[review_idx],function(ix) paste(district_wgs$WADMKK[ix],collapse="; "),character(1))
    review$positive_area_overlap_count <- lengths(area_overlap[review_idx])
    review$review_status <- ifelse(review$positive_area_overlap_count>1,"multiple_district_area_overlap",
      ifelse(lengths(hit[review_idx])==0,"outside_districts","district_name_spatial_mismatch"))
    write_csv_safe(review,file.path(cfg$qa_dir,"village_boundary_assignment_review.csv"))
  }
  coverage <- data.frame(dataset="villages",features=nrow(villages),multiple_positive_area_overlaps=length(multi),
                         outside_districts=length(nohit),stringsAsFactors=FALSE)
  write_csv_safe(coverage,file.path(cfg$qa_dir,"boundary_coverage.csv"))
  district_overlap <- sf::st_relate(sf::st_transform(districts_valid,3857),
    sf::st_transform(districts_valid,3857),pattern="2********")
  pairs <- do.call(rbind,lapply(seq_along(district_overlap),function(i) {
    js <- district_overlap[[i]][district_overlap[[i]]>i]
    if(!length(js)) return(NULL)
    data.frame(district_a=districts_valid$WADMKK[i],district_b=districts_valid$WADMKK[js],
      positive_area_overlap=TRUE,stringsAsFactors=FALSE)
  }))
  if(is.null(pairs)) pairs <- data.frame(district_a=character(),district_b=character(),positive_area_overlap=logical())
  write_csv_safe(pairs,file.path(cfg$qa_dir,"district_pair_overlaps.csv"))
  invisible(list(qa=qa, gpkg=out, coverage=coverage))
}
