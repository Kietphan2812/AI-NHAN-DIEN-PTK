using System;
using System.Collections.Generic;
using System.IO;
using System.Media;
using System.Runtime.InteropServices;

namespace AiOmniSosPc
{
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
            int GetBuffer(out IntPtr ppData, out uint pNumFramesToRead, out int pdwFlags, out ulong pu64DevicePosition, out ulong pu64QPCPosition);
            int ReleaseBuffer(uint NumFramesRead);
            int GetNextPacketSize(out uint pNumFramesInNextPacket);
        }

        private IntPtr _hWaveIn = IntPtr.Zero;
        private WaveInProc _waveInCallback;
        private readonly List<IntPtr> _inHdrs = new List<IntPtr>();
        private Action<byte[]> _onCaptureFrame;
        private volatile bool _capturing = false;
        private readonly object _inLock = new object();
        private System.Threading.Thread _wasapiThread;
        public string LastCaptureError { get; private set; }
        public string LastCaptureInfo { get; private set; }

        private static WAVEFORMATEX CreateFormat()
        {
            return new WAVEFORMATEX
            {
                wFormatTag = 1,
                nChannels = 1,
                nSamplesPerSec = 8000,
                nAvgBytesPerSec = 16000,
                nBlockAlign = 2,
                wBitsPerSample = 16,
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
                    var fmt = CreateFormat();
                    int res = waveOutOpen(out _hWaveOut, -1, ref fmt, IntPtr.Zero, IntPtr.Zero, 0);
                    if (res != 0)
                    {
                        _hWaveOut = IntPtr.Zero;
                        return;
                    }
                }
                CleanupFinishedOutHeaders();

                IntPtr pData = Marshal.AllocHGlobal(pcm.Length);
                Marshal.Copy(pcm, 0, pData, pcm.Length);
                var hdr = new WAVEHDR
                {
                    lpData = pData,
                    dwBufferLength = (uint)pcm.Length,
                    dwFlags = 0
                };
                int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
                IntPtr pHdr = Marshal.AllocHGlobal(hdrSize);
                Marshal.StructureToPtr(hdr, pHdr, false);

                if (waveOutPrepareHeader(_hWaveOut, pHdr, hdrSize) == 0)
                {
                    if (waveOutWrite(_hWaveOut, pHdr, hdrSize) == 0)
                    {
                        _activeOutHdrs.Add(pHdr);
                        return;
                    }
                    waveOutUnprepareHeader(_hWaveOut, pHdr, hdrSize);
                }
                Marshal.FreeHGlobal(pData);
                Marshal.FreeHGlobal(pHdr);
            }
        }

        private void CleanupFinishedOutHeaders()
        {
            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            for (int i = _activeOutHdrs.Count - 1; i >= 0; i--)
            {
                IntPtr pHdr = _activeOutHdrs[i];
                var hdr = (WAVEHDR)Marshal.PtrToStructure(pHdr, typeof(WAVEHDR));
                if ((hdr.dwFlags & WHDR_DONE) != 0)
                {
                    waveOutUnprepareHeader(_hWaveOut, pHdr, hdrSize);
                    Marshal.FreeHGlobal(hdr.lpData);
                    Marshal.FreeHGlobal(pHdr);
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
                    int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
                    foreach (var pHdr in _activeOutHdrs)
                    {
                        try
                        {
                            var hdr = (WAVEHDR)Marshal.PtrToStructure(pHdr, typeof(WAVEHDR));
                            waveOutUnprepareHeader(_hWaveOut, pHdr, hdrSize);
                            Marshal.FreeHGlobal(hdr.lpData);
                            Marshal.FreeHGlobal(pHdr);
                        }
                        catch { }
                    }
                    _activeOutHdrs.Clear();
                    try { waveOutClose(_hWaveOut); } catch { }
                    _hWaveOut = IntPtr.Zero;
                }
            }
        }

        public bool StartCapture(Action<byte[]> onFrame)
        {
            StopCapture();
            LastCaptureError = null;
            LastCaptureInfo = null;
            _onCaptureFrame = onFrame;
            _capturing = true;

            if (StartWasapiCapture())
            {
                return true;
            }

            lock (_inLock)
            {
                _onCaptureFrame = onFrame;
                var fmt = CreateFormat();
                _waveInCallback = OnWaveInProc;
                int openRes = -1;
                for (int devId = -1; devId <= 4; devId++)
                {
                    openRes = waveInOpen(out _hWaveIn, devId, ref fmt, _waveInCallback, IntPtr.Zero, CALLBACK_FUNCTION);
                    if (openRes == 0)
                    {
                        LastCaptureInfo = "WinMM#" + devId;
                        break;
                    }
                    _hWaveIn = IntPtr.Zero;
                }
                if (openRes != 0)
                {
                    _capturing = false;
                    LastCaptureError = "Chua mo duoc micro (WASAPI + WinMM loi " + openRes + ")";
                    return false;
                }

                int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
                const int frameBytes = 1280;
                for (int i = 0; i < 4; i++)
                {
                    IntPtr pData = Marshal.AllocHGlobal(frameBytes);
                    var hdr = new WAVEHDR { lpData = pData, dwBufferLength = frameBytes };
                    IntPtr pHdr = Marshal.AllocHGlobal(hdrSize);
                    Marshal.StructureToPtr(hdr, pHdr, false);
                    if (waveInPrepareHeader(_hWaveIn, pHdr, hdrSize) == 0 && waveInAddBuffer(_hWaveIn, pHdr, hdrSize) == 0)
                    {
                        _inHdrs.Add(pHdr);
                    }
                    else
                    {
                        Marshal.FreeHGlobal(pData);
                        Marshal.FreeHGlobal(pHdr);
                    }
                }
                if (_inHdrs.Count == 0 || waveInStart(_hWaveIn) != 0)
                {
                    StopCapture();
                    LastCaptureError = "Khong khoi dong duoc bo dem thu am WinMM.";
                    return false;
                }
                return true;
            }
        }

        private bool StartWasapiCapture()
        {
            var ready = new System.Threading.ManualResetEventSlim(false);
            bool ok = false;
            _wasapiThread = new System.Threading.Thread(delegate()
            {
                IAudioClient audioClient = null;
                IAudioCaptureClient capClient = null;
                IntPtr pMix = IntPtr.Zero;
                try
                {
                    var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
                    IMMDevice dev;
                    int hr = enumerator.GetDefaultAudioEndpoint(1, 0, out dev);
                    if (hr != 0 || dev == null) hr = enumerator.GetDefaultAudioEndpoint(1, 1, out dev);
                    if (hr != 0 || dev == null)
                    {
                        LastCaptureError = "Khong tim thay micro mac dinh (hr=0x" + hr.ToString("X") + ")";
                        ready.Set();
                        return;
                    }
                    Guid iidAudioClient = new Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2");
                    object objClient;
                    hr = dev.Activate(ref iidAudioClient, 23, IntPtr.Zero, out objClient);
                    if (hr != 0 || objClient == null)
                    {
                        LastCaptureError = "Loi kich hoat WASAPI micro (hr=0x" + hr.ToString("X") + ")";
                        ready.Set();
                        return;
                    }
                    audioClient = (IAudioClient)objClient;
                    hr = audioClient.GetMixFormat(out pMix);
                    if (hr != 0 || pMix == IntPtr.Zero)
                    {
                        LastCaptureError = "Loi lay dinh dang WASAPI (hr=0x" + hr.ToString("X") + ")";
                        ready.Set();
                        return;
                    }

                    var fmt = (WAVEFORMATEX)Marshal.PtrToStructure(pMix, typeof(WAVEFORMATEX));
                    int srcRate = (int)fmt.nSamplesPerSec;
                    int srcChannels = Math.Max(1, (int)fmt.nChannels);
                    int srcBits = (int)fmt.wBitsPerSample;
                    bool isFloat = fmt.wFormatTag == 3 || (fmt.wFormatTag == 0xFFFE && srcBits == 32);

                    Guid sessionGuid = Guid.Empty;
                    hr = audioClient.Initialize(0, 0, 1000000, 0, pMix, ref sessionGuid);
                    if (hr != 0)
                    {
                        LastCaptureError = "Loi khoi tao WASAPI (hr=0x" + hr.ToString("X") + ")";
                        ready.Set();
                        return;
                    }
                    Guid iidCapture = new Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317");
                    object objCap;
                    hr = audioClient.GetService(ref iidCapture, out objCap);
                    if (hr != 0 || objCap == null)
                    {
                        LastCaptureError = "Loi lay dich vu thu am WASAPI";
                        ready.Set();
                        return;
                    }
                    capClient = (IAudioCaptureClient)objCap;
                    hr = audioClient.Start();
                    if (hr != 0)
                    {
                        LastCaptureError = "Khong start duoc WASAPI (hr=0x" + hr.ToString("X") + ")";
                        ready.Set();
                        return;
                    }

                    LastCaptureInfo = "WASAPI " + srcRate + "Hz/" + srcChannels + "ch";
                    ok = true;
                    ready.Set();

                    var outSamples = new List<short>(1024);
                    double step = srcRate / 8000.0;
                    double phase = 0.0;

                    while (_capturing)
                    {
                        uint nextPkt = 0;
                        if (capClient.GetNextPacketSize(out nextPkt) != 0 || nextPkt == 0)
                        {
                            System.Threading.Thread.Sleep(10);
                            continue;
                        }
                        while (nextPkt > 0 && _capturing)
                        {
                            IntPtr pData;
                            uint framesRead;
                            int flags;
                            ulong devPos, qpcPos;
                            if (capClient.GetBuffer(out pData, out framesRead, out flags, out devPos, out qpcPos) != 0) break;

                            int frameStride = srcChannels * (srcBits / 8);
                            int totalBytes = (int)framesRead * frameStride;
                            byte[] raw = new byte[totalBytes];
                            if ((flags & 2) == 0 && totalBytes > 0 && pData != IntPtr.Zero)
                            {
                                Marshal.Copy(pData, raw, 0, totalBytes);
                            }
                            capClient.ReleaseBuffer(framesRead);

                            if (framesRead > 0 && frameStride > 0)
                            {
                                while (phase < framesRead)
                                {
                                    int idx = (int)phase;
                                    int baseOff = idx * frameStride;
                                    double sum = 0;
                                    for (int c = 0; c < srcChannels; c++)
                                    {
                                        int off = baseOff + c * (srcBits / 8);
                                        if (isFloat && off + 4 <= totalBytes)
                                        {
                                            sum += BitConverter.ToSingle(raw, off);
                                        }
                                        else if (srcBits == 16 && off + 2 <= totalBytes)
                                        {
                                            sum += BitConverter.ToInt16(raw, off) / 32768.0;
                                        }
                                        else if (srcBits == 32 && off + 4 <= totalBytes)
                                        {
                                            sum += BitConverter.ToInt32(raw, off) / 2147483648.0;
                                        }
                                    }
                                    double mono = Math.Max(-1.0, Math.Min(1.0, (sum / srcChannels) * 1.5));
                                    outSamples.Add((short)(mono * 32767.0));
                                    phase += step;

                                    if (outSamples.Count >= 640)
                                    {
                                        byte[] pcm = new byte[1280];
                                        for (int i = 0; i < 640; i++)
                                        {
                                            short s = outSamples[i];
                                            pcm[i * 2] = (byte)(s & 0xFF);
                                            pcm[i * 2 + 1] = (byte)((s >> 8) & 0xFF);
                                        }
                                        outSamples.Clear();
                                        var cb = _onCaptureFrame;
                                        if (cb != null && _capturing) cb(pcm);
                                    }
                                }
                                phase -= framesRead;
                            }

                            if (capClient.GetNextPacketSize(out nextPkt) != 0) break;
                        }
                    }
                }
                catch (Exception ex)
                {
                    LastCaptureError = "WASAPI exception: " + ex.Message;
                    if (!ready.IsSet) ready.Set();
                }
                finally
                {
                    try { if (audioClient != null) audioClient.Stop(); } catch { }
                    try { if (pMix != IntPtr.Zero) Marshal.FreeCoTaskMem(pMix); } catch { }
                    try { if (capClient != null) Marshal.ReleaseComObject(capClient); } catch { }
                    try { if (audioClient != null) Marshal.ReleaseComObject(audioClient); } catch { }
                }
            });
            _wasapiThread.IsBackground = true;
            _wasapiThread.SetApartmentState(System.Threading.ApartmentState.MTA);
            _wasapiThread.Start();
            ready.Wait(1500);
            return ok;
        }

        private void OnWaveInProc(IntPtr hwi, uint uMsg, IntPtr dwInstance, IntPtr dwParam1, IntPtr dwParam2)
        {
            if (uMsg != WIM_DATA || !_capturing) return;
            IntPtr pHdr = dwParam1;
            try
            {
                var hdr = (WAVEHDR)Marshal.PtrToStructure(pHdr, typeof(WAVEHDR));
                if (hdr.dwBytesRecorded > 0 && _onCaptureFrame != null)
                {
                    byte[] buf = new byte[hdr.dwBytesRecorded];
                    Marshal.Copy(hdr.lpData, buf, 0, (int)hdr.dwBytesRecorded);
                    _onCaptureFrame(buf);
                }
                if (_capturing && _hWaveIn != IntPtr.Zero)
                {
                    waveInAddBuffer(_hWaveIn, pHdr, Marshal.SizeOf(typeof(WAVEHDR)));
                }
            }
            catch { }
        }

        public void StopCapture()
        {
            _capturing = false;
            var wt = _wasapiThread;
            _wasapiThread = null;
            if (wt != null && wt.IsAlive)
            {
                try { wt.Join(250); } catch { }
            }
            lock (_inLock)
            {
                _onCaptureFrame = null;
                if (_hWaveIn != IntPtr.Zero)
                {
                    try { waveInStop(_hWaveIn); } catch { }
                    try { waveInReset(_hWaveIn); } catch { }
                    int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
                    foreach (var pHdr in _inHdrs)
                    {
                        try
                        {
                            var hdr = (WAVEHDR)Marshal.PtrToStructure(pHdr, typeof(WAVEHDR));
                            waveInUnprepareHeader(_hWaveIn, pHdr, hdrSize);
                            Marshal.FreeHGlobal(hdr.lpData);
                            Marshal.FreeHGlobal(pHdr);
                        }
                        catch { }
                    }
                    _inHdrs.Clear();
                    try { waveInClose(_hWaveIn); } catch { }
                    _hWaveIn = IntPtr.Zero;
                }
            }
        }

        public void Dispose()
        {
            StopCapture();
            StopPlayback();
        }
    }

    public static class SosSirenPlayer
    {
        private static SoundPlayer _player;
        private static bool _playing;

        public static bool IsPlaying { get { return _playing; } }

        public static void Start()
        {
            if (_playing) return;
            try
            {
                byte[] wav = BuildSirenWav();
                var ms = new MemoryStream(wav);
                _player = new SoundPlayer(ms);
                _player.PlayLooping();
                _playing = true;
            }
            catch { }
        }

        public static void Stop()
        {
            _playing = false;
            try
            {
                if (_player != null)
                {
                    _player.Stop();
                    _player.Dispose();
                    _player = null;
                }
            }
            catch { }
        }

        private static byte[] BuildSirenWav()
        {
            const int sampleRate = 16000;
            const int durationMs = 1200;
            int sampleCount = sampleRate * durationMs / 1000;
            int dataBytes = sampleCount * 2;
            using (var ms = new MemoryStream(44 + dataBytes))
            using (var bw = new BinaryWriter(ms))
            {
                bw.Write(new[] { 'R', 'I', 'F', 'F' });
                bw.Write(36 + dataBytes);
                bw.Write(new[] { 'W', 'A', 'V', 'E' });
                bw.Write(new[] { 'f', 'm', 't', ' ' });
                bw.Write(16);
                bw.Write((short)1);
                bw.Write((short)1);
                bw.Write(sampleRate);
                bw.Write(sampleRate * 2);
                bw.Write((short)2);
                bw.Write((short)16);
                bw.Write(new[] { 'd', 'a', 't', 'a' });
                bw.Write(dataBytes);
                for (int i = 0; i < sampleCount; i++)
                {
                    double t = (double)i / sampleRate;
                    double sweep = 0.5 - 0.5 * Math.Cos(2.0 * Math.PI * t / 1.2);
                    double freq = 700.0 + 750.0 * sweep;
                    double val = Math.Sin(2.0 * Math.PI * freq * t);
                    short sample = (short)(val * 26000);
                    bw.Write(sample);
                }
                return ms.ToArray();
            }
        }
    }
}
