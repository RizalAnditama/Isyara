$ErrorActionPreference = "Stop"

$adb = "D:\Users\User\AppData\Local\platform-tools\adb.exe"
$apk = Join-Path $PSScriptRoot "isyara_app\build\app\outputs\flutter-apk\app-release.apk"
$packageName = "id.ai4sdgs.isyara.isyara_app"

if (-not (Test-Path $adb)) {
    Write-Error "ADB tidak ditemukan di: $adb"
    exit 1
}

if (-not (Test-Path $apk)) {
    Write-Error "APK release tidak ditemukan di: $apk"
    exit 1
}

$apkInfo = Get-Item $apk
$sizeMb = [math]::Round($apkInfo.Length / 1MB, 2)
Write-Host "APK     : $($apkInfo.FullName)" -ForegroundColor Cyan
Write-Host "Ukuran  : $sizeMb MB ($($apkInfo.Length) bytes)"
Write-Host "Diubah  : $($apkInfo.LastWriteTime)"

$devicesOut = & $adb devices
$onlineDevices = $devicesOut | Select-String -Pattern "\tdevice$"
if (-not $onlineDevices) {
    Write-Warning "Tidak ada HP Android yang berstatus 'device' (online). Pastikan kabel USB terhubung & USB Debugging aktif."
    $devicesOut | ForEach-Object { Write-Host $_ }
    exit 1
}

Write-Host "`nMenginstall APK ke perangkat..." -ForegroundColor Yellow
& $adb install -r -d $apk
if ($LASTEXITCODE -ne 0) {
    Write-Error "Gagal install APK (exit code $LASTEXITCODE)."
    exit $LASTEXITCODE
}

Write-Host "`nMembuka aplikasi Isyara..." -ForegroundColor Green
& $adb shell am start -n "$packageName/.MainActivity"
if ($LASTEXITCODE -ne 0) {
    Write-Error "APK terinstall, tetapi gagal membuka MainActivity."
    exit $LASTEXITCODE
}

Write-Host "`nSelesai! Isyara versi terbaru sudah terpasang dan berjalan." -ForegroundColor Green
