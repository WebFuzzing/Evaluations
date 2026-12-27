source("commons.R")

setup <- function(source,target){

  source("analyze-http.R")
  init(source,target)

  source("analyze-jacoco.R")
  init(source,target)
  #
  # source("analyze-wfc.R")
  # init(source,target)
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
TOP3_DATA_HTTP <- paste0("../results/",TOP3,"/data_http_bb.csv")

initTop3 <- function(){
  target <- appendPaths("../results", TOP3)
  dir.create(target, showWarnings = FALSE)
  setup("~/WORK/EXPERIMENTS/2027-llm/top3_0_4_1h", target)
}

runTop3 <- function(){

  source("analyze-http.R")

  dt <- read.csv(TOP3_DATA_HTTP, header = T)

  suts <- sort(unique(dt$SUT))

  tableManyConfigs(dt,http_covered2xx, "top3Comparison2xx", "tex", suts)
  tableManyConfigs(dt,http_covered500, "top3Comparison500", "tex",suts)
  tableManyConfigs(dt,http_covered2xx, "top3Comparison2xx", "md", suts)
  tableManyConfigs(dt,http_covered500, "top3Comparison500", "md",suts)

  time2xxGraph(dt, 3, 60, "top3Time2xx.pdf")
  time500Graph(dt, 3, 60, "top3Time500.pdf")
}


ALL10 <- "all10"
ALL10_DATA_HTTP <- paste0("../results/",ALL10,"/data_http_bb.csv")

initAll10 <- function(){
  target <- appendPaths("../results", ALL10)
  dir.create(target, showWarnings = FALSE)
  setup("~/WORK/EXPERIMENTS/2027-llm/all10_0_4", target)
}


runAll10 <- function(){

  source("analyze-http.R")

  dt <- read.csv(ALL10_DATA_HTTP, header = T)

  suts <- sort(unique(dt$SUT))

  tableManyConfigs(dt,http_covered2xx, "all10Comparison2xx", "tex", suts)
  tableManyConfigs(dt,http_covered500, "all10Comparison500", "tex",suts)
  tableManyConfigs(dt,http_covered2xx, "all10Comparison2xx", "md", suts)
  tableManyConfigs(dt,http_covered500, "all10Comparison500", "md",suts)

  graphSizeStability(dt,http_covered2xx, "all10RankStability.pdf")
  graphTop5Stability(dt,http_covered2xx, "all10Top5Stability.pdf")
  bumpGraphTime2xx(dt,1,10, "all10BumpGraph.pdf")

  # tableToolSummaryXY("Tool",dt, "2xx", http_covered2xx, dt, "500", http_covered500,"all10Overall", "tex", addBestOn = FALSE)
  # tableToolSummaryXY("Tool",dt, "2xx", http_covered2xx, dt, "500", http_covered500,"all10Overall", "md", addBestOn = FALSE)
}


SELECTION_3 <- c("gdpr-kv","management-cassandra","pn-paper-tracker")


LONG3 <- "long3"
LONG3_DATA_HTTP <- paste0("../results/",LONG3,"/data_http_bb.csv")

initLong3 <- function(){
  target <- appendPaths("../results", LONG3)
  dir.create(target, showWarnings = FALSE)
  setup("~/WORK/EXPERIMENTS/2027-llm/long3_0_4_10h", target)
}

runLong3 <- function(){

  source("analyze-http.R")
  source("graphs.R")
  dt <- read.csv(LONG3_DATA_HTTP, header = T)

  for(selection in SELECTION_3){
    timeGraph(dt, "TIME2xx",
            scale_percentage,
            "Average 2xx endpoint coverage (%)",
            30, 600, paste0("long3_",selection,".pdf"),
              specifiedSUT = selection,
              yCap = 100, showStartEnd = TRUE)
  }
}


DS3 <- "ds3"
DS3_DATA_HTTP <- paste0("../results/",DS3,"/data_http_bb.csv")

initDS3 <- function(){
  target <- appendPaths("../results", DS3)
  dir.create(target, showWarnings = FALSE)
  setup("~/WORK/EXPERIMENTS/2027-llm/deepseek_0_4_1h", target)
}

runDS3 <- function(){

  source("analyze-http.R")
  source("graphs.R")
  dt <- read.csv(DS3_DATA_HTTP, header = T)

  for(selection in SELECTION_3){
    timeGraph(dt, "TIME2xx",
              scale_percentage,
              "Average 2xx endpoint coverage (%)",
              3, 60, paste0("ds3_",selection,".pdf"),
              specifiedSUT = selection,
              yCap = 100, showStartEnd = TRUE)
  }
}


ALLDS <- "allds"
ALLDS_DATA_HTTP <- paste0("../results/",ALLDS,"/data_http_bb.csv")

initALLDS <- function(){
  target <- appendPaths("../results", ALLDS)
  dir.create(target, showWarnings = FALSE)
  setup("~/WORK/EXPERIMENTS/2027-llm/allds_0_4", target)
}

runALLDS <- function(){

  source("analyze-http.R")

  all10 <- read.csv(ALL10_DATA_HTTP, header = T)
  # results of these tools are replaced by the ones in allds
  all10 <- all10[!(all10$TOOL %in% c("autoresttest", "strix")), ]

  allds <- read.csv(ALLDS_DATA_HTTP, header = T)
  if (!identical(names(all10), names(allds))) {
    stop("Different columns in ", ALL10_DATA_HTTP, " and ", ALLDS_DATA_HTTP)
  }

  dt <- rbind(all10, allds)

  suts <- sort(unique(dt$SUT))

  tableManyConfigs(dt,http_covered2xx, "alldsComparison2xx", "tex", suts)
  tableManyConfigs(dt,http_covered500, "alldsComparison500", "tex",suts)
  tableManyConfigs(dt,http_covered2xx, "alldsComparison2xx", "md", suts)
  tableManyConfigs(dt,http_covered500, "alldsComparison500", "md",suts)

  # tableToolSummaryXY("Tool",dt, "2xx", http_covered2xx, dt, "500", http_covered500,"alldsOverall", "tex", addBestOn = FALSE)
  # tableToolSummaryXY("Tool",dt, "2xx", http_covered2xx, dt, "500", http_covered500,"alldsOverall", "md", addBestOn = FALSE)
}

verifyAll <- function(){
  verifyCSV(TOP3_DATA_HTTP, SUTS)
  verifyCSV(ALL10_DATA_HTTP, SUTS)
  verifyCSV(LONG3_DATA_HTTP,SELECTION_3)
  verifyCSV(DS3_DATA_HTTP,SELECTION_3)
  verifyCSV(ALLDS_DATA_HTTP, SUTS)
}

runAll <- function(){
  runTop3()
  runAll10()
  runLong3()
  runDS3()
  runALLDS()
}