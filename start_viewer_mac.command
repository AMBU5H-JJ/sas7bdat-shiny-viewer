#!/bin/bash
# Double-click to start the SAS viewer in the default browser.
# Close this Terminal window to stop the viewer.
# One-time setup: chmod +x start_viewer_mac.command  (see README.md)

cd "$(dirname "$0")" || exit 1

# Use Rscript on PATH; otherwise fall back to the standard CRAN install location
RSCRIPT="$(command -v Rscript || echo /Library/Frameworks/R.framework/Resources/bin/Rscript)"
if [ ! -x "$RSCRIPT" ]; then
  echo "R was not found. Install R from https://cran.r-project.org/"
  read -r -p "Press Enter to close."
  exit 1
fi

"$RSCRIPT" -e 'shiny::runApp(".", launch.browser = TRUE)'
