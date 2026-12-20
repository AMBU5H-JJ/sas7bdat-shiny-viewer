# SAS Dataset Viewer (read-only)

[中文版说明](README_CHN.md)

Drag a `.sas7bdat` file into the browser page to view its variable labels, value-label mapping, a filterable data preview, and a codebook.
The viewer is for read-only review: it never modifies the original files and has no export.
Uploaded files are held only in a temporary folder of the local R session and are removed when the session ends.

## 1. One-time setup (once per computer)

Extract the entire project and double-click the launcher for your system (see section 2). Keep `start_viewer.R`, `app.R`, `queries/` and `www/` together with the launchers.

- If R cannot start, the launcher shows the official [Windows](https://cran.r-project.org/bin/windows/base/) or [macOS](https://cran.r-project.org/bin/macosx/) download page. Install R and reopen the launcher.
- If a required package cannot load or lacks a key function, the launcher lists the affected packages and prints an installation command. Run it in the R console using the version shown by the launcher, then reopen the launcher.
- When checks pass, the viewer opens in your browser. The checks run locally without downloading or installing anything.

For manual setup, install R and run the following in R or RStudio.

```r
install.packages(c("shiny", "DT", "haven", "dplyr", "tibble"))
```

## 2. Starting the viewer

**Windows:** double-click `start_viewer_windows.bat`.
If it reports that R cannot be found, open the file in Notepad and enter the full path to `Rscript.exe`
as described at the top of the file (usually under `C:\Program Files\R\R-x.x.x\bin\`).

**macOS:** before first use, open Terminal in this folder and run once:

```bash
chmod +x start_viewer_mac.command
```

Then double-click `start_viewer_mac.command`. If macOS blocks it the first time,
right-click the file, choose **Open**, and click **Open** again in the dialog.
After that, double-clicking works normally.

**RStudio:** open `app.R` and click **Run App** at the top right.

**Terminal:** Run this command from the project folder to use the same checks.

```bash
Rscript start_viewer.R
```

To quit, close the browser tab, then close the command / Terminal window.

## 3. Notes

- Value labels (e.g. 1=Male) are stored in the `.sas7bcat` format catalog, not in the `.sas7bdat` file.
  Without the catalog, only raw codes are shown. If the upstream `PROC FORMAT` was saved only to the `WORK` library
  rather than a permanent catalog, there are no value labels to show.
- The status line at the top shows how many columns actually received value labels.
  If a catalog is uploaded but the count is 0, the catalog most likely does not match the dataset.
- If labels look garbled (for example Chinese text), change **Text encoding** on the left to `GB18030` or `UTF-8`.
- Upload limit is 500 MB. The whole dataset is read into memory, which usually needs several times the file size.

## 4. Deploying to a server

All of the above runs on the local computer only. If the viewer is deployed to an institutional server
(e.g. Posit Connect or Shiny Server) for shared access, data will be uploaded to that server;
confirm beforehand that this complies with your institution's data governance and PHI requirements.

## 5. Data Queries

**The software flags. The researcher decides.** An unusual observation can be legitimate. Verify it against the source with the investigator or data provider before drawing conclusions. Zero flags are possible and do not establish that a dataset is clean.

1. Open **Data Queries** and choose **Run Checks**. Checks use the entire imported dataset, including rows and columns hidden in the preview. They use stored codes even when the preview shows labels.
2. To review the plan first, expand **Detection settings**. Each variable has an inferred type, a short explanation and recommended methods. Changing the active type restores its recommendations. You can also select methods individually, exclude a variable or disable a method globally. **Advanced thresholds** accepts numeric cutoffs and comma-separated lists. **Reset to Defaults** restores the plan and thresholds. Rerun after edits. Until then, any visible results come from the previous run.
3. In the cell query table, search, sort or filter by variable and method. Each row represents one original cell and includes all its reasons. Selecting a row opens **Data preview**, reveals a hidden column if necessary and outlines the cell. Preview filters are cleared if they hide the row. Enable **Highlight Potential Issues** to see warning icons. Hover or focus an icon for evidence. Press Escape to dismiss.
4. Compare the number of distinct observations and cells with the total reasons. Methods can overlap and do not provide independent evidence of error. A variable counts as checked if at least one selected method could run. Expand **Checks that could not run** for skipped methods.

For example, if codes 0 and 1 dominate and code 2 occurs once, ask what 2 represents. If a BMI of 265 is extreme and dividing by 10 gives a typical value, ask about units and transcription. The comparison does not establish the correct value.

### Exact duplicate rows

**Run Checks** checks for duplicate rows by default. To turn this off, clear **Check for exact duplicate rows** under **Detection settings** and rerun. Matching compares every imported column, including identifiers, hidden columns and fields excluded from cell checks. Text is case- and whitespace-sensitive, numbers are compared without rounding, and missing values must match in position and type. Distinct SAS missing tags remain distinct when preserved by haven.

If rows 4, 18 and 72 match, **Exact duplicate rows** lists all three in one group. Select any occurrence to locate the whole row in the preview. With highlighting enabled, the overlapping pages icon shows the group size and another matching row. Each occurrence adds one reason and no flagged cells. **Observations flagged** counts each row only once across both tables. Repeats can be intentional. Verify them at the source. No rows are deleted.

### Methods and provisional defaults

These are adjustable engineering defaults. They have no universal clinical validity. The following cell checks compare values within one column at a time. They exclude missing values, blank strings and non-finite numbers. Numeric checks require 5 finite values by default.

| Method | Review criterion |
| --- | --- |
| Extreme IQR | R type-7 quartiles, IQR = Q3 − Q1. Strictly below Q1 − 3 × IQR or above Q3 + 3 × IQR. Enter 1.5 for a more sensitive check. Skip zero IQR. |
| Modified Z-score | Absolute value of `0.67448975 × (x − median) / MAD` above 3.5. Raw MAD uses `mad(..., constant = 1)`. Skip zero MAD. |
| Rare category | At least 30 usable observations and two levels. Count ≤ 2 **or** proportion ≤ 0.1%. Evidence includes the two most frequent codes and their combined share. |
| Potential sentinel | Candidates −9, −99, −999, 99, 999, 9999, 99999 must meet the same count or share limit. Remove all copies of the candidate for comparison only. Require at least 4 others (numeric minimum minus one) and a nearest gap greater than 3 × their IQR. For zero IQR use the larger of 1 and their range as the unit. A match alone never suffices. |
| Potential scale inconsistency | Heuristic for values outside the extreme IQR fences, even when the separate IQR report is disabled. Exclude that row, compute 1.5 × IQR fences on the others and clip to their observed range. Report the first division or multiplication by 10, 100 or 1000 that enters this interval, trying smaller factors first. |
| Character pattern | Flag outer whitespace and compare trimmed, case-folded spellings. Also compare digit-only strings ignoring initial zeros, and 1–6 letters followed by digits with an optional space, hyphen or underscore. Show differences from a most frequent spelling, including both in ties. Originals are preserved. |

Inference uses R classes, SAS temporal formats, names, labels, observed frequencies, integer and unique proportions, and string patterns. Two observed levels suggest binary coding. Repeated low-cardinality integers often suggest categories. Partial value labels never remove unmapped values. A sequence or identifier name can suggest an ID. Uniqueness alone is insufficient. Continuous measurements receive both outlier checks and the scale heuristic. Numeric codes and measurements receive sentinel checks. Binary and categorical fields receive rare checks, and text receives pattern checks. Identifiers, temporal and unknown fields have no default checks.

**Limitations.** Review inferred types, especially integer measurements and identifiers. Skew, subgroups, legitimate rare categories and meaningful formatting can all produce flags. Small samples and repeated values may hide problems. Only text retained by the SAS reader can be compared. No external dictionary, cross-variable rules or standalone distribution-gap test are used.

### Privacy, performance and verification

Checks run locally on request with no external services, telemetry, exports or saved result files. Results stay in the current Shiny session. Changing the dataset, catalog or encoding clears results and variable overrides. Treat tooltips and review tables as sensitive. The usual temporary Shiny upload and server deployment considerations above still apply.

The preview is available before checks. Sorting, filtering, label changes and paging reuse the last run. The app stores duplicate row indices, flagged cells and evidence and sends preview warnings for the current page only. Many flags or long strings can increase memory use. Large checks can occupy the local R process until completion.

From the repository root, run `Rscript tests/checks.R` and `Rscript tests/benchmark.R` (optionally append a row count). The benchmark measures profiling and checks separately, excluding SAS import and browser rendering. On one Linux run with R 4.5.0, 100,000 synthetic rows × 50 columns (1,000 duplicate pairs) took 0.689 s to profile and 1.163 s to check, with 199 MiB peak process memory including R and packages. Actual usage depends on the data and machine.

For the optional browser test, start the app with `Rscript -e 'shiny::runApp(".", port=4932, launch.browser=FALSE)'` and run `python tests/browser.py http://127.0.0.1:4932` in another terminal. This test requires Python Playwright, Chromium and a haven version with `write_sas()` for temporary synthetic fixtures.
