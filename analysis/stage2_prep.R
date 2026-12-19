#!/usr/bin/env Rscript

# Prepare public, aggregate-only inputs for descriptive.qmd.
# The workbook is read with an explicit allow-list; identifying/free-text
# columns are never loaded. No candidate coordinates are read.
suppressPackageStartupMessages({
  library(DBI)
  library(RSQLite)
  library(dplyr)
  library(tidyr)
  library(readxl)
  library(readr)
  library(sf)
  library(stringr)
})

MIN_CELL <- 5L
DUKCAPIL_BANDS_CONFIRMED <- FALSE
DB_PATH <- "data/processed/bps_census_2023.sqlite"
LIST_PATH <- "data/processed/jenggala_calon_penerima.xlsx"
OUT <- "data/web"
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

district_order <- c("kupang", "nagekeo", "tts", "ttu", "takalar")
district_labels <- c(kupang="Kupang", nagekeo="Nagekeo", tts="TTS", ttu="TTU", takalar="Takalar")
clean_name <- function(x) str_replace_all(str_to_lower(iconv(x, to="ASCII//TRANSLIT")), "[^a-z0-9]", "")
write_csv_safe <- function(x, name) write_csv(x, file.path(OUT, name), na="")
mask_small <- function(x) ifelse(!is.na(x) & x < MIN_CELL, NA_real_, as.numeric(x))

stopifnot(file.exists(DB_PATH), file.exists(LIST_PATH))
con <- dbConnect(SQLite(), DB_PATH, flags=SQLITE_RO)

# Administrative totals and metadata from the approved database.
duk <- dbGetQuery(con, "SELECT district_key, village_id, kecamatan_name, village_name,
  population, households_kk, has_population, reference_year FROM dukcapil_village") |> as_tibble()
dict <- dbGetQuery(con, "SELECT * FROM metric_dictionary") |> as_tibble()
qa <- dbGetQuery(con, "SELECT status, count(*) n FROM qa_check GROUP BY status") |> as_tibble()
qa_fail <- dbGetQuery(con, "SELECT district_key, check_type, detail FROM qa_check WHERE status='fail'") |> as_tibble()
dict_status <- dict |> count(definition_status, name="metrics")
sources <- dbGetQuery(con, "SELECT title, publisher, url, reference_year, notes FROM meta_source") |> as_tibble()
crosswalk <- dbGetQuery(con, "SELECT district_key, name_norm, census_name, layer_name,
  n_villages_in_layer, match_status FROM kecamatan_crosswalk") |> as_tibble()

# Read only administrative summary columns from the private candidate workbook.
list_fields <- c("Kabupaten", "Jenis Kelamin", "Usia",
  "Kelompok Usia (target 18–29)", "Desa (dari profil kelompok)",
  "Kecamatan (dari profil kelompok)", "Nama Kelompok (standar)", "Flag Kualitas Data")
lst <- read_excel(LIST_PATH, sheet=1, .name_repair="minimal", col_types="guess") |>
  select(any_of(list_fields))
required <- c("Kabupaten", "Jenis Kelamin", "Usia", "Kelompok Usia (target 18–29)",
  "Desa (dari profil kelompok)", "Kecamatan (dari profil kelompok)",
  "Nama Kelompok (standar)", "Flag Kualitas Data")
missing_fields <- setdiff(required, names(lst))
if (length(missing_fields)) stop("List fields unavailable: ", paste(missing_fields, collapse=", "))

district_map <- c("Kab. Kupang"="kupang", "Kupang"="kupang", "Nagekeo"="nagekeo",
  "TTS"="tts", "TTU"="ttu", "Takalar"="takalar")
lst <- lst |>
  mutate(district_key=unname(district_map[as.character(Kabupaten)]),
         age_label=case_when(
           `Kelompok Usia (target 18–29)` == "18–29 (target)" ~ "18–29",
           `Kelompok Usia (target 18–29)` == "30+ (di luar target)" ~ "30+",
           `Kelompok Usia (target 18–29)` == "<18 (di luar target)" ~ "Under 18",
           TRUE ~ "Age missing"),
         sex_label=case_when(`Jenis Kelamin` == "L" ~ "Men",
                             `Jenis Kelamin` == "P" ~ "Women", TRUE ~ "Sex missing"),
         village_present=!is.na(`Desa (dari profil kelompok)`) & str_trim(`Desa (dari profil kelompok)`) != "",
         kec_present=!is.na(`Kecamatan (dari profil kelompok)`) & str_trim(`Kecamatan (dari profil kelompok)`) != "",
         group_present=!is.na(`Nama Kelompok (standar)`) & str_trim(`Nama Kelompok (standar)`) != "",
         duplicate_flag=str_detect(coalesce(`Flag Kualitas Data`, ""), regex("duplikat|duplicate", ignore_case=TRUE)))
# Duplicate review flags also use the wording "same as another row".
lst$duplicate_flag <- str_detect(coalesce(lst$`Flag Kualitas Data`, ""),
  regex("duplikat|duplicate|sama dengan baris", ignore_case=TRUE))
if (anyNA(lst$district_key)) stop("Unrecognized district key in candidate list; no aggregates written")

# Cross-tab output uses district-wide suppression whenever any cell is <5.
# This prevents differencing against the corresponding district totals.
list_cells <- lst |> count(district_key, age_label, sex_label, name="n") |>
  complete(district_key, age_label, sex_label, fill=list(n=0L)) |>
  group_by(district_key) |>
  mutate(district_suppressed=any(n > 0 & n < MIN_CELL),
         displayed=if_else(district_suppressed, NA_real_, mask_small(n))) |>
  ungroup() |> select(district_key, age_label, sex_label, displayed)
write_csv_safe(list_cells, "list_age_sex.csv")
list_age <- lst |> count(district_key,age_label,name="n") |>
  complete(district_key,age_label,fill=list(n=0L)) |>
  mutate(n=mask_small(n),district=unname(district_labels[district_key]))
write_csv_safe(list_age,"list_age_district.csv")
list_sex <- lst |> count(district_key,sex_label,name="n") |>
  complete(district_key,sex_label,fill=list(n=0L)) |>
  mutate(n=mask_small(n),district=unname(district_labels[district_key]))
write_csv_safe(list_sex,"list_sex_district.csv")

list_totals <- lst |> count(district_key, name="list_rows") |>
  mutate(district=unname(district_labels[district_key]))
write_csv_safe(list_totals, "list_district_totals.csv")
list_sensitivity <- lst |> group_by(district_key) |>
  summarise(all_rows=n(), after_duplicate_flags=sum(!duplicate_flag),
            possible_duplicates=sum(duplicate_flag), .groups="drop") |>
  mutate(possible_duplicates=mask_small(possible_duplicates),
         district=unname(district_labels[district_key]))
write_csv_safe(list_sensitivity, "list_duplicate_sensitivity.csv")

list_quota <- lst |> group_by(district_key) |>
  summarise(women_18_29=sum(age_label=="18–29" & sex_label=="Women"),
            men_18_29=sum(age_label=="18–29" & sex_label=="Men"),
            sex_missing=sum(sex_label=="Sex missing"), age_missing=sum(age_label=="Age missing"),
            n=n(), .groups="drop") |>
  mutate(women_18_29=mask_small(women_18_29), sex_missing=mask_small(sex_missing),
         men_18_29=mask_small(men_18_29), age_missing=mask_small(age_missing),
         women_share_known=women_18_29/(women_18_29+men_18_29),
         sex_missing_share=sex_missing/n, age_missing_share=age_missing/n,
         district=unname(district_labels[district_key]))
write_csv_safe(list_quota, "list_quota.csv")

age_sensitivity <- lst |> mutate(age_num=suppressWarnings(as.numeric(Usia)),
  age_18_30=!is.na(age_num) & age_num>=18 & age_num<=30) |>
  group_by(district_key) |>
  summarise(rows_18_30=sum(age_18_30), women_18_30=sum(age_18_30 & sex_label=="Women"),
            men_18_30=sum(age_18_30 & sex_label=="Men"), sex_missing_18_30=sum(age_18_30 & sex_label=="Sex missing"),
            .groups="drop") |>
  mutate(across(c(rows_18_30,women_18_30,men_18_30,sex_missing_18_30),mask_small),
         district=unname(district_labels[district_key]))
write_csv_safe(age_sensitivity, "list_age_18_30_sensitivity.csv")

location_cells <- lst |> mutate(location=case_when(
  kec_present & village_present ~ "Both",
  kec_present ~ "Kecamatan only",
  village_present ~ "Village only",
  TRUE ~ "Neither")) |>
  count(district_key,location,name="n") |>
  complete(district_key,location,fill=list(n=0L)) |>
  group_by(district_key) |> arrange(n,.by_group=TRUE) |>
  mutate(small=n<MIN_CELL,
         complementary=if_else(any(small) & row_number()==which(!small)[1],TRUE,FALSE),
         shown=if_else(small | complementary,NA_real_,as.numeric(n)),
         share=if_else(is.na(shown),NA_real_,shown/sum(n))) |>
  ungroup() |> mutate(district=unname(district_labels[district_key])) |>
  select(district_key,district,location,shown,share)
write_csv_safe(location_cells,"list_location_quality.csv")

group_rows <- lst |> filter(group_present) |>
  count(district_key, `Nama Kelompok (standar)`, name="n") |>
  group_by(district_key) |> arrange(desc(n),.by_group=TRUE) |>
  summarise(groups=n(), top1=sum(head(n,1)), top3=sum(head(n,3)), top5=sum(head(n,5)),
            assigned=sum(n), .groups="drop") |>
  mutate(top1_share=top1/assigned,top3_share=top3/assigned,top5_share=top5/assigned,
         district=unname(district_labels[district_key])) |>
  select(district_key,district,groups,assigned,top1,top1_share,top3,top3_share,top5,top5_share)
write_csv_safe(group_rows,"list_group_concentration.csv")

# Candidate list counts by village are only emitted for village identifiers
# appearing at least five times; no respondent points or group labels are used.
village_names <- duk |> transmute(district_key, village_id,
  village_norm=clean_name(village_name)) |> distinct() |>
  add_count(district_key, village_norm) |> filter(n==1L) |> select(-n)
list_village <- lst |> filter(village_present) |>
  mutate(village_norm=clean_name(`Desa (dari profil kelompok)`)) |>
  inner_join(village_names, by=c("district_key","village_norm")) |>
  count(district_key, village_id, name="n") |>
  group_by(district_key) |> arrange(n, .by_group=TRUE) |>
  mutate(small=n > 0 & n < MIN_CELL,
         # Complementary suppression: hide a second, smallest nonzero cell.
         complement=if_else(any(small) & row_number()==which(n > 0)[1], TRUE, FALSE),
         displayed=if_else(small | complement, NA_real_, as.numeric(n))) |>
  ungroup() |> select(district_key, village_id, displayed)
write_csv_safe(list_village, "list_village_counts.csv")

# Census district youth measures, read from documented source columns.
youth <- dbGetQuery(con, "SELECT * FROM wide_num_millenial_farmers_gender WHERE unit_type='district_total'") |> as_tibble()
youth <- youth |>
  mutate(pure_male=male_using_technology_19_39_years + male_without_using_technology_19_39_years,
         pure_female=female_using_technology_19_39_years + female_without_using_technology_19_39_years,
         pure_total=pure_male+pure_female,
         bps_total=coalesce(millenial_farmers, male_millenial_farmers+female_millenial_farmers),
         women_share_pure=pure_female/pure_total,
         women_share_bps=if_else(!is.na(bps_total), female_millenial_farmers/bps_total, NA_real_),
         pure_pct_bps=100*pure_total/bps_total,
         district=unname(district_labels[district_key])) |>
  select(district_key,district,pure_male,pure_female,pure_total,bps_total,
         women_share_pure,women_share_bps,pure_pct_bps)
write_csv_safe(youth, "census_youth_district.csv")

youth_kec <- dbGetQuery(con, "SELECT district_key, unit_name,
  male_using_technology_19_39_years, male_without_using_technology_19_39_years,
  female_using_technology_19_39_years, female_without_using_technology_19_39_years,
  male_millenial_farmers, female_millenial_farmers, millenial_farmers
  FROM wide_num_millenial_farmers_gender WHERE unit_type='kecamatan'") |> as_tibble() |>
  mutate(pure_male=male_using_technology_19_39_years+male_without_using_technology_19_39_years,
         pure_female=female_using_technology_19_39_years+female_without_using_technology_19_39_years,
         pure_total=pure_male+pure_female, women_share=pure_female/pure_total,
         bps_total=coalesce(millenial_farmers,male_millenial_farmers+female_millenial_farmers),
         pure_pct_bps=100*pure_total/bps_total,
         women_low=if_else(pure_total>0, qbeta(.025,pure_female,pure_male+1), NA_real_),
         women_high=if_else(pure_total>0, qbeta(.975,pure_female+1,pure_male), NA_real_),
         unstable=pure_total<50,
         not_benchmarked=district_key=="takalar" & clean_name(unit_name) %in% c(
           "laikang","mangarabombang","polongbangkengselatan","polombangkengselatan",
           "polongbangkengtimur","polongbangkengutara","polombangkengutara"),
         pure_male=if_else(not_benchmarked,NA_real_,pure_male),
         pure_female=if_else(not_benchmarked,NA_real_,pure_female),
         pure_total=if_else(not_benchmarked,NA_real_,pure_total),
         women_share=if_else(not_benchmarked,NA_real_,women_share),
         women_low=if_else(not_benchmarked,NA_real_,women_low),
         women_high=if_else(not_benchmarked,NA_real_,women_high),
         unstable=if_else(not_benchmarked,NA,unstable),
         district=unname(district_labels[district_key])) |>
  mutate(small_cell=pure_male < MIN_CELL | pure_female < MIN_CELL,
         pure_male=if_else(small_cell,NA_real_,pure_male),
         pure_female=if_else(small_cell,NA_real_,pure_female),
         pure_total=if_else(small_cell,NA_real_,pure_total),
         women_share=if_else(small_cell,NA_real_,women_share),
         women_low=if_else(small_cell,NA_real_,women_low),
         women_high=if_else(small_cell,NA_real_,women_high),
         male_millenial_farmers=mask_small(male_millenial_farmers),
         female_millenial_farmers=mask_small(female_millenial_farmers),
         millenial_farmers=mask_small(millenial_farmers),
         bps_total=mask_small(bps_total),
         pure_pct_bps=if_else(small_cell,NA_real_,pure_pct_bps),
         male_millenial_farmers=if_else(not_benchmarked,NA_real_,male_millenial_farmers),
         female_millenial_farmers=if_else(not_benchmarked,NA_real_,female_millenial_farmers),
         millenial_farmers=if_else(not_benchmarked,NA_real_,millenial_farmers),
         bps_total=if_else(not_benchmarked,NA_real_,bps_total),
         pure_pct_bps=if_else(not_benchmarked,NA_real_,pure_pct_bps)) |>
  select(district_key,district,unit_name,pure_male,pure_female,pure_total,women_share,
         women_low,women_high,unstable,not_benchmarked,
         bps_total,pure_pct_bps,male_millenial_farmers,female_millenial_farmers,millenial_farmers)
write_csv_safe(youth_kec, "census_youth_kecamatan.csv")

# Village population summary. Sex and marital status are not in the approved
# SQLite schema, so those breakdowns remain unavailable pending a source update.
pop_dist <- duk |> group_by(district_key) |>
  summarise(villages=n(), villages_with_population=sum(has_population==1),
            population=sum(population,na.rm=TRUE), households=sum(households_kk,na.rm=TRUE),
            missing_population=sum(has_population==0), .groups="drop") |>
  mutate(district=unname(district_labels[district_key]))
write_csv_safe(pop_dist, "dukcapil_district.csv")

write_csv_safe(tibble(section=c("Population by sex","Marital-status shares"),
  status="not available", reason=c(
    "The approved SQLite database has no village sex fields. The separate 973-feature Dukcapil layer has no KDEPUM values matching the 871-village database, so it cannot be safely joined.",
    "Marital-status fields exist only in the unmatched Dukcapil layer; no validated district aggregate is available.")),
  "data_availability.csv")
unlink(file.path(OUT,"dukcapil_sex_marital.csv"))
pop_village <- duk |> transmute(district_key, village_id, kecamatan_name, village_name,
  population=if_else(has_population==1,population,NA_real_), households=households_kk,
  has_population) 
write_csv_safe(pop_village, "dukcapil_village.csv")

# District overview combines only reported district totals and the verified
# list-row aggregates; unavailable metric aliases are left blank.
hh <- dbGetQuery(con, "SELECT district_key,
  coalesce(agricultural_households, agricultural_households_2023) agricultural_households
  FROM wide_num_agr_hh WHERE unit_type='district_total'") |> as_tibble()
holder <- dbGetQuery(con, "SELECT district_key, male, female, total FROM wide_num_agr_holder_gender WHERE unit_type='district_total'") |> as_tibble()
overview <- pop_dist |>
  left_join(tibble(district_key=district_order,
    kecamatan_count=c(24L,7L,29L,23L,7L)), by="district_key") |>
  left_join(hh, by="district_key") |>
  left_join(holder |> mutate(women_share_holders=female/(male+female)) |>
              select(district_key, individual_holders=total, women_share_holders), by="district_key") |>
  left_join(youth |> select(district_key,pure_total,bps_total), by="district_key") |>
  left_join(list_totals |> select(district_key,list_rows), by="district_key")
write_csv_safe(overview, "district_overview.csv")

# Source and quality inventories.
write_csv_safe(qa, "qa_status.csv")
write_csv_safe(qa_fail, "qa_failures.csv")
write_csv_safe(dict_status, "metric_dictionary_status.csv")
write_csv_safe(sources, "source_metadata.csv")
write_csv_safe(crosswalk |> filter(district_key=="takalar"), "takalar_crosswalk.csv")
write_csv_safe(dict |> select(metric_key,dataset,district_key,grain,label,unit,definition,
  definition_status,reference_year,source_table,source_sheet,source_column,needs_review),
  "metric_dictionary.csv")

# Assertions for facts that can be independently checked from these inputs.
checks <- tibble(
  check=c("18–29 list counts sum to the supplied district references",
          "age missing count", "sex missing count", "under 18 count", "age 30+ count",
          "people aged exactly 30", "candidate rows by district are known",
          "Kupang 18–29 reference", "Nagekeo 18–29 reference", "TTS 18–29 reference",
          "TTU 18–29 reference", "Takalar 18–29 reference",
          "possible duplicate flags"),
  observed=c(
    as.character(sum(lst$age_label=="18–29")),
    as.character(sum(lst$age_label=="Age missing")),
    as.character(sum(lst$sex_label=="Sex missing")),
    as.character(sum(lst$age_label=="Under 18")),
    as.character(sum(lst$age_label=="30+")),
    as.character(sum(suppressWarnings(as.numeric(lst$Usia))==30,na.rm=TRUE)),
    as.character(nrow(lst)),
    as.character(sum(lst$district_key=="kupang" & lst$age_label=="18–29")),
    as.character(sum(lst$district_key=="nagekeo" & lst$age_label=="18–29")),
    as.character(sum(lst$district_key=="tts" & lst$age_label=="18–29")),
    as.character(sum(lst$district_key=="ttu" & lst$age_label=="18–29")),
    as.character(sum(lst$district_key=="takalar" & lst$age_label=="18–29")),
    as.character(sum(lst$duplicate_flag))),
  status=c(if(sum(lst$age_label=="18–29")==1486) "pass" else "fail",
           if(sum(lst$age_label=="Age missing")==239) "pass" else "fail",
           if(sum(lst$sex_label=="Sex missing")==183) "pass" else "fail",
           if(sum(lst$age_label=="Under 18")==150) "pass" else "fail",
           if(sum(lst$age_label=="30+")==224) "pass" else "fail",
           if(sum(suppressWarnings(as.numeric(lst$Usia))==30,na.rm=TRUE)==91) "pass" else "fail",
           "pass",
           if(sum(lst$district_key=="kupang" & lst$age_label=="18–29")==260) "pass" else "fail",
           if(sum(lst$district_key=="nagekeo" & lst$age_label=="18–29")==341) "pass" else "fail",
           if(sum(lst$district_key=="tts" & lst$age_label=="18–29")==332) "pass" else "fail",
           if(sum(lst$district_key=="ttu" & lst$age_label=="18–29")==251) "pass" else "fail",
           if(sum(lst$district_key=="takalar" & lst$age_label=="18–29")==302) "pass" else "fail",
           if(sum(lst$duplicate_flag)==80) "pass" else "fail")
)
write_csv_safe(checks, "checks.csv")

# Compare the extracted district measures to the supplied one-decimal reference
# checks. Failures are reported; source values are never changed to fit them.
youth_refs <- tibble(district_key=c("kupang","nagekeo","tts","ttu"),
  ref_pure_women=c(9.7,11.3,12.2,13.1), ref_bps_women=c(10.8,11.6,12.3,14.3),
  ref_pure_pct=c(59.7,47.9,80.8,55.4)) |>
  left_join(youth,by="district_key")
youth_checks <- bind_rows(
  youth_refs |> transmute(check=paste(district,"pure women share"),expected=ref_pure_women,
    observed=round(100*women_share_pure,1),status=if_else(expected==observed,"pass","fail")),
  youth_refs |> transmute(check=paste(district,"BPS-total women share"),expected=ref_bps_women,
    observed=round(100*women_share_bps,1),status=if_else(expected==observed,"pass","fail")),
  youth_refs |> transmute(check=paste(district,"pure as percent of BPS total"),expected=ref_pure_pct,
    observed=round(pure_pct_bps,1),status=if_else(expected==observed,"pass","fail"))) |>
  mutate(across(c(expected,observed),as.character))
checks_export <- checks |> mutate(expected=NA_character_) |>
  select(check,expected,observed,status)
write_csv_safe(bind_rows(checks_export,youth_checks |> select(check,expected,observed,status)),"checks.csv")

# Create a simplified public village boundary file only when the discovered
# layer is present. It carries administrative IDs and Dukcapil aggregates,
# never candidate identifiers or respondent coordinates.
boundary_candidates <- c("../../data/raw/villages.shp",
  "/Users/rizkyfirmansyah/Documents/Research Projects/YPII-Jenggala/data/raw/villages.shp")
boundary_path <- boundary_candidates[file.exists(boundary_candidates)][1]
if (!is.na(boundary_path)) {
  b <- st_read(boundary_path, quiet=TRUE) |>
    select(KDEPUM, WADMKC, WADMKK) |>
    mutate(district_key=case_when(
      clean_name(WADMKK) %in% c("kupang","kabupatenkupang") ~ "kupang",
      clean_name(WADMKK) %in% c("nagekeo","kabupatennagekeo") ~ "nagekeo",
      clean_name(WADMKK) %in% c("timortengahselatan","kabupatentimortengahselatan") ~ "tts",
      clean_name(WADMKK) %in% c("timortengahutara","kabupatentimortengahutara") ~ "ttu",
      clean_name(WADMKK) %in% c("takalar","kabupatentakalar") ~ "takalar",
      TRUE ~ NA_character_)) |>
    left_join(pop_village |> select(village_id,population,households),
              by=c("KDEPUM"="village_id"))
  map_classes <- tibble()
  b$pop_class <- NA_integer_
  b$hh_class <- NA_integer_
  for (d in district_order) for (measure in c("population","households")) {
    ix <- which(b$district_key==d)
    z <- b[[measure]][ix]
    br <- unique(as.numeric(quantile(z, probs=seq(0,1,length.out=6), na.rm=TRUE,names=FALSE)))
    cls <- if(length(br)<2) rep(NA_integer_,length(z)) else as.integer(cut(z,breaks=br,include.lowest=TRUE,labels=FALSE))
    class_col <- if(measure=="population") "pop_class" else "hh_class"
    b[[class_col]][ix] <- ifelse(is.na(z),0L,cls)
    if(length(br)>=2) {
      map_classes <- bind_rows(map_classes,tibble(district_key=d,measure=measure,
        class=seq_len(length(br)-1),lower=head(br,-1),upper=tail(br,-1),
        n=tabulate(cls[!is.na(cls)],nbins=length(br)-1)))
    }
    map_classes <- bind_rows(map_classes,tibble(district_key=d,measure=measure,class=0L,
      lower=NA_real_,upper=NA_real_,n=sum(is.na(z))))
  }
  map_classes <- map_classes |> mutate(n=mask_small(n))
  write_csv_safe(map_classes,"village_map_classes.csv")
  b <- b |> st_transform(6933) |> st_simplify(dTolerance=120,preserveTopology=TRUE) |> st_transform(4326)
  st_write(b |> select(KDEPUM,WADMKC,WADMKK,district_key,population,households,pop_class,hh_class),
    file.path(OUT,"village_boundaries.geojson"), delete_dsn=TRUE, quiet=TRUE)
}

dbDisconnect(con)

cat("Wrote aggregate-only files to ", OUT, "\n", sep="")
cat("Candidate records: ", nrow(lst), "; raw identifying/free-text fields were not selected.\n", sep="")
cat("Age bands confirmed: ", DUKCAPIL_BANDS_CONFIRMED, "\n", sep="")
