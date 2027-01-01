using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

namespace AiOmniSosPc
{
    public class BridgeEventItem
    {
        public long Id;
        public string Raw;
        public int? Rssi;
        public long ReceivedAt;
    }

    public class PcLocalBridge
    {
        private HttpListener _listener;
        private Thread _thread;
        private volatile bool _running;
        private readonly Func<long, string> _getStateJson;
        private readonly Action _onScan;
        private readonly Action<string> _onConnect;
        private readonly Action _onDisconnect;
        private readonly Action<string> _onSendRaw;
        private readonly Action<bool> _onSiren;
        private readonly Action _onTriggerSos;

        public PcLocalBridge(
            Func<long, string> getStateJson,
            Action onScan,
            Action<string> onConnect,
            Action onDisconnect,
            Action<string> onSendRaw,
            Action<bool> onSiren,
            Action onTriggerSos)
        {
            _getStateJson = getStateJson;
            _onScan = onScan;
            _onConnect = onConnect;
            _onDisconnect = onDisconnect;
            _onSendRaw = onSendRaw;
            _onSiren = onSiren;
            _onTriggerSos = onTriggerSos;
        }

        public void Start()
        {
            if (_running) return;
            try
            {
                _listener = new HttpListener();
                _listener.Prefixes.Add("http://127.0.0.1:8765/");
                _listener.Start();
                _running = true;
                _thread = new Thread(ListenLoop) { IsBackground = true };
                _thread.Start();
            }
            catch { }
        }

        public void Stop()
        {
            _running = false;
            try { if (_listener != null) _listener.Stop(); } catch { }
            try { if (_listener != null) _listener.Close(); } catch { }
            _listener = null;
        }

        private void ListenLoop()
        {
            while (_running && _listener != null && _listener.IsListening)
            {
                try
                {
                    var ctx = _listener.GetContext();
                    ThreadPool.QueueUserWorkItem(delegate { HandleRequest(ctx); });
                }
                catch { break; }
            }
        }

        private static void AddCorsHeaders(HttpListenerResponse res)
        {
            res.Headers["Access-Control-Allow-Origin"] = "*";
            res.Headers["Access-Control-Allow-Private-Network"] = "true";
            res.Headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS";
            res.Headers["Access-Control-Allow-Headers"] = "Content-Type";
        }

        private static string ResolveWebAppDir()
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory;
            string rel = Path.GetFullPath(Path.Combine(baseDir, @"..\public\app"));
            if (Directory.Exists(rel)) return rel;
            string hard = @"D:\AI NHAN DIEN PTK\public\app";
            if (Directory.Exists(hard)) return hard;
            return null;
        }

        private static string GetMimeType(string ext)
        {
            switch ((ext ?? "").ToLowerInvariant())
            {
                case ".html": return "text/html; charset=utf-8";
                case ".js": return "application/javascript; charset=utf-8";
                case ".json": return "application/json; charset=utf-8";
                case ".css": return "text/css; charset=utf-8";
                case ".png": return "image/png";
                case ".wasm": return "application/wasm";
                case ".ttf": return "font/ttf";
                case ".otf": return "font/otf";
                case ".svg": return "image/svg+xml";
                default: return "application/octet-stream";
            }
        }

        private void HandleRequest(HttpListenerContext ctx)
        {
            var req = ctx.Request;
            var res = ctx.Response;
            try
            {
                AddCorsHeaders(res);
                if (string.Equals(req.HttpMethod, "OPTIONS", StringComparison.OrdinalIgnoreCase))
                {
                    res.StatusCode = 204;
                    res.Close();
                    return;
                }

                string path = req.Url != null ? req.Url.AbsolutePath : "/";
                string body = "";
                if (req.HasEntityBody)
                {
                    using (var sr = new StreamReader(req.InputStream, Encoding.UTF8))
                    {
                        body = sr.ReadToEnd();
                    }
                }

                var ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
                string respJson = "{\"ok\":true}";

                if (path == "/api/bt/state")
                {
                    long since = 0;
                    string sParam = req.QueryString["since"];
                    long.TryParse(sParam, out since);
                    respJson = _getStateJson(since);
                }
                else if (path == "/api/bt/scan")
                {
                    _onScan();
                }
                else if (path == "/api/bt/connect")
                {
                    var d = ser.Deserialize<Dictionary<string, object>>(body);
                    string addr = d != null && d.ContainsKey("address") ? Convert.ToString(d["address"]) : "";
                    _onConnect(addr);
                }
                else if (path == "/api/bt/disconnect")
                {
                    _onDisconnect();
                }
                else if (path == "/api/bt/send")
                {
                    var d = ser.Deserialize<Dictionary<string, object>>(body);
                    string payload = d != null && d.ContainsKey("payload") ? Convert.ToString(d["payload"]) : "";
                    if (!string.IsNullOrEmpty(payload)) _onSendRaw(payload);
                }
                else if (path == "/api/bt/siren")
                {
                    var d = ser.Deserialize<Dictionary<string, object>>(body);
                    bool en = d != null && d.ContainsKey("enable") && Convert.ToBoolean(d["enable"]);
                    _onSiren(en);
                }
                else if (path == "/api/bt/sos")
                {
                    _onTriggerSos();
                }
                else if (path == "/" || path == "/app" || path.StartsWith("/app/"))
                {
                    if (path == "/" || path == "/app")
                    {
                        res.StatusCode = 302;
                        res.Headers["Location"] = "/app/";
                        res.Close();
                        return;
                    }
                    string webRoot = ResolveWebAppDir();
                    if (webRoot == null)
                    {
                        res.StatusCode = 404;
                        respJson = "{\"ok\":false,\"error\":\"Khong tim thay thu muc public/app\"}";
                    }
                    else
                    {
                        string sub = path == "/app/" ? "index.html" : path.Substring("/app/".Length).TrimStart('/');
                        string full = Path.GetFullPath(Path.Combine(webRoot, sub.Replace('/', Path.DirectorySeparatorChar)));
                        if (!full.StartsWith(webRoot, StringComparison.OrdinalIgnoreCase) || !File.Exists(full))
                        {
                            full = Path.Combine(webRoot, "index.html");
                        }
                        byte[] fileBytes = File.ReadAllBytes(full);
                        res.ContentType = GetMimeType(Path.GetExtension(full));
                        res.ContentLength64 = fileBytes.Length;
                        res.OutputStream.Write(fileBytes, 0, fileBytes.Length);
                        res.OutputStream.Close();
                        return;
                    }
                }
                else
                {
                    res.StatusCode = 404;
                    respJson = "{\"ok\":false,\"error\":\"not found\"}";
                }

                byte[] buf = Encoding.UTF8.GetBytes(respJson);
                res.ContentType = "application/json; charset=utf-8";
                res.ContentLength64 = buf.Length;
                res.OutputStream.Write(buf, 0, buf.Length);
                res.OutputStream.Close();
            }
            catch
            {
                try { res.StatusCode = 500; res.Close(); } catch { }
            }
        }
    }
}
