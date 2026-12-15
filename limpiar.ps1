# Limpia una instalación de Speed Taller que Windows ya no deja quitar (error 2318)
# y vuelve a instalar la última versión. No toca la sesión ni los ajustes
# (están en %APPDATA%\Speed Taller).
# Uso (PowerShell como administrador):
#   irm https://raw.githubusercontent.com/estuJR/speed-taller-windows/main/limpiar.ps1 | iex
$ErrorActionPreference = 'SilentlyContinue'
$UPGRADE = 'A0F6F0F614A3B0D4C9E0B5A7A0E5D711'   # upgradeUuid 6f0f6f0a-3a41-4d0b-9c0e-5b7a0a5e7d11, en el formato del registro

function Invertir([string]$s) { $a = $s.ToCharArray(); [array]::Reverse($a); -join $a }
# Windows guarda los códigos con los grupos al revés; la misma operación sirve de ida y de vuelta.
function Voltear([string]$g) {
    $g = $g.Trim('{', '}').Replace('-', '').ToUpper()
    $p = (Invertir $g.Substring(0, 8)) + (Invertir $g.Substring(8, 4)) + (Invertir $g.Substring(12, 4))
    for ($i = 16; $i -lt 32; $i += 2) { $p += Invertir $g.Substring($i, 2) }
    $p
}
function ComoGuid([string]$p) { $g = Voltear $p; '{' + $g.Substring(0, 8) + '-' + $g.Substring(8, 4) + '-' + $g.Substring(12, 4) + '-' + $g.Substring(16, 4) + '-' + $g.Substring(20, 12) + '}' }
function Quitar([string]$ruta) { if (Test-Path -LiteralPath $ruta) { Remove-Item -LiteralPath $ruta -Recurse -Force; Write-Host "  quitado: $ruta" } }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Host "Aviso: no se abrió como administrador; puede que no limpie todo." -ForegroundColor Yellow }

Write-Host "1/4 Cerrando Speed Taller..."
Get-Process | Where-Object { $_.Path -like '*\Speed Taller\*' } | Stop-Process -Force
Start-Sleep 2

Write-Host "2/4 Buscando la instalación..."
$codigos = @()
foreach ($base in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall') {
    Get-ChildItem $base | Where-Object { (Get-ItemProperty $_.PSPath).DisplayName -eq 'Speed Taller' } | ForEach-Object { $codigos += $_.PSChildName }
}
foreach ($base in 'HKCU:\Software\Microsoft\Installer\UpgradeCodes', 'HKLM:\SOFTWARE\Classes\Installer\UpgradeCodes') {
    $k = Get-Item "$base\$UPGRADE"
    if ($k) { foreach ($n in $k.GetValueNames()) { if ($n -match '^[0-9A-Fa-f]{32}$') { $codigos += (ComoGuid $n) } } }
}
$codigos = $codigos | Where-Object { $_ -match '^\{[0-9A-Fa-f-]{36}\}$' } | ForEach-Object { $_.ToUpper() } | Select-Object -Unique
Write-Host "  encontradas: $($codigos.Count)"

Write-Host "3/4 Quitando la instalación vieja..."
foreach ($c in $codigos) {
    Start-Process msiexec.exe -ArgumentList '/x', $c, '/qn', '/norestart' -Wait
    $p = Voltear $c
    Quitar "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$c"
    Quitar "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$c"
    Quitar "HKCU:\Software\Microsoft\Installer\Products\$p"
    Quitar "HKCU:\Software\Microsoft\Installer\Features\$p"
    Quitar "HKLM:\SOFTWARE\Classes\Installer\Products\$p"
    Quitar "HKLM:\SOFTWARE\Classes\Installer\Features\$p"
    Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UserData' | ForEach-Object { Quitar "$($_.PSPath)\Products\$p" }
}
Quitar "HKCU:\Software\Microsoft\Installer\UpgradeCodes\$UPGRADE"
Quitar "HKLM:\SOFTWARE\Classes\Installer\UpgradeCodes\$UPGRADE"
Quitar (Join-Path $env:LOCALAPPDATA 'Speed Taller')
Quitar (Join-Path $env:ProgramFiles 'Speed Taller')
Quitar (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Speed Taller.lnk')
Quitar (Join-Path ([Environment]::GetFolderPath('Programs')) 'Speed Taller.lnk')
Quitar (Join-Path ([Environment]::GetFolderPath('Programs')) 'Speed Taller')

Write-Host "4/4 Descargando e instalando la última versión..."
$exe = Join-Path $env:TEMP 'Speed-Taller-nuevo.exe'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Invoke-WebRequest 'https://github.com/estuJR/speed-taller-windows/releases/latest/download/Speed-Taller.exe' -OutFile $exe -UseBasicParsing
if (-not (Test-Path $exe)) { Write-Host "No se pudo descargar. Revisa el internet y descárgala de www.speedtaller.com/windows" -ForegroundColor Red; return }
$r = Start-Process $exe -ArgumentList '/passive' -Wait -PassThru
Remove-Item $exe -Force
if ($r.ExitCode -eq 0) { Write-Host "Listo: Speed Taller quedó instalada. Ábrela desde el escritorio." -ForegroundColor Green }
else { Write-Host "El instalador terminó con el código $($r.ExitCode). Mándale foto de esta ventana a soporte." -ForegroundColor Red }
