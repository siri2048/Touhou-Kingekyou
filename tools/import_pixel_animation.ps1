param(
    [string]$Dir = "res://assets/characters/sakuya",
    [string]$Json = "",
    [string]$Library = "res://assets/characters/sakuya/sakuya_animations.tres",
    [string]$SpriteNode = "Sprite",
    [switch]$SkipImport
)

$ErrorActionPreference = "Stop"

$projectDir = Split-Path -Parent $PSScriptRoot
$godot = $null
$steamGodot = "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
if (Test-Path $steamGodot) {
    $godot = $steamGodot
} else {
    $cmd = Get-Command "godot" -ErrorAction SilentlyContinue
    if ($cmd) {
        $godot = $cmd.Source
    }
}
if (-not $godot) {
    throw "Godot 4 executable not found."
}

$importLog = Join-Path ([System.IO.Path]::GetTempPath()) ("godot_import_" + [guid]::NewGuid().ToString("N") + ".log")
$runLog = Join-Path ([System.IO.Path]::GetTempPath()) ("godot_anim_import_" + [guid]::NewGuid().ToString("N") + ".log")

function Test-NeedsGodotAssetImport([string]$resDir) {
    if ($resDir -notmatch '^res://') { return $true }
    $rel = $resDir.Substring(6).Replace('/', '\')
    $fsDir = Join-Path $projectDir $rel
    if (-not (Test-Path $fsDir)) { return $true }
    $pngs = Get-ChildItem -Path $fsDir -Filter "*.png" -File -ErrorAction SilentlyContinue
    foreach ($png in $pngs) {
        $imp = $png.FullName + ".import"
        if (-not (Test-Path $imp)) { return $true }
        if ($png.LastWriteTimeUtc -gt (Get-Item $imp).LastWriteTimeUtc) { return $true }
    }
    return $false
}

try {
    $shouldImport = (-not $SkipImport) -and (Test-NeedsGodotAssetImport $Dir)
    if ($shouldImport) {
        $p1 = Start-Process -FilePath $godot -ArgumentList @("--headless", "--path", $projectDir, "--import", "--quit", "--log-file", $importLog) -PassThru -NoNewWindow
        if (-not $p1.WaitForExit(30000)) {
            Stop-Process -Id $p1.Id -Force -ErrorAction SilentlyContinue
            Write-Warning "Godot --import --quit timed out after 30s; continuing to animation import."
        } elseif ($p1.ExitCode -ne 0) {
            if (Test-Path $importLog) { Get-Content $importLog }
            throw "Godot asset import failed with exit code $($p1.ExitCode)."
        }
    }

    $scriptArgs = @("--headless", "--path", $projectDir, "--script", "res://tools/import_pixel_animation.gd", "--log-file", $runLog, "--", "--library", $Library, "--sprite-node", $SpriteNode)
    if ($Json) {
        $scriptArgs += @("--json", $Json)
    } else {
        $scriptArgs += @("--dir", $Dir)
    }
    $p2 = Start-Process -FilePath $godot -ArgumentList $scriptArgs -Wait -PassThru -NoNewWindow
    if (Test-Path $runLog) {
        Get-Content $runLog
    }
    if ($p2.ExitCode -ne 0) {
        throw "Godot animation importer exited with code $($p2.ExitCode)."
    }
} finally {
    Remove-Item -Force -ErrorAction SilentlyContinue $importLog, $runLog
}
