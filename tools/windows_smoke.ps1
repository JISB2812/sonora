# Instala Sonora como lo haría una persona y comprueba que abre de verdad.
# Uso: pwsh tools/windows_smoke.ps1 -Setup sonora-windows-setup.exe -Out capturas
# Falla si en algún escenario no aparece la ventana o la app se cierra.
param(
  [Parameter(Mandatory)] [string] $Setup,
  [string] $Out = 'capturas-windows',
  [int] $Espera = 45
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $Out | Out-Null
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class Win {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
'@

$app = "$env:LOCALAPPDATA\Programs\Sonora\sonora.exe"
$datos = "$env:APPDATA\com.jisb\sonora"
$fallas = 0

function Capturar($nombre) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $img = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($img)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $img.Save((Join-Path (Resolve-Path $Out) "$nombre.png"))
  $g.Dispose(); $img.Dispose()
}

function Cerrar {
  Get-Process sonora -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Sleep 2
}

function Probar($nombre) {
  $t = [Diagnostics.Stopwatch]::StartNew()
  $p = Start-Process $app -PassThru
  [void]$p.Handle
  $visible = $null
  while ($t.Elapsed.TotalSeconds -lt $Espera -and -not $p.HasExited) {
    $h = [Win]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Sonora')
    if ($h -ne [IntPtr]::Zero -and [Win]::IsWindowVisible($h)) {
      $visible = [math]::Round($t.Elapsed.TotalSeconds, 1)
      [void][Win]::SetForegroundWindow($h)
      break
    }
    Start-Sleep -Milliseconds 200
  }
  # Sigue viva un rato después de mostrarse (no «aparece y se cierra»).
  if ($visible) { Start-Sleep 12 }
  $p.Refresh()
  Capturar $nombre
  if ($p.HasExited) {
    $script:fallas++
    Write-Output "::error title=Windows $nombre::la app se cerró con código $($p.ExitCode)"
  } elseif (-not $visible) {
    $script:fallas++
    Write-Output "::error title=Windows $nombre::el proceso vive pero la ventana nunca aparece (${Espera} s)"
  } else {
    $mem = [int]($p.WorkingSet64/1MB)
    Write-Output "::notice title=Windows $nombre::ventana visible en $visible s; memoria $mem MB"
    # Presupuesto (plan 2 · 12.33): aviso, no frena la versión.
    if ($visible -gt 10) { Write-Output "::warning title=Windows $nombre::tardó $visible s en mostrar la ventana (presupuesto 10 s)" }
    if ($mem -gt 350) { Write-Output "::warning title=Windows $nombre::usa $mem MB (presupuesto 350 MB)" }
  }
  # Cerrar la ventana como una persona: tiene que apagarse en orden, soltar el
  # puerto y anotar que terminó bien.
  if (-not $p.HasExited) {
    [void]$p.CloseMainWindow()
    if (-not $p.WaitForExit(15000)) {
      $script:fallas++
      Write-Output "::error title=Windows $nombre::no se cerró en 15 s"
    } elseif (Get-NetTCPConnection -LocalPort 47813 -State Listen -ErrorAction SilentlyContinue) {
      $script:fallas++
      Write-Output "::error title=Windows $nombre::el puerto 47813 quedó tomado"
    }
  }
  $log = "$datos\sonora.jsonl"
  if (Test-Path $log) {
    $fs = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
    $txt = (New-Object IO.StreamReader $fs).ReadToEnd(); $fs.Close()
    if ($txt -notmatch 'cierre ordenado') {
      $script:fallas++
      Write-Output "::error title=Windows $nombre::no hubo cierre ordenado"
    }
    $fin = ($txt -split "`n" | Select-Object -Last 14) -join '%0A'
    Write-Output "::notice title=Registro $nombre::$fin"
  }
  Cerrar
}

$i = Start-Process $Setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/LOG=instalador.log' -PassThru
# -Wait esperaría también a Sonora, que el instalador deja abierta.
[void]$i.Handle
if (-not $i.WaitForExit(180000)) { Write-Output '::error::El instalador no terminó en 3 minutos'; exit 1 }
if ($i.ExitCode -ne 0) { Write-Output "::error::El instalador terminó con código $($i.ExitCode)"; exit 1 }
if (-not (Test-Path $app)) { Write-Output "::error::El instalador no dejó $app"; exit 1 }
# El instalador reabre Sonora; reinstalar encima con ella abierta es lo que
# hace una actualización.
Start-Sleep 8
$i = Start-Process $Setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -PassThru
[void]$i.Handle
if (-not $i.WaitForExit(180000) -or $i.ExitCode -ne 0) { Write-Output "::error::No se pudo instalar encima de una Sonora abierta"; exit 1 }
Start-Sleep 5
Cerrar
Remove-Item -Recurse -Force $datos -ErrorAction SilentlyContinue

Probar '1-primera-vez'
# Al cerrarla anota el tamaño y el lugar de la ventana para la próxima vez.
if (-not (Get-ItemProperty 'HKCU:\Software\Sonora' -Name WindowPlacement -ErrorAction SilentlyContinue)) {
  $fallas++
  Write-Output '::error title=Windows ventana::no se guardó el tamaño de la ventana al cerrar'
}
Probar '2-segunda-vez'

# Un apagón o un cierre forzado deja los ajustes llenos de ceros.
[IO.File]::WriteAllBytes("$datos\shared_preferences.json", (New-Object byte[] 512))
Probar '3-ajustes-danados'

# Base de datos y claves cifradas dañadas.
Get-ChildItem $datos -Filter 'sonora.db*' | Remove-Item -Force
[IO.File]::WriteAllBytes("$datos\sonora.db", [Text.Encoding]::UTF8.GetBytes('esto no es una base' * 200))
Get-ChildItem $datos -Filter '*.secure' | ForEach-Object { [IO.File]::WriteAllBytes($_.FullName, (New-Object byte[] 64)) }
Probar '4-datos-danados'

# Dos clics seguidos: la segunda espera a que la primera muestre su ventana,
# la trae al frente y se cierra sola. Dos a la vez pelean por los archivos.
$a = Start-Process $app -PassThru
Start-Sleep -Milliseconds 300
$b = Start-Process $app -PassThru
[void]$a.Handle; [void]$b.Handle
if (-not $b.WaitForExit(20000)) {
  $fallas++
  Write-Output '::error title=Windows 5-doble-clic::quedaron dos Sonora abiertas'
} elseif ($a.HasExited) {
  $fallas++
  Write-Output "::error title=Windows 5-doble-clic::la primera se cerró con código $($a.ExitCode)"
} else {
  Write-Output '::notice title=Windows 5-doble-clic::una sola Sonora, la segunda se cerró sola'
}
Cerrar

if ($fallas) { exit 1 }
