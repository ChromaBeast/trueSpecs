# Quick rebuild script for True-Specs Go backend
# Run this after making changes to Go code

Write-Host "Rebuilding Go backend..." -ForegroundColor Cyan

Push-Location "c:\Projects\true specs\true_specs_core"
try {
    go build -o inspector.exe ./cmd/inspector
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Build successful!" -ForegroundColor Green
        Write-Host "inspector.exe is ready" -ForegroundColor Gray
    } else {
        Write-Host "Build failed!" -ForegroundColor Red
    }
} finally {
    Pop-Location
}
