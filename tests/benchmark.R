# Rscript tests/benchmark.R [rows]. Peak RSS includes R and loaded packages.
suppressPackageStartupMessages(source("app.R"))
args <- commandArgs(trailingOnly = TRUE)
n <- if (length(args)) as.integer(args[1]) else 100000L
set.seed(42)
df <- data.frame(ID = seq_len(n))
for (j in 1:30) df[[paste0("measurement", j)]] <- rnorm(n, 24, 3)
for (j in 1:10) df[[paste0("code", j)]] <- sample(0:4, n, replace = TRUE)
for (j in 1:9) df[[paste0("group", j)]] <- sample(LETTERS[1:4], n, replace = TRUE)
# Repeat 1% of the rows across all columns, keeping the last row for cell checks.
k <- n %/% 100L
df[n - seq_len(k), ] <- df[seq_len(k), ]
df$measurement1[n] <- 265
df$code1[n] <- -999
df$group1[n] <- "a"
profile_time <- system.time(profile <- profile_variables(df))
check_time <- system.time(result <- run_queries(df, profile))
cat(sprintf("%d x %d, profile %.3f s, checks %.3f s, %d cells, %d cell reasons\n",
            n, ncol(df), profile_time["elapsed"], check_time["elapsed"], nrow(result$cells), result$reasons))
stopifnot(nrow(result$duplicates) == 2L * k)
cat("Duplicate groups", length(unique(result$duplicates$group)),
    "rows in groups", nrow(result$duplicates), "\n")
cat("Input size", format(object.size(df), units = "auto"),
    "result size", format(object.size(result), units = "auto"), "\n")
if (file.exists("/proc/self/status")) cat(grep("^VmHWM", readLines("/proc/self/status"), value = TRUE), "\n")
