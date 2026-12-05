(() => {
  const MEDIAPIPE_WASM_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/wasm';
  const MEDIAPIPE_BUNDLE_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/vision_bundle.mjs';
  const EFFICIENTDET_MODEL_URL =
    'https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/float16/1/efficientdet_lite0.tflite';

  const COCO_VI_MAP = {
    person: ['Người', 'Con người', 'Chủ thể đang xuất hiện trong khung hình.'],
    bicycle: ['Xe đạp', 'Phương tiện', 'Dùng để di chuyển, tập thể dục.'],
    car: ['Ô tô', 'Phương tiện', 'Phương tiện di chuyển đường bộ.'],
    motorcycle: ['Xe máy', 'Phương tiện', 'Phương tiện di chuyển hai bánh.'],
    bottle: ['Chai / Bình nước', 'Đồ gia dụng', 'Dùng để đựng nước hoặc chất lỏng.'],
    'wine glass': ['Ly thủy tinh', 'Đồ gia dụng', 'Dùng để đựng đồ uống.'],
    cup: ['Cốc / Ly', 'Đồ gia dụng', 'Dùng để uống nước, trà, cà phê.'],
    fork: ['Nĩa', 'Dụng cụ ăn', 'Dùng để gắp thức ăn.'],
    knife: ['Dao', 'Dụng cụ bếp', 'Dùng để cắt, thái thực phẩm.'],
    spoon: ['Thìa / Muỗng', 'Dụng cụ ăn', 'Dùng để múc thức ăn hoặc khuấy đồ uống.'],
    bowl: ['Bát / Tô', 'Đồ gia dụng', 'Dùng để đựng cơm, canh hoặc thức ăn.'],
    banana: ['Quả chuối', 'Thực phẩm', 'Trái cây ăn trực tiếp, giàu kali.'],
    apple: ['Quả táo', 'Thực phẩm', 'Trái cây ăn tươi giàu chất xơ.'],
    orange: ['Quả cam', 'Thực phẩm', 'Trái cây giàu vitamin C.'],
    chair: ['Ghế ngồi', 'Nội thất', 'Dùng để ngồi làm việc hoặc nghỉ ngơi.'],
    couch: ['Ghế sofa', 'Nội thất', 'Dùng để ngồi tiếp khách hoặc thư giãn.'],
    'potted plant': ['Cây cảnh', 'Thực vật', 'Dùng để trang trí và lọc không khí.'],
    bed: ['Giường ngủ', 'Nội thất', 'Dùng để nghỉ ngơi và ngủ.'],
    'dining table': ['Bàn', 'Nội thất', 'Bề mặt dùng để làm việc hoặc ăn uống.'],
    tv: ['Màn hình / TV', 'Thiết bị điện tử', 'Dùng để hiển thị hình ảnh, xem tin tức/giải trí.'],
    laptop: ['Máy tính xách tay (Laptop)', 'Thiết bị điện tử', 'Dùng để học tập, lập trình, làm việc và giải trí.'],
    mouse: ['Chuột máy tính', 'Thiết bị ngoại vi', 'Dùng để điều khiển con trỏ và thao tác trên máy tính.'],
    remote: ['Điều khiển từ xa', 'Thiết bị điện tử', 'Dùng để điều khiển TV, điều hòa hoặc quạt.'],
    keyboard: ['Bàn phím', 'Thiết bị ngoại vi', 'Dùng để nhập văn bản và gõ lệnh.'],
    'cell phone': ['Điện thoại di động', 'Thiết bị điện tử', 'Dùng để liên lạc, chụp ảnh và truy cập internet.'],
    book: ['Sách / Vở / Tài liệu', 'Học tập & Văn phòng', 'Dùng để đọc kiến thức hoặc ghi chép.'],
    clock: ['Đồng hồ', 'Đồ gia dụng', 'Dùng để xem giờ và quản lý thời gian.'],
    vase: ['Bình hoa', 'Trang trí', 'Dùng để cắm hoa trang trí.'],
    scissors: ['Cái kéo', 'Dụng cụ', 'Dùng để cắt giấy, vải hoặc bao bì.'],
    backpack: ['Ba lô', 'Phụ kiện', 'Dùng để đựng sách vở, laptop khi di chuyển.'],
    handbag: ['Túi xách', 'Phụ kiện', 'Dùng để mang theo đồ cá nhân.'],
    umbrella: ['Ô / Dù', 'Phụ kiện', 'Dùng để che mưa hoặc che nắng.'],
    toothbrush: ['Bàn chải đánh răng', 'Chăm sóc cá nhân', 'Dùng để vệ sinh răng miệng.'],
    'hair drier': ['Máy sấy tóc', 'Thiết bị gia dụng', 'Dùng để làm khô và tạo kiểu tóc.'],
    cat: ['Con mèo', 'Động vật', 'Thú cưng trong gia đình.'],
    dog: ['Con chó', 'Động vật', 'Thú cưng trong gia đình.'],
  };

  const sampleCanvas = document.createElement('canvas');
  sampleCanvas.width = 128;
  sampleCanvas.height = 128;
  const sampleCtx = sampleCanvas.getContext('2d', { willReadFrequently: true });

  let detectorPromise = null;
  let detectorInstance = null;
  let detectorFailed = false;

  async function initRealtimeDetector() {
    if (detectorInstance) return detectorInstance;
    if (detectorFailed) return null;
    if (detectorPromise) return detectorPromise;

    detectorPromise = (async () => {
      try {
        const visionPkg = await import(MEDIAPIPE_BUNDLE_URL);
        const fileset = await visionPkg.FilesetResolver.forVisionTasks(MEDIAPIPE_WASM_URL);
        try {
          detectorInstance = await visionPkg.ObjectDetector.createFromOptions(fileset, {
            baseOptions: { modelAssetPath: EFFICIENTDET_MODEL_URL, delegate: 'GPU' },
            runningMode: 'VIDEO',
            scoreThreshold: 0.36,
            maxResults: 5,
          });
        } catch {
          detectorInstance = await visionPkg.ObjectDetector.createFromOptions(fileset, {
            baseOptions: { modelAssetPath: EFFICIENTDET_MODEL_URL, delegate: 'CPU' },
            runningMode: 'VIDEO',
            scoreThreshold: 0.36,
            maxResults: 5,
          });
        }
        return detectorInstance;
      } catch (err) {
        detectorFailed = true;
        console.warn('Realtime detector unavailable, falling back to Cloud AI:', err);
        return null;
      }
    })();

    return detectorPromise;
  }

  function snapshotPixels(videoEl) {
    if (!sampleCtx || !videoEl.videoWidth || !videoEl.videoHeight) return null;
    sampleCtx.drawImage(videoEl, 0, 0, sampleCanvas.width, sampleCanvas.height);
    return sampleCtx.getImageData(0, 0, sampleCanvas.width, sampleCanvas.height).data;
  }

  function colorDistanceAt(pixels, w, h, px, py, refR, refG, refB) {
    const x = Math.max(0, Math.min(w - 1, Math.round(px)));
    const y = Math.max(0, Math.min(h - 1, Math.round(py)));
    const idx = (y * w + x) * 4;
    const dr = pixels[idx] - refR;
    const dg = pixels[idx + 1] - refG;
    const db = pixels[idx + 2] - refB;
    return Math.sqrt(dr * dr + dg * dg + db * db);
  }

  /**
   * Trace a 16-point organic contour inside the detected bounds using radial color contrast.
   */
  function traceObjectContour(pixels, box2d) {
    const [ymin, xmin, ymax, xmax] = box2d;
    const w = sampleCanvas.width;
    const h = sampleCanvas.height;
    const cxNorm = (xmin + xmax) / 2;
    const cyNorm = (ymin + ymax) / 2;
    const rxNorm = Math.max(20, (xmax - xmin) / 2);
    const ryNorm = Math.max(20, (ymax - ymin) / 2);

    const cx = (cxNorm / 1000) * w;
    const cy = (cyNorm / 1000) * h;

    // Average a small 3x3 core sample at object center
    let sumR = 0;
    let sumG = 0;
    let sumB = 0;
    let count = 0;
    for (let dy = -1; dy <= 1; dy += 1) {
      for (let dx = -1; dx <= 1; dx += 1) {
        const sx = Math.max(0, Math.min(w - 1, Math.round(cx + dx)));
        const sy = Math.max(0, Math.min(h - 1, Math.round(cy + dy)));
        const idx = (sy * w + sx) * 4;
        sumR += pixels[idx];
        sumG += pixels[idx + 1];
        sumB += pixels[idx + 2];
        count += 1;
      }
    }
    const coreR = sumR / count;
    const coreG = sumG / count;
    const coreB = sumB / count;

    // Estimate background color around outer corners of the box
    const corners = [
      [xmin, ymin],
      [xmax, ymin],
      [xmax, ymax],
      [xmin, ymax],
    ];
    let bgR = 0;
    let bgG = 0;
    let bgB = 0;
    for (const [bx, by] of corners) {
      const px = Math.max(0, Math.min(w - 1, Math.round((bx / 1000) * w)));
      const py = Math.max(0, Math.min(h - 1, Math.round((by / 1000) * h)));
      const idx = (py * w + px) * 4;
      bgR += pixels[idx];
      bgG += pixels[idx + 1];
      bgB += pixels[idx + 2];
    }
    bgR /= 4;
    bgG /= 4;
    bgB /= 4;

    const coreBgDist = Math.hypot(coreR - bgR, coreG - bgG, coreB - bgB);
    const numRays = 16;
    const rawRadii = [];

    for (let i = 0; i < numRays; i += 1) {
      const angle = (i / numRays) * Math.PI * 2;
      const cosA = Math.cos(angle);
      const sinA = Math.sin(angle);
      let hitFrac = 0.88;

      if (coreBgDist > 18) {
        for (let step = 3; step <= 10; step += 1) {
          const frac = step / 10;
          const sx = ((cxNorm + cosA * rxNorm * frac) / 1000) * w;
          const sy = ((cyNorm + sinA * ryNorm * frac) / 1000) * h;
          const dCore = colorDistanceAt(pixels, w, h, sx, sy, coreR, coreG, coreB);
          const dBg = colorDistanceAt(pixels, w, h, sx, sy, bgR, bgG, bgB);
          if (dBg < dCore * 0.72 && dCore > 24) {
            hitFrac = Math.max(0.45, frac - 0.06);
            break;
          }
        }
      } else {
        // Gentle rounded organic contour when contrast is subtle
        hitFrac = 0.86 + 0.06 * Math.cos(angle * 2);
      }
      rawRadii.push(hitFrac);
    }

    // Smooth radial distances with circular neighbor average
    const poly = [];
    for (let i = 0; i < numRays; i += 1) {
      const prev = rawRadii[(i - 1 + numRays) % numRays];
      const curr = rawRadii[i];
      const next = rawRadii[(i + 1) % numRays];
      const smoothed = prev * 0.25 + curr * 0.5 + next * 0.25;
      const angle = (i / numRays) * Math.PI * 2;
      const x = Math.max(0, Math.min(1000, Math.round(cxNorm + Math.cos(angle) * rxNorm * smoothed)));
      const y = Math.max(0, Math.min(1000, Math.round(cyNorm + Math.sin(angle) * ryNorm * smoothed)));
      poly.push([y, x]);
    }
    return poly;
  }

  function box2dToSmoothPolygon(box2d) {
    if (!Array.isArray(box2d) || box2d.length !== 4) return null;
    const [ymin, xmin, ymax, xmax] = box2d;
    const cx = (xmin + xmax) / 2;
    const cy = (ymin + ymax) / 2;
    const rx = (xmax - xmin) / 2;
    const ry = (ymax - ymin) / 2;
    const pts = [];
    for (let i = 0; i < 12; i += 1) {
      const a = (i / 12) * Math.PI * 2;
      pts.push([
        Math.max(0, Math.min(1000, Math.round(cy + Math.sin(a) * ry * 0.94))),
        Math.max(0, Math.min(1000, Math.round(cx + Math.cos(a) * rx * 0.94))),
      ]);
    }
    return pts;
  }

  function buildSmoothClosedSvgPath(screenPts) {
    const n = screenPts.length;
    if (n < 3) return '';
    const last = screenPts[n - 1];
    const first = screenPts[0];
    let d = `M ${((last.x + first.x) / 2).toFixed(1)} ${((last.y + first.y) / 2).toFixed(1)}`;
    for (let i = 0; i < n; i += 1) {
      const curr = screenPts[i];
      const next = screenPts[(i + 1) % n];
      const midX = (curr.x + next.x) / 2;
      const midY = (curr.y + next.y) / 2;
      d += ` Q ${curr.x.toFixed(1)} ${curr.y.toFixed(1)} ${midX.toFixed(1)} ${midY.toFixed(1)}`;
    }
    return d + ' Z';
  }

  function translateLabel(rawName) {
    const key = String(rawName || '').toLowerCase();
    if (COCO_VI_MAP[key]) {
      const [name, category, shortUse] = COCO_VI_MAP[key];
      return { name, category, shortUse };
    }
    const clean = key ? key.charAt(0).toUpperCase() + key.slice(1) : 'Đối tượng';
    return { name: clean, category: 'Nhận diện nhanh', shortUse: `Đối tượng "${clean}" phát hiện trực tiếp.` };
  }

  function detectFrameWithContours(videoEl, timestampMs) {
    if (!detectorInstance || !videoEl.videoWidth || !videoEl.videoHeight) return [];
    const res = detectorInstance.detectForVideo(videoEl, timestampMs);
    const detections = Array.isArray(res?.detections) ? res.detections : [];
    if (detections.length === 0) return [];

    const pixels = snapshotPixels(videoEl);
    const vw = videoEl.videoWidth;
    const vh = videoEl.videoHeight;

    return detections.slice(0, 5).map((det, idx) => {
      const cat = det.categories?.[0];
      const rawName = cat?.categoryName || 'object';
      const score = Math.max(1, Math.min(99, Math.round((cat?.score || 0.7) * 100)));
      const box = det.boundingBox || { originX: 0, originY: 0, width: 100, height: 100 };

      const xmin = Math.max(0, Math.min(995, Math.round((box.originX / vw) * 1000)));
      const ymin = Math.max(0, Math.min(995, Math.round((box.originY / vh) * 1000)));
      const xmax = Math.max(xmin + 10, Math.min(1000, Math.round(((box.originX + box.width) / vw) * 1000)));
      const ymax = Math.max(ymin + 10, Math.min(1000, Math.round(((box.originY + box.height) / vh) * 1000)));
      const box2d = [ymin, xmin, ymax, xmax];

      const polygon = pixels ? traceObjectContour(pixels, box2d) : box2dToSmoothPolygon(box2d);
      const vi = translateLabel(rawName);
      return {
        index: idx + 1,
        objectName: vi.name,
        category: vi.category,
        confidenceScore: score,
        confidence: score >= 80 ? 'Cao' : score >= 55 ? 'Trung bình' : 'Thấp',
        box_2d: box2d,
        polygon,
        shortUse: vi.shortUse,
        uses: [vi.shortUse],
        howToUse: '',
        proInsights: '',
        safetyNotes: '',
        source: 'realtime',
      };
    });
  }

  function refinePolygon(sourceEl, box2d) {
    if (!sourceEl || !box2d) return box2dToSmoothPolygon(box2d);
    const w = sourceEl.videoWidth || sourceEl.naturalWidth || 0;
    const h = sourceEl.videoHeight || sourceEl.naturalHeight || 0;
    if (!w || !h || !sampleCtx) return box2dToSmoothPolygon(box2d);
    sampleCtx.drawImage(sourceEl, 0, 0, sampleCanvas.width, sampleCanvas.height);
    const pixels = sampleCtx.getImageData(0, 0, sampleCanvas.width, sampleCanvas.height).data;
    return traceObjectContour(pixels, box2d);
  }

  window.RealtimeVision = {
    initRealtimeDetector,
    detectFrameWithContours,
    buildSmoothClosedSvgPath,
    box2dToSmoothOctagon: box2dToSmoothPolygon,
    refinePolygon,
  };
})();
