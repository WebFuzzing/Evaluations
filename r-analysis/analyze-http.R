################################################################################################
## Analyze HTTP coverage results based on proxy for Black-Box experiments
################################################################################################

source("commons.R")
source("tables-comparison.R")

library("jsonlite")
library(yaml)

DATA_FILE_NAME <- "/data_http_bb.csv"

## aggregate raw coverage to file based on results produced by HTTP Proxy
init <- function(rawDataPath = RESULT_DIR_IN, dataOutPath = RESULT_DIR_OUT) {

  TABLE <- appendPaths(dataOutPath, DATA_FILE_NAME)
  unlink(TABLE)

  patterns <- c(
    file.path(rawDataPath, "wfd"),
    file.path(rawDataPath, "*", "wfd")
  )
  wfdDir <- unlist(lapply(patterns, Sys.glob))[1]

  tryCatch({
    sink(TABLE, append = TRUE, split = TRUE)

    cat("SUT,TOOL,CALLS,ENDPOINTS,COVERED2xx,COVERED500,TIME2xx,TIME500\n")

    # map from SUT name to endpoints verb:path
    endpoints <- list()

    for (table in sort(list.files(rawDataPath, recursive = TRUE, full.names = TRUE, pattern = "^.*minlog.csv$"))) {

      #status_code,path,request.method
      dt <- read.csv(table, header = T)
      fileName <- basename(table)
      tokens <- strsplit(fileName, "__")
      sut <- tokens[[1]][1]
      tool <- tokens[[1]][2]

      if(tool=="base"){
        next
      }

      cat(sut, ",", tool, sep = "")

      calls <- nrow(dt)
      cat(",",calls, sep="")

      if(! hasName(endpoints,sut)){
         # we need to analyze an OpenAPI schema only once
         endpoints[[sut]] <- collectEndpointInfo(sut,wfdDir)
      }
      ep <- endpoints[[sut]]
      cat(",",length(ep),sep="")

      # for each endpoint, the elapsed seconds of its first matching call (Inf if never matched)
      elapsed <- elapsedSeconds(dt)
      first2xx <- firstMatchTimes(ep, dt, elapsed, 200, 299)
      first500 <- firstMatchTimes(ep, dt, elapsed, 500, 500)

      ok2xx   <- is.finite(first2xx)
      fail500 <- is.finite(first500)

      cat(",", sum(ok2xx),sep="")
      cat(",", sum(fail500),sep="")
      cat(",", timeSeries(first2xx, elapsed), sep="")
      cat(",", timeSeries(first500, elapsed), sep="")
      cat("\n")
    }
  }, finally = {
    sink()
  })
}

checkData <- function(dataOutPath = RESULT_DIR_OUT) {

  dt <- read.csv(appendPaths(dataOutPath, DATA_FILE_NAME), header = T)

  tools <- sort(unique(dt$TOOL))
  suts <- sort(unique(dt$SUT))

  for (s in suts) {
    cat("\n")

    sMask <- dt$SUT == s

    total <- unique(dt$ENDPOINTS[sMask])[1]

    for (t in tools) {
      mask <- sMask & dt$TOOL == t

      cov <- dt$COVERED2xx[mask]

      if (length(cov) == 0) {
        cat("WARNING: no data for ", t, " on ", s, "\n")
        cov <- c(0)
      } else {
        covAvg <- mean((cov / total) * 100)
        calls <- mean(dt$CALLS[mask])
        faults <- mean(dt$COVERED500[mask])
        cat("2xx coverage ", t, " (", length(cov), ") on ", s, ":", covAvg," done in ",calls," HTTP calls, finding faults: ",faults, "\n", sep = "")
      }
    }
  }

  missing <- setdiff(SUTS, suts)
  if (length(missing) > 0) {
    cat("\n\nWARNING. Missing SUTs: ", missing, "\n")
  }

}

#################################################################################
# Create a time graph, in PDF format. for the timeSeries dt$TIME2xx.
# X axis represents the time, at each 'minuteIntervals' interval, starting from first non-zero interval (and so ignoring first datapoint at 0).
#   The end is provided as input in the 'cutoff' variable.
#   For example, minuteIntervals=3 and cutoff=10, would have X data points for 3,6,9,10.
# Y axis represents the average for a 'tool', based on the data-points in timeSeries for TOOL=tool.
#   The average here is the average of the averages over the distincts SUTS, where values are then scaled as percentage
#   based on how many distinct endpoints each SUT has (eg, as done in http_covered2xx).
#   If a tool has no data for a SUT, it is considered a 0 value.
#   Not all timeSeries values have full length to reach the 'cutoff'.
#   In those cases, values should be padded based on last value in the series.
#   To avoid having lot of empty space, Y is cut between min y and max y values in all data.
# Lines: graph has one line per TOOL, with distinct colors/formats to clearly distinguish them.
# Legend: showing what tool each line is for. positioned top-left of the image.
time2xxGraph <- function(
  dt, # the data frame, containing all experiment data
  minuteIntervals, # how many minutes each X value is collected for
  cutoff, # max X value.
  graphFileName  # output file name, typically ending with ".pdf"
){
  timeGraph(dt, "TIME2xx",
            # as in http_covered2xx: percentage of the endpoints of the SUT
            function(values, endpoints) values / endpoints * 100,
            "Average 2xx endpoint coverage (%)",
            minuteIntervals, cutoff, graphFileName)
}

#################################################################################
# Same as time2xxGraph, but for the timeSeries dt$TIME500.
# Y values are not scaled: they are the number of endpoints with a 500 fault (as done in http_covered500).
time500Graph <- function(
  dt, # the data frame, containing all experiment data
  minuteIntervals, # how many minutes each X value is collected for
  cutoff, # max X value.
  graphFileName  # output file name, typically ending with ".pdf"
){
  timeGraph(dt, "TIME500",
            # as in http_covered500: raw number of endpoints
            function(values, endpoints) values,
            "Average number of endpoints with 500 faults",
            minuteIntervals, cutoff, graphFileName)
}

#################################################################################
# Minutes on the X axis of the time graphs, eg 3,6,9,10 for minuteIntervals=3 and cutoff=10
timeXs <- function(minuteIntervals, cutoff){
  if (minuteIntervals <= 0 || cutoff < minuteIntervals) {
    stop("Invalid minuteIntervals=", minuteIntervals, " and cutoff=", cutoff)
  }
  unique(c(seq(minuteIntervals, cutoff, by = minuteIntervals), cutoff))
}

#################################################################################
# For each tool (sorted by name) and each minute in xs, the average over all SUTs of the 'scale'd average
# over the repetitions of the time series in 'column' (see timeGraph).
# Returns a matrix: one row per tool, one column per X value.
timeAverages <- function(dt, column, scale, xs){
  if (!(column %in% names(dt))) {
    stop("Missing column ", column)
  }

  # value of a series at each minute in xs, padded with its last value if too short.
  # index i in the series represents minute i, ie position i+1 in the vector
  valuesAt <- function(series) {
    v <- as.numeric(strsplit(series, "|", fixed = TRUE)[[1]])
    if (length(v) == 0 || anyNA(v)) {
      stop("Invalid time series: ", series)
    }
    v[pmin(xs + 1, length(v))]
  }

  tools <- sort(unique(dt$TOOL))
  suts <- sort(unique(dt$SUT))

  # matrix: one row per tool, one column per X value
  ys <- t(vapply(tools, function(tool) {
    perSut <- lapply(suts, function(s) {
      mask <- dt$TOOL == tool & dt$SUT == s
      if (!any(mask)) {
        # no data for this tool on this SUT: counts as 0
        return(rep(0, length(xs)))
      }
      total <- unique(dt$ENDPOINTS[mask])[1]
      runs <- vapply(as.character(dt[[column]][mask]), valuesAt, numeric(length(xs)))
      # average over the repetitions on this SUT, then scaled
      scale(rowMeans(matrix(runs, nrow = length(xs))), total)
    })
    # average of the averages over all the SUTs
    rowMeans(matrix(unlist(perSut), nrow = length(xs)))
  }, numeric(length(xs))))
  matrix(ys, nrow = length(tools))
}

#################################################################################
# Shared implementation of time2xxGraph and time500Graph (see their documentation).
# 'column' is the name of the timeSeries column in dt.
# 'scale' is a function(values, endpoints) transforming the values of a SUT, where 'endpoints'
#   is the number of distinct endpoints of that SUT.
# 'yLabel' is the label of the Y axis.
# Returns (invisibly) the plotted matrix: one row per tool, one column per X value.
timeGraph <- function(dt, column, scale, yLabel, minuteIntervals, cutoff, graphFileName){

  xs <- timeXs(minuteIntervals, cutoff)
  tools <- sort(unique(dt$TOOL))
  ys <- timeAverages(dt, column, scale, xs)

  n <- length(tools)
  colors <- rep(c("#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e", "#e6ab02", "#a6761d", "#666666"),
                length.out = n)
  ltys <- rep(1:6, length.out = n)
  pchs <- rep(c(15:18, 0:2, 5, 6), length.out = n)

  # Y cut between min and max of the data, plus some headroom on top for the legend, to avoid it covering lines
  yMin <- min(ys)
  yMax <- max(ys)
  span <- max(yMax - yMin, 1)
  yMax <- yMax + span * 0.07 * (n + 1)

  pdf(paste0(GENERATED_FILES, "/",graphFileName))
  tryCatch({
    plot(NULL,
         xlim = range(xs), ylim = c(yMin, yMax),
         xlab = "Time (minutes)", ylab = yLabel,
         xaxt = "n")
    axis(1, at = xs)
    for (i in seq_len(n)) {
      lines(xs, ys[i, ], col = colors[i], lty = ltys[i], lwd = 2)
      points(xs, ys[i, ], col = colors[i], pch = pchs[i])
    }
    legend("topleft", legend = tools, col = colors, lty = ltys, pch = pchs, lwd = 2, bty = "n")
  }, finally = {
    dev.off()
  })

  invisible(ys)
}


#################################################################################
# Create a graph, in PDF format, for rank stability of results, stored in GENERATED_FILES.
# X axis represents the number of SUTS used to compute resultsLambda on, from 1 to N, where N is the number of
#   distinct SUTs.
#   For x=N, ie,  the rightmost element on X axis,  the resultsLambda is computed for all distinct TOOL, and averaged over all
#      SUTs. This is practically the same type of data when computing tableManyConfigs with same resultsLambda.
#      The 5 best TOOL with highest average are identified: B1, B2, B3, B4 and B5.
#   For each other x in 1:(N-1), a random subset R of elements in SUTS is selected, with size |R|=x.
#       The resultsLambad is recomputed,  but this time only using the subset R,  but still all TOOL.
#       This process is repeated T=100 times.
#       For each of the 100 repetitions, we compute resultsLambda, and check if tool B1 is still providing the best result,
#       tool B2 provides the second best results, B3 the third best results, and so on to B5.
#       For these 5 distinct tools, we check the number of times K1, K2, K3, K4, K5 out of 100 in which this happens for them.
# Y axis contains the values K1 to K5, computed for each distinct value of x in 1:(N-1).
#      Note that, by construction, at position N=|SUTS| we have K1=100, K2=100, K3=100, K4=100 K5=100.
#      Although one would expect a monotonic increase of Ks at increase of X, due to the random samples (ie size N) this
#      cannot be guaranteed.
# Lines: there are 5 distinct lines, representing the values Ks varying wiht X.
# Legend: shows what TOOL (and rank in 1 to 5) is which line for, positioned on bottom-right.
#         eg, the second best tool named "foo" would be labeled "2: foo".
#         Those labels are sorted by rank.
graphSizeStability <- function(
  dt, # the data frame, containing all experiment data
  resultsLambda, # a lambda(dt,mask) returning an array/list of result values.
                 # could be a column of dt, eg, dt$someResults[mask], or a transformation
                 # involving more than 1 column, eg, cov/tot.
  graphFileName,  # output file name, typically ending with ".pdf"
  repetitions = 1000, # T, how many random subsets are sampled for each x
  seed = 42 # for reproducibility of the random subsets. if NULL, the RNG is not seeded
){
  rankStability(dt, resultsLambda, graphFileName, repetitions, seed,
                "Times rank is preserved",
                # labels: rank and name of each best tool
                function(best, tools) paste0(seq_along(best), ": ", tools[best]),
                # k-th best tool still at the k-th position in the subset
                function(top, best) top == best)
}

#################################################################################
# Create a graph, in PDF format, for rank stability of results, stored in GENERATED_FILES.
# The generated graph is similar to graphSizeStability.
# The goal is to visualize of often the top-Z tools are still among the top Z when using a subset of SUTs, regardless
# of their relative order in such subset.
# The X axis has the same semantics: ie representing subsets of SUTs of size x.
# However, for Y axis, there are 5 lines:
# 1) the number of times K (out of repetitions) in which the best tool B1 is evaluated as best on the subset.
# 2) the number of times K (out of repetitions) in which the two best TOOL B1 and B2 are both among the 2 best on the subset,
#    ignoring their ordering. For example, if on subset B2 is better than B1, it still count for K.
# 3) same as (1) and (2), but checking that three best B1-B2-B3 are all in the top 3 on the subsets, regardless of their relative order
# 4) same as others, but counting top 4 tools
# 5) same as others, but counting top 5 tools.
# The legend should show for each line what they represents, with names like "Top 1" to "Top 5".
graphTop5Stability <- function(
  dt, # the data frame, containing all experiment data
  resultsLambda, # a lambda(dt,mask) returning an array/list of result values.
  # could be a column of dt, eg, dt$someResults[mask], or a transformation
  # involving more than 1 column, eg, cov/tot.
  graphFileName,  # output file name, typically ending with ".pdf"
  repetitions = 1000, # T, how many random subsets are sampled for each x
  seed = 42 # for reproducibility of the random subsets. if NULL, the RNG is not seeded
){
  rankStability(dt, resultsLambda, graphFileName, repetitions, seed,
                "Times top tools are preserved",
                function(best, tools) paste0("Top ", seq_along(best)),
                # for each z, the z best tools are all among the z best in the subset, in any order
                function(top, best) vapply(seq_along(best), function(z) base::all(best[1:z] %in% top[1:z]), logical(1)))
}

#################################################################################
# Shared implementation of graphSizeStability and graphTop5Stability (see their documentation).
# The B1..B5 best tools are computed on all SUTs. Then, for each subset size x in 1:(N-1), 'repetitions' random
# subsets of SUTs of size x are sampled, and the tools are ranked on each of them.
# 'yLabel' is the label of the Y axis (the number of repetitions is appended to it).
# 'labelsFn' is a function(best, tools) returning the legend labels of the lines, one per best tool,
#   where 'best' are the indices in 'tools' of B1..B5.
# 'matchFn' is a function(top, best) returning one logical per line, telling if that line counts the subset,
#   where 'top' are the indices of the 5 best tools on the subset, and 'best' are the indices of B1..B5.
#   At x=N, by construction, every line must count.
# Returns (invisibly) the plotted K matrix: one row per line, one column per x in 1:N.
rankStability <- function(dt, resultsLambda, graphFileName, repetitions, seed, yLabel, labelsFn, matchFn){
  verifyDataFrame(dt)

  tools <- sort(unique(dt$TOOL))
  suts <- sort(unique(dt$SUT))
  nSuts <- length(suts)
  nBest <- min(5, length(tools))

  if (nSuts < 1 || length(tools) < 1) {
    stop("No data")
  }
  if (repetitions < 1) {
    stop("Invalid repetitions=", repetitions)
  }

  # average result of each tool on each SUT, as done in tableManyConfigs.
  # computed only once, as subsets of SUTs just select rows of this matrix
  avgs <- matrix(nrow = nSuts, ncol = length(tools))
  for (j in seq_len(nSuts)) {
    for (i in seq_along(tools)) {
      avgs[j, i] <- mean(resultsLambda(dt, dt$SUT == suts[[j]] & dt$TOOL == tools[[i]]))
    }
  }

  # indices of the best tools, sorted by highest average over the selected SUTs (ties broken by tool name order)
  ranking <- function(rows) {
    order(-colMeans(avgs[rows, , drop = FALSE]))[1:nBest]
  }

  best <- ranking(seq_len(nSuts))

  if (!is.null(seed)) {
    set.seed(seed)
  }

  # K matrix: one row per line, one column per x in 1:N
  ks <- matrix(nrow = nBest, ncol = nSuts)
  ks[, nSuts] <- repetitions * matchFn(best, best)
  for (x in seq_len(nSuts - 1)) {
    counts <- rep(0, nBest)
    for (r in seq_len(repetitions)) {
      counts <- counts + matchFn(ranking(sample(nSuts, x)), best)
    }
    ks[, x] <- counts
  }

  labels <- labelsFn(best, tools)
  colors <- c("#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e")[seq_len(nBest)]
  ltys <- seq_len(nBest)
  pchs <- c(15:18, 0)[seq_len(nBest)]

  xs <- seq_len(nSuts)

  pdf(paste0(GENERATED_FILES, "/", graphFileName))
  tryCatch({
    plot(NULL,
         xlim = range(xs), ylim = c(0, repetitions),
         xlab = "Number of SUTs", ylab = paste0(yLabel, " (out of ", repetitions, ")"),
         yaxt = "n")
    axis(2, at = pretty(c(0, repetitions)))
    for (i in seq_len(nBest)) {
      lines(xs, ks[i, ], col = colors[i], lty = ltys[i], lwd = 2)
      points(xs, ks[i, ], col = colors[i], pch = pchs[i])
    }
    # bottom-right: as lines tend to increase with x, that area is usually empty
    legend("bottomright", legend = labels, col = colors, lty = ltys, pch = pchs, lwd = 2, bty = "n")
  }, finally = {
    dev.off()
  })

  rownames(ks) <- labels
  invisible(ks)
}


#################################################################################
# Create a bump graph, in PDF format, for the ranks of different tools through time, stored in GENERATED_FILES.
# The X axis follows the same X axis of time2xxGraph.
# All SUTS are used, but ranking for Y axis is computed at each point in time based on minuteIntervals.
# The name of the tools are displayed on left side for first data point in X axis, and then for their final
# rank on right side at cutoff time.
# The labels are in form "rank: tool", eg, "2: foo".
# If two or more tools have the same score, their rank is averaged, and they are displayed sorted by tool name.
# For example, if foo and bar are best with equal results, they fould be displayed as "1.5: bar" and "1.5: foo".
bumpGraphTime2xx <- function(
  dt, # the data frame, containing all experiment data
  minuteIntervals, # how many minutes each X value is collected for
  cutoff, # max X value.
  graphFileName  # output file name, typically ending with ".pdf"
){
  xs <- timeXs(minuteIntervals, cutoff)
  tools <- sort(unique(dt$TOOL))
  n <- length(tools)

  # average 2xx coverage (%) of each tool at each minute, as in time2xxGraph.
  # rounded, so that equal scores are not considered different due to floating point errors
  ys <- round(timeAverages(dt, "TIME2xx", function(values, endpoints) values / endpoints * 100, xs), 8)

  # ranks: one row per tool, one column per X value. 1 is the best, ie highest coverage. ties are averaged
  ranks <- matrix(apply(-ys, 2, rank, ties.method = "average"), nrow = n)
  dimnames(ranks) <- list(tools, xs)

  colors <- rep(c("#4e79a7", "#f28e2b", "#e15759", "#76b7b2", "#59a14f",
                  "#b8860b", "#b07aa1", "#8b8b00", "#9c755f", "#7f7f7f"), length.out = n)
  pchs <- rep(c(15:18, 0:2, 5, 6, 8), length.out = n)

  # labels on one side, for the ranks in column k.
  # Sorted by rank, and then by name for tied tools. The i-th label is placed at height i: as tied tools have
  # their average rank, the labels of a tie are spread evenly around it, and so they do not overlap
  sideLabels <- function(k) {
    o <- order(ranks[, k], tools)
    list(tool = o,
         y = seq_len(n),
         text = paste0(formatC(ranks[o, k], format = "fg"), ": ", tools[o]))
  }
  left <- sideLabels(1)
  right <- sideLabels(length(xs))

  pdf(paste0(GENERATED_FILES, "/", graphFileName), width = 9, height = 6)
  tryCatch({
    # margins large enough for the labels on both sides
    labelWidth <- max(strwidth(c(left$text, right$text), units = "inches"))
    par(mai = c(1, labelWidth + 0.3, 0.3, labelWidth + 0.3))

    # Y reversed, so that the best rank 1 is on top
    plot(NULL,
         xlim = range(xs), ylim = c(n + 0.5, 0.5),
         xlab = "Time (minutes)", ylab = "",
         axes = FALSE)
    axis(1, at = xs)
    abline(h = seq_len(n), col = "gray90")

    for (i in seq_len(n)) {
      lines(xs, ranks[i, ], col = colors[i], lwd = 2)
      points(xs, ranks[i, ], col = colors[i], pch = pchs[i])
    }

    # labels outside the plotting region, connected to the first/last point of their line in case of ties
    gap <- diff(par("usr")[1:2]) * 0.02
    segments(xs[1] - gap, left$y, xs[1], ranks[left$tool, 1], col = colors[left$tool], xpd = TRUE)
    text(xs[1] - gap, left$y, left$text, col = colors[left$tool], pos = 2, xpd = TRUE)
    last <- length(xs)
    segments(xs[last] + gap, right$y, xs[last], ranks[right$tool, last], col = colors[right$tool], xpd = TRUE)
    text(xs[last] + gap, right$y, right$text, col = colors[right$tool], pos = 4, xpd = TRUE)
  }, finally = {
    dev.off()
  })

  invisible(ranks)
}


splitEndpoint <- function(endpoint) {
  m <- regexpr(":", endpoint)
  if (m == -1){
     stop("Invalid endpoint ", endpoint)
  }
  return(c(toupper(substr(endpoint, 1, m-1)), substr(endpoint, m+1, nchar(endpoint))))
}


hasAnyMatch <- function(endpoint,dt,codeMin,codeMax){

    verbPath <- splitEndpoint(endpoint)
    regex <- pathToRegex(verbPath[[2]])

    # for (i in seq_len(nrow(dt))) {
    #   e <- dt[i, ]
    #
    #   if(e$status_code >= codeMin && e$status_code <= codeMax && e$method==verbPath[[1]] && grepl(regex,e$path)){
    #     return(TRUE)
    #   }
    # }
    # return(FALSE)

    filtered <- dt[dt$method == verbPath[[1]] &
                   dt$status_code >= codeMin &
                   dt$status_code <= codeMax, ]
    return(any(grepl(regex, filtered$path)))
}

## seconds elapsed since the first logged call, for each row of dt
elapsedSeconds <- function(dt){
    if (!("timestamp_seconds" %in% names(dt))) {
        stop("Missing column timestamp_seconds")
    }
    ts <- as.numeric(dt$timestamp_seconds)
    if (anyNA(ts)) {
        stop("Missing/invalid values in timestamp_seconds")
    }
    if (length(ts) == 0) {
        return(numeric(0))
    }
    return(ts - min(ts))
}

## For each endpoint, the elapsed seconds of the earliest call matching it with a status in [codeMin,codeMax].
## Inf if there is no such call.
## For speed on large logs, rows with a status in [codeMin,codeMax] are first reduced to the earliest call of each distinct
## (method,path): the earliest matching call of an endpoint is the earliest among the distinct paths
## its regex matches. So each regex is run only on the distinct paths with the endpoint's method,
## instead of on every row of the log.
firstMatchTimes <- function(endpoints, dt, elapsed, codeMin, codeMax){

    result <- rep(Inf, length(endpoints))

    inRange <- dt$status_code >= codeMin & dt$status_code <= codeMax
    inRange[is.na(inRange)] <- FALSE
    if (!any(inRange)) {
        return(result)
    }

    methods <- as.character(dt$method[inRange])
    paths <- as.character(dt$path[inRange])
    times <- elapsed[inRange]

    # earliest call of each distinct (method,path): sort by time, keep the first occurrence of each pair
    o <- order(times)
    keep <- o[!duplicated(data.frame(methods[o], paths[o]))]
    methods <- methods[keep]
    paths <- paths[keep]
    times <- times[keep]

    for (i in seq_along(endpoints)) {
        verbPath <- splitEndpoint(endpoints[[i]])
        regex <- pathToRegex(verbPath[[2]])

        candidates <- which(methods == verbPath[[1]])
        if (length(candidates) == 0) {
            next
        }
        matched <- candidates[grepl(regex, paths[candidates])]
        if (length(matched) > 0) {
            result[i] <- min(times[matched])
        }
    }
    return(result)
}

## Given the first-match times of each endpoint, build a "|" separated list where
## index i (starting from 0) is the number of endpoints covered within i minutes
## (ie, elapsed <= 60*i). The last element covers the whole log, so equals the final count.
## For an empty log, it is just "0"
timeSeries <- function(firstTimes, elapsed){
    minutes <- if (length(elapsed) == 0) 0 else ceiling(max(elapsed) / 60)
    values <- vapply(0:minutes, function(i) sum(firstTimes <= 60 * i), numeric(1))
    return(paste(values, collapse = "|"))
}


collectEndpointInfo <- function(sut,wfdDir){

    schema <- readSchema(sut,wfdDir)

    # OpenAPI v2
    basePath <- schema$basePath
    if (is.null(basePath)) {

        basePath <- "/"

        # OpenAPI v3
        if(!is.null(schema$servers)){

          if(is.data.frame(schema$servers)){
            if(nrow(schema$servers)>0 ){
              url <- schema$servers$url[[1]]
            }

          } else if(is.list(schema$servers)){
             if(length(schema$servers)>0){
               url <- schema$servers[[1]]$url
             }
          } else {
            stop("Can't handle schema$servers of type ", class(schema$servers))
          }

          if(!is.null(url)){
            path <- httr::parse_url(url)$path
            if(!is.null(path) && path != ""){
              basePath <- combinePaths("/",path)
            }
          }
        }
    }

    paths <- schema$paths
    if (is.null(paths)) {
        stop("No paths found in the OpenAPI schema")
    }

    endpoints <- character()

    for (path_name in names(paths)) {

        full_path <- combinePaths(basePath, path_name)

        path_item <- paths[[path_name]]
        for (method in names(path_item)) {
          if (method %in% c("get", "post", "put", "delete", "patch", "head", "options", "trace","query")) {
            endpoints <- c(endpoints, paste0(toupper(method),":",full_path))
          } else if(method %in% c("summary","description","servers","parameters")){
            # can ignore
          } else if(method %in% c("additionalOperations","$ref")){
            # TODO need to implement it, eventually
            stop("MUST add support for ", method)
          } else if(startsWith(method,"x-")){
            # should ignore
          } else {
            # If this happens, need to check if invalid schema (and skip specific value here), or if we did something wrong
            stop("Unrecognized method ", method)
          }
        }
    }
    return(endpoints)
}

combinePaths <- function(basePath, path){
    if (is.null(basePath) || basePath=="" || basePath == "/") {
      if(startsWith(path, "/")){
        return(path)
      }
      return(paste0("/",path))
    }
    if(! startsWith(basePath,"/")){
      basePath <- "/" + basePath
    }
    if(endsWith(basePath,"/") && startsWith(path,"/")){
      basePath <- substr(basePath, 1, nchar(basePath) - 1)
    }
    return(paste0(basePath,path))
}

pathToRegex <- function(path) {
  # Escape special regex characters first, but not {}
  path <- stringr::str_replace_all(path, "([.+*?^$()\\[\\]|])", "\\\\\\1")
  # Replace {param} with [^/]+ (matches any character except /)
  path <- stringr::str_replace_all(path, "\\{[^}]+\\}", "[^/]+")
  # Ensure exact match from start to end. ignore ? query params and # anchors
  paste0("^", path, "(?:[?#].*)?$")
}

readSchema <- function(base_name,wfdDir) {

  schema_folder <- paste0(wfdDir,"/openapi/")
  json_file <- paste0(schema_folder,base_name, ".json")
  yaml_file <- paste0(schema_folder,base_name, ".yaml")

  if (file.exists(json_file)) {
    tryCatch({
      return(jsonlite::fromJSON(json_file))
    }, error = function(e) {
      stop("Failed to parse JSON file ", json_file, " : ", e$message)
    })
  } else if (file.exists(yaml_file)) {
    tryCatch({
      return(yaml::read_yaml(yaml_file))
    }, error = function(e) {
      stop("Failed to parse YAML file ", yaml_file," : ", e$message)
    })
  } else {
    stop("Neither ", json_file, " nor ", yaml_file, " exists")
  }
}

http_covered2xx <- function(dt,mask){
  cov <- dt$COVERED2xx[mask]
  if (length(cov) == 0) {
    return(c(0))
  }
  total <- unique(dt$ENDPOINTS[mask])[1]
  cov <- (cov / total) * 100
  return(cov)
}

http_covered500 <- function(dt,mask){
  cov <- dt$COVERED500[mask]
  if(length(cov) == 0){
    return(c(0))
  }
  return(cov)
}

################################################################
all <- function(dataOutPath = RESULT_DIR_OUT) {

  dt <- read.csv(appendPaths(dataOutPath, DATA_FILE_NAME), header = T)

  suts <- sort(unique(dt$SUT))

  tableManyConfigs(dt,http_covered2xx, "comparisonAll2xx", "tex", suts)
  tableManyConfigs(dt,http_covered500, "comparisonAll500", "tex",suts)
  tableManyConfigs(dt,http_covered2xx, "comparisonAll2xx", "md", suts)
  tableManyConfigs(dt,http_covered500, "comparisonAll500", "md",suts)
}
