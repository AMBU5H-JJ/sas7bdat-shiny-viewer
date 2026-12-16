# One record per flagged cell. Newlines align methods, evidence and reasons.
empty_cells <- function() {
  data.frame(row = integer(), column = integer(), method = character(),
             evidence = character(), reason = character())
}

group_findings <- function(records) {
  if (!length(records)) return(empty_cells())
  hits <- do.call(rbind, records)
  hits <- hits[order(hits$row), ]
  first <- !duplicated(hits$row)
  cells <- hits[first, , drop = FALSE]
  if (all(first)) return(cells)
  group <- cumsum(first)
  # Only combine rows with multiple reasons.
  multiple <- tabulate(group)[group] > 1
  for (field in c("method", "evidence", "reason")) {
    combined <- vapply(split(hits[[field]][multiple], group[multiple]),
                       paste, character(1), collapse = "\n")
    cells[[field]][as.integer(names(combined))] <- combined
  }
  cells
}

run_queries <- function(df, plan = profile_variables(df), settings = query_defaults,
                        enabled = names(query_methods), progress = function(...) NULL) {
  checked <- reasons <- 0L
  notes <- vector("list", ncol(df))
  findings <- vector("list", ncol(df))
  for (j in seq_along(df)) {
    progress(j, ncol(df))
    methods <- intersect(plan[[j]]$methods, enabled)
    if (isTRUE(plan[[j]]$exclude) || !length(methods)) next
    x <- query_values(df[[j]])
    rows <- usable_rows(x)
    x <- x[rows]
    records <- list()
    skipped <- character()
    skip <- function(method, why) {
      skipped[method] <<- why
    }
    emit <- function(method, i, evidence, reason) {
      records[[length(records) + 1L]] <<- data.frame(
        row = rows[i], column = j, method = unname(query_methods[method]),
        evidence = evidence, reason = reason
      )
      reasons <<- reasons + length(i)
    }
    if (!length(rows) || inherits(x, c("Date", "POSIXt", "difftime"))) {
      skip(methods, if (length(rows)) "Temporal data" else "No usable values")
    } else {
      if ("rare" %in% methods) check_rare(x, settings, emit, skip)
      if ("pattern" %in% methods) {
        if (is.character(x)) check_patterns(x, emit) else skip("pattern", "Requires text")
      }
      numeric_methods <- intersect(methods, c("iqr", "z", "scale", "sentinel"))
      if (length(numeric_methods)) {
        if (is.numeric(x)) check_numeric(x, numeric_methods, settings, emit, skip)
        else skip(numeric_methods, "Requires numeric data")
      }
    }
    if (length(skipped)) {
      notes[[j]] <- data.frame(variable = names(df)[j], method = unname(query_methods[names(skipped)]),
                               explanation = unname(skipped))
    }
    if (length(skipped) < length(methods)) checked <- checked + 1L
    findings[[j]] <- group_findings(records)
  }
  cells <- do.call(rbind, c(list(empty_cells()), findings))
  list(cells = cells, checked = checked, reasons = reasons, skipped = do.call(rbind, notes))
}

# Retrieve only flagged raw values. Quote character data to expose outer spaces.
original_values <- function(df, cells) {
  values <- character(nrow(cells))
  for (i in split(seq_len(nrow(cells)), cells$column)) {
    x <- query_values(df[[cells$column[i[1]]]])[cells$row[i]]
    values[i] <- if (is.character(x)) encodeString(x, quote = '"') else as.character(x)
  }
  values
}

query_table <- function(df, cells) {
  labels <- vapply(df, get_var_label, character(1))
  data.frame(row = cells$row, variable = names(df)[cells$column],
             label = unname(labels[cells$column]), value = original_values(df, cells),
             method = cells$method, evidence = cells$evidence, reason = cells$reason)
}
