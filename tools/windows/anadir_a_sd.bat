@echo off
rem Needs Python 3 (python.org; tick "Add python.exe to PATH")
set "PY=python"
where py >nul 2>nul && set "PY=py -3"
set "M65SD=%~dp0..\m65sd.py"
set "IMG=%~dp0MEGA65.vhd"
rem Arrastra ficheros encima para meterlos en MEGA65.vhd (se reemplazan si ya estan).
rem Drag files onto this file to add them to MEGA65.vhd (replacing same names).
%PY% "%M65SD%" add "%IMG%" %*
%PY% "%M65SD%" ls "%IMG%"
pause
