# True-Specs Build Script
# Bundles Go backend with Flutter Windows app

param(
    [switch]$Release,
    [switch]$Clean
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$GoProject = Join-Path $ProjectRoot "true_specs_core"
$FlutterProject = Join-Path $ProjectRoot "true_specs_app"
$BuildDir = Join-Path $ProjectRoot "build"
$OutputDir = Join-Path $BuildDir "TrueSpecs-Windows"

Write-Host "=== True-Specs Build Script ===" -ForegroundColor Cyan

# Clean if requested
if ($Clean) {
    Write-Host "Cleaning previous builds..." -ForegroundColor Yellow
    if (Test-Path $BuildDir) {
        Remove-Item -Recurse -Force $BuildDir
    }
}

# Create output directory
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

# Step 1: Build Go backend
Write-Host "`n[1/3] Building Go backend..." -ForegroundColor Green
Push-Location $GoProject
try {
    $env:CGO_ENABLED = "1"
    $env:GOOS = "windows"
    $env:GOARCH = "amd64"
    
    go build -ldflags="-s -w" -o (Join-Path $OutputDir "inspector.exe") ./cmd/inspector
    
    if ($LASTEXITCODE -ne 0) {
        throw "Go build failed"
    }
    Write-Host "  -> inspector.exe built successfully" -ForegroundColor Gray
} finally {
    Pop-Location
}

# Step 2: Build Flutter Windows app
Write-Host "`n[2/3] Building Flutter Windows app..." -ForegroundColor Green
Push-Location $FlutterProject
try {
    if ($Release) {
        flutter build windows --release
    } else {
        flutter build windows
    }
    
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter build failed"
    }
    
    # Copy Flutter build output
    $FlutterBuildDir = Join-Path $FlutterProject "build\windows\x64\runner\Release"
    if (-not (Test-Path $FlutterBuildDir)) {
        $FlutterBuildDir = Join-Path $FlutterProject "build\windows\runner\Release"
    }
    
    Copy-Item -Path "$FlutterBuildDir\*" -Destination $OutputDir -Recurse -Force
    Write-Host "  -> Flutter app built and copied" -ForegroundColor Gray
} finally {
    Pop-Location
}

# Step 3: Create portable package
Write-Host "`n[3/3] Creating portable package..." -ForegroundColor Green

# Create data directory for portable mode
$DataDir = Join-Path $OutputDir "data"
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null

# Create README
$ReadmeContent = @"
# True-Specs Hardware Auditor

## How to Use

1. Run as Administrator (required for deep hardware access)
2. Click "Start Audit" to scan your hardware
3. Review the results
4. Generate a certificate to share

## Files

- true_specs_app.exe - Main application
- inspector.exe - Hardware inspection engine
- data/ - App data directory

## Requirements

- Windows 10/11 64-bit
- Administrator privileges

---
Powered by True-Specs
"@

$ReadmeContent | Out-File -FilePath (Join-Path $OutputDir "README.txt") -Encoding UTF8

# Create ZIP archive
$ZipPath = Join-Path $BuildDir "TrueSpecs-Windows-Portable.zip"
if (Test-Path $ZipPath) {
    Remove-Item $ZipPath
}
Compress-Archive -Path "$OutputDir\*" -DestinationPath $ZipPath

Write-Host "`n=== Build Complete ===" -ForegroundColor Cyan
Write-Host "Output directory: $OutputDir" -ForegroundColor White
Write-Host "Portable ZIP: $ZipPath" -ForegroundColor White

# Get file sizes
$ExeSize = (Get-Item (Join-Path $OutputDir "true_specs_app.exe")).Length / 1MB
$InspectorSize = (Get-Item (Join-Path $OutputDir "inspector.exe")).Length / 1MB
$ZipSize = (Get-Item $ZipPath).Length / 1MB

Write-Host "`nFile Sizes:" -ForegroundColor Gray
Write-Host "  true_specs_app.exe: $([math]::Round($ExeSize, 2)) MB" -ForegroundColor Gray
Write-Host "  inspector.exe: $([math]::Round($InspectorSize, 2)) MB" -ForegroundColor Gray
Write-Host "  Portable ZIP: $([math]::Round($ZipSize, 2)) MB" -ForegroundColor Gray
