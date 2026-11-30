source(file.path("R", "config.R"), local = TRUE)
normalize_admin <- function(x) {
  x <- tolower(trimws(as.character(x)))
  x <- gsub("^kabupaten[ .]+", "", x)
  x <- gsub("^kab[ .]+", "", x)
  x <- gsub("[^[:alnum:]]+", " ", x)
  trimws(gsub(" +", " ", x))
}
district_aliases <- data.frame(
  alias = c("kab kupang", "kab. kupang", "kupang", "kabupaten kupang",
            "kab nagekeo", "kab. nagekeo", "nagekeo",
            "kab takalar", "kab. takalar", "takalar", "tts", "timor tengah selatan",
            "kab timor tengah selatan", "ttu", "timor tengah utara", "kab timor tengah utara"),
  canonical = c(rep("Kupang",4), rep("Nagekeo",3), rep("Takalar",3),
                rep("Timor Tengah Selatan",3), rep("Timor Tengah Utara",3)),
  stringsAsFactors = FALSE
)
write_csv_safe <- function(x, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(x, path, row.names = FALSE, na = "", fileEncoding = "UTF-8")
}
source_hashes <- function(paths) {
  paths <- paths[file.exists(paths) & !dir.exists(paths)]
  data.frame(path = paths, md5 = unname(tools::md5sum(paths)), stringsAsFactors = FALSE)
}
check_sources <- function(cfg) {
  req <- c(cfg$raw_dir, cfg$sqlite_path, cfg$respondent_path,
           cfg$district_layer, cfg$dukcapil_layer, cfg$paddy_layer, cfg$roads_layer)
  missing <- req[!file.exists(req)]
  if (length(missing)) stop("Required sources missing:\n - ", paste(missing, collapse = "\n - "))
  if (!requireNamespace("sf", quietly=TRUE) || !requireNamespace("DBI", quietly=TRUE) ||
      !requireNamespace("RSQLite", quietly=TRUE) || !requireNamespace("readxl", quietly=TRUE))
    stop("Install the required project packages: sf, DBI, RSQLite, readxl.")
  invisible(TRUE)
}
