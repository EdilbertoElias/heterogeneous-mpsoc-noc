@echo off
rem Extensao 5 nucleos (1 ARM + 4 MicroBlaze com FPU) - roda q2_5cores.tcl sem interface (~40-60 min).
rem Log: Q2\resultats\5cores.log
set NoDefaultCurrentDirectoryInExePath=
cd /d "%~dp0"
call "D:\Programas\AMD\2026.1\Vivado\bin\vivado.bat" -mode batch -nojournal -log "..\resultats\5cores.log" -source q2_5cores.tcl
echo Terminado. Resumo em Q2\resultats\5cores.csv
