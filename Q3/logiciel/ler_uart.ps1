# ler_uart.ps1 -- grava a saida da UART da Zybo (115200) em uart_log.txt
param([int]$Seg = 180, [string]$Nome = "uart_log.txt")
$log = Join-Path $PSScriptRoot $Nome
Set-Content -Path $log -Value "" -NoNewline
$porta = $null
for ($i = 0; $i -lt 20 -and -not $porta; $i++) {
    $nomes = Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match '\((COM\d+)\)' } | ForEach-Object { $_.Name }
    $usb = $nomes | Where-Object { $_ -match 'USB' } | Select-Object -First 1
    if (-not $usb) { $usb = $nomes | Select-Object -First 1 }
    if ($usb -and $usb -match '\((COM\d+)\)') { $porta = $Matches[1] }
    if (-not $porta) { Start-Sleep -Milliseconds 500 }
}
if (-not $porta) { Write-Host "UART: nenhuma porta COM encontrada (placa ligada? cabo no conector PROG/UART?)"; Add-Content $log "ERRO: nenhuma porta COM"; exit 1 }
Write-Host "UART: lendo $porta a 115200"
$sp = New-Object System.IO.Ports.SerialPort $porta, 115200, None, 8, One
$sp.Open()
$fim = (Get-Date).AddSeconds($Seg)
$tudo = ""
while ((Get-Date) -lt $fim) {
    $s = $sp.ReadExisting()
    if ($s) { $tudo += $s; Add-Content -Path $log -Value $s -NoNewline; Write-Host -NoNewline $s }
    if ($tudo -match 'Fim\.' -or $tudo -match 'nao responderam') { Start-Sleep -Milliseconds 500; $s = $sp.ReadExisting(); if ($s) { Add-Content -Path $log -Value $s -NoNewline; Write-Host -NoNewline $s }; break }
    Start-Sleep -Milliseconds 100
}
$sp.Close()
