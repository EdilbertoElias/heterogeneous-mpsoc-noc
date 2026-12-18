# carregar_todas.ps1 -- roda a Q3 na Zybo em cada versao de hardware, uma depois da outra.
# Para cada versao: extrai .bit + ps7_init.tcl do .xsa, abre a UART, programa a placa,
# carrega os 3 .elf daquela versao e grava a saida em uart_<versao>.txt
param([string[]]$Versoes = @("base", "multiclock", "v2_mul", "v4_fpu", "v6_full"))
$ErrorActionPreference = "Continue"
$Versoes = $Versoes | ForEach-Object { $_ -split "," } | Where-Object { $_ }   # aceita "a,b,c" vindo do .bat
$aqui = $PSScriptRoot
Set-Location $aqui
$xsdb = @("D:\Programas\AMD\2026.1\Vitis\bin\xsdb.bat", "D:\Programas\AMD\2026.1\Vivado\bin\xsdb.bat") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $xsdb) { Write-Host "Nao achei o xsdb.bat"; exit 1 }

# versao -> (xsa, workspace com os .elf). multiclock usa os mesmos .elf da base (MicroBlaze sem opcoes).
$cfg = @{
  "base"       = @("q2_base_100MHz.xsa",               "ws_base");
  "multiclock" = @("q2_multiclock_111_125_125MHz.xsa", "ws_base");
  "v2_mul"     = @("q2_v2_mul_111_125_125MHz.xsa",     "ws_v2_mul");
  "v4_fpu"     = @("q2_v4_fpu_111_125_125MHz.xsa",     "ws_v4_fpu");
  "v6_full"    = @("q2_v6_full_111_125_125MHz.xsa",    "ws_v6_full");
  "mbv_base"   = @("q2_mbv_base_111_125_125MHz.xsa",   "ws_mbv_base");
  "mbv_fpu"    = @("q2_mbv_fpu_111_125_125MHz.xsa",    "ws_mbv_fpu");
  "mbv_fpu_111"= @("q2_mbv_fpu_111_111_111MHz.xsa",    "ws_mbv_fpu_111")
}

function Acha-Porta {
  $nomes = Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match '\((COM\d+)\)' } | ForEach-Object { $_.Name }
  $usb = $nomes | Where-Object { $_ -match 'USB' } | Select-Object -First 1
  if (-not $usb) { $usb = $nomes | Select-Object -First 1 }
  if ($usb -and $usb -match '\((COM\d+)\)') { return $Matches[1] }
  return $null
}

$porta = Acha-Porta
if (-not $porta) { Write-Host "Nenhuma porta COM: a placa esta ligada e com o cabo no PROG/UART?"; exit 1 }
Write-Host "UART em $porta"

foreach ($v in $Versoes) {
  $xsa = $cfg[$v][0]; $ws = $cfg[$v][1]; $hw = "hw_$v"
  Write-Host "`n==================== $v ===================="
  if (-not (Test-Path $xsa)) { Write-Host "  falta $xsa -> pulei"; continue }
  if (-not (Test-Path "$ws\arm_app\build\arm_app.elf")) { Write-Host "  falta $ws (rode o compilar_todas.bat) -> pulei"; continue }
  if (-not (Test-Path "$hw\ps7_init.tcl")) {
    Copy-Item $xsa "_tmp.zip" -Force
    Expand-Archive -Force "_tmp.zip" $hw
    Remove-Item "_tmp.zip"
  }
  $log = Join-Path $aqui "uart_$v.txt"
  Set-Content -Path $log -Value "" -NoNewline
  $sp = New-Object System.IO.Ports.SerialPort $porta, 115200, None, 8, One
  $sp.Open()
  $sp.DiscardInBuffer()
  Write-Host "  programando a placa..."
  $p = Start-Process -FilePath $xsdb -ArgumentList "carregar_q3.tcl", $hw, $ws -NoNewWindow -Wait -PassThru `
         -RedirectStandardOutput "log_carga_$v.txt" -RedirectStandardError "log_carga_${v}_err.txt"
  if (Select-String -Path "log_carga_$v.txt" -Pattern "CARREGADO" -Quiet) { Write-Host "  carregado, lendo a UART..." }
  else { Write-Host "  ERRO no carregamento (veja log_carga_$v.txt)"; $sp.Close(); continue }
  $fim = (Get-Date).AddSeconds(240); $tudo = ""
  while ((Get-Date) -lt $fim) {
    $s = $sp.ReadExisting()
    if ($s) { $tudo += $s; Add-Content -Path $log -Value $s -NoNewline; Write-Host -NoNewline $s }
    if ($tudo -match 'Fim\.' -or $tudo -match 'nao responderam') { break }
    Start-Sleep -Milliseconds 100
  }
  Start-Sleep -Milliseconds 300
  $s = $sp.ReadExisting(); if ($s) { Add-Content -Path $log -Value $s -NoNewline }
  $sp.Close()
}
Write-Host "`nTerminado. Resultados em uart_<versao>.txt"
