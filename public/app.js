const STORAGE_KEYS = {
  apiKey: 'ai_scanner_gemini_key',
  model: 'ai_scanner_gemini_model',
  demoMode: 'ai_scanner_demo_mode',
  fastMode: 'ai_scanner_fast_mode',
  history: 'ai_scanner_history',
};

const MAX_IMAGE_DIM = 1024;
const FAST_IMAGE_DIM = 640;
const MAX_HISTORY_ITEMS = 6;
const LIVE_IDLE_DELAY_MS = 850;
const LIVE_NO_CHANGE_DELAY_MS = 550;
const LIVE_FORCE_REFRESH_MS = 6500;
const LIVE_SCENE_DIFF_THRESHOLD = 6;

const els = {
  statusBadge: document.getElementById('statusBadge'),
  openSettingsBtn: document.getElementById('openSettingsBtn'),
  settingsDialog: document.getElementById('settingsDialog'),
  settingsForm: document.getElementById('settingsForm'),
  closeSettingsBtn: document.getElementById('closeSettingsBtn'),
  apiKeyInput: document.getElementById('apiKeyInput'),
  modelInput: document.getElementById('modelInput'),
  demoModeCheckbox: document.getElementById('demoModeCheckbox'),

  cameraVideo: document.getElementById('cameraVideo'),
  capturedPreview: document.getElementById('capturedPreview'),
  cameraPlaceholder: document.getElementById('cameraPlaceholder'),
  cameraMessage: document.getElementById('cameraMessage'),
  scanLaser: document.getElementById('scanLaser'),
  captureCanvas: document.getElementById('captureCanvas'),

  startCameraBtn: document.getElementById('startCameraBtn'),
  liveScanBtn: document.getElementById('liveScanBtn'),
  scanBtn: document.getElementById('scanBtn'),
  switchCameraBtn: document.getElementById('switchCameraBtn'),
  retakeBtn: document.getElementById('retakeBtn'),
  fileInput: document.getElementById('fileInput'),
  fastModeCheckbox: document.getElementById('fastModeCheckbox'),
  customPromptInput: document.getElementById('customPromptInput'),
  liveOverlay: document.getElementById('liveOverlay'),
  liveStatusText: document.getElementById('liveStatusText'),
  liveObjectText: document.getElementById('liveObjectText'),
  liveUseText: document.getElementById('liveUseText'),

  errorBanner: document.getElementById('errorBanner'),
  resultEmpty: document.getElementById('resultEmpty'),
  resultLoading: document.getElementById('resultLoading'),
  resultContent: document.getElementById('resultContent'),
  speakBtn: document.getElementById('speakBtn'),

  resCategory: document.getElementById('resCategory'),
  resConfidence: document.getElementById('resConfidence'),
  resMode: document.getElementById('resMode'),
  resObjectName: document.getElementById('resObjectName'),
  resSummary: document.getElementById('resSummary'),
  resUses: document.getElementById('resUses'),
  howToUseBlock: document.getElementById('howToUseBlock'),
  resHowToUse: document.getElementById('resHowToUse'),
  safetyBlock: document.getElementById('safetyBlock'),
  resSafety: document.getElementById('resSafety'),
  tipBlock: document.getElementById('tipBlock'),
  resTip: document.getElementById('resTip'),

  historyList: document.getElementById('historyList'),
  clearHistoryBtn: document.getElementById('clearHistoryBtn'),
};

const state = {
  stream: null,
  facingMode: 'environment',
  hasServerApiKey: false,
  serverModel: 'gemini-3.1-flash-lite',
  pendingUploadImage: null, // { base64, mimeType, dataUrl } when user picks a file
  lastResult: null,
  liveRunning: false,
  lastLiveSignature: null,
  lastLiveScanAt: 0,
};

const diffCanvas = document.createElement('canvas');
diffCanvas.width = 24;
diffCanvas.height = 24;

function getSettings() {
  const fastStored = localStorage.getItem(STORAGE_KEYS.fastMode);
  return {
    apiKey: sessionStorage.getItem(STORAGE_KEYS.apiKey) || '',
    model: localStorage.getItem(STORAGE_KEYS.model) || state.serverModel,
    demoMode: localStorage.getItem(STORAGE_KEYS.demoMode) === 'true',
    fastMode: fastStored === null ? true : fastStored === 'true',
  };
}

function updateStatusBadge() {
  const { apiKey, demoMode } = getSettings();
  els.statusBadge.classList.remove('ready', 'demo');

  if (demoMode) {
    els.statusBadge.textContent = 'Chế độ Demo';
    els.statusBadge.classList.add('demo');
  } else if (state.hasServerApiKey || apiKey) {
    els.statusBadge.textContent = 'AI sẵn sàng';
    els.statusBadge.classList.add('ready');
  } else {
    els.statusBadge.textContent = 'Chưa có API Key';
  }
}

async function checkServerHealth() {
  try {
    const res = await fetch('/api/health');
    const data = await res.json();
    state.hasServerApiKey = Boolean(data.hasServerApiKey);
    if (data.model) state.serverModel = data.model;
  } catch {
    state.hasServerApiKey = false;
  }
  updateStatusBadge();
}

function stopCameraStream() {
  if (state.stream) {
    for (const track of state.stream.getTracks()) {
      track.stop();
    }
    state.stream = null;
  }
}

async function startCamera() {
  hideError();
  state.pendingUploadImage = null;
  els.capturedPreview.classList.add('hidden');
  els.retakeBtn.classList.add('hidden');

  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
    els.cameraPlaceholder.classList.remove('hidden');
    els.cameraMessage.textContent =
      'Trình duyệt không hỗ trợ mở camera hoặc trang chưa chạy trên localhost/HTTPS. Bạn vẫn có thể bấm "Tải ảnh lên".';
    return;
  }

  stopCameraStream();
  try {
    const stream = await navigator.mediaDevices.getUserMedia({
      video: {
        facingMode: { ideal: state.facingMode },
        width: { ideal: 1280 },
        height: { ideal: 960 },
      },
      audio: false,
    });
    state.stream = stream;
    els.cameraVideo.srcObject = stream;
    els.cameraVideo.play().catch(() => {});
    els.cameraVideo.classList.remove('hidden');
    els.cameraPlaceholder.classList.add('hidden');
    els.scanBtn.disabled = false;
    return true;
  } catch (err) {
    els.cameraPlaceholder.classList.remove('hidden');
    els.scanBtn.disabled = true;
    els.cameraMessage.textContent =
      'Không mở được camera (' +
      (err.name === 'NotAllowedError'
        ? 'Bạn chưa cấp quyền camera'
        : 'Không tìm thấy camera hoặc đang bị ứng dụng khác chiếm') +
      '). Bạn có thể dùng nút "Tải ảnh lên".';
    return false;
  }
}

function resizeCanvasFromSource(sourceWidth, sourceHeight, drawFn, options = {}) {
  const maxDim = options.maxDim || MAX_IMAGE_DIM;
  const quality = options.quality || 0.85;
  const scale = Math.min(1, maxDim / Math.max(sourceWidth, sourceHeight));
  const targetWidth = Math.max(1, Math.round(sourceWidth * scale));
  const targetHeight = Math.max(1, Math.round(sourceHeight * scale));

  const canvas = els.captureCanvas;
  canvas.width = targetWidth;
  canvas.height = targetHeight;
  const ctx = canvas.getContext('2d');
  drawFn(ctx, targetWidth, targetHeight);

  const dataUrl = canvas.toDataURL('image/jpeg', quality);
  const base64 = dataUrl.split(',')[1];
  return { base64, mimeType: 'image/jpeg', dataUrl };
}

function captureLiveVideoFrame(fastMode) {
  const video = els.cameraVideo;
  if (!video.videoWidth || !video.videoHeight) {
    throw new Error('Camera chưa sẵn sàng.');
  }
  return resizeCanvasFromSource(
    video.videoWidth,
    video.videoHeight,
    (ctx, w, h) => ctx.drawImage(video, 0, 0, w, h),
    fastMode ? { maxDim: FAST_IMAGE_DIM, quality: 0.72 } : { maxDim: MAX_IMAGE_DIM, quality: 0.85 }
  );
}

function captureCurrentFrame(fastMode) {
  if (state.pendingUploadImage) {
    return state.pendingUploadImage;
  }
  const video = els.cameraVideo;
  if (!video.videoWidth || !video.videoHeight) {
    throw new Error('Camera chưa sẵn sàng. Hãy bật camera hoặc tải ảnh lên.');
  }
  const captured = captureLiveVideoFrame(fastMode);

  els.capturedPreview.src = captured.dataUrl;
  els.capturedPreview.classList.remove('hidden');
  els.cameraVideo.classList.add('hidden');
  els.retakeBtn.classList.remove('hidden');
  return captured;
}

function showError(message) {
  els.errorBanner.textContent = message;
  els.errorBanner.classList.remove('hidden');
}

function hideError() {
  els.errorBanner.classList.add('hidden');
  els.errorBanner.textContent = '';
}

function renderResult(result, meta) {
  state.lastResult = result;
  els.resultEmpty.classList.add('hidden');
  els.resultLoading.classList.add('hidden');
  els.resultContent.classList.remove('hidden');
  els.speakBtn.classList.toggle('hidden', !('speechSynthesis' in window));

  els.resCategory.textContent = result.category || 'Đồ vật';
  els.resConfidence.textContent = `Độ chắc chắn: ${result.confidence || 'Trung bình'}`;
  els.resMode.textContent = meta.mode === 'demo' ? 'Demo' : meta.model;

  els.resObjectName.textContent = result.objectName || 'Không xác định';
  els.resSummary.textContent = result.summary || '';

  els.resUses.innerHTML = '';
  const uses = Array.isArray(result.uses) && result.uses.length > 0
    ? result.uses
    : ['Chưa có thông tin công dụng cụ thể.'];
  for (const item of uses) {
    const li = document.createElement('li');
    li.textContent = item;
    els.resUses.appendChild(li);
  }

  if (result.howToUse) {
    els.howToUseBlock.classList.remove('hidden');
    els.resHowToUse.textContent = result.howToUse;
  } else {
    els.howToUseBlock.classList.add('hidden');
  }

  if (result.safetyNotes) {
    els.safetyBlock.classList.remove('hidden');
    els.resSafety.textContent = result.safetyNotes;
  } else {
    els.safetyBlock.classList.add('hidden');
  }

  if (result.followUpTip) {
    els.tipBlock.classList.remove('hidden');
    els.resTip.textContent = result.followUpTip;
  } else {
    els.tipBlock.classList.add('hidden');
  }
}

function loadHistory() {
  try {
    return JSON.parse(localStorage.getItem(STORAGE_KEYS.history) || '[]');
  } catch {
    return [];
  }
}

function saveToHistory(thumbnailUrl, result, meta) {
  const history = loadHistory();
  history.unshift({
    id: Date.now(),
    thumbnailUrl,
    result,
    meta,
    createdAt: new Date().toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' }),
  });
  const trimmed = history.slice(0, MAX_HISTORY_ITEMS);
  try {
    localStorage.setItem(STORAGE_KEYS.history, JSON.stringify(trimmed));
  } catch {
    // Ignore quota exceeded
  }
  renderHistory();
}

function renderHistory() {
  const history = loadHistory();
  els.historyList.innerHTML = '';
  els.clearHistoryBtn.classList.toggle('hidden', history.length === 0);

  if (history.length === 0) {
    const empty = document.createElement('p');
    empty.className = 'history-empty';
    empty.textContent = 'Chưa có lượt quét nào.';
    els.historyList.appendChild(empty);
    return;
  }

  for (const entry of history) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'history-item';

    const img = document.createElement('img');
    img.src = entry.thumbnailUrl;
    img.alt = entry.result.objectName || 'Ảnh đã quét';

    const metaDiv = document.createElement('div');
    metaDiv.className = 'history-meta';

    const nameDiv = document.createElement('div');
    nameDiv.className = 'history-name';
    nameDiv.textContent = entry.result.objectName || 'Đồ vật';

    const timeDiv = document.createElement('div');
    timeDiv.className = 'history-time';
    timeDiv.textContent = `${entry.createdAt} • ${entry.result.category || 'Khác'}`;

    metaDiv.appendChild(nameDiv);
    metaDiv.appendChild(timeDiv);
    btn.appendChild(img);
    btn.appendChild(metaDiv);

    btn.addEventListener('click', () => {
      stopLiveScan();
      hideError();
      els.capturedPreview.src = entry.thumbnailUrl;
      els.capturedPreview.classList.remove('hidden');
      els.cameraVideo.classList.add('hidden');
      els.cameraPlaceholder.classList.add('hidden');
      els.retakeBtn.classList.remove('hidden');
      renderResult(entry.result, entry.meta || { mode: 'gemini', model: state.serverModel });
    });

    els.historyList.appendChild(btn);
  }
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function computeFrameSignature() {
  const video = els.cameraVideo;
  if (!video.videoWidth || !video.videoHeight) return null;
  const ctx = diffCanvas.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(video, 0, 0, diffCanvas.width, diffCanvas.height);
  const { data } = ctx.getImageData(0, 0, diffCanvas.width, diffCanvas.height);
  const gray = new Uint8Array(diffCanvas.width * diffCanvas.height);
  for (let i = 0, p = 0; i < data.length; i += 4, p += 1) {
    gray[p] = (data[i] * 3 + data[i + 1] * 6 + data[i + 2]) / 10;
  }
  return gray;
}

function frameDiffScore(sigA, sigB) {
  if (!sigA || !sigB || sigA.length !== sigB.length) return 255;
  let total = 0;
  for (let i = 0; i < sigA.length; i += 1) {
    total += Math.abs(sigA[i] - sigB[i]);
  }
  return total / sigA.length;
}

async function requestAnalysis(captured) {
  const settings = getSettings();
  const response = await fetch('/api/analyze', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      imageBase64: captured.base64,
      mimeType: captured.mimeType,
      apiKeyOverride: settings.apiKey,
      modelOverride: settings.fastMode ? '' : settings.model,
      customPrompt: els.customPromptInput.value.trim(),
      demoMode: settings.demoMode,
      fastMode: settings.fastMode,
    }),
  });

  const data = await response.json();
  if (!response.ok || !data.ok) {
    if (data.code === 'MISSING_API_KEY') {
      openSettings();
    }
    throw new Error(data.error || 'Không thể phân tích ảnh lúc này.');
  }
  return data;
}

async function analyzeCurrentImage() {
  stopLiveScan();
  hideError();
  const settings = getSettings();
  let captured;
  try {
    captured = captureCurrentFrame(settings.fastMode);
  } catch (err) {
    showError(err.message);
    return;
  }

  els.scanBtn.disabled = true;
  els.scanLaser.classList.remove('hidden');
  els.resultEmpty.classList.add('hidden');
  els.resultContent.classList.add('hidden');
  els.resultLoading.classList.remove('hidden');

  try {
    const data = await requestAnalysis(captured);
    const meta = { mode: data.mode, model: data.model };
    renderResult(data.result, meta);
    saveToHistory(captured.dataUrl, data.result, meta);
  } catch (err) {
    els.resultLoading.classList.add('hidden');
    if (!state.lastResult) {
      els.resultEmpty.classList.remove('hidden');
    }
    showError(err.message);
  } finally {
    els.scanLaser.classList.add('hidden');
    els.scanBtn.disabled = false;
  }
}

function stopLiveScan() {
  state.liveRunning = false;
  els.liveScanBtn.classList.remove('active');
  els.liveScanBtn.textContent = 'Quét tự động (Live)';
  els.liveOverlay.classList.add('hidden');
  els.scanLaser.classList.add('hidden');
}

async function startLiveScan() {
  hideError();
  state.pendingUploadImage = null;
  els.capturedPreview.classList.add('hidden');
  els.retakeBtn.classList.add('hidden');

  if (!state.stream) {
    const started = await startCamera();
    if (!started) return;
  } else {
    els.cameraVideo.classList.remove('hidden');
    els.cameraPlaceholder.classList.add('hidden');
  }

  state.liveRunning = true;
  state.lastLiveSignature = null;
  state.lastLiveScanAt = 0;
  els.liveScanBtn.classList.add('active');
  els.liveScanBtn.textContent = 'Dừng Live';
  els.liveOverlay.classList.remove('hidden');
  els.liveStatusText.textContent = 'Đang bật quét trực tiếp...';

  while (state.liveRunning) {
    if (!els.cameraVideo.videoWidth) {
      await sleep(350);
      continue;
    }

    const sig = computeFrameSignature();
    const diff = frameDiffScore(sig, state.lastLiveSignature);
    const elapsed = Date.now() - state.lastLiveScanAt;

    if (state.lastLiveSignature && diff < LIVE_SCENE_DIFF_THRESHOLD && elapsed < LIVE_FORCE_REFRESH_MS) {
      els.liveStatusText.textContent = 'Giữ ổn định — lia máy sang vật khác để quét tiếp';
      await sleep(LIVE_NO_CHANGE_DELAY_MS);
      continue;
    }

    const t0 = performance.now();
    els.scanLaser.classList.remove('hidden');
    els.liveStatusText.textContent = 'Đang nhận diện...';

    try {
      const captured = captureLiveVideoFrame(getSettings().fastMode);
      const data = await requestAnalysis(captured);
      if (!state.liveRunning) break;

      state.lastLiveSignature = sig;
      state.lastLiveScanAt = Date.now();
      const secs = ((performance.now() - t0) / 1000).toFixed(1);
      els.liveStatusText.textContent = `Quét tự động (${secs}s)`;
      els.liveObjectText.textContent = data.result.objectName || 'Không xác định';
      els.liveUseText.textContent =
        (data.result.uses && data.result.uses[0]) || data.result.summary || '';

      renderResult(data.result, { mode: data.mode, model: data.model });
      hideError();
    } catch (err) {
      if (!state.liveRunning) break;
      els.liveStatusText.textContent = 'Tạm lỗi kết nối, đang thử lại...';
      showError(err.message);
      if (err.message && err.message.includes('GEMINI_API_KEY')) {
        stopLiveScan();
        break;
      }
      await sleep(1500);
    } finally {
      els.scanLaser.classList.add('hidden');
    }

    if (state.liveRunning) {
      await sleep(LIVE_IDLE_DELAY_MS);
    }
  }
}

function handleFileUpload(file) {
  if (!file) return;
  stopLiveScan();
  hideError();
  const reader = new FileReader();
  reader.onload = () => {
    const img = new Image();
    img.onload = () => {
      const resized = resizeCanvasFromSource(img.width, img.height, (ctx, w, h) => {
        ctx.drawImage(img, 0, 0, w, h);
      });
      state.pendingUploadImage = resized;
      els.capturedPreview.src = resized.dataUrl;
      els.capturedPreview.classList.remove('hidden');
      els.cameraVideo.classList.add('hidden');
      els.cameraPlaceholder.classList.add('hidden');
      els.retakeBtn.classList.remove('hidden');
      els.scanBtn.disabled = false;
    };
    img.src = reader.result;
  };
  reader.readAsDataURL(file);
}

function openSettings() {
  const settings = getSettings();
  els.apiKeyInput.value = settings.apiKey;
  els.modelInput.value = settings.model;
  els.demoModeCheckbox.checked = settings.demoMode;
  els.settingsDialog.showModal();
}

function speakLastResult() {
  if (!state.lastResult || !('speechSynthesis' in window)) return;
  window.speechSynthesis.cancel();
  const usesText = (state.lastResult.uses || []).join('. ');
  const text = `${state.lastResult.objectName}. ${state.lastResult.summary}. Công dụng: ${usesText}`;
  const utterance = new SpeechSynthesisUtterance(text);
  utterance.lang = 'vi-VN';
  window.speechSynthesis.speak(utterance);
}

els.startCameraBtn.addEventListener('click', startCamera);
els.liveScanBtn.addEventListener('click', () => {
  if (state.liveRunning) {
    stopLiveScan();
  } else {
    startLiveScan();
  }
});
els.scanBtn.addEventListener('click', analyzeCurrentImage);
els.fastModeCheckbox.checked = getSettings().fastMode;
els.fastModeCheckbox.addEventListener('change', () => {
  localStorage.setItem(STORAGE_KEYS.fastMode, String(els.fastModeCheckbox.checked));
});

els.switchCameraBtn.addEventListener('click', () => {
  state.facingMode = state.facingMode === 'environment' ? 'user' : 'environment';
  startCamera();
});

els.retakeBtn.addEventListener('click', () => {
  state.pendingUploadImage = null;
  if (state.stream) {
    els.capturedPreview.classList.add('hidden');
    els.cameraVideo.classList.remove('hidden');
    els.retakeBtn.classList.add('hidden');
  } else {
    startCamera();
  }
});

els.fileInput.addEventListener('change', (e) => {
  const file = e.target.files?.[0];
  handleFileUpload(file);
  e.target.value = '';
});

els.openSettingsBtn.addEventListener('click', openSettings);
els.closeSettingsBtn.addEventListener('click', () => els.settingsDialog.close());

els.settingsForm.addEventListener('submit', (e) => {
  e.preventDefault();
  const key = els.apiKeyInput.value.trim();
  const model = els.modelInput.value.trim() || state.serverModel;
  const demoMode = els.demoModeCheckbox.checked;

  if (key) {
    sessionStorage.setItem(STORAGE_KEYS.apiKey, key);
  } else {
    sessionStorage.removeItem(STORAGE_KEYS.apiKey);
  }
  localStorage.setItem(STORAGE_KEYS.model, model);
  localStorage.setItem(STORAGE_KEYS.demoMode, String(demoMode));

  updateStatusBadge();
  els.settingsDialog.close();
});

els.speakBtn.addEventListener('click', speakLastResult);

els.clearHistoryBtn.addEventListener('click', () => {
  localStorage.removeItem(STORAGE_KEYS.history);
  renderHistory();
});

checkServerHealth();
renderHistory();
