@echo off
rem ===========================================================================
rem Double-click to start the SAS viewer in the default browser.
rem Close this window to stop the viewer.
rem If R is not found automatically, put the full path to Rscript.exe below, e.g.
rem   set "RSCRIPT=C:\Program Files\R\R-4.4.2\bin\Rscript.exe"
rem ===========================================================================
setlocal
set "RSCRIPT="

if defined RSCRIPT if not exist "%RSCRIPT%" goto missingR

rem R is not on PATH by default on Windows: look in the standard install folders,
rem skipping incomplete installations.
if not defined RSCRIPT for /f "delims=" %%D in ('dir /b /ad /o:n "%ProgramFiles%\R\R-*" 2^>nul') do (
  if exist "%ProgramFiles%\R\%%D\bin\Rscript.exe" set "RSCRIPT=%ProgramFiles%\R\%%D\bin\Rscript.exe"
)
if not defined RSCRIPT for /f "delims=" %%D in ('dir /b /ad /o:n "%LOCALAPPDATA%\Programs\R\R-*" 2^>nul') do (
  if exist "%LOCALAPPDATA%\Programs\R\%%D\bin\Rscript.exe" set "RSCRIPT=%LOCALAPPDATA%\Programs\R\%%D\bin\Rscript.exe"
)
if not defined RSCRIPT (
  where Rscript.exe >nul 2>nul && set "RSCRIPT=Rscript.exe"
)
if not defined RSCRIPT goto missingR
"%RSCRIPT%" --version >nul 2>&1
if errorlevel 1 goto missingR

rem Pass the app folder separately so paths containing spaces work from any folder.
"%RSCRIPT%" "%~dp0start_viewer.R" "%~dp0."
set "STATUS=%ERRORLEVEL%"
pause
exit /b %STATUS%

:missingR
echo R could not be started. Install R from https://cran.r-project.org/bin/windows/base/
echo If R is already installed, set the path to Rscript.exe at the top of this file.
echo Then double-click this launcher again.
pause
exit /b 1
