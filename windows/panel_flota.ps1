# panel_flota.ps1 - panel Windows Forms para operar la flota desde Windows.
# Ejecuta los scripts bash del repo dentro de WSL (la configuración y las
# claves SSH se toman del lado de WSL: config.env y ~/.ssh).
#
# Uso:  powershell -ExecutionPolicy Bypass -File windows\panel_flota.ps1

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$raizRepo = Split-Path -Parent $PSScriptRoot

function ConvertTo-RutaWsl([string]$ruta) {
    $r = $ruta -replace '\\', '/'
    if ($r -match '^([A-Za-z]):(.*)$') {
        return "/mnt/" + $Matches[1].ToLower() + $Matches[2]
    }
    return $r
}
$scriptsWsl = (ConvertTo-RutaWsl $raizRepo) + "/scripts"

function Test-IdEquipo([string]$id) {
    return $id -match '^[A-Za-z0-9_-]+$'
}

function Start-ScriptWsl([string]$script, [string[]]$argumentos) {
    $args2 = ($argumentos | ForEach-Object { "'$_'" }) -join ' '
    Start-Process -FilePath "powershell.exe" `
        -ArgumentList "-NoExit -Command wsl bash '$scriptsWsl/$script' $args2" `
        -WorkingDirectory $raizRepo
}

# --- Ventana principal ---
$form = New-Object System.Windows.Forms.Form
$form.Text = "Soporte de flota"
$form.Size = New-Object System.Drawing.Size(420, 260)
$form.StartPosition = "CenterScreen"
$form.BackColor = "#f0f0f0"
$form.MaximizeBox = $false

$label = New-Object System.Windows.Forms.Label
$label.Text = "Número de equipo:"
$label.Location = New-Object System.Drawing.Point(20, 20)
$form.Controls.Add($label)

$textbox = New-Object System.Windows.Forms.TextBox
$textbox.Location = New-Object System.Drawing.Point(160, 18)
$textbox.Size = New-Object System.Drawing.Size(200, 25)
$form.Controls.Add($textbox)

$estado = New-Object System.Windows.Forms.Label
$estado.Text = "Listo."
$estado.Location = New-Object System.Drawing.Point(20, 200)
$estado.Size = New-Object System.Drawing.Size(380, 20)
$estado.ForeColor = "DarkGreen"
$form.Controls.Add($estado)

function Get-IdValido {
    $id = $textbox.Text.Trim()
    if (-not (Test-IdEquipo $id)) {
        [System.Windows.Forms.MessageBox]::Show("Escribe un número de equipo válido.") | Out-Null
        return $null
    }
    return $id
}

# Reiniciar
$btnReiniciar = New-Object System.Windows.Forms.Button
$btnReiniciar.Text = "Reiniciar"
$btnReiniciar.Location = New-Object System.Drawing.Point(20, 60)
$btnReiniciar.Size = New-Object System.Drawing.Size(150, 40)
$btnReiniciar.Add_Click({
    $id = Get-IdValido; if (-not $id) { return }
    $estado.Text = "Reiniciando $id... (se abrió otra ventana)"
    Start-ScriptWsl "reiniciar.bash" @($id)
})
$form.Controls.Add($btnReiniciar)

# Detener tarea
$btnDetener = New-Object System.Windows.Forms.Button
$btnDetener.Text = "Detener tarea"
$btnDetener.Location = New-Object System.Drawing.Point(200, 60)
$btnDetener.Size = New-Object System.Drawing.Size(150, 40)
$btnDetener.Add_Click({
    $id = Get-IdValido; if (-not $id) { return }
    $estado.Text = "Orden de detener enviada a $id."
    Start-ScriptWsl "detener_tarea.bash" @($id)
})
$form.Controls.Add($btnDetener)

# Descargas con rango de tiempo -> segunda ventana
$btnDescargas = New-Object System.Windows.Forms.Button
$btnDescargas.Text = "Descargar registros..."
$btnDescargas.Location = New-Object System.Drawing.Point(20, 120)
$btnDescargas.Size = New-Object System.Drawing.Size(330, 40)
$btnDescargas.Add_Click({
    $id = Get-IdValido; if (-not $id) { return }

    $f2 = New-Object System.Windows.Forms.Form
    $f2.Text = "Rango de tiempo - equipo $id"
    $f2.Size = New-Object System.Drawing.Size(420, 220)
    $f2.StartPosition = "CenterParent"

    $l1 = New-Object System.Windows.Forms.Label
    $l1.Text = "Inicio (AAAA_MM_DD-HH_MM):"
    $l1.Location = New-Object System.Drawing.Point(20, 20)
    $l1.Size = New-Object System.Drawing.Size(180, 20)
    $f2.Controls.Add($l1)
    $tInicio = New-Object System.Windows.Forms.TextBox
    $tInicio.Location = New-Object System.Drawing.Point(200, 18)
    $tInicio.Size = New-Object System.Drawing.Size(180, 25)
    $tInicio.Text = (Get-Date -Format "yyyy_MM_dd-HH_mm")
    $f2.Controls.Add($tInicio)

    $l2 = New-Object System.Windows.Forms.Label
    $l2.Text = "Fin (AAAA_MM_DD-HH_MM):"
    $l2.Location = New-Object System.Drawing.Point(20, 60)
    $l2.Size = New-Object System.Drawing.Size(180, 20)
    $f2.Controls.Add($l2)
    $tFin = New-Object System.Windows.Forms.TextBox
    $tFin.Location = New-Object System.Drawing.Point(200, 58)
    $tFin.Size = New-Object System.Drawing.Size(180, 25)
    $tFin.Text = (Get-Date -Format "yyyy_MM_dd-HH_mm")
    $f2.Controls.Add($tFin)

    $acciones = @(
        @{ Texto = "Log CAN";  Script = "descargar_can.bash";        X = 20 },
        @{ Texto = "Snapshot"; Script = "snapshot_diagnostico.bash"; X = 220 }
    )
    foreach ($a in $acciones) {
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $a.Texto
        $b.Location = New-Object System.Drawing.Point($a.X, 110)
        $b.Size = New-Object System.Drawing.Size(160, 40)
        $b.Tag = @{ Script = $a.Script; Id = $id }
        $b.Add_Click({
            param($sender, $e)
            $info = $sender.Tag
            $ini = $tInicio.Text.Trim()
            $fin = $tFin.Text.Trim()
            $formato = '^\d{4}_\d{2}_\d{2}-\d{2}_\d{2}$'
            if (($ini -notmatch $formato) -or ($fin -notmatch $formato)) {
                [System.Windows.Forms.MessageBox]::Show("Usa el formato AAAA_MM_DD-HH_MM.") | Out-Null
                return
            }
            Start-ScriptWsl $info.Script @($info.Id, $ini, $fin)
            $estado.Text = "Descarga lanzada para $($info.Id)."
        })
        $f2.Controls.Add($b)
    }
    [void]$f2.ShowDialog()
})
$form.Controls.Add($btnDescargas)

[void]$form.ShowDialog()
