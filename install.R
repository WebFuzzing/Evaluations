################################################################################################
## Installs the R packages needed by the analysis scripts (results-init.R, results-analyze.R and
## the ones under r-analysis), skipping the ones already installed. No confirmation is asked.
##
## Usage, from the root of this repository:
##    Rscript install.R
## or, from an R session:
##    source("install.R")
################################################################################################

# Packages used by the scripts, besides the ones coming with R itself.
# Their own dependencies are installed automatically.
PACKAGES <- c(
  "httr",      # parse_url(), to get the base path from the URLs in OpenAPI schemas
  "jsonlite",  # reading JSON files (OpenAPI schemas, WFC reports)
  "sets",      # loaded by analyze-wfc.R
  "stringr",   # str_replace_all(), to turn endpoint paths into regular expressions
  "yaml"       # reading YAML files (OpenAPI schemas)
)

# a package counts as installed only if it can actually be loaded
isInstalled <- function(p) suppressWarnings(suppressMessages(requireNamespace(p, quietly = TRUE)))

missing <- PACKAGES[!vapply(PACKAGES, isInstalled, logical(1))]

if (length(missing) == 0) {
  cat("All needed R packages are already installed:", PACKAGES, "\n")
} else {
  cat("Installing missing R packages:", missing, "\n")

  # a CRAN mirror, so that R does not ask to choose one
  repos <- getOption("repos")
  if (is.null(repos) || is.na(repos["CRAN"]) || repos["CRAN"] == "@CRAN@") {
    repos <- c(CRAN = "https://cloud.r-project.org")
  }

  # if the default library is not writable (e.g., R installed system-wide), use the personal library
  # instead of having R ask whether to create one
  if (file.access(.libPaths()[1], 2) != 0) {
    userLib <- Sys.getenv("R_LIBS_USER")
    dir.create(userLib, recursive = TRUE, showWarnings = FALSE)
    .libPaths(c(userLib, .libPaths()))
    cat("Default library not writable, installing in:", userLib, "\n")
  }

  # on Windows/macOS, use the available binaries instead of asking whether to compile newer sources
  options(install.packages.compile.from.source = "never")

  install.packages(missing, repos = repos, lib = .libPaths()[1])

  failed <- missing[!vapply(missing, isInstalled, logical(1))]
  if (length(failed) > 0) {
    stop("Failed to install R packages: ", paste(failed, collapse = ", "),
         ". See the messages above (on Linux, some packages need system libraries, e.g., libcurl and openssl for httr).")
  }
  cat("All needed R packages are now installed:", PACKAGES, "\n")
}
