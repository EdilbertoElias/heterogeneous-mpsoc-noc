@echo off
rem Extensao RISC-V - roda q2_mbv_variants.tcl no Vivado sem interface (~20 min por variante).
rem Log: Q2\resultats\mbv_variants.log
set NoDefaultCurrentDirectoryInExePath=
cd /d "%~dp0"
call "D:\Programas\AMD\2026.1\Vivado\bin\vivado.bat" -mode batch -nojournal -log "..\resultats\mbv_variants.log" -source q2_mbv_variants.tcl
echo.
echo Terminado. Resumo em Q2\resultats\mbv_variants.csv
