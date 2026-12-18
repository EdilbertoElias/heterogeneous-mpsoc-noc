@echo off
rem Q2.4a - refaz a etapa multi-clock inteira a partir do projeto base, sem interface:
rem   mono-thread + multi-clock + varredura de frequencias + bitstream/.xsa final.
rem Saidas: Q2\variantes\q2_multiclock_rep\  e  Q2\resultats\q2_multiclock_rep\
rem Log: Q2\resultats\multiclock_flow.log   (~1 h; nao rode junto com run_mb_variants.bat)
set NoDefaultCurrentDirectoryInExePath=
cd /d "%~dp0"
call "D:\Programas\AMD\2026.1\Vivado\bin\vivado.bat" -mode batch -nojournal -log "..\resultats\multiclock_flow.log" -source q2_multiclock_flow.tcl
echo.
echo Terminado. Resumo em Q2\resultats\q2_multiclock_rep\freq_sweep.csv
pause
