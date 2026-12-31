(function () {
  'use strict';

  const CONFIG_KEY = 'ai_omni_sos_web_cfg_v1';
  const BEACON_KEY = 'ai_omni_sos_web_beacons_v1';
  let isOpen = false;
  let sirenCtx = null;
  let sirenOsc = null;
  let sirenTimer = null;
  let sirenActive = false;
  let myLat = null;
  let myLng = null;
  let showContacts = false;
  let showMenu = false;
  let activeOwnCode = null;
  let beacons = [];

  function loadConfig() {
    try {
      const raw = localStorage.getItem(CONFIG_KEY);
      if (raw) return JSON.parse(raw);
    } catch (_) {}
    return {
      senderName: 'Người dùng Web PC',
      phones: '',
      emails: '',
      sosMessage: 'KHẨN CẤP! Tôi đang gặp nguy hiểm và cần cứu hộ ngay.',
    };
  }

  function saveConfig(cfg) {
    try {
      localStorage.setItem(CONFIG_KEY, JSON.stringify(cfg));
    } catch (_) {}
  }

  function loadBeaconsLocal() {
    try {
      const raw = localStorage.getItem(BEACON_KEY);
      if (raw) beacons = JSON.parse(raw);
    } catch (_) {}
  }

  function saveBeaconsLocal() {
    try {
      localStorage.setItem(BEACON_KEY, JSON.stringify(beacons.slice(0, 50)));
    } catch (_) {}
  }

  function startWebSiren() {
    if (sirenActive) return;
    sirenActive = true;
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      sirenCtx = new AudioCtx();
      sirenOsc = sirenCtx.createOscillator();
      const gain = sirenCtx.createGain();
      gain.gain.value = 0.25;
      sirenOsc.type = 'sine';
      sirenOsc.frequency.value = 880;
      sirenOsc.connect(gain);
      gain.connect(sirenCtx.destination);
      sirenOsc.start();
      let tick = 0;
      sirenTimer = setInterval(() => {
        if (!sirenOsc || !sirenCtx) return;
        const cycle = (tick % 30) / 30;
        const freq = cycle < 0.5 ? 880 + cycle * 2 * 840 : 1720 - (cycle - 0.5) * 2 * 840;
        sirenOsc.frequency.setValueAtTime(freq, sirenCtx.currentTime);
        tick++;
      }, 45);
    } catch (_) {}
    renderSosPanel();
  }

  function stopWebSiren() {
    sirenActive = false;
    if (sirenTimer) clearInterval(sirenTimer);
    sirenTimer = null;
    try { if (sirenOsc) sirenOsc.stop(); } catch (_) {}
    try { if (sirenCtx) sirenCtx.close(); } catch (_) {}
    sirenOsc = null;
    sirenCtx = null;
    renderSosPanel();
  }

  function refreshGps(cb) {
    if (!navigator.geolocation) {
      if (cb) cb(false);
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        myLat = pos.coords.latitude;
        myLng = pos.coords.longitude;
        renderSosPanel();
        if (cb) cb(true);
      },
      () => { if (cb) cb(false); },
      { enableHighAccuracy: true, timeout: 8000 }
    );
  }

  async function syncServerBeacons() {
    try {
      const res = await fetch('/api/sos-beacons');
      if (!res.ok) return;
      const data = await res.json();
      const list = Array.isArray(data.beacons) ? data.beacons : [];
      const map = new Map();
      for (const b of beacons) map.set(b.sosCode, b);
      for (const b of list) {
        if (!b.sosCode) continue;
        map.set(b.sosCode, {
          sosCode: b.sosCode,
          senderName: b.senderName || 'Đồng đội',
          originLat: b.originLat,
          originLng: b.originLng,
          currentLat: b.currentLat,
          currentLng: b.currentLng,
          status: b.status || 'active',
          source: 'Server',
          updatedAt: b.updatedAt || Date.now(),
        });
      }
      beacons = Array.from(map.values()).sort((a, b) => (b.updatedAt || 0) - (a.updatedAt || 0));
      saveBeaconsLocal();
      renderSosPanel();
    } catch (_) {}
  }

  async function triggerWebSos() {
    const cfg = loadConfig();
    const code = activeOwnCode || ('SOS-' + Math.floor(100000 + Math.random() * 899999));
    activeOwnCode = code;
    startWebSiren();

    const beacon = {
      sosCode: code,
      senderName: cfg.senderName || 'Web PC',
      originLat: myLat,
      originLng: myLng,
      currentLat: myLat,
      currentLng: myLng,
      status: 'active',
      source: 'Web',
      updatedAt: Date.now(),
    };
    beacons = [beacon, ...beacons.filter((x) => x.sosCode !== code)];
    saveBeaconsLocal();
    renderSosPanel();

    try {
      await fetch('/api/sos-beacons', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(beacon),
      });
    } catch (_) {}

    const emails = (cfg.emails || '').split(/[,;\n]+/).map((s) => s.trim()).filter(Boolean);
    if (emails.length > 0) {
      try {
        await fetch('/api/sos-alert', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            senderName: cfg.senderName,
            emails,
            phones: (cfg.phones || '').split(/[,;\n]+/).map((s) => s.trim()).filter(Boolean),
            message: `[${code}] ${cfg.sosMessage}`,
            lat: myLat,
            lng: myLng,
          }),
        });
      } catch (_) {}
    }
    setBanner(`SOS ĐÃ KÍCH HOẠT (${code}): Còi hú BẬT • Đã đồng bộ Server!`);
  }

  function setBanner(msg) {
    const el = document.getElementById('sosWebBanner');
    if (el) {
      el.textContent = msg;
      el.style.display = msg ? 'block' : 'none';
    }
  }

  function open3DMapModal(beacon) {
    let dlg = document.getElementById('sosWebMapModal');
    if (!dlg) {
      dlg = document.createElement('div');
      dlg.id = 'sosWebMapModal';
      dlg.style.cssText = 'position:fixed;inset:0;z-index:10050;background:rgba(4,9,18,0.96);display:flex;flex-direction:column;';
      dlg.innerHTML = `
        <div style="display:flex;align-items:center;justify-content:space-between;padding:10px 16px;background:#0e1525;border-bottom:1px solid #1e293b;color:#fff;">
          <strong id="sosMapTitle" style="font-size:14px;">Bản đồ Vệ tinh 3D</strong>
          <button id="sosMapCloseBtn" type="button" style="background:#dc2626;color:#fff;border:none;border-radius:8px;padding:6px 12px;font-weight:700;cursor:pointer;">Đóng bản đồ</button>
        </div>
        <div id="sosMapFrameWrap" style="flex:1;position:relative;background:#07111e;"></div>
      `;
      document.body.appendChild(dlg);
      dlg.querySelector('#sosMapCloseBtn').addEventListener('click', () => {
        dlg.style.display = 'none';
      });
    }
    dlg.style.display = 'flex';
    dlg.querySelector('#sosMapTitle').textContent = `Bản đồ Vệ tinh 3D • ${beacon.sosCode} (${beacon.senderName})`;

    const lat = beacon.originLat ?? beacon.currentLat ?? myLat ?? 13.05154;
    const lng = beacon.originLng ?? beacon.currentLng ?? myLng ?? 109.26345;
    const html = `<!DOCTYPE html><html><head><meta charset="utf-8"/>
      <link href="https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.css" rel="stylesheet"/>
      <script src="https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.js"><\/script>
      <style>html,body,#m{margin:0;padding:0;width:100%;height:100%;background:#07111e;}</style></head>
      <body><div id="m"></div><script>
      const map = new maplibregl.Map({
        container:'m', center:[${lng},${lat}], zoom:16.5, pitch:58, bearing:-18, antialias:true,
        style:{version:8,sources:{
          esri:{type:'raster',tiles:['https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'],tileSize:256},
          dem:{type:'raster-dem',tiles:['https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'],encoding:'terrarium',tileSize:256,maxzoom:15}
        },layers:[{id:'sat',type:'raster',source:'esri'}],terrain:{source:'dem',exaggeration:1.45}}
      });
      map.addControl(new maplibregl.NavigationControl(),'bottom-right');
      new maplibregl.Marker({color:'#ef4444'}).setLngLat([${lng},${lat}]).addTo(map);
      <\/script></body></html>`;

    const wrap = dlg.querySelector('#sosMapFrameWrap');
    wrap.innerHTML = '';
    const ifr = document.createElement('iframe');
    ifr.style.cssText = 'width:100%;height:100%;border:0;';
    ifr.srcdoc = html;
    wrap.appendChild(ifr);
  }

  function ensureSosOverlay() {
    let overlay = document.getElementById('sosWebOverlay');
    if (overlay) return overlay;
    overlay = document.createElement('div');
    overlay.id = 'sosWebOverlay';
    overlay.style.cssText = 'position:fixed;inset:0;z-index:9990;background:#090e17;color:#f8fafc;display:none;flex-direction:column;font-family:system-ui,-apple-system,sans-serif;';
    document.body.appendChild(overlay);
    return overlay;
  }

  function renderSosPanel() {
    const overlay = ensureSosOverlay();
    if (!isOpen) {
      overlay.style.display = 'none';
      return;
    }
    overlay.style.display = 'flex';
    const cfg = loadConfig();

    const beaconRows = beacons.slice(0, 8).map((b, idx) => {
      const hasCoords = b.originLat != null && b.originLng != null;
      const dt = new Date(b.updatedAt || Date.now());
      const tStr = dt.toTimeString().slice(0, 8);
      return `
        <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:10px;margin-top:8px;border-radius:10px;background:${b.status === 'active' ? 'rgba(239,68,68,0.14)' : 'rgba(255,255,255,0.04)'};border:1px solid ${b.status === 'active' ? 'rgba(239,68,68,0.5)' : '#1e293b'};">
          <div style="min-width:0;flex:1;">
            <div style="font-weight:800;font-size:12.5px;color:${b.status === 'active' ? '#fca5a5' : '#cbd5e1'}">${b.sosCode} • ${b.senderName} (${b.source || 'Server'})</div>
            <div style="font-size:11px;color:#34d399;margin-top:2px;">Nhận lúc ${tStr}</div>
            <div style="font-size:11.5px;color:#7dd3fc;margin-top:2px;">Điểm X gốc: ${hasCoords ? b.originLat.toFixed(5) + ', ' + b.originLng.toFixed(5) : 'Chưa có tọa độ'}</div>
          </div>
          ${hasCoords ? `<button type="button" data-map-idx="${idx}" style="background:#0284c7;color:#fff;border:none;border-radius:16px;padding:6px 12px;font-weight:700;font-size:11.5px;cursor:pointer;">Bản đồ 3D</button>` : ''}
        </div>
      `;
    }).join('');

    overlay.innerHTML = `
      <div style="display:flex;align-items:center;justify-content:space-between;padding:12px 16px;background:#0e131d;border-bottom:1px solid #1e293b;">
        <div style="display:flex;align-items:center;gap:10px;">
          <button id="sosWebBackBtn" type="button" style="background:transparent;border:none;color:#fff;font-size:18px;cursor:pointer;">←</button>
          <span style="background:#dc2626;color:#fff;font-weight:800;font-size:12px;padding:3px 8px;border-radius:6px;">SOS</span>
          <strong style="font-size:16px;">SOS Sinh Tồn & Cứu Hộ (Web)</strong>
        </div>
        <div style="display:flex;align-items:center;gap:8px;">
          <span style="background:rgba(16,185,129,0.18);color:#34d399;font-size:11.5px;font-weight:700;padding:4px 10px;border-radius:12px;">Có mạng</span>
          <button id="sosWebMenuBtn" type="button" style="background:#1e293b;color:#fff;border:1px solid #334155;border-radius:10px;padding:6px 12px;font-weight:700;cursor:pointer;">☰ Menu</button>
        </div>
      </div>

      <div style="flex:1;overflow:auto;padding:14px;max-width:760px;width:100%;margin:0 auto;">
        <div id="sosWebBanner" style="display:none;margin-bottom:10px;padding:10px;border-radius:12px;background:rgba(239,68,68,0.16);border:1px solid rgba(239,68,68,0.5);font-size:12.5px;"></div>

        ${showMenu ? `
          <div style="margin-bottom:12px;padding:12px;border-radius:14px;background:#131b2e;border:1px solid #334155;display:flex;flex-wrap:wrap;gap:8px;">
            <button id="sosWebSirenBtn" type="button" style="background:${sirenActive ? '#dc2626' : '#1e293b'};color:#fff;border:none;border-radius:10px;padding:8px 12px;font-weight:700;cursor:pointer;">${sirenActive ? 'Tắt còi hú' : 'Bật còi hú'}</button>
            <button id="sosWebContactBtn" type="button" style="background:#059669;color:#fff;border:none;border-radius:10px;padding:8px 12px;font-weight:700;cursor:pointer;">Danh bạ người thân</button>
            <button id="sosWebGpsBtn" type="button" style="background:#0284c7;color:#fff;border:none;border-radius:10px;padding:8px 12px;font-weight:700;cursor:pointer;">Cập nhật GPS</button>
            <span style="color:#94a3b8;font-size:11.5px;align-self:center;">GPS: ${myLat != null ? myLat.toFixed(5) + ', ' + myLng.toFixed(5) : 'Đang lấy...'}</span>
          </div>
        ` : ''}

        <div style="display:flex;gap:8px;margin-bottom:12px;">
          <button id="sosWebActivateBtn" type="button" style="flex:1;background:#dc2626;color:#fff;border:none;border-radius:14px;padding:14px;font-weight:800;font-size:14px;cursor:pointer;">⚠ KÍCH HOẠT SOS KHẨN CẤP</button>
          ${sirenActive || activeOwnCode ? `<button id="sosWebStopBtn" type="button" style="background:#334155;color:#fff;border:none;border-radius:14px;padding:14px 16px;font-weight:700;cursor:pointer;">An toàn</button>` : ''}
        </div>

        ${showContacts ? `
          <div style="margin-bottom:12px;padding:12px;border-radius:14px;background:#172030;border:1px solid #334155;">
            <strong style="display:block;margin-bottom:8px;">Danh bạ người thân & Cấu hình SOS</strong>
            <input id="sosCfgName" value="${cfg.senderName || ''}" placeholder="Tên của bạn" style="width:100%;margin-bottom:8px;padding:9px;border-radius:8px;background:#0e131d;color:#fff;border:1px solid #334155;box-sizing:border-box;"/>
            <input id="sosCfgPhones" value="${cfg.phones || ''}" placeholder="Số điện thoại người thân" style="width:100%;margin-bottom:8px;padding:9px;border-radius:8px;background:#0e131d;color:#fff;border:1px solid #334155;box-sizing:border-box;"/>
            <input id="sosCfgEmails" value="${cfg.emails || ''}" placeholder="Gmail người thân nhận tọa độ" style="width:100%;margin-bottom:8px;padding:9px;border-radius:8px;background:#0e131d;color:#fff;border:1px solid #334155;box-sizing:border-box;"/>
            <input id="sosCfgMsg" value="${cfg.sosMessage || ''}" placeholder="Nội dung tin nhắn SOS" style="width:100%;margin-bottom:8px;padding:9px;border-radius:8px;background:#0e131d;color:#fff;border:1px solid #334155;box-sizing:border-box;"/>
            <button id="sosCfgSaveBtn" type="button" style="width:100%;background:#10b981;color:#052e16;border:none;border-radius:10px;padding:10px;font-weight:800;cursor:pointer;">Lưu danh bạ SOS</button>
          </div>
        ` : ''}

        <div style="padding:12px;border-radius:14px;background:#101929;border:1px solid #1e293b;">
          <div style="display:flex;align-items:center;justify-content:space-between;">
            <strong style="font-size:13.5px;">Điểm SOS đã lưu (X gốc & Y mới nhất)</strong>
            <button id="sosWebSyncBtn" type="button" style="background:#1e293b;color:#7dd3fc;border:none;border-radius:8px;padding:5px 10px;font-size:11.5px;font-weight:700;cursor:pointer;">Đồng bộ</button>
          </div>
          ${beaconRows || '<div style="color:#94a3b8;font-size:12px;margin-top:8px;">Chưa có điểm SOS nào. Bấm Đồng bộ để tải từ Server Render.</div>'}
        </div>

        <div style="margin-top:12px;padding:10px 12px;border-radius:12px;background:#0e1525;border:1px solid #1e293b;color:#94a3b8;font-size:12px;">
          Lưu ý: Trên trình duyệt Web dùng đầy đủ Camera, Chụp & Quét, Chọn vùng Giải bài tập, Giọng nói PTK/Kiệt, SOS & Bản đồ 3D. Tính năng dò Bluetooth Offline (tắt Wi-Fi/4G) chạy trên app điện thoại Android và phần mềm PC.
        </div>
      </div>
    `;

    overlay.querySelector('#sosWebBackBtn').addEventListener('click', () => {
      isOpen = false;
      renderSosPanel();
    });
    overlay.querySelector('#sosWebMenuBtn').addEventListener('click', () => {
      showMenu = !showMenu;
      renderSosPanel();
    });
    overlay.querySelector('#sosWebActivateBtn').addEventListener('click', triggerWebSos);
    overlay.querySelector('#sosWebSyncBtn').addEventListener('click', syncServerBeacons);
    const stopBtn = overlay.querySelector('#sosWebStopBtn');
    if (stopBtn) stopBtn.addEventListener('click', () => {
      stopWebSiren();
      activeOwnCode = null;
      setBanner('Đã chuyển sang trạng thái An toàn.');
    });
    const sirenBtn = overlay.querySelector('#sosWebSirenBtn');
    if (sirenBtn) sirenBtn.addEventListener('click', () => sirenActive ? stopWebSiren() : startWebSiren());
    const contactBtn = overlay.querySelector('#sosWebContactBtn');
    if (contactBtn) contactBtn.addEventListener('click', () => { showContacts = !showContacts; renderSosPanel(); });
    const gpsBtn = overlay.querySelector('#sosWebGpsBtn');
    if (gpsBtn) gpsBtn.addEventListener('click', () => refreshGps(() => setBanner('Đã cập nhật tọa độ GPS trình duyệt!')));
    const saveBtn = overlay.querySelector('#sosCfgSaveBtn');
    if (saveBtn) saveBtn.addEventListener('click', () => {
      saveConfig({
        senderName: overlay.querySelector('#sosCfgName').value.trim() || 'Người dùng Web PC',
        phones: overlay.querySelector('#sosCfgPhones').value.trim(),
        emails: overlay.querySelector('#sosCfgEmails').value.trim(),
        sosMessage: overlay.querySelector('#sosCfgMsg').value.trim() || 'KHẨN CẤP! Tôi đang gặp nguy hiểm.',
      });
      showContacts = false;
      renderSosPanel();
      setBanner('Đã lưu danh bạ SOS!');
    });
    overlay.querySelectorAll('[data-map-idx]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const b = beacons[Number(btn.getAttribute('data-map-idx'))];
        if (b) open3DMapModal(b);
      });
    });
  }

  function init() {
    loadBeaconsLocal();
    const openBtn = document.getElementById('openSosWebBtn');
    if (openBtn) {
      openBtn.addEventListener('click', () => {
        isOpen = true;
        renderSosPanel();
        refreshGps();
        syncServerBeacons();
      });
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
