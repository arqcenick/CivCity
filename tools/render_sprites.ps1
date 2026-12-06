# Renders every building sprite into art/buildings/ and a style preview into art/preview.png.
# Uses art/models/<id>.glb when present, otherwise the procedural placeholder.
# Blender: $env:BLENDER, else blender on PATH, else the newest install under Program Files / Steam.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

$buildings = [ordered]@{ hut = 1; house = 1; shrine = 1; granary = 2; hall = 2
    herbalist = 1; levee = 1; watermill = 1; windmill = 1; monastery = 2; university = 2; forum = 3; castle = 3; cathedral = 3 }

function Find-Blender {
    if ($env:BLENDER) {
        if (Test-Path $env:BLENDER) { return $env:BLENDER }
        throw "BLENDER=$env:BLENDER does not exist"
    }
    $onPath = Get-Command blender -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    $candidates = @()
    foreach ($dir in @("$env:ProgramFiles\Blender Foundation", "${env:ProgramFiles(x86)}\Steam\steamapps\common\Blender",
                       "$env:ProgramFiles\Steam\steamapps\common\Blender")) {
        if (Test-Path $dir) { $candidates += Get-ChildItem $dir -Recurse -Depth 2 -Filter blender.exe }
    }
    if (-not $candidates) { throw 'blender.exe not found: set $env:BLENDER to its path' }
    return ($candidates | Sort-Object { $_.VersionInfo.FileVersionRaw } -Descending | Select-Object -First 1).FullName
}

$blender = Find-Blender
Write-Host "Blender: $blender"
$script = Join-Path $PSScriptRoot 'blender\render_sprite.py'
foreach ($id in $buildings.Keys) {
    $glb = Join-Path $root "art\models\$id.glb"
    $model = if (Test-Path $glb) { $glb } else { "placeholder:$id" }
    $out = Join-Path $root "art\buildings\$id.png"
    & $blender -b --factory-startup --python-exit-code 1 -P $script -- $model $out $buildings[$id] |
        Where-Object { "$_" -match 'render_sprite:|Error|Traceback|^\s+File ' } | ForEach-Object { Write-Host "$_" }
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $out)) { throw "render failed for $id" }
}
$specs = ($buildings.Keys | ForEach-Object { "$($_):$($buildings[$_])" }) -join ','
& $blender -b --factory-startup --python-exit-code 1 -P (Join-Path $PSScriptRoot 'blender\make_preview.py') -- (Join-Path $root 'art') $specs |
    Where-Object { "$_" -match 'make_preview:|Error|Traceback' } | ForEach-Object { Write-Host "$_" }
