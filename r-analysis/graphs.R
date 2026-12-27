source("commons.R")

#################################################################################
# Create a time graph, in PDF format. for a timeSeries (eg, dt$TIME2xx).
# X axis represents the time, at each 'minuteIntervals' interval, starting from first non-zero interval (and so ignoring first datapoint at 0).
#   The end is provided as input in the 'cutoff' variable.
#   For example, minuteIntervals=3 and cutoff=10, would have X data points for 3,6,9,10.
# Y axis represents the average for a 'tool', based on the data-points in timeSeries for TOOL=tool.
#   The average here is the average of the averages over the distincts SUTS, where values are then scaled as percentage
#   based on how many distinct endpoints each SUT has (eg, as done in http_covered2xx).
#   If a tool has no data for a SUT, it is considered a 0 value.
#   If 'specifiedSUT' is set, Y is instead computed only on that single SUT (ie, average over its repetitions).
#   All tools are still shown (with same colors as in the graphs over all SUTs), with 0 if no data on that SUT.
#   In such case, the name of the SUT is used as title of the graph.
#   If 'yCap' is set, Y never goes above it (eg, 100 for percentages).
#   Not all timeSeries values have full length to reach the 'cutoff'.
#   In those cases, values should be padded based on last value in the series.
#   To avoid having lot of empty space, Y is cut between min y and max y values in all data.
# Lines: graph has one line per TOOL, with distinct colors/formats to clearly distinguish them.
# Legend: showing what tool each line is for. positioned top-left of the image.
#   If 'yCap' leaves no room above the lines for the legend, the legend is instead placed outside, on the right.
# If 'showStartEnd' is TRUE, the Y value of each line at its left-most and right-most points is written next to them,
#   with 1 digit precision (eg, 74.3). Lines with the same displayed value share a single label.
#   Labels are above their points but, among close values, the lowest one is written below its point.
#   Labels are then spread vertically if needed, keeping their order, so that they do not overlap.
#   They have a white background, to be readable when crossing lines.
timeGraph <- function(
  dt,
  column, # the name of the timeSeries column in dt, ie, dt$column
  scale,  # a function(values, endpoints) transforming the values of a SUT, where 'endpoints'
          # is the number of distinct endpoints of that SUT.
  yLabel,
  minuteIntervals,
  cutoff,
  graphFileName,
  specifiedSUT = NULL, # optional, name of a single SUT to use instead of all of them
  yCap = NULL, # optional, max value of the Y axis
  showStartEnd = FALSE # whether to write the first and final value of each line next to its left/right-most point
){

  xs <- timeXs(minuteIntervals, cutoff)
  tools <- sort(unique(dt$TOOL))
  ys <- timeAverages(dt, column, scale, xs, specifiedSUT)

  n <- length(tools)
  colors <- rep(c("#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e", "#e6ab02", "#a6761d", "#666666"),
                length.out = n)
  ltys <- rep(1:6, length.out = n)
  pchs <- rep(c(15:18, 0:2, 5, 6), length.out = n)

  # Y cut between min and max of the data, plus some headroom on top for the legend, to avoid it covering lines
  yMin <- min(ys)
  yMax <- max(ys)
  span <- max(yMax - yMin, 1)
  yTop <- yMax + span * 0.07 * (n + 1)

  # if the cap cuts the headroom, the legend would cover the lines: so it goes outside, on the right
  legendOutside <- !is.null(yCap) && yTop > yCap
  if (legendOutside) {
    yTop <- yCap
  }

  title <- if (is.null(specifiedSUT)) NULL else specifiedSUT

  pdf(paste0(GENERATED_FILES, "/",graphFileName), width = if (legendOutside) 9 else 7, height = 7)
  tryCatch({
    if (legendOutside) {
      # right margin large enough for the legend: text, plus space for the line sample
      legendWidth <- max(strwidth(tools, units = "inches")) + 0.9
      par(mai = c(par("mai")[1:3], legendWidth))
    }
    plot(NULL,
         xlim = range(xs), ylim = c(yMin, yTop),
         xlab = "Time (minutes)", ylab = yLabel, main = title,
         xaxt = "n")
    axis(1, at = xs)
    for (i in seq_len(n)) {
      lines(xs, ys[i, ], col = colors[i], lty = ltys[i], lwd = 2)
      points(xs, ys[i, ], col = colors[i], pch = pchs[i])
    }
    if (showStartEnd) {
      drawValueLabels(xs[1], ys[, 1], colors)
      drawValueLabels(xs[length(xs)], ys[, length(xs)], colors)
    }
    if (legendOutside) {
      # just outside the top-right corner of the plotting region
      legend(par("usr")[2], par("usr")[4], legend = tools, col = colors, lty = ltys, pch = pchs, lwd = 2,
             bty = "n", xpd = TRUE)
    } else {
      legend("topleft", legend = tools, col = colors, lty = ltys, pch = pchs, lwd = 2, bty = "n")
    }
  }, finally = {
    dev.off()
  })

  invisible(ys)
}

#################################################################################
# Used by timeGraph: on the current plot, write the 'values' (one per line, with given 'colors') at position x,
# with 1 digit precision. See timeGraph documentation for how the labels are placed.
drawValueLabels <- function(x, values, colors){
  texts <- formatC(values, digits = 1, format = "f")
  # one label per distinct displayed value, to avoid writing the same text on top of itself.
  # in the color of its line, or dark gray if shared by more lines
  labels <- unique(texts)
  labelColors <- vapply(labels, function(v) {
    which <- texts == v
    if (sum(which) == 1) colors[which] else "gray30"
  }, character(1))
  ys <- as.numeric(labels)
  o <- order(ys)
  labels <- labels[o]
  labelColors <- labelColors[o]
  ys <- ys[o]

  cex <- 0.8
  # height of a line of text, in Y units: min vertical distance between the bottoms of two labels
  h <- abs(diff(grconvertY(c(0, par("csi") * cex), "inches", "user")))
  gap <- strheight("0", cex = cex) * 0.6 # distance between a point and its label

  # ideally, the bottom of a label is just above its point.
  bottom <- ys + gap
  # but, in each group of close values (ie, labels would overlap), the lowest is written below its point instead
  n <- length(ys)
  i <- 1
  while (i <= n) {
    j <- i
    while (j < n && ys[j + 1] - ys[j] < h) {
      j <- j + 1
    }
    if (j > i) {
      bottom[i] <- ys[i] - gap - h * 0.8
    }
    i <- j + 1
  }

  # spread labels, keeping their order: push up when too close to the one below, starting from not too far below
  # the plotting region; then, if too far above it, push down instead
  bottom[1] <- max(bottom[1], par("usr")[3] - h)
  for (k in seq_len(n)[-1]) {
    bottom[k] <- max(bottom[k], bottom[k - 1] + h)
  }
  bottom[n] <- min(bottom[n], par("usr")[4] + h)
  for (k in rev(seq_len(n))[-1]) {
    bottom[k] <- min(bottom[k], bottom[k + 1] - h)
  }

  # white background, so labels stay readable when crossing lines (unavoidable when many values are close)
  halfWidth <- strwidth(labels, cex = cex) / 2 * 1.15
  rect(x - halfWidth, bottom - h * 0.1, x + halfWidth, bottom + h * 0.8, col = "white", border = NA, xpd = TRUE)
  text(x, bottom, labels, adj = c(0.5, 0), cex = cex, xpd = TRUE, col = labelColors)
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
# If 'suts' is not NULL, only those SUTs are used in the average. Tools are still all the ones in dt.
# Returns a matrix: one row per tool, one column per X value.
timeAverages <- function(dt, column, scale, xs, suts = NULL){
  if (!(column %in% names(dt))) {
    stop("Missing column ", column)
  }
  allSuts <- sort(unique(dt$SUT))
  if (is.null(suts)) {
    suts <- allSuts
  } else {
    errors <- setdiff(suts, allSuts)
    if (length(errors) > 0) {
      stop("Unrecognized SUT names: ", toString(errors))
    }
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
# The X axis follows the same X axis of timeGraph.
# All SUTS are used, but ranking for Y axis is computed at each point in time based on minuteIntervals.
# The name of the tools are displayed on left side for first data point in X axis, and then for their final
# rank on right side at cutoff time.
# The labels are in form "rank: tool", eg, "2: foo".
# If two or more tools have the same score, their rank is averaged, and they are displayed sorted by tool name.
# For example, if foo and bar are best with equal results, they fould be displayed as "1.5: bar" and "1.5: foo".
bumpGraphTime <- function(
  dt, # the data frame, containing all experiment data
  column, # the name of the timeSeries column in dt, ie, dt$column
  scale,  # a function(values, endpoints) transforming the values of a SUT, where 'endpoints'
          # is the number of distinct endpoints of that SUT. Same as in timeGraph, so ranks match its averages.
  minuteIntervals, # how many minutes each X value is collected for
  cutoff, # max X value.
  graphFileName  # output file name, typically ending with ".pdf"
){
  xs <- timeXs(minuteIntervals, cutoff)
  tools <- sort(unique(dt$TOOL))
  n <- length(tools)

  # average of each tool at each minute, as in timeGraph with the same 'scale'.
  # rounded, so that equal scores are not considered different due to floating point errors
  ys <- round(timeAverages(dt, column, scale, xs), 8)

  # ranks: one row per tool, one column per X value. 1 is the best, ie highest value. ties are averaged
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