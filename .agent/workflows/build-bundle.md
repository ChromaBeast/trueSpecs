---
description: Build complete True-Specs Windows bundle with all dependencies
---

# Build True-Specs for Windows

This workflow builds the complete True-Specs application bundle including the Go backend and Flutter UI.

## Prerequisites

Before running, ensure you have:
- **Go** 1.21+ installed (`go version`)
- **Flutter** 3.19+ installed (`flutter --version`)
- **Visual Studio 2022** with "Desktop development with C++" workload

## Steps

// turbo
1. Install Go dependencies:
   ```powershell
   Push-Location true_specs_core; go mod tidy; Pop-Location
   ```

// turbo
2. Build Go backend:
   ```powershell
   Push-Location true_specs_core; go build -ldflags="-s -w" -o inspector.exe ./cmd/inspector; Pop-Location
   ```

// turbo
3. Install Flutter dependencies:
   ```powershell
   Push-Location true_specs_app; flutter pub get; Pop-Location
   ```

// turbo
4. Build Flutter Windows release:
   ```powershell
   Push-Location true_specs_app; flutter build windows --release; Pop-Location
   ```

// turbo
5. Create bundle directory:
   ```powershell
   $BundleDir = "build\TrueSpecs-Windows"; Remove-Item $BundleDir -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force -Path $BundleDir | Out-Null
   ```

// turbo
6. Copy Flutter build output:
   ```powershell
   Copy-Item -Path "true_specs_app\build\windows\x64\runner\Release\*" -Destination "build\TrueSpecs-Windows" -Recurse -Force
   ```

// turbo
7. Copy Go backend executable:
   ```powershell
   Copy-Item -Path "true_specs_core\inspector.exe" -Destination "build\TrueSpecs-Windows" -Force
   ```

// turbo
8. Create README for bundle:
   ```powershell
   @"
True-Specs Hardware Auditor
===========================

How to Run:
1. Right-click true_specs_app.exe
2. Select "Run as administrator"
3. Click "Start Hardware Audit"

Requirements:
- Windows 10/11 (64-bit)
- Administrator privileges (for hardware access)

Files:
- true_specs_app.exe - Main application
- inspector.exe - Hardware inspection backend
- flutter_windows.dll - Flutter runtime
- data/ - Application assets

For support, contact: support@truespecs.app
"@ | Out-File -FilePath "build\TrueSpecs-Windows\README.txt" -Encoding utf8
   ```

// turbo
9. Create ZIP archive:
   ```powershell
   Remove-Item "build\TrueSpecs-Windows-Portable.zip" -Force -ErrorAction SilentlyContinue; Compress-Archive -Path "build\TrueSpecs-Windows\*" -DestinationPath "build\TrueSpecs-Windows-Portable.zip" -CompressionLevel Optimal
   ```

// turbo
10. Show bundle info:
    ```powershell
    $zip = Get-Item "build\TrueSpecs-Windows-Portable.zip"; Write-Host "`n✅ Bundle created successfully!" -ForegroundColor Green; Write-Host "Location: $($zip.FullName)" -ForegroundColor White; Write-Host "Size: $([math]::Round($zip.Length / 1MB, 2)) MB" -ForegroundColor Gray
    ```

## Output

After running this workflow, you'll find:
- `build\TrueSpecs-Windows\` - Uncompressed bundle folder
- `build\TrueSpecs-Windows-Portable.zip` - Portable ZIP archive

## Troubleshooting

**Go build fails:**
- Run `go mod tidy` in `true_specs_core`
- Ensure Go 1.21+ is installed

**Flutter build fails:**
- Run `flutter doctor` to check setup
- Ensure Visual Studio C++ workload is installed
- Try `flutter clean` then rebuild

**Missing DLLs:**
- The Flutter build includes all required DLLs
- Ensure you're copying from `Release` not `Debug`
