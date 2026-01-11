# True-Specs Build Instructions

## Prerequisites

### 1. Visual Studio Setup
Flutter Windows builds require Visual Studio with the **Desktop development with C++** workload.

1. Download [Visual Studio 2022 Community](https://visualstudio.microsoft.com/downloads/)
2. In the installer, select **Desktop development with C++**
3. Ensure these components are selected:
   - MSVC v142+ build tools
   - Windows 10/11 SDK
   - C++ CMake tools

### 2. Go (Already installed)
Verify: `go version`

### 3. Flutter (Already installed)
Verify: `flutter doctor`

---

## Build Steps

### Option A: Use Build Script (Recommended)
```powershell
cd "c:\Projects\true specs"
.\scripts\build.ps1 -Release
```

### Option B: Manual Build

**1. Build Go Backend:**
```powershell
cd true_specs_core
go build -ldflags="-s -w" -o ../build/inspector.exe ./cmd/inspector
```

**2. Build Flutter App:**
```powershell
cd true_specs_app
flutter build windows --release
```

**3. Bundle Together:**
```powershell
# Create output directory
mkdir build\TrueSpecs-Windows

# Copy Flutter build
Copy-Item -Path "true_specs_app\build\windows\x64\runner\Release\*" -Destination "build\TrueSpecs-Windows" -Recurse

# Copy Go backend
Copy-Item -Path "build\inspector.exe" -Destination "build\TrueSpecs-Windows"

# Create ZIP
Compress-Archive -Path "build\TrueSpecs-Windows\*" -DestinationPath "build\TrueSpecs-Windows-Portable.zip"
```

---

## Project Structure After Build

```
build/
├── TrueSpecs-Windows/
│   ├── true_specs_app.exe  (Flutter app)
│   ├── inspector.exe       (Go backend)
│   ├── data/
│   │   └── flutter_assets/
│   ├── flutter_windows.dll
│   └── *.dll              (Dependencies)
└── TrueSpecs-Windows-Portable.zip
```

---

## Running the App

1. Run `true_specs_app.exe` as **Administrator**
2. The app will automatically find and start `inspector.exe`
3. Click "Start Audit" to scan hardware

---

## Troubleshooting

**"Unable to find suitable Visual Studio"**
- Install Visual Studio with C++ workload
- Run `flutter doctor --android-licenses` (accept all)
- Run `flutter doctor` to verify setup

**Go backend not found**
- Ensure `inspector.exe` is in the same directory as `true_specs_app.exe`
- Or in the `data/flutter_assets/assets/` subdirectory
