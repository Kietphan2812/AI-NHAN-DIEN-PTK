(() => {
  const MEDIAPIPE_WASM_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/wasm';
  const MEDIAPIPE_BUNDLE_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/vision_bundle.mjs';
  const EFFICIENTDET_MODEL_URL =
    'https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/float16/1/efficientdet_lite0.tflite';
  const MAGIC_TOUCH_MODEL_URL =
    'https://storage.googleapis.com/mediapipe-models/interactive_segmenter/magic_touch/float32/1/magic_touch.tflite';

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

  // Compact offscreen canvas for fast ObjectDetector input (~4x faster than full 1280x960)
  const detCanvas = document.createElement('canvas');
  detCanvas.width = 320;
  detCanvas.height = 240;
  const detCtx = detCanvas.getContext('2d');

  // Grid canvas for <1ms BFS foreground segmentation & Moore-Neighbor contour extraction
  const GRID_SIZE = 128;
  const gridCanvas = document.createElement('canvas');
  gridCanvas.width = GRID_SIZE;
  gridCanvas.height = GRID_SIZE;
  const gridCtx = gridCanvas.getContext('2d', { willReadFrequently: true });

  let visionPkgRef = null;
  let filesetRef = null;
  let detectorPromise = null;
  let detectorInstance = null;
  let detectorStatus = 'idle'; // idle | loading | ready | error
  let segmenterPromise = null;
  let segmenterInstance = null;
  let lastVideoTs = 0;

  async function ensureFileset() {
    if (filesetRef) return filesetRef;
    visionPkgRef = await import(MEDIAPIPE_BUNDLE_URL);
    filesetRef = await visionPkgRef.FilesetResolver.forVisionTasks(MEDIAPIPE_WASM_URL);
    return filesetRef;
  }

  async function initRealtimeDetector(onStatusChange) {
    if (detectorInstance) return detectorInstance;
    if (detectorStatus === 'error') return null;
    if (detectorPromise) return detectorPromise;

    detectorStatus = 'loading';
    if (onStatusChange) onStatusChange('loading');

    detectorPromise = (async () => {
      try {
        const fileset = await ensureFileset();
        try {
          detectorInstance = await visionPkgRef.ObjectDetector.createFromOptions(fileset, {
            baseOptions: { modelAssetPath: EFFICIENTDET_MODEL_URL, delegate: 'GPU' },
            runningMode: 'VIDEO',
            scoreThreshold: 0.34,
            maxResults: 5,
          });
        } catch {
          detectorInstance = await visionPkgRef.ObjectDetector.createFromOptions(fileset, {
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

  async function initSegmenter() {
    if (segmenterInstance) return segmenterInstance;
    if (segmenterPromise) return segmenterPromise;

    segmenterPromise = (async () => {
      try {
        const fileset = await ensureFileset();
        try {
          segmenterInstance = await visionPkgRef.InteractiveSegmenter.createFromOptions(fileset, {
            baseOptions: { modelAssetPath: MAGIC_TOUCH_MODEL_URL, delegate: 'GPU' },
            outputCategoryMask: true,
            outputConfidenceMasks: false,
          });
        } catch {
          segmenterInstance = await visionPkgRef.InteractiveSegmenter.createFromOptions(fileset, {
            baseOptions: { modelAssetPath: MAGIC_TOUCH_MODEL_URL, delegate: 'CPU' },
            outputCategoryMask: true,
            outputConfidenceMasks: false,
          });
        }
        return segmenterInstance;
      } catch (err) {
        console.warn('InteractiveSegmenter unavailable:', err);
        return null;
      }
    })();

    return segmenterPromise;
  }

  function snapshotGridPixels(sourceEl) {
    if (!gridCtx || !sourceEl) return null;
    const w = sourceEl.videoWidth || sourceEl.naturalWidth || 0;
    const h = sourceEl.videoHeight || sourceEl.naturalHeight || 0;
    if (!w || !h) return null;
    gridCtx.drawImage(sourceEl, 0, 0, GRID_SIZE, GRID_SIZE);
    return gridCtx.getImageData(0, 0, GRID_SIZE, GRID_SIZE).data;
  }

  function readRgb(pixels, x, y) {
    const cx = Math.max(0, Math.min(GRID_SIZE - 1, x));
    const cy = Math.max(0, Math.min(GRID_SIZE - 1, y));
    const i = (cy * GRID_SIZE + cx) * 4;
    return [pixels[i], pixels[i + 1], pixels[i + 2]];
  }

  function rgbDist(a, b) {
    return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
  }

  function rdpSimplify(points, epsilon) {
    if (points.length <= 4) return points;
    let maxDist = 0;
    let index = 0;
    const start = points[0];
    const end = points[points.length - 1];
    const dx = end[1] - start[1];
    const dy = end[0] - start[0];
    const lenSq = dx * dx + dy * dy;

    for (let i = 1; i < points.length - 1; i += 1) {
      const p = points[i];
      let d;
      if (lenSq === 0) {
        d = Math.hypot(p[0] - start[0], p[1] - start[1]);
      } else {
        const t = ((p[1] - start[1]) * dx + (p[0] - start[0]) * dy) / lenSq;
        const projX = start[1] + t * dx;
        const projY = start[0] + t * dy;
        d = Math.hypot(p[0] - projY, p[1] - projX);
      }
      if (d > maxDist) {
        maxDist = d;
        index = i;
      }
    }

    if (maxDist > epsilon) {
      const left = rdpSimplify(points.slice(0, index + 1), epsilon);
      const right = rdpSimplify(points.slice(index), epsilon);
      return left.slice(0, -1).concat(right);
    }
    return [start, end];
  }

  /**
   * Moore-Neighbor 8-connected boundary tracer on a binary mask (0 or 1) of size w x h.
   * Returns normalized [[y, x], ...] polygon coordinates in 0..1000.
   */
  function traceMaskBoundary(mask, w, h) {
    let sx = -1;
    let sy = -1;
    outer: for (let y = 0; y < h; y += 1) {
      for (let x = 0; x < w; x += 1) {
        if (mask[y * w + x] > 0) {
          sx = x;
          sy = y;
          break outer;
        }
      }
    }
    if (sx === -1) return null;

    const dirs = [
      [0, -1],
      [1, -1],
      [1, 0],
      [1, 1],
      [0, 1],
      [-1, 1],
      [-1, 0],
      [-1, -1],
    ];
    const isFg = (x, y) => x >= 0 && x < w && y >= 0 && y < h && mask[y * w + x] > 0;
    const rawBoundary = [];
    let cx = sx;
    let cy = sy;
    let backtrack = 6;
    const maxSteps = w * h;

    for (let step = 0; step < maxSteps; step += 1) {
      rawBoundary.push([(cy / h) * 1000, (cx / w) * 1000]);
      let moved = false;
      for (let k = 0; k < 8; k += 1) {
        const idx = (backtrack + k) % 8;
        const nx = cx + dirs[idx][0];
        const ny = cy + dirs[idx][1];
        if (isFg(nx, ny)) {
          backtrack = (idx + 5) % 8;
          cx = nx;
          cy = ny;
          moved = true;
          break;
        }
      }
      if (!moved || (cx === sx && cy === sy && rawBoundary.length > 3)) {
        break;
      }
    }

    if (rawBoundary.length < 4) return null;
    const simplified = rdpSimplify(rawBoundary, 14);
    if (simplified.length < 4) return null;
    return simplified.slice(0, 48).map(([y, x]) => [
      Math.max(0, Math.min(1000, Math.round(y))),
      Math.max(0, Math.min(1000, Math.round(x))),
    ]);
  }

  /**
   * Fast <1.5ms BFS region-growing foreground mask + Moore-Neighbor contour extraction inside box2d.
   */
  function extractConnectedForegroundContour(pixels, box2d) {
    if (!pixels || !box2d) return box2dToCornerPolygon(box2d);
    const [ymin, xmin, ymax, xmax] = box2d;
    const gx0 = Math.max(0, Math.floor((xmin / 1000) * GRID_SIZE));
    const gy0 = Math.max(0, Math.floor((ymin / 1000) * GRID_SIZE));
    const gx1 = Math.min(GRID_SIZE - 1, Math.ceil((xmax / 1000) * GRID_SIZE));
    const gy1 = Math.min(GRID_SIZE - 1, Math.ceil((ymax / 1000) * GRID_SIZE));
    const bw = gx1 - gx0 + 1;
    const bh = gy1 - gy0 + 1;
    if (bw < 6 || bh < 6) return box2dToCornerPolygon(box2d);

    // Sample 4 directional background strips just outside box bounds
    const pad = Math.max(2, Math.round(Math.min(bw, bh) * 0.1));
    const sampleStripAvg = (x0, y0, x1, y1) => {
      let r = 0, g = 0, b = 0, c = 0;
      for (let s = 0; s < 6; s += 1) {
        const t = s / 5;
        const [cr, cg, cb] = readRgb(pixels, Math.round(x0 + (x1 - x0) * t), Math.round(y0 + (y1 - y0) * t));
        r += cr; g += cg; b += cb; c += 1;
      }
      return [r / c, g / c, b / c];
    };

    const bgTop = sampleStripAvg(gx0, gy0 - pad, gx1, gy0 - pad);
    const bgBottom = sampleStripAvg(gx0, gy1 + pad, gx1, gy1 + pad);
    const bgLeft = sampleStripAvg(gx0 - pad, gy0, gx0 - pad, gy1);
    const bgRight = sampleStripAvg(gx1 + pad, gy0, gx1 + pad, gy1);

    // Core sample near center of object
    const midX = Math.floor((gx0 + gx1) / 2);
    const midY = Math.floor((gy0 + gy1) / 2);
    const coreRgb = sampleStripAvg(midX - 2, midY - 2, midX + 2, midY + 2);

    const cand = new Uint8Array(GRID_SIZE * GRID_SIZE);
    for (let y = gy0; y <= gy1; y += 1) {
      const ry = (y - gy0) / Math.max(1, bh - 1);
      for (let x = gx0; x <= gx1; x += 1) {
        const rx = (x - gx0) / Math.max(1, bw - 1);
        const rgb = readRgb(pixels, x, y);

        // Blend nearest directional outside background
        const hBg = rx < 0.5 ? bgLeft : bgRight;
        const vBg = ry < 0.5 ? bgTop : bgBottom;
        const wx = Math.abs(rx - 0.5);
        const wy = Math.abs(ry - 0.5);
        const wSum = wx + wy || 1;
        const localBg = [
          (hBg[0] * wx + vBg[0] * wy) / wSum,
          (hBg[1] * wx + vBg[1] * wy) / wSum,
          (hBg[2] * wx + vBg[2] * wy) / wSum,
        ];

        const dBg = rgbDist(rgb, localBg);
        const dCore = rgbDist(rgb, coreRgb);
        const grad =
          rgbDist(readRgb(pixels, x - 1, y), readRgb(pixels, x + 1, y)) +
          rgbDist(readRgb(pixels, x, y - 1), readRgb(pixels, x, y + 1));

        // Seed center core + foreground pixels clearly different from local background
        const inCoreBox = Math.abs(rx - 0.5) < 0.16 && Math.abs(ry - 0.5) < 0.16;
        if (inCoreBox || dBg > 24 || (dCore < dBg * 0.92 && dBg > 12) || grad > 36) {
          cand[y * GRID_SIZE + x] = 1;
        }
      }
    }

    // BFS connected component starting from center seed inside [gx0..gx1, gy0..gy1]
    const connected = new Uint8Array(GRID_SIZE * GRID_SIZE);
    const queue = new Int32Array(bw * bh);
    let head = 0;
    let tail = 0;
    const seedIdx = midY * GRID_SIZE + midX;
    connected[seedIdx] = 1;
    queue[tail++] = seedIdx;

    while (head < tail) {
      const idx = queue[head++];
      const x = idx % GRID_SIZE;
      const y = (idx - x) / GRID_SIZE;
      const neighbors = [
        [x - 1, y],
        [x + 1, y],
        [x, y - 1],
        [x, y + 1],
      ];
      for (const [nx, ny] of neighbors) {
        if (nx < gx0 || nx > gx1 || ny < gy0 || ny > gy1) continue;
        const nIdx = ny * GRID_SIZE + nx;
        if (!connected[nIdx] && cand[nIdx]) {
          connected[nIdx] = 1;
          queue[tail++] = nIdx;
        }
      }
    }

    // Require reasonable fill inside box; otherwise fall back to clean corner polygon
    if (tail < Math.max(8, bw * bh * 0.14)) {
      return box2dToCornerPolygon(box2d);
    }

    // 3x3 morphological hole-fill pass inside box
    const filled = new Uint8Array(connected);
    for (let y = gy0 + 1; y < gy1; y += 1) {
      for (let x = gx0 + 1; x < gx1; x += 1) {
        const idx = y * GRID_SIZE + x;
        if (filled[idx]) continue;
        let neighborsFg = 0;
        for (let dy = -1; dy <= 1; dy += 1) {
          for (let dx = -1; dx <= 1; dx += 1) {
            if (connected[(y + dy) * GRID_SIZE + (x + dx)]) neighborsFg += 1;
          }
        }
        if (neighborsFg >= 5) filled[idx] = 1;
      }
    }

    return traceMaskBoundary(filled, GRID_SIZE, GRID_SIZE) || box2dToCornerPolygon(box2d);
  }

  function box2dToCornerPolygon(box2d) {
    if (!Array.isArray(box2d) || box2d.length !== 4) return null;
    const [ymin, xmin, ymax, xmax] = box2d;
    const mx = Math.round((xmin + xmax) / 2);
    const my = Math.round((ymin + ymax) / 2);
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

  function buildSmoothClosedSvgPath(screenPts) {
    const n = screenPts.length;
    if (n < 3) return '';
    const bevel = 0.16;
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
    if (!detectorInstance || !videoEl.videoWidth || !videoEl.videoHeight || !detCtx) return [];

    // Resize video into compact 320x240 canvas for consistent fast GPU/CPU inference
    detCtx.drawImage(videoEl, 0, 0, detCanvas.width, detCanvas.height);

    let res;
    try {
      const ts = Math.max(lastVideoTs + 1, Math.floor(timestampMs || performance.now()));
      lastVideoTs = ts;
      res = detectorInstance.detectForVideo(detCanvas, ts);
    } catch (err) {
      console.warn('detectForVideo skipped:', err);
      return [];
    }

    const detections = Array.isArray(res?.detections) ? res.detections : [];
    if (detections.length === 0) return [];

    const pixels = snapshotGridPixels(videoEl);
    const dw = detCanvas.width;
    const dh = detCanvas.height;

    return detections.slice(0, 5).map((det, idx) => {
      const cat = det.categories?.[0];
      const rawName = cat?.categoryName || 'object';
      const score = Math.max(1, Math.min(99, Math.round((cat?.score || 0.7) * 100)));
      const box = det.boundingBox || { originX: 0, originY: 0, width: 80, height: 80 };

      const xmin = Math.max(0, Math.min(990, Math.round((box.originX / dw) * 1000)));
      const ymin = Math.max(0, Math.min(990, Math.round((box.originY / dh) * 1000)));
      const xmax = Math.max(
        xmin + 10,
        Math.min(1000, Math.round(((box.originX + box.width) / dw) * 1000))
      );
      const ymax = Math.max(
        ymin + 10,
        Math.min(1000, Math.round(((box.originY + box.height) / dh) * 1000))
      );
      const box2d = [ymin, xmin, ymax, xmax];

      const polygon = extractConnectedForegroundContour(pixels, box2d);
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
    const pixels = snapshotGridPixels(sourceEl);
    return extractConnectedForegroundContour(pixels, box2d);
  }

  /**
   * Neural pixel-level segmentation via MediaPipe InteractiveSegmenter (magic_touch)
   * clipped cleanly within each object's box_2d and converted into a crisp polygon.
   */
  async function refineItemsWithMagicTouch(sourceEl, items) {
    if (!sourceEl || !Array.isArray(items) || items.length === 0) return false;
    const seg = await initSegmenter();
    if (!seg) return false;

    const sw = sourceEl.videoWidth || sourceEl.naturalWidth || 0;
    const sh = sourceEl.videoHeight || sourceEl.naturalHeight || 0;
    if (!sw || !sh) return false;

    let updated = false;
    for (const item of items) {
      if (!Array.isArray(item.box_2d) || item.box_2d.length !== 4) continue;
      const [ymin, xmin, ymax, xmax] = item.box_2d;
      const kx = Math.max(0.01, Math.min(0.99, (xmin + xmax) / 2000));
      const ky = Math.max(0.01, Math.min(0.99, (ymin + ymax) / 2000));

      try {
        const res = seg.segment(sourceEl, { keypoint: { x: kx, y: ky } });
        const mask = res?.categoryMask;
        if (!mask) continue;

        const mw = mask.width;
        const mh = mask.height;
        const arr = mask.getAsUint8Array();
        const px = Math.max(0, Math.min(mw - 1, Math.round(kx * mw)));
        const py = Math.max(0, Math.min(mh - 1, Math.round(ky * mh)));
        const fgVal = arr[py * mw + px];

        // Clip mask strictly inside [box_2d +/- 4%] to prevent leaking into neighbor items
        const bx0 = Math.max(0, Math.floor(((xmin - 40) / 1000) * mw));
        const by0 = Math.max(0, Math.floor(((ymin - 40) / 1000) * mh));
        const bx1 = Math.min(mw - 1, Math.ceil(((xmax + 40) / 1000) * mw));
        const by1 = Math.min(mh - 1, Math.ceil(((ymax + 40) / 1000) * mh));

        // Downsample clipped mask into GRID_SIZE x GRID_SIZE for fast clean Moore-Neighbor tracing
        const clipped = new Uint8Array(GRID_SIZE * GRID_SIZE);
        let fgCount = 0;
        const gx0 = Math.max(0, Math.floor((bx0 / mw) * GRID_SIZE));
        const gy0 = Math.max(0, Math.floor((by0 / mh) * GRID_SIZE));
        const gx1 = Math.min(GRID_SIZE - 1, Math.ceil((bx1 / mw) * GRID_SIZE));
        const gy1 = Math.min(GRID_SIZE - 1, Math.ceil((by1 / mh) * GRID_SIZE));
        const boxArea = Math.max(1, (gx1 - gx0 + 1) * (gy1 - gy0 + 1));

        for (let gy = gy0; gy <= gy1; gy += 1) {
          const sy = Math.min(mh - 1, Math.floor((gy / GRID_SIZE) * mh));
          for (let gx = gx0; gx <= gx1; gx += 1) {
            const sx = Math.min(mw - 1, Math.floor((gx / GRID_SIZE) * mw));
            if (arr[sy * mw + sx] === fgVal) {
              clipped[gy * GRID_SIZE + gx] = 1;
              fgCount += 1;
            }
          }
        }

        const fillRatio = fgCount / boxArea;
        if (fillRatio > 0.12 && fillRatio < 0.94) {
          const poly = traceMaskBoundary(clipped, GRID_SIZE, GRID_SIZE);
          if (poly && poly.length >= 4) {
            item.polygon = poly;
            updated = true;
          }
        }
      } catch (err) {
        console.warn('magic_touch segment skipped:', err);
      }
    }
    return updated;
  }

  function getDetectorStatus() {
    return detectorStatus;
  }

  window.RealtimeVision = {
    initRealtimeDetector,
    initSegmenter,
    detectFrameWithContours,
    buildSmoothClosedSvgPath,
    box2dToSmoothOctagon: box2dToCornerPolygon,
    refinePolygon,
    refineItemsWithMagicTouch,
    getDetectorStatus,
  };
})();
