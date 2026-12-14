source_dir <- "supporting_docs"
output_dir <- "docs"
files <- c("data_story_methodology.md", "data_story_source_catalogue.md", "data_story_qa_report.md")
missing <- files[!file.exists(file.path(source_dir, files))]
if (length(missing)) stop("Missing supporting source documents: ", paste(missing, collapse = ", "))
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
file.copy(file.path(source_dir, files), file.path(output_dir, files), overwrite = TRUE)
