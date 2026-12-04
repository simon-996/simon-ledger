[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Apk,
    [string]$Commit = 'master',
    [string]$SdkRoot = $env:ANDROID_HOME,
    [switch]$ValidateOnly
)

$ErrorActionPreference = 'Stop'
$repository = 'simon-996/simon-ledger'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$apkFile = (Get-Item -LiteralPath $Apk).FullName

if (-not $SdkRoot) { $SdkRoot = $env:ANDROID_SDK_ROOT }
if (-not $SdkRoot) { throw 'Supply -SdkRoot or set ANDROID_HOME.' }
$buildTools = Get-ChildItem -LiteralPath (Join-Path $SdkRoot 'build-tools') -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
    Sort-Object { [version]$_.Name } -Descending |
    Where-Object {
        (Test-Path -LiteralPath (Join-Path $_.FullName 'aapt2.exe')) -and
        (Test-Path -LiteralPath (Join-Path $_.FullName 'apksigner.bat'))
    } | Select-Object -First 1
if (-not $buildTools) { throw 'Android SDK Build-Tools with aapt2 and apksigner are required.' }

$revision = git -C $root rev-parse --verify --end-of-options "${Commit}^{commit}"
if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve the APK source commit.' }
$pubspec = git -C $root show "${revision}:simon_ledger_flutter/pubspec.yaml"
if ($LASTEXITCODE -ne 0) { throw 'Cannot read pubspec.yaml at the APK source commit.' }
$version = $pubspec | Select-String '^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$'
if (-not $version) { throw 'Expected a version of the form X.Y.Z+build in pubspec.yaml.' }
$versionName = $version.Matches[0].Groups[1].Value
$versionCode = $version.Matches[0].Groups[2].Value

$badging = & (Join-Path $buildTools.FullName 'aapt2.exe') dump badging $apkFile
if ($LASTEXITCODE -ne 0) { throw 'The manifest could not be read from the APK.' }
$package = $badging | Select-String "^package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'"
if (-not $package) { throw 'The APK manifest lacks package and version metadata.' }
$metadata = $package.Matches[0].Groups
if ($metadata[2].Value -ne $versionCode -or $metadata[3].Value -ne $versionName) {
    throw "The APK version is $($metadata[3].Value)+$($metadata[2].Value). Expected $versionName+$versionCode."
}

$assetLinks = git -C $root show "${revision}:simon_ledger_flutter/web/.well-known/assetlinks.json"
if ($LASTEXITCODE -ne 0) { throw 'Cannot read the expected App Links signing certificate.' }
$registered = ($assetLinks -join [Environment]::NewLine | ConvertFrom-Json) |
    Where-Object { $_.target.namespace -eq 'android_app' -and $_.target.package_name -ceq $metadata[1].Value }
$expected = @($registered | ForEach-Object { $_.target.sha256_cert_fingerprints } |
    ForEach-Object { $_ -replace ':' })
$signature = & (Join-Path $buildTools.FullName 'apksigner.bat') verify --print-certs $apkFile
if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
$signers = @($signature | Select-String '^Signer #\d+ certificate SHA-256 digest: ([0-9A-Fa-f]{64})$' |
    ForEach-Object { $_.Matches[0].Groups[1].Value })
if ($signers.Count -eq 0 -or @($signers | Where-Object { $_ -notin $expected }).Count -gt 0) {
    throw 'The APK signing certificate does not match the committed App Links configuration.'
}

$tag = "app-v$versionName"
Write-Output "Verified $($metadata[1].Value) $versionName+$versionCode at $revision."
if ($ValidateOnly) { return }

git -C $root fetch origin master
if ($LASTEXITCODE -ne 0) { throw 'Cannot fetch master from GitHub.' }
git -C $root merge-base --is-ancestor $revision FETCH_HEAD
if ($LASTEXITCODE -ne 0) { throw 'The APK source commit must already be on origin/master.' }
$remoteTags = @(git -C $root ls-remote --tags origin "refs/tags/$tag" "refs/tags/$tag^{}")
if ($LASTEXITCODE -ne 0) { throw 'Cannot check the release tag on GitHub.' }
if ($remoteTags.Count -gt 0 -and ($remoteTags[-1] -split '\s+')[0] -ne $revision) {
    throw "The existing $tag tag points to a different source commit."
}

$temp = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) "ledger-apk-$([guid]::NewGuid())")
$asset = Join-Path $temp.FullName "SimonLedger-$versionName.apk"
$checksum = "$asset.sha256"
try {
    Copy-Item -LiteralPath $apkFile -Destination $asset
    $hash = (Get-FileHash -LiteralPath $asset -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $([IO.Path]::GetFileName($asset))" | Set-Content -LiteralPath $checksum -Encoding ascii
    gh release create $tag $asset $checksum --repo $repository --target $revision --draft --generate-notes
    if ($LASTEXITCODE -ne 0) { throw 'GitHub Release draft creation failed.' }
}
finally {
    Remove-Item -LiteralPath $asset, $checksum -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $temp.FullName
}
