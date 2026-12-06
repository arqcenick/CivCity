# Exports the Web build and force-pushes it to the gh-pages branch, which GitHub Pages serves.
# Usage: powershell -File tools/deploy_web.ps1   (set $env:GODOT to override the Godot path)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*\Godot_v4.7*_console.exe" | Select-Object -First 1).FullName
}
$out = Join-Path $root 'build\web'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory $out | Out-Null
& $godot --headless --path $root --export-release Web "$out\index.html"
if ($LASTEXITCODE -ne 0) { throw "Godot web export failed" }
New-Item "$out\.nojekyll" -ItemType File | Out-Null
$remote = git -C $root remote get-url origin
git -C $out init -q -b gh-pages
git -C $out add -A
git -C $out commit -q -m "Deploy web build" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git -C $out push -f $remote gh-pages
if ($LASTEXITCODE -ne 0) { throw "push to gh-pages failed" }
