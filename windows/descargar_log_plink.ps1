# descargar_log_plink.ps1 - descargador de logs con interfaz, solo Windows
# (PuTTY: plink.exe y pscp.exe en el PATH). No necesita WSL.
#
# Autenticación: clave cargada en Pageant (-agent). No se usan contraseñas.
# Opcionalmente pasa por un host de salto (bastión) para llegar a los equipos.
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File windows\descargar_log_plink.ps1 `
#       -Usuario operador -Inventario C:\ruta\vehiculos.txt [-Salto operador@bastion.example.com]

param(
    [Parameter(Mandatory = $true)][string]$Usuario,
    [string]$Inventario = (Join-Path (Split-Path -Parent $PSScriptRoot) "vehiculos.txt"),
    [string]$Salto = "",                 # usuario@host del bastión, vacío = conexión directa
    [string]$DirLogs = "/var/log/pila",
    [string]$Patron = "*"
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:ipEquipo = $null

function Get-ProxyArgs([string]$ip) {
    if ($Salto) { return @("-proxycmd", "plink.exe -ssh -agent -batch $Salto -nc ${ip}:22") }
    return @()
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "Descargador de logs (plink)"
$form.Size = New-Object System.Drawing.Size(500, 400)
$form.StartPosition = "CenterScreen"

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "Número de equipo:"
$lbl.Location = New-Object System.Drawing.Point(20, 20)
$form.Controls.Add($lbl)

$txtEquipo = New-Object System.Windows.Forms.TextBox
$txtEquipo.Location = New-Object System.Drawing.Point(180, 18)
$txtEquipo.Width = 100
$form.Controls.Add($txtEquipo)

$btnListar = New-Object System.Windows.Forms.Button
$btnListar.Text = "Listar logs"
$btnListar.Location = New-Object System.Drawing.Point(300, 16)
$form.Controls.Add($btnListar)

$lista = New-Object System.Windows.Forms.ListBox
$lista.Location = New-Object System.Drawing.Point(20, 60)
$lista.Size = New-Object System.Drawing.Size(440, 200)
$form.Controls.Add($lista)

$btnBajar = New-Object System.Windows.Forms.Button
$btnBajar.Text = "Descargar seleccionado"
$btnBajar.Location = New-Object System.Drawing.Point(20, 280)
$btnBajar.Size = New-Object System.Drawing.Size(180, 30)
$form.Controls.Add($btnBajar)

$btnListar.Add_Click({
    $id = $txtEquipo.Text.Trim()
    if ($id -notmatch '^[A-Za-z0-9_-]+$') {
        [System.Windows.Forms.MessageBox]::Show("Escribe un número de equipo válido.") | Out-Null
        return
    }
    if (-not (Test-Path $Inventario)) {
        [System.Windows.Forms.MessageBox]::Show("No existe el inventario: $Inventario") | Out-Null
        return
    }
    $script:ipEquipo = Get-Content $Inventario | ForEach-Object {
        $p = $_.Trim() -split '\s+'
        if ($p[0] -eq $id) { $p[1] }
    } | Select-Object -First 1
    if (-not $script:ipEquipo) {
        [System.Windows.Forms.MessageBox]::Show("El equipo $id no está en el inventario.") | Out-Null
        return
    }

    $remoto = "find $DirLogs -maxdepth 1 -mindepth 1 -name '$Patron' -printf '%p||%s\n' | sort"
    $plinkArgs = @("-ssh", "-agent", "-batch") + (Get-ProxyArgs $script:ipEquipo) +
                 @("-l", $Usuario, $script:ipEquipo, $remoto)
    $lineas = & plink.exe @plinkArgs

    $lista.Items.Clear()
    foreach ($l in $lineas) {
        $ruta, $bytes = $l -split '\|\|'
        if (-not $ruta) { continue }
        $mb = [math]::Round([double]$bytes / 1MB, 2)
        [void]$lista.Items.Add("$ruta ($mb MB)")
    }
    if ($lista.Items.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show("No hay logs que coincidan.") | Out-Null
    }
})

$btnBajar.Add_Click({
    if ($lista.SelectedIndex -lt 0 -or -not $script:ipEquipo) {
        [System.Windows.Forms.MessageBox]::Show("Lista los logs y elige uno.") | Out-Null
        return
    }
    $id = $txtEquipo.Text.Trim()
    $destino = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "$(Get-Date -Format MMdd)\$id-log\principal"
    New-Item -ItemType Directory -Path $destino -Force | Out-Null

    $archivo = ($lista.SelectedItem -split ' \(')[0]
    $pscpArgs = @("-agent", "-batch") + (Get-ProxyArgs $script:ipEquipo) +
                @("-l", $Usuario, "${script:ipEquipo}:$archivo", "$destino\")
    & pscp.exe @pscpArgs

    if ($LASTEXITCODE -eq 0) {
        [System.Windows.Forms.MessageBox]::Show("Descarga completa.`nGuardado en: $destino") | Out-Null
    } else {
        [System.Windows.Forms.MessageBox]::Show("Falló la descarga (código $LASTEXITCODE).") | Out-Null
    }
})

[void]$form.ShowDialog()
