const STORAGE_KEYS = {
  apiKey: 'ai_scanner_gemini_key',
  model: 'ai_scanner_gemini_model',
  demoMode: 'ai_scanner_demo_mode',
  fastMode: 'ai_scanner_fast_mode',
  domainMode: 'ai_scanner_domain_mode',
  history: 'ai_scanner_history',
  iosTipDismissed: 'ai_scanner_ios_tip_dismissed',
};

const MAX_IMAGE_DIM = 1600;
const FAST_IMAGE_DIM = 640;
const MAX_HISTORY_ITEMS = 6;
const LIVE_IMAGE_DIM = 1600;
const STUDY_LIVE_IMAGE_DIM = 1600;
const LIVE_IDLE_DELAY_MS = 300;
const LIVE_NO_CHANGE_DELAY_MS = 100;
const LIVE_FORCE_REFRESH_MS = 15000;
const LIVE_SCENE_DIFF_THRESHOLD = 9.0;
const LIVE_MIDFLIGHT_PAN_THRESHOLD = 24;
const STUDY_MIDFLIGHT_PAN_THRESHOLD = 34;

const els = {
  statusDot: document.getElementById('statusDot'),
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
  focusRing: document.getElementById('focusRing'),
  scanLaser: document.getElementById('scanLaser'),
  boxesOverlay: document.getElementById('boxesOverlay'),
  captureCanvas: document.getElementById('captureCanvas'),

  startCameraBtn: document.getElementById('startCameraBtn'),
  liveScanBtn: document.getElementById('liveScanBtn'),
  scanBtn: document.getElementById('scanBtn'),
  switchCameraBtn: document.getElementById('switchCameraBtn'),
  zoomBtn: document.getElementById('zoomBtn'),
  torchBtn: document.getElementById('torchBtn'),
  retakeBtn: document.getElementById('retakeBtn'),
  fileInput: document.getElementById('fileInput'),
  fileInputPlaceholder: document.getElementById('fileInputPlaceholder'),
  fastModeCheckbox: document.getElementById('fastModeCheckbox'),
  domainChips: document.getElementById('domainChips'),
  customPromptInput: document.getElementById('customPromptInput'),
  liveOverlay: document.getElementById('liveOverlay'),
  livePulseDot: document.getElementById('livePulseDot'),
  liveStatusText: document.getElementById('liveStatusText'),
  liveObjectText: document.getElementById('liveObjectText'),
  openFromOverlayBtn: document.getElementById('openFromOverlayBtn'),
  resultSheet: document.getElementById('resultSheet'),
  openSheetBtn: document.getElementById('openSheetBtn'),
  closeSheetBtn: document.getElementById('closeSheetBtn'),
  activeDomainLabel: document.getElementById('activeDomainLabel'),
  sheetCountBadge: document.getElementById('sheetCountBadge'),

  errorBanner: document.getElementById('errorBanner'),
  resultEmpty: document.getElementById('resultEmpty'),
  resultLoading: document.getElementById('resultLoading'),
  resultContent: document.getElementById('resultContent'),
  speakBtn: document.getElementById('speakBtn'),

  resDomain: document.getElementById('resDomain'),
  resCategory: document.getElementById('resCategory'),
  resConfidence: document.getElementById('resConfidence'),
  resMode: document.getElementById('resMode'),
  resObjectName: document.getElementById('resObjectName'),
  resSummary: document.getElementById('resSummary'),
  studyScorecard: document.getElementById('studyScorecard'),
  studyGradeBanner: document.getElementById('studyGradeBanner'),
  natureToxicityBanner: document.getElementById('natureToxicityBanner'),
  studyVisualBlock: document.getElementById('studyVisualBlock'),
  studyVisualTitle: document.getElementById('studyVisualTitle'),
  studyVisualSubtitle: document.getElementById('studyVisualSubtitle'),
  studyVisualCanvas: document.getElementById('studyVisualCanvas'),
  studyVisualLegend: document.getElementById('studyVisualLegend'),
  zoomVisualBtn: document.getElementById('zoomVisualBtn'),
  formulasBlock: document.getElementById('formulasBlock'),
  resFormulas: document.getElementById('resFormulas'),
  stepsBlock: document.getElementById('stepsBlock'),
  resStepsList: document.getElementById('resStepsList'),
  suggestedDishesBlock: document.getElementById('suggestedDishesBlock'),
  resSuggestedDishes: document.getElementById('resSuggestedDishes'),
  visualZoomDialog: document.getElementById('visualZoomDialog'),
  visualZoomTitle: document.getElementById('visualZoomTitle'),
  visualZoomBody: document.getElementById('visualZoomBody'),
  closeVisualZoomBtn: document.getElementById('closeVisualZoomBtn'),
  detectedItemsSection: document.getElementById('detectedItemsSection'),
  detectedCountLabel: document.getElementById('detectedCountLabel'),
  detectedItemsList: document.getElementById('detectedItemsList'),
  extractedTextBlock: document.getElementById('extractedTextBlock'),
  resExtractedText: document.getElementById('resExtractedText'),
  resUses: document.getElementById('resUses'),
  howToUseBlock: document.getElementById('howToUseBlock'),
  resHowToUse: document.getElementById('resHowToUse'),
  proInsightsBlock: document.getElementById('proInsightsBlock'),
  resProInsights: document.getElementById('resProInsights'),
  safetyBlock: document.getElementById('safetyBlock'),
  resSafety: document.getElementById('resSafety'),
  tipBlock: document.getElementById('tipBlock'),
  resTip: document.getElementById('resTip'),
  followupForm: document.getElementById('followupForm'),
  followupInput: document.getElementById('followupInput'),
  followupMicBtn: document.getElementById('followupMicBtn'),
  followupSendBtn: document.getElementById('followupSendBtn'),
  followupAnswerBox: document.getElementById('followupAnswerBox'),

  iosInstallBanner: document.getElementById('iosInstallBanner'),
  dismissIosBannerBtn: document.getElementById('dismissIosBannerBtn'),
  voiceCard: document.getElementById('voiceCard'),
  voiceStateBadge: document.getElementById('voiceStateBadge'),
  stopSpeakBtn: document.getElementById('stopSpeakBtn'),
  closeVoiceCardBtn: document.getElementById('closeVoiceCardBtn'),
  voiceHeardText: document.getElementById('voiceHeardText'),
  voiceAnswerText: document.getElementById('voiceAnswerText'),
  wakePtkBtn: document.getElementById('wakePtkBtn'),
  voiceMicBtn: document.getElementById('voiceMicBtn'),
  voiceMicIcon: document.getElementById('voiceMicIcon'),
  voiceMicLabel: document.getElementById('voiceMicLabel'),

  historyList: document.getElementById('historyList'),
  clearHistoryBtn: document.getElementById('clearHistoryBtn'),
  loadingStatusText: document.getElementById('loadingStatusText'),
  googleSearchIndicator: document.getElementById('googleSearchIndicator'),
};

const BOX_COLORS = [
  '#10b981',
  '#ef4444',
  '#3b82f6',
  '#f59e0b',
  '#a855f7',
  '#06b6d4',
  '#ec4899',
  '#84cc16',
  '#f97316',
  '#14b8a6',
  '#6366f1',
  '#eab308',
  '#f43f5e',
  '#22d3ee',
  '#c084fc',
  '#4ade80',
];

const state = {
  stream: null,
  facingMode: 'environment',
  hasServerApiKey: false,
  hasGroqApiKey: false,
  hasGroqStt: false,
  serverModel: 'gemini-3.5-flash-lite',
  pendingUploadImage: null, // { base64, mimeType, dataUrl } when user picks a file
  lastCapturedImage: null,
  lastResult: null,
  selectedItemIndex: 0,
  lastSourceSize: null,
  liveRunning: false,
  lastLiveSignature: null,
  lastLiveScanAt: 0,
  cloudPinnedSignature: null,
  cloudTrackers: [],
  realtimeRafId: null,
  lastRealtimeTick: 0,
  torchOn: false,
  zoomSteps: [],
  zoomStepIndex: 0,
  focusResetTimer: null,
  domainMode: localStorage.getItem(STORAGE_KEYS.domainMode) || 'auto',
  voiceState: 'idle', // 'idle' | 'listening' | 'transcribing' | 'thinking' | 'speaking'
  wakeEnabled: false,
  wakeRecognition: null,
  activeRecorderStop: null,
  voiceAbortRequested: false,
  voiceSessionActive: false,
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
  els.statusDot.classList.remove('ready', 'demo');

  if (demoMode) {
    els.statusBadge.textContent = 'Demo';
    els.statusDot.classList.add('demo');
  } else if (state.hasServerApiKey || state.hasGroqApiKey || apiKey) {
    const vh = els.cameraVideo?.videoHeight || 0;
    const vw = els.cameraVideo?.videoWidth || 0;
    const minSide = Math.min(vw, vh);
    const resTag = minSide >= 1080 ? ' • FHD' : minSide >= 720 ? ' • HD' : '';
    els.statusBadge.textContent = `Sẵn sàng${resTag}`;
    els.statusDot.classList.add('ready');
  } else {
    els.statusBadge.textContent = 'Thiếu Key';
  }
}

async function checkServerHealth() {
  try {
    const res = await fetch('/api/health');
    const data = await res.json();
    state.hasServerApiKey = Boolean(data.hasServerApiKey);
    state.hasGroqApiKey = Boolean(data.hasGroqApiKey);
    state.hasGroqStt = Boolean(data.hasGroqStt || data.hasGroqApiKey);
    if (data.model) state.serverModel = data.model;
  } catch {
    state.hasServerApiKey = false;
    state.hasGroqApiKey = false;
    state.hasGroqStt = false;
  }
  updateStatusBadge();
}

function stopCameraStream() {
  state.torchOn = false;
  state.zoomSteps = [];
  state.zoomStepIndex = 0;
  if (state.focusResetTimer) {
    clearTimeout(state.focusResetTimer);
    state.focusResetTimer = null;
  }
  els.torchBtn.classList.remove('btn-torch-on');
  els.torchBtn.classList.add('hidden');
  if (els.zoomBtn) {
    els.zoomBtn.classList.add('hidden');
    els.zoomBtn.textContent = '1x';
  }
  if (state.stream) {
    for (const track of state.stream.getTracks()) {
      track.stop();
    }
    state.stream = null;
  }
}

function updateTorchSupport(stream) {
  const track = stream?.getVideoTracks?.()[0];
  const caps = track && typeof track.getCapabilities === 'function' ? track.getCapabilities() : null;
  const supported = Boolean(caps && caps.torch);
  els.torchBtn.classList.toggle('hidden', !supported);
  if (!supported) {
    state.torchOn = false;
    els.torchBtn.classList.remove('btn-torch-on');
  }
}

function updateZoomSupport(stream) {
  if (!els.zoomBtn) return;
  const track = stream?.getVideoTracks?.()[0];
  const caps = track && typeof track.getCapabilities === 'function' ? track.getCapabilities() : null;
  const zoomCaps = caps?.zoom;
  if (zoomCaps && typeof zoomCaps.min === 'number' && typeof zoomCaps.max === 'number' && zoomCaps.max > zoomCaps.min) {
    const steps = [Math.max(zoomCaps.min, 1)];
    if (zoomCaps.max >= 2) steps.push(2);
    else steps.push(Number(zoomCaps.max.toFixed(1)));
    if (zoomCaps.max >= 3.5) steps.push(3);
    state.zoomSteps = [...new Set(steps)];
    state.zoomStepIndex = 0;
    els.zoomBtn.textContent = `${state.zoomSteps[0]}x`;
    els.zoomBtn.classList.remove('hidden');
  } else {
    state.zoomSteps = [];
    state.zoomStepIndex = 0;
    els.zoomBtn.classList.add('hidden');
  }
}

async function cycleCameraZoom() {
  const track = state.stream?.getVideoTracks?.()[0];
  if (!track || state.zoomSteps.length < 2) return;
  state.zoomStepIndex = (state.zoomStepIndex + 1) % state.zoomSteps.length;
  const nextZoom = state.zoomSteps[state.zoomStepIndex];
  try {
    await track.applyConstraints({ advanced: [{ zoom: nextZoom }] });
    els.zoomBtn.textContent = `${nextZoom}x`;
  } catch {
    state.zoomStepIndex = 0;
    els.zoomBtn.textContent = `${state.zoomSteps[0]}x`;
  }
}

async function enhanceVideoTrackQuality(stream) {
  const track = stream?.getVideoTracks?.()[0];
  if (!track || typeof track.applyConstraints !== 'function') return;
  const caps = typeof track.getCapabilities === 'function' ? track.getCapabilities() : {};
  const settings = typeof track.getSettings === 'function' ? track.getSettings() : {};

  // Step resolution up to Full HD / 2K if the sensor supports higher detail than initial stream
  try {
    const maxW = caps?.width?.max || 1920;
    const maxH = caps?.height?.max || 1440;
    if ((settings.height || 0) < 1080 && maxH >= 1080) {
      await track.applyConstraints({
        width: { ideal: Math.min(2560, maxW) },
        height: { ideal: Math.min(1440, maxH) },
        frameRate: { ideal: 30 },
      });
    }
  } catch {
    // Keep base high-res stream when device strictly locks initial dimensions
  }

  // Enable continuous autofocus, auto exposure & white balance where hardware supports them
  const adv = {};
  if (Array.isArray(caps?.focusMode) && caps.focusMode.includes('continuous')) {
    adv.focusMode = 'continuous';
  }
  if (Array.isArray(caps?.exposureMode) && caps.exposureMode.includes('continuous')) {
    adv.exposureMode = 'continuous';
  }
  if (Array.isArray(caps?.whiteBalanceMode) && caps.whiteBalanceMode.includes('continuous')) {
    adv.whiteBalanceMode = 'continuous';
  }
  if (Object.keys(adv).length > 0) {
    try {
      await track.applyConstraints({ advanced: [adv] });
    } catch {
      // Ignore partial constraint rejection
    }
  }
}

function showFocusRingAt(clientX, clientY) {
  if (!els.focusRing) return;
  const rect = els.cameraVideo.getBoundingClientRect();
  const x = clientX - rect.left;
  const y = clientY - rect.top;
  els.focusRing.style.left = `${x}px`;
  els.focusRing.style.top = `${y}px`;
  els.focusRing.classList.remove('hidden');
  els.focusRing.style.animation = 'none';
  void els.focusRing.offsetWidth;
  els.focusRing.style.animation = '';
  setTimeout(() => {
    els.focusRing?.classList.add('hidden');
  }, 850);
}

async function triggerTapFocus(clientX, clientY) {
  const track = state.stream?.getVideoTracks?.()[0];
  if (!track || els.cameraVideo.classList.contains('hidden')) return;
  showFocusRingAt(clientX, clientY);

  const caps = typeof track.getCapabilities === 'function' ? track.getCapabilities() : {};
  const rect = els.cameraVideo.getBoundingClientRect();
  const nx = Math.max(0, Math.min(1, (clientX - rect.left) / Math.max(1, rect.width)));
  const ny = Math.max(0, Math.min(1, (clientY - rect.top) / Math.max(1, rect.height)));

  const focusStep = {};
  if (Array.isArray(caps?.focusMode) && caps.focusMode.includes('single-shot')) {
    focusStep.focusMode = 'single-shot';
  }
  if (caps?.pointsOfInterest) {
    focusStep.pointsOfInterest = [{ x: nx, y: ny }];
  }
  if (Object.keys(focusStep).length === 0) return;

  try {
    await track.applyConstraints({ advanced: [focusStep] });
    if (Array.isArray(caps?.focusMode) && caps.focusMode.includes('continuous')) {
      if (state.focusResetTimer) clearTimeout(state.focusResetTimer);
      state.focusResetTimer = setTimeout(() => {
        track.applyConstraints({ advanced: [{ focusMode: 'continuous' }] }).catch(() => {});
      }, 1200);
    }
  } catch {
    // Some cameras ignore manual tap focus while staying on continuous autofocus
  }
}

async function toggleTorch() {
  const track = state.stream?.getVideoTracks?.()[0];
  if (!track) return;
  const next = !state.torchOn;
  try {
    await track.applyConstraints({ advanced: [{ torch: next }] });
    state.torchOn = next;
    els.torchBtn.classList.toggle('btn-torch-on', next);
    els.torchBtn.textContent = next ? 'Tắt Flash' : 'Flash';
  } catch {
    showError('Thiết bị hoặc trình duyệt này không hỗ trợ bật đèn Flash.');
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
        width: { ideal: 1920 },
        height: { ideal: 1080 },
        frameRate: { ideal: 30 },
      },
      audio: false,
    });
    state.stream = stream;
    await enhanceVideoTrackQuality(stream);
    updateTorchSupport(stream);
    updateZoomSupport(stream);
    els.cameraVideo.srcObject = stream;
    els.cameraVideo.onloadedmetadata = () => updateStatusBadge();
    els.cameraVideo.play().catch(() => {});
    els.cameraVideo.classList.remove('hidden');
    els.cameraPlaceholder.classList.add('hidden');
    els.scanBtn.disabled = false;
    if (window.RealtimeVision) {
      window.RealtimeVision.initRealtimeDetector();
    }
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
  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  drawFn(ctx, targetWidth, targetHeight);

  const dataUrl = canvas.toDataURL('image/jpeg', quality);
  const base64 = dataUrl.split(',')[1];
  return { base64, mimeType: 'image/jpeg', dataUrl, width: targetWidth, height: targetHeight };
}

function captureLiveVideoFrame(fastMode, maxDimOverride, qualityOverride) {
  const video = els.cameraVideo;
  if (!video.videoWidth || !video.videoHeight) {
    throw new Error('Camera chưa sẵn sàng.');
  }
  const maxDim = maxDimOverride || (fastMode ? FAST_IMAGE_DIM : MAX_IMAGE_DIM);
  const quality = qualityOverride || (fastMode ? 0.72 : 0.9);
  return resizeCanvasFromSource(
    video.videoWidth,
    video.videoHeight,
    (ctx, w, h) => ctx.drawImage(video, 0, 0, w, h),
    { maxDim, quality }
  );
}

async function captureCurrentFrame(_fastMode) {
  if (state.pendingUploadImage) {
    return state.pendingUploadImage;
  }
  const video = els.cameraVideo;
  if (!video.videoWidth || !video.videoHeight) {
    throw new Error('Camera chưa sẵn sàng. Hãy bật camera hoặc tải ảnh lên.');
  }

  let captured = null;
  const track = state.stream?.getVideoTracks?.()[0];
  if ('ImageCapture' in window && track && track.readyState === 'live') {
    try {
      const grabber = new window.ImageCapture(track);
      const photoBlob = await Promise.race([grabber.takePhoto(), sleep(1400).then(() => null)]);
      if (photoBlob && typeof createImageBitmap === 'function') {
        const bitmap = await createImageBitmap(photoBlob);
        try {
          captured = resizeCanvasFromSource(
            bitmap.width,
            bitmap.height,
            (ctx, w, h) => ctx.drawImage(bitmap, 0, 0, w, h),
            { maxDim: MAX_IMAGE_DIM, quality: 0.9 }
          );
        } finally {
          bitmap.close?.();
        }
      }
    } catch {
      // Fallback cleanly to high-res video frame capture
    }
  }

  if (!captured) {
    captured = captureLiveVideoFrame(false, MAX_IMAGE_DIM, 0.9);
  }
  state.lastSourceSize = { width: captured.width, height: captured.height };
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

function clearBoundingBoxes() {
  els.boxesOverlay.innerHTML = '';
}

function getActiveMediaDimensions() {
  if (!els.capturedPreview.classList.contains('hidden') && els.capturedPreview.naturalWidth) {
    return { width: els.capturedPreview.naturalWidth, height: els.capturedPreview.naturalHeight };
  }
  if (!els.cameraVideo.classList.contains('hidden') && els.cameraVideo.videoWidth) {
    return { width: els.cameraVideo.videoWidth, height: els.cameraVideo.videoHeight };
  }
  return state.lastSourceSize;
}

function isStudyGradedItem(item) {
  return Boolean(
    item &&
      (item.gradeStatus === 'correct' ||
        item.gradeStatus === 'wrong' ||
        item.gradeStatus === 'solved')
  );
}

function getGradeStyleMeta(item) {
  if (!item) return null;
  if (item.gradeStatus === 'correct') {
    return { cls: 'grade-correct', color: '#22c55e', badgeText: '✓ ĐÚNG' };
  }
  if (item.gradeStatus === 'wrong') {
    return { cls: 'grade-wrong', color: '#ef4444', badgeText: '✗ SAI' };
  }
  if (item.gradeStatus === 'solved') {
    return { cls: 'grade-solved', color: '#10b981', badgeText: '✓ ĐÁP ÁN' };
  }
  return null;
}

function formatCompactBadgeAnswer(raw) {
  const s = String(raw || '').trim();
  if (!s) return '';
  // Multiple-choice like "B. had been arranged" -> "B"
  const mcMatch = /^([A-D])(?=[.)\s:-]|$)/i.exec(s);
  if (mcMatch && s.length > 4) {
    return mcMatch[1].toUpperCase();
  }
  return s.length > 15 ? `${s.slice(0, 14)}…` : s;
}

function isToxicItem(item) {
  if (!item) return false;
  const st = String(item.edibilityStatus || '').toLowerCase();
  return st === 'deadly' || st === 'toxic' || Number(item.toxicityPercent || 0) >= 25;
}

function isRichStudyOverlay(item) {
  if (!item || !isStudyGradedItem(item)) return false;
  if (item.gradeStatus === 'wrong') return true;
  const ans = String(item.correctAnswer || '').trim();
  const how = String(item.howToUse || '').trim();
  const steps = Array.isArray(item.solutionSteps) ? item.solutionSteps : [];
  if (steps.length >= 2) return true;
  if (how.length > 48 && ans.length > 18) return true;
  if (how.length > 90 && !/^[A-D](?:[.\s:-]|$)/i.test(ans)) return true;
  return ans.length > 26;
}

function isRichNatureItem(item) {
  if (!item || isStudyGradedItem(item)) return false;
  const st = String(item.edibilityStatus || '').toLowerCase();
  return (
    isToxicItem(item) ||
    Boolean(item.medicinal) ||
    (Array.isArray(item.treatsDiseases) && item.treatsDiseases.length > 0) ||
    (Array.isArray(item.suggestedDishes) && item.suggestedDishes.length > 0) ||
    st === 'safe' ||
    st === 'caution'
  );
}

function renderBoundingBoxes() {
  clearBoundingBoxes();
  const result = state.lastResult;
  const items = result && Array.isArray(result.items) ? result.items : [];
  if (items.length === 0) return;

  const containerW = els.boxesOverlay.clientWidth;
  const containerH = els.boxesOverlay.clientHeight;
  const src = getActiveMediaDimensions();
  if (!containerW || !containerH || !src || !src.width || !src.height) return;

  const scale = Math.max(containerW / src.width, containerH / src.height);
  const renderedW = src.width * scale;
  const renderedH = src.height * scale;
  const offsetX = (containerW - renderedW) / 2;
  const offsetY = (containerH - renderedH) / 2;

  const placedLabels = [];
  const minLabelY = 52;
  const denseMode = items.length >= 5;

  items.forEach((item, idx) => {
    if (!Array.isArray(item.box_2d) || item.box_2d.length !== 4) return;
    const [ymin, xmin, ymax, xmax] = item.box_2d;

    const rawLeft = (xmin / 1000) * renderedW + offsetX;
    const rawTop = (ymin / 1000) * renderedH + offsetY;
    const rawRight = (xmax / 1000) * renderedW + offsetX;
    const rawBottom = (ymax / 1000) * renderedH + offsetY;

    const left = Math.max(3, rawLeft);
    const top = Math.max(3, rawTop);
    const right = Math.min(containerW - 3, rawRight);
    const bottom = Math.min(containerH - 3, rawBottom);
    const width = right - left;
    const height = bottom - top;
    if (width < 10 || height < 10) return;

    const toxic = isToxicItem(item);
    const gradeMeta = toxic ? null : getGradeStyleMeta(item);
    const color = toxic ? '#ef4444' : (gradeMeta ? gradeMeta.color : BOX_COLORS[idx % BOX_COLORS.length]);
    const isSelected = idx === state.selectedItemIndex;
    const isStudy = Boolean(gradeMeta);
    const richStudy = isStudy && isRichStudyOverlay(item);
    const richNature = !toxic && !isStudy && isRichNatureItem(item);

    const boxBtn = document.createElement('button');
    boxBtn.type = 'button';
    boxBtn.className =
      'bbox-item' +
      (toxic ? ' toxic-danger' : gradeMeta ? ` ${gradeMeta.cls}` : '') +
      (isSelected ? ' selected' : '');
    boxBtn.style.setProperty('--box-color', color);
    boxBtn.style.left = `${left}px`;
    boxBtn.style.top = `${top}px`;
    boxBtn.style.width = `${width}px`;
    boxBtn.style.height = `${height}px`;
    boxBtn.title = `#${item.index || idx + 1} ${item.objectName}`;
    boxBtn.addEventListener('click', () => selectDetectedItem(idx));
    els.boxesOverlay.appendChild(boxBtn);

    const labelBtn = document.createElement('button');
    labelBtn.type = 'button';
    labelBtn.className =
      'bbox-label' +
      (toxic
        ? ' toxic-danger'
        : richNature
          ? ' study-essay-box grade-solved'
          : richStudy
            ? ` study-essay-box ${gradeMeta.cls}`
            : gradeMeta
              ? ` study-badge ${gradeMeta.cls}`
              : denseMode
                ? ' compact'
                : '') +
      (isSelected ? ' selected' : '');
    labelBtn.style.setProperty('--box-color', color);

    if (toxic) {
      const pct = Number(item.toxicityPercent || 85);
      const tox = item.toxinName ? ` (${item.toxinName})` : '';
      const warn = item.safetyNotes || item.shortUse || '';
      const tDiv = document.createElement('div');
      tDiv.className = 'study-essay-title';
      tDiv.textContent = `☠ ${item.objectName} • KHÔNG ĂN ĐƯỢC • Độc tố ${pct}%${tox}`;
      labelBtn.appendChild(tDiv);
      if (warn) {
        const wDiv = document.createElement('div');
        wDiv.className = 'study-essay-body';
        wDiv.textContent = warn;
        labelBtn.appendChild(wDiv);
      }
    } else if (richNature) {
      const pct = Number(item.toxicityPercent || 0);
      const st = String(item.edibilityStatus || '').toLowerCase();
      const titleDiv = document.createElement('div');
      titleDiv.className = 'study-essay-title';
      titleDiv.textContent = `#${item.index || idx + 1} ${item.objectName}`;
      labelBtn.appendChild(titleDiv);

      const lines = [
        st === 'caution'
          ? `⚠ Cần sơ chế kỹ • Độc tính ${pct}%`
          : `✅ An toàn • Độc tính ${pct}%`,
      ];
      const diseases = Array.isArray(item.treatsDiseases) ? item.treatsDiseases : [];
      if (diseases.length > 0) {
        lines.push(`💊 Làm thuốc: ${diseases.slice(0, 3).join(' • ')}`);
      } else if (item.medicinal) {
        lines.push('💊 Có thể dùng làm dược liệu');
      }
      if (item.partsUsed || item.activeCompounds) {
        lines.push(`🌿 ${[item.partsUsed, item.activeCompounds].filter(Boolean).join(' • ')}`);
      }
      const dishes = Array.isArray(item.suggestedDishes) ? item.suggestedDishes : [];
      if (dishes.length > 0) {
        lines.push(`🍳 Món ăn: ${dishes.slice(0, 3).join(', ')}`);
      }
      const bodyDiv = document.createElement('div');
      bodyDiv.className = 'study-essay-body';
      bodyDiv.textContent = lines.join('\n');
      labelBtn.appendChild(bodyDiv);
    } else if (richStudy) {
      const qLabel = item.questionLabel || `#${item.index || idx + 1}`;
      const chosenPart = item.studentAnswer ? `Chọn ${item.studentAnswer} (Sai) → ` : 'SAI → ';
      const titleDiv = document.createElement('div');
      titleDiv.className = 'study-essay-title';
      titleDiv.textContent =
        item.gradeStatus === 'wrong'
          ? `${qLabel} ✗ ${chosenPart}Đáp án: ${item.correctAnswer || item.objectName}`
          : `${qLabel} ✓ ${item.correctAnswer || item.objectName}`;
      labelBtn.appendChild(titleDiv);

      const bodyLines = [];
      if (item.gradeStatus === 'wrong') {
        const reason = item.wrongReason || item.shortUse || '';
        if (reason) bodyLines.push(`Sai ở đâu: ${reason}`);
      }
      if (Array.isArray(item.solutionSteps) && item.solutionSteps.length > 0) {
        item.solutionSteps.forEach((st) => {
          bodyLines.push(`${st.title}: ${st.detail}`);
        });
      } else if (item.howToUse && item.howToUse !== item.wrongReason) {
        bodyLines.push(item.howToUse);
      }
      if (bodyLines.length > 0) {
        const bodyDiv = document.createElement('div');
        bodyDiv.className = 'study-essay-body';
        bodyDiv.textContent = bodyLines.join('\n');
        labelBtn.appendChild(bodyDiv);
      }
    } else if (gradeMeta) {
      const qShort = (item.questionLabel || `${item.index || idx + 1}`)
        .replace(/^Câu\s+/i, '')
        .trim();
      const mainSpan = document.createElement('span');
      mainSpan.className = 'study-badge-main';

      if (item.gradeStatus === 'wrong') {
        const stu = formatCompactBadgeAnswer(item.studentAnswer);
        const cor = formatCompactBadgeAnswer(item.correctAnswer);
        const arrow = cor ? (stu ? `${stu}→${cor}` : cor) : stu;
        mainSpan.textContent = arrow ? `${qShort} ✗ ${arrow}` : `${qShort} ✗`;
        labelBtn.appendChild(mainSpan);
      } else if (item.gradeStatus === 'correct') {
        const ans = formatCompactBadgeAnswer(item.correctAnswer || item.studentAnswer || item.objectName);
        mainSpan.textContent = ans ? `${qShort} ✓ ${ans}` : `${qShort} ✓`;
        labelBtn.appendChild(mainSpan);
      } else {
        const ans = formatCompactBadgeAnswer(item.correctAnswer || item.objectName);
        mainSpan.textContent = ans ? `${qShort} ✓ ${ans}` : `${qShort} ✓`;
        labelBtn.appendChild(mainSpan);
      }
      labelBtn.title = `${item.questionLabel || `#${idx + 1}`}: ${item.correctAnswer || item.objectName}`;
    } else {
      const dishes = Array.isArray(item.suggestedDishes) ? item.suggestedDishes : [];
      if (dishes.length > 0) {
        labelBtn.textContent = `#${item.index || idx + 1} ${item.objectName} • 🍳 ${dishes.slice(0, 2).join(', ')}`;
      } else {
        const scorePart = !denseMode && item.confidenceScore ? ` ${item.confidenceScore}%` : '';
        labelBtn.textContent = `#${item.index || idx + 1} ${item.objectName}${scorePart}`;
      }
    }

    labelBtn.style.left = '8px';
    labelBtn.style.top = `${minLabelY}px`;
    labelBtn.addEventListener('click', () => selectDetectedItem(idx));
    els.boxesOverlay.appendChild(labelBtn);

    const rect = labelBtn.getBoundingClientRect();
    const measuredW = Math.ceil(rect.width) || (richStudy ? 240 : isStudy ? 96 : 140);
    const measuredH = Math.ceil(rect.height) || (richStudy ? 80 : 22);
    const maxSafeX = Math.max(8, containerW - measuredW - 8);
    const maxSafeTop = Math.max(minLabelY, containerH - 128 - measuredH);

    // Rich essay/math boxes sit directly over the question; compact multiple-choice chips hug right edge
    const preferredX = richStudy
      ? Math.max(8, Math.min(maxSafeX, left + 4))
      : isStudy
        ? Math.max(8, Math.min(maxSafeX, right - measuredW - 4))
        : Math.max(8, Math.min(maxSafeX, left));
    const preferredY = richStudy
      ? Math.max(minLabelY, Math.min(maxSafeTop, top + 6))
      : isStudy
        ? Math.max(minLabelY, Math.min(maxSafeTop, top + 2))
        : top - measuredH - 4 >= minLabelY
          ? top - measuredH - 4
          : bottom + 4 <= maxSafeTop
            ? bottom + 4
            : top + 4;

    const overlapArea = (x, y) => {
      let area = 0;
      for (const prev of placedLabels) {
        const ix = Math.max(0, Math.min(x + measuredW, prev.right) - Math.max(x, prev.left));
        const iy = Math.max(0, Math.min(y + measuredH, prev.bottom) - Math.max(y, prev.top));
        area += ix * iy;
      }
      return area;
    };

    const candidates = isStudy
      ? [
          [preferredX, preferredY],
          [Math.min(maxSafeX, right + 4), top + 2],
          [Math.max(8, left), top - measuredH - 3],
          [Math.max(8, right - measuredW - 4), bottom + 2],
          [Math.max(8, left), top + 2],
          [Math.max(8, preferredX - measuredW - 8), top + 2],
        ]
      : [
          [preferredX, preferredY],
          [preferredX, top + 4],
          [Math.min(maxSafeX, right - measuredW), preferredY],
          [preferredX, bottom + 4],
        ];

    let labelX = Math.max(8, Math.min(maxSafeX, preferredX));
    let labelY = Math.max(minLabelY, Math.min(maxSafeTop, preferredY));
    let bestArea = Infinity;
    for (const [cx, cy] of candidates) {
      const clampedX = Math.max(8, Math.min(maxSafeX, cx));
      const clampedY = Math.max(minLabelY, Math.min(maxSafeTop, cy));
      const area = overlapArea(clampedX, clampedY);
      if (area < bestArea) {
        bestArea = area;
        labelX = clampedX;
        labelY = clampedY;
        if (area === 0) break;
      }
    }

    placedLabels.push({
      left: labelX - 2,
      right: labelX + measuredW + 2,
      top: labelY - 2,
      bottom: labelY + measuredH + 2,
    });
    labelBtn.style.left = `${labelX}px`;
    labelBtn.style.top = `${labelY}px`;
  });
}

function renderStudyGradeBanner(item) {
  const banner = els.studyGradeBanner;
  if (!banner) return;
  const gradeMeta = getGradeStyleMeta(item);
  if (!gradeMeta) {
    banner.className = 'study-grade-banner hidden';
    banner.innerHTML = '';
    return;
  }

  banner.className = `study-grade-banner ${gradeMeta.cls}`;
  banner.innerHTML = '';

  const verdict = document.createElement('div');
  verdict.className = 'study-grade-verdict';
  const labelTitle = item.questionLabel ? `${item.questionLabel}: ` : '';
  if (item.gradeStatus === 'correct') {
    verdict.textContent = `${labelTitle}✓ BÀI LÀM ĐÚNG`;
  } else if (item.gradeStatus === 'wrong') {
    verdict.textContent = `${labelTitle}✗ BÀI LÀM SAI`;
  } else {
    verdict.textContent = `${labelTitle}✓ ĐÁP ÁN CHÍNH XÁC`;
  }
  banner.appendChild(verdict);

  if (item.studentAnswer) {
    const stuLine = document.createElement('div');
    stuLine.className = 'study-grade-line';
    stuLine.textContent = 'Bài làm nhận diện: ';
    const stuVal = document.createElement('span');
    stuVal.className = item.gradeStatus === 'wrong' ? 'study-ans-bad' : 'study-ans-good';
    stuVal.textContent = item.studentAnswer;
    stuLine.appendChild(stuVal);
    banner.appendChild(stuLine);
  }

  if (item.correctAnswer) {
    const corLine = document.createElement('div');
    corLine.className = 'study-grade-line';
    corLine.textContent = 'Đáp án đúng: ';
    const corVal = document.createElement('span');
    corVal.className = 'study-ans-good';
    corVal.textContent = item.correctAnswer;
    corLine.appendChild(corVal);
    banner.appendChild(corLine);
  }

  if (item.gradeStatus === 'wrong' && (item.wrongReason || item.shortUse)) {
    const errLine = document.createElement('div');
    errLine.className = 'study-grade-line';
    errLine.textContent = 'Sai ở đâu: ';
    const errVal = document.createElement('span');
    errVal.className = 'study-ans-bad';
    errVal.textContent = item.wrongReason || item.shortUse;
    errLine.appendChild(errVal);
    banner.appendChild(errLine);
  }
}

function renderStudyScorecard(result) {
  const card = els.studyScorecard;
  if (!card) return;
  const items = Array.isArray(result?.items) ? result.items : [];
  const graded = items.filter(isStudyGradedItem);
  if (graded.length === 0) {
    card.classList.add('hidden');
    card.innerHTML = '';
    return;
  }
  const ok = graded.filter((it) => it.gradeStatus === 'correct').length;
  const wrong = graded.filter((it) => it.gradeStatus === 'wrong').length;
  const solved = graded.filter((it) => it.gradeStatus === 'solved').length;
  const checkedTotal = ok + wrong;
  const pct = checkedTotal > 0 ? Math.round((ok / checkedTotal) * 100) : 100;

  card.classList.remove('hidden');
  card.innerHTML = '';

  const topRow = document.createElement('div');
  topRow.className = 'study-scorecard-top';
  const leftTxt = document.createElement('span');
  leftTxt.textContent = checkedTotal > 0
    ? `Kết quả: ${ok} Đúng • ${wrong} Sai`
    : `Đã giải ${solved} bài tập`;
  const rightTxt = document.createElement('span');
  rightTxt.style.color = checkedTotal > 0 && pct < 60 ? '#fca5a5' : '#6ee7b7';
  rightTxt.textContent = checkedTotal > 0 ? `${pct}% (${((ok / checkedTotal) * 10).toFixed(1)}/10)` : 'Hoàn tất';
  topRow.appendChild(leftTxt);
  topRow.appendChild(rightTxt);
  card.appendChild(topRow);

  if (checkedTotal > 0) {
    const bar = document.createElement('div');
    bar.className = 'study-score-bar';
    const fill = document.createElement('div');
    fill.className = 'study-score-fill';
    fill.style.width = `${pct}%`;
    bar.appendChild(fill);
    card.appendChild(bar);
  }

  const chips = document.createElement('div');
  chips.className = 'study-quick-chips';
  items.forEach((it, idx) => {
    const chip = document.createElement('button');
    chip.type = 'button';
    const cls = it.gradeStatus === 'wrong' ? ' bad' : it.isStudyGraded ? ' good' : '';
    chip.className = `study-jump-chip${cls}${idx === state.selectedItemIndex ? ' active' : ''}`;
    const q = (it.questionLabel || `#${idx + 1}`).replace(/^Câu\s+/i, 'C');
    const icon = it.gradeStatus === 'wrong' ? '✗' : it.gradeStatus ? '✓' : '';
    chip.textContent = `${q} ${icon}`.trim();
    chip.addEventListener('click', () => selectDetectedItem(idx, true));
    chips.appendChild(chip);
  });
  card.appendChild(chips);
}

function renderStudyVisualBlock(active, fallbackResult) {
  const visual = active?.studyVisual || fallbackResult?.studyVisual || null;
  if (!els.studyVisualBlock || !window.StudyVisual || !visual) {
    els.studyVisualBlock?.classList.add('hidden');
    return;
  }
  const svg = window.StudyVisual.renderStudyVisualSvg(visual);
  if (!svg) {
    els.studyVisualBlock.classList.add('hidden');
    return;
  }
  els.studyVisualBlock.classList.remove('hidden');
  els.studyVisualTitle.textContent = visual.title || 'Minh họa khoa học';
  if (visual.subtitle) {
    els.studyVisualSubtitle.textContent = visual.subtitle;
    els.studyVisualSubtitle.classList.remove('hidden');
  } else {
    els.studyVisualSubtitle.classList.add('hidden');
  }
  els.studyVisualCanvas.innerHTML = svg;

  if (visual.type === 'function_plot' && Array.isArray(visual.functions) && visual.functions.length > 0) {
    els.studyVisualLegend.innerHTML = '';
    const palette = ['#10b981', '#38bdf8', '#f59e0b', '#a855f7', '#fb7185'];
    visual.functions.forEach((f, idx) => {
      const pill = document.createElement('span');
      pill.className = 'legend-pill';
      const dot = document.createElement('span');
      dot.className = 'legend-dot';
      dot.style.background = f.color || palette[idx % palette.length];
      const lbl = document.createElement('span');
      lbl.textContent = f.label || f.expr;
      pill.appendChild(dot);
      pill.appendChild(lbl);
      els.studyVisualLegend.appendChild(pill);
    });
    els.studyVisualLegend.classList.remove('hidden');
  } else {
    els.studyVisualLegend.classList.add('hidden');
  }
}

function renderNatureToxicityBanner(active, fallbackResult) {
  const banner = els.natureToxicityBanner;
  if (!banner) return;
  const target = isToxicItem(active) ? active : isToxicItem(fallbackResult) ? fallbackResult : null;
  if (!target) {
    const safeItem = isRichNatureItem(active) ? active : isRichNatureItem(fallbackResult) ? fallbackResult : null;
    if (!safeItem) {
      banner.classList.add('hidden');
      banner.innerHTML = '';
      return;
    }
    const pct = Number(safeItem.toxicityPercent || 0);
    const diseases = Array.isArray(safeItem.treatsDiseases) ? safeItem.treatsDiseases : [];
    banner.classList.remove('hidden');
    banner.style.borderColor = '#34d399';
    banner.style.background = 'rgba(5, 46, 22, 0.72)';
    banner.innerHTML = '';
    const titleDiv = document.createElement('div');
    titleDiv.className = 'nature-toxicity-title';
    titleDiv.style.color = '#6ee7b7';
    titleDiv.textContent = `✅ Độc tính: ${pct}% • ${safeItem.medicinal ? 'Có thể làm thuốc' : 'Thực phẩm / Cây xanh'}`;
    banner.appendChild(titleDiv);
    if (diseases.length > 0) {
      const medDiv = document.createElement('div');
      medDiv.style.color = '#a7f3d0';
      medDiv.textContent = `💊 Hỗ trợ chữa: ${diseases.join(' • ')}`;
      banner.appendChild(medDiv);
    }
    if (safeItem.partsUsed || safeItem.activeCompounds) {
      const pDiv = document.createElement('div');
      pDiv.style.color = '#e2e8f0';
      pDiv.textContent = `🌿 ${[safeItem.partsUsed, safeItem.activeCompounds].filter(Boolean).join(' • ')}`;
      banner.appendChild(pDiv);
    }
    return;
  }
  const pct = Number(target.toxicityPercent || 85);
  const isDeadly = String(target.edibilityStatus || '').toLowerCase() === 'deadly' || pct >= 65;
  banner.classList.remove('hidden');
  banner.style.borderColor = '';
  banner.style.background = '';
  banner.innerHTML = '';

  const titleDiv = document.createElement('div');
  titleDiv.className = 'nature-toxicity-title';
  titleDiv.textContent = isDeadly
    ? `☠ CẢNH BÁO ĐỘC TỐ CHẾT NGƯỜI — KHÔNG ĂN ĐƯỢC (${pct}%)`
    : `⚠ CẢNH BÁO CÓ ĐỘC TỐ — KHÔNG NÊN ĂN (${pct}%)`;
  banner.appendChild(titleDiv);

  if (target.toxinName) {
    const toxinDiv = document.createElement('div');
    toxinDiv.textContent = `Chất độc chính: ${target.toxinName}`;
    banner.appendChild(toxinDiv);
  }
}

function renderSelectedItemDetails(item, fallbackResult, meta) {
  const active = item || fallbackResult;
  els.resDomain.textContent = fallbackResult.detectedDomain || 'Đa lĩnh vực';
  els.resCategory.textContent = active.category || 'Đối tượng';
  const confText = active.confidenceScore
    ? `${active.confidence || 'Cao'} (${active.confidenceScore}%)`
    : active.confidence || 'Trung bình';
  els.resConfidence.textContent = `Độ chắc chắn: ${confText}`;
  els.resMode.textContent = meta.mode === 'demo' ? 'Demo' : meta.model;

  const prefix = item && fallbackResult.items && fallbackResult.items.length > 1
    ? `#${item.index} `
    : '';
  els.resObjectName.textContent = `${prefix}${active.objectName || 'Không xác định'}`;
  els.resSummary.textContent =
    item && fallbackResult.summary && fallbackResult.items.length > 1
      ? `${item.shortUse ? item.shortUse + ' — ' : ''}${fallbackResult.summary}`
      : fallbackResult.summary || active.shortUse || '';

  renderStudyScorecard(fallbackResult);
  renderStudyGradeBanner(item);
  renderNatureToxicityBanner(active, fallbackResult);
  renderStudyVisualBlock(item, fallbackResult);

  const dishes = Array.isArray(active.suggestedDishes) && active.suggestedDishes.length > 0
    ? active.suggestedDishes
    : Array.isArray(fallbackResult.suggestedDishes) ? fallbackResult.suggestedDishes : [];
  if (els.suggestedDishesBlock && dishes.length > 0 && !isToxicItem(active)) {
    els.suggestedDishesBlock.classList.remove('hidden');
    els.resSuggestedDishes.innerHTML = '';
    dishes.forEach((d) => {
      const li = document.createElement('li');
      li.textContent = d;
      els.resSuggestedDishes.appendChild(li);
    });
  } else {
    els.suggestedDishesBlock?.classList.add('hidden');
  }

  const formulas = Array.isArray(active.formulas) && active.formulas.length > 0
    ? active.formulas
    : Array.isArray(fallbackResult.formulas) ? fallbackResult.formulas : [];
  if (els.formulasBlock && formulas.length > 0) {
    els.formulasBlock.classList.remove('hidden');
    els.resFormulas.innerHTML = '';
    formulas.forEach((f) => {
      const span = document.createElement('span');
      span.className = 'formula-chip';
      span.textContent = f;
      els.resFormulas.appendChild(span);
    });
  } else {
    els.formulasBlock?.classList.add('hidden');
  }

  const steps = Array.isArray(active.solutionSteps) && active.solutionSteps.length > 0
    ? active.solutionSteps
    : Array.isArray(fallbackResult.solutionSteps) ? fallbackResult.solutionSteps : [];
  if (els.stepsBlock && steps.length > 0) {
    els.stepsBlock.classList.remove('hidden');
    els.resStepsList.innerHTML = '';
    steps.forEach((s) => {
      const li = document.createElement('li');
      li.className = 'solution-step-item';
      const titleDiv = document.createElement('div');
      titleDiv.className = 'solution-step-title';
      titleDiv.textContent = s.title || 'Bước giải';
      const detailDiv = document.createElement('div');
      detailDiv.className = 'solution-step-detail';
      detailDiv.textContent = s.detail || '';
      li.appendChild(titleDiv);
      if (s.detail) li.appendChild(detailDiv);
      els.resStepsList.appendChild(li);
    });
  } else {
    els.stepsBlock?.classList.add('hidden');
  }

  const extracted = active.extractedText || fallbackResult.extractedText || '';
  if (extracted) {
    els.extractedTextBlock.classList.remove('hidden');
    els.resExtractedText.textContent = extracted;
  } else {
    els.extractedTextBlock.classList.add('hidden');
  }

  els.resUses.innerHTML = '';
  const uses = Array.isArray(active.uses) && active.uses.length > 0
    ? active.uses
    : ['Chưa có thông tin cụ thể.'];
  for (const useText of uses) {
    const li = document.createElement('li');
    li.textContent = useText;
    els.resUses.appendChild(li);
  }

  if (active.howToUse) {
    els.howToUseBlock.classList.remove('hidden');
    els.resHowToUse.textContent = active.howToUse;
  } else {
    els.howToUseBlock.classList.add('hidden');
  }

  const insights = active.proInsights || fallbackResult.proInsights || '';
  if (insights) {
    els.proInsightsBlock.classList.remove('hidden');
    els.resProInsights.textContent = insights;
  } else {
    els.proInsightsBlock.classList.add('hidden');
  }

  if (active.safetyNotes) {
    els.safetyBlock.classList.remove('hidden');
    els.resSafety.textContent = active.safetyNotes;
  } else {
    els.safetyBlock.classList.add('hidden');
  }
}

function renderDetectedItemsList(result) {
  const items = Array.isArray(result.items) ? result.items : [];
  els.detectedItemsList.innerHTML = '';

  if (items.length === 0) {
    els.detectedItemsSection.classList.add('hidden');
    return;
  }

  els.detectedItemsSection.classList.remove('hidden');
  const gradedCount = items.filter(isStudyGradedItem).length;
  els.detectedCountLabel.textContent =
    gradedCount > 0
      ? `Đã giải ${items.length} câu`
      : `Đã liệt kê đầy đủ ${items.length} đối tượng`;

  items.forEach((item, idx) => {
    const gradeMeta = getGradeStyleMeta(item);
    const color = gradeMeta ? gradeMeta.color : BOX_COLORS[idx % BOX_COLORS.length];
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className =
      'detected-item-btn' +
      (gradeMeta ? ` ${gradeMeta.cls}` : '') +
      (idx === state.selectedItemIndex ? ' selected' : '');
    btn.style.setProperty('--item-color', color);

    const numBadge = document.createElement('span');
    numBadge.className = 'item-num-badge';
    numBadge.textContent = item.questionLabel || `#${item.index || idx + 1}`;

    const body = document.createElement('div');
    body.className = 'item-btn-body';

    const topRow = document.createElement('div');
    topRow.className = 'item-btn-top';

    const nameSpan = document.createElement('span');
    nameSpan.className = 'item-btn-name';
    nameSpan.textContent = gradeMeta
      ? item.correctAnswer || item.objectName || `Câu #${idx + 1}`
      : item.objectName || `Đồ vật #${idx + 1}`;

    const scoreSpan = document.createElement('span');
    scoreSpan.className =
      'item-btn-score' +
      (gradeMeta
        ? item.gradeStatus === 'wrong'
          ? ' study-ans-bad'
          : ' study-ans-good'
        : '');
    scoreSpan.textContent = gradeMeta
      ? gradeMeta.badgeText
      : item.confidenceScore
        ? `${item.confidenceScore}%`
        : item.category || '';

    topRow.appendChild(nameSpan);
    topRow.appendChild(scoreSpan);

    const useDiv = document.createElement('div');
    useDiv.className = 'item-btn-use';
    useDiv.textContent =
      gradeMeta && item.gradeStatus === 'wrong' && item.studentAnswer
        ? `Ghi: "${item.studentAnswer}" • ${item.shortUse || ''}`
        : item.shortUse || (item.uses && item.uses[0]) || '';

    body.appendChild(topRow);
    body.appendChild(useDiv);
    btn.appendChild(numBadge);
    btn.appendChild(body);

    btn.addEventListener('click', () => {
      selectDetectedItem(idx);
    });
    els.detectedItemsList.appendChild(btn);
  });
}

function openResultSheet() {
  if (state.lastResult) {
    renderResult(state.lastResult, state.lastMeta || { mode: 'gemini', model: state.serverModel }, {
      keepSelection: true,
    });
  }
  els.resultSheet.classList.add('open');
}

function closeResultSheet() {
  els.resultSheet.classList.remove('open');
}

function updateOverlaySummary(result, statusLabel, isLive) {
  const items = Array.isArray(result.items) ? result.items : [];
  els.liveOverlay.classList.remove('hidden');
  els.livePulseDot.classList.toggle('idle', !isLive);
  els.liveStatusText.textContent = statusLabel;

  const gradedItems = items.filter(isStudyGradedItem);
  if (gradedItems.length > 0) {
    els.liveObjectText.textContent = '';
    let correctCount = 0;
    let wrongCount = 0;
    let solvedCount = 0;
    gradedItems.forEach((it) => {
      if (it.gradeStatus === 'correct') correctCount += 1;
      else if (it.gradeStatus === 'wrong') wrongCount += 1;
      else solvedCount += 1;
    });

    const parts = [];
    if (correctCount > 0) {
      const s = document.createElement('span');
      s.className = 'overlay-verdict-good';
      s.textContent = `✓ ${correctCount} Đúng`;
      parts.push(s);
    }
    if (wrongCount > 0) {
      const s = document.createElement('span');
      s.className = 'overlay-verdict-bad';
      s.textContent = `✗ ${wrongCount} Sai`;
      parts.push(s);
    }
    if (solvedCount > 0) {
      const s = document.createElement('span');
      s.className = 'overlay-verdict-good';
      s.textContent = `✓ ${solvedCount} Đáp án`;
      parts.push(s);
    }
    parts.forEach((node, idx) => {
      if (idx > 0) els.liveObjectText.appendChild(document.createTextNode(' • '));
      els.liveObjectText.appendChild(node);
    });
    els.liveObjectText.appendChild(
      document.createTextNode(' — Chạm câu trên hình để xem giải chi tiết')
    );
    return;
  }

  els.liveObjectText.textContent =
    items.length > 1
      ? items.map((it) => `#${it.index} ${it.objectName}`).join(' • ')
      : result.objectName || 'Không xác định';
}

function selectDetectedItem(idx, shouldOpenSheet = true) {
  if (!state.lastResult || !Array.isArray(state.lastResult.items)) return;
  if (idx < 0 || idx >= state.lastResult.items.length) return;
  state.selectedItemIndex = idx;
  const meta = state.lastMeta || { mode: 'gemini', model: state.serverModel };
  renderSelectedItemDetails(state.lastResult.items[idx], state.lastResult, meta);
  renderDetectedItemsList(state.lastResult);
  renderBoundingBoxes();
  if (shouldOpenSheet) {
    openResultSheet();
  }
}

function renderResult(result, meta, options = {}) {
  state.lastResult = result;
  state.lastMeta = meta;
  if (!options.keepSelection) {
    state.selectedItemIndex = 0;
  }

  const items = Array.isArray(result.items) ? result.items : [];
  const badgeCount = items.length > 0 ? items.length : 1;
  els.sheetCountBadge.textContent = String(badgeCount);
  els.sheetCountBadge.classList.remove('hidden');

  if (options.boxesOnly) {
    renderBoundingBoxes();
    return;
  }

  els.resultEmpty.classList.add('hidden');
  els.resultLoading.classList.add('hidden');
  els.resultContent.classList.remove('hidden');
  els.followupAnswerBox.classList.add('hidden');
  els.followupAnswerBox.textContent = '';
  els.speakBtn.classList.toggle('hidden', !('speechSynthesis' in window));

  const primaryItem = items[state.selectedItemIndex] || items[0] || null;
  renderSelectedItemDetails(primaryItem, result, meta);
  renderDetectedItemsList(result);
  renderBoundingBoxes();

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
      const base64Part = (entry.thumbnailUrl || '').split(',')[1] || '';
      state.lastCapturedImage = base64Part
        ? { base64: base64Part, mimeType: 'image/jpeg', dataUrl: entry.thumbnailUrl }
        : null;
      els.capturedPreview.onload = () => renderBoundingBoxes();
      els.capturedPreview.src = entry.thumbnailUrl;
      els.capturedPreview.classList.remove('hidden');
      els.cameraVideo.classList.add('hidden');
      els.cameraPlaceholder.classList.add('hidden');
      els.retakeBtn.classList.remove('hidden');
      renderResult(entry.result, entry.meta || { mode: 'gemini', model: state.serverModel });
      updateOverlaySummary(entry.result, `Lịch sử • ${entry.createdAt}`, false);
      openResultSheet();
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

async function requestAnalysis(captured, options = {}) {
  state.lastCapturedImage = captured;
  const settings = getSettings();
  
  // Show Google Search indicator after 1.5s (means API is processing)
  const googleIndicatorTimer = setTimeout(() => {
    if (els.googleSearchIndicator && !options.liveMode) {
      els.googleSearchIndicator.classList.remove('hidden');
      if (els.loadingStatusText) {
        els.loadingStatusText.textContent = 'AI đang phân tích ảnh và chuẩn bị tìm kiếm...';
      }
    }
  }, 1500);
  
  try {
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
        domainMode: state.domainMode,
        liveMode: Boolean(options.liveMode),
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
  } finally {
    clearTimeout(googleIndicatorTimer);
    // Hide Google Search indicator
    if (els.googleSearchIndicator) {
      els.googleSearchIndicator.classList.add('hidden');
    }
    if (els.loadingStatusText) {
      els.loadingStatusText.textContent = 'AI đang quan sát và phân tích đa lĩnh vực...';
    }
  }
}

async function analyzeCurrentImage() {
  stopLiveScan();
  clearBoundingBoxes();
  hideError();
  const settings = getSettings();
  let captured;
  try {
    captured = await captureCurrentFrame(settings.fastMode);
  } catch (err) {
    showError(err.message);
    return;
  }

  els.scanBtn.disabled = true;
  els.scanLaser.classList.remove('hidden');
  els.resultEmpty.classList.add('hidden');
  els.resultContent.classList.add('hidden');
  els.resultLoading.classList.remove('hidden');

  const t0 = performance.now();
  try {
    const data = await requestAnalysis(captured);
    const meta = { mode: data.mode, model: data.model };
    const secs = ((performance.now() - t0) / 1000).toFixed(1);
    const items = Array.isArray(data.result.items) ? data.result.items : [];
    const statusText =
      items.length > 1
        ? `Hoàn tất (${secs}s) • ${items.length} mục`
        : `Hoàn tất (${secs}s)`;
    renderResult(data.result, meta);
    updateOverlaySummary(data.result, statusText, false);
    saveToHistory(captured.dataUrl, data.result, meta);
    if (state.domainMode === 'study' && items.length > 0) {
      closeResultSheet();
    } else {
      openResultSheet();
    }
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
  state.cloudPinnedSignature = null;
  state.cloudTrackers = [];
  if (state.realtimeRafId) {
    cancelAnimationFrame(state.realtimeRafId);
    state.realtimeRafId = null;
  }
  els.liveScanBtn.classList.remove('active');
  els.liveScanBtn.textContent = 'Quét Live';
  els.livePulseDot.classList.add('idle');
  if (!state.lastResult) {
    els.liveOverlay.classList.add('hidden');
  }
  els.scanLaser.classList.add('hidden');
}

function startRealtimeContourLoop() {
  if (!window.RealtimeVision) return;
  window.RealtimeVision.initRealtimeDetector();

  const tick = (now) => {
    if (!state.liveRunning) return;
    state.realtimeRafId = requestAnimationFrame(tick);

    if (now - state.lastRealtimeTick < 55) return;
    state.lastRealtimeTick = now;

    if (els.resultSheet.classList.contains('open')) return;
    const video = els.cameraVideo;
    if (!video.videoWidth || !video.videoHeight || video.classList.contains('hidden')) return;

    const currentSig = computeFrameSignature();
    if (state.cloudPinnedSignature) {
      const moved = frameDiffScore(currentSig, state.cloudPinnedSignature);
      if (moved >= LIVE_SCENE_DIFF_THRESHOLD * 2.2) {
        state.cloudPinnedSignature = null;
        state.cloudTrackers = [];
      } else if (state.cloudTrackers.length > 0 && window.RealtimeVision?.updatePatchTrackers) {
        const tracked = window.RealtimeVision.updatePatchTrackers(video, state.cloudTrackers);
        if (tracked.lost) {
          state.cloudPinnedSignature = null;
          state.cloudTrackers = [];
        } else {
          state.lastSourceSize = { width: video.videoWidth, height: video.videoHeight };
          if (state.lastResult) {
            state.lastResult.items = tracked.items;
          }
          renderBoundingBoxes();
          return;
        }
      } else {
        return;
      }
    }

    if (state.domainMode === 'study') {
      els.liveStatusText.textContent = 'Chế độ Học tập: Đang đọc đề & chấm đáp án tức thì...';
      return;
    }

    const items = window.RealtimeVision.detectFrameWithContours(video, now);
    if (items.length === 0) return;

    state.lastSourceSize = { width: video.videoWidth, height: video.videoHeight };
    const realtimeResult = {
      detectedDomain: 'Nhận diện tức thì',
      objectName: items[0].objectName,
      category: items[0].category,
      confidence: items[0].confidence,
      summary: items.map((it) => `#${it.index} ${it.objectName}`).join(' • '),
      extractedText: '',
      uses: items[0].uses,
      howToUse: '',
      proInsights: '',
      safetyNotes: '',
      followUpTip: '',
      items,
    };

    renderResult(realtimeResult, { mode: 'realtime', model: 'Nhận diện tức thì' }, { boxesOnly: true });
    updateOverlaySummary(
      realtimeResult,
      `Tức thì 20fps • ${items.length} đối tượng`,
      true
    );
  };

  state.realtimeRafId = requestAnimationFrame(tick);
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
  state.cloudPinnedSignature = null;
  state.lastLiveScanAt = 0;
  closeResultSheet();
  els.liveScanBtn.classList.add('active');
  els.liveScanBtn.textContent = 'Dừng Live';
  els.liveOverlay.classList.remove('hidden');
  els.livePulseDot.classList.remove('idle');
  els.liveStatusText.textContent =
    state.domainMode === 'study'
      ? 'Chế độ Học tập: Đang đọc đề & chấm đáp án tức thì...'
      : 'Đang bật quét tức thì + AI đa lĩnh vực...';

  startRealtimeContourLoop();

  while (state.liveRunning) {
    if (!els.cameraVideo.videoWidth || els.resultSheet.classList.contains('open')) {
      await sleep(350);
      continue;
    }

    const sig = computeFrameSignature();
    const diff = frameDiffScore(sig, state.lastLiveSignature);
    const elapsed = Date.now() - state.lastLiveScanAt;

    if (state.lastLiveSignature && diff < LIVE_SCENE_DIFF_THRESHOLD && elapsed < LIVE_FORCE_REFRESH_MS) {
      await sleep(LIVE_NO_CHANGE_DELAY_MS);
      continue;
    }

    const t0 = performance.now();
    els.scanLaser.classList.remove('hidden');

    try {
      const isStudy = state.domainMode === 'study';
      const captured = isStudy
        ? captureLiveVideoFrame(true, STUDY_LIVE_IMAGE_DIM, 0.86)
        : captureLiveVideoFrame(true, LIVE_IMAGE_DIM, 0.82);
      state.lastSourceSize = {
        width: els.cameraVideo.videoWidth,
        height: els.cameraVideo.videoHeight,
      };
      const data = await requestAnalysis(captured, { liveMode: true });
      if (!state.liveRunning) break;

      state.lastLiveSignature = sig;
      state.lastLiveScanAt = Date.now();
      const secs = ((performance.now() - t0) / 1000).toFixed(1);
      const items = Array.isArray(data.result.items) ? data.result.items : [];

      // Only overwrite screen if user hasn't already panned away mid-request
      const postSig = computeFrameSignature();
      const panLimit = isStudy ? STUDY_MIDFLIGHT_PAN_THRESHOLD : LIVE_MIDFLIGHT_PAN_THRESHOLD;
      const pannedMidFlight = frameDiffScore(postSig, sig) >= panLimit;
      if (!pannedMidFlight) {
        state.cloudPinnedSignature = postSig;
        const liveStatus = isStudy
          ? `Học tập (${secs}s) • ${items.length} câu (${data.model})`
          : items.length > 1
            ? `AI đa ngành (${secs}s) • ${items.length} đối tượng`
            : `AI đa ngành (${secs}s)`;
        renderResult(data.result, { mode: data.mode, model: data.model });
        updateOverlaySummary(data.result, liveStatus, true);
        if (window.RealtimeVision?.createPatchTrackers) {
          state.cloudTrackers = window.RealtimeVision.createPatchTrackers(
            els.cameraVideo,
            data.result.items || []
          );
        }
      }
      hideError();
    } catch (err) {
      if (!state.liveRunning) break;
      els.liveStatusText.textContent = 'Tạm lỗi kết nối, vẫn đang bám khung tức thì...';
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
  clearBoundingBoxes();
  closeResultSheet();
  els.liveOverlay.classList.add('hidden');
  hideError();
  const reader = new FileReader();
  reader.onload = () => {
    const img = new Image();
    img.onload = () => {
      const resized = resizeCanvasFromSource(img.width, img.height, (ctx, w, h) => {
        ctx.drawImage(img, 0, 0, w, h);
      });
      state.pendingUploadImage = resized;
      state.lastSourceSize = { width: img.width, height: img.height };
      els.capturedPreview.onload = () => renderBoundingBoxes();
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
  const items = Array.isArray(state.lastResult.items) ? state.lastResult.items : [];
  let text = '';
  const gradedItems = items.filter(isStudyGradedItem);
  if (gradedItems.length > 0) {
    text = gradedItems
      .map((it, idx) => {
        const label = it.questionLabel || `Câu ${idx + 1}`;
        const status =
          it.gradeStatus === 'correct'
            ? 'đúng'
            : it.gradeStatus === 'wrong'
              ? `sai, bạn làm là ${it.studentAnswer || 'chưa rõ'}, đáp án đúng là`
              : 'đáp án là';
        return `${label} ${status} ${it.correctAnswer || it.objectName}. ${it.shortUse || ''}`;
      })
      .join(' ');
  } else if (items.length > 1) {
    text =
      `Phát hiện ${items.length} đồ vật. ` +
      items
        .map((it) => `Số ${it.index}: ${it.objectName}. ${it.shortUse || ''}`)
        .join(' ');
  } else {
    const usesText = (state.lastResult.uses || []).join('. ');
    text = `${state.lastResult.objectName}. ${state.lastResult.summary}. Công dụng: ${usesText}`;
  }
  const utterance = new SpeechSynthesisUtterance(text);
  utterance.lang = 'vi-VN';
  window.speechSynthesis.speak(utterance);
}

const DOMAIN_SHORT_LABELS = {
  auto: 'Tự động',
  objects: 'Đồ vật',
  study: 'Học tập',
  tech: 'Kỹ thuật',
  health: 'Thuốc',
  nature: 'Thực vật',
  text: 'Dịch chữ',
};

function updateDomainShortLabel() {
  if (els.activeDomainLabel) {
    els.activeDomainLabel.textContent = DOMAIN_SHORT_LABELS[state.domainMode] || 'Tự động';
  }
}

function initDomainChips() {
  updateDomainShortLabel();
  const buttons = els.domainChips.querySelectorAll('.domain-chip');
  for (const btn of buttons) {
    btn.classList.toggle('active', btn.dataset.domain === state.domainMode);
    btn.addEventListener('click', () => {
      state.domainMode = btn.dataset.domain || 'auto';
      localStorage.setItem(STORAGE_KEYS.domainMode, state.domainMode);
      updateDomainShortLabel();
      for (const b of buttons) {
        b.classList.toggle('active', b === btn);
      }
      if (state.domainMode === 'study' && state.lastMeta?.mode === 'realtime') {
        clearBoundingBoxes();
        state.lastResult = null;
        els.sheetCountBadge.classList.add('hidden');
        els.liveObjectText.textContent = 'Chế độ Học tập — Giữ đề bài để chấm đáp án tức thì';
        els.liveStatusText.textContent = 'Sẵn sàng giải mọi môn học & chấm đúng/sai';
      }
      if (state.liveRunning) {
        state.lastLiveSignature = null;
        state.cloudPinnedSignature = null;
        state.cloudTrackers = [];
      }
      // Update region select button visibility
      if (typeof window.updateRegionSelectButton === 'function') {
        window.updateRegionSelectButton();
      }
    });
  }
}

function buildFollowUpContext() {
  if (!state.lastResult) return '';
  const items = Array.isArray(state.lastResult.items) ? state.lastResult.items : [];
  const activeItem = items[state.selectedItemIndex] || state.lastResult;
  const parts = [];
  if (state.lastResult.detectedDomain) {
    parts.push(`Lĩnh vực: ${state.lastResult.detectedDomain}`);
  }
  if (state.lastResult.summary) {
    parts.push(`Tóm tắt: ${state.lastResult.summary}`);
  }
  if (items.length > 0) {
    const numbered = items
      .slice(0, 16)
      .map((it, idx) => {
        const num = it.index || idx + 1;
        const extra = it.correctAnswer
          ? ` [Đáp án: ${it.correctAnswer}]`
          : it.shortUse
            ? ` (${it.shortUse})`
            : '';
        return `#${num} ${it.objectName || 'Mục'}${extra}`;
      })
      .join('; ');
    parts.push(`Danh sách trên màn hình: ${numbered}`);
  } else if (activeItem) {
    parts.push(
      `Đối tượng chính: ${activeItem.objectName || ''} (${activeItem.category || ''}): ${activeItem.shortUse || activeItem.summary || ''}`
    );
  }
  if (items.length > 0 && activeItem) {
    const selNum = activeItem.index || state.selectedItemIndex + 1;
    parts.push(`Đang chọn: #${selNum} ${activeItem.objectName || ''}`);
  }
  return parts.join(' | ');
}

function getFollowUpImage() {
  if (state.lastCapturedImage?.base64) {
    return {
      base64: state.lastCapturedImage.base64,
      mimeType: state.lastCapturedImage.mimeType || 'image/jpeg',
    };
  }
  if (state.pendingUploadImage?.base64) {
    return {
      base64: state.pendingUploadImage.base64,
      mimeType: state.pendingUploadImage.mimeType || 'image/jpeg',
    };
  }
  if (els.cameraVideo && els.cameraVideo.videoWidth > 0 && !els.cameraVideo.classList.contains('hidden')) {
    try {
      const snap = captureLiveVideoFrame(true, 960, 0.85);
      state.lastCapturedImage = snap;
      return { base64: snap.base64, mimeType: snap.mimeType };
    } catch {
      // Ignore camera frame failure and continue with context-only question
    }
  }
  return { base64: '', mimeType: 'image/jpeg' };
}

async function askFollowUpApi(question, { voiceMode = false } = {}) {
  const settings = getSettings();
  const img = getFollowUpImage();
  const response = await fetch('/api/followup', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      imageBase64: img.base64,
      mimeType: img.mimeType,
      itemContext: buildFollowUpContext(),
      question,
      apiKeyOverride: settings.apiKey,
      modelOverride: settings.fastMode ? '' : settings.model,
      demoMode: settings.demoMode,
      fastMode: settings.fastMode,
      domainMode: state.domainMode,
      voiceMode,
    }),
  });
  const data = await response.json();
  if (!response.ok || !data.ok) {
    throw new Error(data.error || 'Không thể trả lời câu hỏi này.');
  }
  return data;
}

async function handleFollowUpSubmit(e) {
  e.preventDefault();
  const question = els.followupInput.value.trim();
  if (!question) return;

  els.followupSendBtn.disabled = true;
  els.followupAnswerBox.classList.remove('hidden');
  els.followupAnswerBox.textContent = 'AI đang suy nghĩ câu trả lời...';

  try {
    const data = await askFollowUpApi(question, { voiceMode: false });
    els.followupAnswerBox.textContent = data.answer;
    els.followupInput.value = '';
  } catch (err) {
    els.followupAnswerBox.textContent = `Lỗi: ${err.message}`;
  } finally {
    els.followupSendBtn.disabled = false;
  }
}

els.startCameraBtn.addEventListener('click', startCamera);
if (els.zoomBtn) {
  els.zoomBtn.addEventListener('click', cycleCameraZoom);
}
els.torchBtn.addEventListener('click', toggleTorch);
els.cameraVideo.addEventListener('click', (e) => {
  triggerTapFocus(e.clientX, e.clientY);
});
els.openSheetBtn.addEventListener('click', openResultSheet);
els.openFromOverlayBtn.addEventListener('click', openResultSheet);
els.closeSheetBtn.addEventListener('click', closeResultSheet);
els.followupForm.addEventListener('submit', handleFollowUpSubmit);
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
  clearBoundingBoxes();
  closeResultSheet();
  if (state.stream) {
    els.capturedPreview.classList.add('hidden');
    els.cameraVideo.classList.remove('hidden');
    els.retakeBtn.classList.add('hidden');
  } else {
    startCamera();
  }
});

window.addEventListener('resize', () => {
  if (state.lastResult) renderBoundingBoxes();
});

els.fileInput.addEventListener('change', (e) => {
  const file = e.target.files?.[0];
  handleFileUpload(file);
  e.target.value = '';
});

els.fileInputPlaceholder.addEventListener('change', (e) => {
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

els.speakBtn.addEventListener('click', () => {
  primeSpeechSynthesis();
  speakLastResult();
});

els.clearHistoryBtn.addEventListener('click', () => {
  localStorage.removeItem(STORAGE_KEYS.history);
  renderHistory();
});

// ================= Web Voice AI & PWA Support =================
const SpeechRecognitionCtor = window.SpeechRecognition || window.webkitSpeechRecognition || null;
let ttsUnlocked = false;
let activeSpeechResolve = null;

function primeSpeechSynthesis() {
  if (ttsUnlocked || !('speechSynthesis' in window)) return;
  try {
    const primer = new SpeechSynthesisUtterance(' ');
    primer.volume = 0;
    primer.lang = 'vi-VN';
    window.speechSynthesis.speak(primer);
    ttsUnlocked = true;
  } catch {
    // Ignore unlock failure on restricted browsers
  }
}

function cleanTextForSpeech(text) {
  return String(text || '')
    .replace(/```[\s\S]*?```/g, ' ')
    .replace(/[*#_`~>]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function stopSpeaking() {
  if ('speechSynthesis' in window) {
    try {
      window.speechSynthesis.cancel();
    } catch {
      // Ignore cancel error
    }
  }
  if (activeSpeechResolve) {
    const done = activeSpeechResolve;
    activeSpeechResolve = null;
    done();
  }
  if (els.stopSpeakBtn) {
    els.stopSpeakBtn.classList.add('hidden');
  }
}

function speakTextAndWait(rawText) {
  const cleaned = cleanTextForSpeech(rawText);
  if (!cleaned || !('speechSynthesis' in window)) {
    return Promise.resolve();
  }
  stopSpeaking();
  return new Promise((resolve) => {
    let settled = false;
    const finish = () => {
      if (settled) return;
      settled = true;
      activeSpeechResolve = null;
      if (els.stopSpeakBtn) els.stopSpeakBtn.classList.add('hidden');
      resolve();
    };
    activeSpeechResolve = finish;

    const utterance = new SpeechSynthesisUtterance(cleaned);
    utterance.lang = 'vi-VN';
    utterance.rate = 1.02;
    const voices = window.speechSynthesis.getVoices?.() || [];
    const viVoice = voices.find((v) => v.lang && v.lang.toLowerCase().startsWith('vi'));
    if (viVoice) utterance.voice = viVoice;

    const timeoutMs = Math.min(28000, Math.max(4000, cleaned.length * 105));
    const safetyTimer = setTimeout(finish, timeoutMs);
    utterance.onend = () => {
      clearTimeout(safetyTimer);
      finish();
    };
    utterance.onerror = () => {
      clearTimeout(safetyTimer);
      finish();
    };

    if (els.stopSpeakBtn) els.stopSpeakBtn.classList.remove('hidden');
    try {
      window.speechSynthesis.speak(utterance);
    } catch {
      clearTimeout(safetyTimer);
      finish();
    }
  });
}

function setVoiceUiState(mode, { heard = '', answer = '', showCard = false } = {}) {
  state.voiceState = mode;
  if (els.voiceMicBtn) {
    els.voiceMicBtn.classList.toggle('listening', mode === 'listening' || mode === 'transcribing');
    els.voiceMicBtn.classList.toggle('thinking', mode === 'thinking' || mode === 'speaking');
  }
  if (els.voiceMicIcon && els.voiceMicLabel) {
    if (mode === 'listening') {
      els.voiceMicIcon.textContent = '⏹';
      els.voiceMicLabel.textContent = 'Đang nghe...';
    } else if (mode === 'transcribing') {
      els.voiceMicIcon.textContent = '⋯';
      els.voiceMicLabel.textContent = 'Đang dịch giọng...';
    } else if (mode === 'thinking') {
      els.voiceMicIcon.textContent = '✦';
      els.voiceMicLabel.textContent = 'Đang trả lời...';
    } else if (mode === 'speaking') {
      els.voiceMicIcon.textContent = '🔊';
      els.voiceMicLabel.textContent = 'Đang đọc...';
    } else {
      els.voiceMicIcon.textContent = '🎤';
      els.voiceMicLabel.textContent = 'Mic AI';
    }
  }
  if (!els.voiceCard) return;
  if (showCard || heard || answer) {
    els.voiceCard.classList.remove('hidden');
  }
  const badgeMap = {
    listening: 'Đang nghe bạn nói...',
    transcribing: 'Đang nhận diện giọng nói...',
    thinking: 'AI PTK đang suy nghĩ...',
    speaking: 'PTK đang trả lời',
    idle: 'Trợ lý AI PTK',
  };
  if (els.voiceStateBadge) {
    els.voiceStateBadge.textContent = badgeMap[mode] || 'Trợ lý AI PTK';
  }
  if (els.voiceHeardText) {
    if (heard) {
      els.voiceHeardText.textContent = `Bạn nói: "${heard}"`;
      els.voiceHeardText.classList.remove('hidden');
    } else if (mode === 'listening') {
      els.voiceHeardText.classList.add('hidden');
    }
  }
  if (els.voiceAnswerText && answer !== undefined) {
    els.voiceAnswerText.textContent = answer;
  }
}

function normalizeVietnameseText(text) {
  return String(text || '')
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/[.,!?;:"'()\[\]{}]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function extractQuestionAfterWakeWord(rawTranscript) {
  const original = String(rawTranscript || '').trim();
  if (!original) return null;
  const wakeRegex = /(?:^|[\s,.;:!?])(p\s*t\s*k|b\s*t\s*k|pe\s*te\s*ca|pe\s*te\s*ka|be\s*te\s*ca|be\s*te\s*ka|pê\s*tê\s*ca|bê\s*tê\s*ca|bê\s*tê\s*ka|bờ\s*tờ\s*ca|bờ\s*tờ\s*k|pờ\s*tờ\s*ca|kiệt|kiet|kệt|kiết|anh\s*kiệt)(?:$|[\s,.;:!?])/i;
  const match = wakeRegex.exec(original);
  if (!match) return null;
  const after = original.slice(match.index + match[0].length).replace(/^[\s,.:;!?-]+/, '').trim();
  return after;
}

function switchDomainFromVoice(domainId) {
  const chip = els.domainChips?.querySelector(`.domain-chip[data-domain="${domainId}"]`);
  if (chip) chip.click();
}

function parseSingleVoiceActionCommand(rawTranscript) {
  const norm = normalizeVietnameseText(rawTranscript);
  if (!norm) return null;
  if (/^(thoi|tam biet|ngung|ngung di|du roi|cam on|tat mic|xong roi)$/.test(norm)) {
    return {
      endSession: true,
      confirmText: 'Ok, khi nào cần cứ gọi PTK hoặc Kiệt nhé.',
      run: () => {
        state.voiceSessionActive = false;
      },
    };
  }

  if (
    (norm.includes('dung') || norm.includes('tat') || norm.includes('ngung')) &&
    (norm.includes('live') || norm.includes('lien tuc'))
  ) {
    return {
      confirmText: 'Ok, tôi sẽ dừng chế độ quét liên tục.',
      run: () => stopLiveScan(),
    };
  }
  if (norm.includes('quet live') || norm.includes('quet lien tuc') || norm.includes('bat live')) {
    return {
      confirmText: 'Ok, tôi sẽ bật chế độ quét liên tục ngay.',
      run: () => startLiveScan(),
    };
  }
  if (
    norm.includes('chup') ||
    norm.includes('quet anh') ||
    norm.includes('phan tich anh') ||
    norm === 'quet'
  ) {
    return {
      confirmText: 'Ok, tôi sẽ chụp và phân tích ảnh ngay.',
      run: () => analyzeCurrentImage(),
    };
  }
  if (norm.includes('flash') || norm.includes('den pin') || norm.includes('bat den') || norm.includes('tat den')) {
    const turnOn = !(norm.includes('tat') || (state.torchOn && !norm.includes('bat')));
    return {
      confirmText: els.torchBtn.classList.contains('hidden')
        ? 'Trình duyệt trên thiết bị này chưa hỗ trợ điều khiển đèn flash trực tiếp.'
        : turnOn
          ? 'Ok, tôi sẽ bật đèn flash.'
          : 'Ok, tôi sẽ tắt đèn flash.',
      run: async () => {
        if (!els.torchBtn.classList.contains('hidden') && state.torchOn !== turnOn) {
          await toggleTorch();
        }
      },
    };
  }
  if (norm.includes('doi cam') || norm.includes('chuyen cam') || norm.includes('camera truoc') || norm.includes('camera sau')) {
    return {
      confirmText:
        state.facingMode === 'environment'
          ? 'Ok, tôi sẽ chuyển sang camera trước.'
          : 'Ok, tôi sẽ chuyển sang camera sau.',
      run: () => {
        state.facingMode = state.facingMode === 'environment' ? 'user' : 'environment';
        return startCamera();
      },
    };
  }
  if (norm.includes('phong to') || norm.includes('zoom')) {
    return {
      confirmText: els.zoomBtn.classList.contains('hidden')
        ? 'Camera hiện tại không hỗ trợ nút thu phóng nhanh.'
        : 'Ok, tôi sẽ đổi mức thu phóng camera.',
      run: () => {
        if (!els.zoomBtn.classList.contains('hidden')) return cycleCameraZoom();
      },
    };
  }
  if (norm.includes('quay lai') || norm.includes('chup lai') || norm.includes('mo camera')) {
    return {
      confirmText: 'Ok, tôi sẽ quay lại màn hình camera.',
      run: () => {
        els.retakeBtn.click();
      },
    };
  }
  if (norm.includes('mo anh') || norm.includes('tai anh') || norm.includes('chon anh') || norm.includes('thu vien')) {
    return {
      confirmText: 'Ok, tôi sẽ mở thư viện ảnh cho bạn chọn.',
      run: () => els.fileInput.click(),
    };
  }
  if (norm.includes('cai dat')) {
    return {
      confirmText: 'Ok, tôi sẽ mở phần cài đặt.',
      run: () => openSettings(),
    };
  }
  if ((norm.includes('dong') || norm.includes('thu gon')) && norm.includes('chi tiet')) {
    return {
      confirmText: 'Ok, tôi sẽ thu gọn bảng chi tiết.',
      run: () => closeResultSheet(),
    };
  }
  if (norm.includes('chi tiet') || norm.includes('ket qua')) {
    if (norm.includes('doc')) {
      return {
        confirmText: 'Ok, tôi sẽ đọc kết quả vừa quét.',
        run: () => speakLastResult(),
      };
    }
    return {
      confirmText: 'Ok, tôi sẽ mở bảng chi tiết.',
      run: () => openResultSheet(),
    };
  }
  if (norm.includes('hoc tap') || norm.includes('giai bai') || norm.includes('cham bai')) {
    return {
      confirmText: 'Ok, tôi sẽ chuyển sang chế độ học tập và giải bài.',
      run: () => switchDomainFromVoice('study'),
    };
  }
  if (norm.includes('do vat')) {
    return {
      confirmText: 'Ok, tôi sẽ chuyển sang chế độ đồ vật.',
      run: () => switchDomainFromVoice('objects'),
    };
  }
  if (norm.includes('ky thuat') || norm.includes('linh kien')) {
    return {
      confirmText: 'Ok, tôi sẽ chuyển sang chế độ kỹ thuật.',
      run: () => switchDomainFromVoice('tech'),
    };
  }
  if (norm.includes('thuoc') || norm.includes('my pham') || norm.includes('thuc pham')) {
    return {
      confirmText: 'Ok, tôi sẽ chuyển sang chế độ thuốc và thực phẩm.',
      run: () => switchDomainFromVoice('health'),
    };
  }
  if (norm.includes('thuc vat') || norm.includes('dong vat') || norm.includes('cay coi')) {
    return {
      confirmText: 'Ok, tôi sẽ chuyển sang chế độ thực vật và động vật.',
      run: () => switchDomainFromVoice('nature'),
    };
  }
  if (norm.includes('dich chu') || norm.includes('tai lieu')) {
    return {
      confirmText: 'Ok, tôi sẽ chuyển sang chế độ dịch chữ và tài liệu.',
      run: () => switchDomainFromVoice('text'),
    };
  }
  if (norm.includes('che do tu dong') || norm.includes('tu dong tat ca')) {
    return {
      confirmText: 'Ok, tôi sẽ chuyển về chế độ tự động.',
      run: () => switchDomainFromVoice('auto'),
    };
  }
  return null;
}

function parseVoiceActionCommands(rawTranscript) {
  const trimmed = String(rawTranscript || '').trim();
  if (!trimmed) return [];
  const shielded = trimmed
    .replace(/\bchụp\s+và\s+quét\b/gi, 'chụp_va_quét')
    .replace(/\bđọc\s+và\s+dịch\b/gi, 'đọc_va_dịch')
    .replace(/\bthuốc\s+và\s+mỹ\s+phẩm\b/gi, 'thuốc_va_mỹ_phẩm')
    .replace(/\bthực\s+vật\s+và\s+động\s+vật\b/gi, 'thực_vật_va_động_vật')
    .replace(/\bthực\s+phẩm\s+và\s+cây\b/gi, 'thực_phẩm_va_cây');
  const parts = shielded.split(/\s*(?:,|;|\brồi\b|\bsau đó\b|\bxong rồi\b|\bxong\b|\btiếp theo\b|\bvà\b)\s*/i);
  const commands = [];
  for (const part of parts) {
    const restored = part
      .replace(/chụp_va_quét/g, 'chụp và quét')
      .replace(/đọc_va_dịch/g, 'đọc và dịch')
      .replace(/thuốc_va_mỹ_phẩm/g, 'thuốc và mỹ phẩm')
      .replace(/thực_vật_va_động_vật/g, 'thực vật và động vật')
      .replace(/thực_phẩm_va_cây/g, 'thực phẩm và cây')
      .trim();
    if (!restored) continue;
    const cmd = parseSingleVoiceActionCommand(restored);
    if (!cmd) return [];
    commands.push(cmd);
  }
  return commands;
}

function parseVoiceActionCommand(rawTranscript) {
  const list = parseVoiceActionCommands(rawTranscript);
  return list[0] || null;
}

function pickSupportedAudioMimeType() {
  if (typeof MediaRecorder === 'undefined') return '';
  const candidates = [
    'audio/webm;codecs=opus',
    'audio/webm',
    'audio/mp4',
    'audio/ogg;codecs=opus',
  ];
  for (const mime of candidates) {
    try {
      if (MediaRecorder.isTypeSupported(mime)) return mime;
    } catch {
      // Ignore probe error
    }
  }
  return '';
}

function blobToBase64(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onloadend = () => {
      const result = String(reader.result || '');
      const idx = result.indexOf(',');
      resolve(idx >= 0 ? result.slice(idx + 1) : result);
    };
    reader.onerror = () => reject(new Error('Không đọc được dữ liệu ghi âm.'));
    reader.readAsDataURL(blob);
  });
}

async function recordWithMediaRecorderAndVad() {
  if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === 'undefined') {
    throw new Error('Trình duyệt không hỗ trợ ghi âm.');
  }

  const audioStream = await navigator.mediaDevices.getUserMedia({
    audio: {
      echoCancellation: true,
      noiseSuppression: true,
      autoGainControl: true,
    },
  });

  const chosenMime = pickSupportedAudioMimeType();
  const recorder = chosenMime
    ? new MediaRecorder(audioStream, { mimeType: chosenMime })
    : new MediaRecorder(audioStream);

  const chunks = [];
  recorder.ondataavailable = (ev) => {
    if (ev.data && ev.data.size > 0) chunks.push(ev.data);
  };

  let audioCtx = null;
  let vadTimer = null;
  let maxTimer = null;
  let stopped = false;

  const blob = await new Promise((resolve, reject) => {
    const finishStop = () => {
      if (stopped) return;
      stopped = true;
      state.activeRecorderStop = null;
      if (vadTimer) clearInterval(vadTimer);
      if (maxTimer) clearTimeout(maxTimer);
      if (audioCtx) audioCtx.close().catch(() => null);
      if (recorder.state !== 'inactive') {
        try {
          recorder.stop();
        } catch {
          resolve(new Blob(chunks, { type: recorder.mimeType || chosenMime || 'audio/webm' }));
        }
      }
    };

    state.activeRecorderStop = finishStop;
    recorder.onstop = () => {
      resolve(new Blob(chunks, { type: recorder.mimeType || chosenMime || 'audio/webm' }));
    };
    recorder.onerror = () => reject(new Error('Lỗi khi ghi âm micro.'));

    recorder.start(200);
    const startedAt = performance.now();
    let spokeAt = 0;
    let lastLoudAt = startedAt;

    // Web Audio energy VAD to auto-stop ~1.35s after user finishes speaking
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (AudioCtx) {
      try {
        audioCtx = new AudioCtx();
        const source = audioCtx.createMediaStreamSource(audioStream);
        const analyser = audioCtx.createAnalyser();
        analyser.fftSize = 512;
        source.connect(analyser);
        const data = new Uint8Array(analyser.fftSize);
        vadTimer = setInterval(() => {
          analyser.getByteTimeDomainData(data);
          let sumSq = 0;
          for (let i = 0; i < data.length; i += 1) {
            const centered = (data[i] - 128) / 128;
            sumSq += centered * centered;
          }
          const rms = Math.sqrt(sumSq / data.length);
          const now = performance.now();
          if (rms > 0.022) {
            if (!spokeAt) spokeAt = now;
            lastLoudAt = now;
          } else if (spokeAt && now - spokeAt > 650 && now - lastLoudAt > 1350) {
            finishStop();
          } else if (!spokeAt && now - startedAt > 5200) {
            finishStop();
          }
        }, 90);
      } catch {
        // Fallback to manual stop or maxTimer if AudioContext is blocked
      }
    }

    maxTimer = setTimeout(finishStop, 9500);
  }).finally(() => {
    state.activeRecorderStop = null;
    for (const track of audioStream.getTracks()) {
      track.stop();
    }
  });

  if (state.voiceAbortRequested) return '';
  if (!blob || blob.size < 400) return '';

  setVoiceUiState('transcribing', { answer: 'Đang chuyển giọng nói sang chữ...', showCard: true });
  const audioBase64 = await blobToBase64(blob);
  const res = await fetch('/api/stt', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      audioBase64,
      mimeType: blob.type || chosenMime || 'audio/webm',
      language: 'vi',
      prompt: 'PTK, Kiệt, Quét Live, Chụp và Quét, Đổi Cam, Bật Flash, Tắt Flash, Phóng to, Chi tiết, Đọc kết quả, Học tập, Số 1, Số 2, Câu 1, Câu 2.',
      demoMode: getSettings().demoMode,
    }),
  });
  const payload = await res.json();
  if (!res.ok || !payload.ok) {
    throw new Error(payload.error || 'Không nhận diện được giọng nói.');
  }
  return (payload.text || '').trim();
}

function listenWithBrowserSpeech() {
  if (!SpeechRecognitionCtor) {
    throw new Error('Thiết bị chưa cấu hình Groq STT hoặc SpeechRecognition.');
  }
  return new Promise((resolve, reject) => {
    const rec = new SpeechRecognitionCtor();
    rec.lang = 'vi-VN';
    rec.interimResults = false;
    rec.maxAlternatives = 1;
    let transcript = '';
    let settled = false;

    const finish = (err) => {
      if (settled) return;
      settled = true;
      state.activeRecorderStop = null;
      if (err) reject(err);
      else resolve(transcript.trim());
    };

    state.activeRecorderStop = () => {
      try {
        rec.stop();
      } catch {
        finish();
      }
    };
    rec.onresult = (ev) => {
      transcript = ev.results?.[0]?.[0]?.transcript || '';
    };
    rec.onerror = (ev) => {
      if (ev.error === 'no-speech' || ev.error === 'aborted') finish();
      else finish(new Error(`Lỗi micro trình duyệt (${ev.error}).`));
    };
    rec.onend = () => finish();
    rec.start();
  });
}

async function captureSpokenTranscript() {
  const settings = getSettings();
  if (
    state.hasGroqStt &&
    !settings.demoMode &&
    navigator.mediaDevices?.getUserMedia &&
    typeof MediaRecorder !== 'undefined'
  ) {
    return recordWithMediaRecorderAndVad();
  }
  if (SpeechRecognitionCtor) {
    return listenWithBrowserSpeech();
  }
  if (settings.demoMode) {
    throw new Error('Hãy tắt Chế độ Demo trong Cài đặt để dùng Mic AI với Groq Whisper.');
  }
  throw new Error('Server chưa có GROQ_API_KEY và trình duyệt không hỗ trợ SpeechRecognition.');
}

async function handleSpokenInput(spokenText) {
  const text = String(spokenText || '').trim();
  if (!text) {
    setVoiceUiState('idle', { answer: 'Chưa nghe rõ giọng bạn, vui lòng bấm Mic AI nói lại nhé.', showCard: true });
    return;
  }

  const commands = parseVoiceActionCommands(text);
  if (commands.length > 0) {
    const endsSession = commands.some((c) => c.endSession);
    const confirmMsg =
      commands.length === 1
        ? commands[0].confirmText
        : `Ok, tôi sẽ thực hiện ${commands.length} yêu cầu của bạn ngay.`;
    setVoiceUiState('speaking', { heard: text, answer: confirmMsg, showCard: true });
    await speakTextAndWait(confirmMsg);
    for (const cmd of commands) {
      await Promise.resolve(cmd.run());
    }
    setVoiceUiState('idle', { heard: text, answer: confirmMsg, showCard: true });
    if (endsSession) state.voiceSessionActive = false;
    return;
  }

  setVoiceUiState('thinking', {
    heard: text,
    answer: 'Ok, tôi sẽ kiểm tra và trả lời bạn ngay.',
    showCard: true,
  });

  const confirmPromise = speakTextAndWait('Ok, tôi sẽ kiểm tra và trả lời bạn ngay.');
  const answerPromise = askFollowUpApi(text, { voiceMode: true });

  try {
    const [data] = await Promise.all([answerPromise, confirmPromise]);
    const answer = data.answer || 'Tôi chưa tìm thấy thông tin rõ ràng cho câu hỏi này.';
    setVoiceUiState('speaking', { heard: text, answer, showCard: true });
    if (els.followupAnswerBox) {
      els.followupAnswerBox.textContent = answer;
      els.followupAnswerBox.classList.remove('hidden');
    }
    await speakTextAndWait(answer);
    setVoiceUiState('idle', { heard: text, answer, showCard: true });
  } catch (err) {
    state.voiceSessionActive = false;
    const msg = err?.message || 'Không thể kết nối AI lúc này.';
    setVoiceUiState('idle', { heard: text, answer: `Lỗi: ${msg}`, showCard: true });
    await speakTextAndWait(msg);
  }
}

async function startMicConversation({ fillFollowupInput = false, keepSession = false } = {}) {
  primeSpeechSynthesis();
  if (state.voiceState === 'listening' && state.activeRecorderStop) {
    state.voiceSessionActive = false;
    state.activeRecorderStop();
    return;
  }
  if (state.voiceState !== 'idle') {
    stopSpeaking();
    state.voiceSessionActive = false;
    state.voiceAbortRequested = true;
    state.activeRecorderStop?.();
    setVoiceUiState('idle');
    return;
  }

  state.voiceAbortRequested = false;
  if (!keepSession && !fillFollowupInput) {
    state.voiceSessionActive = true;
  }
  pauseWakeListenerTemporarily();
  stopSpeaking();
  setVoiceUiState('listening', {
    heard: '',
    answer: keepSession ? 'Mời bạn nói lệnh hoặc câu hỏi tiếp theo...' : 'Hãy nói câu hỏi hoặc lệnh điều khiển...',
    showCard: !fillFollowupInput,
  });

  try {
    const transcript = await captureSpokenTranscript();
    if (!transcript) {
      state.voiceSessionActive = false;
      setVoiceUiState('idle', {
        answer: keepSession ? 'Đã xong phiên trợ lý. Gọi PTK/Kiệt hoặc nhấn Mic AI khi cần.' : 'Không nghe thấy tiếng nói. Nhấn Mic AI để thử lại.',
        showCard: !fillFollowupInput,
      });
      return;
    }
    if (fillFollowupInput && els.followupInput) {
      state.voiceSessionActive = false;
      els.followupInput.value = transcript;
      els.followupForm.dispatchEvent(new Event('submit', { cancelable: true, bubbles: true }));
      setVoiceUiState('idle');
      return;
    }
    await handleSpokenInput(transcript);
    if (state.voiceSessionActive && !state.voiceAbortRequested) {
      await startMicConversation({ fillFollowupInput: false, keepSession: true });
      return;
    }
  } catch (err) {
    state.voiceSessionActive = false;
    setVoiceUiState('idle', {
      answer: err?.message || 'Không thể dùng micro. Hãy kiểm tra quyền Micro trong trình duyệt.',
      showCard: true,
    });
  } finally {
    if (state.wakeEnabled && !state.voiceSessionActive) {
      startWakeListener();
    }
  }
}

function pauseWakeListenerTemporarily() {
  if (state.wakeRecognition) {
    try {
      state.wakeRecognition.onend = null;
      state.wakeRecognition.stop();
    } catch {
      // Ignore stop error
    }
    state.wakeRecognition = null;
  }
}

function startWakeListener() {
  if (!SpeechRecognitionCtor || !state.wakeEnabled) return;
  if (state.voiceState !== 'idle') return;
  pauseWakeListenerTemporarily();

  const rec = new SpeechRecognitionCtor();
  rec.lang = 'vi-VN';
  rec.continuous = true;
  rec.interimResults = false;
  rec.maxAlternatives = 1;

  rec.onresult = async (ev) => {
    if (state.voiceState !== 'idle' || window.speechSynthesis?.speaking) return;
    const latest = ev.results?.[ev.results.length - 1]?.[0]?.transcript || '';
    const remainder = extractQuestionAfterWakeWord(latest);
    if (remainder === null) return;

    pauseWakeListenerTemporarily();
    primeSpeechSynthesis();
    const isKiet = /kiệt|kiet|kệt|kiết/i.test(latest);
    if (!remainder) {
      await speakTextAndWait(isKiet ? 'Dạ Kiệt nghe đây, bạn cần giúp gì?' : 'Tôi là PTK, bạn cần giúp gì?');
      await startMicConversation({ fillFollowupInput: false });
    } else {
      state.voiceSessionActive = true;
      await handleSpokenInput(remainder);
      if (state.voiceSessionActive && !state.voiceAbortRequested) {
        await startMicConversation({ fillFollowupInput: false, keepSession: true });
        return;
      }
      if (state.wakeEnabled) startWakeListener();
    }
  };

  rec.onerror = () => {
    if (state.wakeEnabled && state.voiceState === 'idle') {
      setTimeout(() => startWakeListener(), 900);
    }
  };
  rec.onend = () => {
    if (state.wakeEnabled && state.voiceState === 'idle') {
      setTimeout(() => startWakeListener(), 350);
    }
  };

  state.wakeRecognition = rec;
  try {
    rec.start();
  } catch {
    state.wakeRecognition = null;
  }
}

function initVoiceAndPwa() {
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('/sw.js').catch(() => null);
  }

  const ua = navigator.userAgent || '';
  const isIos = /iPad|iPhone|iPod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const isStandalone = window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true;
  if (isIos && !isStandalone && els.iosInstallBanner && !localStorage.getItem(STORAGE_KEYS.iosTipDismissed)) {
    els.iosInstallBanner.classList.remove('hidden');
  }
  if (els.dismissIosBannerBtn) {
    els.dismissIosBannerBtn.addEventListener('click', () => {
      localStorage.setItem(STORAGE_KEYS.iosTipDismissed, '1');
      els.iosInstallBanner.classList.add('hidden');
    });
  }

  if (SpeechRecognitionCtor && els.wakePtkBtn) {
    els.wakePtkBtn.classList.remove('hidden');
    els.wakePtkBtn.addEventListener('click', () => {
      primeSpeechSynthesis();
      state.wakeEnabled = !state.wakeEnabled;
      els.wakePtkBtn.classList.toggle('active', state.wakeEnabled);
      els.wakePtkBtn.textContent = state.wakeEnabled ? 'Kêu PTK/Kiệt: Bật' : 'Kêu PTK/Kiệt: Tắt';
      if (state.wakeEnabled) {
        startWakeListener();
      } else {
        pauseWakeListenerTemporarily();
      }
    });
  }

  if (els.voiceMicBtn) {
    els.voiceMicBtn.addEventListener('click', () => startMicConversation({ fillFollowupInput: false }));
  }
  if (els.followupMicBtn) {
    els.followupMicBtn.addEventListener('click', () => startMicConversation({ fillFollowupInput: true }));
  }
  if (els.stopSpeakBtn) {
    els.stopSpeakBtn.addEventListener('click', stopSpeaking);
  }
  if (els.closeVoiceCardBtn) {
    els.closeVoiceCardBtn.addEventListener('click', () => {
      stopSpeaking();
      els.voiceCard?.classList.add('hidden');
    });
  }
  if (els.zoomVisualBtn && els.visualZoomDialog) {
    els.zoomVisualBtn.addEventListener('click', () => {
      els.visualZoomTitle.textContent = els.studyVisualTitle?.textContent || 'Đồ thị & Hình minh họa';
      els.visualZoomBody.innerHTML = els.studyVisualCanvas?.innerHTML || '';
      els.visualZoomDialog.showModal();
    });
  }
  if (els.closeVisualZoomBtn && els.visualZoomDialog) {
    els.closeVisualZoomBtn.addEventListener('click', () => els.visualZoomDialog.close());
  }
}

initDomainChips();
// Initialize region select button visibility
if (typeof window.updateRegionSelectButton === 'function') {
  window.updateRegionSelectButton();
}
initVoiceAndPwa();
checkServerHealth();
renderHistory();
if (window.RealtimeVision) {
  window.RealtimeVision.initRealtimeDetector((status) => {
    if (state.liveRunning && status === 'loading') {
      els.liveStatusText.textContent = 'Đang tải bộ bám nhanh + AI đa ngành...';
    }
  });
}
