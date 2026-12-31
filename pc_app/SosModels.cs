using System;
using System.Globalization;

namespace AiOmniSosPc
{
    public class BtDeviceItem
    {
        public string Id { get; set; }
        public string Name { get; set; }
        public string Address { get; set; }
        public bool Paired { get; set; }
        public bool Connected { get; set; }
        public bool IsSosApp { get; set; }
        public bool IsPcStation { get; set; }
        public int Rssi { get; set; }
        public double? DistanceMeters { get; set; }
        public long LastSeenMs { get; set; }

        public string DisplayLabel
        {
            get
            {
                string rssiPart = Rssi < 0
                    ? (" (" + Rssi + " dBm" + (DistanceMeters.HasValue ? (" • ~" + DistanceMeters.Value.ToString("0.1", CultureInfo.InvariantCulture) + " m") : "") + ")")
                    : "";
                return Name + rssiPart;
            }
        }
    }

    public class SosBeaconItem
    {
        public string SosCode { get; set; }
        public string SenderName { get; set; }
        public string Source { get; set; }
        public double? OriginLat { get; set; }
        public double? OriginLng { get; set; }
        public double? CurrentLat { get; set; }
        public double? CurrentLng { get; set; }
        public string Status { get; set; }
        public int? LastRssi { get; set; }
        public double? DistanceMeters { get; set; }
        public DateTime UpdatedAt { get; set; }
    }

    public static class SosDistanceHelper
    {
        public static double EstimateMeters(int rssi)
        {
            if (rssi >= -28) return 0.3;
            double exp = (-59.0 - rssi) / (10.0 * 2.4);
            double meters = Math.Pow(10.0, exp);
            if (meters < 0.2) meters = 0.2;
            if (meters > 150.0) meters = 150.0;
            return Math.Round(meters, 1);
        }

        public static int SignalPercent(int rssi)
        {
            int pct = (int)Math.Round(((rssi + 100.0) / 70.0) * 100.0);
            if (pct < 0) pct = 0;
            if (pct > 100) pct = 100;
            return pct;
        }

        public static string SignalLabel(int rssi)
        {
            if (rssi >= -55) return "Tín hiệu rất mạnh";
            if (rssi >= -70) return "Tín hiệu mạnh";
            if (rssi >= -83) return "Tín hiệu trung bình";
            return "Yếu / Sắp mất sóng";
        }
    }
}
