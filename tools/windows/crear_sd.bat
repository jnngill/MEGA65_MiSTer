@echo off
rem Needs Python 3 (python.org; tick "Add python.exe to PATH")
set "PY=python"
where py >nul 2>nul && set "PY=py -3"
set "M65SD=%~dp0..\m65sd.py"
set "IMG=%~dp0MEGA65.vhd"
rem Arrastra encima la carpeta "sdcard-files" (o su .zip), MEGA65.ROM y los D81.
rem Drag the "sdcard-files" folder (or its .zip), MEGA65.ROM and D81 files onto this file.
if exist "%IMG%" (echo %IMG% ya existe / already exists & pause & exit /b 1)
%PY% "%M65SD%" create "%IMG%" %*
pause
