@echo off
rem ===========================================================================
rem Double-click to start the SAS viewer in the default browser.
rem Close this window to stop the viewer.
rem If R is not found automatically, put the full path to Rscript.exe below, e.g.
rem   set "RSCRIPT=C:\Program Files\R\R-4.4.2\bin\Rscript.exe"
rem ===========================================================================
setlocal
set "RSCRIPT="

rem R is not on PATH by default on Windows: look in the standard install folders,
rem keeping the last (newest) version found.
if not defined RSCRIPT for /f "delims=" %%D in ('dir /b /ad /o:n "%ProgramFiles%\R\R-*" 2^>nul') do set "RSCRIPT=%ProgramFiles%\R\%%D\bin\Rscript.exe"
if not defined RSCRIPT for /f "delims=" %%D in ('dir /b /ad /o:n "%LOCALAPPDATA%\Programs\R\R-*" 2^>nul') do set "RSCRIPT=%LOCALAPPDATA%\Programs\R\%%D\bin\Rscript.exe"
if not defined RSCRIPT where Rscript >nul 2>nul && set "RSCRIPT=Rscript"

if not defined RSCRIPT (
  echo R was not found. Install R from https://cran.r-project.org/
  echo or set the path to Rscript.exe at the top of this file.
  pause
  exit /b 1
)

rem App folder = folder of this .bat. The trailing "." avoids the backslash-before-quote problem.
"%RSCRIPT%" -e "shiny::runApp(commandArgs(TRUE)[1], launch.browser = TRUE)" "%~dp0."
pause
