param(
  [string]$Tag = 'test',
  [string]$Notes = '',
  [switch]$Official
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path '.env.json')) {
  throw 'Missing .env.json. Copy .env.example.json and fill SUPABASE_URL & SUPABASE_PUBLISHABLE_KEY.'
}
if (-not (Test-Path 'android/key.properties')) {
  throw 'Missing android/key.properties. Release keystore is required so updates keep the same signature.'
}

$versionLine = Get-Content 'pubspec.yaml' | Where-Object { $_ -match '^version:\s*(.+)$' } | Select-Object -First 1
if (-not $versionLine) {
  throw 'Could not find version field in pubspec.yaml.'
}
$rawVersion = ($versionLine -replace '^version:\s*', '').Trim()
$releaseTitle = "RecallDeck $Tag (v$rawVersion)"
$isPrerelease = ($Tag -eq 'test') -and (-not $Official)

$ghCmd = 'gh'
$pluginGh = Join-Path $HOME '.gemini\config\plugins\github\skills\github\scripts\gh.cmd'
if (-not (Get-Command gh -ErrorAction SilentlyContinue) -and (Test-Path $pluginGh)) {
  $ghCmd = $pluginGh
}

Write-Output "=== Building signed release APK for $releaseTitle ==="
flutter build apk --release --dart-define-from-file=.env.json
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

$apkDir = 'build/app/outputs/flutter-apk'
$sourceApk = Join-Path $apkDir 'app-release.apk'
$releaseApk = Join-Path $apkDir "RecallDeck-v$rawVersion.apk"
Copy-Item -Force -Path $sourceApk -Destination $releaseApk

$exists = $false
try {
  & $ghCmd release view $Tag 1>$null 2>$null
  if ($LASTEXITCODE -eq 0) {
    $exists = $true
  }
} catch {
  $exists = $false
}

if ($exists) {
  Write-Output "=== Replacing APK assets on existing release $Tag ==="
  $existingAssets = & $ghCmd release view $Tag --json assets --jq '.assets[].name'
  foreach ($assetName in $existingAssets) {
    if ($assetName -and $assetName.ToLower().EndsWith('.apk')) {
      Write-Output "Removing old asset: $assetName"
      & $ghCmd release delete-asset $Tag $assetName --yes
      if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
  }
  & $ghCmd release upload $Tag $releaseApk --clobber
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  $editArgs = @('release', 'edit', $Tag, '--title', $releaseTitle)
  if (-not [string]::IsNullOrWhiteSpace($Notes)) {
    $editArgs += @('--notes', $Notes)
  }
  if ($isPrerelease) {
    $editArgs += '--prerelease'
  } else {
    $editArgs += '--prerelease=false'
  }
  & $ghCmd @editArgs
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
  Write-Output "=== Creating GitHub release $Tag ==="
  $createArgs = @('release', 'create', $Tag, $releaseApk, '--title', $releaseTitle)
  if ($isPrerelease) {
    $createArgs += '--prerelease'
  }
  if ([string]::IsNullOrWhiteSpace($Notes)) {
    $createArgs += '--generate-notes'
  } else {
    $createArgs += @('--notes', $Notes)
  }
  & $ghCmd @createArgs
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Output "=== Release URL ==="
& $ghCmd release view $Tag --json url --jq .url
