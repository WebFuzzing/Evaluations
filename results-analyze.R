cwd <- getwd()

dir.create("generated_files", showWarnings = FALSE)

setwd("r-analysis")

source("analyze-http.R")
run()

source("analyze-jacoco.R")
run()

source("analyze-all.R")
run()

source("analyze-wfc.R")
run()

setwd(cwd)