using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Text;

namespace AiOmniSosPc
{
    public static class SosMapHtml
    {
        public static void Open3DSatelliteMap(SosBeaconItem beacon, double? myLat, double? myLng)
        {
            if (beacon == null) return;
            double targetLat = beacon.OriginLat ?? beacon.CurrentLat ?? myLat ?? 13.05154;
            double targetLng = beacon.OriginLng ?? beacon.CurrentLng ?? myLng ?? 109.26345;

            string ox = beacon.OriginLat.HasValue ? beacon.OriginLat.Value.ToString("0.000000", CultureInfo.InvariantCulture) : "null";
            string oy = beacon.OriginLng.HasValue ? beacon.OriginLng.Value.ToString("0.000000", CultureInfo.InvariantCulture) : "null";
            string cy = beacon.CurrentLat.HasValue ? beacon.CurrentLat.Value.ToString("0.000000", CultureInfo.InvariantCulture) : "null";
            string cz = beacon.CurrentLng.HasValue ? beacon.CurrentLng.Value.ToString("0.000000", CultureInfo.InvariantCulture) : "null";
            string mx = myLat.HasValue ? myLat.Value.ToString("0.000000", CultureInfo.InvariantCulture) : "null";
            string my = myLng.HasValue ? myLng.Value.ToString("0.000000", CultureInfo.InvariantCulture) : "null";

            string html = BuildHtml(
                beacon.SosCode ?? "SOS",
                beacon.SenderName ?? "Đồng đội",
                beacon.Status ?? "active",
                ox, oy, cy, cz, mx, my,
                targetLat.ToString("0.000000", CultureInfo.InvariantCulture),
                targetLng.ToString("0.000000", CultureInfo.InvariantCulture)
            );

            string path = Path.Combine(Path.GetTempPath(), "ai_omni_sos_3d_map.html");
            File.WriteAllText(path, html, Encoding.UTF8);

            string uri = new Uri(path).AbsoluteUri;
            string edge = @"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe";
            if (File.Exists(edge))
            {
                Process.Start(edge, "--app=\"" + uri + "\" --window-size=1080,740");
            }
            else
            {
                Process.Start(uri);
            }
        }

        private static string Esc(string s)
        {
            return (s ?? "").Replace("\\", "\\\\").Replace("'", "\\'");
        }

        private static string BuildHtml(
            string code, string sender, string status,
            string ox, string oy, string cy, string cz, string mx, string my,
            string centerLat, string centerLng)
        {
            return @"<!DOCTYPE html>
<html lang='vi'>
<head>
<meta charset='utf-8'/>
<title>Bản đồ Vệ tinh 3D • " + Esc(code) + @"</title>
<meta name='viewport' content='width=device-width,initial-scale=1'/>
<link href='https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.css' rel='stylesheet'/>
<script src='https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.js'></script>
<style>
  html,body,#map{margin:0;padding:0;width:100%;height:100%;background:#07111e;font-family:Segoe UI,Arial,sans-serif;overflow:hidden;color:#f8fafc;}
  .hud{position:absolute;top:14px;left:14px;z-index:20;background:rgba(9,14,23,0.88);border:1px solid #334155;border-radius:14px;padding:12px 16px;backdrop-filter:blur(10px);min-width:290px;}
  .title{font-size:15px;font-weight:700;color:#fca5a5;margin-bottom:4px;}
  .sub{font-size:12.5px;color:#cbd5e1;line-height:1.45;}
  .ctrl{position:absolute;top:14px;right:14px;z-index:20;display:flex;gap:8px;}
  .btn{background:#0f172a;color:#7dd3fc;border:1px solid #38bdf8;border-radius:10px;padding:8px 12px;font-weight:700;font-size:12.5px;cursor:pointer;}
  .btn:hover{background:#1e293b;}
  .legend{position:absolute;bottom:14px;left:14px;z-index:20;background:rgba(9,14,23,0.86);border:1px solid #1e293b;border-radius:12px;padding:10px 14px;font-size:12px;display:flex;gap:14px;}
  .dot{display:inline-block;width:10px;height:10px;border-radius:50%;margin-right:6px;}
  #offlineRadar{display:none;position:absolute;inset:0;background:radial-gradient(circle at center,#0f2942 0%,#060c14 70%);align-items:center;justify-content:center;flex-direction:column;text-align:center;}
</style>
</head>
<body>
<div id='map'></div>
<div id='offlineRadar'>
  <svg width='320' height='320' viewBox='0 0 320 320'>
    <circle cx='160' cy='160' r='140' fill='none' stroke='#1e3a5f' stroke-width='1.5'/>
    <circle cx='160' cy='160' r='95' fill='none' stroke='#1e3a5f' stroke-width='1.5'/>
    <circle cx='160' cy='160' r='50' fill='none' stroke='#38bdf8' stroke-width='1.5' stroke-dasharray='4 4'/>
    <line x1='160' y1='10' x2='160' y2='310' stroke='#1e3a5f'/>
    <line x1='10' y1='160' x2='310' y2='160' stroke='#1e3a5f'/>
    <circle cx='160' cy='160' r='9' fill='#ef4444'/>
  </svg>
  <div style='font-size:16px;font-weight:700;color:#fca5a5;margin-top:8px'>Chế độ Radar Offline • " + Esc(code) + @"</div>
  <div style='font-size:13px;color:#94a3b8;margin-top:4px'>Điểm X gốc: " + centerLat + ", " + centerLng + @"</div>
</div>
<div class='hud'>
  <div class='title'>" + Esc(code) + " • " + Esc(sender) + " (" + (status == "active" ? "ĐANG CỨU HỘ" : "Đã an toàn") + @")</div>
  <div class='sub'>
    Điểm X gốc: " + (ox == "null" ? "Chưa có" : ox + ", " + oy) + @"<br/>
    Vị trí Y mới nhất: " + (cy == "null" ? "Chưa di chuyển" : cy + ", " + cz) + @"<br/>
    Kéo chuột phải hoặc Ctrl+kéo để xoay & nghiêng địa hình 3D
  </div>
</div>
<div class='ctrl'>
  <button class='btn' onclick='focusX()'>Về Điểm X</button>
  <button class='btn' onclick='toggle3D()'>Đổi góc 3D / 2D</button>
</div>
<div class='legend'>
  <span><i class='dot' style='background:#ef4444'></i>Điểm X gốc</span>
  <span><i class='dot' style='background:#f59e0b'></i>Vị trí Y mới nhất</span>
  <span><i class='dot' style='background:#38bdf8'></i>Vị trí PC cứu hộ</span>
</div>
<script>
const OX = " + ox + @", OY = " + oy + @", CY = " + cy + @", CZ = " + cz + @", MX = " + mx + @", MY = " + my + @";
const CLAT = " + centerLat + @", CLNG = " + centerLng + @";
let is3D = true;
let map = null;
function initMap(){
  if (typeof maplibregl === 'undefined') {
    document.getElementById('offlineRadar').style.display = 'flex';
    return;
  }
  map = new maplibregl.Map({
    container: 'map',
    center: [CLNG, CLAT],
    zoom: 16.5,
    pitch: 58,
    bearing: -18,
    antialias: true,
    style: {
      version: 8,
      sources: {
        esri: {
          type: 'raster',
          tiles: ['https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'],
          tileSize: 256
        },
        terrainDem: {
          type: 'raster-dem',
          tiles: ['https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'],
          encoding: 'terrarium',
          tileSize: 256,
          maxzoom: 15
        }
      },
      layers: [{ id: 'sat', type: 'raster', source: 'esri' }],
      terrain: { source: 'terrainDem', exaggeration: 1.45 }
    }
  });
  map.addControl(new maplibregl.NavigationControl(), 'bottom-right');
  if (OX !== null && OY !== null) {
    new maplibregl.Marker({ color: '#ef4444' }).setLngLat([OY, OX])
      .setPopup(new maplibregl.Popup().setHTML('<b>Điểm X gốc</b><br/>' + OX + ', ' + OY)).addTo(map);
  }
  if (CY !== null && CZ !== null) {
    new maplibregl.Marker({ color: '#f59e0b' }).setLngLat([CZ, CY])
      .setPopup(new maplibregl.Popup().setHTML('<b>Vị trí Y mới nhất</b><br/>' + CY + ', ' + CZ)).addTo(map);
  }
  if (MX !== null && MY !== null) {
    new maplibregl.Marker({ color: '#38bdf8' }).setLngLat([MY, MX])
      .setPopup(new maplibregl.Popup().setHTML('<b>Vị trí PC cứu hộ</b><br/>' + MX + ', ' + MY)).addTo(map);
  }
}
function focusX(){
  if (map) map.flyTo({ center: [CLNG, CLAT], zoom: 17, pitch: is3D ? 58 : 0 });
}
function toggle3D(){
  is3D = !is3D;
  if (map) map.easeTo({ pitch: is3D ? 58 : 0 });
}
initMap();
</script>
</body>
</html>";
        }
    }
}
