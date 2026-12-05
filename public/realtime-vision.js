(() => {
  const MEDIAPIPE_WASM_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/wasm';
  const MEDIAPIPE_BUNDLE_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/vision_bundle.mjs';
  const EFFICIENTDET_MODEL_URL =
    'https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/float16/1/efficientdet_lite0.tflite';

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

  const detCanvas = document.createElement('canvas');
  detCanvas.width = 320;
  detCanvas.height = 240;
  const detCtx = detCanvas.getContext('2d');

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

      const vi = translateLabel(rawName);
      return {
        index: idx + 1,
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
      };
    });
  }

  function getDetectorStatus() {
    return detectorStatus;
  }

  window.RealtimeVision = {
    initRealtimeDetector,
    detectFrameWithContours,
    getDetectorStatus,
  };
})();
