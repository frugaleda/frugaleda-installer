# build-qtifw.ps1 - build the FrugalEDA offline installer with the Qt
# Installer Framework (binarycreator.exe) from the staged payload, and package
# it under dist/ with a checksum file:
#
#   dist\frugaleda-installer-<v>-windows-x64.exe
#   dist\checksums-windows-x64.txt
#
# PowerShell counterpart of build-qtifw.sh (same steps, native Windows
# tooling: Get-FileHash instead of sha256sum, no zip/ditto step since
# binarycreator already emits a single .exe on Windows).
#
# Keep this file pure ASCII: Windows PowerShell 5.1 reads a BOM-less script
# as ANSI (cp1252), where the last byte of a UTF-8 em dash is a typographic
# double quote, which PowerShell takes as a string delimiter.
#
# Prerequisites: binarycreator.exe in PATH (QtIFW >= 4.x), payload staged by
# ci/scripts/stage-payload.sh for the SAME platform (packages/*/data +
# rendered package.xml).
#
# Usage (from the repository root, PowerShell):
#   .\ci\scripts\build-qtifw.ps1 [-Platform windows-x64]
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

param(
    [string]$Platform = $(if ($env:PLATFORM) { $env:PLATFORM } else { "windows-x64" })
)

$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
Set-Location $Root

# --- Version (mirrors ci/scripts/ci-version.sh) -----------------------------
$configXml = Get-Content "config\config.xml" -Raw
if ($configXml -notmatch '<Version>\s*([0-9]+(\.[0-9]+)+)\s*</Version>') {
    Write-Error "<Version> not found in config/config.xml"; exit 1
}
$BaseVersion = $matches[1]
if ($env:CI_COMMIT_TAG) {
    $normalized = $env:CI_COMMIT_TAG -replace '^v([0-9]+\.[0-9]+(\.[0-9]+)?).*', '$1'
    if ($normalized -ne $BaseVersion) {
        Write-Error "git tag '$($env:CI_COMMIT_TAG)' (base '$normalized') does not match <Version>$BaseVersion</Version> in config/config.xml"
        exit 1
    }
}
$VersionOnly = "v$BaseVersion"
Write-Host "FrugalEDA installer version: $VersionOnly"

# --- Preconditions -----------------------------------------------------------
if (-not (Get-Command binarycreator -ErrorAction SilentlyContinue)) {
    Write-Error "binarycreator not found in PATH (install the Qt Installer Framework and add its bin\ folder to PATH)"
    exit 1
}
Get-ChildItem "packages" -Directory | ForEach-Object {
    $pkgXml = Join-Path $_.FullName "meta\package.xml"
    if (-not (Test-Path $pkgXml)) {
        Write-Error "packages\$($_.Name)\meta\package.xml missing - run ci\scripts\stage-payload.sh first"
        exit 1
    }
}

$Name = "frugaleda-installer-$VersionOnly-$Platform"
$Build = Join-Path $Root "build"
$Dist  = Join-Path $Root "dist"
if (Test-Path $Build) { Remove-Item -Recurse -Force $Build }
New-Item -ItemType Directory -Force -Path $Build, $Dist | Out-Null

$Out = Join-Path $Build "$Name.exe"

Write-Host "== binarycreator -> $Name.exe"
binarycreator --offline-only `
    --config "config\config.xml" `
    --packages "packages" `
    --verbose `
    "$Out"
if ($LASTEXITCODE -ne 0) { Write-Error "binarycreator failed (exit $LASTEXITCODE)"; exit 1 }
if (-not (Test-Path $Out)) { Write-Error "$Out was not produced"; exit 1 }

Write-Host "== Packaging -> dist\"
$Final = Join-Path $Dist "$Name.exe"
Move-Item -Force $Out $Final

$hash = (Get-FileHash $Final -Algorithm SHA256).Hash.ToLower()
"$hash  $Name.exe" | Set-Content (Join-Path $Dist "checksums-$Platform.txt")

$bom = Join-Path $Root "artifacts\bom-$Platform.txt"
if (Test-Path $bom) { Copy-Item $bom $Dist }

Write-Host "== Installer ready"
Get-ChildItem $Final, (Join-Path $Dist "checksums-$Platform.txt")
