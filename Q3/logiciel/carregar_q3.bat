@echo off
REM Programa a Zybo, carrega ARM + 2 MicroBlaze e grava a UART em uart_log.txt
cd /d "%~dp0"
chcp 65001 >nul
set PYTHONUTF8=1
set X=
for %%P in ("D:\Programas\AMD\2026.1\Vitis\bin\xsdb.bat" "D:\Programas\AMD\2026.1\Vivado\bin\xsdb.bat") do if exist %%P if not defined X set X=%%~P
if not defined X for /f "delims=" %%W in ('where xsdb.bat 2^>nul') do if not defined X set X=%%W
if not defined X (echo Nao achei o xsdb.bat do Vitis 2026.1 & pause & exit /b 1)
echo Abrindo a leitura da UART...
start "UART Zybo" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ler_uart.ps1" -Nome uart_log_base.txt
timeout /t 3 /nobreak >nul
echo Programando a placa (bitstream + 3 programas)...
call "%X%" carregar_q3.tcl > log_carga.txt 2>&1
type log_carga.txt
echo.
echo A janela "UART Zybo" mostra a saida do programa (fica salva em uart_log_base.txt).
pause
