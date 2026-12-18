@echo off
REM Extensao RISC-V: compila a Q3 para as 3 versoes com MicroBlaze V
cd /d "%~dp0"
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set V=D:\Programas\AMD\2026.1\Vitis\bin\vitis.bat
echo. > log_compilacao_mbv.txt
for %%C in (mbv_base:q2_mbv_base_111_125_125MHz mbv_fpu:q2_mbv_fpu_111_125_125MHz mbv_fpu_111:q2_mbv_fpu_111_111_111MHz) do call :uma %%C
echo.
findstr /c:"====" /c:"ERRO" /c:"OK:" /c:"Processadores" log_compilacao_mbv.txt
pause
exit /b 0
:uma
for /f "tokens=1,2 delims=:" %%A in ("%~1") do (set TAG=%%A& set XSA=%%B.xsa)
echo ==== %TAG% (%XSA%) ==== >> log_compilacao_mbv.txt
echo Compilando %TAG% ... (alguns minutos)
if not exist "%XSA%" (echo ERRO: falta %XSA% >> log_compilacao_mbv.txt & echo   falta %XSA% & exit /b 0)
set Q3_XSA=%XSA%
set Q3_WS=ws_%TAG%
call "%V%" -s build_q3.py >> log_compilacao_mbv.txt 2>&1
exit /b 0
