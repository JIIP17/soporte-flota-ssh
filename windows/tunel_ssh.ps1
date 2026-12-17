# tunel_ssh.ps1 - abre un túnel SSH a un equipo a través de un host de salto
# (bastión) con PuTTY/plink y Pageant, ejecuta un comando (o abre una sesión
# interactiva) y cierra el túnel al terminar.
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File windows\tunel_ssh.ps1 `
#       -Salto operador@bastion.example.com -Equipo 192.0.2.10 -Usuario operador `
#       -Clave "$env:USERPROFILE\.ssh\id_ed25519.ppk" -Comando "ls /var/log"

param(
    [Parameter(Mandatory = $true)][string]$Salto,     # usuario@bastion
    [Parameter(Mandatory = $true)][string]$Equipo,    # IP o nombre del equipo
    [Parameter(Mandatory = $true)][string]$Usuario,   # usuario en el equipo
    [string]$Clave = (Join-Path $env:USERPROFILE ".ssh\id_ed25519.ppk"),
    [string]$Pageant = "C:\Program Files\PuTTY\pageant.exe",
    [string]$Plink = "plink.exe",
    [int]$PuertoLocal = 2222,
    [string]$Comando = ""                             # vacío = sesión interactiva
)

# --- Pageant con la clave cargada ---
if (-not (Get-Process -Name pageant -ErrorAction SilentlyContinue)) {
    if (-not (Test-Path $Clave)) { throw "No existe la clave: $Clave" }
    Start-Process -FilePath $Pageant -ArgumentList "`"$Clave`"" -WindowStyle Hidden
    Start-Sleep -Milliseconds 600
}

# --- Túnel local -> equipo a través del bastión ---
$argsTunel = @("-ssh", "-agent", "-batch", "-N", "-L", "${PuertoLocal}:${Equipo}:22", $Salto)
$tunel = Start-Process -FilePath $Plink -ArgumentList $argsTunel -NoNewWindow -PassThru
Start-Sleep -Seconds 1

try {
    $base = @("-ssh", "-agent", "-P", $PuertoLocal, "$Usuario@localhost")
    if ($Comando) {
        & $Plink @base -batch $Comando
    } else {
        & $Plink @base
    }
}
finally {
    if ($tunel -and -not $tunel.HasExited) {
        $tunel.Kill()
        $tunel.WaitForExit()
    }
}
