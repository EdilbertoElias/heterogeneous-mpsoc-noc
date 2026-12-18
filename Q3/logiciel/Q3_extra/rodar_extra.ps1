# rodar_extra.ps1 -- programa a Zybo com a v4_fpu, carrega o experimento extra e grava a UART em uart_extra.txt
$aqui = $PSScriptRoot; Set-Location $aqui
$pai = Split-Path $aqui -Parent
$xsdb = @("D:\Programas\AMD\2026.1\Vitis\bin\xsdb.bat", "D:\Programas\AMD\2026.1\Vivado\bin\xsdb.bat") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not (Test-Path "ws_extra_v4_fpu\arm_app\build\arm_app.elf")) { Write-Host "Rode o compilar_extra.bat antes."; exit 1 }
$hw = Join-Path $pai "hw_v4_fpu"
if (-not (Test-Path "$hw\ps7_init.tcl")) { Write-Host "Falta $hw (rode o carregar_todas.bat uma vez antes)."; exit 1 }
$nomes = Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match '\((COM\d+)\)' } | ForEach-Object { $_.Name }
$usb = $nomes | Where-Object { $_ -match 'USB' } | Select-Object -First 1; if (-not $usb) { $usb = $nomes | Select-Object -First 1 }
if (-not ($usb -and $usb -match '\((COM\d+)\)')) { Write-Host "Nenhuma porta COM: placa ligada?"; exit 1 }
$porta = $Matches[1]; Write-Host "UART em $porta"
$log = Join-Path $aqui "uart_extra.txt"; Set-Content -Path $log -Value "" -NoNewline
$sp = New-Object System.IO.Ports.SerialPort $porta, 115200, None, 8, One; $sp.Open(); $sp.DiscardInBuffer()
Write-Host "Programando a placa (v4_fpu)..."
# o carregar_q3.tcl (pasta de cima) so e lido: recebe a pasta do hardware e a do workspace
Start-Process -FilePath $xsdb -ArgumentList (Join-Path $pai "carregar_q3.tcl"), "hw_v4_fpu", "Q3_extra\ws_extra_v4_fpu" -WorkingDirectory $pai -NoNewWindow -Wait `
  -RedirectStandardOutput "log_carga_extra.txt" -RedirectStandardError "log_carga_extra_err.txt" | Out-Null
if (-not (Select-String -Path "log_carga_extra.txt" -Pattern "CARREGADO" -Quiet)) { Write-Host "ERRO no carregamento (veja log_carga_extra.txt)"; $sp.Close(); exit 1 }
Write-Host "Carregado. Rodando (pode levar 1-2 minutos)..."
$fim = (Get-Date).AddSeconds(600); $tudo = ""
while ((Get-Date) -lt $fim) {
  $s = $sp.ReadExisting()
  if ($s) { $tudo += $s; Add-Content -Path $log -Value $s -NoNewline; Write-Host -NoNewline $s }
  if ($tudo -match 'Fim\.' -or $tudo -match 'nao responderam') { break }
  Start-Sleep -Milliseconds 100
}
Start-Sleep -Milliseconds 300; $s = $sp.ReadExisting(); if ($s) { Add-Content -Path $log -Value $s -NoNewline }
$sp.Close(); Write-Host "`nTerminado. Resultado em Q3_extra\uart_extra.txt"
