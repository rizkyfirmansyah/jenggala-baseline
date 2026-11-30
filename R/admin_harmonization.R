build_crosswalk <- function(cfg) {
  alias <- district_aliases
  alias$alias_key <- normalize_admin(alias$alias)
  alias$canonical_code <- cfg$target_districts$district_id[match(alias$canonical,cfg$target_districts$district)]
  alias$canonical_district_label <- cfg$target_districts$canonical_district_label[match(alias$canonical,cfg$target_districts$district)]
  alias$match_status <- ifelse(alias$alias=="Kupang","ambiguous_without_code_or_context","reviewed_alias")
  alias$matching_basis <- ifelse(alias$alias=="Kupang","Scoped to declared target sources; unsafe for generic name-only joins.","Explicit district label alias.")
  write_csv_safe(alias, file.path(cfg$output_dir,"district_aliases.csv"))
  con <- DBI::dbConnect(RSQLite::SQLite(),cfg$sqlite_path,flags=RSQLite::SQLITE_RO); on.exit(DBI::dbDisconnect(con))
  v <- DBI::dbReadTable(con,"village_data")[c("KDEPUM","WADMKC","WADMKD","WADMKK","district")]
  districts_sf <- sf::st_read(cfg$district_layer,quiet=TRUE)
  dtab <- sf::st_drop_geometry(districts_sf)
  dtab$canonical_district <- cfg$target_districts$district[match(as.character(dtab$KDPKAB),cfg$target_districts$district_id)]
  dtab$canonical_district_label <- cfg$target_districts$canonical_district_label[match(as.character(dtab$KDPKAB),cfg$target_districts$district_id)]
  dtab$canonical_code <- as.character(dtab$KDPKAB)
  dtab$canonical_code_check <- !is.na(dtab$canonical_district) &
    as.character(dtab$KDPKAB)==dtab$canonical_code
  dtab$canonical_province <- as.character(dtab$WADMPR)
  dtab$canonical_province_code <- as.character(dtab$KDPPUM)
  dtab$administrative_level <- "kabupaten"
  dtab$match_method <- ifelse(dtab$canonical_code_check,"exact_code","unmatched")
  dtab$match_status <- ifelse(dtab$canonical_code_check,"exact_code","unmatched")
  dtab$review_status <- "pending_official_code_validation"
  write_csv_safe(dtab,file.path(cfg$output_dir,"district_crosswalk.csv"))
  # Full official village reference from the configured boundary vintage.
  gdb <- cfg$gdb_path
  if (!dir.exists(gdb)) stop("Configured authoritative 2026 GDB is not available: ",gdb)
  dlist <- paste(sprintf("'%s'",cfg$target_districts$district),collapse=",")
  ref <- sf::st_read(gdb, query=paste0("SELECT KDEPUM,WADMKC,WADMKD,WADMKK FROM WADM_DESA_INA_062026 WHERE WADMKK IN (",dlist,")"),quiet=TRUE)
  refs <- sf::st_drop_geometry(ref)
  refs$KDEPUM <- as.character(refs$KDEPUM)
  district_lookup <- dtab[match(refs$WADMKK,dtab$WADMKK),c("canonical_code","canonical_province","canonical_province_code","canonical_district_label")]
  names(district_lookup) <- c("canonical_district_code","canonical_province","canonical_province_code","canonical_district_label")
  refs <- cbind(refs,district_lookup)
  refs$kecamatan_code_composed <- ifelse(nzchar(refs$KDEPUM),sub("\\.[^.]+$","",refs$KDEPUM),NA_character_)
  kec <- unique(refs[c("WADMKK","WADMKC","kecamatan_code_composed","canonical_district_code","canonical_province","canonical_province_code")])
  kec$administrative_level <- "kecamatan"
  kec$canonical_kecamatan_code <- kec$kecamatan_code_composed
  kec$code_composition_verified <- !is.na(kec$canonical_kecamatan_code) &
    !duplicated(kec$canonical_kecamatan_code) & !duplicated(kec$canonical_kecamatan_code,fromLast=TRUE)
  kec$canonical_kecamatan <- kec$WADMKC
  kec$canonical_district_label <- cfg$target_districts$canonical_district_label[match(kec$WADMKK,cfg$target_districts$district)]
  kec$canonical_kecamatan_code_basis <- "prefix of KDEPUM with village segment removed"
  kec$match_method <- ifelse(kec$code_composition_verified,"verified_code_composition","manual_review_required")
  kec$match_status <- ifelse(kec$code_composition_verified,"exact_code","ambiguous")
  kec$review_status <- "pending_external_code_system_confirmation"
  write_csv_safe(kec,file.path(cfg$output_dir,"kecamatan_crosswalk.csv"))
  v$KDEPUM <- as.character(v$KDEPUM)
  v$.row_db <- seq_len(nrow(v)); refs$.row_ref <- seq_len(nrow(refs))
  key_admin <- function(d,k,v) paste(normalize_admin(d),normalize_admin(k),normalize_admin(v),sep="::")
  v_has_code <- !is.na(v$KDEPUM) & nzchar(v$KDEPUM)
  r_has_code <- !is.na(refs$KDEPUM) & nzchar(refs$KDEPUM)
  join <- merge(v[v_has_code,],refs[r_has_code,],by="KDEPUM",all=TRUE,suffixes=c("_db","_ref"),sort=FALSE)
  both <- !is.na(join$district) & !is.na(join$WADMKK_ref)
  same <- both & join$district==join$WADMKK_ref & join$WADMKC_db==join$WADMKC_ref & join$WADMKD_db==join$WADMKD_ref
  join$status <- ifelse(!both,"unmatched",ifelse(same,"exact_code","ambiguous"))
  vb <- v[!v_has_code,]; rb <- refs[!r_has_code,]
  vb$.name_key <- key_admin(vb$WADMKK,vb$WADMKC,vb$WADMKD)
  rb$.name_key <- key_admin(rb$WADMKK,rb$WADMKC,rb$WADMKD)
  rcounts <- table(rb$.name_key); bcounts <- table(vb$.name_key)
  nr <- as.integer(rcounts[vb$.name_key]); nr[is.na(nr)] <- 0L
  nb <- as.integer(bcounts[vb$.name_key]); nb[is.na(nb)] <- 0L
  vb$status <- ifelse(nr==0,"unmatched",ifelse(nr==1 & nb==1,"exact_name","ambiguous"))
  vb$KDEPUM_ref <- ifelse(vb$status=="exact_name",rb$KDEPUM[match(vb$.name_key,rb$.name_key)],NA_character_)
  vb$WADMKK_ref <- ifelse(vb$status=="exact_name",rb$WADMKK[match(vb$.name_key,rb$.name_key)],NA_character_)
  vb$WADMKC_ref <- ifelse(vb$status=="exact_name",rb$WADMKC[match(vb$.name_key,rb$.name_key)],NA_character_)
  vb$WADMKD_ref <- ifelse(vb$status=="exact_name",rb$WADMKD[match(vb$.name_key,rb$.name_key)],NA_character_)
  vb$source_ref_count <- as.integer(rcounts[vb$.name_key])
  join <- dplyr::bind_rows(join,vb)
  # Add each ambiguous reference feature as its own unresolved record; no N:M expansion.
  ambiguous_ref <- rb[rb$.name_key %in% names(bcounts[bcounts>1]),]
  if(nrow(ambiguous_ref)) {
    extra <- data.frame(KDEPUM=NA_character_,WADMKC_db=NA_character_,WADMKD_db=NA_character_,
      WADMKK_db=NA_character_,district=NA_character_,KDEPUM_ref=ambiguous_ref$KDEPUM,
      WADMKC_ref=ambiguous_ref$WADMKC,WADMKD_ref=ambiguous_ref$WADMKD,WADMKK_ref=ambiguous_ref$WADMKK,
      status="ambiguous",source_ref_count=NA_integer_,stringsAsFactors=FALSE)
    join <- dplyr::bind_rows(join,extra)
  }
  join$source <- "SQLite village_data / BATAS_DESA_2026.gdb"
  join$level <- "desa"
  join$match_method <- ifelse(join$status=="exact_code","exact_code","manual_review_required")
  join$review_status <- ifelse(join$status=="exact_code","verified","pending")
  join$canonical_code <- ifelse(join$status=="exact_code",join$KDEPUM,join$KDEPUM_ref)
  join$canonical_district <- ifelse(!is.na(join$WADMKK_ref),join$WADMKK_ref,join$district)
  join$canonical_district_label <- cfg$target_districts$canonical_district_label[match(join$canonical_district,cfg$target_districts$district)]
  join$canonical_district_code <- cfg$target_districts$district_id[match(join$canonical_district,cfg$target_districts$district)]
  join$canonical_province <- dtab$canonical_province[match(join$canonical_district,dtab$canonical_district)]
  join$canonical_province_code <- dtab$canonical_province_code[match(join$canonical_district,dtab$canonical_district)]
  join$canonical_kecamatan <- ifelse(!is.na(join$WADMKC_ref),join$WADMKC_ref,join$WADMKC_db)
  kec_code_source <- ifelse(join$status=="exact_code",join$KDEPUM,join$KDEPUM_ref)
  join$canonical_kecamatan_code <- ifelse(!is.na(kec_code_source) & nzchar(kec_code_source),
    sub("\\.[^.]+$","",kec_code_source),NA_character_)
  join$canonical_village <- ifelse(!is.na(join$WADMKD_ref),join$WADMKD_ref,join$WADMKD_db)
  write_csv_safe(join, file.path(cfg$output_dir,"village_crosswalk.csv"))
  write_csv_safe(join[join$status!="exact_code",],file.path(cfg$output_dir,"village_crosswalk_name_only_and_exceptions.csv"))
  # Raw Dukcapil code/name keys are preserved; only exact string code joins are asserted.
  duk <- sf::st_read(cfg$dukcapil_layer,quiet=TRUE)
  dd <- sf::st_drop_geometry(duk)
  dd$source_code <- as.character(dd$kode_desa_)
  code_ok <- !is.na(dd$source_code) & grepl("^[0-9]{10}$",dd$source_code)
  dd$no_prop <- ifelse(code_ok,substr(dd$source_code,1,2),NA_character_)
  dd$no_kab <- ifelse(code_ok,substr(dd$source_code,3,4),NA_character_)
  dd$no_kec <- ifelse(code_ok,substr(dd$source_code,5,6),NA_character_)
  dd$no_kel <- ifelse(code_ok,substr(dd$source_code,7,10),NA_character_)
  dd$source_name <- paste(dd$nama_kab,dd$nama_kec,dd$nama_kel,sep=" / ")
  dd$match_status <- "unmatched"
  dd$match_method <- "none"
  # Preserve study-related records from districts.shp by explicit name alias.
  dk <- normalize_admin(dd$nama_kab)
  mapped <- district_aliases$canonical[match(dk,normalize_admin(district_aliases$alias))]
  dd$canonical_district <- mapped
  dd$canonical_district_label <- cfg$target_districts$canonical_district_label[match(mapped,cfg$target_districts$district)]
  dd$canonical_district_code <- cfg$target_districts$district_id[match(mapped,cfg$target_districts$district)]
  dd$canonical_province <- dtab$canonical_province[match(mapped,dtab$canonical_district)]
  dd$canonical_province_code <- dtab$canonical_province_code[match(mapped,dtab$canonical_district)]
  dd$administrative_level <- "desa"
  ref_key <- key_admin(refs$WADMKK,refs$WADMKC,refs$WADMKD)
  duk_key <- key_admin(mapped,dd$nama_kec,dd$nama_kel)
  target_dd <- dd[!is.na(dd$canonical_district),]
  target_dd$.name_key <- key_admin(target_dd$canonical_district,target_dd$nama_kec,target_dd$nama_kel)
  ref_counts <- as.integer(table(ref_key)[duk_key]); ref_counts[is.na(ref_counts)] <- 0L
  duk_counts <- as.integer(table(target_dd$.name_key)[duk_key]); duk_counts[is.na(duk_counts)] <- 0L
  hit <- match(duk_key,ref_key)
  exact <- !is.na(mapped) & ref_counts==1 & duk_counts==1
  ambiguous <- !is.na(mapped) & ref_counts>0 & (ref_counts>1 | duk_counts>1)
  dd$match_status[exact] <- "exact_name"
  dd$match_method[exact] <- "exact_name_within_district"
  dd$match_status[ambiguous] <- "ambiguous"
  dd$match_method[ambiguous] <- "exact_name_nonunique"
  dd$note <- ifelse(dd$match_status=="unmatched","No exact district+kecamatan+desa match; retained for review.",
    ifelse(dd$match_status=="ambiguous","Duplicate hierarchical name; manual review required.",
           "Name match only; official code/vintage review required."))
  dd$canonical_kecamatan <- ifelse(exact,refs$WADMKC[hit],NA_character_)
  dd$canonical_village <- ifelse(exact,refs$WADMKD[hit],NA_character_)
  dd$canonical_code <- ifelse(exact,refs$KDEPUM[hit],NA_character_)
  refs$.name_key <- key_admin(refs$WADMKK,refs$WADMKC,refs$WADMKD)
  ref_dd_n <- as.integer(table(target_dd$.name_key)[refs$.name_key]); ref_dd_n[is.na(ref_dd_n)] <- 0L
  ref_n <- as.integer(table(refs$.name_key)[refs$.name_key]); ref_n[is.na(ref_n)] <- 0L
  refs$dukcapil_match_count <- ref_dd_n
  refs$dukcapil_match_status <- ifelse(ref_dd_n==0,"unmatched",
    ifelse(ref_dd_n==1 & ref_n==1,"exact_name","ambiguous"))
  rel_keys <- union(unique(refs$.name_key),unique(target_dd$.name_key))
  rcount_key <- as.integer(table(refs$.name_key)[rel_keys]); rcount_key[is.na(rcount_key)] <- 0L
  dcount_key <- as.integer(table(target_dd$.name_key)[rel_keys]); dcount_key[is.na(dcount_key)] <- 0L
  rel <- data.frame(name_key=rel_keys,gdb_records=rcount_key,dukcapil_records=dcount_key,stringsAsFactors=FALSE)
  rel$relationship <- ifelse(rel$gdb_records==0,"only_dukcapil",ifelse(rel$dukcapil_records==0,"only_gdb",
    ifelse(rel$gdb_records==1 & rel$dukcapil_records==1,"one_to_one",ifelse(rel$gdb_records==1,"one_gdb_to_many_dukcapil",
      ifelse(rel$dukcapil_records==1,"many_gdb_to_one_dukcapil","many_to_many")))))
  rel$district <- refs$WADMKK[match(rel$name_key,refs$.name_key)]
  rel$kecamatan <- refs$WADMKC[match(rel$name_key,refs$.name_key)]
  rel$desa <- refs$WADMKD[match(rel$name_key,refs$.name_key)]
  write_csv_safe(rel,file.path(cfg$qa_dir,"administrative_name_relationships.csv"))
  refs$source <- "BATAS_DESA_2026.gdb"
  write_csv_safe(refs[refs$dukcapil_match_status %in% c("unmatched","ambiguous"),],
    file.path(cfg$qa_dir,"gdb_vs_dukcapil_unmatched_review.csv"))
  relation_qa <- data.frame(dataset=c("SQLite_village_data","BATAS_DESA_2026.gdb","Dukcapil"),
    records=c(nrow(v),nrow(refs),nrow(dd)),
    blank_codes=c(sum(!nzchar(v$KDEPUM)),sum(!nzchar(refs$KDEPUM)),sum(!nzchar(dd$source_code))),
    duplicate_nonblank_codes=c(sum(duplicated(v$KDEPUM[nzchar(v$KDEPUM)])),
      sum(duplicated(refs$KDEPUM[nzchar(refs$KDEPUM)])),sum(duplicated(dd$source_code[nzchar(dd$source_code)]))),
    stringsAsFactors=FALSE)
  write_csv_safe(relation_qa,file.path(cfg$qa_dir,"administrative_key_uniqueness.csv"))
  qa <- stats::aggregate(rep(1,nrow(dd)),list(source=rep("Dukcapil",nrow(dd)),
    district=ifelse(is.na(dd$canonical_district),"outside_target_alias",dd$canonical_district),
    match_status=dd$match_status),sum)
  names(qa)[4] <- "records"
  vqa <- as.data.frame(table(match_status=join$status),stringsAsFactors=FALSE); names(vqa)[2] <- "records"
  vqa$source <- "SQLite_village_data_to_2026_GDB"; vqa$district <- "all_target_districts"
  gqa <- stats::aggregate(rep(1,nrow(refs)),list(source=rep("BATAS_DESA_2026.gdb_to_Dukcapil",nrow(refs)),
    district=refs$WADMKK,match_status=refs$dukcapil_match_status),sum)
  names(gqa)[4] <- "records"
  write_csv_safe(dplyr::bind_rows(qa,vqa,gqa),file.path(cfg$qa_dir,"administrative_match_rates.csv"))
  dd$code_decomposition_note <- "Components split from the 10-character kode_desa_ string; DBF component columns are numeric and are not used as keys."
  dd <- dd[c("source_code","no_prop","no_kab","no_kec","no_kel","source_name","nama_kab","nama_kec","nama_kel","canonical_province","canonical_province_code","canonical_district","canonical_district_label","canonical_district_code","canonical_kecamatan","canonical_village","canonical_code","administrative_level","match_status","match_method","note")]
  write_csv_safe(dd,file.path(cfg$output_dir,"dukcapil_crosswalk.csv"))
  write_csv_safe(dd[dd$match_status %in% c("unmatched","ambiguous"),],file.path(cfg$output_dir,"dukcapil_unmatched_review.csv"))
  write_csv_safe(join[join$status=="unmatched",],file.path(cfg$qa_dir,"village_join_unmatched_review.csv"))
  write_csv_safe(join[join$status=="ambiguous",],file.path(cfg$qa_dir,"village_join_ambiguous_review.csv"))
  list(village=join, dukcapil=dd, aliases=alias)
}
