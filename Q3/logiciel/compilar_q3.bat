@echo off
REM Compila a Q3 no Vitis: dois cliques neste arquivo.
REM O resultado vai para log_compilacao.txt (nesta pasta).
cd /d "%~dp0"
REM Windows em portugues: forca UTF-8 (senao o Vitis falha com "utf-8 codec can't decode")
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set V=
for %%P in (
  "D:\Programas\AMD\2026.1\Vitis\bin\vitis.bat"
  "C:\Xilinx\2026.1\Vitis\bin\vitis.bat"
  "C:\Xilinx\Vitis\2026.1\bin\vitis.bat"
  "D:\AMDDesignTools\2026.1\Vitis\bin\vitis.bat"
  "D:\Xilinx\2026.1\Vitis\bin\vitis.bat"
  "D:\Xilinx\Vitis\2026.1\bin\vitis.bat"
) do if exist %%P if not defined V set V=%%~P
if not defined V for /f "delims=" %%W in ('where vitis.bat 2^>nul') do if not defined V set V=%%W
if not defined V (
  echo Nao achei o Vitis 2026.1. Abra o "Vitis 2026.1 Command Prompt" e rode: vitis -s build_q3.py> log_compilacao.txt
  type log_compilacao.txt
  pause
  exit /b 1
)
echo Usando: %V%
echo Compilando... (pode levar alguns minutos, nao feche esta janela)
call "%V%" -s build_q3.py > log_compilacao.txt 2>&1
echo.
findstr /c:"RESUMO" /c:"ERRO" /c:"OK:" log_compilacao.txt
echo.
echo Log completo em: %~dp0log_compilacao.txt
pause
