# Monitor APK build completion
$apkPath = "d:\AI NHAN DIEN PTK\mobile_app\build\app\outputs\flutter-app\release\app-release.apk"
$maxWait = 1200  # 20 minutes in seconds
$checkInterval = 10  # Check every 10 seconds

$startTime = Get-Date
$elapsed = 0

Write-Host "[BUILD] Monitoring APK build..."
Write-Host "[BUILD] Check interval: $checkInterval seconds"
Write-Host "[BUILD] Max wait: $maxWait seconds (20 minutes)"
Write-Host ""

while ($elapsed -lt $maxWait) {
    if (Test-Path $apkPath) {
        $file = Get-Item $apkPath
        $sizeMB = [math]::Round($file.Length / 1MB, 2)
        
        Write-Host "[SUCCESS] APK BUILD COMPLETE!"
        Write-Host "[SUCCESS] File: $($file.FullName)"
        Write-Host "[SUCCESS] Size: $sizeMB MB"
        Write-Host "[SUCCESS] Modified: $($file.LastWriteTime)"
        exit 0
    }
    
    $elapsed = [int]((Get-Date) - $startTime).TotalSeconds
    $remaining = $maxWait - $elapsed
    Write-Host "[WAIT] Building... ($elapsed/$maxWait seconds) - $remaining seconds remaining"
    
    Start-Sleep -Seconds $checkInterval
}

Write-Host "[ERROR] Build timeout reached (20 minutes)"
Write-Host "[ERROR] Check process status: flutter build apk --release --no-obfuscate"
exit 1
