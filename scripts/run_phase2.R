#!/usr/bin/env Rscript
args <- commandArgs(trailingOnly=TRUE)
root_arg <- if(length(args)>=1 && !startsWith(args[1],"--")) args[1] else getwd()
setwd(root_arg)
for(f in c("config.R","helpers.R","data_validation.R","admin_harmonization.R",
           "geometry_processing.R","bps_processing.R","respondent_processing.R","gis_processing.R","qa_reporting.R"))
  source(file.path("R",f),local=.GlobalEnv)
cfg <- phase2_config(getwd())
dir.create(cfg$output_dir,recursive=TRUE,showWarnings=FALSE)
dir.create(cfg$qa_dir,recursive=TRUE,showWarnings=FALSE)
dir.create(cfg$spatial_dir,recursive=TRUE,showWarnings=FALSE)
step <- if(nzchar(Sys.getenv("PHASE2_STEP"))) Sys.getenv("PHASE2_STEP") else if(any(startsWith(args,"--step="))) sub("--step=","",args[grep("^--step=",args)[1]]) else "all"
steps <- list(validate=function()validate_sources(cfg),crosswalk=function()build_crosswalk(cfg),
  boundaries=function()process_boundaries(cfg),bps=function()process_bps(cfg),
  respondents=function()process_respondents(cfg),gis=function()process_gis_layers(cfg),
  report=function()generate_qa_report(cfg))
log_step <- function(name,status) {
  p <- file.path(cfg$qa_dir,"pipeline_log.csv")
  row <- data.frame(timestamp=format(Sys.time(),tz="Asia/Jakarta",usetz=TRUE),step=name,status=status,stringsAsFactors=FALSE)
  utils::write.table(row,p,sep=",",row.names=FALSE,col.names=!file.exists(p),append=file.exists(p),qmethod="double")
}
run_step <- function(name) {
  tryCatch({steps[[name]]();log_step(name,"success")},error=function(e){log_step(name,paste0("failed: ",conditionMessage(e)));stop(e)})
}
if(identical(step,"all")) {
  for(nm in names(steps)) { message("[Phase 2] ",nm); run_step(nm) }
} else if(step %in% names(steps)) run_step(step) else stop("Unknown step: ",step)
message("Phase 2 step complete: ",step,"; outputs under ",cfg$output_dir," and ",cfg$qa_dir)
