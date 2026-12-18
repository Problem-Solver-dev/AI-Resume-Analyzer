$ErrorActionPreference = "Stop"

# Auto-enable USB port forwarding for connected Android devices (if ADB is installed)
$adb = (Get-Command adb -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
if (-not $adb) {
    $sdkAdb = Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
    if (Test-Path $sdkAdb) {
        $adb = $sdkAdb
    }
}
if ($adb) {
    $devices = & $adb devices | Select-String "\tdevice$"
    if ($devices) {
        Write-Host "Configuring ADB reverse tunnel (tcp:8000 -> tcp:8000) for connected Android device(s)..."
        & $adb reverse tcp:8000 tcp:8000
    }
}

Write-Host "Starting AI Resume Analyzer FastAPI backend on http://0.0.0.0:8000 ..."
uvicorn backend.app.main:app --host 0.0.0.0 --port 8000 --reload
