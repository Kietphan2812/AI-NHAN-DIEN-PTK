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
    airplane: ['Máy bay', 'Phương tiện', 'Phương tiện giao thông đường hàng không.'],
    bus: ['Xe buýt', 'Phương tiện', 'Phương tiện vận tải hành khách công cộng.'],
    train: ['Tàu hỏa', 'Phương tiện', 'Phương tiện giao thông đường sắt.'],
    truck: ['Xe tải', 'Phương tiện', 'Phương tiện chở hàng hóa đường bộ.'],
    boat: ['Thuyền / Tàu thủy', 'Phương tiện', 'Phương tiện di chuyển trên mặt nước.'],
    'traffic light': ['Đèn giao thông', 'Giao thông', 'Dùng để điều tiết phương tiện trên đường.'],
    'fire hydrant': ['Trụ cứu hỏa', 'An toàn phòng cháy', 'Cung cấp nước khi chữa cháy.'],
    'stop sign': ['Biển báo dừng', 'Biển báo', 'Yêu cầu các phương tiện dừng lại quan sát.'],
    'parking meter': ['Trụ thu phí đỗ xe', 'Đô thị', 'Dùng để thanh toán phí đỗ xe.'],
    bench: ['Ghế dài', 'Nội thất / Công cộng', 'Dùng để ngồi nghỉ ngơi.'],
    bird: ['Chim', 'Động vật', 'Động vật có lông vũ và cánh.'],
    cat: ['Con mèo', 'Động vật', 'Thú cưng trong gia đình.'],
    dog: ['Con chó', 'Động vật', 'Thú cưng trong gia đình.'],
    horse: ['Con ngựa', 'Động vật', 'Động vật ăn cỏ dùng để cưỡi hoặc kéo.'],
    sheep: ['Con cừu', 'Động vật', 'Động vật nuôi lấy lông và thịt.'],
    cow: ['Con bò', 'Động vật', 'Gia súc nuôi lấy sữa hoặc thịt.'],
    elephant: ['Con voi', 'Động vật', 'Động vật có vú kích thước lớn có vòi.'],
    bear: ['Con gấu', 'Động vật', 'Động vật có vú ăn tạp sống trong rừng.'],
    zebra: ['Ngựa vằn', 'Động vật', 'Động vật hoang dã có sọc đen trắng.'],
    giraffe: ['Hươu cao cổ', 'Động vật', 'Động vật cổ dài sống ở thảo nguyên.'],
    backpack: ['Ba lô', 'Phụ kiện', 'Dùng để đựng đồ cá nhân, sách vở.'],
    umbrella: ['Ô / Dù', 'Phụ kiện', 'Dùng để che mưa hoặc che nắng.'],
    handbag: ['Túi xách', 'Phụ kiện', 'Dùng để mang theo đồ cá nhân.'],
    tie: ['Cà vạt', 'Trang phục', 'Phụ kiện đeo cổ khi mặc áo sơ mi, vest.'],
    suitcase: ['Va li', 'Hành lý', 'Dùng để đựng quần áo, hành lý khi đi xa.'],
    frisbee: ['Đĩa bay đồ chơi', 'Đồ chơi / Thể thao', 'Dùng để ném bắt giải trí ngoài trời.'],
    skis: ['Ván trượt tuyết', 'Thể thao', 'Dụng cụ trượt trên tuyết.'],
    snowboard: ['Ván trượt tuyết đơn', 'Thể thao', 'Dụng cụ thể thao trượt tuyết.'],
    'sports ball': ['Quả bóng', 'Thể thao', 'Dùng trong các môn thể thao bóng.'],
    kite: ['Cánh diều', 'Đồ chơi', 'Đồ chơi bay bằng sức gió.'],
    'baseball bat': ['Gậy đánh bóng', 'Thể thao', 'Dụng cụ đánh bóng chày.'],
    'baseball glove': ['Găng tay bắt bóng', 'Thể thao', 'Dụng cụ bắt bóng chày.'],
    skateboard: ['Ván trượt', 'Thể thao', 'Dụng cụ trượt đường phố bốn bánh.'],
    surfboard: ['Ván lướt sóng', 'Thể thao', 'Dụng cụ lướt trên sóng biển.'],
    'tennis racket': ['Vợt cầu lông / Quần vợt', 'Thể thao', 'Dụng cụ đánh bóng qua lưới.'],
    bottle: ['Chai / Bình nước', 'Đồ gia dụng', 'Dùng để đựng nước hoặc chất lỏng.'],
    'wine glass': ['Ly thủy tinh', 'Đồ gia dụng', 'Dùng để đựng đồ uống.'],
    cup: ['Cốc / Ly', 'Đồ gia dụng', 'Dùng để uống nước, trà, cà phê.'],
    fork: ['Nĩa', 'Dụng cụ ăn', 'Dùng để gắp thức ăn.'],
    knife: ['Dao', 'Dụng cụ bếp', 'Dùng để cắt, thái thực phẩm.'],
    spoon: ['Thìa / Muỗng', 'Dụng cụ ăn', 'Dùng để múc thức ăn hoặc khuấy đồ uống.'],
    bowl: ['Bát / Tô', 'Đồ gia dụng', 'Dùng để đựng cơm, canh hoặc thức ăn.'],
    banana: ['Quả chuối', 'Thực phẩm', 'Trái cây ăn trực tiếp, giàu dinh dưỡng.'],
    apple: ['Quả táo', 'Thực phẩm', 'Trái cây ăn tươi giàu chất xơ.'],
    sandwich: ['Bánh mì kẹp', 'Thực phẩm', 'Món ăn tiện lợi kẹp nhân thịt, rau.'],
    orange: ['Quả cam', 'Thực phẩm', 'Trái cây giàu vitamin C.'],
    broccoli: ['Bông cải xanh', 'Thực phẩm', 'Rau củ giàu chất xơ và vitamin.'],
    carrot: ['Củ cà rốt', 'Thực phẩm', 'Rau củ giàu vitamin A.'],
    'hot dog': ['Bánh mì xúc xích', 'Thực phẩm', 'Đồ ăn nhanh kẹp xúc xích.'],
    pizza: ['Bánh nướng kiểu Ý', 'Thực phẩm', 'Bánh nướng tròn có phô mai và nhân.'],
    donut: ['Bánh vòng ngọt', 'Thực phẩm', 'Bánh ngọt chiên hình tròn có lỗ giữa.'],
    cake: ['Bánh ngọt / Bánh kem', 'Thực phẩm', 'Món tráng miệng hoặc bánh sinh nhật.'],
    chair: ['Ghế ngồi', 'Nội thất', 'Dùng để ngồi làm việc hoặc nghỉ ngơi.'],
    couch: ['Ghế bành / Trường kỷ', 'Nội thất', 'Dùng để ngồi tiếp khách hoặc thư giãn.'],
    'potted plant': ['Cây cảnh', 'Thực vật', 'Dùng để trang trí và lọc không khí.'],
    bed: ['Giường ngủ', 'Nội thất', 'Dùng để nghỉ ngơi và ngủ.'],
    'dining table': ['Bàn', 'Nội thất', 'Bề mặt dùng để làm việc hoặc ăn uống.'],
    toilet: ['Bồn cầu', 'Thiết bị vệ sinh', 'Thiết bị vệ sinh trong phòng tắm.'],
    tv: ['Màn hình / Vô tuyến', 'Thiết bị điện tử', 'Dùng để hiển thị hình ảnh, xem tin tức/giải trí.'],
    laptop: ['Máy tính xách tay', 'Thiết bị điện tử', 'Dùng để học tập, làm việc và giải trí.'],
    mouse: ['Chuột máy tính', 'Thiết bị ngoại vi', 'Dùng để điều khiển con trỏ trên máy tính.'],
    remote: ['Điều khiển từ xa', 'Thiết bị điện tử', 'Dùng để điều khiển tivi, điều hòa, quạt.'],
    keyboard: ['Bàn phím', 'Thiết bị ngoại vi', 'Dùng để nhập văn bản và gõ lệnh.'],
    'cell phone': ['Điện thoại', 'Thiết bị điện tử', 'Dùng để liên lạc, chụp ảnh và lướt web.'],
    microwave: ['Lò vi sóng', 'Đồ gia dụng', 'Dùng để hâm nóng và rã đông thực phẩm.'],
    oven: ['Lò nướng', 'Đồ gia dụng', 'Dùng để nướng bánh và chế biến món ăn.'],
    toaster: ['Máy nướng bánh mì', 'Đồ gia dụng', 'Dùng để nướng giòn lát bánh mì.'],
    sink: ['Bồn rửa', 'Thiết bị gia dụng', 'Dùng để rửa tay, rửa bát hoặc thực phẩm.'],
    refrigerator: ['Tủ lạnh', 'Đồ gia dụng', 'Dùng để bảo quản lạnh thực phẩm, đồ uống.'],
    book: ['Sách / Vở', 'Học tập & Văn phòng', 'Dùng để đọc tài liệu hoặc ghi chép.'],
    clock: ['Đồng hồ', 'Đồ gia dụng', 'Dùng để xem giờ và hẹn giờ.'],
    vase: ['Bình hoa', 'Trang trí', 'Dùng để cắm hoa trang trí.'],
    scissors: ['Cái kéo', 'Dụng cụ', 'Dùng để cắt giấy, vải hoặc bao bì.'],
    'teddy bear': ['Gấu bông', 'Đồ chơi', 'Thú nhồi bông để ôm hoặc trang trí.'],
    'hair drier': ['Máy sấy tóc', 'Gia dụng', 'Dùng để làm khô và tạo kiểu tóc.'],
    toothbrush: ['Bàn chải đánh răng', 'Chăm sóc cá nhân', 'Dùng để vệ sinh răng miệng.'],
  };

  // Aspect-preserving offscreen canvas for ObjectDetector (prevents portrait-to-landscape squashing)
  const detCanvas = document.createElement('canvas');
  const detCtx = detCanvas.getContext('2d');

  // Compact offscreen canvas for fast integral-image saliency & optical patch tracking
  const salCanvas = document.createElement('canvas');
  const salCtx = salCanvas.getContext('2d', { willReadFrequently: true });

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
        detectorInstance = await visionPkg.ObjectDetector.createFromOptions(fileset, {
          baseOptions: { modelAssetPath: EFFICIENTDET_MODEL_URL, delegate: 'CPU' },
          runningMode: 'VIDEO',
          scoreThreshold: 0.36,
          maxResults: 12,
        });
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

  function translateLabel(rawName) {
    const key = String(rawName || '').toLowerCase().trim();
    if (COCO_VI_MAP[key]) {
      const [name, category, shortUse] = COCO_VI_MAP[key];
      return { name, category, shortUse };
    }
    return {
      name: 'Vật thể nhận diện nhanh',
      category: 'Nhận diện nhanh',
      shortUse: 'Vật thể được phát hiện trực tiếp trên khung hình.',
    };
  }

  function boxIou(a, b) {
    const y0 = Math.max(a[0], b[0]);
    const x0 = Math.max(a[1], b[1]);
    const y1 = Math.min(a[2], b[2]);
    const x1 = Math.min(a[3], b[3]);
    const inter = Math.max(0, y1 - y0) * Math.max(0, x1 - x0);
    const areaA = Math.max(1, (a[2] - a[0]) * (a[3] - a[1]));
    const areaB = Math.max(1, (b[2] - b[0]) * (b[3] - b[1]));
    return inter / Math.max(1, areaA + areaB - inter);
  }

  function snapshotGrayFrame(videoEl, maxWidth = 96) {
    const vw = videoEl.videoWidth || videoEl.naturalWidth || 0;
    const vh = videoEl.videoHeight || videoEl.naturalHeight || 0;
    if (!vw || !vh || !salCtx) return null;

    const w = maxWidth;
    const h = Math.max(48, Math.round(maxWidth * (vh / vw)));
    if (salCanvas.width !== w || salCanvas.height !== h) {
      salCanvas.width = w;
      salCanvas.height = h;
    }
    salCtx.drawImage(videoEl, 0, 0, w, h);
    const rgba = salCtx.getImageData(0, 0, w, h).data;
    const n = w * h;
    const lum = new Float32Array(n);
    const sat = new Float32Array(n);
    for (let i = 0, p = 0; i < rgba.length; i += 4, p += 1) {
      const r = rgba[i];
      const g = rgba[i + 1];
      const b = rgba[i + 2];
      lum[p] = r * 0.299 + g * 0.587 + b * 0.114;
      sat[p] = Math.max(r, g, b) - Math.min(r, g, b);
    }
    return { w, h, lum, sat };
  }

  /**
   * Fast integral-image local contrast saliency (< 1.5ms): catches distinct physical objects
   * (lighter, pen, bottle, parts, medicine) even outside COCO's 80 classes.
   */
  function detectSalientBlobs(frame, existingBoxes = [], maxTotal = 4) {
    if (!frame) return [];
    const { w, h, lum, sat } = frame;
    const n = w * h;
    const integ = new Float32Array((w + 1) * (h + 1));

    for (let y = 0; y < h; y += 1) {
      let rowSum = 0;
      for (let x = 0; x < w; x += 1) {
        rowSum += lum[y * w + x];
        integ[(y + 1) * (w + 1) + (x + 1)] = integ[y * (w + 1) + (x + 1)] + rowSum;
      }
    }

    const radius = 10;
    const sal = new Float32Array(n);
    const active = new Uint8Array(n);
    for (let y = 3; y < h - 3; y += 1) {
      const y0 = Math.max(0, y - radius);
      const y1 = Math.min(h - 1, y + radius);
      for (let x = 3; x < w - 3; x += 1) {
        const x0 = Math.max(0, x - radius);
        const x1 = Math.min(w - 1, x + radius);
        const area = (x1 - x0 + 1) * (y1 - y0 + 1);
        const sum =
          integ[(y1 + 1) * (w + 1) + (x1 + 1)] -
          integ[y0 * (w + 1) + (x1 + 1)] -
          integ[(y1 + 1) * (w + 1) + x0] +
          integ[y0 * (w + 1) + x0];
        const idx = y * w + x;
        const s = Math.abs(lum[idx] - sum / area) + sat[idx] * 0.35;
        sal[idx] = s;
        if (s > 36) active[idx] = 1;
      }
    }

    const visited = new Uint8Array(n);
    const queue = new Int32Array(n);
    const blobs = [];

    for (let y = 3; y < h - 3; y += 1) {
      for (let x = 3; x < w - 3; x += 1) {
        const start = y * w + x;
        if (!active[start] || visited[start]) continue;
        let head = 0;
        let tail = 0;
        visited[start] = 1;
        queue[tail++] = start;
        let minX = x;
        let maxX = x;
        let minY = y;
        let maxY = y;
        let energy = 0;

        while (head < tail) {
          const cur = queue[head++];
          const cx = cur % w;
          const cy = (cur - cx) / w;
          if (cx < minX) minX = cx;
          if (cx > maxX) maxX = cx;
          if (cy < minY) minY = cy;
          if (cy > maxY) maxY = cy;
          energy += sal[cur];

          for (let dy = -1; dy <= 1; dy += 1) {
            for (let dx = -1; dx <= 1; dx += 1) {
              const nx = cx + dx;
              const ny = cy + dy;
              if (nx < 2 || nx >= w - 2 || ny < 2 || ny >= h - 2) continue;
              const ni = ny * w + nx;
              if (active[ni] && !visited[ni]) {
                visited[ni] = 1;
                queue[tail++] = ni;
              }
            }
          }
        }

        const bw = maxX - minX + 1;
        const bh = maxY - minY + 1;
        const frac = (bw * bh) / n;
        if (bw < 5 || bh < 5 || tail < 14 || frac < 0.01 || frac > 0.42) continue;

        const box2d = [
          Math.max(0, Math.round(((minY - 1) / h) * 1000)),
          Math.max(0, Math.round(((minX - 1) / w) * 1000)),
          Math.min(1000, Math.round(((maxY + 2) / h) * 1000)),
          Math.min(1000, Math.round(((maxX + 2) / w) * 1000)),
        ];

        // Skip boxes mostly sitting inside top/bottom HUD edges
        const cyN = (box2d[0] + box2d[2]) / 2000;
        if (cyN < 0.1 || cyN > 0.88) continue;

        if (existingBoxes.some((b) => boxIou(b, box2d) >= 0.35)) continue;
        const cxN = (box2d[1] + box2d[3]) / 2000;
        const centerBonus = 1 - Math.hypot(cxN - 0.5, cyN - 0.5);
        blobs.push({ box2d, score: energy * (0.5 + centerBonus) });
      }
    }

    blobs.sort((a, b) => b.score - a.score);
    const kept = [];
    for (const b of blobs) {
      if (kept.every((k) => boxIou(k.box2d, b.box2d) < 0.35)) {
        kept.push(b);
        if (kept.length >= maxTotal) break;
      }
    }
    return kept;
  }

  /**
   * Optical template patch tracker: samples an 8x8 normalized luminance grid inside each box_2d
   * and shifts the box smoothly across frames when panning/tilting the phone.
   */
  function sampleBoxPatch(frame, box2d, patchSize = 8) {
    if (!frame || !box2d) return null;
    const [ymin, xmin, ymax, xmax] = box2d;
    const x0 = (xmin / 1000) * frame.w;
    const y0 = (ymin / 1000) * frame.h;
    const bw = Math.max(2, ((xmax - xmin) / 1000) * frame.w);
    const bh = Math.max(2, ((ymax - ymin) / 1000) * frame.h);
    const patch = new Float32Array(patchSize * patchSize);
    let mean = 0;

    for (let py = 0; py < patchSize; py += 1) {
      const sy = Math.max(0, Math.min(frame.h - 1, Math.round(y0 + ((py + 0.5) / patchSize) * bh)));
      for (let px = 0; px < patchSize; px += 1) {
        const sx = Math.max(0, Math.min(frame.w - 1, Math.round(x0 + ((px + 0.5) / patchSize) * bw)));
        const val = frame.lum[sy * frame.w + sx];
        patch[py * patchSize + px] = val;
        mean += val;
      }
    }
    mean /= patch.length;
    for (let i = 0; i < patch.length; i += 1) {
      patch[i] -= mean;
    }
    return patch;
  }

  function createPatchTrackers(videoEl, items) {
    const frame = snapshotGrayFrame(videoEl, 96);
    if (!frame || !Array.isArray(items)) return [];
    return items
      .filter((it) => Array.isArray(it.box_2d) && it.box_2d.length === 4)
      .map((it) => ({
        item: { ...it, box_2d: [...it.box_2d] },
        patch: sampleBoxPatch(frame, it.box_2d, 8),
      }))
      .filter((tr) => tr.patch);
  }

  function updatePatchTrackers(videoEl, trackers) {
    if (!Array.isArray(trackers) || trackers.length === 0) return { items: [], lost: true };
    const frame = snapshotGrayFrame(videoEl, 96);
    if (!frame) return { items: [], lost: true };

    const patchSize = 8;
    const searchOffsets = [-80, -40, 0, 40, 80];
    let totalErr = 0;
    let trackedCount = 0;

    const updatedItems = trackers.map((tr) => {
      const base = tr.item.box_2d;
      const bw = base[3] - base[1];
      const bh = base[2] - base[0];
      // Skip patch search for giant boxes covering nearly whole frame
      if (bw * bh > 680000) {
        trackedCount += 1;
        return tr.item;
      }

      let bestErr = Infinity;
      let bestBox = base;
      for (const dy of searchOffsets) {
        for (const dx of searchOffsets) {
          const candBox = [
            Math.max(0, Math.min(980, base[0] + dy)),
            Math.max(0, Math.min(980, base[1] + dx)),
            Math.max(20, Math.min(1000, base[2] + dy)),
            Math.max(20, Math.min(1000, base[3] + dx)),
          ];
          const candPatch = sampleBoxPatch(frame, candBox, patchSize);
          if (!candPatch) continue;
          let sad = 0;
          for (let i = 0; i < candPatch.length; i += 1) {
            sad += Math.abs(candPatch[i] - tr.patch[i]);
          }
          sad /= candPatch.length;
          if (sad < bestErr) {
            bestErr = sad;
            bestBox = candBox;
          }
        }
      }

      totalErr += bestErr;
      trackedCount += 1;
      tr.item.box_2d = bestBox;
      const refreshed = sampleBoxPatch(frame, bestBox, patchSize);
      if (refreshed && bestErr < 18) {
        for (let i = 0; i < tr.patch.length; i += 1) {
          tr.patch[i] = tr.patch[i] * 0.7 + refreshed[i] * 0.3;
        }
      }
      return tr.item;
    });

    const avgErr = trackedCount > 0 ? totalErr / trackedCount : 999;
    return { items: updatedItems, lost: avgErr > 26 };
  }

  function detectFrameWithBoxes(videoEl, timestampMs) {
    const vw = videoEl.videoWidth;
    const vh = videoEl.videoHeight;
    if (!vw || !vh) return [];

    const items = [];
    const existingBoxes = [];

    // 1. Run MediaPipe ObjectDetector on aspect-ratio-preserved 384px canvas
    if (detectorInstance && detCtx) {
      const maxDim = 384;
      const scale = Math.min(1, maxDim / Math.max(vw, vh));
      const dw = Math.max(64, Math.round(vw * scale));
      const dh = Math.max(64, Math.round(vh * scale));
      if (detCanvas.width !== dw || detCanvas.height !== dh) {
        detCanvas.width = dw;
        detCanvas.height = dh;
      }
      detCtx.drawImage(videoEl, 0, 0, dw, dh);

      try {
        const ts = Math.max(lastVideoTs + 1, Math.floor(timestampMs || performance.now()));
        lastVideoTs = ts;
        const res = detectorInstance.detectForVideo(detCanvas, ts);
        const detections = Array.isArray(res?.detections) ? res.detections : [];

        for (const det of detections) {
          const cat = det.categories?.[0];
          const rawName = cat?.categoryName || 'object';
          const score = Math.max(1, Math.min(99, Math.round((cat?.score || 0) * 100)));
          const box = det.boundingBox;
          if (!box) continue;

          const xmin = Math.max(0, Math.min(990, Math.round((box.originX / dw) * 1000)));
          const ymin = Math.max(0, Math.min(990, Math.round((box.originY / dh) * 1000)));
          const xmax = Math.max(xmin + 10, Math.min(1000, Math.round(((box.originX + box.width) / dw) * 1000)));
          const ymax = Math.max(ymin + 10, Math.min(1000, Math.round(((box.originY + box.height) / dh) * 1000)));
          const areaNorm = ((xmax - xmin) * (ymax - ymin)) / 1000000;
          // Reject giant low-confidence whole-frame false positives (like "Boat 35%" covering table)
          if (areaNorm > 0.78 && score < 65) continue;

          const box2d = [ymin, xmin, ymax, xmax];
          if (existingBoxes.some((b) => boxIou(b, box2d) >= 0.55)) continue;

          const vi = translateLabel(rawName);
          existingBoxes.push(box2d);
          items.push({
            index: items.length + 1,
            objectName: vi.name,
            category: vi.category,
            confidenceScore: score,
            confidence: score >= 80 ? 'Cao' : score >= 55 ? 'Trung bình' : 'Thấp',
            box_2d: box2d,
            shortUse: vi.shortUse,
            uses: [vi.shortUse],
            howToUse: '',
            proInsights: '',
            safetyNotes: '',
            source: 'realtime',
          });
          if (items.length >= 8) break;
        }
      } catch (err) {
        console.warn('detectForVideo skipped:', err);
      }
    }

    // 2. Complement immediately with Salient Local-Contrast blobs for non-COCO objects (pen, lighter, parts...)
    if (items.length < 8) {
      const frame = snapshotGrayFrame(videoEl, 96);
      const blobs = detectSalientBlobs(frame, existingBoxes, 8 - items.length);
      for (const blob of blobs) {
        items.push({
          index: items.length + 1,
          objectName: 'Vật thể (đang nhận diện...)',
          category: 'Phát hiện tức thì',
          confidenceScore: 78,
          confidence: 'Trung bình',
          box_2d: blob.box2d,
          shortUse: 'Vừa phát hiện tức thì — AI đang phân tích chi tiết...',
          uses: ['Đang phân tích công dụng bằng AI đa lĩnh vực...'],
          howToUse: '',
          proInsights: '',
          safetyNotes: '',
          source: 'salient',
        });
      }
    }

    return items;
  }

  function getDetectorStatus() {
    return detectorStatus;
  }

  window.RealtimeVision = {
    initRealtimeDetector,
    detectFrameWithContours: detectFrameWithBoxes,
    createPatchTrackers,
    updatePatchTrackers,
    getDetectorStatus,
  };
})();
