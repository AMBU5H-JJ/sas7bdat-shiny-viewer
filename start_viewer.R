# Shared entry point for both double-click launchers. Use base R until all
# packages have loaded so a missing Shiny installation gets the same guidance.
cat("Checking viewer requirements with", R.version.string, "\n")

# Check key functions as well as package availability. For example, a package
# can be installed but too old for across(), or have a missing dependency.
required <- list(
  shiny = c("runApp", "reactiveVal"),
  DT = c("DTOutput", "renderDT", "dataTableProxy", "selectRows"),
  haven = c("read_sas", "zap_labels", "as_factor", "is.labelled"),
  dplyr = c("across", "all_of"),
  tibble = "tibble"
)
available <- vapply(names(required), function(pkg) {
  requireNamespace(pkg, quietly = TRUE) &&
    all(required[[pkg]] %in% getNamespaceExports(pkg))
}, logical(1))

if (!all(available)) {
  needed <- names(required)[!available]
  cat("\nThe viewer needs these missing or incompatible R packages:\n  ",
      paste(needed, collapse = ", "), "\n\n",
      "Open the R version shown above in R or RStudio. Run this command:\n\n",
      'install.packages(c("', paste(needed, collapse = '", "'), '"))\n\n',
      "After installation, restart the viewer. If installation fails, check\n",
      "whether R needs updating at https://cran.r-project.org/\n", sep = "")
  quit(save = "no", status = 1L)
}

cat("Requirements met. Starting the viewer...\n")
args <- commandArgs(trailingOnly = TRUE)
shiny::runApp(if (length(args)) args[[1L]] else ".", launch.browser = TRUE)
