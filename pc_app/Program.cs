using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Media;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Microsoft.Win32;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Rfcomm;
using Windows.Devices.Enumeration;
using Windows.Foundation;
using Windows.Networking.Sockets;
using Windows.Storage.Streams;
using Brush = System.Windows.Media.Brush;
using Brushes = System.Windows.Media.Brushes;
using Image = System.Windows.Controls.Image;

namespace AiOmniSosPc
{
    public class BtDeviceItem
    {
        public string Id { get; set; }
        public string Name { get; set; }
        public bool Paired { get; set; }
        public string DisplayLabel
        {
            get { return Name + (Paired ? "  [Đã ghép]" : "  [Chưa ghép]"); }
        }
    }

    public class WinMmVoiceEngine : IDisposable
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct WAVEFORMATEX
        {
            public ushort wFormatTag;
            public ushort nChannels;
            public uint nSamplesPerSec;
            public uint nAvgBytesPerSec;
            public ushort nBlockAlign;
            public ushort wBitsPerSample;
            public ushort cbSize;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct WAVEHDR
        {
            public IntPtr lpData;
            public uint dwBufferLength;
            public uint dwBytesRecorded;
            public IntPtr dwUser;
            public uint dwFlags;
            public uint dwLoops;
            public IntPtr lpNext;
            public IntPtr reserved;
        }

        private delegate void WaveInProc(IntPtr hwi, uint uMsg, IntPtr dwInstance, IntPtr dwParam1, IntPtr dwParam2);

        private const int CALLBACK_FUNCTION = 0x00030000;
        private const int WIM_DATA = 0x03C0;
        private const uint WHDR_DONE = 0x00000001;

        [DllImport("winmm.dll")]
        private static extern int waveOutOpen(out IntPtr phwo, int uDeviceID, ref WAVEFORMATEX lpFormat, IntPtr dwCallback, IntPtr dwInstance, int fdwOpen);
        [DllImport("winmm.dll")]
        private static extern int waveOutPrepareHeader(IntPtr hwo, IntPtr lpWaveOutHdr, int uSize);
        [DllImport("winmm.dll")]
        private static extern int waveOutUnprepareHeader(IntPtr hwo, IntPtr lpWaveOutHdr, int uSize);
        [DllImport("winmm.dll")]
        private static extern int waveOutWrite(IntPtr hwo, IntPtr lpWaveOutHdr, int uSize);
        [DllImport("winmm.dll")]
        private static extern int waveOutReset(IntPtr hwo);
        [DllImport("winmm.dll")]
        private static extern int waveOutClose(IntPtr hwo);

        [DllImport("winmm.dll")]
        private static extern int waveInOpen(out IntPtr phwi, int uDeviceID, ref WAVEFORMATEX lpFormat, WaveInProc dwCallback, IntPtr dwInstance, int fdwOpen);
        [DllImport("winmm.dll")]
        private static extern int waveInPrepareHeader(IntPtr hwi, IntPtr lpWaveInHdr, int uSize);
        [DllImport("winmm.dll")]
        private static extern int waveInUnprepareHeader(IntPtr hwi, IntPtr lpWaveInHdr, int uSize);
        [DllImport("winmm.dll")]
        private static extern int waveInAddBuffer(IntPtr hwi, IntPtr lpWaveInHdr, int uSize);
        [DllImport("winmm.dll")]
        private static extern int waveInStart(IntPtr hwi);
        [DllImport("winmm.dll")]
        private static extern int waveInStop(IntPtr hwi);
        [DllImport("winmm.dll")]
        private static extern int waveInReset(IntPtr hwi);
        [DllImport("winmm.dll")]
        private static extern int waveInClose(IntPtr hwi);

        private IntPtr _hWaveOut = IntPtr.Zero;
        private readonly object _outLock = new object();
        private readonly List<IntPtr> _activeOutHdrs = new List<IntPtr>();

        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        private class MMDeviceEnumeratorCom { }

        [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDeviceEnumerator
        {
            int EnumAudioEndpoints(int dataFlow, int dwStateMask, out IntPtr ppDevices);
            int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppEndpoint);
        }

        [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDevice
        {
            int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
            int OpenPropertyStore(int stgmAccess, out IntPtr ppProperties);
            int GetId([MarshalAs(UnmanagedType.LPWStr)] out string ppstrId);
            int GetState(out uint pdwState);
        }

        [Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IAudioClient
        {
            int Initialize(int ShareMode, int StreamFlags, long hnsBufferDuration, long hnsPeriodicity, IntPtr pFormat, ref Guid AudioSessionGuid);
            int GetBufferSize(out uint pNumBufferFrames);
            int GetStreamLatency(out long phnsLatency);
            int GetCurrentPadding(out uint pNumPaddingFrames);
            int IsFormatSupported(int ShareMode, IntPtr pFormat, out IntPtr ppClosestMatch);
            int GetMixFormat(out IntPtr ppDeviceFormat);
            int GetDevicePeriod(out long phnsDefaultDevicePeriod, out long phnsMinimumDevicePeriod);
            int Start();
            int Stop();
            int Reset();
            int SetEventHandle(IntPtr eventHandle);
            int GetService(ref Guid riid, [MarshalAs(UnmanagedType.IUnknown)] out object ppv);
        }

        [Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IAudioCaptureClient
        {
            int GetBuffer(out IntPtr ppData, out uint pNumFramesToRead, out uint pdwFlags, out ulong pu64DevicePosition, out ulong pu64QPCPosition);
            int ReleaseBuffer(uint NumFramesRead);
            int GetNextPacketSize(out uint pNumFramesInNextPacket);
        }

        private volatile bool _capturing = false;
        private Thread _captureThread;
        private Thread _senderThread;
        private readonly object _queueLock = new object();
        private readonly Queue<byte[]> _pendingFrames = new Queue<byte[]>();
        private readonly AutoResetEvent _queueSignal = new AutoResetEvent(false);
        private Action<byte[]> _onCapturedFrame;
        private volatile int _recentPeakInt16 = 0;
        public string LastCaptureError { get; private set; }
        public string LastCaptureInfo { get; private set; }
        public int ConsumePeakPercent()
        {
            int p = _recentPeakInt16;
            _recentPeakInt16 = 0;
            return Math.Min(100, (int)Math.Round(p * 100.0 / 32767.0));
        }

        private static WAVEFORMATEX Create8kMonoFormat()
        {
            return new WAVEFORMATEX
            {
                wFormatTag = 1,
                nChannels = 1,
                nSamplesPerSec = 8000,
                wBitsPerSample = 16,
                nBlockAlign = 2,
                nAvgBytesPerSec = 16000,
                cbSize = 0
            };
        }

        public void PlayPcm(byte[] pcm)
        {
            if (pcm == null || pcm.Length == 0) return;
            lock (_outLock)
            {
                if (_hWaveOut == IntPtr.Zero)
                {
                    WAVEFORMATEX fmt = Create8kMonoFormat();
                    int res = waveOutOpen(out _hWaveOut, -1, ref fmt, IntPtr.Zero, IntPtr.Zero, 0);
                    if (res != 0)
                    {
                        _hWaveOut = IntPtr.Zero;
                        return;
                    }
                }
                CleanupFinishedOutHeaders();

                IntPtr bufPtr = Marshal.AllocHGlobal(pcm.Length);
                Marshal.Copy(pcm, 0, bufPtr, pcm.Length);
                var hdr = new WAVEHDR
                {
                    lpData = bufPtr,
                    dwBufferLength = (uint)pcm.Length,
                    dwFlags = 0
                };
                IntPtr hdrPtr = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(WAVEHDR)));
                Marshal.StructureToPtr(hdr, hdrPtr, false);

                if (waveOutPrepareHeader(_hWaveOut, hdrPtr, Marshal.SizeOf(typeof(WAVEHDR))) == 0)
                {
                    waveOutWrite(_hWaveOut, hdrPtr, Marshal.SizeOf(typeof(WAVEHDR)));
                    _activeOutHdrs.Add(hdrPtr);
                }
                else
                {
                    Marshal.FreeHGlobal(bufPtr);
                    Marshal.FreeHGlobal(hdrPtr);
                }
            }
        }

        private void CleanupFinishedOutHeaders()
        {
            for (int i = _activeOutHdrs.Count - 1; i >= 0; i--)
            {
                IntPtr hdrPtr = _activeOutHdrs[i];
                var hdr = (WAVEHDR)Marshal.PtrToStructure(hdrPtr, typeof(WAVEHDR));
                if ((hdr.dwFlags & WHDR_DONE) != 0)
                {
                    waveOutUnprepareHeader(_hWaveOut, hdrPtr, Marshal.SizeOf(typeof(WAVEHDR)));
                    if (hdr.lpData != IntPtr.Zero) Marshal.FreeHGlobal(hdr.lpData);
                    Marshal.FreeHGlobal(hdrPtr);
                    _activeOutHdrs.RemoveAt(i);
                }
            }
        }

        public void StopPlayback()
        {
            lock (_outLock)
            {
                if (_hWaveOut != IntPtr.Zero)
                {
                    try { waveOutReset(_hWaveOut); } catch { }
                    CleanupFinishedOutHeaders();
                    foreach (IntPtr hdrPtr in _activeOutHdrs)
                    {
                        var hdr = (WAVEHDR)Marshal.PtrToStructure(hdrPtr, typeof(WAVEHDR));
                        try { waveOutUnprepareHeader(_hWaveOut, hdrPtr, Marshal.SizeOf(typeof(WAVEHDR))); } catch { }
                        if (hdr.lpData != IntPtr.Zero) Marshal.FreeHGlobal(hdr.lpData);
                        Marshal.FreeHGlobal(hdrPtr);
                    }
                    _activeOutHdrs.Clear();
                    try { waveOutClose(_hWaveOut); } catch { }
                    _hWaveOut = IntPtr.Zero;
                }
            }
        }

        public bool StartCapture(Action<byte[]> onFrame)
        {
            if (_capturing) return true;
            _onCapturedFrame = onFrame;
            LastCaptureError = null;
            LastCaptureInfo = null;
            lock (_queueLock) { _pendingFrames.Clear(); }

            var readyEvent = new ManualResetEventSlim(false);
            bool initOk = false;
            _capturing = true;

            _senderThread = new Thread(delegate()
            {
                while (_capturing)
                {
                    _queueSignal.WaitOne(100);
                    while (_capturing)
                    {
                        byte[] frame = null;
                        lock (_queueLock)
                        {
                            if (_pendingFrames.Count > 0)
                                frame = _pendingFrames.Dequeue();
                        }
                        if (frame == null) break;
                        try
                        {
                            Action<byte[]> cb = _onCapturedFrame;
                            if (cb != null) cb(frame);
                        }
                        catch { }
                    }
                }
            }) { IsBackground = true, Name = "BtVoiceSender" };
            _senderThread.Start();

            _captureThread = new Thread(delegate()
            {
                IAudioClient ac = null;
                IAudioCaptureClient cc = null;
                IntPtr pFmt = IntPtr.Zero;
                try
                {
                    var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
                    IMMDevice dev;
                    int rc = enumerator.GetDefaultAudioEndpoint(1, 0, out dev);
                    if (rc != 0 || dev == null)
                    {
                        rc = enumerator.GetDefaultAudioEndpoint(1, 2, out dev);
                    }
                    if (rc != 0 || dev == null)
                    {
                        LastCaptureError = "Chưa có micro mặc định trên máy tính (rc=0x" + rc.ToString("X") + ").";
                        readyEvent.Set();
                        return;
                    }

                    Guid iidAC = new Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2");
                    object oAC;
                    rc = dev.Activate(ref iidAC, 23, IntPtr.Zero, out oAC);
                    if (rc != 0 || oAC == null)
                    {
                        LastCaptureError = "Không kích hoạt được thiết bị micro (rc=0x" + rc.ToString("X") + ").";
                        readyEvent.Set();
                        return;
                    }
                    ac = (IAudioClient)oAC;

                    rc = ac.GetMixFormat(out pFmt);
                    if (rc != 0 || pFmt == IntPtr.Zero)
                    {
                        LastCaptureError = "Không đọc được định dạng micro (rc=0x" + rc.ToString("X") + ").";
                        readyEvent.Set();
                        return;
                    }

                    ushort fmtTag = (ushort)Marshal.ReadInt16(pFmt, 0);
                    ushort channels = Math.Max((ushort)1, (ushort)Marshal.ReadInt16(pFmt, 2));
                    int srcRate = Math.Max(8000, Marshal.ReadInt32(pFmt, 4));
                    ushort blockAlign = Math.Max((ushort)2, (ushort)Marshal.ReadInt16(pFmt, 12));
                    ushort bits = Math.Max((ushort)8, (ushort)Marshal.ReadInt16(pFmt, 14));
                    bool isFloat = (fmtTag == 3) || (fmtTag == 0xFFFE && Marshal.ReadInt32(pFmt, 24) == 3);

                    Guid sg = Guid.Empty;
                    rc = ac.Initialize(0, 0, 1000000, 0, pFmt, ref sg);
                    if (rc != 0)
                    {
                        LastCaptureError = "Micro đang bị chiếm hoặc không hỗ trợ WASAPI shared (rc=0x" + rc.ToString("X") + ").";
                        readyEvent.Set();
                        return;
                    }

                    Guid iidCC = new Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317");
                    object oCC;
                    rc = ac.GetService(ref iidCC, out oCC);
                    if (rc != 0 || oCC == null)
                    {
                        LastCaptureError = "Không tạo được luồng thu WASAPI (rc=0x" + rc.ToString("X") + ").";
                        readyEvent.Set();
                        return;
                    }
                    cc = (IAudioCaptureClient)oCC;

                    rc = ac.Start();
                    if (rc != 0)
                    {
                        LastCaptureError = "Không bắt đầu thu micro được (rc=0x" + rc.ToString("X") + ").";
                        readyEvent.Set();
                        return;
                    }

                    LastCaptureInfo = string.Format("WASAPI {0}Hz {1}ch {2}-bit", srcRate, channels, bits);
                    initOk = true;
                    readyEvent.Set();

                    byte[] chunk = new byte[1600]; // 100ms @ 8kHz mono PCM16
                    int chunkPos = 0;
                    double ratio = 8000.0 / srcRate;
                    double acc = 0.0;
                    double bucketSum = 0.0;
                    int bucketCount = 0;

                    while (_capturing)
                    {
                        uint pkt = 0;
                        if (cc.GetNextPacketSize(out pkt) != 0 || pkt == 0)
                        {
                            Thread.Sleep(15);
                            continue;
                        }
                        while (_capturing && cc.GetNextPacketSize(out pkt) == 0 && pkt > 0)
                        {
                            IntPtr pData;
                            uint nFrames, flags;
                            ulong dp, qp;
                            if (cc.GetBuffer(out pData, out nFrames, out flags, out dp, out qp) != 0)
                                break;
                            try
                            {
                                bool silent = (flags & 2) != 0 || pData == IntPtr.Zero;
                                int byteCount = (int)nFrames * blockAlign;
                                byte[] raw = silent ? null : new byte[byteCount];
                                if (!silent) Marshal.Copy(pData, raw, 0, byteCount);

                                for (int f = 0; f < (int)nFrames; f++)
                                {
                                    float mono = 0f;
                                    if (!silent)
                                    {
                                        int fOff = f * blockAlign;
                                        for (int c = 0; c < channels; c++)
                                        {
                                            int cOff = fOff + c * (bits / 8);
                                            if (isFloat && bits == 32 && cOff + 4 <= raw.Length)
                                                mono += BitConverter.ToSingle(raw, cOff);
                                            else if (bits == 16 && cOff + 2 <= raw.Length)
                                                mono += BitConverter.ToInt16(raw, cOff) / 32768f;
                                            else if (bits == 32 && cOff + 4 <= raw.Length)
                                                mono += BitConverter.ToInt32(raw, cOff) / 2147483648f;
                                        }
                                        mono /= channels;
                                    }

                                    bucketSum += mono;
                                    bucketCount++;
                                    acc += ratio;
                                    while (acc >= 1.0)
                                    {
                                        acc -= 1.0;
                                        double avg = bucketCount > 0 ? (bucketSum / bucketCount) : 0.0;
                                        double boosted = avg * 2.8;
                                        int sVal = (int)Math.Round(boosted * 32767.0);
                                        if (sVal > 32767) sVal = 32767;
                                        if (sVal < -32768) sVal = -32768;
                                        int absVal = Math.Abs(sVal);
                                        if (absVal > _recentPeakInt16) _recentPeakInt16 = absVal;
                                        chunk[chunkPos++] = (byte)(sVal & 0xFF);
                                        chunk[chunkPos++] = (byte)((sVal >> 8) & 0xFF);
                                        if (chunkPos >= chunk.Length)
                                        {
                                            byte[] ready = new byte[chunk.Length];
                                            Array.Copy(chunk, 0, ready, 0, chunk.Length);
                                            lock (_queueLock)
                                            {
                                                while (_pendingFrames.Count >= 8) _pendingFrames.Dequeue();
                                                _pendingFrames.Enqueue(ready);
                                            }
                                            _queueSignal.Set();
                                            chunkPos = 0;
                                        }
                                        bucketSum = 0.0;
                                        bucketCount = 0;
                                    }
                                }
                            }
                            finally
                            {
                                try { cc.ReleaseBuffer(nFrames); } catch { }
                            }
                        }
                    }
                }
                catch (Exception ex)
                {
                    if (!initOk) LastCaptureError = "Lỗi thu micro PC: " + ex.Message;
                    readyEvent.Set();
                }
                finally
                {
                    try { if (ac != null) ac.Stop(); } catch { }
                    if (pFmt != IntPtr.Zero) try { Marshal.FreeCoTaskMem(pFmt); } catch { }
                    try { if (cc != null) Marshal.ReleaseComObject(cc); } catch { }
                    try { if (ac != null) Marshal.ReleaseComObject(ac); } catch { }
                }
            }) { IsBackground = true, Name = "WasapiMicCapture" };
            _captureThread.SetApartmentState(ApartmentState.MTA);
            _captureThread.Start();

            readyEvent.Wait(1200);
            if (!initOk)
            {
                StopCapture();
                return false;
            }
            return true;
        }

        public void StopCapture()
        {
            _capturing = false;
            try { _queueSignal.Set(); } catch { }
            try { if (_captureThread != null && _captureThread.IsAlive) _captureThread.Join(300); } catch { }
            try { if (_senderThread != null && _senderThread.IsAlive) _senderThread.Join(300); } catch { }
            _captureThread = null;
            _senderThread = null;
            lock (_queueLock) { _pendingFrames.Clear(); }
        }

        public void Dispose()
        {
            StopCapture();
            StopPlayback();
        }
    }

    public class MainWindow : Window
    {
        [DllImport("BluetoothApis.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool BluetoothEnableDiscovery(IntPtr hRadio, [MarshalAs(UnmanagedType.Bool)] bool fEnabled);

        private static readonly Guid RfcommUuid = new Guid("8f4f2a10-6b9e-4c45-9c12-7a8b9c0d1e2f");

        private class PeerConn
        {
            public string Key;
            public string Name;
            public StreamSocket Socket;
            public DataWriter Writer;
            public readonly object WriteLock = new object();
        }

        private RfcommServiceProvider _provider;
        private StreamSocketListener _listener;
        private readonly List<PeerConn> _peers = new List<PeerConn>();
        private readonly object _sockLock = new object();
        private readonly Dictionary<string, long> _autoCooldownMs = new Dictionary<string, long>();
        private volatile bool _peerConnected = false;
        private volatile bool _closing = false;

        private readonly WinMmVoiceEngine _voice = new WinMmVoiceEngine();
        private volatile int _callState = 0; // 0=idle, 1=outgoing, 2=ringing, 3=inCall
        private volatile bool _pttSpeaking = false;
        private string _callPeerName = "Điện thoại";

        private readonly Dictionary<string, string[]> _imgChunks = new Dictionary<string, string[]>();

        private TextBlock _statusBadgeText;
        private Border _statusBadge;
        private TextBlock _pcNameText;
        private Button _btnScan;
        private Button _btnConnect;
        private Button _btnDisconnect;
        private ListBox _deviceList;
        private TextBlock _gpsTitleText;
        private TextBlock _gpsCoordsText;
        private Button _btnOpenMap;
        private CheckBox _chkSound;

        private Border _callBanner;
        private TextBlock _callBannerText;
        private Button _btnCallAccept;
        private Button _btnCallEnd;

        private ScrollViewer _chatScroll;
        private StackPanel _chatStack;
        private TextBox _inputBox;
        private Button _btnCallToggle;
        private Button _btnPtt;
        private Button _btnPhoto;
        private Button _btnSend;
        private Button _btnSos;

        private readonly List<BtDeviceItem> _devices = new List<BtDeviceItem>();
        private readonly Dictionary<string, string> _lockedBeaconOrigins = new Dictionary<string, string>();
        private string _lastLat = null;
        private string _lastLng = null;

        public MainWindow()
        {
            Title = "AI Omni SOS • Bluetooth Rescue PC";
            Width = 1000;
            Height = 680;
            MinWidth = 800;
            MinHeight = 540;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = HexBrush("#090E17");

            BuildUi();
            Loaded += delegate { StartBluetoothAsync(); };
            Closed += delegate { ShutdownBluetooth(); };
        }

        private static T AwaitOp<T>(IAsyncOperation<T> op)
        {
            var ev = new ManualResetEventSlim(false);
            op.Completed = delegate { ev.Set(); };
            ev.Wait();
            return op.GetResults();
        }

        private static IBuffer AwaitReadOp(IAsyncOperationWithProgress<IBuffer, uint> op)
        {
            var ev = new ManualResetEventSlim(false);
            op.Completed = delegate { ev.Set(); };
            ev.Wait();
            return op.GetResults();
        }

        private static uint AwaitStoreOp(IAsyncOperation<uint> op)
        {
            var ev = new ManualResetEventSlim(false);
            op.Completed = delegate { ev.Set(); };
            ev.Wait();
            return op.GetResults();
        }

        private static void AwaitAction(IAsyncAction act)
        {
            var ev = new ManualResetEventSlim(false);
            act.Completed = delegate { ev.Set(); };
            ev.Wait();
            act.GetResults();
        }

        private static SolidColorBrush HexBrush(string hex)
        {
            return (SolidColorBrush)(new BrushConverter().ConvertFrom(hex));
        }

        private void BuildUi()
        {
            var root = new Grid();
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(60) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

            var header = new Border
            {
                Background = HexBrush("#11192B"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(0, 0, 0, 1),
                Padding = new Thickness(16, 10, 16, 10)
            };
            var headerGrid = new Grid();
            headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var titleStack = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            var logoPill = new Border
            {
                Background = HexBrush("#DC2626"),
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(9, 4, 9, 4),
                Margin = new Thickness(0, 0, 10, 0)
            };
            logoPill.Child = new TextBlock
            {
                Text = "SOS",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 13
            };
            titleStack.Children.Add(logoPill);

            var titleCol = new StackPanel();
            titleCol.Children.Add(new TextBlock
            {
                Text = "AI Omni • Trạm Cứu Hộ, Gọi Thoại & Ảnh Bluetooth PC",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 15
            });
            _pcNameText = new TextBlock
            {
                Text = "SOS • Trạm Cứu Hộ Nhóm Bluetooth (tự động ghép tối đa 4+ máy)",
                Foreground = HexBrush("#EF4444"),
                FontWeight = FontWeights.Bold,
                FontSize = 11.5
            };
            titleCol.Children.Add(_pcNameText);
            titleStack.Children.Add(titleCol);
            headerGrid.Children.Add(titleStack);

            var rightHeader = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(rightHeader, 1);

            _chkSound = new CheckBox
            {
                Content = "Âm báo",
                IsChecked = true,
                Foreground = HexBrush("#CBD5E1"),
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(0, 0, 12, 0),
                FontSize = 12
            };
            rightHeader.Children.Add(_chkSound);

            _statusBadge = new Border
            {
                Background = HexBrush("#1E293B"),
                BorderBrush = HexBrush("#38BDF8"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(12, 5, 12, 5),
                Margin = new Thickness(0, 0, 10, 0)
            };
            _statusBadgeText = new TextBlock
            {
                Text = "Chờ kết nối Bluetooth",
                Foreground = HexBrush("#7DD3FC"),
                FontSize = 12,
                FontWeight = FontWeights.SemiBold
            };
            _statusBadge.Child = _statusBadgeText;
            rightHeader.Children.Add(_statusBadge);

            var btnSettings = MakeButton("Cài đặt BT", "#1E293B", "#E2E8F0", 92, 32);
            btnSettings.Click += delegate
            {
                try { Process.Start("ms-settings:bluetooth"); } catch { }
            };
            rightHeader.Children.Add(btnSettings);

            headerGrid.Children.Add(rightHeader);
            header.Child = headerGrid;
            root.Children.Add(header);

            var body = new Grid();
            Grid.SetRow(body, 1);
            body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(290) });
            body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            var sidebar = new Border
            {
                Background = HexBrush("#0E1525"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(0, 0, 1, 0),
                Padding = new Thickness(14)
            };
            var sideGrid = new Grid();
            sideGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            sideGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            sideGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            var scanCol = new StackPanel();
            _btnScan = MakeButton("Quét thiết bị Bluetooth", "#10B981", "#052E16", double.NaN, 38);
            _btnScan.FontWeight = FontWeights.Bold;
            _btnScan.Click += delegate { TriggerScan(); };
            scanCol.Children.Add(_btnScan);
            scanCol.Children.Add(new TextBlock
            {
                Text = "Thiết bị xung quanh / đã ghép đôi:",
                Foreground = HexBrush("#94A3B8"),
                FontSize = 11.5,
                Margin = new Thickness(0, 12, 0, 6)
            });
            sideGrid.Children.Add(scanCol);

            _deviceList = new ListBox
            {
                Background = HexBrush("#131C31"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                Foreground = Brushes.White,
                FontSize = 12.5,
                Padding = new Thickness(4)
            };
            Grid.SetRow(_deviceList, 1);
            sideGrid.Children.Add(_deviceList);

            var bottomSide = new StackPanel { Margin = new Thickness(0, 10, 0, 0) };
            Grid.SetRow(bottomSide, 2);

            var connRow = new Grid();
            connRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            connRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            connRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(84) });

            _btnConnect = MakeButton("Kết nối máy đã chọn", "#0284C7", "#FFFFFF", double.NaN, 36);
            _btnConnect.FontWeight = FontWeights.Bold;
            _btnConnect.Click += delegate { TriggerConnect(); };
            connRow.Children.Add(_btnConnect);

            _btnDisconnect = MakeButton("Ngắt", "#334155", "#FCA5A5", 84, 36);
            _btnDisconnect.IsEnabled = false;
            _btnDisconnect.Click += delegate { DisconnectPeer("Đã ngắt kết nối Bluetooth."); };
            Grid.SetColumn(_btnDisconnect, 2);
            connRow.Children.Add(_btnDisconnect);
            bottomSide.Children.Add(connRow);

            var gpsCard = new Border
            {
                Background = HexBrush("#131C31"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(11),
                Margin = new Thickness(0, 12, 0, 0)
            };
            var gpsStack = new StackPanel();
            _gpsTitleText = new TextBlock
            {
                Text = "Vị trí GPS đồng đội",
                Foreground = HexBrush("#38BDF8"),
                FontWeight = FontWeights.Bold,
                FontSize = 12
            };
            _gpsCoordsText = new TextBlock
            {
                Text = "Chưa có tọa độ GPS gửi tới.",
                Foreground = HexBrush("#CBD5E1"),
                FontSize = 11.5,
                Margin = new Thickness(0, 4, 0, 8),
                TextWrapping = TextWrapping.Wrap
            };
            _btnOpenMap = MakeButton("Mở bản đồ Google Maps", "#1E293B", "#7DD3FC", double.NaN, 30);
            _btnOpenMap.IsEnabled = false;
            _btnOpenMap.Click += delegate
            {
                if (!string.IsNullOrEmpty(_lastLat) && !string.IsNullOrEmpty(_lastLng))
                {
                    try { Process.Start("https://maps.google.com/?q=" + _lastLat + "," + _lastLng); } catch { }
                }
            };
            gpsStack.Children.Add(_gpsTitleText);
            gpsStack.Children.Add(_gpsCoordsText);
            gpsStack.Children.Add(_btnOpenMap);
            var btnSyncServer = MakeButton("Tải điểm SOS Server", "#0F172A", "#FCA5A5", double.NaN, 28);
            btnSyncServer.Margin = new Thickness(0, 6, 0, 0);
            btnSyncServer.Click += delegate { FetchServerBeaconsAsync(); };
            gpsStack.Children.Add(btnSyncServer);
            gpsCard.Child = gpsStack;
            bottomSide.Children.Add(gpsCard);

            sideGrid.Children.Add(bottomSide);
            sidebar.Child = sideGrid;
            body.Children.Add(sidebar);

            // Right Chat + Call + Photo Panel
            var chatGrid = new Grid { Margin = new Thickness(16, 12, 16, 14) };
            Grid.SetColumn(chatGrid, 1);
            chatGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            chatGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            chatGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            chatGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            // Incoming / Active Call Banner
            _callBanner = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = HexBrush("#1E3A8A"),
                BorderBrush = HexBrush("#60A5FA"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(12, 8, 12, 8),
                Margin = new Thickness(0, 0, 0, 10)
            };
            var callGrid = new Grid();
            callGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            callGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            callGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            _callBannerText = new TextBlock
            {
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 13,
                VerticalAlignment = VerticalAlignment.Center
            };
            callGrid.Children.Add(_callBannerText);
            _btnCallAccept = MakeButton("Nghe máy", "#10B981", "#052E16", 92, 30);
            _btnCallAccept.FontWeight = FontWeights.Bold;
            _btnCallAccept.Margin = new Thickness(8, 0, 6, 0);
            _btnCallAccept.Click += delegate { AcceptVoiceCall(); };
            Grid.SetColumn(_btnCallAccept, 1);
            callGrid.Children.Add(_btnCallAccept);

            _btnCallEnd = MakeButton("Kết thúc", "#EF4444", "#FFFFFF", 90, 30);
            _btnCallEnd.FontWeight = FontWeights.Bold;
            _btnCallEnd.Click += delegate { EndVoiceCall(true); };
            Grid.SetColumn(_btnCallEnd, 2);
            callGrid.Children.Add(_btnCallEnd);
            _callBanner.Child = callGrid;
            chatGrid.Children.Add(_callBanner);

            var chatBoxBorder = new Border
            {
                Background = HexBrush("#0E1525"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(12)
            };
            Grid.SetRow(chatBoxBorder, 1);
            _chatScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            _chatStack = new StackPanel();
            _chatScroll.Content = _chatStack;
            chatBoxBorder.Child = _chatScroll;
            chatGrid.Children.Add(chatBoxBorder);

            // Row 2: Voice Call + Walkie-Talkie PTT + Photo buttons
            var mediaRow = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Margin = new Thickness(0, 10, 0, 0)
            };
            Grid.SetRow(mediaRow, 2);

            _btnCallToggle = MakeButton("Gọi thoại BT", "#0F766E", "#FFFFFF", 125, 34);
            _btnCallToggle.FontWeight = FontWeights.Bold;
            _btnCallToggle.IsEnabled = false;
            _btnCallToggle.Click += delegate
            {
                if (_callState == 0) StartVoiceCall();
                else EndVoiceCall(true);
            };
            mediaRow.Children.Add(_btnCallToggle);

            _btnPtt = MakeButton("Giữ để nói (Bộ đàm)", "#1E293B", "#7DD3FC", 170, 34);
            _btnPtt.FontWeight = FontWeights.Bold;
            _btnPtt.Margin = new Thickness(8, 0, 8, 0);
            _btnPtt.IsEnabled = false;
            _btnPtt.PreviewMouseLeftButtonDown += delegate { StartPtt(); };
            _btnPtt.PreviewMouseLeftButtonUp += delegate { StopPtt(); };
            _btnPtt.LostMouseCapture += delegate { if (_pttSpeaking) StopPtt(); };
            mediaRow.Children.Add(_btnPtt);

            _btnPhoto = MakeButton("Gửi ảnh qua BT", "#1D4ED8", "#FFFFFF", 136, 34);
            _btnPhoto.FontWeight = FontWeights.Bold;
            _btnPhoto.IsEnabled = false;
            _btnPhoto.Click += delegate { PickAndSendPhoto(); };
            mediaRow.Children.Add(_btnPhoto);
            chatGrid.Children.Add(mediaRow);

            // Row 3: Text Composer + SOS
            var composerGrid = new Grid { Margin = new Thickness(0, 10, 0, 0) };
            Grid.SetRow(composerGrid, 3);
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(98) });
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(116) });

            _inputBox = new TextBox
            {
                Background = HexBrush("#131C31"),
                Foreground = Brushes.White,
                CaretBrush = Brushes.White,
                BorderBrush = HexBrush("#334155"),
                BorderThickness = new Thickness(1),
                Padding = new Thickness(12, 10, 12, 10),
                FontSize = 13.5,
                VerticalContentAlignment = VerticalAlignment.Center
            };
            _inputBox.KeyDown += delegate(object s, KeyEventArgs e)
            {
                if (e.Key == Key.Enter)
                {
                    e.Handled = true;
                    SendCurrentInput(false);
                }
            };
            composerGrid.Children.Add(_inputBox);

            _btnSend = MakeButton("Gửi tin", "#0284C7", "#FFFFFF", 98, 42);
            _btnSend.FontWeight = FontWeights.Bold;
            _btnSend.Click += delegate { SendCurrentInput(false); };
            Grid.SetColumn(_btnSend, 2);
            composerGrid.Children.Add(_btnSend);

            _btnSos = MakeButton("PHÁT SOS", "#DC2626", "#FFFFFF", 116, 42);
            _btnSos.FontWeight = FontWeights.Bold;
            _btnSos.Click += delegate { SendCurrentInput(true); };
            Grid.SetColumn(_btnSos, 4);
            composerGrid.Children.Add(_btnSos);

            chatGrid.Children.Add(composerGrid);
            body.Children.Add(chatGrid);

            root.Children.Add(body);
            Content = root;

            AddSystemMessage("Đang khởi động máy chủ Bluetooth RFCOMM trên " + Environment.MachineName + "...");
        }

        private Button MakeButton(string text, string bgHex, string fgHex, double width, double height)
        {
            var btn = new Button
            {
                Content = text,
                Background = HexBrush(bgHex),
                Foreground = HexBrush(fgHex),
                BorderThickness = new Thickness(0),
                Height = height,
                Cursor = Cursors.Hand,
                FontSize = 12.5,
                Padding = new Thickness(12, 0, 12, 0)
            };
            if (!double.IsNaN(width)) btn.Width = width;
            return btn;
        }

        private void StartBluetoothAsync()
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                try { BluetoothEnableDiscovery(IntPtr.Zero, true); } catch { }
                try
                {
                    var adapter = AwaitOp(BluetoothAdapter.GetDefaultAsync());
                    bool hasBle = adapter != null && adapter.IsLowEnergySupported;

                    var svcId = RfcommServiceId.FromUuid(RfcommUuid);
                    _provider = AwaitOp(RfcommServiceProvider.CreateAsync(svcId));
                    _listener = new StreamSocketListener();
                    _listener.ConnectionReceived += delegate(StreamSocketListener s, StreamSocketListenerConnectionReceivedEventArgs args)
                    {
                        if (_closing) return;
                        string rAddr = "";
                        try { rAddr = args.Socket.Information.RemoteAddress.CanonicalName ?? ""; } catch { }
                        AttachPeerSocket(args.Socket, "Điện thoại", rAddr);
                        SendBtText("SOS PC da san sang ket noi nhom!", false, false);
                    };
                    AwaitAction(_listener.BindServiceNameAsync(_provider.ServiceId.AsString(), SocketProtectionLevel.PlainSocket));
                    _provider.StartAdvertising(_listener, true);

                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _pcNameText.Text = "SOS • Trạm Cứu Hộ Nhóm Bluetooth (" + (hasBle ? "BLE + RFCOMM" : "Classic RFCOMM • Gọi thoại & Ảnh") + ")";
                        _pcNameText.Foreground = HexBrush("#EF4444");
                        AddSystemMessage("Sẵn sàng! Đang tự động quét và kết nối nhóm SOS (tối đa 4+ máy) mà không cần bấm thủ công.");
                    }));

                    int autoPass = 0;
                    while (!_closing)
                    {
                        try
                        {
                            if (autoPass % 4 == 0)
                            {
                                try { BluetoothEnableDiscovery(IntPtr.Zero, true); } catch { }
                            }
                            if (CountPeers() < 4 && _callState == 0)
                            {
                                AutoScanAndConnectGroup(autoPass % 2 == 0);
                            }
                            autoPass++;
                            Thread.Sleep(10000);
                        }
                        catch { Thread.Sleep(5000); }
                    }
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        AddSystemMessage("Lỗi khởi tạo Bluetooth PC: " + ex.Message + " (Hãy bật Bluetooth trong Windows Settings).");
                    }));
                }
            });
        }

        private int CountPeers()
        {
            lock (_sockLock) { return _peers.Count; }
        }

        private bool HasPeerKey(string key, string remoteAddr)
        {
            lock (_sockLock)
            {
                foreach (var p in _peers)
                {
                    if (!string.IsNullOrEmpty(key) && p.Key == key) return true;
                    if (!string.IsNullOrEmpty(remoteAddr))
                    {
                        try
                        {
                            if (p.Socket.Information.RemoteAddress.CanonicalName == remoteAddr) return true;
                        }
                        catch { }
                    }
                }
                return false;
            }
        }

        private void AutoScanAndConnectGroup(bool includeUnpaired)
        {
            try
            {
                var found = new List<BtDeviceItem>();
                var seen = new HashSet<string>();
                bool[] modes = includeUnpaired ? new bool[] { true, false } : new bool[] { true };
                foreach (bool paired in modes)
                {
                    string sel = BluetoothDevice.GetDeviceSelectorFromPairingState(paired);
                    var devs = AwaitOp(DeviceInformation.FindAllAsync(sel));
                    foreach (var d in devs)
                    {
                        if (!seen.Add(d.Id)) continue;
                        string nm = string.IsNullOrWhiteSpace(d.Name) ? d.Id : d.Name;
                        found.Add(new BtDeviceItem { Id = d.Id, Name = nm, Paired = paired });
                    }
                }

                Dispatcher.BeginInvoke(new Action(delegate
                {
                    _devices.Clear();
                    _deviceList.Items.Clear();
                    foreach (var item in found)
                    {
                        _devices.Add(item);
                        _deviceList.Items.Add(item.DisplayLabel);
                    }
                    if (_devices.Count > 0 && _deviceList.SelectedIndex < 0) _deviceList.SelectedIndex = 0;
                }));

                long nowMs = DateTime.UtcNow.Ticks / 10000;
                var svcId = RfcommServiceId.FromUuid(RfcommUuid);
                foreach (var item in found)
                {
                    if (_closing || CountPeers() >= 6) break;
                    if (HasPeerKey(item.Id, null)) continue;
                    lock (_sockLock)
                    {
                        long lastTry;
                        if (_autoCooldownMs.TryGetValue(item.Id, out lastTry) && (nowMs - lastTry) < 35000) continue;
                        _autoCooldownMs[item.Id] = nowMs;
                    }
                    try
                    {
                        var btDev = AwaitOp(BluetoothDevice.FromIdAsync(item.Id));
                        string canonAddr = btDev.HostName != null ? btDev.HostName.CanonicalName : "";
                        if (HasPeerKey(item.Id, canonAddr)) continue;
                        var res = AwaitOp(btDev.GetRfcommServicesForIdAsync(svcId, BluetoothCacheMode.Uncached));
                        if (res.Services.Count == 0 || HasPeerKey(item.Id, canonAddr)) continue;
                        var service = res.Services[0];
                        var sock = new StreamSocket();
                        AwaitAction(sock.ConnectAsync(service.ConnectionHostName, service.ConnectionServiceName, SocketProtectionLevel.PlainSocket));
                        if (HasPeerKey(item.Id, canonAddr))
                        {
                            try { sock.Dispose(); } catch { }
                            continue;
                        }
                        string peerName = string.IsNullOrWhiteSpace(btDev.Name) ? item.Name : btDev.Name;
                        AttachPeerSocket(sock, peerName, item.Id);
                        SendBtText("SOS PC da tu dong ket noi vao nhom!", false, false);
                    }
                    catch { }
                }
            }
            catch { }
        }

        private void RefreshGroupBadgeUi(string logLine)
        {
            List<string> names = new List<string>();
            lock (_sockLock)
            {
                foreach (var p in _peers) names.Add(p.Name);
            }
            bool any = names.Count > 0;
            Dispatcher.BeginInvoke(new Action(delegate
            {
                _btnConnect.IsEnabled = true;
                _btnConnect.Content = "Kết nối máy đã chọn";
                _btnDisconnect.IsEnabled = any;
                _btnCallToggle.IsEnabled = any;
                _btnPtt.IsEnabled = any;
                _btnPhoto.IsEnabled = any;
                if (any)
                {
                    _statusBadge.Background = HexBrush("#064E3B");
                    _statusBadge.BorderBrush = HexBrush("#10B981");
                    _statusBadgeText.Text = names.Count > 1
                        ? "Nhóm SOS: " + names.Count + " máy"
                        : "Đã nối: " + names[0];
                    _statusBadgeText.Foreground = HexBrush("#6EE7B7");
                }
                else
                {
                    _statusBadge.Background = HexBrush("#1E293B");
                    _statusBadge.BorderBrush = HexBrush("#38BDF8");
                    _statusBadgeText.Text = "Chờ kết nối Bluetooth";
                    _statusBadgeText.Foreground = HexBrush("#7DD3FC");
                }
                if (!string.IsNullOrEmpty(logLine)) AddSystemMessage(logLine);
            }));
        }

        private void AttachPeerSocket(StreamSocket socket, string label, string deviceKey)
        {
            string rAddr = "";
            try { rAddr = socket.Information.RemoteAddress.CanonicalName ?? ""; } catch { }
            string key = !string.IsNullOrEmpty(deviceKey) ? deviceKey : (!string.IsNullOrEmpty(rAddr) ? rAddr : ("PEER_" + DateTime.UtcNow.Ticks));

            PeerConn conn;
            lock (_sockLock)
            {
                foreach (var existing in _peers)
                {
                    bool sameKey = !string.IsNullOrEmpty(deviceKey) && existing.Key == deviceKey;
                    bool sameAddr = !string.IsNullOrEmpty(rAddr) && existing.Socket != null;
                    if (sameAddr)
                    {
                        try { sameAddr = existing.Socket.Information.RemoteAddress.CanonicalName == rAddr; }
                        catch { sameAddr = false; }
                    }
                    if (sameKey || sameAddr)
                    {
                        try { socket.Dispose(); } catch { }
                        RefreshGroupBadgeUi(null);
                        return;
                    }
                }
                var writer = new DataWriter(socket.OutputStream);
                writer.UnicodeEncoding = Windows.Storage.Streams.UnicodeEncoding.Utf8;
                conn = new PeerConn { Key = key, Name = label, Socket = socket, Writer = writer };
                _peers.Add(conn);
                _peerConnected = true;
            }

            RefreshGroupBadgeUi("Đã ghép vào nhóm SOS (" + CountPeers() + " máy): " + label + "!");

            ThreadPool.QueueUserWorkItem(delegate
            {
                string pending = "";
                try
                {
                    var input = socket.InputStream;
                    while (!_closing)
                    {
                        var buf = new Windows.Storage.Streams.Buffer(4096);
                        var res = AwaitReadOp(input.ReadAsync(buf, 4096, InputStreamOptions.Partial));
                        if (res == null || res.Length == 0) break;

                        byte[] rawBytes;
                        using (var dr = DataReader.FromBuffer(res))
                        {
                            rawBytes = new byte[res.Length];
                            dr.ReadBytes(rawBytes);
                        }
                        pending += System.Text.Encoding.UTF8.GetString(rawBytes);
                        while (pending.Contains("\n"))
                        {
                            int nl = pending.IndexOf('\n');
                            string line = pending.Substring(0, nl).Trim();
                            pending = pending.Substring(nl + 1);
                            if (line.Length > 0)
                            {
                                ProcessRawLineFast(line);
                            }
                        }
                    }
                }
                catch { }
                finally
                {
                    RemoveSinglePeer(conn, label + " đã rời nhóm Bluetooth.");
                }
            });
        }

        private void RemoveSinglePeer(PeerConn conn, string reason)
        {
            bool removed = false;
            bool emptyAfter = true;
            lock (_sockLock)
            {
                removed = _peers.Remove(conn);
                emptyAfter = _peers.Count == 0;
                _peerConnected = !emptyAfter;
            }
            if (removed)
            {
                try { if (conn.Writer != null) { conn.Writer.DetachStream(); conn.Writer.Dispose(); } } catch { }
                try { if (conn.Socket != null) conn.Socket.Dispose(); } catch { }
                if (emptyAfter) EndVoiceCall(false);
                if (!_closing) RefreshGroupBadgeUi(reason);
            }
        }

        private void ProcessRawLineFast(string line)
        {
            // Fast path: audio PCM frames play directly on worker thread without UI Dispatcher lag
            if (line.Contains("\"tp\":\"aud\"") || line.Contains("\"tp\": \"aud\""))
            {
                try
                {
                    var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
                    var obj = ser.Deserialize<Dictionary<string, object>>(line);
                    if (obj != null && obj.ContainsKey("tp") && Convert.ToString(obj["tp"]) == "aud" && obj.ContainsKey("d"))
                    {
                        byte[] pcm = Convert.FromBase64String(Convert.ToString(obj["d"]));
                        _voice.PlayPcm(pcm);
                        return;
                    }
                }
                catch { }
            }
            string captured = line;
            Dispatcher.BeginInvoke(new Action(delegate { HandleIncomingBtJson(captured); }));
        }

        private void DisconnectPeer(string reason)
        {
            EndVoiceCall(false);
            List<PeerConn> snapshot;
            bool wasConnected;
            lock (_sockLock)
            {
                wasConnected = _peers.Count > 0;
                snapshot = new List<PeerConn>(_peers);
                _peers.Clear();
                _peerConnected = false;
            }
            foreach (var p in snapshot)
            {
                try { if (p.Writer != null) { p.Writer.DetachStream(); p.Writer.Dispose(); } } catch { }
                try { if (p.Socket != null) p.Socket.Dispose(); } catch { }
            }
            if (wasConnected && !_closing)
            {
                RefreshGroupBadgeUi(reason);
            }
        }

        private void ShutdownBluetooth()
        {
            _closing = true;
            try { _voice.Dispose(); } catch { }
            try { BluetoothEnableDiscovery(IntPtr.Zero, false); } catch { }
            DisconnectPeer(null);
            try { if (_provider != null) _provider.StopAdvertising(); } catch { }
            try { if (_listener != null) _listener.Dispose(); } catch { }
        }

        private void TriggerScan()
        {
            _btnScan.IsEnabled = false;
            _btnScan.Content = "Đang quét (~10s)...";
            AddSystemMessage("Đang quét thiết bị Bluetooth xung quanh & đã ghép đôi...");
            ThreadPool.QueueUserWorkItem(delegate
            {
                var found = new List<BtDeviceItem>();
                var seen = new HashSet<string>();
                try
                {
                    bool[] modes = new bool[] { true, false };
                    foreach (bool paired in modes)
                    {
                        string sel = BluetoothDevice.GetDeviceSelectorFromPairingState(paired);
                        var devs = AwaitOp(DeviceInformation.FindAllAsync(sel));
                        foreach (var d in devs)
                        {
                            if (!seen.Add(d.Id)) continue;
                            string nm = string.IsNullOrWhiteSpace(d.Name) ? d.Id : d.Name;
                            found.Add(new BtDeviceItem { Id = d.Id, Name = nm, Paired = paired });
                        }
                    }
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _devices.Clear();
                        _deviceList.Items.Clear();
                        foreach (var item in found)
                        {
                            _devices.Add(item);
                            _deviceList.Items.Add(item.DisplayLabel);
                        }
                        if (_devices.Count > 0)
                        {
                            _deviceList.SelectedIndex = 0;
                            AddSystemMessage("Tìm thấy " + _devices.Count + " thiết bị Bluetooth.");
                        }
                        else
                        {
                            AddSystemMessage("Chưa thấy thiết bị nào. Hãy mở Bluetooth trên điện thoại hoặc bấm 'Cài đặt BT' để ghép đôi.");
                        }
                        _btnScan.IsEnabled = true;
                        _btnScan.Content = "Quét thiết bị Bluetooth";
                    }));
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        AddSystemMessage("Lỗi quét Bluetooth: " + ex.Message);
                        _btnScan.IsEnabled = true;
                        _btnScan.Content = "Quét thiết bị Bluetooth";
                    }));
                }
            });
        }

        private void TriggerConnect()
        {
            int idx = _deviceList.SelectedIndex;
            if (idx < 0 || idx >= _devices.Count)
            {
                AddSystemMessage("Hãy bấm chọn 1 thiết bị trong danh sách bên trái trước khi bấm Kết nối.");
                return;
            }
            var dev = _devices[idx];
            _btnConnect.IsEnabled = false;
            _btnConnect.Content = "Đang nối...";
            AddSystemMessage("Đang kết nối tới " + dev.Name + "...");

            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    var btDev = AwaitOp(BluetoothDevice.FromIdAsync(dev.Id));
                    string canonAddr = btDev.HostName != null ? btDev.HostName.CanonicalName : "";
                    if (HasPeerKey(dev.Id, canonAddr))
                    {
                        Dispatcher.BeginInvoke(new Action(delegate
                        {
                            _btnConnect.IsEnabled = true;
                            _btnConnect.Content = "Kết nối máy đã chọn";
                            AddSystemMessage(dev.Name + " đã ở sẵn trong nhóm SOS rồi.");
                        }));
                        return;
                    }
                    var svcId = RfcommServiceId.FromUuid(RfcommUuid);
                    var res = AwaitOp(btDev.GetRfcommServicesForIdAsync(svcId, BluetoothCacheMode.Uncached));
                    if (res.Services.Count == 0)
                    {
                        Dispatcher.BeginInvoke(new Action(delegate
                        {
                            _btnConnect.IsEnabled = true;
                            _btnConnect.Content = "Kết nối máy đã chọn";
                            AddSystemMessage("Không tìm thấy dịch vụ AI Omni SOS trên " + dev.Name + ". Hãy bật 'Bluetooth Mesh' trong app điện thoại trước!");
                        }));
                        return;
                    }
                    var service = res.Services[0];
                    var sock = new StreamSocket();
                    AwaitAction(sock.ConnectAsync(service.ConnectionHostName, service.ConnectionServiceName, SocketProtectionLevel.PlainSocket));
                    string peerName = string.IsNullOrWhiteSpace(btDev.Name) ? dev.Name : btDev.Name;
                    AttachPeerSocket(sock, peerName, dev.Id);
                    SendBtText("SOS PC da ket noi voi ban!", false, false);
                }
                catch (Exception ex)
                {
                    bool alreadyUp = HasPeerKey(dev.Id, null) || (ex.Message != null && ex.Message.Contains("Only one usage"));
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _btnConnect.IsEnabled = true;
                        _btnConnect.Content = "Kết nối máy đã chọn";
                        if (alreadyUp)
                        {
                            RefreshGroupBadgeUi(dev.Name + " đã tự kết nối sẵn vào nhóm.");
                        }
                        else
                        {
                            AddSystemMessage("Không kết nối được: " + ex.Message);
                        }
                    }));
                }
            });
        }

        private void WriteRawLineSync(string jsonLine)
        {
            List<PeerConn> snapshot;
            lock (_sockLock)
            {
                if (_peers.Count == 0) return;
                snapshot = new List<PeerConn>(_peers);
            }
            foreach (var p in snapshot)
            {
                try
                {
                    lock (p.WriteLock)
                    {
                        p.Writer.WriteString(jsonLine + "\n");
                        AwaitStoreOp(p.Writer.StoreAsync());
                    }
                }
                catch
                {
                    RemoveSinglePeer(p, p.Name + " mất kết nối khi gửi.");
                }
            }
        }

        private void SendPacketAsync(Dictionary<string, object> payload, Action onSuccess)
        {
            var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
            string json = ser.Serialize(payload);
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    WriteRawLineSync(json);
                    if (onSuccess != null) Dispatcher.BeginInvoke(onSuccess);
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate { AddSystemMessage("Lỗi gửi Bluetooth: " + ex.Message); }));
                    DisconnectPeer("Mất kết nối khi gửi dữ liệu.");
                }
            });
        }

        private void SendCurrentInput(bool isSos)
        {
            string text = (_inputBox.Text ?? "").Trim();
            if (isSos && string.IsNullOrEmpty(text))
            {
                text = "SOS KHẨN CẤP! Máy tính cần liên hệ cứu hộ ngay!";
            }
            if (string.IsNullOrEmpty(text)) return;
            if (!isSos) _inputBox.Clear();
            SendBtText(text, isSos, true);
        }

        private void SendBtText(string text, bool isSos, bool showBubble)
        {
            if (!_peerConnected)
            {
                if (showBubble) AddSystemMessage("Chưa kết nối với điện thoại!");
                return;
            }
            var payload = new Dictionary<string, object>
            {
                { "n", "SOS" },
                { "s", isSos ? 1 : 0 },
                { "m", text },
                { "t", (long)(DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalSeconds }
            };
            SendPacketAsync(payload, showBubble ? new Action(delegate
            {
                AddBubble("Tôi (PC)", text, true, isSos, null, null, null);
            }) : null);
        }

        private void StartVoiceCall()
        {
            if (!_peerConnected) return;
            _callState = 1;
            _callPeerName = "Điện thoại";
            UpdateCallUi();
            var pkt = new Dictionary<string, object>
            {
                { "n", "May tinh PC" },
                { "tp", "call_req" }
            };
            SendPacketAsync(pkt, null);
        }

        private void AcceptVoiceCall()
        {
            if (!_peerConnected) return;
            var pkt = new Dictionary<string, object>
            {
                { "n", "May tinh PC" },
                { "tp", "call_acc" }
            };
            SendPacketAsync(pkt, delegate
            {
                BeginVoiceStream();
            });
        }

        private void BeginVoiceStream()
        {
            bool ok = _voice.StartCapture(SendCapturedAudioFrame);
            if (!ok)
            {
                AddSystemMessage(_voice.LastCaptureError ?? "Không mở được micro máy tính để gọi thoại.");
                EndVoiceCall(true);
                return;
            }
            _callState = 3;
            UpdateCallUi();
            AddSystemMessage("Đang gọi thoại Bluetooth 2 chiều với " + _callPeerName + " (Micro: " + (_voice.LastCaptureInfo ?? "OK") + ").");
        }

        private void EndVoiceCall(bool notifyPeer)
        {
            int prev = _callState;
            _callState = 0;
            _pttSpeaking = false;
            try { _voice.StopCapture(); } catch { }
            try { _voice.StopPlayback(); } catch { }

            if (notifyPeer && _peerConnected && prev != 0)
            {
                var pkt = new Dictionary<string, object>
                {
                    { "n", "May tinh PC" },
                    { "tp", "call_end" }
                };
                SendPacketAsync(pkt, null);
            }
            if (!_closing)
            {
                Dispatcher.BeginInvoke(new Action(UpdateCallUi));
            }
        }

        private volatile int _txAudioFrames = 0;
        private volatile string _txAudioLastError = null;

        private void StartPtt()
        {
            if (!_peerConnected || _pttSpeaking) return;
            _txAudioFrames = 0;
            _txAudioLastError = null;
            _voice.ConsumePeakPercent();
            _pttSpeaking = _voice.StartCapture(SendCapturedAudioFrame);
            if (_pttSpeaking)
            {
                try { _btnPtt.CaptureMouse(); } catch { }
                _btnPtt.Background = HexBrush("#DC2626");
                _btnPtt.Foreground = Brushes.White;
                _btnPtt.Content = "Đang nói... (Thả để dừng)";
                AddSystemMessage("Đang phát bộ đàm (" + (_voice.LastCaptureInfo ?? "WASAPI") + ")...");
            }
            else
            {
                AddSystemMessage(_voice.LastCaptureError ?? "Không mở được micro máy tính.");
            }
        }

        private void StopPtt()
        {
            if (!_pttSpeaking) return;
            _pttSpeaking = false;
            try { if (_btnPtt.IsMouseCaptured) _btnPtt.ReleaseMouseCapture(); } catch { }
            if (_callState != 3)
            {
                try { _voice.StopCapture(); } catch { }
            }
            _btnPtt.Background = HexBrush("#1E293B");
            _btnPtt.Foreground = HexBrush("#7DD3FC");
            _btnPtt.Content = "Giữ để nói (Bộ đàm)";
            int sent = _txAudioFrames;
            int peakPct = _voice.ConsumePeakPercent();
            string err = _txAudioLastError;
            if (!string.IsNullOrEmpty(err))
                AddSystemMessage("Lỗi gửi âm thanh bộ đàm: " + err);
            else
                AddSystemMessage(string.Format("Đã dừng bộ đàm (đã gửi {0} gói âm thanh, mức mic {1}%).", sent, peakPct));
        }

        private void SendCapturedAudioFrame(byte[] pcm)
        {
            if (!_peerConnected) return;
            try
            {
                var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
                var pkt = new Dictionary<string, object>
                {
                    { "n", "May tinh PC" },
                    { "tp", "aud" },
                    { "d", Convert.ToBase64String(pcm) }
                };
                WriteRawLineSync(ser.Serialize(pkt));
                Interlocked.Increment(ref _txAudioFrames);
            }
            catch (Exception ex)
            {
                _txAudioLastError = ex.Message;
            }
        }

        private void UpdateCallUi()
        {
            if (_callState == 0)
            {
                _callBanner.Visibility = Visibility.Collapsed;
                _btnCallToggle.Content = "Gọi thoại BT";
                _btnCallToggle.Background = HexBrush("#0F766E");
            }
            else
            {
                _callBanner.Visibility = Visibility.Visible;
                _btnCallToggle.Content = "Tắt cuộc gọi";
                _btnCallToggle.Background = HexBrush("#DC2626");

                if (_callState == 2)
                {
                    _callBanner.Background = HexBrush("#065F46");
                    _callBanner.BorderBrush = HexBrush("#34D399");
                    _callBannerText.Text = _callPeerName + " đang gọi thoại Bluetooth tới...";
                    _btnCallAccept.Visibility = Visibility.Visible;
                    _btnCallEnd.Content = "Từ chối";
                }
                else if (_callState == 1)
                {
                    _callBanner.Background = HexBrush("#1E3A8A");
                    _callBanner.BorderBrush = HexBrush("#60A5FA");
                    _callBannerText.Text = "Đang đổ chuông tới " + _callPeerName + "...";
                    _btnCallAccept.Visibility = Visibility.Collapsed;
                    _btnCallEnd.Content = "Hủy gọi";
                }
                else
                {
                    _callBanner.Background = HexBrush("#1E3A8A");
                    _callBanner.BorderBrush = HexBrush("#34D399");
                    _callBannerText.Text = "Đang gọi thoại Bluetooth trực tiếp với " + _callPeerName;
                    _btnCallAccept.Visibility = Visibility.Collapsed;
                    _btnCallEnd.Content = "Kết thúc";
                }
            }
        }

        private void PickAndSendPhoto()
        {
            if (!_peerConnected) return;
            var dlg = new OpenFileDialog
            {
                Title = "Chọn ảnh gửi qua Bluetooth",
                Filter = "Ảnh (*.jpg;*.jpeg;*.png;*.webp;*.bmp)|*.jpg;*.jpeg;*.png;*.webp;*.bmp"
            };
            if (dlg.ShowDialog() != true) return;

            _btnPhoto.IsEnabled = false;
            _btnPhoto.Content = "Đang gửi...";
            string filePath = dlg.FileName;

            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    byte[] jpegBytes = CompressImageToJpeg(filePath, 640, 65L);
                    const int chunkSize = 5400;
                    int total = (jpegBytes.Length + chunkSize - 1) / chunkSize;
                    string imgId = DateTime.UtcNow.Ticks.ToString("x");
                    var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };

                    for (int idx = 0; idx < total; idx++)
                    {
                        int start = idx * chunkSize;
                        int len = Math.Min(chunkSize, jpegBytes.Length - start);
                        byte[] slice = new byte[len];
                        Array.Copy(jpegBytes, start, slice, 0, len);
                        var pkt = new Dictionary<string, object>
                        {
                            { "n", "May tinh PC" },
                            { "tp", "img" },
                            { "id", imgId },
                            { "idx", idx },
                            { "tot", total },
                            { "d", Convert.ToBase64String(slice) }
                        };
                        WriteRawLineSync(ser.Serialize(pkt));
                        if (idx + 1 < total) Thread.Sleep(25);
                    }

                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        AddBubble("Tôi (PC)", "Đã gửi ảnh (" + (jpegBytes.Length / 1024) + " KB)", true, false, null, null, jpegBytes);
                        _btnPhoto.IsEnabled = _peerConnected;
                        _btnPhoto.Content = "Gửi ảnh qua BT";
                    }));
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        AddSystemMessage("Lỗi gửi ảnh: " + ex.Message);
                        _btnPhoto.IsEnabled = _peerConnected;
                        _btnPhoto.Content = "Gửi ảnh qua BT";
                    }));
                }
            });
        }

        private static byte[] CompressImageToJpeg(string path, int maxDim, long quality)
        {
            using (var src = System.Drawing.Image.FromFile(path))
            {
                double scale = Math.Min(1.0, (double)maxDim / Math.Max(src.Width, src.Height));
                int w = Math.Max(1, (int)Math.Round(src.Width * scale));
                int h = Math.Max(1, (int)Math.Round(src.Height * scale));
                using (var bmp = new Bitmap(w, h))
                using (var g = Graphics.FromImage(bmp))
                using (var ms = new MemoryStream())
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.DrawImage(src, 0, 0, w, h);

                    ImageCodecInfo jpgEncoder = null;
                    foreach (ImageCodecInfo codec in ImageCodecInfo.GetImageDecoders())
                    {
                        if (codec.FormatID == ImageFormat.Jpeg.Guid)
                        {
                            jpgEncoder = codec;
                            break;
                        }
                    }
                    if (jpgEncoder != null)
                    {
                        var ep = new EncoderParameters(1);
                        ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, quality);
                        bmp.Save(ms, jpgEncoder, ep);
                    }
                    else
                    {
                        bmp.Save(ms, ImageFormat.Jpeg);
                    }
                    return ms.ToArray();
                }
            }
        }

        private void HandleIncomingBtJson(string raw)
        {
            try
            {
                var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
                var data = ser.Deserialize<Dictionary<string, object>>(raw);
                if (data == null)
                {
                    AddBubble("Điện thoại", raw, false, false, null, null, null);
                    return;
                }
                if (data.ContainsKey("p") && Convert.ToInt32(data["p"]) == 1) return;

                string sender = data.ContainsKey("n") ? Convert.ToString(data["n"]) : "Đồng đội";
                string tp = data.ContainsKey("tp") ? Convert.ToString(data["tp"]) : "";

                if (tp == "call_req")
                {
                    _callPeerName = sender;
                    _callState = 2;
                    UpdateCallUi();
                    if (_chkSound.IsChecked == true)
                    {
                        try { SystemSounds.Exclamation.Play(); } catch { }
                    }
                    return;
                }
                if (tp == "call_acc")
                {
                    _callPeerName = sender;
                    BeginVoiceStream();
                    return;
                }
                if (tp == "call_end")
                {
                    AddSystemMessage(sender + " đã kết thúc cuộc gọi Bluetooth.");
                    EndVoiceCall(false);
                    return;
                }
                if (tp == "img")
                {
                    string imgId = data.ContainsKey("id") ? Convert.ToString(data["id"]) : "";
                    int idx = data.ContainsKey("idx") ? Convert.ToInt32(data["idx"]) : -1;
                    int tot = data.ContainsKey("tot") ? Convert.ToInt32(data["tot"]) : 0;
                    string chunk = data.ContainsKey("d") ? Convert.ToString(data["d"]) : "";
                    if (string.IsNullOrEmpty(imgId) || idx < 0 || tot <= 0 || idx >= tot || string.IsNullOrEmpty(chunk)) return;

                    string[] slots;
                    if (!_imgChunks.TryGetValue(imgId, out slots) || slots.Length != tot)
                    {
                        slots = new string[tot];
                        _imgChunks[imgId] = slots;
                    }
                    slots[idx] = chunk;
                    bool complete = true;
                    for (int i = 0; i < tot; i++)
                    {
                        if (slots[i] == null) { complete = false; break; }
                    }
                    if (complete)
                    {
                        _imgChunks.Remove(imgId);
                        var ms = new MemoryStream();
                        for (int i = 0; i < tot; i++)
                        {
                            byte[] part = Convert.FromBase64String(slots[i]);
                            ms.Write(part, 0, part.Length);
                        }
                        byte[] imgBytes = ms.ToArray();
                        string iLat = data.ContainsKey("la") ? Convert.ToString(data["la"]) : null;
                        string iLng = data.ContainsKey("ln") ? Convert.ToString(data["ln"]) : null;
                        if (_chkSound.IsChecked == true)
                        {
                            try { SystemSounds.Asterisk.Play(); } catch { }
                        }
                        AddBubble(sender, "Đã gửi ảnh (" + (imgBytes.Length / 1024) + " KB)", false, false, iLat, iLng, imgBytes);
                    }
                    return;
                }

                bool isSos = data.ContainsKey("s") && Convert.ToInt32(data["s"]) == 1;
                string sosCode = data.ContainsKey("c") ? Convert.ToString(data["c"]) : "";
                string ox = data.ContainsKey("ox") ? Convert.ToString(data["ox"]) : null;
                string oy = data.ContainsKey("oy") ? Convert.ToString(data["oy"]) : null;
                string msg = data.ContainsKey("m") ? Convert.ToString(data["m"]) : "";
                string lat = data.ContainsKey("la") ? Convert.ToString(data["la"]) : null;
                string lng = data.ContainsKey("ln") ? Convert.ToString(data["ln"]) : null;

                string lockedOrigin = null;
                if (!string.IsNullOrEmpty(sosCode))
                {
                    if (!_lockedBeaconOrigins.TryGetValue(sosCode, out lockedOrigin))
                    {
                        string useX = !string.IsNullOrEmpty(ox) ? ox : lat;
                        string useY = !string.IsNullOrEmpty(oy) ? oy : lng;
                        if (!string.IsNullOrEmpty(useX) && !string.IsNullOrEmpty(useY))
                        {
                            lockedOrigin = useX + ", " + useY;
                            _lockedBeaconOrigins[sosCode] = lockedOrigin;
                        }
                    }
                }

                string navLat = !string.IsNullOrEmpty(ox) ? ox : lat;
                string navLng = !string.IsNullOrEmpty(oy) ? oy : lng;
                if (!string.IsNullOrEmpty(navLat) && !string.IsNullOrEmpty(navLng))
                {
                    _lastLat = navLat;
                    _lastLng = navLng;
                    _gpsTitleText.Text = (!string.IsNullOrEmpty(sosCode) ? (sosCode + " • ") : "GPS từ ") + sender;
                    _gpsCoordsText.Text = (lockedOrigin != null ? ("Điểm X gốc: " + lockedOrigin + "\n") : "") +
                        (!string.IsNullOrEmpty(lat) ? ("Vị trí hiện tại: " + lat + ", " + lng + "\n") : "") +
                        "Cập nhật lúc " + DateTime.Now.ToString("HH:mm:ss");
                    _btnOpenMap.IsEnabled = true;
                }

                if (_chkSound.IsChecked == true)
                {
                    try
                    {
                        if (isSos) SystemSounds.Hand.Play();
                        else SystemSounds.Asterisk.Play();
                    }
                    catch { }
                }

                if (isSos && string.IsNullOrEmpty(msg)) msg = "TÍN HIỆU SOS KHẨN CẤP!";
                if (!string.IsNullOrEmpty(sosCode) && !msg.Contains(sosCode))
                {
                    msg = "[" + sosCode + "] " + msg + (lockedOrigin != null ? ("\nĐiểm X gốc: " + lockedOrigin) : "");
                }
                AddBubble(sender, msg, false, isSos, navLat, navLng, null);
            }
            catch
            {
                AddBubble("Điện thoại", raw, false, false, null, null, null);
            }
        }

        private void FetchServerBeaconsAsync()
        {
            AddSystemMessage("Đang tải danh sách Điểm SOS (X gốc & Y mới nhất) từ Server...");
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                    using (var wc = new WebClient { Encoding = System.Text.Encoding.UTF8 })
                    {
                        string json = wc.DownloadString("https://ai-nhan-dien-ptk.onrender.com/api/sos-beacons");
                        var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
                        var root = ser.Deserialize<Dictionary<string, object>>(json);
                        var list = root != null && root.ContainsKey("beacons") ? root["beacons"] as System.Collections.ArrayList : null;
                        Dispatcher.BeginInvoke(new Action(delegate
                        {
                            if (list == null || list.Count == 0)
                            {
                                AddSystemMessage("Chưa có điểm SOS nào lưu trên Server.");
                                return;
                            }
                            int shown = 0;
                            foreach (var obj in list)
                            {
                                var b = obj as Dictionary<string, object>;
                                if (b == null) continue;
                                string code = b.ContainsKey("sosCode") ? Convert.ToString(b["sosCode"]) : "SOS";
                                string name = b.ContainsKey("senderName") ? Convert.ToString(b["senderName"]) : "Đồng đội";
                                string status = b.ContainsKey("status") ? Convert.ToString(b["status"]) : "active";
                                string olat = b.ContainsKey("originLat") && b["originLat"] != null ? Convert.ToString(b["originLat"]) : null;
                                string olng = b.ContainsKey("originLng") && b["originLng"] != null ? Convert.ToString(b["originLng"]) : null;
                                string clat = b.ContainsKey("currentLat") && b["currentLat"] != null ? Convert.ToString(b["currentLat"]) : null;
                                string clng = b.ContainsKey("currentLng") && b["currentLng"] != null ? Convert.ToString(b["currentLng"]) : null;
                                string text = "[" + code + " • " + (status == "active" ? "ĐANG CỨU HỘ" : "Đã an toàn") + "] " +
                                    (olat != null ? ("Điểm X gốc: " + olat + ", " + olng) : "Chưa có X") +
                                    (clat != null ? ("\nVị trí Y mới nhất: " + clat + ", " + clng) : "");
                                AddBubble(name + " (Server)", text, false, status == "active", olat ?? clat, olng ?? clng, null);
                                if (shown == 0 && olat != null && olng != null)
                                {
                                    _lastLat = olat;
                                    _lastLng = olng;
                                    _gpsTitleText.Text = code + " • Điểm X gốc";
                                    _gpsCoordsText.Text = olat + ", " + olng;
                                    _btnOpenMap.IsEnabled = true;
                                }
                                shown++;
                                if (shown >= 5) break;
                            }
                        }));
                    }
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate { AddSystemMessage("Lỗi tải điểm SOS từ Server: " + ex.Message); }));
                }
            });
        }

        private void AddSystemMessage(string text)
        {
            var tb = new TextBlock
            {
                Text = "[" + DateTime.Now.ToString("HH:mm:ss") + "] " + text,
                Foreground = HexBrush("#94A3B8"),
                FontSize = 11.5,
                HorizontalAlignment = HorizontalAlignment.Center,
                TextAlignment = TextAlignment.Center,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 6, 0, 6)
            };
            _chatStack.Children.Add(tb);
            _chatScroll.ScrollToEnd();
        }

        private void AddBubble(string sender, string text, bool isMine, bool isSos, string lat, string lng, byte[] imgBytes)
        {
            string bgHex = isSos ? "#7F1D1D" : (isMine ? "#0369A1" : "#1E293B");
            string borderHex = isSos ? "#EF4444" : (isMine ? "#38BDF8" : "#334155");

            var card = new Border
            {
                Background = HexBrush(bgHex),
                BorderBrush = HexBrush(borderHex),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(12, 8, 12, 8),
                Margin = new Thickness(isMine ? 80 : 0, 4, isMine ? 0 : 80, 4),
                HorizontalAlignment = isMine ? HorizontalAlignment.Right : HorizontalAlignment.Left,
                MaxWidth = 460
            };

            var col = new StackPanel();
            col.Children.Add(new TextBlock
            {
                Text = (isSos ? "[SOS KHẨN CẤP] " : "") + sender + " • " + DateTime.Now.ToString("HH:mm:ss"),
                Foreground = isSos ? HexBrush("#FCA5A5") : HexBrush("#BAE6FD"),
                FontSize = 11,
                FontWeight = FontWeights.Bold,
                Margin = new Thickness(0, 0, 0, 3)
            });

            if (imgBytes != null && imgBytes.Length > 0)
            {
                try
                {
                    var bmp = new BitmapImage();
                    bmp.BeginInit();
                    bmp.CacheOption = BitmapCacheOption.OnLoad;
                    bmp.StreamSource = new MemoryStream(imgBytes);
                    bmp.EndInit();
                    bmp.Freeze();

                    var imgCtrl = new Image
                    {
                        Source = bmp,
                        MaxHeight = 200,
                        Stretch = Stretch.Uniform,
                        Margin = new Thickness(0, 4, 0, 6),
                        Cursor = Cursors.Hand
                    };
                    imgCtrl.MouseLeftButtonUp += delegate
                    {
                        var win = new Window
                        {
                            Title = "Xem ảnh Bluetooth",
                            Width = 720,
                            Height = 560,
                            Background = Brushes.Black,
                            WindowStartupLocation = WindowStartupLocation.CenterOwner,
                            Owner = this,
                            Content = new Image { Source = bmp, Stretch = Stretch.Uniform }
                        };
                        win.ShowDialog();
                    };
                    col.Children.Add(imgCtrl);
                }
                catch { }
            }

            col.Children.Add(new TextBlock
            {
                Text = text,
                Foreground = Brushes.White,
                FontSize = 13.5,
                TextWrapping = TextWrapping.Wrap
            });
            if (!string.IsNullOrEmpty(lat) && !string.IsNullOrEmpty(lng))
            {
                col.Children.Add(new TextBlock
                {
                    Text = "GPS: " + lat + ", " + lng,
                    Foreground = HexBrush("#A7F3D0"),
                    FontSize = 11,
                    Margin = new Thickness(0, 4, 0, 0)
                });
            }

            card.Child = col;
            _chatStack.Children.Add(card);
            _chatScroll.ScrollToEnd();
        }

        [STAThread]
        public static void Main()
        {
            var app = new Application();
            app.Run(new MainWindow());
        }
    }
}
