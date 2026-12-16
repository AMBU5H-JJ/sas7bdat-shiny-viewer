# Run from the repository root. No additional R packages or research data.
suppressPackageStartupMessages(source("app.R"))
check <- function(x, methods, settings = query_defaults) {
  run_queries(data.frame(x = x), list(list(methods = methods)), settings)
}
clean <- data.frame(ID = 1:100, BMI = rep(seq(20, 29.5, .5), 5), sex = rep(c("M", "F"), 50))
stopifnot(nrow(run_queries(clean)$cells) == 0, nrow(run_queries(clean[0, ])$cells) == 0)
stopifnot(infer_variable(clean$ID, "ID")$type == "Identifier",
          infer_variable(100:1, "subject_id")$type == "Identifier",
          infer_variable(seq(.1, 10, .1), "measurement")$type == "Continuous numeric",
          infer_variable(rep(1:50, 3), "visits")$type == "Discrete numeric",
          infer_variable(c(NA_real_, NaN, Inf), "x")$type == "Unknown",
          infer_variable(as.Date("2020-01-01"), "x")$type == "Date / Datetime",
          infer_variable(as.POSIXct("2020-01-01", tz = "UTC"), "x")$type == "Date / Datetime",
          infer_variable(structure(1:30, format.sas = "DATETIME20."), "x")$type == "Date / Datetime")
codes <- haven::labelled(c(rep(0, 9500), rep(1, 499), 2, NA), c(No = 0, Yes = 1), label = "Response")
partial <- haven::labelled(c(seq(20, 29, .1), -999), c(Unknown = -999))
stopifnot(infer_variable(partial, "x")$type == "Continuous numeric",
          infer_variable(50:100, "age")$type == "Continuous numeric")
df <- data.frame(status = codes)
before <- df
r <- run_queries(df)
stopifnot(identical(df, before), infer_variable(codes, "status")$type == "Categorical",
          identical(r$cells$row, 10000L), grepl("1 / 10000", r$cells$evidence),
          grepl("99.99%", r$cells$evidence), query_table(df, r$cells)$value == "2",
          query_table(df, r$cells)$label == "Response",
          as.character(as_factor(codes, levels = "both")[10000]) == "2")
legit <- c(rep("A", 30), "B", "", "  ", NA)
stopifnot(identical(check(legit, "rare")$cells$row, 31L),
          nrow(check(legit, "rare", modifyList(query_defaults, list(rare_count = 0)))$cells) == 0,
          nrow(check(c(rep("A", 27), "B"), "rare")$skipped) == 1)

x <- c(NA, Inf, -Inf, 18.5, 23.1, 25.6, 21.3, 26.5, 265, 22.4)
r <- run_queries(data.frame(BMI = x))
stopifnot(identical(r$cells$row, 9L), r$reasons == 3, grepl("26.5", r$cells$evidence),
          grepl("raw MAD 2.5", r$cells$evidence), grepl("65.26362821", r$cells$evidence),
          !nrow(check(x, "scale", modifyList(query_defaults, list(factors = 100)))$cells))
# Strict fences and optional 1.5 multiplier. Q1 = 1, Q3 = 3.
stopifnot(!nrow(check(c(0, 1, 2, 3, 9), "iqr")$cells),
          check(c(0, 1, 2, 3, 9), "iqr", modifyList(query_defaults, list(multiplier = 1.5)))$cells$row == 5)
for (values in list(rep(1, 30), rep(NA_real_, 10), c(1, 2, 90), c(rep(4, 30), 50))) {
  r <- check(values, c("iqr", "z", "scale"))
  stopifnot(nrow(r$cells) == 0, nrow(r$skipped) == 3, r$checked == 0)
}
skewed <- exp(seq(-2, 6, length.out = 1000))
stopifnot(identical(check(skewed, "iqr")$cells$row, which(skewed > quantile(skewed, .75) + 3 * IQR(skewed))))
stopifnot(check(c(rep(0:1, 50), -999), "sentinel")$cells$row == 101,
          !nrow(check(50:100, "sentinel")$cells),
          !nrow(check(c(rep(0:1, 50), rep(-9, 10)), "sentinel")$cells),
          check(c(rep(0:1, 50), 888), "sentinel", modifyList(query_defaults, list(candidates = 888)))$cells$row == 101)
strings <- c("Male", "Male", "male", "MALE", " yes ", "001", "1", "AB-12", "AB12", "a-b", "ab")
r <- check(strings, "pattern")
stopifnot(identical(r$cells$row, 3:9), original_values(data.frame(x = strings), r$cells)[3] == '" yes "')
stopifnot(valid_settings(query_defaults), !valid_settings(modifyList(query_defaults, list(factors = 1))),
          !valid_settings(modifyList(query_defaults, list(z_limit = NA_real_))))
cat("Synthetic checks passed\n")
