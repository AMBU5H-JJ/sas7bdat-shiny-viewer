# SAS Dataset Viewer (read-only)

[中文版说明](README_CHN.md)

Drag a `.sas7bdat` file into the browser page to view its variable labels, value-label mapping, a filterable data preview, and a codebook.
The viewer is for read-only review: it never modifies the original files and has no export.
Uploaded files are held only in a temporary folder of the local R session and are removed when the session ends.

## 1. One-time setup (once per computer)

Install R (https://cran.r-project.org/), then run in R or RStudio:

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

**Terminal:**

```bash
Rscript -e 'shiny::runApp("prog/utils/sas_viewer", launch.browser = TRUE)'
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
