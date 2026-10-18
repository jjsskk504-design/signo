# Rebuilds the web app and packs it into docs/prototype.html, one file that
# opens by double-clicking:
#   powershell -ExecutionPolicy Bypass -File tool/update_prototype.ps1
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot

# Flutter's tools break on the project's non-ASCII path; build from a drive letter.
if (-not (Test-Path 'S:\pubspec.yaml')) { subst S: $project }
$flutter = Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat'
Push-Location 'S:\'
try {
  & $flutter build web --release
  if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed.' }
  & node tool/build_prototype.mjs
  if ($LASTEXITCODE -ne 0) { throw 'Packing docs/prototype.html failed.' }
} finally { Pop-Location }
