# Refreshes web/preview.html with the app as it is now:
#   powershell -ExecutionPolicy Bypass -File tool/update_preview.ps1
# Renders the real app's screens (test/screenshots), turns every shot the page
# shows as preview_img/<name>.jpg into a JPEG and stamps the page's date.
# Pass -SkipRender to only convert the shots already rendered.
param([switch]$SkipRender)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$project = Split-Path -Parent $PSScriptRoot
$page = Join-Path $project 'web\preview.html'
$out = Join-Path $project 'web\preview_img'
$shots = Join-Path $project 'test\screenshots\shots'

if (-not $SkipRender) {
  # Flutter's tools break on the project's non-ASCII path; run from a drive letter.
  if (-not (Test-Path 'S:\pubspec.yaml')) { subst S: $project }
  $flutter = Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat'
  Push-Location 'S:\'
  try {
    & $flutter test test/screenshots --update-goldens --dart-define=SCREENSHOTS=true
    if ($LASTEXITCODE -ne 0) { throw 'Rendering the screens failed.' }
  } finally { Pop-Location }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$html = [IO.File]::ReadAllText($page, $utf8)
$jpeg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$quality = New-Object Drawing.Imaging.EncoderParameters(1)
$quality.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]84)

$names = [regex]::Matches($html, 'preview_img/([0-9A-Za-z_]+)\.jpg') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
$missing = @()
foreach ($name in $names) {
  $png = Join-Path $shots "$name.png"
  if (-not (Test-Path $png)) { $missing += $name; continue }
  $image = [Drawing.Image]::FromFile($png)
  try { $image.Save((Join-Path $out "$name.jpg"), $jpeg, $quality) } finally { $image.Dispose() }
}

$stamp = Get-Date -Format 'yyyy-MM-dd HH:mm'
$html = [regex]::Replace($html, '(<!--updated-->).*?(<!--/updated-->)', "`${1}$stamp`${2}")
[IO.File]::WriteAllText($page, $html, $utf8)

Write-Host "Updated $($names.Count - $missing.Count) screens in web/preview.html ($stamp)."
if ($missing) { Write-Warning "No rendered shot for: $($missing -join ', ')" }
