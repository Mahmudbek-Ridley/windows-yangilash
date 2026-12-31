@echo off
setlocal DisableDelayedExpansion
if not exist "%~dp0tekshiruv.ps1" goto :yoq

set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" goto :yoq_ps

:ishga
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0tekshiruv.ps1"
set "KOD=%errorlevel%"
if not "%KOD%"=="0" echo Dastur muvaffaqiyatsiz yakunlandi yoki xavfsiz toxtadi. Kod: %KOD%
pause
exit /b %KOD%

:yoq
echo XATO: tekshiruv.ps1 topilmadi. ZIP arxivni to'liq oching.
pause
exit /b 1

:yoq_ps
echo XATO: Windows PowerShell topilmadi.
pause
exit /b 1
