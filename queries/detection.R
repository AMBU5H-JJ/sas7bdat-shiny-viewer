# Provisional review settings, not validated clinical cutoffs.
query_defaults <- list(min_n = 5, multiplier = 3, z_limit = 3.5,
                       rare_n = 30, rare_count = 2, rare_pct = .1,
                       candidates = c(-9, -99, -999, 99, 999, 9999, 99999),
                       gap = 3, central = 1.5, factors = c(10, 100, 1000))

number_text <- function(x) sprintf("%.10g", x)

# 'emit' takes indices within the usable vector. The engine translates them
# back to original file rows once, independently of preview ordering.
check_rare <- function(x, s, emit, skip) {
  n <- length(x)
  if (n < s$rare_n) return(skip("rare", sprintf("Needs %d usable values (found %d)", s$rare_n, n)))
  levels <- unique(x)
  codes <- match(x, levels)
  counts <- tabulate(codes)
  if (length(counts) < 2) return(skip("rare", "Constant variable"))
  rare <- counts <= s$rare_count | counts / n <= s$rare_pct / 100
  i <- which(rare[codes])
  if (!length(i)) return()
  top <- head(order(counts, decreasing = TRUE), 2)
  freq <- counts[codes[i]]
  emit("rare", i,
       sprintf("Frequency %d / %d (%s%%), minimum n %d. Count <= %d or share <= %s%%. Top levels %s cover %s%%.",
               freq, n, number_text(100 * freq / n), s$rare_n, s$rare_count, number_text(s$rare_pct),
               paste(encodeString(as.character(levels[top]), quote = '"'), collapse = ", "),
               number_text(100 * sum(counts[top]) / n)),
       "Infrequent among observed codes. A genuine small group is possible.")
}

check_sentinels <- function(x, s, emit, skip) {
  # Only evaluate candidates actually observed. Repeated copies of a candidate
  # do not contribute to its own reference distribution.
  candidates <- intersect(s$candidates, x)
  for (code in candidates) {
    i <- which(x == code)
    count <- length(i)
    n <- length(x)
    if (count > s$rare_count && count / n > s$rare_pct / 100) next
    rest <- x[-i]
    if (length(rest) < s$min_n - 1) {
      skip("sentinel", "Too few other observations for comparison")
      next
    }
    spread <- IQR(rest)
    unit <- if (spread > 0) spread else max(1, diff(range(rest)))
    gap <- min(abs(rest - code))
    if (gap > s$gap * unit) {
      emit("sentinel", i,
           sprintf(paste("Candidate %s occurs %d / %d (%s%%), minimum n %d. Count <= %d or share <= %s%%.",
                         "Nearest gap %s > %s x %s (other values' %s)."),
                   number_text(code), count, n, number_text(100 * count / n), s$min_n,
                   s$rare_count, number_text(s$rare_pct), number_text(gap),
                   number_text(s$gap), number_text(unit),
                   if (spread > 0) "IQR" else "range with floor 1, IQR zero"),
           "An infrequent, isolated code may represent missingness. Verify the coding convention.")
    }
  }
}

check_scale <- function(x, i, fences, s, emit) {
  # Each candidate lies strictly beyond its quartile. Sort once and index
  # type-7 quantiles of the n-1 other values, skipping the candidate rank.
  ord <- order(x)
  ranks <- match(i, ord)
  other_quantile <- function(p) {
    h <- 1 + (length(x) - 2) * p
    at <- function(k) x[ord[k + (ranks <= k)]]
    weight <- h - floor(h)
    (1 - weight) * at(floor(h)) + weight * at(ceiling(h))
  }
  q1 <- other_quantile(.25)
  q3 <- other_quantile(.75)
  lower <- pmax(other_quantile(0), q1 - s$central * (q3 - q1))
  upper <- pmin(other_quantile(1), q3 + s$central * (q3 - q1))
  remaining <- seq_along(i)
  for (factor in sort(s$factors)) {
    for (op in c("/", "*")) {
      if (!length(remaining)) return()
      value <- x[i[remaining]]
      shifted <- if (op == "/") value / factor else value * factor
      hit <- which(shifted >= lower[remaining] & shifted <= upper[remaining])
      if (!length(hit)) next
      j <- remaining[hit]
      emit("scale", i[j],
           sprintf("%s Other values' central interval [%s, %s] (%s x IQR, clipped to range). %s %s gives %s.",
                   fences, number_text(lower[j]), number_text(upper[j]), number_text(s$central),
                   op, number_text(factor), number_text(shifted[hit])),
           "Scale heuristic only. A decimal shift falls inside the reference interval. Check units at source.")
      remaining <- remaining[-hit]
    }
  }
}

check_numeric <- function(x, methods, s, emit, skip) {
  if (length(x) < s$min_n) {
    return(skip(methods, sprintf("Needs %d finite values (found %d)", s$min_n, length(x))))
  }
  sample_note <- sprintf("n %d (minimum %d).", length(x), s$min_n)
  if ("sentinel" %in% methods) check_sentinels(x, s, emit, skip)
  if ("z" %in% methods) {
    center <- median(x)
    raw_mad <- mad(x, center = center, constant = 1)
    if (raw_mad == 0) {
      skip("z", "Raw MAD is zero")
    } else {
      z <- .67448975 * (x - center) / raw_mad
      i <- which(abs(z) > s$z_limit)
      if (length(i)) {
        emit("z", i, sprintf("%s Median %s, raw MAD %s, modified Z %s, absolute threshold %s.",
                             sample_note, number_text(center), number_text(raw_mad), number_text(z[i]), number_text(s$z_limit)),
             "Absolute modified Z exceeds the threshold.")
      }
    }
  }
  uses_iqr <- intersect(methods, c("iqr", "scale"))
  if (!length(uses_iqr)) return()
  q <- quantile(x, c(.25, .75), names = FALSE)
  spread <- diff(q)
  if (spread == 0) return(skip(uses_iqr, "IQR is zero"))
  lower <- q[1] - s$multiplier * spread
  upper <- q[2] + s$multiplier * spread
  i <- which(x < lower | x > upper)
  if (!length(i)) return()
  fences <- sprintf("%s Q1 %s, Q3 %s, IQR %s, multiplier %s, fences [%s, %s].",
                    sample_note, number_text(q[1]), number_text(q[2]), number_text(spread),
                    number_text(s$multiplier), number_text(lower), number_text(upper))
  if ("iqr" %in% methods) {
    emit("iqr", i, fences, ifelse(x[i] < lower, "Below the lower IQR fence.", "Above the upper IQR fence."))
  }
  if ("scale" %in% methods) check_scale(x, i, fences, s, emit)
}

check_patterns <- function(x, emit) {
  # Compare distinct strings, retaining exact originals. Restrict separator
  # comparisons to short letter prefixes followed by digits.
  strings <- unique(x)
  codes <- match(x, strings)
  counts <- tabulate(codes)
  trimmed <- trimws(strings)
  spaced <- strings != trimmed
  i <- which(spaced[codes])
  if (length(i)) {
    emit("pattern", i, sprintf("Outer whitespace in %d / %d values. Trimmed length %d vs original %d.",
                               length(i), length(x), nchar(trimmed[codes[i]]), nchar(x[i])),
         "Leading or trailing whitespace. Check the source representation.")
  }
  clean <- tolower(trimmed)
  key <- sub("^0+([0-9]+)$", "\\1", clean)
  key <- sub("^([a-z]{1,6})[- _]([0-9]+)$", "\\1\\2", key)
  group <- match(key, unique(key))
  if (!anyDuplicated(group)) return()
  # Compare with a most frequent spelling, preferring an unspaced one.
  ord <- order(-counts, spaced)
  best <- ord[match(group, group[ord])]
  variants <- tabulate(group)[group]
  # In a tie, show both spellings. Whitespace alone is already covered above.
  different <- trimmed != trimmed[best]
  tied <- different & counts == counts[best]
  peer <- best
  peer[best[tied]] <- which(tied)
  i <- which((trimmed != trimmed[peer])[codes])
  if (!length(i)) return()
  a <- codes[i]
  b <- peer[a]
  kind <- ifelse(clean[a] == clean[b], "Case", ifelse(grepl("^[0-9]+$", clean[a]), "Zero padding", "Separator"))
  emit("pattern", i,
       sprintf("%d comparison variants. Exact spelling %d / %d, compared with %s (%d / %d).",
               variants[a], counts[a], length(x), encodeString(strings[b], quote = '"'), counts[b], length(x)),
       paste0(kind, " differs between similar strings. They may have distinct meanings."))
}
