# All query calculations use the stored codes, including codes without labels.
query_values <- function(x) {
  if (is.factor(x)) return(as.character(x))
  if (inherits(x, "haven_labelled")) return(unclass(x))
  x
}

usable_rows <- function(x) {
  if (is.numeric(x)) which(is.finite(x)) else which(!is_missing_value(x))
}

query_types <- c("Continuous numeric", "Discrete numeric", "Categorical", "Binary",
                 "Identifier", "Date / Datetime", "Character", "Unknown")

query_methods <- c(iqr = "Extreme IQR", z = "Modified Z-score", rare = "Rare category",
                   sentinel = "Potential sentinel", scale = "Potential scale inconsistency",
                   pattern = "Character pattern")

infer_variable <- function(x, name) {
  fmt <- toupper(get_sas_format(x))
  label <- get_var_label(x)
  hint <- tolower(paste(name, if (is.na(label)) "" else label))
  labels <- length(attr(x, "labels", exact = TRUE))
  result <- function(type, why) list(type = type, why = why)

  if (inherits(x, c("Date", "POSIXt", "hms", "difftime")) ||
      grepl("^(DATE|DATETIME|TIME|YYMM|MMDDYY|DDMMYY|MONYY|E8601|B8601|JULIAN|WEEKDATE|WORDDATE)", fmt)) {
    return(result("Date / Datetime", "Temporal R class or SAS format"))
  }
  v <- query_values(x)
  v <- v[usable_rows(v)]
  n <- length(v)
  if (!n) return(result("Unknown", "No usable values"))
  values <- unique(v)
  k <- length(values)
  ratio <- k / n
  counts <- tabulate(match(v, values))
  evidence <- sprintf("%d distinct / %d usable, most common %.1f%%", k, n, 100 * max(counts) / n)
  if (grepl("(^|[^a-z0-9])(id|identifier|usubjid|subjid|mrn|subjectid|patientid|recordid|participantid|studyid)([^a-z0-9]|$)",
            trimws(hint)) && (ratio >= .5 || k > 2)) {
    return(result("Identifier", paste("Identifier name or label,", evidence)))
  }
  if (k == 2) return(result("Binary", paste("Two observed levels,", evidence)))
  low <- k <= max(10, min(50, sqrt(n))) && ratio <= .5
  # A few labelled missing codes can coexist with many measured values.
  mapped <- if (labels) sum(values %in% attr(x, "labels", exact = TRUE)) else 0L
  if (labels) evidence <- sprintf("%s, %d levels labelled", evidence, mapped)
  if (is.factor(x) || is.logical(x) || (labels && (low || mapped >= k / 2))) {
    return(result("Categorical", paste(if (labels) "Value labels present," else "Factor/logical,", evidence)))
  }
  if (is.character(v)) {
    if (ratio >= .8 && k >= 5 && all(grepl("^[A-Za-z]*0[0-9]+$", values))) {
      return(result("Identifier", paste("Distinct zero-padded codes,", evidence)))
    }
    return(result(if (low) "Categorical" else "Character", evidence))
  }
  if (!is.numeric(v)) return(result("Unknown", "Unsupported storage class"))
  integers <- mean(v == trunc(v))
  evidence <- sprintf("%s, %.1f%% integers", evidence, 100 * integers)
  measure <- grepl("(^|[^a-z])(age|bmi|weight|height|pressure|temperature|glucose)([^a-z]|$)", hint)
  if (!measure && integers == 1 && n >= 10 && ratio == 1 && all(diff(v) == 1)) {
    return(result("Identifier", paste("Unique consecutive sequence,", evidence)))
  }
  if (integers == 1 && low && !measure) return(result("Categorical", evidence))
  if (integers == 1 && !measure) return(result("Discrete numeric", evidence))
  result("Continuous numeric", paste(if (measure) "Measurement name or label," else "Fractional values,", evidence))
}

recommend_methods <- function(type, x) {
  methods <- switch(type,
    "Continuous numeric" = c("iqr", "z", "scale", "sentinel"),
    "Discrete numeric" = "sentinel",
    "Categorical" = "rare",
    "Binary" = "rare",
    character()
  )
  if (type %in% c("Categorical", "Binary") && is.numeric(x)) methods <- c(methods, "sentinel")
  if (type %in% c("Character", "Categorical", "Binary") && (is.character(x) || is.factor(x))) {
    methods <- c(methods, "pattern")
  }
  methods
}

profile_variables <- function(df) {
  lapply(seq_along(df), function(j) {
    p <- infer_variable(df[[j]], names(df)[j])
    p$methods <- recommend_methods(p$type, df[[j]])
    p
  })
}
