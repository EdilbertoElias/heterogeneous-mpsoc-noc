@echo off
REM Igual ao carregar_q3.bat, mas com o hardware MULTICLOCK (ARM/NoC 111 MHz, MicroBlaze 125 MHz)
REM Precisa do q2_multiclock_111_125_125MHz.xsa nesta pasta.
cd /d "%~dp0"
chcp 65001 >nul
if not exist "hw_multiclock\ps7_init.tcl" (
  if not exist "q2_multiclock_111_125_125MHz.xsa" (echo Falta o q2_multiclock_111_125_125MHz.xsa nesta pasta. & pause & exit /b 1)
  copy /y "q2_multiclock_111_125_125MHz.xsa" "_mc.zip" >nul
  powershell -NoProfile -Command "Expand-Archive -Force _mc.zip hw_multiclock"
  del "_mc.zip"
)
set X=
for %%P in ("D:\Programas\AMD\2026.1\Vitis\bin\xsdb.bat" "D:\Programas\AMD\2026.1\Vivado\bin\xsdb.bat") do if exist %%P if not defined X set X=%%~P
if not defined X (echo Nao achei o xsdb.bat do Vitis 2026.1 & pause & exit /b 1)
echo Abrindo a leitura da UART...
start "UART Zybo (multiclock)" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ler_uart.ps1" -Nome uart_log_multiclock.txt
timeout /t 3 /nobreak >nul
echo Programando a placa com o hardware multiclock...
call "%X%" carregar_q3.tcl hw_multiclock > log_carga_multiclock.txt 2>&1
type log_carga_multiclock.txt
echo.
echo Saida do programa em uart_log_multiclock.txt
pause
