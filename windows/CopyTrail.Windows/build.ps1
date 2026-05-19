param(
  [string]$Runtime = "win-x64",
  [string]$Configuration = "Release",
  [string]$Version = "1.0.0"
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$PublishDir = Join-Path $ProjectRoot "dist\$Runtime"
$InstallerDir = Join-Path $ProjectRoot "dist\installer"
$PortableZip = Join-Path $ProjectRoot "dist\CopyTrail-$Version-$Runtime-portable.zip"
$InstallerExe = Join-Path $InstallerDir "CopyTrail-Setup-$Version-$Runtime.exe"

New-Item -ItemType Directory -Force -Path $PublishDir | Out-Null
New-Item -ItemType Directory -Force -Path $InstallerDir | Out-Null

dotnet publish (Join-Path $ProjectRoot "CopyTrail.Windows.csproj") `
  -c $Configuration `
  -r $Runtime `
  --self-contained true `
  -p:PublishSingleFile=true `
  -p:IncludeNativeLibrariesForSelfExtract=true `
  -p:Version=$Version `
  -o $PublishDir

if (Test-Path $PortableZip) {
  Remove-Item $PortableZip -Force
}

Compress-Archive -Path (Join-Path $PublishDir "*") -DestinationPath $PortableZip -Force

$makensis = Get-Command makensis -ErrorAction SilentlyContinue
if ($null -eq $makensis) {
  Write-Warning "makensis was not found. Portable package created, installer skipped."
  Write-Host "Portable package: $PortableZip"
  exit 0
}

& $makensis.Source `
  "-DAPP_VERSION=$Version" `
  "-DAPP_ARCH=$Runtime" `
  "-DPUBLISH_DIR=$PublishDir" `
  "-DOUTPUT_DIR=$InstallerDir" `
  (Join-Path $ProjectRoot "installer\CopyTrail.nsi")

Write-Host "Built app: $PublishDir\CopyTrail.exe"
Write-Host "Built portable package: $PortableZip"
Write-Host "Built installer: $InstallerExe"
