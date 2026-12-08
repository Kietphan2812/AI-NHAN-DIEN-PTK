/**
 * Region Selection for Study Mode
 * Allow users to draw a rectangle to select specific exercise area
 */

let regionSelectMode = false;
let regionStartX = 0;
let regionStartY = 0;
let regionEndX = 0;
let regionEndY = 0;
let isDrawing = false;

const regionCanvas = document.getElementById('regionSelectCanvas');
const regionHint = document.getElementById('regionSelectHint');
const regionSelectBtn = document.getElementById('regionSelectBtn');

if (!regionCanvas || !regionSelectBtn) {
  console.warn('Region select elements not found');
}

// Show/hide region select button based on domain mode
function updateRegionSelectButton() {
  if (!regionSelectBtn) return;
  
  // Only show in Study mode
  if (state.domainMode === 'study') {
    regionSelectBtn.classList.remove('hidden');
  } else {
    regionSelectBtn.classList.add('hidden');
    disableRegionSelect();
  }
}

// Enable region selection mode
function enableRegionSelect() {
  if (!regionCanvas) return;
  
  regionSelectMode = true;
  regionCanvas.classList.remove('hidden');
  regionHint.classList.remove('hidden');
  
  // Set canvas size to match video
  const video = els.cameraVideo;
  regionCanvas.width = video.videoWidth || video.clientWidth;
  regionCanvas.height = video.videoHeight || video.clientHeight;
  
  regionSelectBtn.textContent = 'Hủy chọn';
  regionSelectBtn.style.background = '#F44336';
  
  // Add event listeners
  regionCanvas.addEventListener('mousedown', onRegionMouseDown);
  regionCanvas.addEventListener('mousemove', onRegionMouseMove);
  regionCanvas.addEventListener('mouseup', onRegionMouseUp);
  regionCanvas.addEventListener('touchstart', onRegionTouchStart);
  regionCanvas.addEventListener('touchmove', onRegionTouchMove);
  regionCanvas.addEventListener('touchend', onRegionTouchEnd);
}

// Disable region selection mode
function disableRegionSelect() {
  if (!regionCanvas) return;
  
  regionSelectMode = false;
  regionCanvas.classList.add('hidden');
  regionHint.classList.add('hidden');
  
  // Clear canvas
  const ctx = regionCanvas.getContext('2d');
  ctx.clearRect(0, 0, regionCanvas.width, regionCanvas.height);
  
  regionSelectBtn.textContent = 'Chọn vùng';
  regionSelectBtn.style.background = '#FF9800';
  
  // Remove event listeners
  regionCanvas.removeEventListener('mousedown', onRegionMouseDown);
  regionCanvas.removeEventListener('mousemove', onRegionMouseMove);
  regionCanvas.removeEventListener('mouseup', onRegionMouseUp);
  regionCanvas.removeEventListener('touchstart', onRegionTouchStart);
  regionCanvas.removeEventListener('touchmove', onRegionTouchMove);
  regionCanvas.removeEventListener('touchend', onRegionTouchEnd);
  
  isDrawing = false;
}

// Mouse events
function onRegionMouseDown(e) {
  isDrawing = true;
  const rect = regionCanvas.getBoundingClientRect();
  regionStartX = (e.clientX - rect.left) * (regionCanvas.width / rect.width);
  regionStartY = (e.clientY - rect.top) * (regionCanvas.height / rect.height);
  regionHint.classList.add('hidden');
}

function onRegionMouseMove(e) {
  if (!isDrawing) return;
  
  const rect = regionCanvas.getBoundingClientRect();
  regionEndX = (e.clientX - rect.left) * (regionCanvas.width / rect.width);
  regionEndY = (e.clientY - rect.top) * (regionCanvas.height / rect.height);
  
  drawRegionRect();
}

function onRegionMouseUp(e) {
  if (!isDrawing) return;
  
  isDrawing = false;
  const rect = regionCanvas.getBoundingClientRect();
  regionEndX = (e.clientX - rect.left) * (regionCanvas.width / rect.width);
  regionEndY = (e.clientY - rect.top) * (regionCanvas.height / rect.height);
  
  drawRegionRect();
  
  // Auto scan the selected region
  setTimeout(() => {
    scanSelectedRegion();
  }, 500);
}

// Touch events
function onRegionTouchStart(e) {
  e.preventDefault();
  const touch = e.touches[0];
  isDrawing = true;
  const rect = regionCanvas.getBoundingClientRect();
  regionStartX = (touch.clientX - rect.left) * (regionCanvas.width / rect.width);
  regionStartY = (touch.clientY - rect.top) * (regionCanvas.height / rect.height);
  regionHint.classList.add('hidden');
}

function onRegionTouchMove(e) {
  e.preventDefault();
  if (!isDrawing) return;
  
  const touch = e.touches[0];
  const rect = regionCanvas.getBoundingClientRect();
  regionEndX = (touch.clientX - rect.left) * (regionCanvas.width / rect.width);
  regionEndY = (touch.clientY - rect.top) * (regionCanvas.height / rect.height);
  
  drawRegionRect();
}

function onRegionTouchEnd(e) {
  e.preventDefault();
  if (!isDrawing) return;
  
  isDrawing = false;
  
  if (e.changedTouches && e.changedTouches.length > 0) {
    const touch = e.changedTouches[0];
    const rect = regionCanvas.getBoundingClientRect();
    regionEndX = (touch.clientX - rect.left) * (regionCanvas.width / rect.width);
    regionEndY = (touch.clientY - rect.top) * (regionCanvas.height / rect.height);
  }
  
  drawRegionRect();
  
  // Auto scan the selected region
  setTimeout(() => {
    scanSelectedRegion();
  }, 500);
}

// Draw rectangle on canvas
function drawRegionRect() {
  const ctx = regionCanvas.getContext('2d');
  ctx.clearRect(0, 0, regionCanvas.width, regionCanvas.height);
  
  // Draw semi-transparent overlay
  ctx.fillStyle = 'rgba(0, 0, 0, 0.5)';
  ctx.fillRect(0, 0, regionCanvas.width, regionCanvas.height);
  
  // Clear selected region
  const x = Math.min(regionStartX, regionEndX);
  const y = Math.min(regionStartY, regionEndY);
  const w = Math.abs(regionEndX - regionStartX);
  const h = Math.abs(regionEndY - regionStartY);
  
  ctx.clearRect(x, y, w, h);
  
  // Draw border
  ctx.strokeStyle = '#FF9800';
  ctx.lineWidth = 3;
  ctx.strokeRect(x, y, w, h);
  
  // Draw corner markers
  const cornerSize = 20;
  ctx.fillStyle = '#FF9800';
  
  // Top-left
  ctx.fillRect(x - 2, y - 2, cornerSize, 4);
  ctx.fillRect(x - 2, y - 2, 4, cornerSize);
  
  // Top-right
  ctx.fillRect(x + w - cornerSize + 2, y - 2, cornerSize, 4);
  ctx.fillRect(x + w - 2, y - 2, 4, cornerSize);
  
  // Bottom-left
  ctx.fillRect(x - 2, y + h - 2, cornerSize, 4);
  ctx.fillRect(x - 2, y + h - cornerSize + 2, 4, cornerSize);
  
  // Bottom-right
  ctx.fillRect(x + w - cornerSize + 2, y + h - 2, cornerSize, 4);
  ctx.fillRect(x + w - 2, y + h - cornerSize + 2, 4, cornerSize);
}

// Crop and scan selected region
async function scanSelectedRegion() {
  try {
    const x = Math.min(regionStartX, regionEndX);
    const y = Math.min(regionStartY, regionEndY);
    const w = Math.abs(regionEndX - regionStartX);
    const h = Math.abs(regionEndY - regionStartY);
    
    if (w < 50 || h < 50) {
      showError('Vùng chọn quá nhỏ, vui lòng chọn lại');
      return;
    }
    
    // Create temporary canvas to crop
    const video = els.cameraVideo;
    const cropCanvas = document.createElement('canvas');
    cropCanvas.width = w;
    cropCanvas.height = h;
    const ctx = cropCanvas.getContext('2d');
    
    // Draw cropped region
    ctx.drawImage(video, x, y, w, h, 0, 0, w, h);
    
    // Convert to base64
    const base64 = cropCanvas.toDataURL('image/jpeg', 0.9).split(',')[1];
    
    // Disable region select mode
    disableRegionSelect();
    
    // Analyze cropped image (but keep original video view)
    const captured = {
      base64,
      mimeType: 'image/jpeg',
      dataUrl: cropCanvas.toDataURL('image/jpeg', 0.9)
    };
    
    state.lastCapturedImage = captured;
    
    // KHÔNG ẨN VIDEO - giữ nguyên camera view
    // els.capturedPreview.src = captured.dataUrl;
    // els.capturedPreview.classList.remove('hidden');
    // els.cameraVideo.classList.add('hidden');
    
    // Analyze
    els.scanBtn.disabled = true;
    els.scanLaser.classList.remove('hidden');
    els.resultEmpty.classList.add('hidden');
    els.resultContent.classList.add('hidden');
    els.resultLoading.classList.remove('hidden');
    
    const settings = getSettings();
    const t0 = performance.now();
    
    const data = await requestAnalysis(captured);
    
    const meta = { mode: data.mode, model: data.model };
    const secs = ((performance.now() - t0) / 1000).toFixed(1);
    const items = Array.isArray(data.result.items) ? data.result.items : [];
    const statusText = items.length > 1
      ? `Hoàn tất (${secs}s) • ${items.length} mục`
      : `Hoàn tất (${secs}s)`;
    
    renderResult(data.result, meta);
    updateOverlaySummary(data.result, statusText, false);
    saveToHistory(captured.dataUrl, data.result, meta);
    
    openResultSheet();
    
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

// Button click handler
if (regionSelectBtn) {
  regionSelectBtn.addEventListener('click', () => {
    if (regionSelectMode) {
      disableRegionSelect();
    } else {
      enableRegionSelect();
    }
  });
}

// Export functions
if (typeof window !== 'undefined') {
  window.updateRegionSelectButton = updateRegionSelectButton;
  window.disableRegionSelect = disableRegionSelect;
}
