source("r-analysis/commons.R")

setup <- function(source,target){

  source("r-analysis/analyze-http.R")
  init(source,target)

  source("r-analysis/analyze-jacoco.R")
  init(source,target)

  source("r-analysis/analyze-wfc.R")
  init(source,target)
}

verifyCSV <- function(path, expectedSuts){

  dt <- read.csv(path, header = T)

  tools <- sort(unique(dt$TOOL))
  suts <- sort(unique(dt$SUT))

  cat(path,"\n")
  cat("#Tools ", length(tools), ":", tools, "\n")
  cat("#SUTs: ", length(suts), "\n")

  missing <- setdiff(expectedSuts, suts)
  if (length(missing) > 0) {
    cat("WARNING. Missing SUTs: ", missing, "\n")
  }
}



#########################################

TOP3 <- "top3"


initTop3 <- function(){
  target <- appendPaths("./results", TOP3)
  dir.create(target, showWarnings = FALSE)
  setup("~/WORK/EXPERIMENTS/2027-llm/top3_0_4_1h", target)
}


verifyAll <- function(){
  verifyCSV(paste0("./results/",TOP3,"/data_http_bb.csv"), SUTS)
  verifyCSV(paste0("./results/",TOP3,"/data_jacoco_bb.csv"), SUTS)
}
