# -*- coding: utf-8 -*-
# fix-audio-intel-sst.ps1 - Diagnostica y corrige el audio de ThinkPads (y otros
# laptops Whiskey Lake) cuya cadena de sonido murio por drivers Intel SST viejos
# (code 10 en "OED Intel Smart Sound") en Windows 11.
#
# Estrategia (workaround documentado): eliminar los paquetes Intel SST 10.2x
# para que Windows rebindee controlador + OED con sus drivers genericos
# hdaudio/hdaudbus. NO toca el codec (Synaptics/Realtek) ni el audio HDMI.
#
# Ejecutar como ADMINISTRADOR:  powershell -ExecutionPolicy Bypass -File fix-audio-intel-sst.ps1
# Reversible: reinstalar el paquete de audio del OEM restaura el estado previo.

$ErrorActionPreference = "Continue"

function Get-DevProp($inst, $key) {
    (Get-PnpDeviceProperty -InstanceId $inst -KeyName $key -ErrorAction SilentlyContinue).Data
}

function Show-State {
    Write-Host "`n=== Estado del stack de audio ===" -ForegroundColor Cyan
    Get-PnpDevice | Where-Object {
        $_.InstanceId -like 'PCI\VEN_8086&DEV_9DC8*' -or $_.InstanceId -like 'INTELAUDIO*'
    } | ForEach-Object {
        $inf = Get-DevProp $_.InstanceId 'DEVPKEY_Device_DriverInfPath'
        $ver = Get-DevProp $_.InstanceId 'DEVPKEY_Device_DriverVersion'
        "{0,-8} {1,-8} inf={2,-12} v={3,-14} {4}" -f $_.Status, $_.Class, $inf, $ver, $_.FriendlyName
    }
}

# --- admin? ---
$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "ERROR: ejecutar como administrador." -ForegroundColor Red
    exit 1
}

Show-State

# --- detectar dispositivos Intel SST con driver 10.2x en error o no ---
$sst = Get-PnpDevice | Where-Object {
    ($_.InstanceId -like 'PCI\VEN_8086&DEV_9DC8*' -or $_.InstanceId -like 'INTELAUDIO\DSP_CTLR*') -and
    $_.Status -ne 'Unknown'
}

$toRemove = @()
foreach ($d in $sst) {
    $inf = Get-DevProp $d.InstanceId 'DEVPKEY_Device_DriverInfPath'
    $ver = Get-DevProp $d.InstanceId 'DEVPKEY_Device_DriverVersion'
    if ($inf -and $inf -match '^oem' -and $ver -match '^10\.2[0-9]\.') {
        $toRemove += [pscustomobject]@{ Inf = $inf; Name = $d.FriendlyName; Status = $d.Status; Ver = $ver }
    }
}

if (-not $toRemove) {
    Write-Host "`nNo hay paquetes Intel SST 10.2x que remover (ya aplicado o causa distinta)." -ForegroundColor Green
    exit 0
}

Write-Host "`nPaquetes Intel SST a eliminar (forzaran rebindeo a hdaudio generico):" -ForegroundColor Yellow
$toRemove | ForEach-Object { "  {0,-12} v={1,-14} {2} [{3}]" -f $_.Inf, $_.Ver, $_.Name, $_.Status }

foreach ($inf in ($toRemove.Inf | Sort-Object -Unique)) {
    Write-Host "`n> pnputil /delete-driver $inf /uninstall /force"
    pnputil /delete-driver $inf /uninstall /force | Out-Host
}

Write-Host "`n> pnputil /scan-devices"
pnputil /scan-devices | Out-Host
Start-Sleep 5

Write-Host "`n> pnputil /scan-devices (2a pasada, settle)"
pnputil /scan-devices | Out-Host
Start-Sleep 5

Show-State

$endpoints = Get-CimInstance Win32_PnPEntity | Where-Object { $_.PNPClass -eq 'AudioEndpoint' }
Write-Host "`n=== Endpoints de audio ===" -ForegroundColor Cyan
$endpoints | ForEach-Object { "{0,-8} {1}" -f $_.Status, $_.Name }

$failing = Get-PnpDevice | Where-Object { $_.InstanceId -like 'INTELAUDIO*' -and $_.Status -eq 'Error' }
if ($failing) {
    Write-Host "`nATENCION: aun hay dispositivos INTELAUDIO en error; probablemente requiera REINICIAR." -ForegroundColor Yellow
    Write-Host "Tras reiniciar, vuelve a correr este script o revisa el Administrador de dispositivos."
} else {
    Write-Host "`nListo: sin dispositivos Intel SST en error. Prueba el sonido." -ForegroundColor Green
    Write-Host "Si aun no suena, reinicia y prueba de nuevo (la reenumeracion completa puede pedirla)."
}
