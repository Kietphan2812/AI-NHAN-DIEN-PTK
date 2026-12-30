using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Media;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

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

        private readonly string _workerPath;
        private TcpListener _ipcListener;
        private TcpClient _ipcClient;
        private StreamWriter _ipcWriter;
        private Process _workerProc;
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
        private string _connectedPeerName = null;
        private string _lastLat = null;
        private string _lastLng = null;

        public MainWindow()
        {
            _workerPath = System.IO.Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "ble_worker.ps1");
            Title = "AI Omni SOS • Bluetooth Rescue PC";
            Width = 980;
            Height = 650;
            MinWidth = 780;
            MinHeight = 520;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = HexBrush("#090E17");

            BuildUi();
            Loaded += delegate { StartBackend(); };
            Closed += delegate { ShutdownBackend(); };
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

            // Top Header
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
                Text = "Tên máy PC: " + Environment.MachineName + " • Đang khởi tạo...",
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

            // Body Split
            var body = new Grid();
            Grid.SetRow(body, 1);
            body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(290) });
            body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            // Left Sidebar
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
            _btnDisconnect.Click += delegate { SendWorker("DISCONNECT"); };
            Grid.SetColumn(_btnDisconnect, 2);
            connRow.Children.Add(_btnDisconnect);
            bottomSide.Children.Add(connRow);

            // GPS Peer Card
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

            // Right Chat Area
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
            _chatScroll = new ScrollViewer
            {
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto
            };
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

            AddSystemMessage("Sẵn sàng! Bấm 'Quét thiết bị Bluetooth', chọn điện thoại (VD: AIPHOME50) rồi bấm 'Kết nối' để chat 2 chiều.");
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

        private void StartBackend()
        {
            try { BluetoothEnableDiscovery(IntPtr.Zero, true); } catch { }
            try
            {
                _ipcListener = new TcpListener(IPAddress.Loopback, 0);
                _ipcListener.Start();
                int port = ((IPEndPoint)_ipcListener.LocalEndpoint).Port;

                var t = new Thread(delegate()
                {
                    try
                    {
                        _ipcClient = _ipcListener.AcceptTcpClient();
                        var ns = _ipcClient.GetStream();
                        var utf8 = new UTF8Encoding(false);
                        _ipcWriter = new StreamWriter(ns, utf8) { AutoFlush = true };
                        var reader = new StreamReader(ns, utf8);
                        while (!_closing)
                        {
                            string line = reader.ReadLine();
                            if (line == null) break;
                            HandleWorkerLine(line);
                        }
                    }
                    catch { }
                });
                t.IsBackground = true;
                t.Start();

                var psi = new ProcessStartInfo
                {
                    FileName = "powershell.exe",
                    Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + _workerPath + "\" -Port " + port,
                    UseShellExecute = false,
                    CreateNoWindow = true
                };
                _workerProc = Process.Start(psi);
            }
            catch (Exception ex)
            {
                AddSystemMessage("Lỗi khởi động dịch vụ Bluetooth: " + ex.Message);
            }
        }

        private void ShutdownBackend()
        {
            _closing = true;
            try { BluetoothEnableDiscovery(IntPtr.Zero, false); } catch { }
            try { SendWorker("QUIT"); } catch { }
            try { if (_ipcClient != null) _ipcClient.Close(); } catch { }
            try { if (_ipcListener != null) _ipcListener.Stop(); } catch { }
            try
            {
                if (_workerProc != null && !_workerProc.HasExited)
                {
                    _workerProc.Kill();
                }
            }
            catch { }
        }

        private void SendWorker(string cmd)
        {
            try
            {
                if (_ipcWriter != null) _ipcWriter.WriteLine(cmd);
            }
            catch { }
        }

        private static string EncodeB64(string text)
        {
            return Convert.ToBase64String(Encoding.UTF8.GetBytes(text ?? ""));
        }

        private static string DecodeB64(string b64)
        {
            if (string.IsNullOrEmpty(b64)) return "";
            return Encoding.UTF8.GetString(Convert.FromBase64String(b64));
        }

        private void TriggerScan()
        {
            _btnScan.IsEnabled = false;
            _btnScan.Content = "Đang quét (~10s)...";
            AddSystemMessage("Đang quét thiết bị Bluetooth xung quanh và đã ghép đôi...");
            SendWorker("SCAN");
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
            SendWorker("CONNECT|" + EncodeB64(dev.Id));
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
            SendWorker("SEND|" + EncodeB64(text) + "|" + (isSos ? "1" : "0"));
        }

        private void HandleWorkerLine(string line)
        {
            string[] parts = line.Split(new char[] { '|' }, 4);
            string kind = parts[0];

            Dispatcher.BeginInvoke(new Action(delegate()
            {
                if (kind == "READY")
                {
                    string name = parts.Length > 1 ? parts[1] : Environment.MachineName;
                    bool hasBle = parts.Length > 2 && parts[2] == "1";
                    _pcNameText.Text = "Tên máy PC: " + name + (hasBle ? " • Bluetooth BLE + Classic" : " • Bluetooth Classic RFCOMM");
                }
                else if (kind == "SCAN_DONE" && parts.Length > 1)
                {
                    _btnScan.IsEnabled = true;
                    _btnScan.Content = "Quét thiết bị Bluetooth";
                    _devices.Clear();
                    _deviceList.Items.Clear();
                    string json = DecodeB64(parts[1]);
                    var ser = new JavaScriptSerializer();
                    var arr = ser.Deserialize<List<Dictionary<string, object>>>(json);
                    if (arr != null)
                    {
                        foreach (var item in arr)
                        {
                            var dev = new BtDeviceItem
                            {
                                Id = Convert.ToString(item["id"]),
                                Name = Convert.ToString(item["name"]),
                                Paired = item.ContainsKey("paired") && Convert.ToBoolean(item["paired"])
                            };
                            _devices.Add(dev);
                            _deviceList.Items.Add(dev.DisplayLabel);
                        }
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
                }
                else if (kind == "CONNECTED" && parts.Length > 1)
                {
                    _connectedPeerName = DecodeB64(parts[1]);
                    _btnConnect.IsEnabled = true;
                    _btnConnect.Content = "Kết nối máy đã chọn";
                    _btnDisconnect.IsEnabled = true;
                    _statusBadge.Background = HexBrush("#064E3B");
                    _statusBadge.BorderBrush = HexBrush("#10B981");
                    _statusBadgeText.Text = "Đã nối: " + _connectedPeerName;
                    _statusBadgeText.Foreground = HexBrush("#6EE7B7");
                    AddSystemMessage("Đã kết nối 2 chiều với " + _connectedPeerName + "!");
                }
                else if (kind == "DISCONNECTED")
                {
                    _connectedPeerName = null;
                    _btnConnect.IsEnabled = true;
                    _btnConnect.Content = "Kết nối máy đã chọn";
                    _btnDisconnect.IsEnabled = false;
                    _statusBadge.Background = HexBrush("#1E293B");
                    _statusBadge.BorderBrush = HexBrush("#38BDF8");
                    _statusBadgeText.Text = "Chưa kết nối";
                    _statusBadgeText.Foreground = HexBrush("#7DD3FC");
                    string reason = parts.Length > 1 ? DecodeB64(parts[1]) : "Đã ngắt kết nối";
                    if (!string.IsNullOrEmpty(reason)) AddSystemMessage(reason);
                }
                else if (kind == "SENT" && parts.Length > 2)
                {
                    string txt = DecodeB64(parts[1]);
                    bool isSos = parts[2] == "1";
                    AddBubble("Tôi (PC)", txt, true, isSos, null, null);
                }
                else if (kind == "MSG" && parts.Length > 1)
                {
                    string raw = DecodeB64(parts[1]);
                    HandleIncomingBtJson(raw);
                }
                else if (kind == "ERR" && parts.Length > 1)
                {
                    _btnConnect.IsEnabled = true;
                    _btnConnect.Content = "Kết nối máy đã chọn";
                    _btnScan.IsEnabled = true;
                    _btnScan.Content = "Quét thiết bị Bluetooth";
                    AddSystemMessage("Thông báo: " + DecodeB64(parts[1]));
                }
            }));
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
                if (data.ContainsKey("p") && Convert.ToInt32(data["p"]) == 1)
                {
                    return; // ignore silent keepalive ping
                }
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
