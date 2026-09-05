param(
    [switch]$SkipInstall,
    [switch]$NoClean
)

$ErrorActionPreference = 'Stop'

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "==> $Message" -ForegroundColor Cyan
}

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$VenvPython = Join-Path $ProjectRoot '.venv\Scripts\python.exe'
$RequirementsFile = Join-Path $ProjectRoot 'requirements.txt'
$MainFile = Join-Path $ProjectRoot 'main.pyw'
$EntryFile = Join-Path $ProjectRoot 'RulesEditor.pyw'
$ResourcesDir = Join-Path $ProjectRoot 'Resources'
$IconFile = Join-Path $ResourcesDir 'app.ico'
$RulesIni = Join-Path $ProjectRoot 'rulesmd.ini'
$DistDir = Join-Path $ProjectRoot 'dist'
$BuildDir = Join-Path $ProjectRoot 'build'
$AppDir = Join-Path $DistDir 'RulesEditor'
$RuntimeHook = Join-Path $ProjectRoot 'pyi_qt_plugin_path.py'
$QtPlatformDir = Join-Path $ProjectRoot '.venv\Lib\site-packages\PyQt5\Qt5\plugins\platforms'

Write-Step 'Checking project files'

if (-not (Test-Path -LiteralPath $VenvPython)) {
    throw "Virtual environment was not found: $VenvPython`nPlease create it first: python -m venv .venv"
}

if (-not (Test-Path -LiteralPath $RequirementsFile)) {
    throw "requirements.txt was not found: $RequirementsFile"
}

if (-not (Test-Path -LiteralPath $MainFile)) {
    throw "Entry source was not found: $MainFile"
}

if (-not (Test-Path -LiteralPath $ResourcesDir)) {
    throw "Resources directory was not found: $ResourcesDir"
}

if (-not (Test-Path -LiteralPath $IconFile)) {
    throw "Icon file was not found: $IconFile"
}

if (-not (Test-Path -LiteralPath $QtPlatformDir)) {
    throw "PyQt5 Qt platform plugin directory was not found: $QtPlatformDir"
}

& $VenvPython -c "import sys; print('Python:', sys.executable)"

if (-not $SkipInstall) {
    Write-Step 'Installing/updating dependencies'
    & $VenvPython -m pip install -r $RequirementsFile
}

Write-Step 'Preparing RulesEditor.pyw'
$BuildTime = Get-Date -Format 'yyyy-MM-dd HH:mm'
$Source = Get-Content -LiteralPath $MainFile -Raw -Encoding UTF8
$Source = $Source.Replace('最终编译时间', "Terry $BuildTime")
Set-Content -LiteralPath $EntryFile -Value $Source -Encoding UTF8

@'
import os
import sys

base_dir = getattr(sys, "_MEIPASS", os.path.dirname(sys.executable))
platform_dir = os.path.join(base_dir, "platforms")
if os.path.isdir(platform_dir):
    os.environ["QT_QPA_PLATFORM_PLUGIN_PATH"] = platform_dir
'@ | Set-Content -LiteralPath $RuntimeHook -Encoding ASCII

if (-not $NoClean) {
    Write-Step 'Cleaning previous build outputs'
    if (Test-Path -LiteralPath $DistDir) {
        Remove-Item -LiteralPath $DistDir -Recurse -Force
    }
    if (Test-Path -LiteralPath $BuildDir) {
        Remove-Item -LiteralPath $BuildDir -Recurse -Force
    }
}

Write-Step 'Running PyInstaller'
$PyInstallerArgs = @(
    '-m', 'PyInstaller',
    '--noconfirm',
    '--clean',
    '--onedir',
    '--windowed',
    "--icon=$IconFile",
    '--name=RulesEditor',
    "--add-data=$ResourcesDir;Resources",
    "--add-data=$QtPlatformDir;platforms",
    "--runtime-hook=$RuntimeHook",
    '--hidden-import=PyQt5.sip',
    $EntryFile
)

Push-Location $ProjectRoot
try {
    & $VenvPython @PyInstallerArgs
}
finally {
    Pop-Location
}

Write-Step 'Copying runtime resources'
$AppResourcesDir = Join-Path $AppDir 'Resources'
$AppRulesIni = Join-Path $AppDir 'rulesmd.ini'

if (Test-Path -LiteralPath $AppResourcesDir) {
    Remove-Item -LiteralPath $AppResourcesDir -Recurse -Force
}
Copy-Item -LiteralPath $ResourcesDir -Destination $AppResourcesDir -Recurse -Force

if (Test-Path -LiteralPath $RulesIni) {
    Copy-Item -LiteralPath $RulesIni -Destination $AppRulesIni -Force
}

Write-Step 'Verifying output'
$ExePath = Join-Path $AppDir 'RulesEditor.exe'
$BundledQtPlugin = Join-Path $AppDir '_internal\platforms\qwindows.dll'
$BundledResources = Join-Path $AppDir 'Resources'

if (-not (Test-Path -LiteralPath $ExePath)) {
    throw "Build finished but exe was not found: $ExePath"
}

if (-not (Test-Path -LiteralPath $BundledQtPlugin)) {
    throw "Build finished but qwindows.dll was not bundled: $BundledQtPlugin"
}

if (-not (Test-Path -LiteralPath $BundledResources)) {
    throw "Build finished but Resources was not bundled: $BundledResources"
}

Remove-Item -LiteralPath $RuntimeHook -Force -ErrorAction SilentlyContinue

Write-Host ''
Write-Host 'Build succeeded.' -ForegroundColor Green
Write-Host "Output: $ExePath"
