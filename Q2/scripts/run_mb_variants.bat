@echo off
rem Q2.4b - roda q2_mb_variants.tcl no Vivado sem interface (~15-20 min por variante).
rem Feche o projeto q2_multiclock no Vivado antes. Log: Q2\resultats\mb_variants.log
set NoDefaultCurrentDirectoryInExePath=
cd /d "%~dp0"
call "D:\Programas\AMD\2026.1\Vivado\bin\vivado.bat" -mode batch -nojournal -log "..\resultats\mb_variants.log" -source q2_mb_variants.tcl
echo.
echo Terminado. Resumo em Q2\resultats\mb_variants.csv
pause
