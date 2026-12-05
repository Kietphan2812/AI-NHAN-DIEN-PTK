(() => {
  const MEDIAPIPE_WASM_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/wasm';
  const MEDIAPIPE_BUNDLE_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/vision_bundle.mjs';
  const EFFICIENTDET_MODEL_URL =
    'https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/int8/1/efficientdet_lite0.tflite';

  const COCO_VI_MAP = {
    person: ['Người', 'Con người', 'Chủ thể trong khung hình.'],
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
    laptop: ['Laptop', 'Thiết bị điện tử', 'Dùng để học tập, lập trình, làm việc và giải trí.'],
    mouse: ['Chuột máy tính', 'Thiết bị ngoại vi', 'Dùng để điều khiển con trỏ trên máy tính.'],
    remote: ['Điều khiển từ xa', 'Thiết bị điện tử', 'Dùng để điều khiển TV, điều hòa, quạt.'],
    keyboard: ['Bàn phím', 'Thiết bị ngoại vi', 'Dùng để nhập văn bản và gõ lệnh.'],
    'cell phone': ['Điện thoại', 'Thiết bị điện tử', 'Dùng để liên lạc, chụp ảnh và lướt web.'],
    book: ['Sách / Vở', 'Học tập & Văn phòng', 'Dùng để đọc tài liệu hoặc ghi chép.'],
    clock: ['Đồng hồ', 'Đồ gia dụng', 'Dùng để xem giờ và hẹn giờ.'],
    vase: ['Bình hoa', 'Trang trí', 'Dùng để cắm hoa trang trí.'],
    scissors: ['Cái kéo', 'Dụng cụ', 'Dùng để cắt giấy, vải hoặc bao bì.'],
    backpack: ['Ba lô', 'Phụ kiện', 'Dùng để đựng đồ cá nhân, sách vở.'],
    handbag: ['Túi xách', 'Phụ kiện', 'Dùng để mang theo đồ cá nhân.'],
    umbrella: ['Ô / Dù', 'Phụ kiện', 'Dùng để che mưa hoặc che nắng.'],
    toothbrush: ['Bàn chải đánh răng', 'Chăm sóc cá nhân', 'Dùng để vệ sinh răng miệng.'],
    'hair drier': ['Máy sấy tóc', 'Gia dụng', 'Dùng để làm khô và tạo kiểu tóc.'],
    cat: ['Con mèo', 'Động vật', 'Thú cưng trong gia đình.'],
    dog: ['Con chó', 'Động vật', 'Thú cưng trong gia đình.'],
  };

  const SAMPLE_SIZE = 192;
  const sampleCanvas = document.createElement('canvas');
  sampleCanvas.width = SAMPLE_SIZE;
  sampleCanvas.height = SAMPLE_SIZE;
  const sampleCtx = sampleCanvas.getContext('2d', { willReadFrequently: true });

  let detectorPromise = null;
  let detectorInstance = null;
  let detectorStatus = 'idle'; // idle | loading | ready | error
  let lastVideoTs = 0;

  async function initRealtimeDetector(onStatusChange) {
    if (detectorInstance) return detectorInstance;
    if (detectorStatus === 'error') return null;
    if (detectorPromise) return detectorPromise;

    detectorStatus = 'loading';
    if (onStatusChange) onStatusChange('loading');

    detectorPromise = (async () => {
      try {
        const visionPkg = await import(MEDIAPIPE_BUNDLE_URL);
        const fileset = await visionPkg.FilesetResolver.forVisionTasks(MEDIAPIPE_WASM_URL);
        try {
          detectorInstance = await visionPkg.ObjectDetector.createFromOptions(fileset, {
            baseOptions: { modelAssetPath: EFFICIENTDET_MODEL_URL, delegate: 'GPU' },
            runningMode: 'VIDEO',
            scoreThreshold: 0.34,
            maxResults: 5,
          });
        } catch {
          detectorInstance = await visionPkg.ObjectDetector.createFromOptions(fileset, {
            baseOptions: { modelAssetPath: EFFICIENTDET_MODEL_URL, delegate: 'CPU' },
            runningMode: 'VIDEO',
            scoreThreshold: 0.34,
            maxResults: 5,
          });
        }
        detectorStatus = 'ready';
        if (onStatusChange) onStatusChange('ready');
        return detectorInstance;
      } catch (err) {
        detectorStatus = 'error';
        if (onStatusChange) onStatusChange('error');
        console.warn('Edge detector unavailable:', err);
        return null;
      }
    })();

    return detectorPromise;
  }

  function snapshotPixels(sourceEl) {
    if (!sampleCtx) return null;
    const w = sourceEl.videoWidth || sourceEl.naturalWidth || 0;
    const h = sourceEl.videoHeight || sourceEl.naturalHeight || 0;
    if (!w || !h) return null;
    sampleCtx.drawImage(sourceEl, 0, 0, SAMPLE_SIZE, SAMPLE_SIZE);
    return sampleCtx.getImageData(0, 0, SAMPLE_SIZE, SAMPLE_SIZE).data;
  }

  function readRgb(pixels, px, py) {
    const x = Math.max(0, Math.min(SAMPLE_SIZE - 1, Math.round(px)));
    const y = Math.max(0, Math.min(SAMPLE_SIZE - 1, Math.round(py)));
    const i = (y * SAMPLE_SIZE + x) * 4;
    return [pixels[i], pixels[i + 1], pixels[i + 2]];
  }

  function rgbDist(a, b) {
    return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
  }

  function sampleEdgeStrip(pixels, x1, y1, x2, y2) {
    let r = 0;
    let g = 0;
    let b = 0;
    const steps = 5;
    for (let s = 0; s < steps; s += 1) {
      const t = s / (steps - 1);
      const [cr, cg, cb] = readRgb(pixels, x1 + (x2 - x1) * t, y1 + (y2 - y1) * t);
      r += cr;
      g += cg;
      b += cb;
    }
    return [r / steps, g / steps, b / steps];
  }

  function localGradient(pixels, x, y) {
    const left = readRgb(pixels, x - 2, y);
    const right = readRgb(pixels, x + 2, y);
    const top = readRgb(pixels, x, y - 2);
    const bottom = readRgb(pixels, x, y + 2);
    return rgbDist(left, right) + rgbDist(top, bottom);
  }

  /**
   * Inward-walking 24-ray silhouette snapper: walks from outside the bounding box inward
   * against 4-directional outer background colors + local Sobel gradients.
   */
  function traceObjectContour(pixels, box2d) {
    const [ymin, xmin, ymax, xmax] = box2d;
    const cxNorm = (xmin + xmax) / 2;
    const cyNorm = (ymin + ymax) / 2;
    const rxNorm = Math.max(18, (xmax - xmin) / 2);
    const ryNorm = Math.max(18, (ymax - ymin) / 2);

    const toPxX = (nx) => (nx / 1000) * SAMPLE_SIZE;
    const toPxY = (ny) => (ny / 1000) * SAMPLE_SIZE;

    const padX = Math.min(80, Math.max(20, rxNorm * 0.14));
    const padY = Math.min(80, Math.max(20, ryNorm * 0.14));

    const bgTop = sampleEdgeStrip(
      pixels,
      toPxX(xmin),
      toPxY(Math.max(0, ymin - padY)),
      toPxX(xmax),
      toPxY(Math.max(0, ymin - padY))
    );
    const bgBottom = sampleEdgeStrip(
      pixels,
      toPxX(xmin),
      toPxY(Math.min(1000, ymax + padY)),
      toPxX(xmax),
      toPxY(Math.min(1000, ymax + padY))
    );
    const bgLeft = sampleEdgeStrip(
      pixels,
      toPxX(Math.max(0, xmin - padX)),
      toPxY(ymin),
      toPxX(Math.max(0, xmin - padX)),
      toPxY(ymax)
    );
    const bgRight = sampleEdgeStrip(
      pixels,
      toPxX(Math.min(1000, xmax + padX)),
      toPxY(ymin),
      toPxX(Math.min(1000, xmax + padX)),
      toPxY(ymax)
    );

    const numRays = 24;
    const radii = [];

    for (let i = 0; i < numRays; i += 1) {
      const angle = (i / numRays) * Math.PI * 2;
      const cosA = Math.cos(angle);
      const sinA = Math.sin(angle);

      // Map ray onto rectangular box boundary first (so corners stay reachable, NOT forced into oval)
      const absCos = Math.abs(cosA);
      const absSin = Math.abs(sinA);
      const boxEdgeScale = 1 / Math.max(absCos || 0.001, absSin || 0.001);

      const hBg = cosA >= 0 ? bgRight : bgLeft;
      const vBg = sinA >= 0 ? bgBottom : bgTop;
      const wH = absCos * absCos;
      const wV = absSin * absSin;
      const localBg = [
        hBg[0] * wH + vBg[0] * wV,
        hBg[1] * wH + vBg[1] * wV,
        hBg[2] * wH + vBg[2] * wV,
      ];

      let hitT = 0.96;
      for (let t = 1.02; t >= 0.42; t -= 0.04) {
        const nx = cxNorm + cosA * rxNorm * boxEdgeScale * t;
        const ny = cyNorm + sinA * ryNorm * boxEdgeScale * t;
        if (nx <= 2 || nx >= 998 || ny <= 2 || ny >= 998) {
          hitT = Math.min(hitT, t);
          break;
        }
        const px = toPxX(nx);
        const py = toPxY(ny);
        const rgb = readRgb(pixels, px, py);
        const dBg = rgbDist(rgb, localBg);
        const grad = localGradient(pixels, px, py);

        if (dBg > 26 || grad > 38) {
          hitT = Math.min(1.0, t + 0.02);
          break;
        }
      }
      radii.push(hitT);
    }

    // Light 3-point median/clamp to remove single-ray noise while keeping real corners sharp
    const poly = [];
    for (let i = 0; i < numRays; i += 1) {
      const a = radii[(i - 1 + numRays) % numRays];
      const b = radii[i];
      const c = radii[(i + 1) % numRays];
      const sorted = [a, b, c].sort((u, v) => u - v);
      const t = b * 0.55 + sorted[1] * 0.45;

      const angle = (i / numRays) * Math.PI * 2;
      const cosA = Math.cos(angle);
      const sinA = Math.sin(angle);
      const boxEdgeScale = 1 / Math.max(Math.abs(cosA) || 0.001, Math.abs(sinA) || 0.001);

      const x = Math.max(
        0,
        Math.min(1000, Math.round(cxNorm + cosA * rxNorm * boxEdgeScale * t))
      );
      const y = Math.max(
        0,
        Math.min(1000, Math.round(cyNorm + sinA * ryNorm * boxEdgeScale * t))
      );
      poly.push([y, x]);
    }
    return poly;
  }

  function box2dToCornerPolygon(box2d) {
    if (!Array.isArray(box2d) || box2d.length !== 4) return null;
    const [ymin, xmin, ymax, xmax] = box2d;
    const mx = (xmin + xmax) / 2;
    const my = (ymin + ymax) / 2;
    return [
      [ymin, xmin],
      [ymin, mx],
      [ymin, xmax],
      [my, xmax],
      [ymax, xmax],
      [ymax, mx],
      [ymax, xmin],
      [my, xmin],
    ];
  }

  /**
   * Tight corner-preserving contour path (subtle bevels at vertices, never puffs into a giant oval).
   */
  function buildSmoothClosedSvgPath(screenPts) {
    const n = screenPts.length;
    if (n < 3) return '';
    const bevel = 0.22;
    let d = '';

    for (let i = 0; i < n; i += 1) {
      const prev = screenPts[(i - 1 + n) % n];
      const curr = screenPts[i];
      const next = screenPts[(i + 1) % n];

      const inX = curr.x + (prev.x - curr.x) * bevel;
      const inY = curr.y + (prev.y - curr.y) * bevel;
      const outX = curr.x + (next.x - curr.x) * bevel;
      const outY = curr.y + (next.y - curr.y) * bevel;

      if (i === 0) {
        d += `M ${inX.toFixed(1)} ${inY.toFixed(1)}`;
      } else {
        d += ` L ${inX.toFixed(1)} ${inY.toFixed(1)}`;
      }
      d += ` Q ${curr.x.toFixed(1)} ${curr.y.toFixed(1)} ${outX.toFixed(1)} ${outY.toFixed(1)}`;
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
    return {
      name: clean,
      category: 'Nhận diện nhanh',
      shortUse: `Đối tượng "${clean}" phát hiện trực tiếp.`,
    };
  }

  function detectFrameWithContours(videoEl, timestampMs) {
    if (!detectorInstance || !videoEl.videoWidth || !videoEl.videoHeight) return [];
    let res;
    try {
      const ts = Math.max(lastVideoTs + 1, Math.floor(timestampMs || performance.now()));
      lastVideoTs = ts;
      res = detectorInstance.detectForVideo(videoEl, ts);
    } catch (err) {
      console.warn('detectForVideo skipped:', err);
      return [];
    }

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

      const xmin = Math.max(0, Math.min(990, Math.round((box.originX / vw) * 1000)));
      const ymin = Math.max(0, Math.min(990, Math.round((box.originY / vh) * 1000)));
      const xmax = Math.max(
        xmin + 10,
        Math.min(1000, Math.round(((box.originX + box.width) / vw) * 1000))
      );
      const ymax = Math.max(
        ymin + 10,
        Math.min(1000, Math.round(((box.originY + box.height) / vh) * 1000))
      );
      const box2d = [ymin, xmin, ymax, xmax];

      const polygon = pixels ? traceObjectContour(pixels, box2d) : box2dToCornerPolygon(box2d);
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
    if (!sourceEl || !box2d) return box2dToCornerPolygon(box2d);
    const pixels = snapshotPixels(sourceEl);
    if (!pixels) return box2dToCornerPolygon(box2d);
    return traceObjectContour(pixels, box2d);
  }

  function getDetectorStatus() {
    return detectorStatus;
  }

  window.RealtimeVision = {
    initRealtimeDetector,
    detectFrameWithContours,
    buildSmoothClosedSvgPath,
    box2dToSmoothOctagon: box2dToCornerPolygon,
    refinePolygon,
    getDetectorStatus,
  };
})();
