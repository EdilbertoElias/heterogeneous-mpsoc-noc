@echo off
REM Roda a Q3 na placa em todas as versoes de hardware (base, multiclock, v2_mul, v4_fpu, v6_full)
cd /d "%~dp0"
chcp 65001 >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0carregar_todas.ps1"
pause
