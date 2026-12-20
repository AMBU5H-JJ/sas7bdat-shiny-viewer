# =============================================================================
# Program : app.R
# Author  : AMBU5H-JJ
# Date    : 2026-12-15
# Inputs  : A .sas7bdat file (required) and its .sas7bcat format catalog
#           (optional), both dragged into the app by the user
# Outputs : None. Read-only review: the original files are never modified and
#           there is no export. (fileInput() stores a temporary copy of each
#           upload in the R session's temp folder; this is Shiny's normal upload
#           mechanism, and R removes the copies when the session ends.)
# Purpose : Let PIs and collaborators browse and check cleaned SAS datasets:
#           variable labels, value-label mapping, filtered data preview, and a
#           codebook. Optional checks suggest questions for source verification.
# =============================================================================


## 1. Packages and global options ---------------------------------------------
library(shiny)
library(DT)
library(haven)
library(dplyr)
library(tibble)

# Shiny's default upload limit is 5 MB; clinical datasets often exceed it
options(shiny.maxRequestSize = 500 * 1024^2)


## 2. Helper functions ---------------------------------------------------------

# Variable label. Returns NA when the column has no label, so each caller decides
# the fallback (preview headers fall back to the variable name; the codebook
# leaves it blank)
get_var_label <- function(x) {
  var_label <- attr(x, "label", exact = TRUE)
  if (is.null(var_label) || !nzchar(trimws(var_label))) return(NA_character_)
  as.character(var_label)
}

# SAS format name. A custom format name with no value labels usually means the
# format catalog was not loaded or does not match the dataset
get_sas_format <- function(x) {
  sas_format <- attr(x, "format.sas", exact = TRUE)
  if (is.null(sas_format)) "" else as.character(sas_format)
}

# Missing-value rule: SAS stores missing character values as blanks, which haven
# reads as "" rather than NA, so both count as missing. SAS special missing
# values (.A-.Z) are NA under is.na() after import, so they are counted too
is_missing_value <- function(x) {
  if (is.character(x)) is.na(x) | trimws(x) == "" else is.na(x)
}

# R class. Labelled columns also show their storage type, as a reminder that the
# values are codes, not continuous measurements
describe_type <- function(x) {
  if (is.labelled(x)) return(paste0("haven_labelled <", typeof(x), ">"))
  class(x)[1]
}

# Value summary. Order matters: labelled columns are stored as numbers, so the
# value-label check must come first; otherwise 1=Male; 2=Female would be shown
# as the numeric range "1 ~ 2"
summarise_values <- function(x, max_show = 8) {
  if (is.labelled(x)) {
    value_labels <- attr(x, "labels", exact = TRUE)
    label_pairs <- paste0(unname(value_labels), "=", names(value_labels))
    more_note <- if (length(label_pairs) > max_show) sprintf("; ... (%d in total)", length(label_pairs)) else ""
    return(paste0(paste(head(label_pairs, max_show), collapse = "; "), more_note))
  }

  if (length(x) == 0) return("")  # zero-row dataset: nothing to summarise

  non_missing <- x[!is_missing_value(x)]
  if (length(non_missing) == 0) return("All missing")

  if (is.numeric(x) || inherits(x, c("Date", "POSIXt", "hms"))) {
    value_range <- range(non_missing)
    return(paste0(format(value_range[1]), " ~ ", format(value_range[2])))
  }

  sample_values <- head(unique(non_missing), 5)
  paste0("e.g. ", paste(sample_values, collapse = ", "))
}

# Codebook: one row per column, always built from the data as read in
build_codebook <- function(df) {
  n_rows <- nrow(df)
  n_missing <- vapply(df, function(x) sum(is_missing_value(x)), integer(1))

  # Zero-row dataset: the denominator is 0, so leave the percentage blank
  # instead of failing or showing NaN
  pct_missing <- if (n_rows > 0) round(100 * n_missing / n_rows, 1) else rep(NA_real_, length(df))

  # Same missing rule as above: drop NA and blanks before counting distinct values
  n_unique <- vapply(df, function(x) {
    n_distinct(zap_labels(x)[!is_missing_value(x)])
  }, integer(1))

  var_labels <- vapply(df, get_var_label, character(1))

  tibble(
    col_index   = seq_along(df),
    var_name    = names(df),
    var_label   = ifelse(is.na(var_labels), "", var_labels),  # no fallback here, so unlabelled variables stand out
    sas_format  = vapply(df, get_sas_format, character(1)),
    r_class     = vapply(df, describe_type, character(1)),
    n_missing   = n_missing,
    pct_missing = pct_missing,
    n_unique    = n_unique,
    value_note  = vapply(df, summarise_values, character(1))
  )
}

# Preview headers: both label modes show "Label [var_name]", or just var_name
# when there is no label; raw mode shows var_name only
build_header_names <- function(df_raw, col_names, display_mode) {
  if (display_mode == "raw") return(col_names)
  var_labels <- vapply(df_raw[col_names], get_var_label, character(1))
  ifelse(is.na(var_labels), col_names, paste0(var_labels, " [", col_names, "]"))
}

format_count <- function(n) format(n, big.mark = ",", scientific = FALSE)


source("queries/inference.R", local = TRUE)
source("queries/detection.R", local = TRUE)
source("queries/engine.R", local = TRUE)
source("queries/ui.R", local = TRUE)


## 3. User interface -----------------------------------------------------------
ui <- fluidPage(
  # The empty state and read errors are shown through validate(); grey text
  # instead of Shiny's default red so they do not look like a crash
  tags$style(".shiny-output-error-validation { color: #555; font-size: 1.05em; }"),

  tags$head(tags$link(rel = "stylesheet", href = "queries.css"),
            tags$script(src = "queries.js")),
  titlePanel("SAS Dataset Viewer (read-only)"),

  sidebarLayout(
    sidebarPanel(
      width = 3,
      fileInput("data_file", "Dataset (.sas7bdat)",
                accept = ".sas7bdat", buttonLabel = "Browse",
                placeholder = "or drag the file here"),
      fileInput("catalog_file", "Format catalog (.sas7bcat, optional)",
                accept = ".sas7bcat", buttonLabel = "Browse",
                placeholder = "needed to show value labels"),

      radioButtons("display_mode", "Display",
                   choices = c("Codes with labels, e.g. [1] Male" = "both",
                               "Labels and mapped values" = "default",
                               "Raw codes and variable names" = "raw"),
                   selected = "both"),

      selectizeInput("show_cols", "Columns to show (leave empty for all)",
                     choices = NULL, multiple = TRUE,
                     options = list(placeholder = "Search by name or label")),

      # Native dropdown on purpose: selectize treats an option whose value is ""
      # as a placeholder, so switching back to "Auto" would be unreliable
      selectInput("encoding", "Text encoding (change only if labels look garbled)",
                  choices = c("Auto (as declared in file)" = "", "UTF-8" = "UTF-8",
                              "GB18030" = "GB18030", "Latin1" = "latin1"),
                  selected = "", selectize = FALSE),

      helpText("Read-only: original files are not modified and nothing is exported.")
    ),

    mainPanel(
      width = 9,
      textOutput("file_info"),
      br(),
      tabsetPanel(id = "tabs",
        tabPanel("Data preview",
                 br(),
                 textOutput("row_count"),
                 checkboxInput("dq_highlight", "Highlight Potential Issues"),
                 conditionalPanel("input.dq_highlight", textOutput("dq_preview_status")),
                 DTOutput("preview_table")),
        tabPanel("Codebook",
                 br(),
                 DTOutput("codebook_table")),
        query_tab()
      )
    )
  )
)


## 4. Server -------------------------------------------------------------------
server <- function(input, output, session) {

  ## 4.1 Read the data ---------------------------------------------------------
  # Try with the format catalog first. haven cannot read every .sas7bcat, so on
  # failure fall back to the dataset alone: the PI can still see the codes
  # instead of the whole app stopping on an error
  loaded <- reactive({
    req(input$data_file)
    data_path     <- input$data_file$datapath
    catalog_path  <- if (is.null(input$catalog_file)) NULL else input$catalog_file$datapath
    file_encoding <- if (identical(input$encoding, "")) NULL else input$encoding  # NULL = read_sas() default (auto)

    df <- tryCatch(
      read_sas(data_path, catalog_file = catalog_path,
               encoding = file_encoding),
      error = function(e) e
    )

    catalog_status <- if (is.null(catalog_path)) "none" else "loaded"

    if (inherits(df, "error") && !is.null(catalog_path)) {
      showNotification(paste0("Could not read the format catalog; reading the dataset only. ",
                              conditionMessage(df)),
                       type = "warning", duration = 10)
      catalog_status <- "failed"
      df <- tryCatch(read_sas(data_path, encoding = file_encoding),
                     error = function(e) e)
    }

    if (inherits(df, "error")) {
      validate(need(FALSE, paste0("Could not read the file: ", conditionMessage(df),
                                  ". Check that it is a complete .sas7bdat file, ",
                                  "or try a different text encoding.")))
    }

    list(data = df, catalog_status = catalog_status)
  })

  raw_data <- reactive(loaded()$data)

  ## 4.2 Refresh the column picker for each new file; choices include labels so
  ##     users can search by label as well as by name ---------------------------
  observeEvent(raw_data(), {
    df <- raw_data()
    var_labels <- vapply(df, get_var_label, character(1))
    choice_text <- ifelse(is.na(var_labels), names(df), paste0(names(df), " (", var_labels, ")"))
    updateSelectizeInput(session, "show_cols",
                         choices = setNames(names(df), choice_text),
                         selected = character(0), server = TRUE)
  })

  ## 4.3 Apply the display mode (preview only; the codebook always uses raw_data())
  display_data <- reactive({
    df <- raw_data()

    if (input$display_mode == "raw") {
      # Without value labels these are plain numeric columns, so DT's column
      # filter offers a numeric range slider
      df <- zap_labels(df)
    } else {
      # "both" shows [1] Male. "default" shows the label where one exists and keeps
      # undefined codes as they are. "labels" is not used because it turns
      # undefined codes into NA, which would hide data problems
      df <- mutate(df, across(where(is.labelled), ~ as_factor(.x, levels = input$display_mode)))
    }

    # SAS TIME values are read as hms, which DT's column filter does not support;
    # show them as text
    mutate(df, across(where(~ inherits(.x, "hms")), as.character))
  })

  preview_data <- reactive({
    df <- display_data()
    # Right after a new upload the picker may still hold column names from the
    # previous file; intersect to avoid an error
    chosen_cols <- intersect(input$show_cols, names(df))
    if (length(chosen_cols) > 0) df <- select(df, all_of(chosen_cols))
    df
  })

  query_server(input, output, session, raw_data, preview_data)

  ## 4.4 Status line -----------------------------------------------------------
  output$file_info <- renderText({
    validate(need(input$data_file, "Drag a .sas7bdat file into the box on the left to start."))
    df <- raw_data()
    n_mapped <- sum(vapply(df, is.labelled, logical(1)))

    # Report how many columns actually received value labels, not just whether a
    # catalog was uploaded: a mismatched catalog usually loads without error but
    # maps nothing
    catalog_note <- switch(
      loaded()$catalog_status,
      none   = "No .sas7bcat format catalog loaded; showing raw codes only.",
      failed = "The format catalog could not be read; showing raw codes only.",
      loaded = sprintf("Format catalog %s loaded; value labels applied to %d column(s).%s",
                       input$catalog_file$name, n_mapped,
                       if (n_mapped == 0) " Please check that the catalog matches this dataset." else "")
    )

    sprintf("%s: %s rows x %s columns. %s",
            input$data_file$name, format_count(nrow(df)), format_count(ncol(df)), catalog_note)
  })

  ## 4.5 Data preview ----------------------------------------------------------
  output$row_count <- renderText({
    df <- preview_data()
    # Before the table first renders, DT has not sent back its filtered rows
    # (NULL); show the total so the count does not flash "0 rows"
    rows_after_filter <- input$preview_table_rows_all
    n_shown <- if (is.null(rows_after_filter)) nrow(df) else length(rows_after_filter)
    sprintf("Showing %s of %s rows", format_count(n_shown), format_count(nrow(df)))
  })

  output$preview_table <- renderDT({
    df <- preview_data()
    datatable(
      df,
      callback = JS(sprintf("window.bindQueryPreview(table, [%s]);",
                            paste(match(names(df), names(raw_data())), collapse = ","))),
      colnames  = unname(build_header_names(raw_data(), names(df), input$display_mode)),
      rownames  = FALSE,
      filter    = "top",   # dropdowns for categorical columns, range sliders for numbers/dates, text search for characters
      selection = "none",
      options   = list(pageLength = 25, lengthMenu = c(10, 25, 100),
                       scrollX = TRUE, searchHighlight = TRUE)
    )
  }, server = TRUE)        # server-side paging: the browser receives one page at a time, so large files stay responsive

  ## 4.6 Codebook --------------------------------------------------------------
  output$codebook_table <- renderDT({
    datatable(
      build_codebook(raw_data()),
      colnames  = c("#", "Variable", "Label", "SAS Format", "R Class",
                    "Missing (n)", "Missing (%)", "Unique Values", "Sample / Levels"),
      rownames  = FALSE,
      filter    = "top",
      selection = "none",
      caption   = paste("Missing includes NA (including SAS special missing values .A-.Z)",
                        "and blank character values. Unique values exclude missing."),
      options   = list(pageLength = 50, scrollX = TRUE)
    )
  }, server = TRUE)
}


shinyApp(ui, server)
