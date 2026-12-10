param(
    [Parameter(Mandatory = $true)]
    [string]$BlendFile,

    [Parameter(Mandatory = $true)]
    [string]$Output,

    [string]$Frames = "1",
    [int]$Step = 1,
    [int]$Size = 96,
    [int]$CharHeight = 68,
    [int]$BottomMargin = 3,
    [double]$Yaw = 20.0,
    [string]$YawSweep = "",
    [int]$Outline = 1,
    [double]$AlphaCutoff = 0.5,
    [int]$ColorLevels = 0,
    [int]$PreviewScale = 0,
    [string]$FbxMotion = "",
    [int]$TargetFrames = 0,
    [string]$NormalOutput = "",
    [string]$JsonOutput = "",
    [switch]$Trim,
    [int]$TrimMargin = 0,
    [int]$AtlasMaxWidth = 512,
    [int]$Padding = 1,
    [string]$AnimName = "run",
    [double]$AnimFps = 25.0,
    [switch]$NoLoop,
    [switch]$NoInnerOutline,
    [switch]$KeepRimLight,
    [switch]$NoInPlace,
    [switch]$UnlockHair,
    [switch]$FlipX,
    [string]$MaxHipZ = "",
    [string]$FrameList = "",
    [string]$BlendToFbx = "",
    [string]$BlendViaFbx = "",
    [double]$BlendFromFrame = 1.0,
    [double]$BlendToFrame = 1.0,
    [string]$BlendToFrameEnd = "",
    [int]$BlendFrames = 4,
    [string]$BlendAlphas = "",
    [double]$ArmAbductionDeg = 0.0,
    [double]$BlendFromArmAbductionDeg = 0.0,
    [double]$BlendToArmAbductionDeg = 0.0,
    [double]$TorsoPitchDeg = 0.0,
    [double]$BlendFromTorsoPitchDeg = 0.0,
    [double]$BlendToTorsoPitchDeg = 0.0,
    [switch]$HideKnives,
    [int]$GifFps = 0,
    [string]$GifOutput = ""
)

$ErrorActionPreference = "Stop"

$cleanupPreview = $false
if ($GifFps -gt 0 -and $Trim -and $PreviewScale -le 1) {
    $PreviewScale = 4
    $cleanupPreview = $true
}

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
if ($FbxMotion -ne "") {
    $argsList += @("--fbx", $FbxMotion)
}
if ($TargetFrames -gt 0) {
    $argsList += @("--target-frames", "$TargetFrames")
}
if ($NormalOutput -ne "") {
    $argsList += @("--normal-output", $NormalOutput)
}
if ($JsonOutput -ne "") {
    $argsList += @("--json-output", $JsonOutput)
}
if ($Trim) {
    $argsList += @("--trim", "--atlas-max-width", "$AtlasMaxWidth", "--padding", "$Padding")
    if ($TrimMargin -gt 0) {
        $argsList += @("--trim-margin", "$TrimMargin")
    }
}
$argsList += @("--anim-name", $AnimName, "--anim-fps", "$AnimFps")
if ($NoLoop) {
    $argsList += "--no-loop"
}
if ($NoInnerOutline) {
    $argsList += "--no-inner-outline"
}
if ($KeepRimLight) {
    $argsList += "--keep-rim-light"
}
if ($NoInPlace) {
    $argsList += "--no-in-place"
}
if ($UnlockHair) {
    $argsList += "--unlock-hair"
}
if ($FlipX) {
    $argsList += "--flip-x"
}
if ($MaxHipZ -ne "") {
    $argsList += @("--max-hip-z", $MaxHipZ)
}
if ($FrameList -ne "") {
    $argsList += @("--frame-list", $FrameList)
}
if ($BlendToFbx -ne "") {
    $argsList += @(
        "--blend-to-fbx", $BlendToFbx,
        "--blend-from-frame", "$BlendFromFrame",
        "--blend-to-frame", "$BlendToFrame",
        "--blend-frames", "$BlendFrames",
        "--blend-from-arm-abduction-deg", "$BlendFromArmAbductionDeg",
        "--blend-to-arm-abduction-deg", "$BlendToArmAbductionDeg",
        "--blend-from-torso-pitch-deg", "$BlendFromTorsoPitchDeg",
        "--blend-to-torso-pitch-deg", "$BlendToTorsoPitchDeg"
    )
    if ($BlendToFrameEnd -ne "") {
        $argsList += @("--blend-to-frame-end", $BlendToFrameEnd)
    }
    if ($BlendAlphas -ne "") {
        $argsList += @("--blend-alphas", $BlendAlphas)
    }
    if ($BlendViaFbx -ne "") {
        $argsList += @("--blend-via-fbx", $BlendViaFbx)
    }
}
if ([Math]::Abs($ArmAbductionDeg) -gt 0.0001) {
    $argsList += @("--arm-abduction-deg", "$ArmAbductionDeg")
}
if ([Math]::Abs($TorsoPitchDeg) -gt 0.0001) {
    $argsList += @("--torso-pitch-deg", "$TorsoPitchDeg")
}
if ($HideKnives) {
    $argsList += "--hide-knives"
}

& $blender @argsList
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

if ($GifFps -gt 0) {
    $gifScale = [Math]::Max($PreviewScale, 4)
    $durationMs = [Math]::Max(16, [int][Math]::Round(1000.0 / $GifFps))
    $outDir = Split-Path -Parent $Output
    $outStem = [System.IO.Path]::GetFileNameWithoutExtension($Output)
    $outExt = [System.IO.Path]::GetExtension($Output)
    $gifSrc = if ($PreviewScale -gt 1) { Join-Path $outDir ($outStem + "_" + $PreviewScale + "x" + $outExt) } else { $Output }
    $gifOutPath = if ($GifOutput -ne "") { $GifOutput } else { Join-Path $outDir ($outStem + "_preview.gif") }
    $gifTargetPx = $Size * $gifScale
    $tmpPy = Join-Path ([System.IO.Path]::GetTempPath()) ("make_gif_" + [guid]::NewGuid().ToString("N") + ".py")
    $pyCode = @"
import os
from PIL import Image

sheet = Image.open(r'$gifSrc').convert('RGBA')
w, h = sheet.size
count = max(1, w // h)
target_px = $gifTargetPx
p_frames = []
for i in range(count):
    crop = sheet.crop((i * h, 0, (i + 1) * h, h))
    up = crop if h == target_px else crop.resize((target_px, target_px), Image.NEAREST)
    alpha = up.getchannel('A')
    q = up.convert('RGB').quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    pal = q.getpalette()[:255 * 3]
    new_pal = [0, 0, 0] + pal
    raw = q.tobytes()
    a_bytes = alpha.tobytes()
    out_bytes = bytes(0 if a_bytes[k] < 128 else raw[k] + 1 for k in range(len(raw)))
    pf = Image.frombytes('P', up.size, out_bytes)
    pf.putpalette(new_pal)
    pf.info['transparency'] = 0
    p_frames.append(pf)

out_gif = r'$gifOutPath'
out_parent = os.path.dirname(os.path.abspath(out_gif))
if out_parent:
    os.makedirs(out_parent, exist_ok=True)
p_frames[0].save(
    out_gif,
    save_all=True,
    append_images=p_frames[1:],
    duration=$durationMs,
    loop=0,
    disposal=2,
    transparency=0,
)
print('GIF SAVED:', os.path.abspath(out_gif), f'({target_px}x{target_px}, frames={len(p_frames)}, fps=$GifFps)')
"@
    try {
        [System.IO.File]::WriteAllText($tmpPy, $pyCode, [System.Text.UTF8Encoding]::new($false))
        python $tmpPy
        if ($LASTEXITCODE -ne 0) {
            exit $LASTEXITCODE
        }
    } finally {
        Remove-Item -Force -ErrorAction SilentlyContinue $tmpPy
        if ($cleanupPreview -and (Test-Path $gifSrc)) {
            Remove-Item -Force -ErrorAction SilentlyContinue $gifSrc
        }
    }
}
