param(
    [Parameter(Mandatory = $true)]
    [string]$BlendFile,

    [Parameter(Mandatory = $true)]
    [string]$Output,

    [string]$Frames = "1",
    [int]$Step = 1,
    [int]$Size = 96,
    [int]$CharHeight = 58,
    [int]$BottomMargin = 2,
    [double]$Yaw = 20.0,
    [string]$YawSweep = "",
    [int]$Outline = 1,
    [double]$AlphaCutoff = 0.5,
    [int]$ColorLevels = 0,
    [int]$PreviewScale = 0
)

$ErrorActionPreference = "Stop"

$blender = $null
$cmd = Get-Command "blender" -ErrorAction SilentlyContinue
if ($cmd) {
    $blender = $cmd.Source
}
if (-not $blender -and (Test-Path "C:\Program Files\Blender Foundation")) {
    $found = Get-ChildItem "C:\Program Files\Blender Foundation" -Filter "blender.exe" -Recurse |
        Sort-Object FullName -Descending |
        Select-Object -First 1
    if ($found) {
        $blender = $found.FullName
    }
}
if (-not $blender) {
    throw "Blender executable not found. Install Blender 4.5+ or add blender.exe to PATH."
}

$pyScript = Join-Path $PSScriptRoot "render_pixel_spritesheet.py"
$argsList = @(
    "--background",
    "--factory-startup",
    "--python-exit-code", "1",
    $BlendFile,
    "--python",
    $pyScript,
    "--",
    "--output", $Output,
    "--frames", $Frames,
    "--step", "$Step",
    "--size", "$Size",
    "--char-height", "$CharHeight",
    "--bottom-margin", "$BottomMargin",
    "--yaw", "$Yaw",
    "--outline", "$Outline",
    "--alpha-cutoff", "$AlphaCutoff",
    "--color-levels", "$ColorLevels",
    "--preview-scale", "$PreviewScale"
)

if ($YawSweep -ne "") {
    $argsList += @("--yaw-sweep", $YawSweep)
}

& $blender @argsList
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
