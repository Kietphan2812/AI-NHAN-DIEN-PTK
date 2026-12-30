Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Runtime.WindowsRuntime

$null = [Windows.Devices.Bluetooth.Advertisement.BluetoothLEAdvertisementPublisher, Windows.Devices.Bluetooth.Advertisement, ContentType = WindowsRuntime]
$null = [Windows.Devices.Bluetooth.Advertisement.BluetoothLEAdvertisementWatcher, Windows.Devices.Bluetooth.Advertisement, ContentType = WindowsRuntime]
$null = [Windows.Devices.Bluetooth.Advertisement.BluetoothLEManufacturerData, Windows.Devices.Bluetooth.Advertisement, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.DataWriter, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType = WindowsRuntime]

$BLE_MFG_ID = [uint16]0x534F
$script:SenderName = "May tinh PC"
$script:Chunks = @{}
$script:SeenRaw = New-Object 'System.Collections.Generic.HashSet[string]'
$script:CurrentPublisher = $null

function Append-ChatLine {
    param([string]$Line)
    if ($txtLog.InvokeRequired) {
        $txtLog.BeginInvoke([Action[string]]{ param($s) $txtLog.AppendText("$s`r`n") }, $Line) | Out-Null
    } else {
        $txtLog.AppendText("$Line`r`n")
    }
}

function Send-BleMeshPayload {
    param([string]$Text, [bool]$IsSos = $false)
    $clean = $Text.Trim()
    if ([string]::IsNullOrEmpty($clean) -and -not $IsSos) { return }
    if ($IsSos -and [string]::IsNullOrEmpty($clean)) { $clean = "SOS tu May tinh PC!" }

    $payloadObj = @{
        n = $script:SenderName
        s = $(if ($IsSos) { 1 } else { 0 })
        m = $clean
        t = [int][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    }
    $json = ($payloadObj | ConvertTo-Json -Compress)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)

    $chunkSize = 18
    $total = [Math]::Min(9, [Math]::Max(1, [Math]::Ceiling($bytes.Length / $chunkSize)))
    $msgId = [byte]((([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 100) % 250) + 1)

    $ts = (Get-Date).ToString("HH:mm:ss")
    Append-ChatLine "[$ts] Toi (PC): $clean"

    [System.Threading.Tasks.Task]::Run([Action]{
        for ($rep = 0; $rep -lt 2; $rep++) {
            for ($idx = 0; $idx -lt $total; $idx++) {
                $start = $idx * $chunkSize
                $len = [Math]::Min($chunkSize, $bytes.Length - $start)
                $packet = New-Object byte[] (3 + $len)
                $packet[0] = $msgId
                $packet[1] = [byte]$idx
                $packet[2] = [byte]$total
                [Array]::Copy($bytes, $start, $packet, 3, $len)

                try {
                    if ($null -ne $script:CurrentPublisher) {
                        $script:CurrentPublisher.Stop()
                    }
                } catch {}

                try {
                    $writer = New-Object Windows.Storage.Streams.DataWriter
                    $writer.WriteBytes($packet)
                    $buf = $writer.DetachBuffer()

                    $mfg = New-Object Windows.Devices.Bluetooth.Advertisement.BluetoothLEManufacturerData
                    $mfg.CompanyId = $BLE_MFG_ID
                    $mfg.Data = $buf

                    $pub = New-Object Windows.Devices.Bluetooth.Advertisement.BluetoothLEAdvertisementPublisher
                    $pub.Advertisement.ManufacturerData.Add($mfg)
                    $script:CurrentPublisher = $pub
                    $pub.Start()
                } catch {
                    Append-ChatLine "[Loi phat BLE] $($_.Exception.Message)"
                }
                Start-Sleep -Milliseconds 190
            }
        }
        Start-Sleep -Milliseconds 300
        try {
            if ($null -ne $script:CurrentPublisher) { $script:CurrentPublisher.Stop() }
        } catch {}
    }) | Out-Null
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "AI Omni - Bluetooth Mesh Chat & SOS (Windows PC)"
$form.Size = New-Object System.Drawing.Size(560, 480)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(14, 19, 29)
$form.ForeColor = [System.Drawing.Color]::White

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "Trang thai: Dang quet tin hieu BLE Mesh (0x534F) quanh day..."
$lblStatus.Location = New-Object System.Drawing.Point(14, 12)
$lblStatus.Size = New-Object System.Drawing.Size(520, 22)
$lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(56, 189, 248)
$lblStatus.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($lblStatus)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = "Vertical"
$txtLog.Location = New-Object System.Drawing.Point(14, 42)
$txtLog.Size = New-Object System.Drawing.Size(516, 320)
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(23, 32, 48)
$txtLog.ForeColor = [System.Drawing.Color]::White
$txtLog.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.Controls.Add($txtLog)

$txtInput = New-Object System.Windows.Forms.TextBox
$txtInput.Location = New-Object System.Drawing.Point(14, 376)
$txtInput.Size = New-Object System.Drawing.Size(320, 28)
$txtInput.BackColor = [System.Drawing.Color]::FromArgb(23, 32, 48)
$txtInput.ForeColor = [System.Drawing.Color]::White
$txtInput.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.Controls.Add($txtInput)

$btnSend = New-Object System.Windows.Forms.Button
$btnSend.Text = "Gui BLE"
$btnSend.Location = New-Object System.Drawing.Point(342, 374)
$btnSend.Size = New-Object System.Drawing.Size(92, 32)
$btnSend.BackColor = [System.Drawing.Color]::FromArgb(2, 132, 199)
$btnSend.ForeColor = [System.Drawing.Color]::White
$btnSend.FlatStyle = "Flat"
$form.Controls.Add($btnSend)

$btnSos = New-Object System.Windows.Forms.Button
$btnSos.Text = "Phat SOS"
$btnSos.Location = New-Object System.Drawing.Point(440, 374)
$btnSos.Size = New-Object System.Drawing.Size(90, 32)
$btnSos.BackColor = [System.Drawing.Color]::FromArgb(220, 38, 38)
$btnSos.ForeColor = [System.Drawing.Color]::White
$btnSos.FlatStyle = "Flat"
$form.Controls.Add($btnSos)

$btnSend.Add_Click({
    $msg = $txtInput.Text
    $txtInput.Clear()
    Send-BleMeshPayload -Text $msg -IsSos $false
})
$btnSos.Add_Click({
    Send-BleMeshPayload -Text "SOS khan cap tu May tinh!" -IsSos $true
})
$txtInput.Add_KeyDown({
    if ($_.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
        $_.SuppressKeyPress = $true
        $msg = $txtInput.Text
        $txtInput.Clear()
        Send-BleMeshPayload -Text $msg -IsSos $false
    }
})

$watcher = New-Object Windows.Devices.Bluetooth.Advertisement.BluetoothLEAdvertisementWatcher
$watcher.ScanningMode = [Windows.Devices.Bluetooth.Advertisement.BluetoothLEScanningMode]::Active
$mfgFilter = New-Object Windows.Devices.Bluetooth.Advertisement.BluetoothLEManufacturerData
$mfgFilter.CompanyId = $BLE_MFG_ID
$watcher.AdvertisementFilter.Advertisement.ManufacturerData.Add($mfgFilter)

$watcher.Add_Received({
    param($sender, $args)
    foreach ($md in $args.Advertisement.ManufacturerData) {
        if ($md.CompanyId -ne $BLE_MFG_ID) { continue }
        $reader = [Windows.Storage.Streams.DataReader]::FromBuffer($md.Data)
        $bufLen = [int]$md.Data.Length
        if ($bufLen -lt 4) { continue }
        $bytes = New-Object byte[] $bufLen
        $reader.ReadBytes($bytes)

        $msgId = [int]$bytes[0]
        $idx = [int]$bytes[1]
        $total = [int]$bytes[2]
        if ($total -lt 1 -or $idx -lt 0 -or $idx -ge $total) { continue }

        if (-not $script:Chunks.ContainsKey($msgId)) {
            $script:Chunks[$msgId] = @{}
        }
        $slice = New-Object byte[] ($bufLen - 3)
        [Array]::Copy($bytes, 3, $slice, 0, $bufLen - 3)
        $script:Chunks[$msgId][$idx] = $slice

        if ($script:Chunks[$msgId].Count -eq $total) {
            $ms = New-Object System.IO.MemoryStream
            for ($i = 0; $i -lt $total; $i++) {
                $part = $script:Chunks[$msgId][$i]
                if ($null -eq $part) { $ms.Dispose(); return }
                $ms.Write($part, 0, $part.Length)
            }
            $raw = [System.Text.Encoding]::UTF8.GetString($ms.ToArray())
            $ms.Dispose()
            $script:Chunks.Remove($msgId)

            if ($script:SeenRaw.Add($raw)) {
                $ts = (Get-Date).ToString("HH:mm:ss")
                try {
                    $obj = $raw | ConvertFrom-Json
                    $tag = $(if ($obj.s -eq 1) { " [SOS KHAN CAP]" } else { "" })
                    $gps = $(if ($null -ne $obj.la -and $null -ne $obj.ln) { " (GPS: $($obj.la), $($obj.ln))" } else { "" })
                    Append-ChatLine "[$ts]$tag $($obj.n) ($($args.RawSignalStrengthInDBm) dBm): $($obj.m)$gps"
                } catch {
                    Append-ChatLine "[$ts] BLE ($($args.RawSignalStrengthInDBm) dBm): $raw"
                }
            }
        }
    }
})

$form.Add_Shown({
    try {
        $watcher.Start()
        Append-ChatLine "San sang! Hay bat 'Bluetooth Mesh' trong app dien thoai roi nhan tin thu."
    } catch {
        Append-ChatLine "[Loi khoi dong Bluetooth] $($_.Exception.Message)"
        Append-ChatLine "Hay kiem tra Bluetooth tren Windows da duoc bat trong Settings."
    }
})

$form.Add_FormClosing({
    try { $watcher.Stop() } catch {}
    try { if ($null -ne $script:CurrentPublisher) { $script:CurrentPublisher.Stop() } } catch {}
})

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)
