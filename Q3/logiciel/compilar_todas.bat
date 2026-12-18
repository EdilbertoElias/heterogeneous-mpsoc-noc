@echo off
REM Compila a Q3 para cada versao de hardware (cada uma tem o seu workspace ws_<versao>).
REM Os MicroBlaze precisam ser recompilados por versao: com FPU/multiplicador o compilador gera outras instrucoes.
cd /d "%~dp0"
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set V=D:\Programas\AMD\2026.1\Vitis\bin\vitis.bat
if not exist "%V%" (echo Nao achei %V% & pause & exit /b 1)
echo. > log_compilacao_todas.txt
for %%C in (base:q2_base_100MHz v2_mul:q2_v2_mul_111_125_125MHz v4_fpu:q2_v4_fpu_111_125_125MHz v6_full:q2_v6_full_111_125_125MHz) do call :uma %%C
echo.
findstr /c:"====" /c:"ERRO" /c:"OK:" log_compilacao_todas.txt
echo.
echo Log completo em log_compilacao_todas.txt
pause
exit /b 0
:uma
for /f "tokens=1,2 delims=:" %%A in ("%~1") do (set TAG=%%A& set XSA=%%B.xsa)
echo ==== %TAG% (%XSA%) ==== >> log_compilacao_todas.txt
echo Compilando %TAG% ... (alguns minutos)
if not exist "%XSA%" (echo ERRO: falta %XSA% >> log_compilacao_todas.txt & echo   falta %XSA% & exit /b 0)
set Q3_XSA=%XSA%
set Q3_WS=ws_%TAG%
call "%V%" -s build_q3.py >> log_compilacao_todas.txt 2>&1
exit /b 0
