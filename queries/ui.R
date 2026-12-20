query_inputs <- c(min_n = "Minimum numeric sample", multiplier = "Extreme IQR multiplier (e.g. 1.5)",
                  z_limit = "Absolute modified Z limit", rare_n = "Minimum rare category sample",
                  rare_count = "Rare count at most", rare_pct = "Rare percentage at most",
                  gap = "Sentinel gap multiplier", central = "Scale reference IQR multiplier")

query_tab <- function() {
  tabPanel("Data Queries",
    br(),
    p("Flags suggest questions for source verification. They do not establish errors."),
    tags$details(class = "dq-settings",
      tags$summary("Detection settings"),
      checkboxInput("dq_check_duplicates", "Check for exact duplicate rows across all original columns",
                    value = TRUE, width = "100%"),
      helpText("Hidden columns and variables excluded below still count for whole-row matching."),
      p("Changing a type restores its recommended checks. Select individual methods or exclude a variable below."),
      DTOutput("dq_plan"),
      checkboxGroupInput("dq_enabled", "Enabled methods across all variables",
                         choices = setNames(names(query_methods), query_methods),
                         selected = names(query_methods), inline = TRUE),
      tags$details(
        tags$summary("Advanced thresholds"),
        helpText("Provisional settings. Sentinel checks share the rare count and percentage limits. Scale checks use the extreme IQR multiplier."),
        div(class = "dq-grid", lapply(names(query_inputs), function(key) {
          numericInput(paste0("dq_", key), query_inputs[[key]], query_defaults[[key]],
                       min = 0, step = if (key %in% c("min_n", "rare_n", "rare_count")) 1 else "any")
        })),
        textInput("dq_candidates", "Candidate sentinel codes", paste(query_defaults$candidates, collapse = ", "), width = "100%"),
        textInput("dq_factors", "Scale factors", paste(query_defaults$factors, collapse = ", "))
      ),
      actionButton("dq_reset", "Reset to Defaults")
    ),
    actionButton("dq_run", "Run Checks", class = "btn-primary"),
    textOutput("dq_status", inline = TRUE),
    uiOutput("dq_summary"),
    conditionalPanel("output.dq_has_duplicates",
      h4("Exact duplicate rows"),
      helpText("All original values match within each group. Each occurrence is listed, including the first. Select a row to locate it in Data preview."),
      DTOutput("dq_duplicates")
    ),
    conditionalPanel("output.dq_has_hits",
      div(class = "dq-grid",
          selectInput("dq_variable", "Variable", choices = c("All variables" = "0"), selectize = FALSE),
          selectInput("dq_method", "Detection method", choices = c("All methods" = "all", setNames(names(query_methods), query_methods)), selectize = FALSE)),
      helpText("Select a row to locate its cell in Data preview. All reasons for that cell are shown together."),
      DTOutput("dq_table")
    ),
    conditionalPanel("output.dq_has_skips",
      tags$details(tags$summary("Checks that could not run"), DTOutput("dq_skips"))
    )
  )
}

# Only the last two columns contain markup. They use fixed application strings
# and numeric indices. All dataset text is escaped by DT.
plan_table <- function(df, profile) {
  rows <- lapply(seq_along(df), function(j) {
    p <- profile[[j]]
    select <- tags$select(class = "dq-type", 'aria-label' = "Variable type",
      lapply(query_types, function(type) {
        tags$option(selected = if (type == p$type) "selected",
                    'data-methods' = paste(recommend_methods(type, df[[j]]), collapse = " "), type)
      }))
    controls <- tags$div(class = "dq-methods", 'data-column' = j,
      lapply(c(names(query_methods), "exclude"), function(key) {
        tags$label(tags$input(type = "checkbox", value = key, checked = if (key %in% p$methods) "checked"),
                   if (key == "exclude") "Exclude" else query_methods[[key]])
      }))
    data.frame(variable = names(df)[j], inferred = p$type, evidence = p$why,
               recommended = paste(query_methods[p$methods], collapse = ", "),
               type = as.character(select), checks = as.character(controls))
  })
  datatable(do.call(rbind, rows), rownames = FALSE, selection = "none", escape = 1:4,
            colnames = c("Variable", "Inferred type", "Why", "Recommended", "Active type", "Checks"),
            options = list(pageLength = 5, lengthMenu = c(5, 10, 25), scrollX = TRUE,
                           columnDefs = list(list(targets = c(4, 5), orderable = FALSE, searchable = FALSE))))
}

read_settings <- function(input) {
  s <- lapply(setNames(names(query_inputs), names(query_inputs)), function(k) input[[paste0("dq_", k)]])
  for (key in c("candidates", "factors")) {
    parts <- strsplit(trimws(input[[paste0("dq_", key)]]), "[,[:space:]]+")[[1]]
    s[[key]] <- unique(suppressWarnings(as.numeric(parts)))
  }
  s
}

valid_settings <- function(s) {
  counts <- unlist(s[c("min_n", "rare_n", "rare_count")])
  all(lengths(s) > 0) && all(is.finite(unlist(s))) &&
    all(counts == floor(counts)) && all(counts <= .Machine$integer.max) &&
    s$min_n >= 3 && s$rare_n >= 2 && s$rare_count >= 0 &&
    s$rare_pct >= 0 && s$rare_pct <= 100 &&
    all(unlist(s[c("multiplier", "z_limit", "gap", "central")]) > 0) && all(s$factors > 1)
}

query_server <- function(input, output, session, raw_data, preview_data) {
  result <- reactiveVal(NULL)
  overrides <- reactiveVal(list())
  profile <- reactive(profile_variables(raw_data()))
  configuration <- reactive(list(settings = read_settings(input), enabled = input$dq_enabled,
                                 duplicates = isTRUE(input$dq_check_duplicates), overrides = overrides()))
  stale <- reactive(!is.null(result()) && !identical(result()$config, configuration()))

  observeEvent(list(input$data_file, input$catalog_file, input$encoding), {
    result(NULL)
    overrides(list())
    session$sendCustomMessage("dqClear", TRUE)
  }, priority = 100)

  output$dq_plan <- renderDT({
    input$dq_reset
    plan_table(raw_data(), profile())
  }, server = FALSE)

  observeEvent(input$dq_edit, {
    edit <- input$dq_edit
    j <- as.integer(edit$column)
    req(j %in% seq_along(raw_data()), edit$type %in% query_types)
    changes <- overrides()
    changes[[as.character(j)]] <- list(type = edit$type, exclude = isTRUE(edit$exclude),
                                       methods = intersect(names(query_methods), unlist(edit$methods)))
    overrides(changes)
  })

  observeEvent(input$dq_reset, {
    overrides(list())
    for (key in names(query_inputs)) updateNumericInput(session, paste0("dq_", key), value = query_defaults[[key]])
    for (key in c("candidates", "factors")) {
      updateTextInput(session, paste0("dq_", key), value = paste(query_defaults[[key]], collapse = ", "))
    }
    updateCheckboxInput(session, "dq_check_duplicates", value = TRUE)
    updateCheckboxGroupInput(session, "dq_enabled", selected = names(query_methods))
  })

  observeEvent(input$dq_run, {
    df <- raw_data()
    config <- configuration()
    if (!valid_settings(config$settings)) {
      showNotification(paste("Use finite numbers, positive multipliers and Z limit, whole sample minima (numeric >= 3, rare >= 2),",
                             "a nonnegative whole count, 0–100 percent, numeric candidates and scale factors > 1."),
                       type = "error", duration = 12)
      return()
    }
    findings <- withProgress(message = "Checking variables", value = 0, {
      plan <- profile()
      for (key in names(config$overrides)) plan[[as.integer(key)]] <- config$overrides[[key]]
      run_queries(df, plan, config$settings, config$enabled,
                  function(j, n) if (j == n || j %% max(1, floor(n / 100)) == 0)
                    setProgress((j - 1) / n, detail = sprintf("%d of %d", j, n)),
                  check_duplicates = config$duplicates)
    })
    findings$config <- config
    result(findings)
    cols <- sort(unique(findings$cells$column))
    updateSelectInput(session, "dq_variable", choices = c("All variables" = "0", setNames(cols, names(df)[cols])), selected = "0")
    updateSelectInput(session, "dq_method", selected = "all")
    session$sendCustomMessage("dqClear", FALSE)
  })

  output$dq_status <- renderText({
    if (is.null(input$data_file)) "Load a dataset to run checks."
    else if (is.null(result())) "No checks run for this dataset."
    else if (stale()) "Settings changed. Run Checks again to refresh these results."
    else if (NROW(result()$duplicates)) "Checks complete. Exact duplicate rows found."
    else if (!result()$checked && !is.null(result()$duplicates)) "No duplicate rows. No variable checks ran."
    else if (!result()$checked) "No variables checked. Review settings and skipped checks."
    else if (!nrow(result()$cells)) "Checks complete. No cells flagged."
    else "Checks complete."
  })
  output$dq_preview_status <- renderText({
    if (is.null(result())) "Run Checks in Data Queries to see flags."
    else if (stale()) "Showing previous results. Rerun checks in Data Queries."
    else if (NROW(result()$duplicates)) "The double-page icon marks exact duplicate rows."
    else if (!result()$checked) "No variables checked."
    else if (!nrow(result()$cells)) "No cells flagged."
  })

  output$dq_summary <- renderUI({
    r <- req(result())
    df <- raw_data()
    copies <- r$duplicates
    counts <- c("Observations" = nrow(df), "Variables" = ncol(df), "Variables checked" = r$checked,
                "Variables flagged" = length(unique(r$cells$column)),
                "Observations flagged" = length(union(r$cells$row, copies$row)), "Cells flagged" = nrow(r$cells),
                "Reasons" = r$reasons + NROW(copies))
    if (!is.null(copies)) {
      counts <- c(counts, "Duplicate groups" = length(unique(copies$group)),
                  "Rows in duplicate groups" = nrow(copies))
    }
    div(class = "dq-counts", lapply(names(counts), function(k) div(strong(format_count(counts[k])), k)))
  })
  output$dq_has_hits <- reactive(!is.null(result()) && nrow(result()$cells) > 0)
  output$dq_has_duplicates <- reactive(NROW(result()$duplicates) > 0)
  output$dq_has_skips <- reactive(!is.null(result()$skipped))
  for (key in c("dq_has_hits", "dq_has_duplicates", "dq_has_skips")) outputOptions(output, key, suspendWhenHidden = FALSE)
  output$dq_skips <- renderDT({
    datatable(req(result()$skipped), rownames = FALSE, selection = "none",
              colnames = c("Variable", "Method", "Explanation"))
  })

  output$dq_duplicates <- renderDT({
    datatable(req(result()$duplicates), rownames = FALSE, selection = "single",
              colnames = c("Group", "Original row", "Rows in group", "Another matching row"),
              options = list(pageLength = 5, lengthMenu = c(5, 10, 25), scrollX = TRUE))
  }, server = TRUE)

  filtered_cells <- reactive({
    cells <- req(result())$cells
    if (req(input$dq_variable) != "0") cells <- cells[cells$column == as.integer(input$dq_variable), ]
    if (req(input$dq_method) != "all") cells <- cells[grepl(query_methods[[input$dq_method]], cells$method, fixed = TRUE), ]
    cells
  })

  output$dq_table <- renderDT({
    datatable(query_table(raw_data(), filtered_cells()), rownames = FALSE, selection = "single",
              colnames = c("Original Row Number", "Variable Name", "Variable Label", "Original Value",
                           "Detection Method", "Statistical Evidence", "Reason for Review"),
              options = list(scrollX = TRUE, pageLength = 10))
  }, server = TRUE)

  jump_to_preview <- function(row, column = 0L) {
    updateTabsetPanel(session, "tabs", "Data preview")
    session$sendCustomMessage("dqJump", list(row = row, column = column))
  }

  observeEvent(input$dq_duplicates_rows_selected, {
    i <- input$dq_duplicates_rows_selected
    copies <- req(result()$duplicates)
    req(length(i) == 1, i %in% seq_len(nrow(copies)))
    jump_to_preview(copies$row[i])
    selectRows(dataTableProxy("dq_duplicates"), NULL)
  })

  observeEvent(input$dq_table_rows_selected, {
    i <- input$dq_table_rows_selected
    cells <- filtered_cells()
    req(length(i) == 1, i %in% seq_len(nrow(cells)))
    j <- cells$column[i]
    row <- cells$row[i]
    name <- names(raw_data())[j]
    if (!name %in% names(preview_data())) {
      updateSelectizeInput(session, "show_cols", selected = c(input$show_cols, name))
    }
    jump_to_preview(row, j)
    selectRows(dataTableProxy("dq_table"), NULL)
  })

  # Send evidence for the visible page only. No HTML or modified table values.
  observe({
    r <- result()
    flags <- list()
    if (!is.null(r) && isTRUE(input$dq_highlight)) {
      rows <- input$preview_table_rows_current
      cols <- match(names(preview_data()), names(raw_data()))
      cells <- r$cells
      hits <- cells[cells$row %in% rows & cells$column %in% cols, ]
      values <- original_values(raw_data(), hits)
      flags <- lapply(seq_len(nrow(hits)), function(i) {
        list(row = hits$row[i], column = hits$column[i], name = names(raw_data())[hits$column[i]],
             value = values[i], method = hits$method[i], evidence = hits$evidence[i], reason = hits$reason[i])
      })
      if (NROW(r$duplicates)) {
        copies <- r$duplicates
        flags <- c(flags, lapply(which(copies$row %in% rows), function(i) {
          list(row = copies$row[i], column = 0L, name = "Exact duplicate row",
               method = sprintf("Group %d contains %d rows.", copies$group[i], copies$count[i]),
               evidence = sprintf("All %d original columns match row %d.", ncol(raw_data()), copies$peer[i]),
               reason = "Check whether repeated records are expected.")
        }))
      }
    }
    session$sendCustomMessage("dqFlags", flags)
  })
}
