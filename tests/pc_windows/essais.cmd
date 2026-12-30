@echo off
rem Trouve Python, puis lance tous les essais de Gallop sur ce PC : voir LISEZMOI.txt.
chcp 65001 > nul
cd /d "%~dp0"
set PYTHONUTF8=1
set "ESSAI=import sys; sys.exit(sys.version_info < (3, 12))"
set PY=
py -3 -c "%ESSAI%" > nul 2>&1 && set "PY=py -3"
if not defined PY python -c "%ESSAI%" > nul 2>&1 && set "PY=python"
if not defined PY for /d %%d in ("%LOCALAPPDATA%\Programs\Python\Python3*" "%ProgramFiles%\Python3*") do "%%d\python.exe" -c "%ESSAI%" > nul 2>&1 && set PY="%%d\python.exe"
if not defined PY goto absent
%PY% sources\tests\pc_windows.py %*
set RESULTAT=%ERRORLEVEL%
goto fin

:absent
set RESULTAT=2
echo Il manque Python, version 3.12 ou plus. Ouvrez un terminal, et tapez :
echo.
echo     winget install Python.Python.3.14
echo     winget install Git.Git
echo.
echo Puis fermez cette fenêtre, et relancez essais.cmd.
echo Pour répondre seulement aux questions, sans Python : double-cliquez sur sources\build\windows\a-la-main.exe

:fin
echo.
if not defined SANS_PAUSE pause
exit /b %RESULTAT%
