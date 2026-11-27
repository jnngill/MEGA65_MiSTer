@echo off
rem Needs Python 3 (python.org; tick "Add python.exe to PATH")
set "PY=python"
where py >nul 2>nul && set "PY=py -3"
set "M65SD=%~dp0..\m65sd.py"
set "IMG=%~dp0MEGA65.vhd"
rem Lista lo que hay en MEGA65.vhd / Lists the files in MEGA65.vhd
%PY% "%M65SD%" ls "%IMG%"
pause
