#!/bin/bash
# Double-click to start the SAS viewer in the default browser.
# Close this Terminal window to stop the viewer.
# One-time setup: chmod +x start_viewer_mac.command  (see README.md)

cd "$(dirname "$0")" || exit 1

# Use Rscript on PATH; otherwise fall back to the standard CRAN install location
RSCRIPT="$(command -v Rscript || echo /Library/Frameworks/R.framework/Resources/bin/Rscript)"
if [ ! -x "$RSCRIPT" ] || ! "$RSCRIPT" --version >/dev/null 2>&1; then
  echo "R could not be started. Install R from https://cran.r-project.org/bin/macosx/"
  echo "Then double-click this launcher again."
  read -r -p "Press Enter to close."
  exit 1
fi

if ! "$RSCRIPT" start_viewer.R; then
  read -r -p "Press Enter to close."
  exit 1
fi
