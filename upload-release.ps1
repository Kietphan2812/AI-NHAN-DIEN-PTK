# Upload APK to GitHub Releases - v1.0.14
# This script waits for APK build, then uploads to GitHub

$apkPath = "d:\AI NHAN DIEN PTK\mobile_app\build\app\outputs\flutter-app\release\app-release.apk"
$owner = "Kietphan2812"
$repo = "AI-NHAN-DIEN-PTK"
$tag = "v1.0.14"
$releaseTitle = "Release v1.0.14 - Enhanced Nature & Study Modes"

# GitHub token (use environment variable or set here)
$token = $env:GITHUB_TOKEN
if (-not $token) {
    Write-Host "[ERROR] GITHUB_TOKEN not set"
    Write-Host "Set token: `$env:GITHUB_TOKEN = 'your_token'"
    exit 1
}

Write-Host "[STEP 1] Waiting for APK build to complete..."
$maxWait = 1200  # 20 minutes
$checkInterval = 15
$elapsed = 0
$startTime = Get-Date

while ($elapsed -lt $maxWait) {
    if (Test-Path $apkPath) {
        $file = Get-Item $apkPath
        $sizeMB = [math]::Round($file.Length / 1MB, 2)
        
        if ($sizeMB -gt 10) {
            Write-Host "[SUCCESS] APK found!"
            Write-Host "Size: $sizeMB MB"
            break
        }
    }
    
    $elapsed = [int]((Get-Date) - $startTime).TotalSeconds
    $remaining = $maxWait - $elapsed
    Write-Host "[WAIT] Waiting... $remaining seconds remaining"
    
    Start-Sleep -Seconds $checkInterval
}

if (-not (Test-Path $apkPath)) {
    Write-Host "[ERROR] APK not found after 20 minutes"
    exit 1
}

Write-Host ""
Write-Host "[STEP 2] Creating GitHub release..."

# Release notes
$releaseNotes = @"
## Release v1.0.14 - Enhanced Nature & Study Modes

### Nature Mode v2.0
- Full plant analysis with Vietnamese & Latin names
- Toxicity information (0-100%)
- Medicinal uses & treatable diseases
- Culinary guide with recipes
- Safety warnings & contraindications
- Color-coded display (Green/Amber/Orange/Red)

### Study Mode v2.0
- Complete homework grading (% correct)
- Full solutions with step-by-step breakdown
- Mistake explanations
- SVG visualizations for graphs
- Knowledge base integration

### UI/UX Improvements
- Mobile-optimized design
- Card-based layout
- Color-coded status indicators
- Fast response times
- Responsive on all devices

### Installation
1. Download app-release.apk below
2. Transfer to Android phone
3. Open file manager & tap APK
4. Install (allow unknown sources if prompted)
5. Done!

### Auto-Update
Your app will check for updates daily. When available, you'll see a notification!

**Version**: 1.0.14 (Build 15)
**Status**: Stable
**Release Date**: December 7, 2026
"@

# Check if release already exists
$releaseUrl = "https://api.github.com/repos/$owner/$repo/releases/tags/$tag"
$headers = @{
    "Authorization" = "token $token"
    "Accept" = "application/vnd.github.v3+json"
}

try {
    $existingRelease = Invoke-RestMethod -Uri $releaseUrl -Headers $headers -ErrorAction SilentlyContinue
    if ($existingRelease -and $existingRelease.id) {
        Write-Host "[INFO] Release already exists. Uploading asset..."
        $releaseId = $existingRelease.id
    }
} catch {
    Write-Host "[INFO] Release does not exist. Creating new..."
    $releaseId = $null
}

if (-not $releaseId) {
    # Create new release
    $createReleaseUrl = "https://api.github.com/repos/$owner/$repo/releases"
    
    $body = @{
        tag_name = $tag
        name = $releaseTitle
        body = $releaseNotes
        draft = $false
        prerelease = $false
    } | ConvertTo-Json
    
    try {
        $releaseResponse = Invoke-RestMethod -Uri $createReleaseUrl -Method POST -Headers $headers -Body $body -ContentType "application/json"
        $releaseId = $releaseResponse.id
        Write-Host "[SUCCESS] Release created: ID $releaseId"
    } catch {
        Write-Host "[ERROR] Failed to create release:"
        Write-Host $_.Exception.Message
        exit 1
    }
}

Write-Host ""
Write-Host "[STEP 3] Uploading APK file..."

# Upload asset
$uploadUrl = "https://uploads.github.com/repos/$owner/$repo/releases/$releaseId/assets?name=app-release.apk"

try {
    $apkContent = [System.IO.File]::ReadAllBytes($apkPath)
    
    $uploadHeaders = @{
        "Authorization" = "token $token"
        "Content-Type" = "application/vnd.android.package-archive"
    }
    
    $uploadResponse = Invoke-RestMethod -Uri $uploadUrl -Method POST -Headers $uploadHeaders -Body $apkContent
    
    Write-Host "[SUCCESS] APK uploaded!"
    Write-Host "Download URL: $($uploadResponse.browser_download_url)"
} catch {
    Write-Host "[ERROR] Failed to upload APK:"
    Write-Host $_.Exception.Message
    exit 1
}

Write-Host ""
Write-Host "[STEP 4] Release published!"
Write-Host "Release page: https://github.com/$owner/$repo/releases/tag/$tag"
Write-Host ""
Write-Host "Users will receive auto-update notifications!"
Write-Host "Done! Release v1.0.14 is live!"

exit 0
