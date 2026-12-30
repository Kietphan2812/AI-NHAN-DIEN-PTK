Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Runtime.WindowsRuntime

$null = [Windows.Devices.Bluetooth.BluetoothAdapter, Windows.Devices.Bluetooth, ContentType = WindowsRuntime]
$null = [Windows.Devices.Bluetooth.BluetoothDevice, Windows.Devices.Bluetooth, ContentType = WindowsRuntime]
$null = [Windows.Devices.Bluetooth.Rfcomm.RfcommServiceProvider, Windows.Devices.Bluetooth, ContentType = WindowsRuntime]
$null = [Windows.Devices.Bluetooth.Rfcomm.RfcommServiceId, Windows.Devices.Bluetooth, ContentType = WindowsRuntime]
$null = [Windows.Devices.Enumeration.DeviceInformation, Windows.Devices.Enumeration, ContentType = WindowsRuntime]
$null = [Windows.Networking.Sockets.StreamSocketListener, Windows.Networking.Sockets, ContentType = WindowsRuntime]
$null = [Windows.Networking.Sockets.StreamSocket, Windows.Networking.Sockets, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.DataWriter, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.Buffer, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.IOutputStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.IInputStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.InputStreamOptions, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.IBuffer, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.UnicodeEncoding, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Security.Cryptography.CryptographicBuffer, Windows.Security.Cryptography, ContentType = WindowsRuntime]
$null = [Windows.Security.Cryptography.BinaryStringEncoding, Windows.Security.Cryptography, ContentType = WindowsRuntime]

$RFCOMM_UUID = [Guid]"8f4f2a10-6b9e-4c45-9c12-7a8b9c0d1e2f"
$script:SenderName = "May tinh PC"
$script:PeerSocket = $null
$script:PeerConnected = $false
$script:Provider = $null
$script:Listener = $null
$script:ScannedDevices = @()
$script:WriteMethod = [Windows.Storage.Streams.IOutputStream].GetMethod("WriteAsync")
$script:ReadMethod = [Windows.Storage.Streams.IInputStream].GetMethod("ReadAsync")

$asTaskOpMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]
$asTaskActionMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
})[0]
$asTaskProgMethod = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperationWithProgress`2'
})[0]

function Await-WinRtOp {
    param($Op, [Type]$ResultType)
    $t = $asTaskOpMethod.MakeGenericMethod($ResultType).Invoke($null, @($Op))
    return $t.GetAwaiter().GetResult()
}

function Await-WinRtAction {
    param($Action)
    $t = $asTaskActionMethod.Invoke($null, @($Action))
    $t.GetAwaiter().GetResult()
}

function Append-ChatLine {
    param([string]$Line)
    if ($txtLog.IsDisposed) { return }
    if ($txtLog.InvokeRequired) {
        $txtLog.BeginInvoke([Action[string]]{ param($s) if (-not $txtLog.IsDisposed) { $txtLog.AppendText("$s`r`n") } }, $Line) | Out-Null
    } else {
        $txtLog.AppendText("$Line`r`n")
    }
}

function Set-PeerStatus {
    param([string]$Text)
    if ($lblStatus.IsDisposed) { return }
    if ($lblStatus.InvokeRequired) {
        $lblStatus.BeginInvoke([Action[string]]{ param($s) if (-not $lblStatus.IsDisposed) { $lblStatus.Text = $s } }, $Text) | Out-Null
    } else {
        $lblStatus.Text = $Text
    }
}

function Start-SocketReader {
    param([Windows.Networking.Sockets.StreamSocket]$Socket, [string]$Label)
    try { if ($null -ne $script:PeerSocket) { $script:PeerSocket.Dispose() } } catch {}
    $script:PeerSocket = $Socket
    $script:PeerConnected = $true
    $script:ReadTask = $null
    $script:PendingBuffer = ""

    Set-PeerStatus "Trang thai: Da ket noi voi $Label! Nhan tin 2 chieu san sang."
    Append-ChatLine "[Ket noi thanh cong] Da noi Bluetooth voi: $Label"
}

function Send-RfcommMessage {
    param([string]$Text, [bool]$IsSos = $false)
    $clean = $Text.Trim()
    if ([string]::IsNullOrEmpty($clean) -and -not $IsSos) { return }
    if ($IsSos -and [string]::IsNullOrEmpty($clean)) { $clean = "SOS khan cap tu May tinh PC!" }

    if (-not $script:PeerConnected -or $null -eq $script:PeerSocket) {
        Append-ChatLine "[Chua ket noi] Hay bam 'Quet thiet bi BT', chon dien thoai (VD: AIPHOME50) roi bam 'Ket noi'."
        return
    }

    $payloadObj = @{
        n = $script:SenderName
        s = $(if ($IsSos) { 1 } else { 0 })
        m = $clean
        t = [int][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    }
    $json = ($payloadObj | ConvertTo-Json -Compress) + "`n"
    try {
        $dw = New-Object Windows.Storage.Streams.DataWriter
        $dw.UnicodeEncoding = [Windows.Storage.Streams.UnicodeEncoding]::Utf8
        $dw.WriteString($json) | Out-Null
        $outBuf = $dw.DetachBuffer()
        $wOp = $script:WriteMethod.Invoke($script:PeerSocket.OutputStream, @($outBuf))
        $wTask = $asTaskProgMethod.MakeGenericMethod([uint32], [uint32]).Invoke($null, @($wOp))
        $null = $wTask.GetAwaiter().GetResult()
        $ts = (Get-Date).ToString("HH:mm:ss")
        $tag = $(if ($IsSos) { " [SOS]" } else { "" })
        Append-ChatLine "[$ts] Toi (PC)${tag}: $clean"
    } catch {
        Append-ChatLine "[Loi gui tin] $($_.Exception.Message)"
    }
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "AI Omni - Bluetooth Classic Chat & SOS (Windows PC)"
$form.Size = New-Object System.Drawing.Size(600, 540)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(14, 19, 29)
$form.ForeColor = [System.Drawing.Color]::White

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "Trang thai: Dang khoi dong Bluetooth Classic RFCOMM..."
$lblStatus.Location = New-Object System.Drawing.Point(14, 12)
$lblStatus.Size = New-Object System.Drawing.Size(560, 22)
$lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(56, 189, 248)
$lblStatus.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($lblStatus)

$btnScan = New-Object System.Windows.Forms.Button
$btnScan.Text = "Quet thiet bi BT"
$btnScan.Location = New-Object System.Drawing.Point(14, 42)
$btnScan.Size = New-Object System.Drawing.Size(118, 30)
$btnScan.BackColor = [System.Drawing.Color]::FromArgb(16, 185, 129)
$btnScan.ForeColor = [System.Drawing.Color]::Black
$btnScan.FlatStyle = "Flat"
$btnScan.Font = New-Object System.Drawing.Font("Segoe UI", 8.8, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnScan)

$cmbDevices = New-Object System.Windows.Forms.ComboBox
$cmbDevices.Location = New-Object System.Drawing.Point(138, 43)
$cmbDevices.Size = New-Object System.Drawing.Size(230, 28)
$cmbDevices.DropDownStyle = "DropDownList"
$cmbDevices.BackColor = [System.Drawing.Color]::FromArgb(23, 32, 48)
$cmbDevices.ForeColor = [System.Drawing.Color]::White
$form.Controls.Add($cmbDevices)

$btnConnect = New-Object System.Windows.Forms.Button
$btnConnect.Text = "Ket noi"
$btnConnect.Location = New-Object System.Drawing.Point(374, 42)
$btnConnect.Size = New-Object System.Drawing.Size(80, 30)
$btnConnect.BackColor = [System.Drawing.Color]::FromArgb(59, 130, 246)
$btnConnect.ForeColor = [System.Drawing.Color]::White
$btnConnect.FlatStyle = "Flat"
$form.Controls.Add($btnConnect)

$btnWinBt = New-Object System.Windows.Forms.Button
$btnWinBt.Text = "Cai dat BT"
$btnWinBt.Location = New-Object System.Drawing.Point(460, 42)
$btnWinBt.Size = New-Object System.Drawing.Size(112, 30)
$btnWinBt.BackColor = [System.Drawing.Color]::FromArgb(51, 65, 85)
$btnWinBt.ForeColor = [System.Drawing.Color]::White
$btnWinBt.FlatStyle = "Flat"
$form.Controls.Add($btnWinBt)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = "Vertical"
$txtLog.Location = New-Object System.Drawing.Point(14, 82)
$txtLog.Size = New-Object System.Drawing.Size(558, 340)
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(23, 32, 48)
$txtLog.ForeColor = [System.Drawing.Color]::White
$txtLog.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.Controls.Add($txtLog)

$txtInput = New-Object System.Windows.Forms.TextBox
$txtInput.Location = New-Object System.Drawing.Point(14, 436)
$txtInput.Size = New-Object System.Drawing.Size(356, 28)
$txtInput.BackColor = [System.Drawing.Color]::FromArgb(23, 32, 48)
$txtInput.ForeColor = [System.Drawing.Color]::White
$txtInput.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.Controls.Add($txtInput)

$btnSend = New-Object System.Windows.Forms.Button
$btnSend.Text = "Gui tin"
$btnSend.Location = New-Object System.Drawing.Point(378, 434)
$btnSend.Size = New-Object System.Drawing.Size(92, 32)
$btnSend.BackColor = [System.Drawing.Color]::FromArgb(2, 132, 199)
$btnSend.ForeColor = [System.Drawing.Color]::White
$btnSend.FlatStyle = "Flat"
$form.Controls.Add($btnSend)

$btnSos = New-Object System.Windows.Forms.Button
$btnSos.Text = "Phat SOS"
$btnSos.Location = New-Object System.Drawing.Point(478, 434)
$btnSos.Size = New-Object System.Drawing.Size(94, 32)
$btnSos.BackColor = [System.Drawing.Color]::FromArgb(220, 38, 38)
$btnSos.ForeColor = [System.Drawing.Color]::White
$btnSos.FlatStyle = "Flat"
$form.Controls.Add($btnSos)

$script:PollTimer = New-Object System.Windows.Forms.Timer
$script:PollTimer.Interval = 200
$script:PendingBuffer = ""
$script:ReadTask = $null

$script:PollTimer.Add_Tick({
    if (-not $script:PeerConnected -or $null -eq $script:PeerSocket) { return }
    try {
        if ($null -eq $script:ReadTask) {
            $inBuf = (New-Object Windows.Storage.Streams.Buffer(1024)).psobject.BaseObject
            $rOp = $script:ReadMethod.Invoke(
                $script:PeerSocket.InputStream,
                @($inBuf, [uint32]1024, [Windows.Storage.Streams.InputStreamOptions]::Partial)
            )
            $script:ReadTask = $asTaskProgMethod.MakeGenericMethod([Windows.Storage.Streams.IBuffer], [uint32]).Invoke($null, @($rOp))
        }
        if ($script:ReadTask.IsCompleted) {
            if ($script:ReadTask.IsFaulted) {
                $script:ReadTask = $null
                $script:PeerConnected = $false
                Set-PeerStatus "Trang thai: Mat ket noi voi dien thoai."
                Append-ChatLine "[Ngat ket noi] Luong doc Bluetooth bi dong."
                return
            }
            $resBuf = $script:ReadTask.GetAwaiter().GetResult()
            $script:ReadTask = $null
            if ($null -eq $resBuf -or $resBuf.Length -eq 0) {
                $script:PeerConnected = $false
                Set-PeerStatus "Trang thai: Mat ket noi voi dien thoai."
                Append-ChatLine "[Ngat ket noi] Thiet bi ben kia da dong ket noi."
                return
            }
            $chunk = [Windows.Security.Cryptography.CryptographicBuffer]::ConvertBinaryToString(
                [Windows.Security.Cryptography.BinaryStringEncoding]::Utf8,
                $resBuf
            )
            $script:PendingBuffer += $chunk
            while ($script:PendingBuffer.Contains("`n")) {
                $nl = $script:PendingBuffer.IndexOf("`n")
                $line = $script:PendingBuffer.Substring(0, $nl).Trim()
                $script:PendingBuffer = $script:PendingBuffer.Substring($nl + 1)
                if ($line.Length -gt 0) {
                    $ts = (Get-Date).ToString("HH:mm:ss")
                    try {
                        $obj = $line | ConvertFrom-Json
                        $tag = $(if ($obj.s -eq 1) { " [SOS KHAN CAP]" } else { "" })
                        $gps = $(if ($null -ne $obj.la -and $null -ne $obj.ln) { " (GPS: $($obj.la), $($obj.ln))" } else { "" })
                        Append-ChatLine "[$ts]$tag $($obj.n): $($obj.m)$gps"
                    } catch {
                        Append-ChatLine "[$ts] Dien thoai: $line"
                    }
                }
            }
        }
    } catch {
        $script:ReadTask = $null
        Append-ChatLine "[Loi doc BT] $($_.Exception.Message)"
    }
})

$btnWinBt.Add_Click({
    try { Start-Process "ms-settings:bluetooth" } catch {}
})

$btnScan.Add_Click({
    $btnScan.Enabled = $false
    $cmbDevices.Items.Clear()
    $script:ScannedDevices = @()
    $seenIds = New-Object 'System.Collections.Generic.HashSet[string]'
    Append-ChatLine "[Dang quet ~10s] Dang tim ca thiet bi da ghep & chua ghep quanh day... (Hay mo man hinh Bluetooth tren dien thoai de may tinh nhin thay!)"
    [System.Windows.Forms.Application]::DoEvents()
    try {
        foreach ($paired in @($true, $false)) {
            $selector = [Windows.Devices.Bluetooth.BluetoothDevice]::GetDeviceSelectorFromPairingState($paired)
            $devs = Await-WinRtOp -Op ([Windows.Devices.Enumeration.DeviceInformation]::FindAllAsync($selector)) -ResultType ([Windows.Devices.Enumeration.DeviceInformationCollection])
            $tag = if ($paired) { "Da ghep" } else { "Chua ghep" }
            foreach ($d in $devs) {
                if (-not $seenIds.Add($d.Id)) { continue }
                $labelName = if ([string]::IsNullOrWhiteSpace($d.Name)) { $d.Id } else { $d.Name }
                $script:ScannedDevices += $d
                $cmbDevices.Items.Add("$labelName [$tag]") | Out-Null
            }
        }
        if ($cmbDevices.Items.Count -gt 0) {
            $cmbDevices.SelectedIndex = 0
            Append-ChatLine "[Quet xong] Tim thay $($cmbDevices.Items.Count) thiet bi Bluetooth. Chon dien thoai roi bam 'Ket noi'."
        } else {
            Append-ChatLine "[Khong thay] Chua thay may nao. Hay mo man hinh Cai dat Bluetooth tren dien thoai hoac bam 'Cai dat BT' de ghep noi voi '$($env:COMPUTERNAME)'."
        }
    } catch {
        Append-ChatLine "[Loi quet] $($_.Exception.Message)"
    } finally {
        $btnScan.Enabled = $true
    }
})

$btnConnect.Add_Click({
    $idx = $cmbDevices.SelectedIndex
    if ($idx -lt 0 -or $idx -ge $script:ScannedDevices.Count) {
        Append-ChatLine "[Chua chon] Bam 'Quet thiet bi BT' truoc de chon dien thoai."
        return
    }
    $devInfo = $script:ScannedDevices[$idx]
    Append-ChatLine "[Dang ket noi] Toi $($devInfo.Name)..."
    try {
        $btDev = Await-WinRtOp -Op ([Windows.Devices.Bluetooth.BluetoothDevice]::FromIdAsync($devInfo.Id)) -ResultType ([Windows.Devices.Bluetooth.BluetoothDevice])
        $svcId = [Windows.Devices.Bluetooth.Rfcomm.RfcommServiceId]::FromUuid($RFCOMM_UUID)
        $res = Await-WinRtOp -Op ($btDev.GetRfcommServicesForIdAsync($svcId, [Windows.Devices.Bluetooth.BluetoothCacheMode]::Uncached)) -ResultType ([Windows.Devices.Bluetooth.Rfcomm.RfcommDeviceServicesResult])
        if ($res.Services.Count -eq 0) {
            Append-ChatLine "[Chua san sang] Khong tim thay dich vu AI Omni SOS tren $($devInfo.Name). Hay bat 'Bluetooth Mesh' trong app dien thoai truoc!"
            return
        }
        $service = $res.Services[0]
        $sock = New-Object Windows.Networking.Sockets.StreamSocket
        Await-WinRtAction -Action ($sock.ConnectAsync($service.ConnectionHostName, $service.ConnectionServiceName, [Windows.Networking.Sockets.SocketProtectionLevel]::PlainSocket))
        Start-SocketReader -Socket $sock -Label $devInfo.Name
        Send-RfcommMessage -Text "May tinh PC da ket noi voi ban!" -IsSos $false
    } catch {
        Append-ChatLine "[Loi ket noi] $($_.Exception.Message)"
    }
})

$btnSend.Add_Click({
    $msg = $txtInput.Text
    $txtInput.Clear()
    Send-RfcommMessage -Text $msg -IsSos $false
})
$btnSos.Add_Click({
    Send-RfcommMessage -Text "SOS khan cap tu May tinh!" -IsSos $true
})
$txtInput.Add_KeyDown({
    if ($_.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
        $_.SuppressKeyPress = $true
        $msg = $txtInput.Text
        $txtInput.Clear()
        Send-RfcommMessage -Text $msg -IsSos $false
    }
})

$form.Add_Shown({
    try {
        $adapter = Await-WinRtOp -Op ([Windows.Devices.Bluetooth.BluetoothAdapter]::GetDefaultAsync()) -ResultType ([Windows.Devices.Bluetooth.BluetoothAdapter])
        if ($null -eq $adapter) {
            Append-ChatLine "[Loi] Khong tim thay bo thu phat Bluetooth tren may tinh."
            return
        }
        $bleNote = if ($adapter.IsLowEnergySupported) { "BLE + Classic OK" } else { "Bluetooth Classic RFCOMM OK (Card may tinh khong co BLE)" }

        $svcId = [Windows.Devices.Bluetooth.Rfcomm.RfcommServiceId]::FromUuid($RFCOMM_UUID)
        $script:Provider = Await-WinRtOp -Op ([Windows.Devices.Bluetooth.Rfcomm.RfcommServiceProvider]::CreateAsync($svcId)) -ResultType ([Windows.Devices.Bluetooth.Rfcomm.RfcommServiceProvider])
        $script:Listener = New-Object Windows.Networking.Sockets.StreamSocketListener
        $script:Listener.add_ConnectionReceived({
            param($s, $e)
            $form.BeginInvoke([Action[object]]{
                param($sock)
                Start-SocketReader -Socket $sock -Label "Dien thoai"
            }, $e.Socket) | Out-Null
        })
        Await-WinRtAction -Action ($script:Listener.BindServiceNameAsync($script:Provider.ServiceId.AsString(), [Windows.Networking.Sockets.SocketProtectionLevel]::PlainSocket))
        $script:Provider.StartAdvertising($script:Listener, $true)
        $script:PollTimer.Start()
        Set-PeerStatus "Trang thai: Ten may: $($env:COMPUTERNAME) | Classic RFCOMM OK | Dang cho ket noi..."
        Append-ChatLine "San sang ($bleNote)! Ten may tinh nay la '$($env:COMPUTERNAME)'."
        Append-ChatLine "Meo ket noi nhanh: mo Bluetooth Settings tren dien thoai roi bam 'Quet thiet bi BT' o day (hoac bam 'Cai dat BT' de ghep 1 lan)."
    } catch {
        Append-ChatLine "[Loi khoi dong Bluetooth] $($_.Exception.Message)"
    }
})

$form.Add_FormClosing({
    try { $script:PollTimer.Stop() } catch {}
    try { if ($null -ne $script:Provider) { $script:Provider.StopAdvertising() } } catch {}
    try { if ($null -ne $script:Listener) { $script:Listener.Dispose() } } catch {}
    try { if ($null -ne $script:PeerSocket) { $script:PeerSocket.Dispose() } } catch {}
})

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)
