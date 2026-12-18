@echo off
REM Extensao RISC-V: roda a Q3 na placa nas 3 versoes MicroBlaze V -> uart_mbv_*.txt
cd /d "%~dp0"
chcp 65001 >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0carregar_todas.ps1" -Versoes mbv_base,mbv_fpu,mbv_fpu_111
pause
