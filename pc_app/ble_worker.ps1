param([int]$Port)

$ErrorActionPreference = "Continue"
Add-Type -AssemblyName System.Runtime.WindowsRuntime

$null = [Windows.Devices.Bluetooth.BluetoothAdapter, Windows.Devices.Bluetooth, ContentType = WindowsRuntime]
$null = [Windows.Devices.Bluetooth.BluetoothDevice, Windows.Devices.Bluetooth, ContentType = WindowsRuntime]
$null = [Windows.Devices.Bluetooth.Rfcomm.RfcommServiceId, Windows.Devices.Bluetooth, ContentType = WindowsRuntime]
$null = [Windows.Devices.Enumeration.DeviceInformation, Windows.Devices.Enumeration, ContentType = WindowsRuntime]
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
$writeMethod = [Windows.Storage.Streams.IOutputStream].GetMethod("WriteAsync")
$readMethod = [Windows.Storage.Streams.IInputStream].GetMethod("ReadAsync")

$asTaskOp = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]
$asTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
})[0]
$asTaskProg = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperationWithProgress`2'
})[0]

function Await-Op {
    param($Op, [Type]$ResultType)
    return $asTaskOp.MakeGenericMethod($ResultType).Invoke($null, @($Op)).GetAwaiter().GetResult()
}

function Await-Action {
    param($Action)
    $asTaskAction.Invoke($null, @($Action)).GetAwaiter().GetResult() | Out-Null
}

function Encode-B64 {
    param([string]$Text)
    if ($null -eq $Text) { $Text = "" }
    return [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Text))
}

function Decode-B64 {
    param([string]$B64)
    if ([string]::IsNullOrEmpty($B64)) { return "" }
    return [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($B64))
}

$tcp = New-Object System.Net.Sockets.TcpClient("127.0.0.1", $Port)
$ns = $tcp.GetStream()
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$ipcReader = New-Object System.IO.StreamReader($ns, $utf8NoBom)
$ipcWriter = New-Object System.IO.StreamWriter($ns, $utf8NoBom)
$ipcWriter.AutoFlush = $true

function Send-Ipc {
    param([string]$Line)
    try {
        $ipcWriter.WriteLine($Line)
    } catch {}
}

$peerSocket = $null
$peerConnected = $false
$readTask = $null
$pendingBuf = ""

try {
    $adapter = Await-Op -Op ([Windows.Devices.Bluetooth.BluetoothAdapter]::GetDefaultAsync()) -ResultType ([Windows.Devices.Bluetooth.BluetoothAdapter])
    $bleFlag = if ($null -ne $adapter -and $adapter.IsLowEnergySupported) { "1" } else { "0" }
    Send-Ipc "READY|$($env:COMPUTERNAME)|$bleFlag"
} catch {
    Send-Ipc "READY|$($env:COMPUTERNAME)|0"
}

function Disconnect-Peer {
    param([string]$Reason)
    $script:peerConnected = $false
    $script:readTask = $null
    $script:pendingBuf = ""
    try { if ($null -ne $script:peerSocket) { $script:peerSocket.Dispose() } } catch {}
    $script:peerSocket = $null
    if ($Reason) {
        Send-Ipc ("DISCONNECTED|" + (Encode-B64 $Reason))
    }
}

$peerSocket = $null
$peerConnected = $false
$readTask = $null
$pendingBuf = ""

function Send-BtJson {
    param([string]$Text, [bool]$IsSos)
    if (-not $script:peerConnected -or $null -eq $script:peerSocket) {
        Send-Ipc ("ERR|" + (Encode-B64 "Chua ket noi Bluetooth voi dien thoai."))
        return
    }
    $obj = @{
        n = "May tinh PC"
        s = $(if ($IsSos) { 1 } else { 0 })
        m = $Text
        t = [int][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    }
    $json = ($obj | ConvertTo-Json -Compress) + "`n"
    try {
        $dw = New-Object Windows.Storage.Streams.DataWriter
        $dw.UnicodeEncoding = [Windows.Storage.Streams.UnicodeEncoding]::Utf8
        $dw.WriteString($json) | Out-Null
        $outBuf = $dw.DetachBuffer()
        $wOp = $writeMethod.Invoke($script:peerSocket.OutputStream, @($outBuf))
        $wTask = $asTaskProg.MakeGenericMethod([uint32], [uint32]).Invoke($null, @($wOp))
        $null = $wTask.GetAwaiter().GetResult()
        Send-Ipc ("SENT|" + (Encode-B64 $Text) + "|" + $(if ($IsSos) { "1" } else { "0" }))
    } catch {
        Send-Ipc ("ERR|" + (Encode-B64 ("Loi gui tin: " + $_.Exception.Message)))
        Disconnect-Peer "Mat ket noi khi gui tin"
    }
}

$running = $true
while ($running -and $tcp.Connected) {
    while ($ns.DataAvailable) {
        $cmdLine = $ipcReader.ReadLine()
        if ($null -eq $cmdLine) { $running = $false; break }
        $parts = $cmdLine.Split('|', 3)
        $cmd = $parts[0]

        if ($cmd -eq "QUIT") {
            $running = $false
            break
        } elseif ($cmd -eq "SCAN") {
            try {
                $seen = New-Object 'System.Collections.Generic.HashSet[string]'
                $list = @()
                foreach ($paired in @($true, $false)) {
                    $sel = [Windows.Devices.Bluetooth.BluetoothDevice]::GetDeviceSelectorFromPairingState($paired)
                    $devs = Await-Op -Op ([Windows.Devices.Enumeration.DeviceInformation]::FindAllAsync($sel)) -ResultType ([Windows.Devices.Enumeration.DeviceInformationCollection])
                    foreach ($d in $devs) {
                        if (-not $seen.Add($d.Id)) { continue }
                        $nm = if ([string]::IsNullOrWhiteSpace($d.Name)) { $d.Id } else { $d.Name }
                        $list += @{ id = $d.Id; name = $nm; paired = $paired }
                    }
                }
                $jsonArr = if ($list.Count -eq 0) { "[]" } elseif ($list.Count -eq 1) { "[" + ($list[0] | ConvertTo-Json -Compress) + "]" } else { ($list | ConvertTo-Json -Compress) }
                Send-Ipc ("SCAN_DONE|" + (Encode-B64 $jsonArr))
            } catch {
                Send-Ipc ("ERR|" + (Encode-B64 ("Loi quet Bluetooth: " + $_.Exception.Message)))
                Send-Ipc ("SCAN_DONE|" + (Encode-B64 "[]"))
            }
        } elseif ($cmd -eq "CONNECT" -and $parts.Length -ge 2) {
            $devId = Decode-B64 $parts[1]
            Disconnect-Peer ""
            try {
                $btDev = Await-Op -Op ([Windows.Devices.Bluetooth.BluetoothDevice]::FromIdAsync($devId)) -ResultType ([Windows.Devices.Bluetooth.BluetoothDevice])
                $svcId = [Windows.Devices.Bluetooth.Rfcomm.RfcommServiceId]::FromUuid($RFCOMM_UUID)
                $res = Await-Op -Op ($btDev.GetRfcommServicesForIdAsync($svcId, [Windows.Devices.Bluetooth.BluetoothCacheMode]::Uncached)) -ResultType ([Windows.Devices.Bluetooth.Rfcomm.RfcommDeviceServicesResult])
                if ($res.Services.Count -eq 0) {
                    Send-Ipc ("ERR|" + (Encode-B64 "Khong thay dich vu AI Omni SOS tren thiet bi nay. Hay bat 'Bluetooth Mesh' trong app dien thoai truoc!"))
                } else {
                    $service = $res.Services[0]
                    $sock = New-Object Windows.Networking.Sockets.StreamSocket
                    Await-Action -Action ($sock.ConnectAsync($service.ConnectionHostName, $service.ConnectionServiceName, [Windows.Networking.Sockets.SocketProtectionLevel]::PlainSocket))
                    $script:peerSocket = $sock
                    $script:peerConnected = $true
                    $script:readTask = $null
                    $script:pendingBuf = ""
                    $devName = if ([string]::IsNullOrWhiteSpace($btDev.Name)) { "Dien thoai" } else { $btDev.Name }
                    Send-Ipc ("CONNECTED|" + (Encode-B64 $devName))
                    Send-BtJson -Text "May tinh PC da ket noi voi ban!" -IsSos $false
                }
            } catch {
                Send-Ipc ("ERR|" + (Encode-B64 ("Khong ket noi duoc: " + $_.Exception.Message)))
            }
        } elseif ($cmd -eq "DISCONNECT") {
            Disconnect-Peer "Da ngat ket noi"
        } elseif ($cmd -eq "SEND" -and $parts.Length -ge 3) {
            $msgText = Decode-B64 $parts[1]
            $isSos = ($parts[2] -eq "1")
            Send-BtJson -Text $msgText -IsSos $isSos
        }
    }

    if ($script:peerConnected -and $null -ne $script:peerSocket) {
        try {
            if ($null -eq $script:readTask) {
                $inBuf = (New-Object Windows.Storage.Streams.Buffer(1024)).psobject.BaseObject
                $rOp = $readMethod.Invoke($script:peerSocket.InputStream, @($inBuf, [uint32]1024, [Windows.Storage.Streams.InputStreamOptions]::Partial))
                $script:readTask = $asTaskProg.MakeGenericMethod([Windows.Storage.Streams.IBuffer], [uint32]).Invoke($null, @($rOp))
            }
            if ($script:readTask.IsCompleted) {
                if ($script:readTask.IsFaulted) {
                    Disconnect-Peer "Mat ket noi Bluetooth"
                } else {
                    $resBuf = $script:readTask.GetAwaiter().GetResult()
                    $script:readTask = $null
                    if ($null -eq $resBuf -or $resBuf.Length -eq 0) {
                        Disconnect-Peer "Thiet bi ben kia da dong ket noi"
                    } else {
                        $chunk = [Windows.Security.Cryptography.CryptographicBuffer]::ConvertBinaryToString([Windows.Security.Cryptography.BinaryStringEncoding]::Utf8, $resBuf)
                        $script:pendingBuf += $chunk
                        while ($script:pendingBuf.Contains("`n")) {
                            $nl = $script:pendingBuf.IndexOf("`n")
                            $line = $script:pendingBuf.Substring(0, $nl).Trim()
                            $script:pendingBuf = $script:pendingBuf.Substring($nl + 1)
                            if ($line.Length -gt 0) {
                                Send-Ipc ("MSG|" + (Encode-B64 $line))
                            }
                        }
                    }
                }
            }
        } catch {
            Disconnect-Peer ("Loi doc du lieu: " + $_.Exception.Message)
        }
    }

    Start-Sleep -Milliseconds 75
}

Disconnect-Peer ""
try { $tcp.Close() } catch {}
