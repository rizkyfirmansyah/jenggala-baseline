process_respondents <- function(cfg) {
  if(!file.exists(cfg$respondent_path)) stop("Candidate workbook missing: ",cfg$respondent_path)
  sheet <- "Calon_Penerima"
  x <- readxl::read_excel(cfg$respondent_path,sheet=sheet)
  n <- nrow(x)
  district <- as.character(x[["Kabupaten"]])
  dkey <- district_aliases$canonical[match(normalize_admin(district),normalize_admin(district_aliases$alias))]
  dlabel <- cfg$target_districts$canonical_district_label[match(dkey,cfg$target_districts$district)]
  desa <- x[["Desa (dari profil kelompok)"]]
  kec <- x[["Kecamatan (dari profil kelompok)"]]
  gender <- x[["Jenis Kelamin"]]
  age <- suppressWarnings(as.numeric(x[["Usia"]]))
  flags <- data.frame(record_number=seq_len(n), district_canonical=dkey,
    geographic_complete=!is.na(desa)&nzchar(trimws(as.character(desa)))&!is.na(kec)&nzchar(trimws(as.character(kec))),
    gender_complete=!is.na(gender)&nzchar(as.character(gender)),age_complete=!is.na(age),
    age_18_29=ifelse(is.na(age),NA,age>=18 & age<=29),potential_duplicate=duplicated(x),
    admin_match_status=ifelse(is.na(dkey),"unmatched_district_alias","pending_village_code_review"),
    data_quality_review=ifelse(is.na(age)|is.na(gender)|is.na(desa)|is.na(kec),"review","pending"),
    stringsAsFactors=FALSE)
  # Internal row numbers are not exported; report only aggregates.
  flags$record_number <- NULL
  private_qa <- data.frame(
    measure=c("records","missing_village","missing_kecamatan","missing_gender","missing_age","potential_exact_duplicate","geographically_complete"),
    count=c(n,sum(is.na(desa)|!nzchar(trimws(as.character(desa)))),sum(is.na(kec)|!nzchar(trimws(as.character(kec)))),
            sum(is.na(gender)),sum(is.na(age)),sum(duplicated(x)),sum(flags$geographic_complete)),stringsAsFactors=FALSE)
  write_csv_safe(private_qa,file.path(cfg$qa_dir,"respondent_data_quality.csv"))
  age_group <- ifelse(is.na(age),"age_unknown",ifelse(age<18,"under_18",ifelse(age<=29,"18_29_proposed_target","30_plus")))
  sex_group <- ifelse(is.na(gender)|!nzchar(as.character(gender)),"gender_unknown",as.character(gender))
  # Separate, safely grouped demographic summaries; no row identifiers are written.
  public_counts <- function(out) {
    out$published_n <- ifelse(out$n<cfg$privacy$minimum_public_cell,"suppressed",as.character(out$n))
    out$n <- NULL
    out
  }
  demo_data <- dplyr::tibble(district=ifelse(is.na(dlabel),"unmatched",dlabel),age_group=age_group,gender=sex_group)
  age_tab <- public_counts(dplyr::count(demo_data,district,age_group,name="n"))
  gender_tab <- public_counts(dplyr::count(demo_data,district,gender,name="n"))
  write_csv_safe(age_tab,file.path(cfg$output_dir,"respondent_aggregates","age_groups.csv"))
  write_csv_safe(gender_tab,file.path(cfg$output_dir,"respondent_aggregates","gender.csv"))
  completeness <- data.frame(flag=c("geography_complete","gender_complete","age_complete","proposed_age_eligible","potential_exact_duplicate"),
    published_n=c(sum(flags$geographic_complete),sum(flags$gender_complete),sum(flags$age_complete),sum(age==18|age==19|age==20|age==21|age==22|age==23|age==24|age==25|age==26|age==27|age==28|age==29,na.rm=TRUE),sum(flags$potential_duplicate)))
  completeness$published_n <- ifelse(completeness$published_n<cfg$privacy$minimum_public_cell,"suppressed",as.character(completeness$published_n))
  write_csv_safe(completeness,file.path(cfg$output_dir,"respondent_aggregates","completeness.csv"))
  dtab <- as.data.frame(table(district_canonical=dlabel,useNA="ifany"),stringsAsFactors=FALSE)
  names(dtab)[2] <- "n"
  dtab$district_canonical[dtab$district_canonical=="<NA>"] <- "unmatched"
  dtab$published_n <- ifelse(dtab$n<cfg$privacy$minimum_public_cell,"suppressed",as.character(dtab$n))
  write_csv_safe(dtab,file.path(cfg$output_dir,"respondent_aggregates","district.csv"))
  # Only aggregate geography groups with at least the suppression threshold.
  geo <- dplyr::count(dplyr::tibble(district=ifelse(is.na(dlabel),"[missing]",dlabel),
    kecamatan=ifelse(is.na(kec)|!nzchar(trimws(as.character(kec))),"[missing]",as.character(kec)),
    desa=ifelse(is.na(desa)|!nzchar(trimws(as.character(desa))),"[missing]",as.character(desa))),
    district,kecamatan,desa,name="n")
  geo$published_n <- ifelse(geo$n<cfg$privacy$minimum_public_cell,"suppressed",as.character(geo$n))
  geo$n <- NULL
  write_csv_safe(geo,file.path(cfg$output_dir,"respondent_aggregates","locations_review_only.csv"))
  # No respondent-level table or pseudonymous row key is written.
  invisible(list(qa=private_qa,district=dtab,location=geo))
}
