# Instala, abre, atualiza com o app aberto e desinstala o DeskWeb, conferindo cada passo. Usado pela CI.
# Uso: powershell -ExecutionPolicy Bypass -File testar-instalador.ps1 -Setup DeskWeb-0.32.2-setup.exe
# Recusa rodar onde o DeskWeb já está instalado, para não remover o de ninguém.
param([Parameter(Mandatory)][string]$Setup)
$ErrorActionPreference = 'Stop'

$app = "$env:LOCALAPPDATA\Programs\DeskWeb"
$shortcut = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\DeskWeb.lnk"
$entry = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\DeskWeb'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$log = "$env:LOCALAPPDATA\app.deskweb.desktop\logs\deskweb.log"
$settings = "$env:APPDATA\app.deskweb.desktop"

function Confirm-That([string]$What, [bool]$Ok) {
    if (-not $Ok) { throw "falhou: $What" }
    Write-Output "ok: $What"
}
function Install {
    $process = Start-Process $Setup '/S' -Wait -PassThru
    Confirm-That "instalador terminou com 0 (veio $($process.ExitCode))" ($process.ExitCode -eq 0)
    Confirm-That 'app, atalho e registro no lugar' ((Test-Path "$app\deskweb.exe") -and (Test-Path $shortcut) -and (Test-Path $entry))
}
function Open-App {
    $process = Start-Process "$app\deskweb.exe" -PassThru
    Start-Sleep 10
    Confirm-That 'app continua aberto depois de 10 s' (-not $process.HasExited)
}

$Setup = (Resolve-Path $Setup).Path
if ((Test-Path $entry) -or (Get-Process deskweb -ErrorAction SilentlyContinue)) { throw 'O DeskWeb já está instalado ou aberto aqui.' }

try {
    Install
    Open-App
    Confirm-That 'registro do app gravado' (Test-Path $log)
    New-Item $settings -ItemType Directory -Force | Out-Null
    New-Item "$settings\teste-da-ci.txt" -Force | Out-Null
    if (-not (Test-Path $run)) { New-Item $run | Out-Null }
    Set-ItemProperty $run DeskWeb "`"$app\deskweb.exe`""

    Install # por cima, com o app aberto
    Open-App

    # Como o "Atualizar agora": fecha o app, instala e abre de novo. Sem -Wait, que esperaria também o app reaberto.
    $before = @(Get-Process deskweb).Id
    (Start-Process $Setup '/S /REABRIR' -PassThru).WaitForExit()
    Start-Sleep 10
    $after = @(Get-Process deskweb -ErrorAction SilentlyContinue).Id
    Confirm-That 'app reaberto pela atualização' ($after -and -not ($after | Where-Object { $before -contains $_ }))

    Start-Process "$app\uninstall.exe" '/S' -Wait
    # O desinstalador continua numa cópia temporária depois que o primeiro processo termina.
    for ($i = 0; $i -lt 20 -and (Test-Path $entry); $i++) { Start-Sleep 1 }
    Start-Sleep 1
    Confirm-That 'app fechado' (-not (Get-Process deskweb -ErrorAction SilentlyContinue))
    Confirm-That 'pasta, atalho e registro removidos' (-not ((Test-Path $app) -or (Test-Path $shortcut) -or (Test-Path $entry)))
    Confirm-That 'início automático removido' (-not (Get-ItemProperty $run).PSObject.Properties['DeskWeb'])
    Confirm-That 'dados da pessoa mantidos' (Test-Path "$settings\teste-da-ci.txt")
}
finally {
    Remove-Item "$settings\teste-da-ci.txt" -ErrorAction SilentlyContinue
    if (Test-Path $log) { Write-Output '--- registro do app'; Get-Content $log -Encoding UTF8 -Tail 20 }
}
