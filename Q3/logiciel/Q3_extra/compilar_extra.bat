@echo off
REM Experimento extra: compila so para a versao v4_fpu, num workspace novo (ws_extra_v4_fpu).
cd /d "%~dp0"
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set Q3_XSA=..\q2_v4_fpu_111_125_125MHz.xsa
set Q3_WS=ws_extra_v4_fpu
echo Compilando o experimento extra (v4_fpu)... alguns minutos, nao feche
call "D:\Programas\AMD\2026.1\Vitis\bin\vitis.bat" -s build_extra.py > log_compilacao_extra.txt 2>&1
findstr /c:"RESUMO" /c:"ERRO" /c:"OK:" log_compilacao_extra.txt
pause
