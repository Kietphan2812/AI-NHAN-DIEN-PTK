using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace AiOmniSosPc
{
    public class PcRadarTarget
    {
        public string Name;
        public double? DistanceMeters;
        public bool Connected;
        public double Alpha;
    }

    public class SosRadarControl : Border
    {
        private readonly Canvas _canvas;
        private readonly TextBlock _countBadge;
        private readonly WrapPanel _chipsPanel;
        private readonly DispatcherTimer _animTimer;
        private double _pulsePhase = 0.0;
        private List<PcRadarTarget> _targets = new List<PcRadarTarget>();

        public SosRadarControl()
        {
            Background = HexBrush("#0A1624");
            BorderBrush = HexBrush("#10B981");
            BorderThickness = new Thickness(1);
            CornerRadius = new CornerRadius(14);
            Padding = new Thickness(12);
            Margin = new Thickness(0, 0, 0, 10);

            var root = new StackPanel();
            var hdr = new Grid { Margin = new Thickness(0, 0, 0, 6) };
            hdr.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            hdr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            hdr.Children.Add(new TextBlock
            {
                Text = "Radar & La bàn SOS (Quét liên tục)",
                Foreground = Brushes.White,
                FontWeight = FontWeights.Bold,
                FontSize = 13,
                VerticalAlignment = VerticalAlignment.Center
            });

            var badgeBorder = new Border
            {
                Background = HexBrush("#064E3B"),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(8, 3, 8, 3)
            };
            _countBadge = new TextBlock
            {
                Text = "0 máy",
                Foreground = HexBrush("#6EE7B7"),
                FontWeight = FontWeights.Bold,
                FontSize = 11
            };
            badgeBorder.Child = _countBadge;
            Grid.SetColumn(badgeBorder, 1);
            hdr.Children.Add(badgeBorder);
            root.Children.Add(hdr);

            _canvas = new Canvas
            {
                Width = 216,
                Height = 216,
                HorizontalAlignment = HorizontalAlignment.Center,
                ClipToBounds = true
            };
            root.Children.Add(_canvas);

            _chipsPanel = new WrapPanel { Margin = new Thickness(0, 6, 0, 0) };
            root.Children.Add(_chipsPanel);

            Child = root;

            _animTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(45) };
            _animTimer.Tick += delegate
            {
                _pulsePhase = (_pulsePhase + 0.018) % 1.0;
                Redraw();
            };
            _animTimer.Start();
        }

        public void Stop()
        {
            _animTimer.Stop();
        }

        public void SetTargets(List<PcRadarTarget> targets)
        {
            _targets = targets ?? new List<PcRadarTarget>();
            _countBadge.Text = _targets.Count + " máy";
            _countBadge.Foreground = HexBrush(_targets.Count > 0 ? "#FCA5A5" : "#6EE7B7");

            _chipsPanel.Children.Clear();
            foreach (var t in _targets)
            {
                string dist = t.DistanceMeters.HasValue
                    ? (" • ~" + t.DistanceMeters.Value.ToString("0.1", CultureInfo.InvariantCulture) + " m")
                    : "";
                var chip = new Border
                {
                    Background = HexBrush("#3B1118"),
                    BorderBrush = HexBrush(t.Connected ? "#10B981" : "#EF4444"),
                    BorderThickness = new Thickness(1),
                    CornerRadius = new CornerRadius(12),
                    Padding = new Thickness(8, 3, 8, 3),
                    Margin = new Thickness(0, 0, 6, 4),
                    Opacity = t.Alpha
                };
                var sp = new StackPanel { Orientation = Orientation.Horizontal };
                sp.Children.Add(new Ellipse
                {
                    Width = 7,
                    Height = 7,
                    Fill = HexBrush("#EF4444"),
                    VerticalAlignment = VerticalAlignment.Center,
                    Margin = new Thickness(0, 0, 5, 0)
                });
                sp.Children.Add(new TextBlock
                {
                    Text = t.Name + dist + (t.Connected ? " (Đã nối)" : ""),
                    Foreground = Brushes.White,
                    FontSize = 11,
                    FontWeight = FontWeights.Bold
                });
                chip.Child = sp;
                _chipsPanel.Children.Add(chip);
            }
            Redraw();
        }

        private void Redraw()
        {
            _canvas.Children.Clear();
            double cx = _canvas.Width / 2.0;
            double cy = _canvas.Height / 2.0;
            double outerR = 104.0;
            double radarR = 86.0;

            // Outer compass ring
            var bezel = new Ellipse
            {
                Width = outerR * 2,
                Height = outerR * 2,
                Fill = HexBrush("#07111E"),
                Stroke = HexBrush("#1E3A5F"),
                StrokeThickness = 1.5
            };
            Canvas.SetLeft(bezel, cx - outerR);
            Canvas.SetTop(bezel, cy - outerR);
            _canvas.Children.Add(bezel);

            // Compass labels B, Đ, N, T + diagonals
            var dirs = new[]
            {
                new { Deg = 0.0, Txt = "B", Color = "#EF4444", Size = 11.0 },
                new { Deg = 45.0, Txt = "ĐB", Color = "#94A3B8", Size = 8.5 },
                new { Deg = 90.0, Txt = "Đ", Color = "#7DD3FC", Size = 10.5 },
                new { Deg = 135.0, Txt = "ĐN", Color = "#94A3B8", Size = 8.5 },
                new { Deg = 180.0, Txt = "N", Color = "#E2E8F0", Size = 10.5 },
                new { Deg = 225.0, Txt = "TN", Color = "#94A3B8", Size = 8.5 },
                new { Deg = 270.0, Txt = "T", Color = "#7DD3FC", Size = 10.5 },
                new { Deg = 315.0, Txt = "TB", Color = "#94A3B8", Size = 8.5 },
            };
            foreach (var d in dirs)
            {
                double rad = (d.Deg - 90.0) * Math.PI / 180.0;
                double lr = outerR - 10.0;
                var tb = new TextBlock
                {
                    Text = d.Txt,
                    Foreground = HexBrush(d.Color),
                    FontWeight = FontWeights.Bold,
                    FontSize = d.Size
                };
                Canvas.SetLeft(tb, cx + Math.Cos(rad) * lr - 5);
                Canvas.SetTop(tb, cy + Math.Sin(rad) * lr - 7);
                _canvas.Children.Add(tb);
            }

            // Inner radar circle + crosshairs
            var innerCircle = new Ellipse
            {
                Width = radarR * 2,
                Height = radarR * 2,
                Stroke = HexBrush("#134E4A"),
                StrokeThickness = 1
            };
            Canvas.SetLeft(innerCircle, cx - radarR);
            Canvas.SetTop(innerCircle, cy - radarR);
            _canvas.Children.Add(innerCircle);

            _canvas.Children.Add(new Line { X1 = cx - radarR, Y1 = cy, X2 = cx + radarR, Y2 = cy, Stroke = HexBrush("#134E4A"), StrokeThickness = 1 });
            _canvas.Children.Add(new Line { X1 = cx, Y1 = cy - radarR, X2 = cx, Y2 = cy + radarR, Stroke = HexBrush("#134E4A"), StrokeThickness = 1 });

            // 4 continuous expanding pulse rings from center -> outer edge
            for (int i = 0; i < 4; i++)
            {
                double p = (_pulsePhase + i * 0.25) % 1.0;
                double r = radarR * p;
                byte a = (byte)(145 * Math.Max(0.0, 1.0 - p));
                var ring = new Ellipse
                {
                    Width = r * 2,
                    Height = r * 2,
                    Stroke = new SolidColorBrush(System.Windows.Media.Color.FromArgb(a, 52, 211, 153)),
                    StrokeThickness = 1.8
                };
                Canvas.SetLeft(ring, cx - r);
                Canvas.SetTop(ring, cy - r);
                _canvas.Children.Add(ring);
            }

            // Center green dot ("PC")
            var centerDot = new Ellipse { Width = 10, Height = 10, Fill = HexBrush("#34D399") };
            Canvas.SetLeft(centerDot, cx - 5);
            Canvas.SetTop(centerDot, cy - 5);
            _canvas.Children.Add(centerDot);

            // Blinking & moving red dots for peers
            double blink = 0.55 + 0.45 * Math.Sin(_pulsePhase * 4.0 * Math.PI);
            for (int i = 0; i < _targets.Count; i++)
            {
                var t = _targets[i];
                int seed = Math.Abs(t.Name.GetHashCode());
                double angle = ((seed % 360) + i * 53) * Math.PI / 180.0;
                double dist = t.DistanceMeters ?? 6.0;
                double norm = Math.Max(0.18, Math.Min(0.86, dist / 45.0));
                double px = cx + Math.Cos(angle) * radarR * norm;
                double py = cy + Math.Sin(angle) * radarR * norm;

                byte dotA = (byte)(255 * Math.Max(0.18, Math.Min(1.0, t.Alpha * blink)));
                double glowR = 10.0 + 3.0 * blink;
                var glow = new Ellipse
                {
                    Width = glowR * 2,
                    Height = glowR * 2,
                    Fill = new SolidColorBrush(System.Windows.Media.Color.FromArgb((byte)(dotA * 0.35), 239, 68, 68))
                };
                Canvas.SetLeft(glow, px - glowR);
                Canvas.SetTop(glow, py - glowR);
                _canvas.Children.Add(glow);

                var dot = new Ellipse
                {
                    Width = 11,
                    Height = 11,
                    Fill = new SolidColorBrush(System.Windows.Media.Color.FromArgb(dotA, 239, 68, 68))
                };
                Canvas.SetLeft(dot, px - 5.5);
                Canvas.SetTop(dot, py - 5.5);
                _canvas.Children.Add(dot);

                string distTag = t.DistanceMeters.HasValue
                    ? (" (~" + t.DistanceMeters.Value.ToString("0.1", CultureInfo.InvariantCulture) + " m)")
                    : "";
                var lbl = new TextBlock
                {
                    Text = t.Name + distTag,
                    Foreground = HexBrush("#FECACA"),
                    FontSize = 9.5,
                    FontWeight = FontWeights.Bold
                };
                Canvas.SetLeft(lbl, Math.Max(4, Math.Min(_canvas.Width - 85, px - 28)));
                Canvas.SetTop(lbl, Math.Min(_canvas.Height - 16, py + 9));
                _canvas.Children.Add(lbl);
            }
        }

        private static SolidColorBrush HexBrush(string hex)
        {
            return (SolidColorBrush)(new BrushConverter().ConvertFrom(hex));
        }
    }
}
