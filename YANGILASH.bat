@echo off
setlocal DisableDelayedExpansion
if not exist "%~dp0yangilash.ps1" goto :yoq

set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" goto :yoq_ps

fltmc >nul 2>&1
if not errorlevel 1 goto :ishga
if "%~1"=="elevated" goto :ishga
echo Administrator huquqi so'ralmoqda...
set "SELF=%~f0"
"%PS%" -NoProfile -Command "try { $q = [char]34; Start-Process -FilePath $env:ComSpec -ArgumentList ('/s /c ' + $q + $q + $env:SELF + $q + ' elevated' + $q) -Verb RunAs -ErrorAction Stop } catch { Write-Host $_.Exception.Message; exit 1 }"
if not errorlevel 1 exit /b 0
echo Huquq berilmadi. Faqat diagnostika bajariladi.

:ishga
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0yangilash.ps1"
set "KOD=%errorlevel%"
if not "%KOD%"=="0" echo Dastur muvaffaqiyatsiz yakunlandi yoki xavfsiz toxtadi. Kod: %KOD%
pause
exit /b %KOD%

:yoq
echo XATO: yangilash.ps1 topilmadi. ZIP arxivni to'liq oching.
pause
exit /b 1

:yoq_ps
echo XATO: Windows PowerShell topilmadi.
pause
exit /b 1
