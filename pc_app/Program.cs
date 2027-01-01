using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Media;
using System.Net;
using System.Net.NetworkInformation;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Advertisement;
using Windows.Devices.Bluetooth.Rfcomm;
using Windows.Devices.Enumeration;
using Windows.Devices.Geolocation;
using Windows.Foundation;
using Windows.Networking.Sockets;
using Windows.Storage.Streams;
using Brush = System.Windows.Media.Brush;
using Brushes = System.Windows.Media.Brushes;
using Image = System.Windows.Controls.Image;

namespace AiOmniSosPc
{
    public class MainWindow : Window
    {
        private static readonly Guid RfcommUuid = new Guid("8f4f2a10-6b9e-4c45-9c12-7a8b9c0d1e2f");
        private const ushort BleMfgSosId = 0x534F;

        private class PeerConn
        {
            public string Key;
            public string Name;
            public string Address;
            public StreamSocket Socket;
            public DataWriter Writer;
            public DataReader Reader;
            public double? LastLat;
            public double? LastLng;
            public int? LastRssi;
            public long LastTrafficMs;
            public double LastRttMs = 15.0;
            public readonly object WriteLock = new object();
        }

        private RfcommServiceProvider _rfcommProvider;
        private StreamSocketListener _listener;
        private BluetoothLEAdvertisementWatcher _bleWatcher;
        private readonly List<PeerConn> _peers = new List<PeerConn>();
        private readonly object _sockLock = new object();
        private volatile bool _peerConnected = false;
        private volatile bool _closing = false;
        private volatile bool _autoScanBusy = false;
        private volatile bool _meshEnabled = true;

        private readonly WinMmVoiceEngine _voice = new WinMmVoiceEngine();
        private readonly Dictionary<string, string[]> _imgChunks = new Dictionary<string, string[]>();
        private readonly Dictionary<string, string> _bleReassembly = new Dictionary<string, string>();
        private int _callState = 0; // 0=idle, 1=outgoing, 2=incoming, 3=active
        private string _callPeerName = "Điện thoại";
        private bool _pttSpeaking = false;

        // SOS Survival State (matching mobile SosService)
        private bool _sosActive = false;
        private string _mySosCode = null;
        private double? _myOriginLat = null;
        private double? _myOriginLng = null;
        private double? _myLat = null;
        private double? _myLng = null;

        // UI Controls — Header
        private Border _netBadge;
        private TextBlock _netBadgeText;
        private Border _statusBadge;
        private TextBlock _statusBadgeText;
        private CheckBox _chkSound;

        // UI Controls — Left SOS Survival Panel
        private Border _sosActiveBanner;
        private TextBlock _sosActiveBannerText;
        private Button _btnActivateSos;
        private Button _btnStopSos;
        private Border _mySosCodeCard;
        private TextBlock _mySosCodeText;
        private TextBlock _mySosPointXText;
        private SosRadarControl _radarControl;
        private bool _expandBeacons = false;
        private Button _btnToggleBeacons;
        private StackPanel _beaconListStack;
        private TextBlock _beaconEmptyText;
        private Button _btnSyncBeacons;
        private Button _btnSiren;
        private Button _btnMeshToggle;
        private Button _btnContactsToggle;
        private Border _contactsCard;
        private TextBox _cfgPhonesBox;
        private TextBox _cfgEmailsBox;
        private TextBox _cfgMsgBox;
        private TextBlock _gpsText;
        private Button _btnRefreshGps;
        private Border _incomingAlertBanner;
        private TextBlock _incomingAlertText;

        // UI Controls — Right Bluetooth Offline & Chat Panel
        private Button _btnScan;
        private TextBlock _meterTitleText;
        private TextBlock _meterSubText;
        private TextBlock _meterBigDistText;
        private Border _meterProgressFill;
        private StackPanel _meterPeerPills;
        private Border _connBar;
        private TextBlock _connBarText;
        private Button _btnDisconnect;
        private StackPanel _deviceCardsStack;
        private TextBlock _deviceEmptyText;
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

        private readonly List<BtDeviceItem> _devices = new List<BtDeviceItem>();
        private readonly Dictionary<string, BtDeviceItem> _bleSosDevices = new Dictionary<string, BtDeviceItem>();
        private readonly Dictionary<string, SosBeaconItem> _beacons = new Dictionary<string, SosBeaconItem>();
        private readonly List<BridgeEventItem> _bridgeEvents = new List<BridgeEventItem>();
        private readonly object _bridgeLock = new object();
        private long _nextBridgeEventId = 1;
        private PcLocalBridge _bridge;
        private DispatcherTimer _uiTimer;

        public MainWindow()
        {
            Title = "AI Omni • SOS Sinh Tồn & Cứu Hộ (PC)";
            Width = 1140;
            Height = 760;
            MinWidth = 940;
            MinHeight = 620;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = HexBrush("#090E17");

            BuildUi();
            Loaded += delegate
            {
                StartLocalBridge();
                StartBluetoothAsync();
                StartBleWatcher();
                RefreshPcGpsAsync(true);
                FetchServerBeaconsAsync(true);
                StartUiRefreshTimer();
            };
            Closed += delegate { ShutdownAll(); };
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

            // 1. Header Bar (matching mobile top bar)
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

            var titleCol = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            titleCol.Children.Add(new TextBlock
            {
                Text = "SOS Sinh Tồn & Cứu Hộ (PC)",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 16
            });
            titleCol.Children.Add(new TextBlock
            {
                Text = "Đồng bộ giao diện & tính năng SOS điện thoại • Bluetooth Mesh & Server",
                Foreground = HexBrush("#94A3B8"),
                FontSize = 11.5
            });
            titleStack.Children.Add(titleCol);
            headerGrid.Children.Add(titleStack);

            var rightHeader = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(rightHeader, 1);

            _netBadge = new Border
            {
                Background = HexBrush("#064E3B"),
                BorderBrush = HexBrush("#10B981"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(11, 5, 11, 5),
                Margin = new Thickness(0, 0, 10, 0)
            };
            _netBadgeText = new TextBlock
            {
                Text = "Có mạng",
                Foreground = HexBrush("#6EE7B7"),
                FontSize = 12,
                FontWeight = FontWeights.Bold
            };
            _netBadge.Child = _netBadgeText;
            rightHeader.Children.Add(_netBadge);

            _chkSound = new CheckBox
            {
                Content = "Âm báo",
                IsChecked = true,
                Foreground = HexBrush("#CBD5E1"),
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(0, 0, 10, 0),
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
                Text = "Chờ kết nối BT",
                Foreground = HexBrush("#7DD3FC"),
                FontSize = 12,
                FontWeight = FontWeights.SemiBold
            };
            _statusBadge.Child = _statusBadgeText;
            rightHeader.Children.Add(_statusBadge);

            var btnOpenDartApp = MakeButton("Mở App Web (Dart)", "#0284C7", "#FFFFFF", 134, 32);
            btnOpenDartApp.FontWeight = FontWeights.Bold;
            btnOpenDartApp.Margin = new Thickness(0, 0, 8, 0);
            btnOpenDartApp.Click += delegate
            {
                try
                {
                    string url = "http://127.0.0.1:8765/app/";
                    string edge = @"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe";
                    string chrome = @"C:\Program Files\Google\Chrome\Application\chrome.exe";
                    if (File.Exists(chrome)) Process.Start(chrome, "--app=\"" + url + "\" --window-size=470,900");
                    else if (File.Exists(edge)) Process.Start(edge, "--app=\"" + url + "\" --window-size=470,900");
                    else Process.Start(url);
                }
                catch { }
            };
            rightHeader.Children.Add(btnOpenDartApp);

            var btnSettings = MakeButton("Cài đặt BT", "#1E293B", "#E2E8F0", 90, 32);
            btnSettings.Click += delegate { try { Process.Start("ms-settings:bluetooth"); } catch { } };
            rightHeader.Children.Add(btnSettings);

            headerGrid.Children.Add(rightHeader);
            header.Child = headerGrid;
            root.Children.Add(header);

            // 2. Main 2-Column Body
            var body = new Grid { Margin = new Thickness(14, 12, 14, 12) };
            body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(430) });
            body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(14) });
            body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            Grid.SetRow(body, 1);

            // ================= LEFT COLUMN: MOBILE SOS SURVIVAL CONTROLS & BEACONS =================
            var leftScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            var leftStack = new StackPanel();

            // Active SOS Banner
            _sosActiveBanner = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = HexBrush("#2A0E14"),
                BorderBrush = HexBrush("#EF4444"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(12, 9, 12, 9),
                Margin = new Thickness(0, 0, 0, 10)
            };
            _sosActiveBannerText = new TextBlock
            {
                Text = "SOS ĐÃ KÍCH HOẠT: Còi hú BẬT • Bluetooth Mesh BẬT",
                Foreground = HexBrush("#FECACA"),
                FontSize = 12.5,
                FontWeight = FontWeights.SemiBold,
                TextWrapping = TextWrapping.Wrap
            };
            _sosActiveBanner.Child = _sosActiveBannerText;
            leftStack.Children.Add(_sosActiveBanner);

            // Big Red SOS Activate + Stop/Safe Row
            var sosActionGrid = new Grid { Margin = new Thickness(0, 0, 0, 10) };
            sosActionGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            sosActionGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            _btnActivateSos = MakeButton("⚠  KÍCH HOẠT SOS KHẨN CẤP", "#DC2626", "#FFFFFF", double.NaN, 48);
            _btnActivateSos.FontWeight = FontWeights.Bold;
            _btnActivateSos.FontSize = 14;
            _btnActivateSos.Click += delegate { ActivateSosEmergency(); };
            sosActionGrid.Children.Add(_btnActivateSos);

            _btnStopSos = MakeButton("Tắt / An toàn", "#334155", "#E2E8F0", 122, 48);
            _btnStopSos.FontWeight = FontWeights.Bold;
            _btnStopSos.Margin = new Thickness(8, 0, 0, 0);
            _btnStopSos.Visibility = Visibility.Collapsed;
            _btnStopSos.Click += delegate { StopSosEmergency(); };
            Grid.SetColumn(_btnStopSos, 1);
            sosActionGrid.Children.Add(_btnStopSos);
            leftStack.Children.Add(sosActionGrid);

            // My SOS Code + Locked Point X Card
            _mySosCodeCard = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = HexBrush("#2A0E14"),
                BorderBrush = HexBrush("#DC2626"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(12, 10, 12, 10),
                Margin = new Thickness(0, 0, 0, 10)
            };
            var codeCol = new StackPanel();
            _mySosCodeText = new TextBlock
            {
                Text = "Mã SOS của bạn: ---",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 13.5
            };
            _mySosPointXText = new TextBlock
            {
                Text = "Điểm X đã khóa: Chưa có tọa độ",
                Foreground = HexBrush("#FCA5A5"),
                FontSize = 12,
                Margin = new Thickness(0, 3, 0, 0)
            };
            codeCol.Children.Add(_mySosCodeText);
            codeCol.Children.Add(_mySosPointXText);
            _mySosCodeCard.Child = codeCol;
            leftStack.Children.Add(_mySosCodeCard);

            // Unified 4-ring Radar + Compass Control
            _radarControl = new SosRadarControl();
            leftStack.Children.Add(_radarControl);

            // Saved SOS Beacons Card ("Điểm SOS đã lưu") — Collapsible 2 slots
            var beaconsCard = new Border
            {
                Background = HexBrush("#0E1525"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(12),
                Margin = new Thickness(0, 0, 0, 10)
            };
            var beaconsCol = new StackPanel();
            var beaconsHdr = new Grid { Margin = new Thickness(0, 0, 0, 8) };
            beaconsHdr.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            beaconsHdr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            beaconsHdr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var bTitleRow = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            bTitleRow.Children.Add(new TextBlock
            {
                Text = "SOS",
                Foreground = HexBrush("#EF4444"),
                FontWeight = FontWeights.ExtraBold,
                FontSize = 11.5,
                Margin = new Thickness(0, 0, 8, 0),
                VerticalAlignment = VerticalAlignment.Center
            });
            bTitleRow.Children.Add(new TextBlock
            {
                Text = "Điểm SOS đã lưu",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 13,
                VerticalAlignment = VerticalAlignment.Center
            });
            beaconsHdr.Children.Add(bTitleRow);

            _btnToggleBeacons = MakeButton("Mở rộng", "#0F172A", "#7DD3FC", 84, 28);
            _btnToggleBeacons.FontSize = 11;
            _btnToggleBeacons.Visibility = Visibility.Collapsed;
            _btnToggleBeacons.Margin = new Thickness(0, 0, 6, 0);
            _btnToggleBeacons.Click += delegate
            {
                _expandBeacons = !_expandBeacons;
                RefreshBeaconListUi();
            };
            Grid.SetColumn(_btnToggleBeacons, 1);
            beaconsHdr.Children.Add(_btnToggleBeacons);

            _btnSyncBeacons = MakeButton("Đồng bộ", "#1E293B", "#CBD5E1", 76, 28);
            _btnSyncBeacons.FontSize = 11.5;
            _btnSyncBeacons.Click += delegate { FetchServerBeaconsAsync(false); };
            Grid.SetColumn(_btnSyncBeacons, 2);
            beaconsHdr.Children.Add(_btnSyncBeacons);
            beaconsCol.Children.Add(beaconsHdr);

            _beaconEmptyText = new TextBlock
            {
                Text = "Chưa có điểm SOS nào. Máy PC tự cập nhật ngay khi có tín hiệu Bluetooth hoặc từ Server.",
                Foreground = HexBrush("#64748B"),
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 4, 0, 4)
            };
            beaconsCol.Children.Add(_beaconEmptyText);

            var beaconScroll = new ScrollViewer { MaxHeight = 250, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            _beaconListStack = new StackPanel();
            beaconScroll.Content = _beaconListStack;
            beaconsCol.Children.Add(beaconScroll);

            beaconsCard.Child = beaconsCol;
            leftStack.Children.Add(beaconsCard);

            // Quick Survival Tools Row ("Còi hú" + "Bluetooth Mesh" + "Danh bạ SOS")
            var toolsRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 10) };
            _btnSiren = MakeButton("Còi hú: TẮT", "#1E293B", "#E2E8F0", 116, 36);
            _btnSiren.FontWeight = FontWeights.Bold;
            _btnSiren.Margin = new Thickness(0, 0, 6, 0);
            _btnSiren.Click += delegate { ToggleSiren(); };
            toolsRow.Children.Add(_btnSiren);

            _btnMeshToggle = MakeButton("BT Mesh: BẬT", "#0C2D48", "#7DD3FC", 122, 36);
            _btnMeshToggle.FontWeight = FontWeights.Bold;
            _btnMeshToggle.Margin = new Thickness(0, 0, 6, 0);
            _btnMeshToggle.Click += delegate { ToggleMesh(); };
            toolsRow.Children.Add(_btnMeshToggle);

            _btnContactsToggle = MakeButton("Danh bạ SOS", "#064E3B", "#6EE7B7", 118, 36);
            _btnContactsToggle.FontWeight = FontWeights.Bold;
            _btnContactsToggle.Click += delegate
            {
                _contactsCard.Visibility = _contactsCard.Visibility == Visibility.Visible
                    ? Visibility.Collapsed
                    : Visibility.Visible;
            };
            toolsRow.Children.Add(_btnContactsToggle);
            leftStack.Children.Add(toolsRow);

            // Contacts & Gmail SOS Card
            _contactsCard = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = HexBrush("#131C31"),
                BorderBrush = HexBrush("#10B981"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(12),
                Margin = new Thickness(0, 0, 0, 10)
            };
            var cStack = new StackPanel();
            cStack.Children.Add(new TextBlock
            {
                Text = "Danh bạ người thân & Gửi cảnh báo Gmail SOS",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 12.5,
                Margin = new Thickness(0, 0, 0, 8)
            });
            cStack.Children.Add(new TextBlock { Text = "Gmail người thân (cách nhau dấu phẩy):", Foreground = HexBrush("#94A3B8"), FontSize = 11 });
            _cfgEmailsBox = new TextBox { Background = HexBrush("#0E1525"), Foreground = Brushes.White, CaretBrush = Brushes.White, Padding = new Thickness(8, 6, 8, 6), Margin = new Thickness(0, 3, 0, 6) };
            cStack.Children.Add(_cfgEmailsBox);
            cStack.Children.Add(new TextBlock { Text = "SĐT người thân:", Foreground = HexBrush("#94A3B8"), FontSize = 11 });
            _cfgPhonesBox = new TextBox { Background = HexBrush("#0E1525"), Foreground = Brushes.White, CaretBrush = Brushes.White, Padding = new Thickness(8, 6, 8, 6), Margin = new Thickness(0, 3, 0, 6) };
            cStack.Children.Add(_cfgPhonesBox);
            cStack.Children.Add(new TextBlock { Text = "Nội dung SOS:", Foreground = HexBrush("#94A3B8"), FontSize = 11 });
            _cfgMsgBox = new TextBox { Text = "KHẨN CẤP! Cần cứu hộ ngay!", Background = HexBrush("#0E1525"), Foreground = Brushes.White, CaretBrush = Brushes.White, Padding = new Thickness(8, 6, 8, 6), Margin = new Thickness(0, 3, 0, 8) };
            cStack.Children.Add(_cfgMsgBox);
            var cBtns = new StackPanel { Orientation = Orientation.Horizontal };
            var btnSaveCfg = MakeButton("Lưu danh bạ", "#334155", "#FFFFFF", 110, 30);
            btnSaveCfg.Margin = new Thickness(0, 0, 8, 0);
            btnSaveCfg.Click += delegate { SavePcContactsConfig(); AddSystemMessage("Đã lưu danh bạ SOS trên PC."); };
            var btnSendGmail = MakeButton("Gửi Gmail SOS ngay", "#059669", "#FFFFFF", 146, 30);
            btnSendGmail.FontWeight = FontWeights.Bold;
            btnSendGmail.Click += delegate { SendGmailSosAlertAsync(); };
            cBtns.Children.Add(btnSaveCfg);
            cBtns.Children.Add(btnSendGmail);
            cStack.Children.Add(cBtns);
            _contactsCard.Child = cStack;
            leftStack.Children.Add(_contactsCard);
            LoadPcContactsConfig();

            // GPS Card ("GPS: ... | Cập nhật GPS")
            var gpsCard = new Border
            {
                Background = HexBrush("#0E1525"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(12, 9, 12, 9)
            };
            var gpsGrid = new Grid();
            gpsGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            gpsGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            _gpsText = new TextBlock
            {
                Text = "GPS PC: Đang lấy tọa độ...",
                Foreground = HexBrush("#BAE6FD"),
                FontSize = 12,
                VerticalAlignment = VerticalAlignment.Center,
                TextWrapping = TextWrapping.Wrap
            };
            gpsGrid.Children.Add(_gpsText);
            _btnRefreshGps = MakeButton("Cập nhật GPS", "#1E293B", "#7DD3FC", 104, 30);
            _btnRefreshGps.FontSize = 11.5;
            _btnRefreshGps.Click += delegate { RefreshPcGpsAsync(false); };
            Grid.SetColumn(_btnRefreshGps, 1);
            gpsGrid.Children.Add(_btnRefreshGps);
            gpsCard.Child = gpsGrid;
            leftStack.Children.Add(gpsCard);

            leftScroll.Content = leftStack;
            body.Children.Add(leftScroll);

            // ================= RIGHT COLUMN: BLUETOOTH OFFLINE, METER, FILTERED APP SOS, CHAT =================
            var rightGrid = new Grid();
            Grid.SetColumn(rightGrid, 2);
            rightGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            rightGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            rightGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            rightGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            rightGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            rightGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            // Section Title + Quét Bluetooth
            var btHeader = new Grid { Margin = new Thickness(0, 0, 0, 8) };
            btHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            btHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            btHeader.Children.Add(new TextBlock
            {
                Text = "Nhắn tin Bluetooth Offline (Rừng / Hang động)",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 14,
                VerticalAlignment = VerticalAlignment.Center
            });
            _btnScan = MakeButton("Quét Bluetooth", "#10B981", "#052E16", 132, 32);
            _btnScan.FontWeight = FontWeights.Bold;
            _btnScan.Click += delegate { TriggerScan(); };
            Grid.SetColumn(_btnScan, 1);
            btHeader.Children.Add(_btnScan);
            rightGrid.Children.Add(btHeader);

            // Continuous RSSI & Distance Meter Card (exact match to mobile screenshot!)
            var meterCard = new Border
            {
                Background = HexBrush("#082221"),
                BorderBrush = HexBrush("#10B981"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(12),
                Margin = new Thickness(0, 0, 0, 8)
            };
            var meterCol = new StackPanel();
            var meterTop = new Grid();
            meterTop.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            meterTop.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            _meterTitleText = new TextBlock
            {
                Text = "Chưa đo được sóng đồng đội • Đang nghe BLE...",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 13
            };
            meterTop.Children.Add(_meterTitleText);
            var continuousTag = new TextBlock
            {
                Text = "Đo liên tục: BẬT",
                Foreground = HexBrush("#6EE7B7"),
                FontWeight = FontWeights.Bold,
                FontSize = 11.5
            };
            Grid.SetColumn(continuousTag, 1);
            meterTop.Children.Add(continuousTag);
            meterCol.Children.Add(meterTop);

            var meterMid = new Grid { Margin = new Thickness(0, 8, 0, 6) };
            meterMid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            meterMid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) });
            meterMid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var barCol = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            var barTrack = new Border
            {
                Height = 8,
                CornerRadius = new CornerRadius(4),
                Background = HexBrush("#1E293B"),
                ClipToBounds = true
            };
            _meterProgressFill = new Border
            {
                Height = 8,
                Width = 0,
                HorizontalAlignment = HorizontalAlignment.Left,
                CornerRadius = new CornerRadius(4),
                Background = HexBrush("#10B981")
            };
            barTrack.Child = _meterProgressFill;
            barCol.Children.Add(barTrack);

            _meterSubText = new TextBlock
            {
                Text = "Sóng: --% (-- dBm) • Bluetooth (Liên tục)",
                Foreground = HexBrush("#CBD5E1"),
                FontSize = 11.5,
                Margin = new Thickness(0, 6, 0, 0)
            };
            barCol.Children.Add(_meterSubText);
            meterMid.Children.Add(barCol);

            var bigDistBox = new Border
            {
                Background = HexBrush("#06332D"),
                BorderBrush = HexBrush("#10B981"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(14, 6, 14, 6),
                MinWidth = 104
            };
            var bigDistStack = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center };
            _meterBigDistText = new TextBlock
            {
                Text = "-- m",
                Foreground = HexBrush("#6EE7B7"),
                FontWeight = FontWeights.ExtraBold,
                FontSize = 20,
                HorizontalAlignment = HorizontalAlignment.Center
            };
            bigDistStack.Children.Add(_meterBigDistText);
            bigDistStack.Children.Add(new TextBlock
            {
                Text = "Số mét thực tế",
                Foreground = HexBrush("#94A3B8"),
                FontSize = 10.5,
                HorizontalAlignment = HorizontalAlignment.Center
            });
            bigDistBox.Child = bigDistStack;
            Grid.SetColumn(bigDistBox, 2);
            meterMid.Children.Add(bigDistBox);
            meterCol.Children.Add(meterMid);

            _meterPeerPills = new StackPanel { Orientation = Orientation.Horizontal };
            meterCol.Children.Add(_meterPeerPills);

            meterCard.Child = meterCol;
            Grid.SetRow(meterCard, 1);
            rightGrid.Children.Add(meterCard);

            // Connected Status Bar ("Đã kết nối: ... | Ngắt")
            _connBar = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = HexBrush("#064E3B"),
                BorderBrush = HexBrush("#10B981"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(12, 6, 12, 6),
                Margin = new Thickness(0, 0, 0, 8)
            };
            var connBarGrid = new Grid();
            connBarGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            connBarGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            _connBarText = new TextBlock
            {
                Text = "Đã kết nối",
                Foreground = HexBrush("#A7F3D0"),
                FontWeight = FontWeights.Bold,
                FontSize = 12.5,
                VerticalAlignment = VerticalAlignment.Center
            };
            connBarGrid.Children.Add(_connBarText);
            _btnDisconnect = MakeButton("Ngắt", "#7F1D1D", "#FECACA", 68, 26);
            _btnDisconnect.FontSize = 11.5;
            _btnDisconnect.Click += delegate { DisconnectPeer("Đã ngắt kết nối Bluetooth."); };
            Grid.SetColumn(_btnDisconnect, 1);
            connBarGrid.Children.Add(_btnDisconnect);
            _connBar.Child = connBarGrid;
            Grid.SetRow(_connBar, 2);
            rightGrid.Children.Add(_connBar);

            // Filtered App SOS Devices Card ("Thiết bị nhóm SOS xung quanh (tự động ghép khi mở SOS)")
            var devCard = new Border
            {
                Background = HexBrush("#0E1525"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(10),
                Margin = new Thickness(0, 0, 0, 8)
            };
            var devCol = new StackPanel();
            devCol.Children.Add(new TextBlock
            {
                Text = "Thiết bị nhóm SOS xung quanh (chỉ hiện máy đang mở app AI Omni SOS):",
                Foreground = HexBrush("#94A3B8"),
                FontSize = 11.5,
                Margin = new Thickness(0, 0, 0, 6)
            });
            _deviceEmptyText = new TextBlock
            {
                Text = "Đang tự động tìm các điện thoại đang mở app AI Omni SOS...",
                Foreground = HexBrush("#64748B"),
                FontSize = 11.5
            };
            devCol.Children.Add(_deviceEmptyText);
            var devScroll = new ScrollViewer { MaxHeight = 126, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            _deviceCardsStack = new StackPanel();
            devScroll.Content = _deviceCardsStack;
            devCol.Children.Add(devScroll);
            devCard.Child = devCol;
            Grid.SetRow(devCard, 3);
            rightGrid.Children.Add(devCard);

            // Chat + Call Banner
            var chatWrap = new Grid();
            Grid.SetRow(chatWrap, 4);
            chatWrap.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            chatWrap.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            chatWrap.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

            _incomingAlertBanner = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = HexBrush("#0F172A"),
                BorderBrush = HexBrush("#38BDF8"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(10, 6, 10, 6),
                Margin = new Thickness(0, 0, 0, 6)
            };
            var alertGrid = new Grid();
            alertGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            alertGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            _incomingAlertText = new TextBlock
            {
                Foreground = HexBrush("#7DD3FC"),
                FontWeight = FontWeights.Bold,
                FontSize = 12,
                VerticalAlignment = VerticalAlignment.Center,
                TextWrapping = TextWrapping.Wrap
            };
            alertGrid.Children.Add(_incomingAlertText);
            var btnDismissAlert = MakeButton("Đóng", "#1E293B", "#94A3B8", 54, 24);
            btnDismissAlert.FontSize = 11;
            btnDismissAlert.Click += delegate { _incomingAlertBanner.Visibility = Visibility.Collapsed; };
            Grid.SetColumn(btnDismissAlert, 1);
            alertGrid.Children.Add(btnDismissAlert);
            _incomingAlertBanner.Child = alertGrid;
            chatWrap.Children.Add(_incomingAlertBanner);

            _callBanner = new Border
            {
                Visibility = Visibility.Collapsed,
                Background = HexBrush("#1E3A8A"),
                BorderBrush = HexBrush("#60A5FA"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(10, 6, 10, 6),
                Margin = new Thickness(0, 0, 0, 8)
            };
            Grid.SetRow(_callBanner, 1);
            var callGrid = new Grid();
            callGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            callGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            callGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            _callBannerText = new TextBlock
            {
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 12.5,
                VerticalAlignment = VerticalAlignment.Center
            };
            callGrid.Children.Add(_callBannerText);
            _btnCallAccept = MakeButton("Nghe máy", "#10B981", "#052E16", 86, 28);
            _btnCallAccept.FontWeight = FontWeights.Bold;
            _btnCallAccept.Margin = new Thickness(8, 0, 6, 0);
            _btnCallAccept.Click += delegate { AcceptVoiceCall(); };
            Grid.SetColumn(_btnCallAccept, 1);
            callGrid.Children.Add(_btnCallAccept);
            _btnCallEnd = MakeButton("Kết thúc", "#EF4444", "#FFFFFF", 84, 28);
            _btnCallEnd.FontWeight = FontWeights.Bold;
            _btnCallEnd.Click += delegate { EndVoiceCall(true); };
            Grid.SetColumn(_btnCallEnd, 2);
            callGrid.Children.Add(_btnCallEnd);
            _callBanner.Child = callGrid;
            chatWrap.Children.Add(_callBanner);

            var chatBorder = new Border
            {
                Background = HexBrush("#0E1525"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(10)
            };
            Grid.SetRow(chatBorder, 2);
            _chatScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            _chatStack = new StackPanel();
            _chatScroll.Content = _chatStack;
            chatBorder.Child = _chatScroll;
            chatWrap.Children.Add(chatBorder);
            rightGrid.Children.Add(chatWrap);

            // Bottom Media + Chat Composer
            var bottomCol = new StackPanel { Margin = new Thickness(0, 8, 0, 0) };
            Grid.SetRow(bottomCol, 5);

            var mediaRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 8) };
            _btnCallToggle = MakeButton("Gọi BT", "#0F766E", "#FFFFFF", 104, 32);
            _btnCallToggle.FontWeight = FontWeights.Bold;
            _btnCallToggle.IsEnabled = false;
            _btnCallToggle.Click += delegate
            {
                if (_callState == 0) StartVoiceCall();
                else EndVoiceCall(true);
            };
            mediaRow.Children.Add(_btnCallToggle);

            _btnPtt = MakeButton("Giữ để nói", "#1E293B", "#7DD3FC", 124, 32);
            _btnPtt.FontWeight = FontWeights.Bold;
            _btnPtt.Margin = new Thickness(8, 0, 8, 0);
            _btnPtt.IsEnabled = false;
            _btnPtt.PreviewMouseLeftButtonDown += delegate { StartPtt(); };
            _btnPtt.PreviewMouseLeftButtonUp += delegate { StopPtt(); };
            _btnPtt.LostMouseCapture += delegate { if (_pttSpeaking) StopPtt(); };
            mediaRow.Children.Add(_btnPtt);

            _btnPhoto = MakeButton("Gửi ảnh", "#1D4ED8", "#FFFFFF", 104, 32);
            _btnPhoto.FontWeight = FontWeights.Bold;
            _btnPhoto.IsEnabled = false;
            _btnPhoto.Click += delegate { PickAndSendPhoto(); };
            mediaRow.Children.Add(_btnPhoto);
            bottomCol.Children.Add(mediaRow);

            var composerGrid = new Grid();
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            composerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(96) });
            _inputBox = new TextBox
            {
                Background = HexBrush("#131C31"),
                Foreground = Brushes.White,
                CaretBrush = Brushes.White,
                BorderBrush = HexBrush("#334155"),
                BorderThickness = new Thickness(1),
                Padding = new Thickness(12, 8, 12, 8),
                FontSize = 13,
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

            _btnSend = MakeButton("Gửi tin", "#0284C7", "#FFFFFF", 96, 38);
            _btnSend.FontWeight = FontWeights.Bold;
            _btnSend.Click += delegate { SendCurrentInput(false); };
            Grid.SetColumn(_btnSend, 2);
            composerGrid.Children.Add(_btnSend);
            bottomCol.Children.Add(composerGrid);

            rightGrid.Children.Add(bottomCol);
            body.Children.Add(rightGrid);
            root.Children.Add(body);
            Content = root;

            AddSystemMessage("Đang khởi động máy chủ Bluetooth RFCOMM & BLE trên " + Environment.MachineName + "...");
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
                Padding = new Thickness(10, 0, 10, 0)
            };
            if (!double.IsNaN(width)) btn.Width = width;
            return btn;
        }

        // ================= SOS EMERGENCY ACTIVATION & BEACONS =================

        private void ActivateSosEmergency()
        {
            _sosActive = true;
            if (string.IsNullOrEmpty(_mySosCode))
            {
                var rnd = new Random();
                _mySosCode = "SOS-" + rnd.Next(100000, 999999);
            }
            if (!_myOriginLat.HasValue && _myLat.HasValue)
            {
                _myOriginLat = _myLat;
                _myOriginLng = _myLng;
            }

            _sosActiveBanner.Visibility = Visibility.Visible;
            _btnStopSos.Visibility = Visibility.Visible;
            _mySosCodeCard.Visibility = Visibility.Visible;
            _mySosCodeText.Text = "Mã SOS của bạn: " + _mySosCode;
            _mySosPointXText.Text = _myOriginLat.HasValue
                ? ("Điểm X đã khóa: " + _myOriginLat.Value.ToString("0.00000", CultureInfo.InvariantCulture) + ", " + _myOriginLng.Value.ToString("0.00000", CultureInfo.InvariantCulture))
                : "Điểm X đã khóa: Đang chờ GPS PC...";

            if (!SosSirenPlayer.IsPlaying)
            {
                SosSirenPlayer.Start();
                UpdateSirenUi();
            }

            var myBeacon = new SosBeaconItem
            {
                SosCode = _mySosCode,
                SenderName = Environment.MachineName + " (Máy này)",
                Source = "Máy này",
                OriginLat = _myOriginLat,
                OriginLng = _myOriginLng,
                CurrentLat = _myLat,
                CurrentLng = _myLng,
                Status = "active",
                UpdatedAt = DateTime.Now
            };
            UpsertBeacon(myBeacon);

            string ox = _myOriginLat.HasValue ? _myOriginLat.Value.ToString("0.000000", CultureInfo.InvariantCulture) : null;
            string oy = _myOriginLng.HasValue ? _myOriginLng.Value.ToString("0.000000", CultureInfo.InvariantCulture) : null;
            if (_peerConnected)
            {
                var pkt = new Dictionary<string, object>
                {
                    { "n", Environment.MachineName },
                    { "s", 1 },
                    { "c", _mySosCode },
                    { "m", "KÍCH HOẠT SOS KHẨN CẤP từ " + Environment.MachineName + "!" },
                    { "t", (long)(DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalSeconds }
                };
                if (ox != null && oy != null)
                {
                    pkt["ox"] = ox;
                    pkt["oy"] = oy;
                    pkt["la"] = ox;
                    pkt["ln"] = oy;
                }
                SendPacketAsync(pkt, null);
            }

            PostBeaconToServerAsync(myBeacon);
            AddBubble("Tôi (" + _mySosCode + ")", "ĐÃ KÍCH HOẠT SOS KHẨN CẤP! Điểm X đã khóa.", true, true, ox, oy, null);
        }

        private void StopSosEmergency()
        {
            _sosActive = false;
            _sosActiveBanner.Visibility = Visibility.Collapsed;
            _btnStopSos.Visibility = Visibility.Collapsed;
            SosSirenPlayer.Stop();
            UpdateSirenUi();

            if (!string.IsNullOrEmpty(_mySosCode) && _beacons.ContainsKey(_mySosCode))
            {
                _beacons[_mySosCode].Status = "safe";
                _beacons[_mySosCode].UpdatedAt = DateTime.Now;
                PostBeaconToServerAsync(_beacons[_mySosCode]);
                RefreshBeaconListUi();
            }

            if (_peerConnected && !string.IsNullOrEmpty(_mySosCode))
            {
                SendBtText("[" + _mySosCode + "] Đã chuyển sang trạng thái AN TOÀN.", false, true);
            }
            AddSystemMessage("Đã tắt trạng thái SOS khẩn cấp (An toàn).");
        }

        private void ToggleSiren()
        {
            if (SosSirenPlayer.IsPlaying) SosSirenPlayer.Stop();
            else SosSirenPlayer.Start();
            UpdateSirenUi();
        }

        private void UpdateSirenUi()
        {
            bool on = SosSirenPlayer.IsPlaying;
            _btnSiren.Content = on ? "Còi hú: ĐANG BẬT" : "Còi hú: TẮT";
            _btnSiren.Background = HexBrush(on ? "#DC2626" : "#1E293B");
            _btnSiren.Foreground = Brushes.White;
        }

        private void ToggleMesh()
        {
            _meshEnabled = !_meshEnabled;
            _btnMeshToggle.Content = _meshEnabled ? "Bluetooth Mesh: BẬT" : "Bluetooth Mesh: TẮT";
            _btnMeshToggle.Background = HexBrush(_meshEnabled ? "#0C2D48" : "#1E293B");
            _btnMeshToggle.Foreground = HexBrush(_meshEnabled ? "#7DD3FC" : "#94A3B8");
            if (_meshEnabled) StartBleWatcher();
            else StopBleWatcher();
        }

        private void UpsertBeacon(SosBeaconItem incoming)
        {
            if (incoming == null || string.IsNullOrEmpty(incoming.SosCode)) return;
            SosBeaconItem existing;
            if (_beacons.TryGetValue(incoming.SosCode, out existing))
            {
                if (!existing.OriginLat.HasValue && incoming.OriginLat.HasValue)
                {
                    existing.OriginLat = incoming.OriginLat;
                    existing.OriginLng = incoming.OriginLng;
                }
                if (incoming.CurrentLat.HasValue)
                {
                    existing.CurrentLat = incoming.CurrentLat;
                    existing.CurrentLng = incoming.CurrentLng;
                }
                if (!string.IsNullOrEmpty(incoming.SenderName)) existing.SenderName = incoming.SenderName;
                if (!string.IsNullOrEmpty(incoming.Status)) existing.Status = incoming.Status;
                if (incoming.LastRssi.HasValue) existing.LastRssi = incoming.LastRssi;
                if (incoming.DistanceMeters.HasValue) existing.DistanceMeters = incoming.DistanceMeters;
                if (!string.IsNullOrEmpty(incoming.Source)) existing.Source = incoming.Source;
                existing.UpdatedAt = incoming.UpdatedAt;
            }
            else
            {
                _beacons[incoming.SosCode] = incoming;
            }
            RefreshBeaconListUi();
        }

        private void RefreshBeaconListUi()
        {
            _beaconListStack.Children.Clear();
            var list = new List<SosBeaconItem>(_beacons.Values);
            list.Sort((a, b) => b.UpdatedAt.CompareTo(a.UpdatedAt));
            _beaconEmptyText.Visibility = list.Count == 0 ? Visibility.Visible : Visibility.Collapsed;

            if (list.Count > 2)
            {
                _btnToggleBeacons.Visibility = Visibility.Visible;
                _btnToggleBeacons.Content = _expandBeacons ? "Thu gọn" : ("Mở rộng (" + list.Count + ")");
            }
            else
            {
                _btnToggleBeacons.Visibility = Visibility.Collapsed;
            }

            var shownList = _expandBeacons ? list : list.GetRange(0, Math.Min(2, list.Count));
            foreach (var b in shownList)
            {
                bool active = b.Status == "active";
                var card = new Border
                {
                    Background = HexBrush(active ? "#241118" : "#131C31"),
                    BorderBrush = HexBrush(active ? "#991B1B" : "#1E293B"),
                    BorderThickness = new Thickness(1),
                    CornerRadius = new CornerRadius(10),
                    Padding = new Thickness(10, 8, 10, 8),
                    Margin = new Thickness(0, 0, 0, 7)
                };
                var g = new Grid();
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

                var info = new StackPanel();
                info.Children.Add(new TextBlock
                {
                    Text = b.SosCode + " • " + (b.SenderName ?? "Đồng đội") + (string.IsNullOrEmpty(b.Source) ? "" : " (" + b.Source + ")"),
                    Foreground = active ? HexBrush("#FCA5A5") : Brushes.White,
                    FontWeight = FontWeights.Bold,
                    FontSize = 12.5,
                    TextWrapping = TextWrapping.Wrap
                });
                string xLine = b.OriginLat.HasValue
                    ? ("Điểm X gốc: " + b.OriginLat.Value.ToString("0.00000", CultureInfo.InvariantCulture) + ", " + b.OriginLng.Value.ToString("0.00000", CultureInfo.InvariantCulture))
                    : "Điểm X gốc: Chưa có";
                info.Children.Add(new TextBlock
                {
                    Text = xLine,
                    Foreground = HexBrush("#CBD5E1"),
                    FontSize = 11.5,
                    Margin = new Thickness(0, 2, 0, 0)
                });
                double? effectiveDist = b.DistanceMeters;
                if (!effectiveDist.HasValue && _myLat.HasValue && _myLng.HasValue)
                {
                    double? tLat = b.CurrentLat ?? b.OriginLat;
                    double? tLng = b.CurrentLng ?? b.OriginLng;
                    if (tLat.HasValue && tLng.HasValue)
                    {
                        effectiveDist = SosDistanceHelper.HaversineMeters(_myLat.Value, _myLng.Value, tLat.Value, tLng.Value);
                    }
                }
                string timeDist = "Nhận lúc " + b.UpdatedAt.ToString("HH:mm:ss") +
                    (effectiveDist.HasValue ? (" • Cách ~" + effectiveDist.Value.ToString("0.1", CultureInfo.InvariantCulture) + " m") : "");
                info.Children.Add(new TextBlock
                {
                    Text = timeDist,
                    Foreground = HexBrush("#7DD3FC"),
                    FontSize = 11,
                    Margin = new Thickness(0, 2, 0, 0)
                });
                g.Children.Add(info);

                var btnMap = MakeButton("Bản đồ 3D", "#0284C7", "#FFFFFF", 84, 30);
                btnMap.FontWeight = FontWeights.Bold;
                btnMap.FontSize = 11.5;
                btnMap.Margin = new Thickness(8, 0, 0, 0);
                var captured = b;
                btnMap.Click += delegate { SosMapHtml.Open3DSatelliteMap(captured, _myLat, _myLng); };
                Grid.SetColumn(btnMap, 1);
                g.Children.Add(btnMap);

                card.Child = g;
                _beaconListStack.Children.Add(card);
            }
        }

        // ================= GPS PC (WINDOWS GEOLOCATOR + IP FALLBACK) =================

        private void RefreshPcGpsAsync(bool silent)
        {
            if (!silent) _gpsText.Text = "GPS PC: Đang cập nhật vị trí...";
            ThreadPool.QueueUserWorkItem(delegate
            {
                double? lat = null;
                double? lng = null;
                string src = "Windows GPS";
                try
                {
                    var loc = new Geolocator { DesiredAccuracy = PositionAccuracy.High };
                    var pos = AwaitOp(loc.GetGeopositionAsync());
                    lat = pos.Coordinate.Point.Position.Latitude;
                    lng = pos.Coordinate.Point.Position.Longitude;
                }
                catch
                {
                    try
                    {
                        src = "Vị trí mạng";
                        using (var wc = new WebClient { Encoding = Encoding.UTF8 })
                        {
                            string js = wc.DownloadString("http://ip-api.com/json/?fields=status,lat,lon");
                            var ser = new JavaScriptSerializer();
                            var d = ser.Deserialize<Dictionary<string, object>>(js);
                            if (d != null && d.ContainsKey("lat") && d.ContainsKey("lon"))
                            {
                                lat = Convert.ToDouble(d["lat"], CultureInfo.InvariantCulture);
                                lng = Convert.ToDouble(d["lon"], CultureInfo.InvariantCulture);
                            }
                        }
                    }
                    catch { }
                }

                Dispatcher.BeginInvoke(new Action(delegate
                {
                    if (lat.HasValue && lng.HasValue)
                    {
                        _myLat = lat;
                        _myLng = lng;
                        if (_sosActive && !_myOriginLat.HasValue)
                        {
                            _myOriginLat = lat;
                            _myOriginLng = lng;
                            _mySosPointXText.Text = "Điểm X đã khóa: " + lat.Value.ToString("0.00000", CultureInfo.InvariantCulture) + ", " + lng.Value.ToString("0.00000", CultureInfo.InvariantCulture);
                        }
                        _gpsText.Text = "GPS (" + src + "): " + lat.Value.ToString("0.00000", CultureInfo.InvariantCulture) + ", " + lng.Value.ToString("0.00000", CultureInfo.InvariantCulture);
                    }
                    else
                    {
                        _gpsText.Text = "GPS PC: Chưa lấy được (hãy bật Location trong Windows).";
                    }
                }));
            });
        }

        // ================= BLE CONTINUOUS WATCHER (RSSI ~M + OFFLINE BEACON) =================

        private void StartBleWatcher()
        {
            if (_bleWatcher != null || !_meshEnabled) return;
            try
            {
                _bleWatcher = new BluetoothLEAdvertisementWatcher
                {
                    ScanningMode = BluetoothLEScanningMode.Active
                };
                _bleWatcher.Received += OnBleAdvertisementReceived;
                _bleWatcher.Start();
            }
            catch { }
        }

        private void StopBleWatcher()
        {
            try
            {
                if (_bleWatcher != null)
                {
                    _bleWatcher.Stop();
                    _bleWatcher = null;
                }
            }
            catch { }
        }

        private void OnBleAdvertisementReceived(BluetoothLEAdvertisementWatcher sender, BluetoothLEAdvertisementReceivedEventArgs args)
        {
            if (_closing || !_meshEnabled) return;
            int rssi = args.RawSignalStrengthInDBm;
            if (rssi >= 0 || rssi < -115) return;

            bool isSosMfg = false;
            byte[] mfgBytes = null;
            foreach (var mfg in args.Advertisement.ManufacturerData)
            {
                if (mfg.CompanyId == BleMfgSosId)
                {
                    isSosMfg = true;
                    var dr = DataReader.FromBuffer(mfg.Data);
                    mfgBytes = new byte[mfg.Data.Length];
                    dr.ReadBytes(mfgBytes);
                    break;
                }
            }

            if (!isSosMfg) return;

            string addr = FormatBtAddr(args.BluetoothAddress);
            string localName = args.Advertisement.LocalName;
            if (string.IsNullOrWhiteSpace(localName)) localName = "Máy SOS (" + addr.Substring(Math.Max(0, addr.Length - 5)) + ")";
            double dist = SosDistanceHelper.EstimateMeters(rssi);
            long nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();

            Dispatcher.BeginInvoke(new Action(delegate
            {
                BtDeviceItem item;
                if (!_bleSosDevices.TryGetValue(addr, out item))
                {
                    item = new BtDeviceItem
                    {
                        Id = addr,
                        Address = addr,
                        Name = localName,
                        IsSosApp = true
                    };
                    _bleSosDevices[addr] = item;
                }
                else if (!string.IsNullOrWhiteSpace(args.Advertisement.LocalName))
                {
                    item.Name = args.Advertisement.LocalName;
                }
                item.Rssi = rssi;
                item.DistanceMeters = dist;
                item.LastSeenMs = nowMs;

                if (mfgBytes != null && mfgBytes.Length > 0)
                {
                    TryParseBleSosPayload(mfgBytes, item.Name, rssi, dist);
                }
                RefreshMeterUi();
            }));
        }

        private void TryParseBleSosPayload(byte[] raw, string senderFallback, int rssi, double dist)
        {
            try
            {
                string txt = Encoding.UTF8.GetString(raw).Trim('\0', ' ');
                if (string.IsNullOrEmpty(txt)) return;
                if (txt.StartsWith("B|"))
                {
                    var p = txt.Split('|');
                    if (p.Length >= 5)
                    {
                        double ox, oy;
                        if (double.TryParse(p[2], NumberStyles.Float, CultureInfo.InvariantCulture, out ox) &&
                            double.TryParse(p[3], NumberStyles.Float, CultureInfo.InvariantCulture, out oy))
                        {
                            UpsertBeacon(new SosBeaconItem
                            {
                                SosCode = p[1],
                                SenderName = p.Length >= 6 && !string.IsNullOrEmpty(p[5]) ? p[5] : senderFallback,
                                Source = "BLE Offline",
                                OriginLat = ox,
                                OriginLng = oy,
                                CurrentLat = ox,
                                CurrentLng = oy,
                                Status = p[4] == "1" ? "active" : "safe",
                                LastRssi = rssi,
                                DistanceMeters = dist,
                                UpdatedAt = DateTime.Now
                            });
                        }
                    }
                }
            }
            catch { }
        }

        private static string FormatBtAddr(ulong addr)
        {
            return string.Format("{0:X2}:{1:X2}:{2:X2}:{3:X2}:{4:X2}:{5:X2}",
                (addr >> 40) & 0xFF, (addr >> 32) & 0xFF, (addr >> 24) & 0xFF,
                (addr >> 16) & 0xFF, (addr >> 8) & 0xFF, addr & 0xFF);
        }

        // ================= UI REFRESH TIMER (1S CONTINUOUS METER + NETWORK) =================

        private int _pingTick = 0;

        private void StartUiRefreshTimer()
        {
            _uiTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
            _uiTimer.Tick += delegate
            {
                bool online = NetworkInterface.GetIsNetworkAvailable();
                _netBadge.Background = HexBrush(online ? "#064E3B" : "#451A03");
                _netBadge.BorderBrush = HexBrush(online ? "#10B981" : "#F59E0B");
                _netBadgeText.Text = online ? "Có mạng" : "Offline";
                _netBadgeText.Foreground = HexBrush(online ? "#6EE7B7" : "#FCD34D");
                _pingTick++;
                if (_pingTick % 2 == 0 && _peerConnected)
                {
                    SendRfcommKeepaliveAsync();
                }
                RefreshMeterUi();
            };
            _uiTimer.Start();
        }

        private void SendRfcommKeepaliveAsync()
        {
            ThreadPool.QueueUserWorkItem(delegate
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
                        var sw = Stopwatch.StartNew();
                        lock (p.WriteLock)
                        {
                            p.Writer.WriteString("{\"n\":\"SOS\",\"p\":1}\n");
                            AwaitStoreOp(p.Writer.StoreAsync());
                        }
                        sw.Stop();
                        p.LastRttMs = sw.Elapsed.TotalMilliseconds;
                        p.LastTrafficMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                    }
                    catch
                    {
                        RemoveSinglePeer(p, p.Name + " mất kết nối Bluetooth.");
                    }
                }
            });
        }

        private void RefreshMeterUi()
        {
            long nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            BtDeviceItem best = null;
            var activePeers = new List<BtDeviceItem>();
            foreach (var kv in _bleSosDevices)
            {
                if (nowMs - kv.Value.LastSeenMs <= 12000)
                {
                    activePeers.Add(kv.Value);
                    if (best == null || kv.Value.Rssi > best.Rssi) best = kv.Value;
                }
            }

            if (best != null)
            {
                int pct = SosDistanceHelper.SignalPercent(best.Rssi);
                double meters = best.DistanceMeters ?? SosDistanceHelper.EstimateMeters(best.Rssi);
                _meterTitleText.Text = "Máy " + best.Name + " • " + SosDistanceHelper.SignalLabel(best.Rssi);
                _meterSubText.Text = "Sóng: " + pct + "% (" + best.Rssi + " dBm) • Bluetooth LE (Liên tục)";
                _meterBigDistText.Text = "~" + meters.ToString("0.1", CultureInfo.InvariantCulture) + " m";
                _meterProgressFill.Width = Math.Max(12, pct * 3.6);
                string color = pct >= 60 ? "#10B981" : (pct >= 30 ? "#F59E0B" : "#EF4444");
                _meterProgressFill.Background = HexBrush(color);

                _meterPeerPills.Children.Clear();
                foreach (var p in activePeers)
                {
                    double pm = p.DistanceMeters ?? SosDistanceHelper.EstimateMeters(p.Rssi);
                    AddMeterPill(p.Name + ": ~" + pm.ToString("0.1", CultureInfo.InvariantCulture) + " m");
                }
                return;
            }

            List<PeerConn> rfcommPeers;
            lock (_sockLock) { rfcommPeers = new List<PeerConn>(_peers); }
            if (rfcommPeers.Count > 0)
            {
                PeerConn primary = rfcommPeers[0];
                double? gpsDist = null;
                if (_myLat.HasValue && _myLng.HasValue && primary.LastLat.HasValue && primary.LastLng.HasValue)
                {
                    double d = SosDistanceHelper.HaversineMeters(_myLat.Value, _myLng.Value, primary.LastLat.Value, primary.LastLng.Value);
                    if (d <= 200.0) gpsDist = d;
                }

                int pct = primary.LastRssi.HasValue
                    ? SosDistanceHelper.SignalPercent(primary.LastRssi.Value)
                    : (gpsDist.HasValue ? (gpsDist.Value <= 15 ? 85 : (gpsDist.Value <= 50 ? 60 : 35)) : 80);
                string distText = primary.LastRssi.HasValue
                    ? ("~" + SosDistanceHelper.EstimateMeters(primary.LastRssi.Value).ToString("0.1", CultureInfo.InvariantCulture) + " m")
                    : (gpsDist.HasValue
                        ? ("~" + gpsDist.Value.ToString("0.1", CultureInfo.InvariantCulture) + " m")
                        : "Trực tiếp");
                string modeNote = primary.LastRssi.HasValue
                    ? ("Sóng: " + pct + "% (" + primary.LastRssi.Value + " dBm) • Bluetooth (Trực tiếp)")
                    : (gpsDist.HasValue
                        ? ("Sóng: " + pct + "% • Theo GPS")
                        : "Bluetooth RFCOMM trực tiếp (cập nhật v1.0.35 trên ĐT để hiện dBm)");

                _meterTitleText.Text = primary.LastRssi.HasValue
                    ? ("Máy " + primary.Name + " • " + SosDistanceHelper.SignalLabel(primary.LastRssi.Value))
                    : ("Máy " + primary.Name + " • Đã kết nối");
                _meterSubText.Text = modeNote;
                _meterBigDistText.Text = distText;
                _meterProgressFill.Width = pct > 0 ? Math.Max(12, pct * 3.6) : 0;
                _meterProgressFill.Background = HexBrush(pct >= 60 ? "#10B981" : (pct >= 30 ? "#F59E0B" : "#EF4444"));

                _meterPeerPills.Children.Clear();
                var radarTargets = new List<PcRadarTarget>();
                foreach (var rp in rfcommPeers)
                {
                    double? rDist = null;
                    string pDist = "Trực tiếp";
                    if (rp.LastRssi.HasValue)
                    {
                        rDist = SosDistanceHelper.EstimateMeters(rp.LastRssi.Value);
                        pDist = "~" + rDist.Value.ToString("0.1", CultureInfo.InvariantCulture) + " m";
                    }
                    else if (_myLat.HasValue && _myLng.HasValue && rp.LastLat.HasValue && rp.LastLng.HasValue)
                    {
                        double gd = SosDistanceHelper.HaversineMeters(_myLat.Value, _myLng.Value, rp.LastLat.Value, rp.LastLng.Value);
                        if (gd <= 200.0)
                        {
                            rDist = gd;
                            pDist = "~" + gd.ToString("0.1", CultureInfo.InvariantCulture) + " m";
                        }
                    }
                    AddMeterPill(rp.Name + ": " + pDist);
                    radarTargets.Add(new PcRadarTarget { Name = rp.Name, DistanceMeters = rDist, Connected = true, Alpha = 1.0 });
                }
                _radarControl.SetTargets(radarTargets);
                return;
            }

            _meterTitleText.Text = "Chưa kết nối đồng đội • Đang quét Bluetooth...";
            _meterSubText.Text = "Sóng: --% (-- dBm) • Bluetooth (Liên tục)";
            _meterBigDistText.Text = "-- m";
            _meterProgressFill.Width = 0;
            _meterPeerPills.Children.Clear();
            _radarControl.SetTargets(new List<PcRadarTarget>());
        }

        private void AddMeterPill(string text)
        {
            var pill = new Border
            {
                Background = HexBrush("#0F172A"),
                BorderBrush = HexBrush("#38BDF8"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(8, 3, 8, 3),
                Margin = new Thickness(0, 4, 6, 0)
            };
            pill.Child = new TextBlock
            {
                Text = text,
                Foreground = HexBrush("#BAE6FD"),
                FontSize = 11,
                FontWeight = FontWeights.Bold
            };
            _meterPeerPills.Children.Add(pill);
        }

        // ================= RFCOMM SERVER & STRICT SOS DEVICE FILTERING =================

        private void StartBluetoothAsync()
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    var svcId = RfcommServiceId.FromUuid(RfcommUuid);
                    _rfcommProvider = AwaitOp(RfcommServiceProvider.CreateAsync(svcId));
                    _listener = new StreamSocketListener();
                    _listener.ConnectionReceived += delegate(StreamSocketListener sender, StreamSocketListenerConnectionReceivedEventArgs args)
                    {
                        string remoteName = "Điện thoại";
                        string remoteAddr = "";
                        try
                        {
                            remoteAddr = args.Socket.Information.RemoteAddress != null
                                ? args.Socket.Information.RemoteAddress.CanonicalName
                                : "";
                            var btDev = AwaitOp(BluetoothDevice.FromHostNameAsync(args.Socket.Information.RemoteAddress));
                            if (btDev != null && !string.IsNullOrWhiteSpace(btDev.Name))
                                remoteName = btDev.Name;
                        }
                        catch { }
                        AttachPeerSocket(args.Socket, remoteName, remoteAddr);
                    };
                    AwaitAction(_listener.BindServiceNameAsync(
                        _rfcommProvider.ServiceId.AsString(),
                        SocketProtectionLevel.PlainSocket));
                    _rfcommProvider.StartAdvertising(_listener, true);

                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        AddSystemMessage("Sẵn sàng! Đang tự động quét & ghép máy đang mở app AI Omni SOS.");
                        AutoScanAndConnectGroup();
                    }));
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _statusBadgeText.Text = "Bluetooth PC chưa bật";
                        AddSystemMessage("Không bật được máy chủ Bluetooth: " + ex.Message);
                    }));
                }
            });
        }

        private bool HasPeerKey(string key, string remoteAddr)
        {
            lock (_sockLock)
            {
                foreach (var p in _peers)
                {
                    if (!string.IsNullOrEmpty(key) && string.Equals(p.Key, key, StringComparison.OrdinalIgnoreCase)) return true;
                    if (!string.IsNullOrEmpty(remoteAddr) && string.Equals(p.Key, remoteAddr, StringComparison.OrdinalIgnoreCase)) return true;
                    if (!string.IsNullOrEmpty(remoteAddr) && !string.IsNullOrEmpty(p.Address) && string.Equals(p.Address, remoteAddr, StringComparison.OrdinalIgnoreCase)) return true;
                }
            }
            return false;
        }

        private void AutoScanAndConnectGroup()
        {
            if (_autoScanBusy || _closing) return;
            _autoScanBusy = true;
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    var verified = new List<BtDeviceItem>();
                    var seen = new HashSet<string>();
                    var svcId = RfcommServiceId.FromUuid(RfcommUuid);
                    bool[] modes = new bool[] { true, false };
                    foreach (bool paired in modes)
                    {
                        if (_closing) break;
                        string sel = BluetoothDevice.GetDeviceSelectorFromPairingState(paired);
                        var devs = AwaitOp(DeviceInformation.FindAllAsync(sel));
                        foreach (var d in devs)
                        {
                            if (_closing || !seen.Add(d.Id)) continue;
                            try
                            {
                                var btDev = AwaitOp(BluetoothDevice.FromIdAsync(d.Id));
                                if (btDev == null) continue;
                                var res = AwaitOp(btDev.GetRfcommServicesForIdAsync(svcId, BluetoothCacheMode.Uncached));
                                if (res.Services.Count == 0) continue; // Strict filter: only AI Omni SOS app devices!

                                string canonAddr = btDev.HostName != null ? btDev.HostName.CanonicalName : "";
                                string peerName = string.IsNullOrWhiteSpace(btDev.Name) ? d.Name : btDev.Name;
                                bool already = HasPeerKey(d.Id, canonAddr);
                                verified.Add(new BtDeviceItem
                                {
                                    Id = d.Id,
                                    Name = peerName,
                                    Address = canonAddr,
                                    Paired = paired,
                                    Connected = already,
                                    IsSosApp = true
                                });

                                if (!already)
                                {
                                    var service = res.Services[0];
                                    var sock = new StreamSocket();
                                    AwaitAction(sock.ConnectAsync(service.ConnectionHostName, service.ConnectionServiceName, SocketProtectionLevel.PlainSocket));
                                    AttachPeerSocket(sock, peerName, canonAddr);
                                    verified[verified.Count - 1].Connected = true;
                                }
                            }
                            catch { }
                        }
                    }
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _devices.Clear();
                        _devices.AddRange(verified);
                        RefreshDeviceCardsUi();
                    }));
                }
                catch { }
                finally { _autoScanBusy = false; }
            });
        }

        private void TriggerScan()
        {
            _btnScan.IsEnabled = false;
            _btnScan.Content = "Đang quét...";
            AddSystemMessage("Đang lọc thiết bị đang mở app AI Omni SOS xung quanh...");
            ThreadPool.QueueUserWorkItem(delegate
            {
                var verified = new List<BtDeviceItem>();
                var seen = new HashSet<string>();
                try
                {
                    var svcId = RfcommServiceId.FromUuid(RfcommUuid);
                    bool[] modes = new bool[] { true, false };
                    foreach (bool paired in modes)
                    {
                        string sel = BluetoothDevice.GetDeviceSelectorFromPairingState(paired);
                        var devs = AwaitOp(DeviceInformation.FindAllAsync(sel));
                        foreach (var d in devs)
                        {
                            if (!seen.Add(d.Id)) continue;
                            try
                            {
                                var btDev = AwaitOp(BluetoothDevice.FromIdAsync(d.Id));
                                if (btDev == null) continue;
                                var res = AwaitOp(btDev.GetRfcommServicesForIdAsync(svcId, BluetoothCacheMode.Uncached));
                                if (res.Services.Count == 0) continue; // Hide non-SOS devices (TVs, headsets, etc.)

                                string canonAddr = btDev.HostName != null ? btDev.HostName.CanonicalName : "";
                                string peerName = string.IsNullOrWhiteSpace(btDev.Name) ? d.Name : btDev.Name;
                                verified.Add(new BtDeviceItem
                                {
                                    Id = d.Id,
                                    Name = peerName,
                                    Address = canonAddr,
                                    Paired = paired,
                                    Connected = HasPeerKey(d.Id, canonAddr),
                                    IsSosApp = true
                                });
                            }
                            catch { }
                        }
                    }
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _devices.Clear();
                        _devices.AddRange(verified);
                        RefreshDeviceCardsUi();
                        _btnScan.IsEnabled = true;
                        _btnScan.Content = "Quét Bluetooth";
                    }));
                }
                catch
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _btnScan.IsEnabled = true;
                        _btnScan.Content = "Quét Bluetooth";
                    }));
                }
            });
        }

        private void RefreshDeviceCardsUi()
        {
            _deviceCardsStack.Children.Clear();
            _deviceEmptyText.Visibility = _devices.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
            foreach (var dev in _devices)
            {
                bool isConn = dev.Connected || HasPeerKey(dev.Id, dev.Address);
                var card = new Border
                {
                    Background = HexBrush(isConn ? "#0B2938" : "#11223A"),
                    BorderBrush = HexBrush(isConn ? "#10B981" : "#0284C7"),
                    BorderThickness = new Thickness(1),
                    CornerRadius = new CornerRadius(10),
                    Padding = new Thickness(10, 7, 10, 7),
                    Margin = new Thickness(0, 0, 0, 6)
                };
                var g = new Grid();
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

                var badge = new Border
                {
                    Background = HexBrush("#0284C7"),
                    CornerRadius = new CornerRadius(5),
                    Padding = new Thickness(6, 2, 6, 2),
                    Margin = new Thickness(0, 0, 8, 0),
                    VerticalAlignment = VerticalAlignment.Center
                };
                badge.Child = new TextBlock { Text = "APP SOS", Foreground = Brushes.White, FontWeight = FontWeights.Bold, FontSize = 10 };
                g.Children.Add(badge);

                var nameTxt = new TextBlock
                {
                    Text = dev.Name,
                    Foreground = Brushes.White,
                    FontWeight = FontWeights.Bold,
                    FontSize = 12.5,
                    VerticalAlignment = VerticalAlignment.Center
                };
                Grid.SetColumn(nameTxt, 1);
                g.Children.Add(nameTxt);

                var btn = MakeButton(isConn ? "Đã nối" : "Kết nối", isConn ? "#334155" : "#0284C7", isConn ? "#94A3B8" : "#FFFFFF", 78, 28);
                btn.IsEnabled = !isConn;
                var captured = dev;
                btn.Click += delegate { ConnectSpecificDevice(captured); };
                Grid.SetColumn(btn, 2);
                g.Children.Add(btn);

                card.Child = g;
                _deviceCardsStack.Children.Add(card);
            }
        }

        private void ConnectSpecificDevice(BtDeviceItem dev)
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    var btDev = AwaitOp(BluetoothDevice.FromIdAsync(dev.Id));
                    var svcId = RfcommServiceId.FromUuid(RfcommUuid);
                    var res = AwaitOp(btDev.GetRfcommServicesForIdAsync(svcId, BluetoothCacheMode.Uncached));
                    if (res.Services.Count == 0) return;
                    var service = res.Services[0];
                    var sock = new StreamSocket();
                    AwaitAction(sock.ConnectAsync(service.ConnectionHostName, service.ConnectionServiceName, SocketProtectionLevel.PlainSocket));
                    string canonAddr = btDev.HostName != null ? btDev.HostName.CanonicalName : dev.Address;
                    AttachPeerSocket(sock, dev.Name, canonAddr);
                }
                catch { }
            });
        }

        private void AttachPeerSocket(StreamSocket socket, string label, string deviceKey)
        {
            string key = string.IsNullOrWhiteSpace(deviceKey) ? label : deviceKey;
            string remoteAddr = "";
            try { remoteAddr = socket.Information.RemoteAddress != null ? socket.Information.RemoteAddress.CanonicalName : ""; } catch { }

            var conn = new PeerConn
            {
                Key = key,
                Name = label,
                Address = remoteAddr,
                Socket = socket,
                Writer = new DataWriter(socket.OutputStream) { UnicodeEncoding = Windows.Storage.Streams.UnicodeEncoding.Utf8 },
                Reader = new DataReader(socket.InputStream) { UnicodeEncoding = Windows.Storage.Streams.UnicodeEncoding.Utf8, InputStreamOptions = InputStreamOptions.Partial }
            };

            lock (_sockLock)
            {
                if (HasPeerKey(key, remoteAddr))
                {
                    try { socket.Dispose(); } catch { }
                    Dispatcher.BeginInvoke(new Action(delegate { RefreshGroupBadgeUi(null); }));
                    return;
                }
                _peers.Add(conn);
                _peerConnected = _peers.Count > 0;
            }

            Dispatcher.BeginInvoke(new Action(delegate
            {
                RefreshGroupBadgeUi("Đã ghép vào nhóm SOS: " + label);
                RefreshDeviceCardsUi();
            }));

            ThreadPool.QueueUserWorkItem(delegate
            {
                var pending = new StringBuilder();
                try
                {
                    while (_peers.Contains(conn) && !_closing)
                    {
                        uint readCount = AwaitOp(conn.Reader.LoadAsync(8192));
                        if (readCount == 0)
                        {
                            RemoveSinglePeer(conn, label + " đã rời nhóm Bluetooth.");
                            break;
                        }
                        byte[] bytes = new byte[readCount];
                        conn.Reader.ReadBytes(bytes);
                        string chunk = Encoding.UTF8.GetString(bytes);
                        pending.Append(chunk);
                        string all = pending.ToString();
                        int nl;
                        while ((nl = all.IndexOf('\n')) >= 0)
                        {
                            string line = all.Substring(0, nl).Trim();
                            all = all.Substring(nl + 1);
                            if (line.Length > 0) ProcessRawLineFast(line);
                        }
                        pending.Clear();
                        pending.Append(all);
                    }
                }
                catch
                {
                    RemoveSinglePeer(conn, label + " đã ngắt kết nối.");
                }
            });
        }

        private void RefreshGroupBadgeUi(string logLine)
        {
            int count;
            var names = new List<string>();
            lock (_sockLock)
            {
                count = _peers.Count;
                foreach (var p in _peers) names.Add(p.Name);
            }
            _peerConnected = count > 0;
            if (count > 0)
            {
                _statusBadge.Background = HexBrush("#064E3B");
                _statusBadge.BorderBrush = HexBrush("#10B981");
                _statusBadgeText.Text = "Nhóm SOS: " + count + " máy";
                _statusBadgeText.Foreground = HexBrush("#6EE7B7");
                _connBar.Visibility = Visibility.Visible;
                _connBarText.Text = "Đã kết nối: " + string.Join(", ", names.ToArray());
                _btnCallToggle.IsEnabled = true;
                _btnPtt.IsEnabled = true;
                _btnPhoto.IsEnabled = true;
            }
            else
            {
                _statusBadge.Background = HexBrush("#1E293B");
                _statusBadge.BorderBrush = HexBrush("#38BDF8");
                _statusBadgeText.Text = "Chờ kết nối BT";
                _statusBadgeText.Foreground = HexBrush("#7DD3FC");
                _connBar.Visibility = Visibility.Collapsed;
                _btnCallToggle.IsEnabled = false;
                _btnPtt.IsEnabled = false;
                _btnPhoto.IsEnabled = false;
            }
            if (!string.IsNullOrEmpty(logLine)) AddSystemMessage(logLine);
        }

        private void RemoveSinglePeer(PeerConn conn, string reason)
        {
            bool removed = false;
            lock (_sockLock)
            {
                removed = _peers.Remove(conn);
                _peerConnected = _peers.Count > 0;
            }
            try { if (conn.Writer != null) conn.Writer.Dispose(); } catch { }
            try { if (conn.Reader != null) conn.Reader.Dispose(); } catch { }
            try { if (conn.Socket != null) conn.Socket.Dispose(); } catch { }
            if (removed && !_closing)
            {
                Dispatcher.BeginInvoke(new Action(delegate
                {
                    if (_peers.Count == 0 && _callState != 0) EndVoiceCall(false);
                    RefreshGroupBadgeUi(reason);
                    RefreshDeviceCardsUi();
                }));
            }
        }

        private void DisconnectPeer(string reason)
        {
            List<PeerConn> all;
            lock (_sockLock)
            {
                all = new List<PeerConn>(_peers);
                _peers.Clear();
                _peerConnected = false;
            }
            foreach (var p in all)
            {
                try { if (p.Writer != null) p.Writer.Dispose(); } catch { }
                try { if (p.Reader != null) p.Reader.Dispose(); } catch { }
                try { if (p.Socket != null) p.Socket.Dispose(); } catch { }
            }
            if (!_closing)
            {
                if (_callState != 0) EndVoiceCall(false);
                RefreshGroupBadgeUi(reason);
                RefreshDeviceCardsUi();
            }
        }

        private void ShutdownAll()
        {
            _closing = true;
            try { if (_bridge != null) _bridge.Stop(); } catch { }
            try { if (_uiTimer != null) _uiTimer.Stop(); } catch { }
            try { if (_radarControl != null) _radarControl.Stop(); } catch { }
            SosSirenPlayer.Stop();
            StopBleWatcher();
            _voice.Dispose();
            DisconnectPeer(null);
            try { if (_rfcommProvider != null) _rfcommProvider.StopAdvertising(); } catch { }
            try { if (_listener != null) _listener.Dispose(); } catch { }
        }

        private void StartLocalBridge()
        {
            _bridge = new PcLocalBridge(
                BuildBridgeStateJson,
                delegate { Dispatcher.BeginInvoke(new Action(TriggerScan)); },
                delegate(string addr)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        foreach (var d in _devices)
                        {
                            if (string.Equals(d.Address, addr, StringComparison.OrdinalIgnoreCase) ||
                                string.Equals(d.Name, addr, StringComparison.OrdinalIgnoreCase) ||
                                string.Equals(d.Id, addr, StringComparison.OrdinalIgnoreCase))
                            {
                                ConnectSpecificDevice(d);
                                break;
                            }
                        }
                    }));
                },
                delegate { Dispatcher.BeginInvoke(new Action(delegate { DisconnectPeer("Đã ngắt từ Web."); })); },
                delegate(string payload) { ThreadPool.QueueUserWorkItem(delegate { WriteRawLineSync(payload); }); },
                delegate(bool en)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        if (en) SosSirenPlayer.Start();
                        else SosSirenPlayer.Stop();
                        UpdateSirenUi();
                    }));
                },
                delegate { Dispatcher.BeginInvoke(new Action(ActivateSosEmergency)); }
            );
            _bridge.Start();
        }

        private string BuildBridgeStateJson(long sinceId)
        {
            var devList = new List<Dictionary<string, object>>();
            var connNames = new List<string>();
            var connAddrs = new List<string>();
            var peerRssiByName = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);

            lock (_sockLock)
            {
                foreach (var p in _peers)
                {
                    connNames.Add(p.Name);
                    if (!string.IsNullOrEmpty(p.Address)) connAddrs.Add(p.Address);
                    if (p.LastRssi.HasValue) peerRssiByName[p.Name] = p.LastRssi.Value;
                }
            }

            foreach (var d in new List<BtDeviceItem>(_devices))
            {
                int? r = peerRssiByName.ContainsKey(d.Name) ? (int?)peerRssiByName[d.Name] : (d.Rssi < 0 ? (int?)d.Rssi : null);
                devList.Add(new Dictionary<string, object>
                {
                    { "name", d.Name },
                    { "address", string.IsNullOrEmpty(d.Address) ? d.Id : d.Address },
                    { "bonded", d.Paired },
                    { "rssi", r },
                    { "isSosApp", true }
                });
            }

            var beaconList = new List<Dictionary<string, object>>();
            foreach (var b in new List<SosBeaconItem>(_beacons.Values))
            {
                beaconList.Add(new Dictionary<string, object>
                {
                    { "sosCode", b.SosCode },
                    { "senderName", b.SenderName },
                    { "source", "bluetooth" },
                    { "originLat", b.OriginLat },
                    { "originLng", b.OriginLng },
                    { "currentLat", b.CurrentLat },
                    { "currentLng", b.CurrentLng },
                    { "status", b.Status },
                    { "lastRssi", b.LastRssi },
                    { "distanceMeters", b.DistanceMeters },
                    { "currentTimestampMs", new DateTimeOffset(b.UpdatedAt.ToUniversalTime()).ToUnixTimeMilliseconds() }
                });
            }

            var evtList = new List<Dictionary<string, object>>();
            lock (_bridgeLock)
            {
                foreach (var e in _bridgeEvents)
                {
                    if (e.Id > sinceId)
                    {
                        evtList.Add(new Dictionary<string, object>
                        {
                            { "id", e.Id },
                            { "raw", e.Raw },
                            { "rssi", e.Rssi },
                            { "receivedAt", e.ReceivedAt }
                        });
                    }
                }
            }

            var root = new Dictionary<string, object>
            {
                { "ok", true },
                { "pcName", Environment.MachineName },
                { "bluetoothEnabled", true },
                { "sirenActive", SosSirenPlayer.IsPlaying },
                { "lat", _myLat },
                { "lng", _myLng },
                { "connectedNames", connNames },
                { "connectedAddresses", connAddrs },
                { "devices", devList },
                { "beacons", beaconList },
                { "events", evtList }
            };
            return new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 }.Serialize(root);
        }

        private string GetPcConfigPath()
        {
            string dir = System.IO.Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                "AiOmniSosPc"
            );
            Directory.CreateDirectory(dir);
            return System.IO.Path.Combine(dir, "config.json");
        }

        private void LoadPcContactsConfig()
        {
            try
            {
                string p = GetPcConfigPath();
                if (!File.Exists(p)) return;
                var ser = new JavaScriptSerializer();
                var d = ser.Deserialize<Dictionary<string, object>>(File.ReadAllText(p, Encoding.UTF8));
                if (d == null) return;
                if (d.ContainsKey("emails")) _cfgEmailsBox.Text = Convert.ToString(d["emails"]);
                if (d.ContainsKey("phones")) _cfgPhonesBox.Text = Convert.ToString(d["phones"]);
                if (d.ContainsKey("msg")) _cfgMsgBox.Text = Convert.ToString(d["msg"]);
            }
            catch { }
        }

        private void SavePcContactsConfig()
        {
            try
            {
                var ser = new JavaScriptSerializer();
                var d = new Dictionary<string, object>
                {
                    { "emails", (_cfgEmailsBox.Text ?? "").Trim() },
                    { "phones", (_cfgPhonesBox.Text ?? "").Trim() },
                    { "msg", (_cfgMsgBox.Text ?? "").Trim() }
                };
                File.WriteAllText(GetPcConfigPath(), ser.Serialize(d), Encoding.UTF8);
            }
            catch { }
        }

        private void SendGmailSosAlertAsync()
        {
            SavePcContactsConfig();
            string rawEmails = (_cfgEmailsBox.Text ?? "").Trim();
            if (string.IsNullOrEmpty(rawEmails))
            {
                AddSystemMessage("Hãy nhập Gmail người thân trước khi bấm Gửi Gmail SOS.");
                return;
            }
            var emails = new List<string>();
            foreach (var part in rawEmails.Split(',', ';'))
            {
                string t = part.Trim();
                if (!string.IsNullOrEmpty(t)) emails.Add(t);
            }
            var phones = new List<string>();
            foreach (var part in (_cfgPhonesBox.Text ?? "").Split(',', ';'))
            {
                string t = part.Trim();
                if (!string.IsNullOrEmpty(t)) phones.Add(t);
            }
            string msg = (_cfgMsgBox.Text ?? "KHẨN CẤP! Cần cứu hộ ngay!").Trim();
            AddSystemMessage("Đang gửi cảnh báo Gmail SOS kèm tọa độ PC...");
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                    using (var wc = new WebClient { Encoding = Encoding.UTF8 })
                    {
                        wc.Headers[HttpRequestHeader.ContentType] = "application/json";
                        var payload = new Dictionary<string, object>
                        {
                            { "senderName", Environment.MachineName },
                            { "emails", emails },
                            { "phones", phones },
                            { "message", msg },
                            { "lat", _myLat },
                            { "lng", _myLng }
                        };
                        var ser = new JavaScriptSerializer();
                        wc.UploadString("https://ai-nhan-dien-ptk.onrender.com/api/sos-alert", "POST", ser.Serialize(payload));
                    }
                    Dispatcher.BeginInvoke(new Action(delegate { AddSystemMessage("Đã gửi Gmail SOS tới " + string.Join(", ", emails.ToArray()) + "!"); }));
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate { AddSystemMessage("Lỗi gửi Gmail SOS: " + ex.Message); }));
                }
            });
        }

        private void ShowIncomingAlertBanner(string text, bool isSos)
        {
            _incomingAlertBanner.Background = HexBrush(isSos ? "#450A0A" : "#0F172A");
            _incomingAlertBanner.BorderBrush = HexBrush(isSos ? "#EF4444" : "#38BDF8");
            _incomingAlertText.Foreground = HexBrush(isSos ? "#FCA5A5" : "#7DD3FC");
            _incomingAlertText.Text = (isSos ? "⚠ SOS: " : "🔔 Tin mới: ") + text;
            _incomingAlertBanner.Visibility = Visibility.Visible;
        }

        // ================= AUDIO / PHOTO / JSON PACKET HANDLING =================

        private void ProcessRawLineFast(string line)
        {
            if (line.Contains("\"tp\":\"aud\"") || line.Contains("\"tp\": \"aud\""))
            {
                try
                {
                    var ser = new JavaScriptSerializer();
                    var data = ser.Deserialize<Dictionary<string, object>>(line);
                    if (data != null && data.ContainsKey("d"))
                    {
                        byte[] pcm = Convert.FromBase64String(Convert.ToString(data["d"]));
                        _voice.PlayPcm(pcm);
                    }
                }
                catch { }
                return;
            }
            int? peerRssi = null;
            lock (_sockLock)
            {
                if (_peers.Count > 0 && _peers[0].LastRssi.HasValue) peerRssi = _peers[0].LastRssi;
            }
            lock (_bridgeLock)
            {
                _bridgeEvents.Add(new BridgeEventItem
                {
                    Id = _nextBridgeEventId++,
                    Raw = line,
                    Rssi = peerRssi,
                    ReceivedAt = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                });
                if (_bridgeEvents.Count > 120) _bridgeEvents.RemoveAt(0);
            }
            Dispatcher.BeginInvoke(new Action(delegate { HandleIncomingBtJson(line); }));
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
                catch { RemoveSinglePeer(p, p.Name + " mất kết nối khi gửi."); }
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
                }
            });
        }

        private void SendCurrentInput(bool isSos)
        {
            string text = (_inputBox.Text ?? "").Trim();
            if (string.IsNullOrEmpty(text)) return;
            _inputBox.Clear();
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
            SendPacketAsync(new Dictionary<string, object> { { "n", "SOS" }, { "tp", "call_req" } }, null);
        }

        private void AcceptVoiceCall()
        {
            if (!_peerConnected) return;
            SendPacketAsync(new Dictionary<string, object> { { "n", "SOS" }, { "tp", "call_acc" } }, delegate { BeginVoiceStream(); });
        }

        private void BeginVoiceStream()
        {
            _callState = 3;
            UpdateCallUi();
            if (!_voice.StartCapture(SendCapturedAudioFrame))
            {
                AddSystemMessage("Không mở được micro PC: " + (_voice.LastCaptureError ?? "Chưa cấp quyền"));
            }
        }

        private void EndVoiceCall(bool notifyPeer)
        {
            _callState = 0;
            _pttSpeaking = false;
            _voice.StopCapture();
            _voice.StopPlayback();
            UpdateCallUi();
            if (notifyPeer && _peerConnected)
            {
                SendPacketAsync(new Dictionary<string, object> { { "n", "SOS" }, { "tp", "call_end" } }, null);
            }
        }

        private void StartPtt()
        {
            if (!_peerConnected || _pttSpeaking) return;
            _pttSpeaking = true;
            _btnPtt.Background = HexBrush("#DC2626");
            _btnPtt.Foreground = Brushes.White;
            _btnPtt.Content = "Đang nói... (Thả ra)";
            if (!_voice.StartCapture(SendCapturedAudioFrame))
            {
                AddSystemMessage("Không thu được micro PC: " + (_voice.LastCaptureError ?? "Lỗi micro"));
                StopPtt();
            }
        }

        private void StopPtt()
        {
            if (!_pttSpeaking) return;
            _pttSpeaking = false;
            _voice.StopCapture();
            _btnPtt.Background = HexBrush("#1E293B");
            _btnPtt.Foreground = HexBrush("#7DD3FC");
            _btnPtt.Content = "Giữ để nói";
        }

        private void SendCapturedAudioFrame(byte[] pcm)
        {
            if (!_peerConnected || pcm == null || pcm.Length == 0) return;
            var pkt = new Dictionary<string, object>
            {
                { "n", "SOS" },
                { "tp", "aud" },
                { "d", Convert.ToBase64String(pcm) }
            };
            var ser = new JavaScriptSerializer();
            WriteRawLineSync(ser.Serialize(pkt));
        }

        private void UpdateCallUi()
        {
            if (_callState == 0)
            {
                _callBanner.Visibility = Visibility.Collapsed;
                _btnCallToggle.Content = "Gọi BT";
                _btnCallToggle.Background = HexBrush("#0F766E");
            }
            else if (_callState == 1)
            {
                _callBanner.Visibility = Visibility.Visible;
                _callBannerText.Text = "Đang gọi tới " + _callPeerName + "...";
                _btnCallAccept.Visibility = Visibility.Collapsed;
                _btnCallToggle.Content = "Hủy gọi";
                _btnCallToggle.Background = HexBrush("#DC2626");
            }
            else if (_callState == 2)
            {
                _callBanner.Visibility = Visibility.Visible;
                _callBannerText.Text = _callPeerName + " đang gọi Bluetooth!";
                _btnCallAccept.Visibility = Visibility.Visible;
                _btnCallToggle.Content = "Kết thúc";
                _btnCallToggle.Background = HexBrush("#DC2626");
            }
            else
            {
                _callBanner.Visibility = Visibility.Visible;
                _callBannerText.Text = "Đang đàm thoại Bluetooth với " + _callPeerName;
                _btnCallAccept.Visibility = Visibility.Collapsed;
                _btnCallToggle.Content = "Kết thúc";
                _btnCallToggle.Background = HexBrush("#DC2626");
            }
        }

        private void PickAndSendPhoto()
        {
            if (!_peerConnected) return;
            var dlg = new OpenFileDialog
            {
                Title = "Chọn ảnh gửi qua Bluetooth",
                Filter = "Ảnh (*.jpg;*.jpeg;*.png;*.bmp)|*.jpg;*.jpeg;*.png;*.bmp"
            };
            if (dlg.ShowDialog() != true) return;
            string filePath = dlg.FileName;
            _btnPhoto.IsEnabled = false;
            _btnPhoto.Content = "Đang gửi...";

            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    byte[] jpgBytes;
                    using (var src = System.Drawing.Image.FromFile(filePath))
                    {
                        int maxDim = 960;
                        int w = src.Width;
                        int h = src.Height;
                        if (w > maxDim || h > maxDim)
                        {
                            double scale = Math.Min((double)maxDim / w, (double)maxDim / h);
                            w = Math.Max(1, (int)(w * scale));
                            h = Math.Max(1, (int)(h * scale));
                        }
                        using (var bmp = new Bitmap(w, h))
                        using (var g = Graphics.FromImage(bmp))
                        {
                            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                            g.DrawImage(src, 0, 0, w, h);
                            using (var ms = new MemoryStream())
                            {
                                ImageCodecInfo jpgEnc = null;
                                foreach (var c in ImageCodecInfo.GetImageEncoders())
                                    if (c.MimeType == "image/jpeg") { jpgEnc = c; break; }
                                var ep = new EncoderParameters(1);
                                ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 62L);
                                if (jpgEnc != null) bmp.Save(ms, jpgEnc, ep);
                                else bmp.Save(ms, ImageFormat.Jpeg);
                                jpgBytes = ms.ToArray();
                            }
                        }
                    }

                    const int chunkSize = 2048;
                    int total = (jpgBytes.Length + chunkSize - 1) / chunkSize;
                    string imgId = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds().ToString();
                    var ser = new JavaScriptSerializer();
                    for (int i = 0; i < total; i++)
                    {
                        int len = Math.Min(chunkSize, jpgBytes.Length - i * chunkSize);
                        byte[] slice = new byte[len];
                        System.Buffer.BlockCopy(jpgBytes, i * chunkSize, slice, 0, len);
                        var pkt = new Dictionary<string, object>
                        {
                            { "n", "SOS" },
                            { "tp", "img" },
                            { "id", imgId },
                            { "idx", i },
                            { "tot", total },
                            { "d", Convert.ToBase64String(slice) }
                        };
                        WriteRawLineSync(ser.Serialize(pkt));
                        Thread.Sleep(18);
                    }

                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _btnPhoto.IsEnabled = _peerConnected;
                        _btnPhoto.Content = "Gửi ảnh";
                        AddBubble("Tôi (PC)", "Đã gửi ảnh (" + (jpgBytes.Length / 1024) + " KB)", true, false, null, null, jpgBytes);
                    }));
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _btnPhoto.IsEnabled = _peerConnected;
                        _btnPhoto.Content = "Gửi ảnh";
                        AddSystemMessage("Lỗi gửi ảnh: " + ex.Message);
                    }));
                }
            });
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
                string sender = data.ContainsKey("n") ? Convert.ToString(data["n"]) : "Đồng đội";
                int? liveRssi = data.ContainsKey("r") && data["r"] != null ? (int?)Convert.ToInt32(data["r"]) : null;
                double? liveLat = data.ContainsKey("la") ? TryParseDouble(Convert.ToString(data["la"])) : null;
                double? liveLng = data.ContainsKey("ln") ? TryParseDouble(Convert.ToString(data["ln"])) : null;
                if (liveRssi.HasValue || (liveLat.HasValue && liveLng.HasValue))
                {
                    lock (_sockLock)
                    {
                        foreach (var p in _peers)
                        {
                            if (string.Equals(p.Name, sender, StringComparison.OrdinalIgnoreCase) || _peers.Count == 1)
                            {
                                if (liveRssi.HasValue) p.LastRssi = liveRssi;
                                if (liveLat.HasValue && liveLng.HasValue) { p.LastLat = liveLat; p.LastLng = liveLng; }
                                p.LastTrafficMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                            }
                        }
                    }
                    RefreshMeterUi();
                }

                if (data.ContainsKey("p") && Convert.ToInt32(data["p"]) == 1) return;

                string tp = data.ContainsKey("tp") ? Convert.ToString(data["tp"]) : "";

                if (tp == "call_req")
                {
                    _callPeerName = sender;
                    _callState = 2;
                    UpdateCallUi();
                    if (_chkSound.IsChecked == true) try { SystemSounds.Exclamation.Play(); } catch { }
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
                    for (int i = 0; i < tot; i++) if (slots[i] == null) return;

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
                    if (_chkSound.IsChecked == true) try { SystemSounds.Asterisk.Play(); } catch { }
                    AddBubble(sender, "Đã gửi ảnh (" + (imgBytes.Length / 1024) + " KB)", false, false, iLat, iLng, imgBytes);
                    return;
                }

                bool isSos = data.ContainsKey("s") && Convert.ToInt32(data["s"]) == 1;
                string sosCode = data.ContainsKey("c") ? Convert.ToString(data["c"]) : "";
                string ox = data.ContainsKey("ox") ? Convert.ToString(data["ox"]) : null;
                string oy = data.ContainsKey("oy") ? Convert.ToString(data["oy"]) : null;
                string msg = data.ContainsKey("m") ? Convert.ToString(data["m"]) : "";
                string lat = data.ContainsKey("la") ? Convert.ToString(data["la"]) : null;
                string lng = data.ContainsKey("ln") ? Convert.ToString(data["ln"]) : null;
                int? pktRssi = data.ContainsKey("r") && data["r"] != null ? (int?)Convert.ToInt32(data["r"]) : null;

                double? pLat = TryParseDouble(lat) ?? TryParseDouble(ox);
                double? pLng = TryParseDouble(lng) ?? TryParseDouble(oy);
                lock (_sockLock)
                {
                    foreach (var p in _peers)
                    {
                        if (string.Equals(p.Name, sender, StringComparison.OrdinalIgnoreCase) || _peers.Count == 1)
                        {
                            if (pLat.HasValue && pLng.HasValue)
                            {
                                p.LastLat = pLat;
                                p.LastLng = pLng;
                            }
                            if (pktRssi.HasValue) p.LastRssi = pktRssi;
                            p.LastTrafficMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                        }
                    }
                }

                if (!string.IsNullOrEmpty(sosCode))
                {
                    double? oLat = TryParseDouble(ox) ?? TryParseDouble(lat);
                    double? oLng = TryParseDouble(oy) ?? TryParseDouble(lng);
                    double? cLat = TryParseDouble(lat);
                    double? cLng = TryParseDouble(lng);
                    UpsertBeacon(new SosBeaconItem
                    {
                        SosCode = sosCode,
                        SenderName = sender,
                        Source = "BT Offline",
                        OriginLat = oLat,
                        OriginLng = oLng,
                        CurrentLat = cLat,
                        CurrentLng = cLng,
                        Status = isSos ? "active" : "safe",
                        UpdatedAt = DateTime.Now
                    });
                }

                if (_chkSound.IsChecked == true)
                {
                    try { if (isSos) SystemSounds.Hand.Play(); else SystemSounds.Asterisk.Play(); } catch { }
                }
                if (isSos && string.IsNullOrEmpty(msg)) msg = "TÍN HIỆU SOS KHẨN CẤP!";
                if (!string.Equals(sender, "SOS", StringComparison.OrdinalIgnoreCase) &&
                    !string.Equals(sender, Environment.MachineName, StringComparison.OrdinalIgnoreCase))
                {
                    ShowIncomingAlertBanner(sender + ": " + msg, isSos);
                }
                AddBubble(sender, msg, false, isSos, lat ?? ox, lng ?? oy, null);
            }
            catch
            {
                AddBubble("Điện thoại", raw, false, false, null, null, null);
            }
        }

        private static double? TryParseDouble(string s)
        {
            if (string.IsNullOrWhiteSpace(s)) return null;
            double v;
            if (double.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out v)) return v;
            return null;
        }

        private void FetchServerBeaconsAsync(bool silent)
        {
            if (!silent) AddSystemMessage("Đang đồng bộ Điểm SOS (X gốc & Y mới nhất) từ Server...");
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                    using (var wc = new WebClient { Encoding = Encoding.UTF8 })
                    {
                        string json = wc.DownloadString("https://ai-nhan-dien-ptk.onrender.com/api/sos-beacons");
                        var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
                        var root = ser.Deserialize<Dictionary<string, object>>(json);
                        var list = root != null && root.ContainsKey("beacons") ? root["beacons"] as System.Collections.ArrayList : null;
                        Dispatcher.BeginInvoke(new Action(delegate
                        {
                            if (list == null) return;
                            foreach (var obj in list)
                            {
                                var b = obj as Dictionary<string, object>;
                                if (b == null) continue;
                                UpsertBeacon(new SosBeaconItem
                                {
                                    SosCode = b.ContainsKey("sosCode") ? Convert.ToString(b["sosCode"]) : "SOS",
                                    SenderName = b.ContainsKey("senderName") ? Convert.ToString(b["senderName"]) : "Đồng đội",
                                    Source = "Server",
                                    Status = b.ContainsKey("status") ? Convert.ToString(b["status"]) : "active",
                                    OriginLat = b.ContainsKey("originLat") && b["originLat"] != null ? (double?)Convert.ToDouble(b["originLat"], CultureInfo.InvariantCulture) : null,
                                    OriginLng = b.ContainsKey("originLng") && b["originLng"] != null ? (double?)Convert.ToDouble(b["originLng"], CultureInfo.InvariantCulture) : null,
                                    CurrentLat = b.ContainsKey("currentLat") && b["currentLat"] != null ? (double?)Convert.ToDouble(b["currentLat"], CultureInfo.InvariantCulture) : null,
                                    CurrentLng = b.ContainsKey("currentLng") && b["currentLng"] != null ? (double?)Convert.ToDouble(b["currentLng"], CultureInfo.InvariantCulture) : null,
                                    UpdatedAt = DateTime.Now
                                });
                            }
                        }));
                    }
                }
                catch { }
            });
        }

        private void PostBeaconToServerAsync(SosBeaconItem b)
        {
            if (b == null) return;
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                    using (var wc = new WebClient { Encoding = Encoding.UTF8 })
                    {
                        wc.Headers[HttpRequestHeader.ContentType] = "application/json";
                        var payload = new Dictionary<string, object>
                        {
                            { "sosCode", b.SosCode },
                            { "senderName", Environment.MachineName },
                            { "originLat", b.OriginLat },
                            { "originLng", b.OriginLng },
                            { "currentLat", b.CurrentLat },
                            { "currentLng", b.CurrentLng },
                            { "status", b.Status ?? "active" }
                        };
                        var ser = new JavaScriptSerializer();
                        wc.UploadString("https://ai-nhan-dien-ptk.onrender.com/api/sos-beacons", "POST", ser.Serialize(payload));
                    }
                }
                catch { }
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
                Margin = new Thickness(0, 5, 0, 5)
            };
            _chatStack.Children.Add(tb);
            _chatScroll.ScrollToEnd();
        }

        private void AddBubble(string sender, string text, bool isMine, bool isSos, string lat, string lng, byte[] imgBytes)
        {
            var card = new Border
            {
                Background = HexBrush(isSos ? "#7F1D1D" : (isMine ? "#0369A1" : "#1E293B")),
                BorderBrush = HexBrush(isSos ? "#EF4444" : (isMine ? "#38BDF8" : "#334155")),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(11, 8, 11, 8),
                Margin = new Thickness(isMine ? 60 : 0, 4, isMine ? 0 : 60, 4),
                HorizontalAlignment = isMine ? HorizontalAlignment.Right : HorizontalAlignment.Left,
                MaxWidth = 420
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
                        MaxHeight = 180,
                        Stretch = Stretch.Uniform,
                        Margin = new Thickness(0, 4, 0, 6),
                        Cursor = Cursors.Hand
                    };
                    imgCtrl.MouseLeftButtonUp += delegate
                    {
                        new Window
                        {
                            Title = "Xem ảnh Bluetooth",
                            Width = 720,
                            Height = 560,
                            Background = Brushes.Black,
                            WindowStartupLocation = WindowStartupLocation.CenterOwner,
                            Owner = this,
                            Content = new Image { Source = bmp, Stretch = Stretch.Uniform }
                        }.ShowDialog();
                    };
                    col.Children.Add(imgCtrl);
                }
                catch { }
            }

            col.Children.Add(new TextBlock
            {
                Text = text,
                Foreground = Brushes.White,
                FontSize = 13,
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
