using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Media;
using System.Runtime.InteropServices;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Rfcomm;
using Windows.Devices.Enumeration;
using Windows.Foundation;
using Windows.Networking.Sockets;
using Windows.Storage.Streams;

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

    public class MainWindow : Window
    {
        [DllImport("BluetoothApis.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool BluetoothEnableDiscovery(IntPtr hRadio, [MarshalAs(UnmanagedType.Bool)] bool fEnabled);

        private static readonly Guid RfcommUuid = new Guid("8f4f2a10-6b9e-4c45-9c12-7a8b9c0d1e2f");

        private RfcommServiceProvider _provider;
        private StreamSocketListener _listener;
        private StreamSocket _peerSocket;
        private DataWriter _peerWriter;
        private readonly object _sockLock = new object();
        private volatile bool _peerConnected = false;
        private volatile bool _closing = false;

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

        private ScrollViewer _chatScroll;
        private StackPanel _chatStack;
        private TextBox _inputBox;
        private Button _btnSend;
        private Button _btnSos;

        private readonly List<BtDeviceItem> _devices = new List<BtDeviceItem>();
        private string _lastLat = null;
        private string _lastLng = null;

        public MainWindow()
        {
            Title = "AI Omni SOS • Bluetooth Rescue PC";
            Width = 980;
            Height = 650;
            MinWidth = 780;
            MinHeight = 520;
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
                Text = "AI Omni • Trạm Cứu Hộ & Chat Bluetooth PC",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 15
            });
            _pcNameText = new TextBlock
            {
                Text = "Tên máy PC: " + Environment.MachineName + " • Đang bật RFCOMM...",
                Foreground = HexBrush("#94A3B8"),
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
            gpsCard.Child = gpsStack;
            bottomSide.Children.Add(gpsCard);

            sideGrid.Children.Add(bottomSide);
            sidebar.Child = sideGrid;
            body.Children.Add(sidebar);

            var chatGrid = new Grid { Margin = new Thickness(16, 12, 16, 14) };
            Grid.SetColumn(chatGrid, 1);
            chatGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            chatGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            var chatBoxBorder = new Border
            {
                Background = HexBrush("#0E1525"),
                BorderBrush = HexBrush("#1E293B"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(12)
            };
            _chatScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            _chatStack = new StackPanel();
            _chatScroll.Content = _chatStack;
            chatBoxBorder.Child = _chatScroll;
            chatGrid.Children.Add(chatBoxBorder);

            var composerGrid = new Grid { Margin = new Thickness(0, 12, 0, 0) };
            Grid.SetRow(composerGrid, 1);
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
                        AttachPeerSocket(args.Socket, "Điện thoại");
                        SendBtJson("May tinh PC da san sang!", false, false);
                    };
                    AwaitAction(_listener.BindServiceNameAsync(_provider.ServiceId.AsString(), SocketProtectionLevel.PlainSocket));
                    _provider.StartAdvertising(_listener, true);

                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _pcNameText.Text = "Tên máy PC: " + Environment.MachineName + (hasBle ? " • BLE + Classic RFCOMM" : " • Classic RFCOMM (Cả 2 chiều)");
                        AddSystemMessage("Sẵn sàng! Bạn có thể bấm 'Kết nối' từ ĐIỆN THOẠI vào " + Environment.MachineName + ", HOẶC bấm 'Quét thiết bị Bluetooth' ở đây rồi nối tới điện thoại.");
                    }));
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

        private void AttachPeerSocket(StreamSocket socket, string label)
        {
            DisconnectPeer(null);
            lock (_sockLock)
            {
                _peerSocket = socket;
                _peerWriter = new DataWriter(socket.OutputStream);
                _peerWriter.UnicodeEncoding = Windows.Storage.Streams.UnicodeEncoding.Utf8;
                _peerConnected = true;
            }

            Dispatcher.BeginInvoke(new Action(delegate
            {
                _btnConnect.IsEnabled = true;
                _btnConnect.Content = "Kết nối máy đã chọn";
                _btnDisconnect.IsEnabled = true;
                _statusBadge.Background = HexBrush("#064E3B");
                _statusBadge.BorderBrush = HexBrush("#10B981");
                _statusBadgeText.Text = "Đã nối: " + label;
                _statusBadgeText.Foreground = HexBrush("#6EE7B7");
                AddSystemMessage("Đã kết nối 2 chiều với " + label + "!");
            }));

            ThreadPool.QueueUserWorkItem(delegate
            {
                string pending = "";
                try
                {
                    var input = socket.InputStream;
                    while (!_closing && _peerConnected)
                    {
                        var buf = new Windows.Storage.Streams.Buffer(1024);
                        var res = AwaitReadOp(input.ReadAsync(buf, 1024, InputStreamOptions.Partial));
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
                                string captured = line;
                                Dispatcher.BeginInvoke(new Action(delegate { HandleIncomingBtJson(captured); }));
                            }
                        }
                    }
                }
                catch { }
                finally
                {
                    if (!_closing && _peerConnected)
                    {
                        DisconnectPeer("Thiết bị bên kia đã ngắt kết nối.");
                    }
                }
            });
        }

        private void DisconnectPeer(string reason)
        {
            bool wasConnected;
            lock (_sockLock)
            {
                wasConnected = _peerConnected || _peerSocket != null;
                _peerConnected = false;
                try { if (_peerWriter != null) { _peerWriter.DetachStream(); _peerWriter.Dispose(); } } catch { }
                try { if (_peerSocket != null) _peerSocket.Dispose(); } catch { }
                _peerWriter = null;
                _peerSocket = null;
            }
            if (wasConnected && !_closing)
            {
                Dispatcher.BeginInvoke(new Action(delegate
                {
                    _btnConnect.IsEnabled = true;
                    _btnConnect.Content = "Kết nối máy đã chọn";
                    _btnDisconnect.IsEnabled = false;
                    _statusBadge.Background = HexBrush("#1E293B");
                    _statusBadge.BorderBrush = HexBrush("#38BDF8");
                    _statusBadgeText.Text = "Chờ kết nối Bluetooth";
                    _statusBadgeText.Foreground = HexBrush("#7DD3FC");
                    if (!string.IsNullOrEmpty(reason)) AddSystemMessage(reason);
                }));
            }
        }

        private void ShutdownBluetooth()
        {
            _closing = true;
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
                    AttachPeerSocket(sock, peerName);
                    SendBtJson("May tinh PC da ket noi voi ban!", false, false);
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate
                    {
                        _btnConnect.IsEnabled = true;
                        _btnConnect.Content = "Kết nối máy đã chọn";
                        AddSystemMessage("Không kết nối được: " + ex.Message);
                    }));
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
            SendBtJson(text, isSos, true);
        }

        private void SendBtJson(string text, bool isSos, bool showBubble)
        {
            if (!_peerConnected || _peerWriter == null)
            {
                if (showBubble) AddSystemMessage("Chưa kết nối với điện thoại! Hãy chọn điện thoại bấm 'Kết nối', hoặc bấm 'Kết nối' từ điện thoại vào " + Environment.MachineName + ".");
                return;
            }
            var ser = new JavaScriptSerializer();
            var payload = new Dictionary<string, object>
            {
                { "n", "May tinh PC" },
                { "s", isSos ? 1 : 0 },
                { "m", text },
                { "t", (long)(DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalSeconds }
            };
            string json = ser.Serialize(payload) + "\n";

            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    lock (_sockLock)
                    {
                        if (_peerWriter == null) throw new Exception("Chưa kết nối");
                        _peerWriter.WriteString(json);
                        AwaitStoreOp(_peerWriter.StoreAsync());
                    }
                    if (showBubble)
                    {
                        Dispatcher.BeginInvoke(new Action(delegate { AddBubble("Tôi (PC)", text, true, isSos, null, null); }));
                    }
                }
                catch (Exception ex)
                {
                    Dispatcher.BeginInvoke(new Action(delegate { AddSystemMessage("Lỗi gửi tin: " + ex.Message); }));
                    DisconnectPeer("Mất kết nối khi gửi tin.");
                }
            });
        }

        private void HandleIncomingBtJson(string raw)
        {
            try
            {
                var ser = new JavaScriptSerializer();
                var data = ser.Deserialize<Dictionary<string, object>>(raw);
                if (data == null)
                {
                    AddBubble("Điện thoại", raw, false, false, null, null);
                    return;
                }
                if (data.ContainsKey("p") && Convert.ToInt32(data["p"]) == 1) return;

                string sender = data.ContainsKey("n") ? Convert.ToString(data["n"]) : "Đồng đội";
                bool isSos = data.ContainsKey("s") && Convert.ToInt32(data["s"]) == 1;
                string msg = data.ContainsKey("m") ? Convert.ToString(data["m"]) : "";
                string lat = data.ContainsKey("la") ? Convert.ToString(data["la"]) : null;
                string lng = data.ContainsKey("ln") ? Convert.ToString(data["ln"]) : null;

                if (!string.IsNullOrEmpty(lat) && !string.IsNullOrEmpty(lng))
                {
                    _lastLat = lat;
                    _lastLng = lng;
                    _gpsTitleText.Text = "GPS từ " + sender;
                    _gpsCoordsText.Text = lat + ", " + lng + "\nCập nhật lúc " + DateTime.Now.ToString("HH:mm:ss");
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
                AddBubble(sender, msg, false, isSos, lat, lng);
            }
            catch
            {
                AddBubble("Điện thoại", raw, false, false, null, null);
            }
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

        private void AddBubble(string sender, string text, bool isMine, bool isSos, string lat, string lng)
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
