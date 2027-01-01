const http = require('node:http');
const tls = require('node:tls');
const fs = require('node:fs');
const path = require('node:path');
const { DOMAIN_PRESETS, getNaturePrompt, getStudyPrompt } = require('./prompts');

const PUBLIC_DIR = path.join(__dirname, 'public');
const MAX_BODY_BYTES = 8 * 1024 * 1024; // 8 MB
const DEFAULT_MODEL = 'gemini-3.5-flash-lite';
const FAST_MODEL = 'gemini-3.5-flash-lite';
const STUDY_FAST_MODEL = 'gemini-3.5-flash-lite';
const STUDY_MODEL = 'gemini-3-flash-preview';
const DEFAULT_GROQ_VISION_MODEL = 'qwen/qwen3.8-27b';
const DEFAULT_GROQ_STT_MODEL = 'whisper-large-v3-turbo';
const GROQ_CHAT_COMPLETIONS_URL = 'https://api.groq.com/openai/v1/chat/completions';
const GROQ_AUDIO_TRANSCRIPTIONS_URL = 'https://api.groq.com/openai/v1/audio/transcriptions';
const GEMINI_TIMEOUT_MS = 12000;
const GEMINI_LIVE_TIMEOUT_MS = 10000;
const GROQ_TIMEOUT_MS = 20000;
const GROQ_STT_TIMEOUT_MS = 20000;
const FALLBACK_MODELS = [
  'gemini-3.5-flash-lite',
  'gemini-flash-lite-latest',
  'gemini-3.7-flash',
  'gemini-3.1-flash-lite',
  'gemini-3.5-flash',
  'gemini-3.6-flash',
  'gemini-3.8-flash',
  'gemini-2.5-flash-lite',
  'gemini-2.5-flash',
  'gemini-flash-latest',
];
const STUDY_FAST_FALLBACK_MODELS = [
  'gemini-3.5-flash-lite',
  'gemini-flash-lite-latest',
  'gemini-3-flash-preview',
  'gemini-3.8-flash',
  'gemini-flash-latest',
  'gemini-3.7-flash',
  'gemini-2.5-flash',
];
const STUDY_FALLBACK_MODELS = [
  'gemini-3-flash-preview',
  'gemini-3.8-flash',
  'gemini-flash-latest',
  'gemini-3.7-flash',
  'gemini-3.5-flash-lite',
  'gemini-flash-lite-latest',
  'gemini-3.1-pro-preview',
  'gemini-pro-latest',
  'gemini-2.5-flash',
];
const TRANSIENT_STATUS_CODES = new Set([404, 429, 500, 502, 503, 504]);
const QUOTA_COOLDOWN_MS = 90 * 1000;
const TRANSIENT_COOLDOWN_MS = 25 * 1000;
const KEY_AUTH_COOLDOWN_MS = 30 * 60 * 1000;
const modelCooldowns = new Map();
const keyAuthCooldowns = new Map();
const searchUnsupportedModels = new Set();
let geminiKeyCursor = 0;
const ALLOWED_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);

function parseApiKeyList(raw) {
  if (typeof raw !== 'string' || !raw.trim()) return [];
  const seen = new Set();
  const keys = [];
  for (const part of raw.split(/[\s,;]+/)) {
    const clean = part.trim();
    if (clean && !seen.has(clean)) {
      seen.add(clean);
      keys.push(clean);
    }
  }
  return keys;
}

function resolveGeminiApiKeys(apiKeyOverride = '') {
  const overrideKeys = parseApiKeyList(apiKeyOverride);
  if (overrideKeys.length > 0) return overrideKeys;

  const envSources = [
    process.env.GEMINI_API_KEY || '',
    process.env.GEMINI_API_KEYS || '',
    process.env.GEMINI_API_KEY_2 || '',
    process.env.GEMINI_API_KEY_3 || '',
    process.env.GEMINI_API_KEY_4 || '',
    process.env.GEMINI_API_KEY_5 || '',
  ];
  const seen = new Set();
  const keys = [];
  for (const src of envSources) {
    for (const k of parseApiKeyList(src)) {
      if (!seen.has(k)) {
        seen.add(k);
        keys.push(k);
      }
    }
  }
  return keys;
}

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
};

/**
 * Load key=value pairs from a local .env file without overriding existing env vars.
 */
function loadDotEnv(envPath) {
  if (!fs.existsSync(envPath)) return;
  const content = fs.readFileSync(envPath, 'utf8');
  for (const rawLine of content.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const eqIdx = line.indexOf('=');
    if (eqIdx === -1) continue;
    const key = line.slice(0, eqIdx).trim();
    let value = line.slice(eqIdx + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    if (key && process.env[key] === undefined) {
      process.env[key] = value;
    }
  }
}

function sendJson(res, statusCode, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let totalBytes = 0;

    req.on('data', (chunk) => {
      totalBytes += chunk.length;
      if (totalBytes > MAX_BODY_BYTES) {
        reject(Object.assign(new Error('Ảnh gửi lên quá lớn (tối đa 8MB).'), { statusCode: 413 }));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });

    req.on('end', () => {
      try {
        const raw = Buffer.concat(chunks).toString('utf8');
        resolve(raw ? JSON.parse(raw) : {});
      } catch {
        reject(Object.assign(new Error('Dữ liệu JSON không hợp lệ.'), { statusCode: 400 }));
      }
    });

    req.on('error', (err) => reject(err));
  });
}

// DOMAIN_PRESETS imported from prompts.js above

function buildAnalysisSchema(liveMode, domainMode = 'auto') {
  const isStudy = domainMode === 'study';
  if (isStudy) {
    // Keep step-by-step solving (`howToUse`) BEFORE `correctAnswer` and `gradeStatus`
    // so Gemini verifies calculations before emitting the final verdict.
    const studyRequired = [
      'questionLabel',
      'objectName',
      'category',
      'confidenceScore',
      'box_2d',
      'studentAnswer',
      'howToUse',
      'correctAnswer',
      'gradeStatus',
      'wrongReason',
      'shortUse',
    ];
    if (!liveMode) {
      studyRequired.push('uses');
    }

    const studyProperties = {
      questionLabel: { type: 'STRING' },
      objectName: { type: 'STRING' },
      category: { type: 'STRING' },
      confidenceScore: { type: 'INTEGER' },
      box_2d: { type: 'ARRAY', items: { type: 'INTEGER' } },
      studentAnswer: { type: 'STRING' },
      howToUse: { type: 'STRING' },
      correctAnswer: { type: 'STRING' },
      gradeStatus: {
        type: 'STRING',
        enum: ['correct', 'wrong', 'solved', 'none'],
      },
      wrongReason: { type: 'STRING' },
      shortUse: { type: 'STRING' },
    };

    if (!liveMode) {
      studyProperties.extractedText = { type: 'STRING' };
      studyProperties.uses = { type: 'ARRAY', items: { type: 'STRING' } };
      studyProperties.proInsights = { type: 'STRING' };
      studyProperties.safetyNotes = { type: 'STRING' };
      studyProperties.formulas = { type: 'ARRAY', items: { type: 'STRING' } };
      studyProperties.solutionSteps = {
        type: 'ARRAY',
        items: {
          type: 'OBJECT',
          required: ['title', 'detail'],
          properties: {
            title: { type: 'STRING' },
            detail: { type: 'STRING' },
          },
        },
      };
      studyProperties.studyVisual = {
        type: 'OBJECT',
        required: ['type', 'title'],
        properties: {
          type: {
            type: 'STRING',
            enum: ['function_plot', 'statistics_chart', 'geometry', 'probability_tree'],
          },
          title: { type: 'STRING' },
          subtitle: { type: 'STRING' },
          xRange: { type: 'ARRAY', items: { type: 'NUMBER' } },
          yRange: { type: 'ARRAY', items: { type: 'NUMBER' } },
          functions: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              required: ['expr'],
              properties: {
                expr: { type: 'STRING' },
                label: { type: 'STRING' },
                color: { type: 'STRING' },
              },
            },
          },
          points: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              required: ['x', 'y'],
              properties: {
                x: { type: 'NUMBER' },
                y: { type: 'NUMBER' },
                label: { type: 'STRING' },
                color: { type: 'STRING' },
              },
            },
          },
          shadedArea: {
            type: 'OBJECT',
            properties: {
              funcIndex: { type: 'INTEGER' },
              fromX: { type: 'NUMBER' },
              toX: { type: 'NUMBER' },
              label: { type: 'STRING' },
            },
          },
          chartType: {
            type: 'STRING',
            enum: ['bar', 'histogram', 'line', 'pie', 'normal'],
          },
          labels: { type: 'ARRAY', items: { type: 'STRING' } },
          values: { type: 'ARRAY', items: { type: 'NUMBER' } },
          xLabel: { type: 'STRING' },
          yLabel: { type: 'STRING' },
          mean: { type: 'NUMBER' },
          stdDev: { type: 'NUMBER' },
          highlightFrom: { type: 'NUMBER' },
          highlightTo: { type: 'NUMBER' },
          segments: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              required: ['from', 'to'],
              properties: {
                from: { type: 'ARRAY', items: { type: 'NUMBER' } },
                to: { type: 'ARRAY', items: { type: 'NUMBER' } },
                dashed: { type: 'BOOLEAN' },
                label: { type: 'STRING' },
                color: { type: 'STRING' },
              },
            },
          },
          circles: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              required: ['cx', 'cy', 'r'],
              properties: {
                cx: { type: 'NUMBER' },
                cy: { type: 'NUMBER' },
                r: { type: 'NUMBER' },
                dashed: { type: 'BOOLEAN' },
                label: { type: 'STRING' },
                color: { type: 'STRING' },
              },
            },
          },
          polygons: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              required: ['points'],
              properties: {
                points: { type: 'ARRAY', items: { type: 'ARRAY', items: { type: 'NUMBER' } } },
                fill: { type: 'STRING' },
                stroke: { type: 'STRING' },
              },
            },
          },
          rightAngles: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              required: ['vertex', 'armA', 'armB'],
              properties: {
                vertex: { type: 'ARRAY', items: { type: 'NUMBER' } },
                armA: { type: 'ARRAY', items: { type: 'NUMBER' } },
                armB: { type: 'ARRAY', items: { type: 'NUMBER' } },
              },
            },
          },
          rootLabel: { type: 'STRING' },
          branches: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              required: ['label', 'prob'],
              properties: {
                label: { type: 'STRING' },
                prob: { type: 'STRING' },
                outcome: { type: 'STRING' },
                children: {
                  type: 'ARRAY',
                  items: {
                    type: 'OBJECT',
                    required: ['label', 'prob'],
                    properties: {
                      label: { type: 'STRING' },
                      prob: { type: 'STRING' },
                      outcome: { type: 'STRING' },
                    },
                  },
                },
              },
            },
          },
        },
      };
    }

    return {
      type: 'OBJECT',
      required: ['detectedDomain', 'summary', 'items'],
      properties: {
        detectedDomain: { type: 'STRING' },
        summary: { type: 'STRING' },
        followUpTip: { type: 'STRING' },
        items: {
          type: 'ARRAY',
          items: {
            type: 'OBJECT',
            required: studyRequired,
            properties: studyProperties,
          },
        },
      },
    };
  }

  const isNature = domainMode === 'nature';
  const itemRequired = liveMode
    ? (isNature
        ? ['objectName', 'category', 'confidenceScore', 'box_2d', 'edibilityStatus', 'toxicityPercent', 'medicinal', 'shortUse']
        : ['objectName', 'category', 'confidenceScore', 'box_2d', 'shortUse'])
    : ['objectName', 'category', 'confidenceScore', 'box_2d', 'shortUse', 'uses'];

  const itemProperties = {
    objectName: { type: 'STRING' },
    category: { type: 'STRING' },
    confidenceScore: { type: 'INTEGER' },
    box_2d: { type: 'ARRAY', items: { type: 'INTEGER' } },
    shortUse: { type: 'STRING' },
  };

  if (isNature || !liveMode) {
    itemProperties.edibilityStatus = {
      type: 'STRING',
      enum: ['safe', 'caution', 'toxic', 'deadly', 'none'],
    };
    itemProperties.toxicityPercent = { type: 'INTEGER' };
    itemProperties.toxinName = { type: 'STRING' };
    itemProperties.medicinal = { type: 'BOOLEAN' };
    itemProperties.treatsDiseases = { type: 'ARRAY', items: { type: 'STRING' } };
    itemProperties.partsUsed = { type: 'STRING' };
    itemProperties.activeCompounds = { type: 'STRING' };
    itemProperties.suggestedDishes = { type: 'ARRAY', items: { type: 'STRING' } };
  }

  if (!liveMode) {
    itemProperties.uses = { type: 'ARRAY', items: { type: 'STRING' } };
    itemProperties.extractedText = { type: 'STRING' };
    itemProperties.howToUse = { type: 'STRING' };
    itemProperties.proInsights = { type: 'STRING' };
    itemProperties.safetyNotes = { type: 'STRING' };
  }

  const rootRequired = liveMode
    ? ['detectedDomain', 'items', 'summary']
    : ['detectedDomain', 'sceneInventory', 'items', 'summary'];

  const rootProperties = {
    detectedDomain: { type: 'STRING' },
    ...(!liveMode ? { sceneInventory: { type: 'ARRAY', items: { type: 'STRING' } } } : {}),
    items: {
        type: 'ARRAY',
        items: {
          type: 'OBJECT',
          required: itemRequired,
          properties: itemProperties,
        },
      },
      summary: { type: 'STRING' },
      followUpTip: { type: 'STRING' },
  };

  return {
    type: 'OBJECT',
    required: rootRequired,
    properties: rootProperties,
  };
}

function buildAnalysisPrompt(customPrompt, fastMode = false, domainMode = 'auto', liveMode = false) {
  const domainHint = DOMAIN_PRESETS[domainMode] || DOMAIN_PRESETS.auto;
  const extra =
    typeof customPrompt === 'string' && customPrompt.trim()
      ? `\nYêu cầu/câu hỏi riêng của người dùng: "${customPrompt.trim()}". Hãy trả lời trực tiếp và chính xác điểm này.`
      : '';

  if (domainMode === 'study') {
    if (liveMode) {
      return `Bạn là gia sư AI siêu giỏi mọi môn học (Toán học, Vật lý, Hóa học, Sinh học, Tiếng Anh, Ngữ văn, Lịch sử, Địa lý, GDCD, Tin học/Lập trình, Toán đại học).
CHỈ tập trung vào câu hỏi, đề bài, phép tính, chữ viết tay trên giấy hoặc màn hình bài tập. BỎ QUA hoàn toàn cây bút, mặt bàn, bàn phím, nút giao diện điện thoại hay đồ vật xung quanh.
Tìm, giải và chấm ngay tối đa 10 câu hỏi / chỗ trống / phương trình / câu trắc nghiệm thấy rõ nhất. Trả lời JSON ngắn gọn tiếng Việt:
- "questionLabel": nhãn câu (VD: "Câu 1", "(2)", "Bài 3a").
- "studentAnswer": đọc thật kỹ chữ viết tay, gạch chân hoặc chữ cái đã khoanh của học sinh; để chuỗi rỗng "" nếu chưa làm.
- "correctAnswer": đáp án đúng ngắn gọn, chuẩn xác nhất (VD: "D. have seen", "children", "x = 2; x = -3", "18 cm").
- "gradeStatus": nếu studentAnswer KHÔNG RỖNG thì BẮT BUỘC là "correct" (học sinh làm đúng) hoặc "wrong" (sai); chỉ dùng "solved" khi học sinh chưa làm (studentAnswer = ""); dùng "none" nếu không phải câu hỏi.
- "wrongReason": NẾU "wrong" ghi rõ SAI Ở ĐÂU (VD: "Sai ở thì: 'since' đi với Hiện tại hoàn thành 'have seen', không dùng 'see'"); nếu "correct" hoặc "solved" ghi 1 câu ngắn lý do/cách giải chốt đáp án.
- "objectName": tên câu + đáp án đúng ngắn gọn.
- "shortUse": 1 câu tóm tắt ngắn gọn.
- BẮT BUỘC có "box_2d": [ymin, xmin, ymax, xmax] (4 số nguyên 0-1000 bám khít từng câu hỏi, ymin < ymax, xmin < xmax).${extra}`;
    }

    return `Bạn là giáo sư & gia sư AI xuất sắc mọi môn học từ cơ bản tới đại học (Toán đại số/hình học/giải tích, Xác suất Thống kê, Vật lý, Hóa học, Sinh học, Tiếng Anh, Ngữ văn, Lịch sử, Địa lý, GDCD, Tin học).
CHỈ QUÉT BÀI TẬP & ĐỀ THI: BỎ QUA hoàn toàn bút viết, mặt bàn, bàn phím, khung UI/thanh điều hướng điện thoại; đọc thật kỹ đề bài, số thứ tự câu, số mũ, phân số, công thức và chữ viết tay/khoanh tròn của học sinh.
Tìm, chấm điểm và giải ĐẦY ĐỦ TẤT CẢ mọi câu hỏi / bài tập trắc nghiệm, tự luận, giải toán hoặc viết đoạn văn thấy rõ trong ảnh (tối đa 18 câu, BẮT BUỘC khớp đúng 1:1 số thứ tự câu trên đề từ trên xuống dưới, KHÔNG bỏ sót các câu phía cuối trang!). Quy tắc trình bày tiếng Việt sạch đẹp (dùng Unicode toán học x², √, ∫, ∑, Δ, π, ≤, ≥, ±, → — KHÔNG dùng dấu $ hay LaTeX thô):
- Tự kiểm tra kỹ phép tính, điều kiện xác định và ngữ pháp trước khi chốt kết quả.
- "questionLabel": ghi ĐÚNG nhãn câu trên đề (VD: "Câu 1", "Câu 2", "Bài 3", "Essay").
- "studentAnswer": ghi gọn đáp án học sinh đã khoanh/viết tay (VD: "B", "C", "x = 2", để "" nếu chưa làm).
- "correctAnswer": đáp án đúng ngắn gọn (nếu trắc nghiệm: VD "D. have seen", "B. any"; nếu tự luận/toán: ghi đáp số cuối VD "x = 2 hoặc x = 3"; nếu viết đoạn văn: ghi tiêu đề + ý chốt gọn).
- "gradeStatus": nếu studentAnswer KHÔNG RỖNG thì BẮT BUỘC là "correct" hoặc "wrong"; chỉ dùng "solved" khi học sinh chưa làm; dùng "none" nếu chỉ là ghi chú.
- "wrongReason": NẾU "gradeStatus" là "wrong", BẮT BUỘC chỉ rõ SAI Ở ĐÂU (sai bước nào, sai công thức/thì nào, thiếu nghiệm/nhầm dấu gì so với bài làm học sinh); nếu "correct"/"solved", nêu 1 câu ngắn căn cứ/quy tắc ra đáp án đúng.
- "box_2d": [ymin, xmin, ymax, xmax] (0-1000) ôm gọn ĐÚNG dòng/vùng đề bài của chính câu đó.
- "extractedText": chép ngắn gọn đề bài câu đó.
- "shortUse": 1 câu tóm tắt trọng tâm tại sao đúng/sai hoặc ý chính.
- "uses": 1-3 ý tóm tắt đáp án và công thức cốt lõi.
- "formulas": CHỈ điền mảng công thức nếu là bài Toán/Lý/Hóa/Thống kê (để [] với trắc nghiệm từ vựng/đọc hiểu thông thường).
- "solutionSteps": mảng các bước giải [{ "title": "Bước 1: ...", "detail": "..." }, ...] rõ ràng cho bài giải toán/tự luận/hóa/lý (có thể để 1-2 bước ngắn với trắc nghiệm để đủ chỗ cho tất cả 18 câu).
- "howToUse": lời giải chi tiết bằng chữ (đặc biệt nếu là đề VIẾT ĐOẠN VĂN / BÀI VĂN / TỰ LUẬN, BẮT BUỘC viết trọn vẹn đoạn văn/bài làm hoàn chỉnh ngay trong "howToUse" để hiển thị thẳng lên màn hình điện thoại!).
- "proInsights": kiến thức, định lý hoặc quy tắc ngữ pháp áp dụng.
- "safetyNotes": bẫy sai thường gặp khi đi thi.
- "studyVisual": CHỈ KHI bài tập THỰC SỰ thuộc môn Toán học / Xác suất Thống kê / Hình học hoặc Đồ thị hàm số cần hình minh họa mới tạo field này. TUYỆT ĐỐI KHÔNG tự bịa biểu đồ cho Tiếng Anh, Ngữ văn, Sử, Địa.${extra}`;
  }

  if (domainMode === 'nature') {
    const natureDetail = liveMode || fastMode
      ? 'Trả lời súc tích, chuẩn xác từng mục sinh học/y học/ẩm thực.'
      : 'Phân tích chuyên sâu về thực vật học, thành phần hoạt chất, độc tính, công dụng làm thuốc, món ăn và chống chỉ định.';
    return `Bạn là chuyên gia Thực vật học, Dược liệu (Đông - Tây y), Độc chất học & Ẩm thực hàng đầu.
NGUYÊN TẮC BẮT BUỘC CỦA CHẾ ĐỘ THỰC PHẨM & CÂY:
1. CHỈ QUÉT CÂY CỐI, LÁ, HOA, QUẢ, TRÁI CÂY, HẠT, RAU CỦ, NẤM, THẢO DƯỢC, THỰC PHẨM, MÓN ĂN HOẶC ĐỘNG VẬT.
2. TUYỆT ĐỐI BỎ QUA và KHÔNG BAO GIỜ đưa vào kết quả các vật vô tri xung quanh như: khung cửa sổ, song sắt, hàng rào, tường nhà, mặt bàn, điện thoại, bàn phím, gạch nền, tay người, nút UI! Nếu trong ảnh có cửa sổ/rào chắn phía trước lá cây, hãy BỎ QUA cửa sổ và CHỈ khoanh vùng chính xác cây/lá/quả đó. Chỉ trả về "items": [] nếu ảnh hoàn toàn không có bất kỳ cây, lá, quả, nấm, thực phẩm hay động vật nào.
3. ${natureDetail} Viết 100% tiếng Việt tự nhiên (chỉ giữ tên khoa học Latin trong ngoặc nếu chắc chắn 100%):
- "objectName": Tên cây / lá / quả / nấm / thực phẩm cụ thể (VD: "Lá đu đủ (Carica papaya)", "Hạt cam thảo dây", "Nấm độc tán trắng").
- "category": Phân loại cụ thể (VD: "Cây ăn quả & Dược liệu", "Cây có độc tố chết người", "Rau củ thực phẩm").
- "box_2d": [ymin, xmin, ymax, xmax] (0-1000) ôm gọn đúng cây/lá/quả/thực phẩm đó.
- "edibilityStatus": "safe" (an toàn ăn/dùng), "caution" (cần sơ chế kỹ/giới hạn liều), "toxic" (gây ngộ độc), hoặc "deadly" (độc tố chết người).
- "toxicityPercent": số nguyên 0–100 ước tính % độc tính (0 nếu hoàn toàn lành tính; 10–35 nếu có nhựa/độc nhẹ cần sơ chế; 50–100 nếu cây/quả/nấm độc nguy hiểm hoặc chết người).
- "toxinName": tên hoạt chất gây độc nếu toxicityPercent > 0 (VD: "Abrin", "Amatoxin", "Alkaloid"), để "" nếu an toàn.
- "medicinal": true nếu cây/quả/thảo dược CÓ THỂ LÀM THUỐC chữa bệnh, false nếu chỉ là đồ ăn thường hoặc quá độc không dùng trực tiếp.
- "treatsDiseases": mảng 2–5 bệnh / triệu chứng có thể hỗ trợ chữa (VD: ["Hỗ trợ tiêu hóa, đầy hơi", "Giảm ho, tiêu đờm", "Hỗ trợ giảm viêm sưng"]). Để [] nếu không có công dụng chữa bệnh rõ hoặc quá độc.
- "partsUsed": bộ phận dùng làm thuốc hoặc chế biến (VD: "Lá bánh tẻ, quả xanh/chín, hoa đực").
- "activeCompounds": hoạt chất / dinh dưỡng nổi bật (VD: "Papain, Carpain, Flavonoid, Vitamin A, C").
- "suggestedDishes": 2–5 món ăn / thức uống ngon chế biến được nếu an toàn ("[]" nếu độc / không ăn được).
- "shortUse": tóm tắt ngắn gọn 1 câu gồm tình trạng an toàn/độc tính % + công dụng nổi bật.
- "uses": 2–4 gạch đầu dòng tóm tắt công dụng ăn uống & chữa bệnh.
- "howToUse": cách sơ chế, nấu ăn hoặc bài thuốc dân gian tham khảo (liều lượng vừa phải).
- "proInsights": đặc điểm nhận diện thực vật / giá trị dinh dưỡng hoặc dược tính chuyên sâu.
- "safetyNotes": ghi rõ chống chỉ định (phụ nữ mang thai, trẻ nhỏ, dị ứng, tương tác thuốc) hoặc CẢNH BÁO ĐỎ "CẢNH BÁO ĐỘC TỐ CHẾT NGƯỜI — TUYỆT ĐỐI KHÔNG ĂN" nếu độc.${extra}`;
  }

  if (liveMode) {
    return `Bạn là AI thị giác đa lĩnh vực (${domainHint}) đang quét Live toàn cảnh.
Bỏ qua nút UI/thanh trạng thái điện thoại; KHÔNG bỏ sót vật thể nào trong khung hình (quét đủ 4 vùng: Trần/Tường như đèn, ảnh, tranh, lịch, rèm, cửa; Trái/Giữa/Phải như bàn ghế, tủ, quạt, thùng, bình nước, cây; Tiền cảnh/Rìa ảnh như bàn phím, chuột, sách, bút, đồ dùng...).
BẮT BUỘC 100% THUẦN TIẾNG VIỆT: mọi tên ("objectName"), danh mục ("category"), mô tả ("shortUse") và "summary" viết 100% tiếng Việt tự nhiên, KHÔNG chêm tiếng Anh.
Liệt kê ĐẦY ĐỦ tất cả đồ vật nhìn thấy rõ (tối đa 16 đối tượng) trong "items" kèm "box_2d": [ymin, xmin, ymax, xmax] (0-1000 ôm sát vật, ymin < ymax, xmin < xmax), "shortUse" thật gọn (3-6 từ) và "summary" 1 câu ngắn.${extra}`;
  }

  const detailRule = fastMode
    ? 'Giữ mô tả mỗi mục ngắn gọn 1 câu súc tích (howToUse/proInsights/safetyNotes để ngắn hoặc chuỗi rỗng nếu là vật dụng quen thuộc) để liệt kê đầy đủ hết toàn bộ danh sách.'
    : 'Giải thích đầy đủ, chuyên sâu theo đúng chuyên ngành cho các đối tượng chính và ngắn gọn cho các vật phụ để vẫn liệt kê đủ toàn bộ ảnh.';

  const natureFoodInstruction =
    domainMode === 'nature' || domainMode === 'auto'
      ? `\n- ĐẶC BIỆT VỚI THỰC PHẨM, RAU CỦ, QUẢ, NẤM, CÂY CỎ, ĐỘNG VẬT:
  + Nếu AN TOÀN ĂN ĐƯỢC: đặt "edibilityStatus": "safe" (hoặc "caution" nếu cần nấu chín/loại nhựa kỹ như măng tươi, củ mì), "toxicityPercent": 0 (hoặc % nhẹ nếu ăn sống), "toxinName": "", và BẮT BUỘC điền mảng "suggestedDishes" gồm 3–5 món ngon nấu được từ nguyên liệu/quả/thịt/cá đó kèm cách chế biến ngắn gọn vào "howToUse".
  + Nếu CÂY, LÁ, QUẢ DẠI, NẤM ĐỘC HOẶC ĐỘNG VẬT CÓ ĐỘC TỐ / CHẾT NGƯỜI (VD: lá ngón, nấm độc tán trắng/đỏ, cà độc dược, trúc đào, khoai tây mọc mầm xanh, cóc, cá nóc...): BẮT BUỘC đặt "edibilityStatus": "deadly" (gây chết người) hoặc "toxic" (ngộ độc nặng), điền "toxicityPercent" (số nguyên 1..100 ước tính mức độ nguy hiểm/độc tố, VD 95), điền tên độc tố vào "toxinName", cảnh báo chữ in hoa rõ ràng "CẢNH BÁO ĐỘC TỐ — KHÔNG ĐƯỢC ĂN..." vào "safetyNotes", và để "suggestedDishes": [].`
      : '';

  return `Bạn là chuyên gia AI thị giác máy tính siêu tỉ mỉ chuyên kiểm kê toàn bộ mọi đối tượng trong ảnh (${domainHint}).
Nếu ảnh có giao diện nút bấm/thanh pin điện thoại (ảnh chụp màn hình), hãy bỏ qua các nút UI đó và chỉ quét khung cảnh thực tế bên trong.
BẮT BUỘC 100% THUẦN TIẾNG VIỆT: toàn bộ tên đối tượng ("objectName"), danh mục ("category"), mô tả ("shortUse"), công dụng ("uses"), hướng dẫn ("howToUse") và tóm tắt ("summary") PHẢI viết hoàn toàn bằng tiếng Việt tự nhiên (VD: viết "Máy tính xách tay", "Bộ chuyển đổi mạng", "Cốc nước"; TUYỆT ĐỐI KHÔNG chêm tiếng Anh hay mở ngoặc dịch tiếng Anh kiểu "Bàn phím (Keyboard)"). Ngoại lệ duy nhất là khi trích chữ gốc trên nhãn sản phẩm hoặc bài tập ngoại ngữ trong "extractedText".

Bước 1 — Điền mảng "sceneInventory":
Quét có hệ thống từ TRÊN XUỐNG DƯỚI, từ TRÁI SANG PHẢI và chỉ liệt kê các đối tượng CHÍNH, RÕ NÉT nhất trong khung hình (tối đa 12 mục rõ ràng — KHÔNG tách nhỏ vụn vặt tường/trần nhà/dây nhỏ gây rối khung).

Bước 2 — Điền mảng "items":
Với MỖI tên đã liệt kê trong "sceneInventory", tạo đúng 1 phần tử tương ứng trong "items" (1:1 theo thứ tự) kèm "box_2d": [ymin, xmin, ymax, xmax] (4 số nguyên 0-1000: 0=mép trên/trái, 1000=mép dưới/phải, ymin < ymax, xmin < xmax). BẮT BUỘC kiểm tra lại tọa độ từng box_2d sao cho ôm ĐÚNG vị trí vật thể đó trong ảnh, TUYỆT ĐỐI KHÔNG để lệch vị trí sang vật khác hay kéo dãn cả khung ảnh! ${detailRule}
- Nếu trong ảnh có bài tập, công thức, code hoặc văn bản: đọc chữ vào "extractedText", tóm tắt bằng tiếng Việt vào "shortUse", nêu cách giải/sửa bằng tiếng Việt vào "howToUse" và "proInsights".${natureFoodInstruction}
- "followUpTip": để chuỗi rỗng nếu ảnh rõ; chỉ điền nếu ảnh mờ/thiếu sáng.
- Chỉ trả về items là [] nếu ảnh hoàn toàn trống trơn.

Bước 3 — Điền "summary" tóm tắt ngắn gọn bằng tiếng Việt sau khi đã liệt kê xong toàn bộ "items".${extra}`;
}

function normalizeBox2d(rawBox) {
  if (!Array.isArray(rawBox) || rawBox.length !== 4) return null;
  const nums = rawBox.map((n) => Math.max(0, Math.min(1000, Math.round(Number(n)))));
  if (nums.some((n) => Number.isNaN(n))) return null;
  const [ymin, xmin, ymax, xmax] = nums;
  if (ymax <= ymin || xmax <= xmin) return null;
  return [ymin, xmin, ymax, xmax];
}

function normalizePolygon(rawPoly) {
  if (!Array.isArray(rawPoly) || rawPoly.length < 3) return null;
  const pts = [];
  for (const pt of rawPoly) {
    if (!Array.isArray(pt) || pt.length < 2) continue;
    const y = Math.max(0, Math.min(1000, Math.round(Number(pt[0]))));
    const x = Math.max(0, Math.min(1000, Math.round(Number(pt[1]))));
    if (Number.isNaN(y) || Number.isNaN(x)) continue;
    pts.push([y, x]);
  }
  return pts.length >= 3 ? pts : null;
}

function polygonToBox2d(polygon) {
  if (!polygon || polygon.length < 3) return null;
  let ymin = 1000;
  let xmin = 1000;
  let ymax = 0;
  let xmax = 0;
  for (const [y, x] of polygon) {
    if (y < ymin) ymin = y;
    if (x < xmin) xmin = x;
    if (y > ymax) ymax = y;
    if (x > xmax) xmax = x;
  }
  if (ymax <= ymin || xmax <= xmin) return null;
  return [ymin, xmin, ymax, xmax];
}

function confidenceLabelFromScore(score) {
  if (score >= 80) return 'Cao';
  if (score >= 55) return 'Trung bình';
  return 'Thấp';
}

function cleanStudentAnswer(rawAnswer) {
  if (typeof rawAnswer !== 'string') return '';
  const trimmed = rawAnswer.trim();
  if (!trimmed) return '';
  if (/^(chưa\s*làm|chưa\s*có(\s*câu\s*trả\s*lời|\s*đáp\s*án)?|trống|không\s*có|none|null|n\/a|-)$/i.test(trimmed)) {
    return '';
  }
  return trimmed;
}

function normalizeGradeStatus(rawStatus, studentAnswer = '', correctAnswer = '') {
  const val = String(rawStatus || '').trim().toLowerCase();
  if (val === 'correct' || val === 'wrong' || val === 'solved') {
    return val;
  }
  if (!studentAnswer && correctAnswer) {
    return 'solved';
  }
  return 'none';
}

function normalizeNumPair(raw, fallback) {
  if (!Array.isArray(raw) || raw.length < 2) return fallback;
  const a = Number(raw[0]);
  const b = Number(raw[1]);
  if (!Number.isFinite(a) || !Number.isFinite(b) || b <= a) return fallback;
  return [a, b];
}

function normalizeStudyVisual(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const type = String(raw.type || '').trim();
  if (!['function_plot', 'statistics_chart', 'geometry', 'probability_tree'].includes(type)) {
    return null;
  }
  const title = typeof raw.title === 'string' && raw.title.trim() ? raw.title.trim() : 'Minh họa trực quan';
  const subtitle = typeof raw.subtitle === 'string' ? raw.subtitle.trim() : '';

  if (type === 'function_plot') {
    const functions = (Array.isArray(raw.functions) ? raw.functions : [])
      .filter((f) => f && typeof f.expr === 'string' && f.expr.trim())
      .slice(0, 5)
      .map((f, i) => ({
        expr: f.expr.trim(),
        label: typeof f.label === 'string' && f.label.trim() ? f.label.trim() : `y${i + 1} = ${f.expr.trim()}`,
        color: typeof f.color === 'string' && f.color.trim() ? f.color.trim() : '',
      }));
    if (functions.length === 0) return null;
    const points = (Array.isArray(raw.points) ? raw.points : [])
      .filter((p) => p && Number.isFinite(Number(p.x)) && Number.isFinite(Number(p.y)))
      .slice(0, 12)
      .map((p) => ({
        x: Number(p.x),
        y: Number(p.y),
        label: typeof p.label === 'string' ? p.label.trim() : '',
        color: typeof p.color === 'string' ? p.color.trim() : '',
      }));
    let shadedArea = null;
    if (
      raw.shadedArea &&
      typeof raw.shadedArea === 'object' &&
      Number.isFinite(Number(raw.shadedArea.fromX)) &&
      Number.isFinite(Number(raw.shadedArea.toX))
    ) {
      shadedArea = {
        funcIndex: Math.max(0, Math.min(functions.length - 1, Math.round(Number(raw.shadedArea.funcIndex) || 0))),
        fromX: Number(raw.shadedArea.fromX),
        toX: Number(raw.shadedArea.toX),
        label: typeof raw.shadedArea.label === 'string' ? raw.shadedArea.label.trim() : '',
      };
    }
    return {
      type,
      title,
      subtitle,
      xRange: normalizeNumPair(raw.xRange, [-6, 6]),
      yRange: normalizeNumPair(raw.yRange, [-6, 6]),
      functions,
      points,
      ...(shadedArea ? { shadedArea } : {}),
    };
  }

  if (type === 'statistics_chart') {
    const chartType = ['bar', 'histogram', 'line', 'pie', 'normal'].includes(String(raw.chartType || '').trim())
      ? String(raw.chartType).trim()
      : 'bar';
    const labels = (Array.isArray(raw.labels) ? raw.labels : []).map((l) => String(l ?? '').trim());
    const values = (Array.isArray(raw.values) ? raw.values : []).map((v) => Number(v)).filter((v) => Number.isFinite(v));
    if (chartType !== 'normal' && values.length === 0) return null;
    return {
      type,
      chartType,
      title,
      subtitle,
      labels,
      values,
      xLabel: typeof raw.xLabel === 'string' ? raw.xLabel.trim() : '',
      yLabel: typeof raw.yLabel === 'string' ? raw.yLabel.trim() : '',
      ...(Number.isFinite(Number(raw.mean)) ? { mean: Number(raw.mean) } : {}),
      ...(Number.isFinite(Number(raw.stdDev)) && Number(raw.stdDev) > 0 ? { stdDev: Number(raw.stdDev) } : {}),
      ...(Number.isFinite(Number(raw.highlightFrom)) ? { highlightFrom: Number(raw.highlightFrom) } : {}),
      ...(Number.isFinite(Number(raw.highlightTo)) ? { highlightTo: Number(raw.highlightTo) } : {}),
    };
  }

  if (type === 'geometry') {
    const normPt = (p) =>
      Array.isArray(p) && p.length >= 2 && Number.isFinite(Number(p[0])) && Number.isFinite(Number(p[1]))
        ? [Number(p[0]), Number(p[1])]
        : null;
    const segments = (Array.isArray(raw.segments) ? raw.segments : [])
      .map((s) => {
        const from = normPt(s?.from);
        const to = normPt(s?.to);
        if (!from || !to) return null;
        return {
          from,
          to,
          dashed: Boolean(s.dashed),
          label: typeof s.label === 'string' ? s.label.trim() : '',
          color: typeof s.color === 'string' ? s.color.trim() : '',
        };
      })
      .filter(Boolean);
    const circles = (Array.isArray(raw.circles) ? raw.circles : [])
      .filter((c) => c && Number.isFinite(Number(c.cx)) && Number.isFinite(Number(c.cy)) && Number(c.r) > 0)
      .map((c) => ({
        cx: Number(c.cx),
        cy: Number(c.cy),
        r: Number(c.r),
        dashed: Boolean(c.dashed),
        label: typeof c.label === 'string' ? c.label.trim() : '',
        color: typeof c.color === 'string' ? c.color.trim() : '',
      }));
    const polygons = (Array.isArray(raw.polygons) ? raw.polygons : [])
      .map((poly) => {
        const pts = (Array.isArray(poly?.points) ? poly.points : []).map(normPt).filter(Boolean);
        if (pts.length < 3) return null;
        return {
          points: pts,
          fill: typeof poly.fill === 'string' ? poly.fill.trim() : '',
          stroke: typeof poly.stroke === 'string' ? poly.stroke.trim() : '',
        };
      })
      .filter(Boolean);
    const points = (Array.isArray(raw.points) ? raw.points : [])
      .filter((p) => p && Number.isFinite(Number(p.x)) && Number.isFinite(Number(p.y)))
      .map((p) => ({
        x: Number(p.x),
        y: Number(p.y),
        label: typeof p.label === 'string' ? p.label.trim() : '',
        color: typeof p.color === 'string' ? p.color.trim() : '',
      }));
    const rightAngles = (Array.isArray(raw.rightAngles) ? raw.rightAngles : [])
      .map((ra) => {
        const vertex = normPt(ra?.vertex);
        const armA = normPt(ra?.armA);
        const armB = normPt(ra?.armB);
        return vertex && armA && armB ? { vertex, armA, armB } : null;
      })
      .filter(Boolean);
    if (!segments.length && !circles.length && !polygons.length && !points.length) return null;
    return {
      type,
      title,
      subtitle,
      xRange: normalizeNumPair(raw.xRange, [-1, 10]),
      yRange: normalizeNumPair(raw.yRange, [-1, 10]),
      polygons,
      segments,
      circles,
      points,
      rightAngles,
    };
  }

  // probability_tree
  const normBranches = (arr) =>
    (Array.isArray(arr) ? arr : [])
      .filter((b) => b && typeof b.label === 'string' && b.label.trim())
      .slice(0, 6)
      .map((b) => ({
        label: b.label.trim(),
        prob: String(b.prob ?? '').trim(),
        outcome: typeof b.outcome === 'string' ? b.outcome.trim() : '',
        children: normBranches(b.children),
      }));
  const branches = normBranches(raw.branches);
  if (branches.length === 0) return null;
  return {
    type,
    title,
    subtitle,
    rootLabel: typeof raw.rootLabel === 'string' && raw.rootLabel.trim() ? raw.rootLabel.trim() : 'Ω',
    branches,
  };
}

function normalizeSolutionSteps(raw) {
  if (!Array.isArray(raw)) return [];
  return raw
    .filter((s) => s && (typeof s.title === 'string' || typeof s.detail === 'string'))
    .slice(0, 12)
    .map((s, idx) => ({
      title: typeof s.title === 'string' && s.title.trim() ? s.title.trim() : `Bước ${idx + 1}`,
      detail: typeof s.detail === 'string' ? s.detail.trim() : '',
    }))
    .filter((s) => s.detail || s.title);
}

function normalizeEdibilityStatus(rawStatus, toxicityPercent = 0) {
  const val = String(rawStatus || '').trim().toLowerCase();
  if (['safe', 'caution', 'toxic', 'deadly'].includes(val)) return val;
  if (toxicityPercent >= 65) return 'deadly';
  if (toxicityPercent >= 25) return 'toxic';
  return 'none';
}

function normalizeAnalysisPayload(parsed) {
  const rawItems = Array.isArray(parsed.items) ? parsed.items : [];
  const items = rawItems
    .filter((item) => item && typeof item === 'object')
    .slice(0, 25)
    .map((item, idx) => {
      const scoreNum = Number(item.confidenceScore);
      const confidenceScore = Number.isFinite(scoreNum)
        ? Math.max(1, Math.min(99, Math.round(scoreNum)))
        : 85;
      const uses = Array.isArray(item.uses) ? item.uses.filter(Boolean) : [];
      const formulas = Array.isArray(item.formulas)
        ? item.formulas.map((f) => String(f ?? '').trim()).filter(Boolean)
        : [];
      const solutionSteps = normalizeSolutionSteps(item.solutionSteps);
      const studyVisual = normalizeStudyVisual(item.studyVisual);
      const rawTox = Number(item.toxicityPercent);
      const toxicityPercent = Number.isFinite(rawTox) ? Math.max(0, Math.min(100, Math.round(rawTox))) : 0;
      const edibilityStatus = normalizeEdibilityStatus(item.edibilityStatus, toxicityPercent);
      const toxinName = typeof item.toxinName === 'string' ? item.toxinName.trim() : '';
      const treatsDiseases = Array.isArray(item.treatsDiseases)
        ? item.treatsDiseases.map((d) => String(d ?? '').trim()).filter(Boolean).slice(0, 6)
        : [];
      const medicinal = Boolean(item.medicinal) || treatsDiseases.length > 0;
      const partsUsed = typeof item.partsUsed === 'string' ? item.partsUsed.trim() : '';
      const activeCompounds = typeof item.activeCompounds === 'string' ? item.activeCompounds.trim() : '';
      const suggestedDishes = Array.isArray(item.suggestedDishes)
        ? item.suggestedDishes.map((d) => String(d ?? '').trim()).filter(Boolean).slice(0, 8)
        : [];
      const polygon = normalizePolygon(item.polygon);
      const box2d = normalizeBox2d(item.box_2d) || polygonToBox2d(polygon);
      const studentAnswer = cleanStudentAnswer(item.studentAnswer);
      const correctAnswer = typeof item.correctAnswer === 'string' ? item.correctAnswer.trim() : '';
      const gradeStatus = normalizeGradeStatus(item.gradeStatus, studentAnswer, correctAnswer);
      const wrongReason =
        typeof item.wrongReason === 'string' && item.wrongReason.trim()
          ? item.wrongReason.trim()
          : (gradeStatus === 'wrong' && typeof item.shortUse === 'string' ? item.shortUse.trim() : '');
      return {
        index: idx + 1,
        objectName: item.objectName || `Đồ vật #${idx + 1}`,
        category: item.category || 'Đồ vật',
        confidenceScore,
        confidence: confidenceLabelFromScore(confidenceScore),
        box_2d: box2d,
        polygon,
        questionLabel: typeof item.questionLabel === 'string' ? item.questionLabel.trim() : '',
        studentAnswer,
        correctAnswer,
        gradeStatus,
        wrongReason,
        extractedText: typeof item.extractedText === 'string' ? item.extractedText.trim() : '',
        shortUse: item.shortUse || wrongReason || uses[0] || '',
        uses,
        formulas,
        solutionSteps,
        ...(studyVisual ? { studyVisual } : {}),
        edibilityStatus,
        toxicityPercent,
        toxinName,
        medicinal,
        treatsDiseases,
        partsUsed,
        activeCompounds,
        suggestedDishes,
        howToUse: item.howToUse || '',
        proInsights: item.proInsights || '',
        safetyNotes: item.safetyNotes || '',
      };
    });

  const primary = items[0];
  return {
    detectedDomain: parsed.detectedDomain || (primary ? primary.category : 'Đa lĩnh vực'),
    objectName: primary ? primary.objectName : parsed.objectName || 'Chưa xác định rõ đối tượng',
    category: primary ? primary.category : parsed.category || 'Khác',
    confidence: primary ? primary.confidence : parsed.confidence || 'Trung bình',
    summary: parsed.summary || (primary ? primary.shortUse : ''),
    extractedText: primary ? primary.extractedText : '',
    uses: primary ? primary.uses : Array.isArray(parsed.uses) ? parsed.uses : [],
    formulas: primary ? primary.formulas : [],
    solutionSteps: primary ? primary.solutionSteps : [],
    ...(primary?.studyVisual ? { studyVisual: primary.studyVisual } : {}),
    edibilityStatus: primary ? primary.edibilityStatus : 'none',
    toxicityPercent: primary ? primary.toxicityPercent : 0,
    toxinName: primary ? primary.toxinName : '',
    medicinal: primary ? primary.medicinal : false,
    treatsDiseases: primary ? primary.treatsDiseases : [],
    partsUsed: primary ? primary.partsUsed : '',
    activeCompounds: primary ? primary.activeCompounds : '',
    suggestedDishes: primary ? primary.suggestedDishes : [],
    howToUse: primary ? primary.howToUse : parsed.howToUse || '',
    proInsights: primary ? primary.proInsights : parsed.proInsights || '',
    safetyNotes: primary ? primary.safetyNotes : parsed.safetyNotes || '',
    followUpTip: parsed.followUpTip || '',
    items,
  };
}

function stripMarkdownFences(text) {
  return text
    .trim()
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/\s*```$/, '')
    .trim();
}

function extractStringField(text, fieldName) {
  const regex = new RegExp(`"${fieldName}"\\s*:\\s*"((?:\\\\.|[^"\\\\])*)"`);
  const match = text.match(regex);
  if (!match) return '';
  try {
    return JSON.parse(`"${match[1]}"`);
  } catch {
    return match[1];
  }
}

function salvageCompleteItemObjects(text) {
  const itemsStart = text.indexOf('"items"');
  if (itemsStart === -1) return [];
  const arrayStart = text.indexOf('[', itemsStart);
  if (arrayStart === -1) return [];

  const items = [];
  let inString = false;
  let escape = false;
  let depth = 0;
  let objStart = -1;

  for (let i = arrayStart + 1; i < text.length; i += 1) {
    const ch = text[i];
    if (escape) {
      escape = false;
      continue;
    }
    if (ch === '\\' && inString) {
      escape = true;
      continue;
    }
    if (ch === '"') {
      inString = !inString;
      continue;
    }
    if (inString) continue;

    if (ch === '{') {
      if (depth === 0) objStart = i;
      depth += 1;
    } else if (ch === '}') {
      depth -= 1;
      if (depth === 0 && objStart !== -1) {
        const slice = text.slice(objStart, i + 1);
        try {
          items.push(JSON.parse(slice));
        } catch {
          // Ignore malformed partial object
        }
        objStart = -1;
      }
    } else if (ch === ']' && depth === 0) {
      break;
    }
  }
  return items;
}

function parseAnalysisJsonSafely(rawText) {
  const cleaned = stripMarkdownFences(rawText);
  try {
    const rawParsed = JSON.parse(cleaned);
    const target = Array.isArray(rawParsed)
      ? rawParsed.find((entry) => entry && typeof entry === 'object' && Array.isArray(entry.items)) ||
        (rawParsed[0] && typeof rawParsed[0] === 'object' ? rawParsed[0] : { items: rawParsed })
      : rawParsed;
    return normalizeAnalysisPayload(target || {});
  } catch {
    const items = salvageCompleteItemObjects(cleaned);
    const detectedDomain = extractStringField(cleaned, 'detectedDomain');
    const summary = extractStringField(cleaned, 'summary');
    const followUpTip = extractStringField(cleaned, 'followUpTip');

    if (items.length > 0 || summary || detectedDomain) {
      return normalizeAnalysisPayload({
        detectedDomain: detectedDomain || 'Đa lĩnh vực',
        summary: summary || 'Đã nhận diện nhanh từ khung hình.',
        followUpTip,
        items,
      });
    }

    const looksLikeBrokenJson = cleaned.startsWith('{') || cleaned.startsWith('[');
    return {
      detectedDomain: 'Tổng quát',
      objectName: looksLikeBrokenJson ? 'Chưa đọc trọn vẹn phản hồi AI' : 'Kết quả phân tích',
      category: 'Tổng quát',
      confidence: 'Trung bình',
      summary: looksLikeBrokenJson
        ? 'Phản hồi AI bị cắt ngang giữa chừng. Hãy thử quét lại hoặc giữ máy ổn định hơn.'
        : cleaned,
      extractedText: '',
      uses: [],
      howToUse: '',
      proInsights: '',
      safetyNotes: '',
      followUpTip: '',
      items: [],
    };
  }
}

function buildDemoResult(customPrompt, domainMode = 'auto') {
  const extraNote = customPrompt
    ? ` (Ghi chú câu hỏi của bạn: "${customPrompt}" — ở chế độ thật, AI sẽ phân tích trực tiếp theo ảnh và câu hỏi này.)`
    : '';
  if (domainMode === 'nature') {
    return normalizeAnalysisPayload({
      detectedDomain: 'Thực phẩm & Cây (Demo)',
      summary: 'Cảnh báo nấm độc chết người và gợi ý món ăn cho nguyên liệu an toàn.' + extraNote,
      followUpTip: '',
      items: [
        {
          objectName: 'Nấm độc tán trắng (Demo)',
          category: 'Nấm rừng có độc',
          confidenceScore: 96,
          box_2d: [160, 120, 460, 480],
          edibilityStatus: 'deadly',
          toxicityPercent: 95,
          toxinName: 'Amatoxin (gây suy gan cấp)',
          medicinal: false,
          treatsDiseases: [],
          partsUsed: 'Toàn cây nấm (đều cực độc)',
          activeCompounds: 'Amatoxin, Phallotoxin',
          suggestedDishes: [],
          shortUse: 'ĐỘC TỐ CHẾT NGƯỜI 95% — TUYỆT ĐỐI KHÔNG ĂN.',
          uses: ['Không được ăn hoặc chạm miệng dưới mọi hình thức'],
          howToUse: 'Loại bỏ ngay, rửa tay sạch bằng xà phòng; nếu ăn nhầm phải đi cấp cứu ngay.',
          safetyNotes: 'CẢNH BÁO ĐỘC TỐ CHẾT NGƯỜI (95% Amatoxin): Không nấu chín vì nhiệt độ sôi không phá hủy được độc tố.',
        },
        {
          objectName: 'Cà chua chín & Trứng gà (Demo)',
          category: 'Thực phẩm tươi sống',
          confidenceScore: 95,
          box_2d: [500, 140, 820, 840],
          edibilityStatus: 'safe',
          toxicityPercent: 0,
          toxinName: '',
          medicinal: true,
          treatsDiseases: ['Bổ sung Vitamin C tăng đề kháng', 'Chống oxy hóa, đẹp da', 'Hỗ trợ tiêu hóa nhẹ'],
          partsUsed: 'Quả cà chua chín, trứng gà',
          activeCompounds: 'Lycopene, Vitamin C, Protein',
          suggestedDishes: [
            'Trứng chiên sốt cà chua',
            'Canh mây cà chua trứng',
            'Mì xào cà chua trứng',
          ],
          shortUse: 'An toàn, giàu vitamin C và đạm — chế biến được nhiều món nhanh.',
          uses: ['Nấu canh chua', 'Làm sốt cà chua', 'Chiên trứng cà chua'],
          howToUse: 'Rửa sạch cà chua, thái múi cau, xào chín mềm rồi cho trứng đánh tan vào đảo đều 2 phút.',
        },
      ],
    });
  }
  if (domainMode === 'study') {
    return normalizeAnalysisPayload({
      detectedDomain: 'Học tập — Chấm bài & Giải chi tiết (Demo)',
      summary: 'Đã chấm thử 2 câu minh họa (màu xanh = Đúng, màu đỏ = Sai).' + extraNote,
      followUpTip: '',
      items: [
        {
          objectName: 'Câu 1: children',
          category: 'Tiếng Anh / Ngữ pháp',
          confidenceScore: 97,
          box_2d: [180, 140, 310, 820],
          questionLabel: 'Câu 1',
          studentAnswer: 'children',
          correctAnswer: 'children',
          gradeStatus: 'correct',
          extractedText: 'We have been best friends since we were (1) ____.',
          shortUse: 'Đúng: danh từ số nhiều "children" đi với "were".',
          uses: ['Cụm đúng: since we were children'],
          howToUse: 'Bước 1: Sau "we were" cần danh từ số nhiều chỉ người. Bước 2: "children" phù hợp hoàn toàn.',
          proInsights: 'Since + QKĐ (when/as children), mệnh đề chính dùng HTHT.',
          safetyNotes: 'Tránh viết "childs" vì "child" có số nhiều bất quy tắc là "children".',
        },
        {
          objectName: 'Câu 2: Giải phương trình bậc hai',
          category: 'Toán học',
          confidenceScore: 95,
          box_2d: [380, 140, 560, 860],
          questionLabel: 'Câu 2',
          studentAnswer: 'x = 2',
          correctAnswer: 'x = 2 hoặc x = 3',
          gradeStatus: 'wrong',
          wrongReason: 'Sai ở bước kết luận nghiệm: học sinh chỉ tìm 1 nghiệm x = 2, bỏ sót nghiệm x = 3.',
          extractedText: 'x^2 - 5x + 6 = 0',
          shortUse: 'Sai vì học sinh chỉ tìm 1 nghiệm x = 2, thiếu nghiệm x = 3.',
          uses: ['Phương trình có 2 nghiệm: x = 2 và x = 3'],
          formulas: ['Δ = b² - 4ac', 'x₁,₂ = (-b ± √Δ) / 2a'],
          solutionSteps: [
            { title: 'Bước 1: Xác định hệ số & biệt thức Δ', detail: 'a = 1, b = -5, c = 6 → Δ = (-5)² - 4·1·6 = 1 > 0' },
            { title: 'Bước 2: Tìm hai nghiệm phân biệt', detail: 'x₁ = (5 - 1)/2 = 2, x₂ = (5 + 1)/2 = 3' },
          ],
          studyVisual: {
            type: 'function_plot',
            title: 'Đồ thị parabol y = x² - 5x + 6',
            subtitle: 'Đỉnh I(2.5, -0.25) • Cắt trục hoành tại x = 2 và x = 3',
            xRange: [0, 5],
            yRange: [-1.5, 4.5],
            functions: [{ expr: 'x^2 - 5*x + 6', label: 'y = x² - 5x + 6', color: '#10b981' }],
            points: [
              { x: 2, y: 0, label: 'A(2,0)', color: '#38bdf8' },
              { x: 3, y: 0, label: 'B(3,0)', color: '#38bdf8' },
              { x: 2.5, y: -0.25, label: 'I(2.5,-0.25)', color: '#f59e0b' },
            ],
          },
          howToUse: 'Bước 1: Phân tích x² - 5x + 6 = (x - 2)(x - 3) = 0. Bước 2: Suy ra x = 2 hoặc x = 3.',
          proInsights: 'Áp dụng Vi-et: x1 + x2 = 5, x1*x2 = 6.',
          safetyNotes: 'Luôn kiểm tra đủ nghiệm với phương trình bậc hai (Δ = 1 > 0).',
        },
      ],
    });
  }
  return normalizeAnalysisPayload({
    detectedDomain: 'Đa lĩnh vực (Demo)',
    summary:
      'Đây là dữ liệu mẫu minh họa nhận diện đa lĩnh vực đánh số cùng lúc khi chưa bật API thật.' +
      extraNote,
    followUpTip: 'Chụp vật thể, trang sách hoặc nhãn sản phẩm nơi đủ sáng để AI phân tích chính xác nhất.',
    items: [
      {
        objectName: 'Đồ vật mẫu số 1 (Demo)',
        category: 'Thiết bị / Đời sống',
        confidenceScore: 91,
        polygon: [
          [180, 260],
          [165, 420],
          [240, 540],
          [440, 560],
          [600, 460],
          [620, 270],
          [500, 150],
          [290, 150],
        ],
        extractedText: 'DEMO-01',
        shortUse: 'Minh họa khung nhận diện số #1 và công dụng chính.',
        uses: [
          'Kiểm tra vẽ khung màu và đánh số #1, #2 trên camera',
          'Chạm vào khung trên ảnh hoặc thẻ bên dưới để xem chi tiết',
        ],
        howToUse: 'Mở Cài đặt AI để gắn API key thật nếu chưa cấu hình.',
        proInsights: 'Hỗ trợ đa ngành: đồ vật, học tập, kỹ thuật, thuốc/mỹ phẩm, thực vật và dịch thuật.',
        safetyNotes: 'Không có lưu ý đặc biệt.',
      },
      {
        objectName: 'Nội dung mẫu số 2 (Demo)',
        category: 'Học tập / Tài liệu',
        confidenceScore: 84,
        polygon: [
          [400, 660],
          [380, 810],
          [490, 890],
          [730, 880],
          [820, 740],
          [790, 600],
          [590, 570],
        ],
        extractedText: '',
        shortUse: 'Minh họa nhận diện nhiều đối tượng khác lĩnh vực trong cùng 1 khung hình.',
        uses: ['Hiển thị song song nhiều đối tượng', 'Có thể hỏi nối tiếp ngay bên dưới kết quả'],
        howToUse: 'Chạm vào thẻ #2 để chuyển sang xem thông tin chi tiết của mục thứ 2.',
        proInsights: 'Khi tắt chế độ Siêu nhanh, AI giải thích sâu và dài hơn.',
        safetyNotes: 'Không có lưu ý đặc biệt.',
      },
    ],
  });
}

function buildModelCandidates(primaryModel, fallbackModels = FALLBACK_MODELS) {
  const candidates = [];
  for (const name of [primaryModel, ...fallbackModels]) {
    if (name && !candidates.includes(name)) {
      candidates.push(name);
    }
  }
  return candidates;
}

function isTransientModelError(err) {
  if (!err) return false;
  if (TRANSIENT_STATUS_CODES.has(err.upstreamStatus)) return true;
  if (err.name === 'TimeoutError' || err.name === 'AbortError') return true;
  const msg = String(err.message || '');
  return /high demand|overloaded|try again|unavailable|resource exhausted|rate limit|quota|timeout|aborted/i.test(msg);
}

function resetModelCooldowns(cooldownMap = modelCooldowns) {
  cooldownMap.clear();
  keyAuthCooldowns.clear();
  searchUnsupportedModels.clear();
  geminiKeyCursor = 0;
}

function cooldownKeyFor(modelName, apiKey, totalKeys) {
  if (!apiKey || totalKeys <= 1) return modelName;
  const tag = apiKey.length > 10 ? `${apiKey.slice(0, 6)}..${apiKey.slice(-4)}` : apiKey;
  return `${tag}::${modelName}`;
}

function isQuotaExhaustedError(err) {
  if (!err) return false;
  if (err.upstreamStatus === 429) return true;
  return /resource exhausted|rate limit|quota/i.test(String(err.message || ''));
}

function orderCandidatesByCooldown(candidates, cooldownMap = modelCooldowns, now = Date.now()) {
  const fresh = [];
  const cooled = [];
  for (const candidate of candidates) {
    const until = cooldownMap.get(candidate) || 0;
    if (until > now) {
      cooled.push(candidate);
    } else {
      if (until) cooldownMap.delete(candidate);
      fresh.push(candidate);
    }
  }
  return fresh.length > 0 ? fresh : cooled;
}

async function runWithModelFallback({
  primaryModel,
  apiKeys = null,
  run,
  cooldownMap = modelCooldowns,
  nowFn = Date.now,
  fallbackModels = FALLBACK_MODELS,
}) {
  const rawCandidates = buildModelCandidates(primaryModel, fallbackModels);
  const keyList = Array.isArray(apiKeys) && apiKeys.length > 0 ? apiKeys : [null];

  if (keyList.length <= 1) {
    const singleKey = keyList[0];
    const candidates = orderCandidatesByCooldown(rawCandidates, cooldownMap, nowFn());
    let lastTransientErr = null;

    for (const candidateModel of candidates) {
      try {
        const data = await run(candidateModel, singleKey);
        cooldownMap.delete(candidateModel);
        return { data, usedModel: candidateModel, usedKeyIndex: 0 };
      } catch (err) {
        if (!isTransientModelError(err)) {
          throw err;
        }
        const duration = isQuotaExhaustedError(err) ? QUOTA_COOLDOWN_MS : TRANSIENT_COOLDOWN_MS;
        cooldownMap.set(candidateModel, nowFn() + duration);
        lastTransientErr = err;
      }
    }

    throw Object.assign(
      new Error(
        'Hệ thống AI Google đang quá tải tạm thời trên các model dự phòng. Bạn vui lòng đợi vài giây rồi thử lại nhé.'
      ),
      { statusCode: 503, cause: lastTransientErr }
    );
  }

  // Multi-key pool: round-robin start key across requests and try all healthy keys on
  // the strongest model before downgrading to fallback models.
  const startIdx = geminiKeyCursor % keyList.length;
  geminiKeyCursor = (geminiKeyCursor + 1) % keyList.length;
  const rotatedKeys = [];
  for (let i = 0; i < keyList.length; i += 1) {
    const idx = (startIdx + i) % keyList.length;
    rotatedKeys.push({ key: keyList[idx], keyIndex: idx });
  }

  const now = nowFn();
  const freshPairs = [];
  const cooledPairs = [];
  for (const candidateModel of rawCandidates) {
    for (const entry of rotatedKeys) {
      const keyDeadUntil = keyAuthCooldowns.get(entry.key) || 0;
      if (keyDeadUntil > now) {
        continue;
      }
      if (keyDeadUntil) keyAuthCooldowns.delete(entry.key);
      const ck = cooldownKeyFor(candidateModel, entry.key, keyList.length);
      const until = cooldownMap.get(ck) || 0;
      const pair = { model: candidateModel, key: entry.key, keyIndex: entry.keyIndex, ck };
      if (until > now) {
        cooledPairs.push(pair);
      } else {
        if (until) cooldownMap.delete(ck);
        freshPairs.push(pair);
      }
    }
  }

  const pairs = freshPairs.length > 0 ? freshPairs : cooledPairs;
  let lastTransientErr = null;
  let lastAuthErr = null;

  for (const pair of pairs) {
    try {
      const data = await run(pair.model, pair.key);
      cooldownMap.delete(pair.ck);
      return { data, usedModel: pair.model, usedKeyIndex: pair.keyIndex };
    } catch (err) {
      if (err && (err.statusCode === 401 || err.upstreamStatus === 401 || err.upstreamStatus === 403)) {
        keyAuthCooldowns.set(pair.key, nowFn() + KEY_AUTH_COOLDOWN_MS);
        cooldownMap.set(pair.ck, nowFn() + KEY_AUTH_COOLDOWN_MS);
        lastAuthErr = err;
        continue;
      }
      if (!isTransientModelError(err)) {
        throw err;
      }
      const duration = isQuotaExhaustedError(err) ? QUOTA_COOLDOWN_MS : TRANSIENT_COOLDOWN_MS;
      cooldownMap.set(pair.ck, nowFn() + duration);
      lastTransientErr = err;
    }
  }

  if (lastAuthErr && !lastTransientErr) {
    throw lastAuthErr;
  }

  throw Object.assign(
    new Error(
      'Tất cả các Gemini API Key và model dự phòng đều đang quá tải hoặc hết hạn mức tạm thời. Vui lòng thử lại sau vài giây.'
    ),
    { statusCode: 503, cause: lastTransientErr || lastAuthErr }
  );
}

async function postGeminiGenerateContent({
  apiKey,
  model,
  requestBody,
  timeoutMs = GEMINI_TIMEOUT_MS,
  fetchImpl = fetch,
}) {
  const endpoint = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
    model
  )}:generateContent`;

  let response;
  try {
    response = await fetchImpl(endpoint, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey,
      },
      signal: AbortSignal.timeout(timeoutMs),
      body: JSON.stringify(requestBody),
    });
  } catch (networkErr) {
    const err = new Error(
      networkErr?.name === 'TimeoutError'
        ? `Model ${model} phản hồi chậm quá ${Math.round(timeoutMs / 1000)}s.`
        : networkErr?.message || 'Lỗi kết nối tới Gemini API.'
    );
    err.upstreamStatus = 504;
    err.statusCode = 504;
    throw err;
  }

  const payload = await response.json().catch(() => null);
  if (!response.ok) {
    const apiMessage = payload?.error?.message || `Gemini API trả về lỗi HTTP ${response.status}`;
    const err = new Error(apiMessage);
    err.upstreamStatus = response.status;
    err.statusCode = response.status === 401 || response.status === 403 ? 401 : 502;
    throw err;
  }

  const rawText = payload?.candidates?.[0]?.content?.parts
    ?.map((part) => part.text || '')
    .join('\n')
    .trim();

  if (!rawText) {
    throw Object.assign(new Error('AI không trả về nội dung phân tích. Vui lòng thử chụp lại rõ hơn.'), {
      statusCode: 502,
      upstreamStatus: 502,
    });
  }

  return rawText;
}

async function postGroqChatCompletion({
  groqApiKey,
  model = DEFAULT_GROQ_VISION_MODEL,
  messages,
  responseJson = false,
  temperature = 0.15,
  maxTokens = 1600,
  timeoutMs = GROQ_TIMEOUT_MS,
  fetchImpl = fetch,
}) {
  let response;
  const effectiveMaxTokens = /qwen/i.test(model)
    ? Math.min(maxTokens, 480)
    : maxTokens;
  const body = {
    model,
    messages,
    temperature,
    max_tokens: effectiveMaxTokens,
  };
  if (/qwen/i.test(model)) {
    body.reasoning_effort = 'none';
  }
  if (responseJson) {
    body.response_format = { type: 'json_object' };
  }

  try {
    response = await fetchImpl(GROQ_CHAT_COMPLETIONS_URL, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${groqApiKey}`,
        'Content-Type': 'application/json',
      },
      signal: AbortSignal.timeout(timeoutMs),
      body: JSON.stringify(body),
    });
  } catch (networkErr) {
    const err = new Error(
      networkErr?.name === 'TimeoutError'
        ? `Groq model ${model} phản hồi chậm quá ${Math.round(timeoutMs / 1000)}s.`
        : networkErr?.message || 'Lỗi kết nối tới Groq API.'
    );
    err.statusCode = 504;
    err.upstreamStatus = 504;
    throw err;
  }

  const payload = await response.json().catch(() => null);
  if (!response.ok) {
    const apiMessage = payload?.error?.message || `Groq API trả về lỗi HTTP ${response.status}`;
    const err = new Error(apiMessage);
    err.upstreamStatus = response.status;
    err.statusCode = response.status === 401 || response.status === 403 ? 401 : 502;
    throw err;
  }

  const content = payload?.choices?.[0]?.message?.content;
  const rawText = typeof content === 'string' ? content.trim() : '';
  if (!rawText) {
    throw Object.assign(new Error('Groq không trả về nội dung phân tích.'), {
      statusCode: 502,
      upstreamStatus: 502,
    });
  }
  return rawText;
}

function buildGroqJsonInstruction(domainMode = 'auto', liveMode = false) {
  if (domainMode === 'study') {
    return `\n\nTRẢ VỀ DUY NHẤT MỘT OBJECT JSON HỢP LỆ theo mẫu:
{
  "detectedDomain": "Học tập",
  "summary": "tóm tắt tiếng Việt",
  "followUpTip": "",
  "items": [
    {
      "questionLabel": "Câu 1",
      "objectName": "Câu 1: ...",
      "category": "Toán học",
      "confidenceScore": 92,
      "box_2d": [100, 100, 300, 900],
      "studentAnswer": "...",
      "howToUse": "lời giải từng bước",
      "correctAnswer": "...",
      "gradeStatus": "correct|wrong|solved|none",
      "wrongReason": "nếu wrong ghi rõ sai ở đâu; nếu correct/solved ghi lý do chốt đáp án",
      "shortUse": "nhận xét ngắn"${liveMode ? '' : ',\n      "uses": ["công thức/đáp án"],\n      "formulas": ["nếu là Toán/Lý/Hóa"],\n      "solutionSteps": [{"title": "Bước 1", "detail": "..."}],\n      "studyVisual": "CHỈ tạo khi thực sự là Toán hình/Đồ thị hàm số/Biểu đồ thống kê, tuyệt đối KHÔNG tạo cho câu chữ/Tiếng Anh",\n      "extractedText": "",\n      "proInsights": "",\n      "safetyNotes": ""'}
    }
  ]
}`;
  }

  return `\n\nTRẢ VỀ DUY NHẤT MỘT OBJECT JSON HỢP LỆ theo mẫu:
{
  "detectedDomain": "Đồ vật & Đời sống",
  "summary": "tóm tắt 1 câu tiếng Việt",
  "followUpTip": "",
  "items": [
    {
      "objectName": "Tên vật thể bằng tiếng Việt",
      "category": "Danh mục tiếng Việt",
      "confidenceScore": 90,
      "box_2d": [100, 100, 400, 400],
      "shortUse": "mô tả ngắn gọn bằng tiếng Việt"${liveMode && domainMode !== 'nature' ? '' : ',\n      "uses": ["công dụng 1", "công dụng 2"],\n      "edibilityStatus": "safe|caution|toxic|deadly|none",\n      "toxicityPercent": 0,\n      "toxinName": "",\n      "medicinal": false,\n      "treatsDiseases": ["bệnh/triệu chứng chữa được nếu là dược liệu"],\n      "partsUsed": "bộ phận dùng",\n      "activeCompounds": "hoạt chất chính",\n      "suggestedDishes": ["gợi ý món ăn nếu là thực phẩm an toàn"],\n      "extractedText": "",\n      "howToUse": "",\n      "proInsights": "",\n      "safetyNotes": ""'}
    }
  ]
}`;
}

async function callGroqVision({
  groqApiKey,
  model = (process.env.GROQ_VISION_MODEL || DEFAULT_GROQ_VISION_MODEL).trim(),
  imageBase64,
  mimeType,
  customPrompt,
  fastMode = false,
  domainMode = 'auto',
  liveMode = false,
  fetchImpl = fetch,
}) {
  const promptText =
    buildAnalysisPrompt(customPrompt, fastMode, domainMode, liveMode) +
    buildGroqJsonInstruction(domainMode, liveMode);
  const rawText = await postGroqChatCompletion({
    groqApiKey,
    model,
    responseJson: true,
    temperature: domainMode === 'study' || fastMode || liveMode ? 0.1 : 0.2,
    maxTokens: domainMode === 'study' ? (liveMode ? 1600 : 3800) : liveMode ? 1400 : 2800,
    timeoutMs: liveMode ? GEMINI_LIVE_TIMEOUT_MS : GROQ_TIMEOUT_MS,
    fetchImpl,
    messages: [
      {
        role: 'user',
        content: [
          {
            type: 'image_url',
            image_url: { url: `data:${mimeType};base64,${imageBase64}` },
          },
          { type: 'text', text: promptText },
        ],
      },
    ],
  });
  return { data: parseAnalysisJsonSafely(rawText), usedModel: model };
}

async function callGroqFollowUp({
  groqApiKey,
  model = (process.env.GROQ_VISION_MODEL || DEFAULT_GROQ_VISION_MODEL).trim(),
  imageBase64,
  mimeType,
  itemContext,
  question,
  domainMode = 'auto',
  voiceMode = false,
  fetchImpl = fetch,
}) {
  const contextText = itemContext
    ? `Ngữ cảnh đối tượng trên màn hình: ${itemContext}.`
    : 'Người dùng đang hỏi về hình ảnh hiện tại.';
  const styleInstruction = voiceMode
    ? 'Đây là trợ lý giọng nói AI: trả lời ngay vào trọng tâm câu hỏi bằng tiếng Việt tự nhiên như đang nói chuyện trực tiếp (1-4 câu rõ ràng, đủ ý). Nếu hỏi theo số thứ tự ("số 1", "#1"...), trả lời ĐÚNG vật thể mang số đó trong ngữ cảnh kèm ảnh. TUYỆT ĐỐI KHÔNG dùng Markdown **, *, #, hay gạch đầu dòng.'
    : 'Hãy quan sát ảnh đính kèm và ngữ cảnh để trả lời chi tiết, dễ hiểu bằng tiếng Việt.';
  const prompt = `Bạn là trợ lý AI đa lĩnh vực am hiểu mọi ngành nghề. ${contextText}
Câu hỏi của người dùng: "${question}"
${styleInstruction}`;

  const content = imageBase64
    ? [
        { type: 'image_url', image_url: { url: `data:${mimeType};base64,${imageBase64}` } },
        { type: 'text', text: prompt },
      ]
    : prompt;

  const answer = await postGroqChatCompletion({
    groqApiKey,
    model,
    responseJson: false,
    temperature: domainMode === 'study' ? 0.15 : 0.25,
    maxTokens: voiceMode ? 450 : domainMode === 'study' ? 1800 : 1000,
    fetchImpl,
    messages: [{ role: 'user', content }],
  });
  return { data: answer, usedModel: model };
}

function resolveAudioExtension(mimeType = '') {
  const lower = String(mimeType).toLowerCase();
  if (lower.includes('mp4') || lower.includes('m4a') || lower.includes('aac')) return 'm4a';
  if (lower.includes('ogg')) return 'ogg';
  if (lower.includes('wav')) return 'wav';
  if (lower.includes('mpeg') || lower.includes('mp3')) return 'mp3';
  return 'webm';
}

async function callGroqSpeechToText({
  groqApiKey,
  model = (process.env.GROQ_STT_MODEL || DEFAULT_GROQ_STT_MODEL).trim(),
  audioBase64,
  mimeType = 'audio/webm',
  language = 'vi',
  prompt = '',
  timeoutMs = GROQ_STT_TIMEOUT_MS,
  fetchImpl = fetch,
}) {
  const cleanBase64 = String(audioBase64 || '').replace(/^data:[^;]+;base64,/i, '').trim();
  if (!cleanBase64) {
    throw Object.assign(new Error('Dữ liệu âm thanh trống.'), { statusCode: 400 });
  }
  const audioBuffer = Buffer.from(cleanBase64, 'base64');
  if (!audioBuffer.length) {
    throw Object.assign(new Error('Không đọc được dữ liệu âm thanh hợp lệ.'), { statusCode: 400 });
  }

  const baseMime = String(mimeType || 'audio/webm').split(';')[0].trim() || 'audio/webm';
  const ext = resolveAudioExtension(baseMime);
  const form = new FormData();
  form.append('file', new Blob([audioBuffer], { type: baseMime }), `voice.${ext}`);
  form.append('model', model);
  if (language) {
    form.append('language', String(language).trim());
  }
  if (prompt && String(prompt).trim()) {
    form.append('prompt', String(prompt).trim());
  }
  form.append('response_format', 'json');
  form.append('temperature', '0');

  let response;
  try {
    response = await fetchImpl(GROQ_AUDIO_TRANSCRIPTIONS_URL, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${groqApiKey}`,
      },
      signal: AbortSignal.timeout(timeoutMs),
      body: form,
    });
  } catch (networkErr) {
    const err = new Error(
      networkErr?.name === 'TimeoutError'
        ? `Groq STT ${model} phản hồi chậm quá ${Math.round(timeoutMs / 1000)}s.`
        : networkErr?.message || 'Lỗi kết nối tới Groq STT API.'
    );
    err.statusCode = 504;
    err.upstreamStatus = 504;
    throw err;
  }

  const payload = await response.json().catch(() => null);
  if (!response.ok) {
    const apiMessage = payload?.error?.message || `Groq STT trả về lỗi HTTP ${response.status}`;
    const err = new Error(apiMessage);
    err.upstreamStatus = response.status;
    err.statusCode = response.status === 401 || response.status === 403 ? 401 : 502;
    throw err;
  }

  const text = typeof payload?.text === 'string' ? payload.text.trim() : '';
  return { text, usedModel: model };
}

function shouldFallbackToGroq(err) {
  if (!err) return false;
  if (err.statusCode === 401) return false;
  return true;
}

async function callGeminiVision({
  apiKey,
  apiKeys,
  model,
  imageBase64,
  mimeType,
  customPrompt,
  fastMode = false,
  domainMode = 'auto',
  liveMode = false,
  fetchImpl = fetch,
}) {
  const isStudy = domainMode === 'study';
  const fallbackModels = isStudy
    ? liveMode || fastMode
      ? STUDY_FAST_FALLBACK_MODELS
      : STUDY_FALLBACK_MODELS
    : FALLBACK_MODELS;
  const resolvedKeys =
    Array.isArray(apiKeys) && apiKeys.length > 0 ? apiKeys : parseApiKeyList(apiKey || '');

  return runWithModelFallback({
    primaryModel: model,
    apiKeys: resolvedKeys,
    fallbackModels,
    run: async (candidateModel, candidateKey) => {
      const activeKey = candidateKey || apiKey;
      const generationConfig = {
        temperature: isStudy || fastMode || liveMode ? 0.1 : 0.2,
        maxOutputTokens: isStudy ? (liveMode ? 1600 : 4096) : liveMode ? 1600 : fastMode ? 3200 : 4096,
        responseMimeType: 'application/json',
        responseSchema: buildAnalysisSchema(liveMode, domainMode),
      };

      if ((isStudy || liveMode || fastMode) && /^gemini-3\./i.test(candidateModel)) {
        generationConfig.thinkingConfig = {
          thinkingLevel: liveMode || fastMode ? 'LOW' : 'MEDIUM',
        };
      }

      const contents = [
        {
          parts: [
            {
              inline_data: {
                mime_type: mimeType,
                data: imageBase64,
              },
            },
            { text: buildAnalysisPrompt(customPrompt, fastMode, domainMode, liveMode) },
          ],
        },
      ];

      const useSearch =
        process.env.ENABLE_GEMINI_SEARCH === 'true' &&
        !liveMode &&
        !searchUnsupportedModels.has(candidateModel);
      let rawText;
      try {
        rawText = await postGeminiGenerateContent({
          apiKey: activeKey,
          model: candidateModel,
          timeoutMs: liveMode ? GEMINI_LIVE_TIMEOUT_MS : GEMINI_TIMEOUT_MS,
          fetchImpl,
          requestBody: {
            contents,
            generationConfig,
            ...(useSearch
              ? {
                  tools: [
                    {
                      googleSearchRetrieval: {
                        dynamicRetrievalConfig: {
                          mode: 'MODE_UNSPECIFIED',
                          dynamicThreshold: 0.0,
                        },
                      },
                    },
                  ],
                }
              : {}),
          },
        });
      } catch (err) {
        if (
          useSearch &&
          err &&
          (err.upstreamStatus === 400 || err.upstreamStatus === 403 || err.upstreamStatus === 429)
        ) {
          rawText = await postGeminiGenerateContent({
            apiKey: activeKey,
            model: candidateModel,
            timeoutMs: liveMode ? GEMINI_LIVE_TIMEOUT_MS : GEMINI_TIMEOUT_MS,
            fetchImpl,
            requestBody: { contents, generationConfig },
          });
          searchUnsupportedModels.add(candidateModel);
        } else {
          throw err;
        }
      }

      return parseAnalysisJsonSafely(rawText);
    },
  });
}

async function callGeminiFollowUp({
  apiKey,
  apiKeys,
  model,
  imageBase64,
  mimeType,
  itemContext,
  question,
  domainMode = 'auto',
  voiceMode = false,
  fetchImpl = fetch,
}) {
  const contextText = itemContext
    ? `Ngữ cảnh đối tượng trên màn hình: ${itemContext}.`
    : 'Người dùng đang hỏi về hình ảnh hiện tại.';
  const styleInstruction = voiceMode
    ? 'Đây là trợ lý giọng nói AI: trả lời ngay vào trọng tâm câu hỏi bằng tiếng Việt tự nhiên như đang nói chuyện trực tiếp (1-4 câu rõ ràng, đủ ý). QUAN TRỌNG: nếu người dùng hỏi số thứ tự ("số 1", "#1", "mục 2"...), BẮT BUỘC trả lời ĐÚNG vật thể mang số đó trong phần "Ngữ cảnh đối tượng trên màn hình" kết hợp với ảnh đính kèm (tuyệt đối không nhầm sang vật khác). TUYỆT ĐỐI KHÔNG dùng ký tự Markdown như **, *, #, hay gạch đầu dòng.'
    : 'Hãy quan sát lại ảnh đính kèm và "Ngữ cảnh đối tượng trên màn hình" (đặc biệt nếu hỏi theo số #1, #2...) để trả lời chi tiết, dễ hiểu, chính xác bằng tiếng Việt (nếu là bài tập thì giải từng bước rõ ràng theo đúng chuyên ngành; nếu là thuốc/y tế/điện áp cao thì nhắc mang tính tham khảo).';
  const prompt = `Bạn là trợ lý AI đa lĩnh vực am hiểu mọi ngành nghề. ${contextText}
Câu hỏi của người dùng: "${question}"
${styleInstruction}`;
  const resolvedKeys =
    Array.isArray(apiKeys) && apiKeys.length > 0 ? apiKeys : parseApiKeyList(apiKey || '');

  return runWithModelFallback({
    primaryModel: model,
    apiKeys: resolvedKeys,
    fallbackModels: domainMode === 'study' ? STUDY_FALLBACK_MODELS : FALLBACK_MODELS,
    run: (candidateModel, candidateKey) =>
      postGeminiGenerateContent({
        apiKey: candidateKey || apiKey,
        model: candidateModel,
        fetchImpl,
        requestBody: {
          contents: [
            {
              parts: [
                { text: prompt },
                ...(imageBase64
                  ? [
                      {
                        inline_data: {
                          mime_type: mimeType,
                          data: imageBase64,
                        },
                      },
                    ]
                  : []),
              ],
            },
          ],
          generationConfig: {
            temperature: domainMode === 'study' ? 0.15 : 0.25,
            maxOutputTokens: voiceMode
              ? 450
              : domainMode === 'study'
                ? 2048
                : 1000,
          },
        },
      }),
  });
}

function serveStaticFile(reqPath, res) {
  const pathOnly = (reqPath || '/').split('?')[0] || '/';
  if (pathOnly === '/app') {
    res.writeHead(302, { Location: '/app/' });
    res.end();
    return;
  }
  const cleanPath = pathOnly === '/'
    ? '/index.html'
    : (pathOnly === '/app/' ? '/app/index.html' : pathOnly);
  const resolvedPath = path.resolve(PUBLIC_DIR, `.${cleanPath}`);
  if (resolvedPath !== PUBLIC_DIR && !resolvedPath.startsWith(PUBLIC_DIR + path.sep)) {
    res.writeHead(403, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Forbidden');
    return;
  }

  fs.readFile(resolvedPath, (err, data) => {
    if (err) {
      const notFound = err.code === 'ENOENT' || err.code === 'EISDIR';
      res.writeHead(notFound ? 404 : 500, {
        'Content-Type': 'text/plain; charset=utf-8',
      });
      res.end(notFound ? 'Not Found' : 'Internal Server Error');
      return;
    }
    const ext = path.extname(resolvedPath).toLowerCase();
    res.writeHead(200, {
      'Content-Type': MIME_TYPES[ext] || 'application/octet-stream',
    });
    res.end(data);
  });
}

function sendSmtpEmail({
  smtpUser,
  smtpPass,
  smtpHost = 'smtp.gmail.com',
  smtpPort = 465,
  toList,
  subject,
  textBody,
  imageBase64 = '',
  mimeType = 'image/jpeg',
}) {
  return new Promise((resolve, reject) => {
    const cleanPass = String(smtpPass || '').replace(/\s+/g, '');
    const boundary = `----sos_${Date.now()}`;
    const recipients = toList.filter(Boolean);
    if (!smtpUser || !cleanPass || recipients.length === 0) {
      reject(new Error('Thiếu cấu hình SMTP hoặc danh sách người nhận.'));
      return;
    }

    const parts = [
      `--${boundary}\r\nContent-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n${Buffer.from(textBody, 'utf8').toString('base64')}\r\n`,
    ];
    const cleanImg = String(imageBase64 || '').replace(/^data:[^;]+;base64,/i, '').trim();
    if (cleanImg) {
      const ext = mimeType === 'image/png' ? 'png' : 'jpg';
      parts.push(
        `--${boundary}\r\nContent-Type: ${mimeType}; name="sos_scene.${ext}"\r\nContent-Transfer-Encoding: base64\r\nContent-Disposition: attachment; filename="sos_scene.${ext}"\r\n\r\n${cleanImg}\r\n`
      );
    }
    const rawMail = [
      `From: "AI Omni SOS" <${smtpUser}>`,
      `To: ${recipients.join(', ')}`,
      `Subject: =?UTF-8?B?${Buffer.from(subject, 'utf8').toString('base64')}?=`,
      'MIME-Version: 1.0',
      `Content-Type: multipart/mixed; boundary="${boundary}"`,
      '',
      ...parts,
      `--${boundary}--`,
      '.',
    ].join('\r\n');

    const socket = tls.connect({ host: smtpHost, port: smtpPort, servername: smtpHost });
    socket.setTimeout(15000);
    let buffer = '';
    let step = 0;
    let rcptIdx = 0;
    let settled = false;

    const fail = (err) => {
      if (settled) return;
      settled = true;
      socket.destroy();
      reject(err);
    };

    const sendLine = (line) => socket.write(`${line}\r\n`);

    socket.on('timeout', () => fail(new Error('Hết thời gian kết nối Gmail SMTP.')));
    socket.on('error', (err) => fail(err));
    socket.on('data', (chunk) => {
      buffer += chunk.toString('utf8');
      const lines = buffer.split(/\r?\n/);
      buffer = lines.pop() || '';
      for (const line of lines) {
        if (!line) continue;
        if (/^\d{3}-/.test(line)) continue;
        const code = Number.parseInt(line.slice(0, 3), 10);
        if (code >= 400) {
          fail(new Error(`Gmail SMTP lỗi (${code}): ${line}`));
          return;
        }
        if (step === 0 && code === 220) {
          step = 1;
          sendLine('EHLO ai-omni-sos');
        } else if (step === 1 && code === 250) {
          step = 2;
          sendLine('AUTH LOGIN');
        } else if (step === 2 && code === 334) {
          step = 3;
          sendLine(Buffer.from(smtpUser, 'utf8').toString('base64'));
        } else if (step === 3 && code === 334) {
          step = 4;
          sendLine(Buffer.from(cleanPass, 'utf8').toString('base64'));
        } else if (step === 4 && code === 235) {
          step = 5;
          sendLine(`MAIL FROM:<${smtpUser}>`);
        } else if (step === 5 && code === 250) {
          step = 6;
          rcptIdx = 0;
          sendLine(`RCPT TO:<${recipients[rcptIdx]}>`);
        } else if (step === 6 && (code === 250 || code === 251)) {
          rcptIdx += 1;
          if (rcptIdx < recipients.length) {
            sendLine(`RCPT TO:<${recipients[rcptIdx]}>`);
          } else {
            step = 7;
            sendLine('DATA');
          }
        } else if (step === 7 && code === 354) {
          step = 8;
          socket.write(`${rawMail}\r\n`);
        } else if (step === 8 && code === 250) {
          step = 9;
          sendLine('QUIT');
          if (!settled) {
            settled = true;
            socket.end();
            resolve({ sentCount: recipients.length });
          }
        }
      }
    });
  });
}

async function dispatchSosEmailAlert({
  senderName,
  emergencyNote,
  emails,
  phones,
  latitude,
  longitude,
  accuracy,
  imageBase64,
  mimeType,
  timestamp,
  fetchImpl = fetch,
}) {
  const validEmails = (Array.isArray(emails) ? emails : [])
    .map((e) => String(e || '').trim())
    .filter((e) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e))
    .slice(0, 5);
  if (validEmails.length === 0) {
    return { emailSent: false, sentCount: 0, reason: 'Chưa có địa chỉ Gmail người thân hợp lệ.' };
  }

  const hasCoords = Number.isFinite(Number(latitude)) && Number.isFinite(Number(longitude));
  const mapUrl = hasCoords ? `https://maps.google.com/?q=${latitude},${longitude}` : '';
  const subject = `🆘 KHẨN CẤP SOS: ${senderName || 'Người thân'} đang cần cứu hộ!`;
  const textBody = [
    `CẢNH BÁO SOS KHẨN CẤP TỪ ${senderName || 'Ứng dụng AI Omni SOS'}`,
    `Thời gian: ${timestamp || new Date().toISOString()}`,
    emergencyNote ? `Nội dung: ${emergencyNote}` : '',
    hasCoords
      ? `Vị trí GPS: ${latitude}, ${longitude} (sai số ~${Math.round(Number(accuracy || 0))}m)\nBản đồ Google Maps: ${mapUrl}`
      : 'Vị trí GPS: Chưa lấy được tọa độ vệ tinh.',
    Array.isArray(phones) && phones.length > 0 ? `SĐT liên hệ: ${phones.join(', ')}` : '',
  ]
    .filter(Boolean)
    .join('\n');

  const resendKey = (process.env.RESEND_API_KEY || '').trim();
  if (resendKey) {
    const cleanImg = String(imageBase64 || '').replace(/^data:[^;]+;base64,/i, '').trim();
    const res = await fetchImpl('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${resendKey}`,
        'Content-Type': 'application/json',
      },
      signal: AbortSignal.timeout(15000),
      body: JSON.stringify({
        from: process.env.RESEND_FROM_EMAIL || 'AI Omni SOS <onboarding@resend.dev>',
        to: validEmails,
        subject,
        text: textBody,
        ...(cleanImg
          ? {
              attachments: [
                {
                  filename: mimeType === 'image/png' ? 'sos_scene.png' : 'sos_scene.jpg',
                  content: cleanImg,
                },
              ],
            }
          : {}),
      }),
    });
    if (!res.ok) {
      const errJson = await res.json().catch(() => null);
      throw new Error(errJson?.message || `Resend lỗi HTTP ${res.status}`);
    }
    return { emailSent: true, provider: 'resend', sentCount: validEmails.length, mapUrl };
  }

  const smtpUser = (process.env.SMTP_USER || '').trim();
  const smtpPass = (process.env.SMTP_PASS || '').trim();
  if (smtpUser && smtpPass) {
    await sendSmtpEmail({
      smtpUser,
      smtpPass,
      smtpHost: (process.env.SMTP_HOST || 'smtp.gmail.com').trim(),
      smtpPort: Number(process.env.SMTP_PORT) || 465,
      toList: validEmails,
      subject,
      textBody,
      imageBase64,
      mimeType,
    });
    return { emailSent: true, provider: 'gmail_smtp', sentCount: validEmails.length, mapUrl };
  }

  return {
    emailSent: false,
    sentCount: 0,
    mapUrl,
    reason: 'Server chưa cấu hình SMTP_USER/SMTP_PASS hoặc RESEND_API_KEY để gửi Gmail tự động (SMS & gọi điện vẫn hoạt động trực tiếp trên máy).',
  };
}

function getAppVersionMeta() {
  let fileMeta = {};
  const versionFile = path.join(__dirname, 'app-version.json');
  if (fs.existsSync(versionFile)) {
    try {
      fileMeta = JSON.parse(fs.readFileSync(versionFile, 'utf8'));
    } catch {
      fileMeta = {};
    }
  }
  const envCode = Number.parseInt(process.env.APP_LATEST_VERSION_CODE || '', 10);
  const versionCode = Number.isFinite(envCode) && envCode > 0
    ? envCode
    : (Number.isFinite(Number(fileMeta.versionCode)) ? Number(fileMeta.versionCode) : 1);
  const versionName = (process.env.APP_LATEST_VERSION_NAME || fileMeta.versionName || '1.0.0').toString();
  const apkUrl = (
    process.env.APP_LATEST_APK_URL ||
    fileMeta.apkUrl ||
    'https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases/latest/download/app-release.apk'
  ).toString();
  const releaseNotes = (process.env.APP_LATEST_RELEASE_NOTES || fileMeta.releaseNotes || '').toString();
  const forceUpdate = process.env.APP_FORCE_UPDATE !== undefined
    ? process.env.APP_FORCE_UPDATE === 'true'
    : Boolean(fileMeta.forceUpdate);
  return { versionCode, versionName, apkUrl, releaseNotes, forceUpdate };
}

function loadSosBeaconsFile(filePath) {
  if (!filePath) return [];
  try {
    if (fs.existsSync(filePath)) {
      const parsed = JSON.parse(fs.readFileSync(filePath, 'utf8'));
      if (Array.isArray(parsed)) return parsed;
    }
  } catch {
    return [];
  }
  return [];
}

function saveSosBeaconsFile(filePath, list) {
  if (!filePath) return;
  try {
    fs.writeFileSync(filePath, JSON.stringify(list.slice(0, 200), null, 2), 'utf8');
  } catch {
    // Ignore read-only fs errors in restricted containers
  }
}

function normalizeCoord(v) {
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}

function createAppServer({
  fetchImpl = fetch,
  beaconsFilePath = path.join(__dirname, 'sos-beacons.json'),
} = {}) {
  const sosBeacons = loadSosBeaconsFile(beaconsFilePath);
  const upsertSosBeacon = (raw) => {
    const now = Date.now();
    const rawCode = typeof raw.sosCode === 'string' ? raw.sosCode.trim().toUpperCase() : '';
    const code = rawCode || `SOS-${(now % 1000000).toString().padStart(6, '0')}`;
    const existingIdx = sosBeacons.findIndex((b) => b.sosCode === code);
    const inOriginLat = normalizeCoord(raw.originLat ?? raw.lat ?? raw.latitude);
    const inOriginLng = normalizeCoord(raw.originLng ?? raw.lng ?? raw.longitude);
    const inCurLat = normalizeCoord(raw.currentLat ?? raw.lat ?? raw.latitude ?? inOriginLat);
    const inCurLng = normalizeCoord(raw.currentLng ?? raw.lng ?? raw.longitude ?? inOriginLng);
    const senderName = typeof raw.senderName === 'string' && raw.senderName.trim()
      ? raw.senderName.trim().slice(0, 48)
      : 'Người dùng AI Omni';
    const message = typeof raw.message === 'string' && raw.message.trim()
      ? raw.message.trim().slice(0, 240)
      : 'KHẨN CẤP! Cần cứu hộ!';
    const status = raw.status === 'resolved' ? 'resolved' : 'active';
    const accuracy = normalizeCoord(raw.originAccuracy ?? raw.accuracy);

    if (existingIdx >= 0) {
      const prev = sosBeacons[existingIdx];
      const updated = {
        ...prev,
        senderName: senderName || prev.senderName,
        message: message || prev.message,
        // Lock Point X permanently once recorded!
        originLat: prev.originLat ?? inOriginLat,
        originLng: prev.originLng ?? inOriginLng,
        originAccuracy: prev.originAccuracy ?? accuracy,
        originTimestampMs: prev.originTimestampMs || now,
        currentLat: inCurLat ?? prev.currentLat,
        currentLng: inCurLng ?? prev.currentLng,
        currentTimestampMs: now,
        status,
      };
      sosBeacons.splice(existingIdx, 1);
      sosBeacons.unshift(updated);
      saveSosBeaconsFile(beaconsFilePath, sosBeacons);
      return updated;
    }

    const created = {
      sosCode: code,
      senderName,
      message,
      originLat: inOriginLat,
      originLng: inOriginLng,
      originAccuracy: accuracy,
      originTimestampMs: Number(raw.originTimestampMs) || now,
      currentLat: inCurLat,
      currentLng: inCurLng,
      currentTimestampMs: Number(raw.currentTimestampMs) || now,
      status,
    };
    sosBeacons.unshift(created);
    if (sosBeacons.length > 200) sosBeacons.length = 200;
    saveSosBeaconsFile(beaconsFilePath, sosBeacons);
    return created;
  };

  return http.createServer(async (req, res) => {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }
    const urlPath = (req.url || '/').split('?')[0];

    if (req.method === 'GET' && urlPath === '/api/health') {
      const serverKeys = resolveGeminiApiKeys('');
      sendJson(res, 200, {
        ok: true,
        hasServerApiKey: serverKeys.length > 0,
        geminiKeyCount: serverKeys.length,
        hasGroqApiKey: Boolean((process.env.GROQ_API_KEY || '').trim()),
        hasGroqStt: Boolean((process.env.GROQ_API_KEY || '').trim()),
        model: process.env.GEMINI_MODEL || DEFAULT_MODEL,
        groqModel: process.env.GROQ_VISION_MODEL || DEFAULT_GROQ_VISION_MODEL,
        groqSttModel: process.env.GROQ_STT_MODEL || DEFAULT_GROQ_STT_MODEL,
      });
      return;
    }

    if (req.method === 'GET' && urlPath === '/api/app-version') {
      sendJson(res, 200, { ok: true, ...getAppVersionMeta() });
      return;
    }

    if (req.method === 'GET' && urlPath === '/download-apk') {
      const { apkUrl } = getAppVersionMeta();
      res.writeHead(302, { Location: apkUrl });
      res.end();
      return;
    }

    if (req.method === 'GET' && urlPath === '/api/sos-beacons') {
      const reqUrl = new URL(req.url || '/api/sos-beacons', 'http://localhost');
      const statusFilter = reqUrl.searchParams.get('status');
      const filtered = statusFilter
        ? sosBeacons.filter((b) => b.status === statusFilter)
        : sosBeacons;
      sendJson(res, 200, { ok: true, beacons: filtered.slice(0, 100) });
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/sos-beacons') {
      try {
        const body = await readJsonBody(req);
        const beacon = upsertSosBeacon(body || {});
        sendJson(res, 200, { ok: true, beacon });
      } catch (err) {
        sendJson(res, err.statusCode || 400, {
          ok: false,
          error: err.message || 'Không lưu được điểm SOS.',
        });
      }
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/sos-beacons/resolve') {
      try {
        const body = await readJsonBody(req);
        const code = typeof body?.sosCode === 'string' ? body.sosCode.trim().toUpperCase() : '';
        const idx = sosBeacons.findIndex((b) => b.sosCode === code);
        if (idx >= 0) {
          sosBeacons[idx] = {
            ...sosBeacons[idx],
            status: 'resolved',
            currentTimestampMs: Date.now(),
          };
          saveSosBeaconsFile(beaconsFilePath, sosBeacons);
          sendJson(res, 200, { ok: true, beacon: sosBeacons[idx] });
        } else {
          sendJson(res, 404, { ok: false, error: 'Không tìm thấy mã SOS.' });
        }
      } catch (err) {
        sendJson(res, err.statusCode || 400, { ok: false, error: err.message });
      }
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/sos-alert') {
      try {
        const body = await readJsonBody(req);
        const {
          senderName,
          emergencyNote,
          message,
          emails,
          phones,
          latitude,
          lat,
          longitude,
          lng,
          accuracy,
          imageBase64,
          mimeType,
          timestamp,
          demoMode,
        } = body || {};

        if (demoMode === true) {
          sendJson(res, 200, {
            ok: true,
            emailSent: true,
            provider: 'demo',
            sentCount: Array.isArray(emails) ? emails.length : 1,
          });
          return;
        }

        const safeMimeType = ALLOWED_MIME_TYPES.has(mimeType) ? mimeType : 'image/jpeg';
        const resolvedNote = typeof emergencyNote === 'string' && emergencyNote.trim()
          ? emergencyNote.trim()
          : (typeof message === 'string' ? message.trim() : '');
        const outcome = await dispatchSosEmailAlert({
          senderName: typeof senderName === 'string' ? senderName.trim() : '',
          emergencyNote: resolvedNote,
          emails,
          phones,
          latitude: latitude ?? lat,
          longitude: longitude ?? lng,
          accuracy,
          imageBase64: typeof imageBase64 === 'string' ? imageBase64 : '',
          mimeType: safeMimeType,
          timestamp: typeof timestamp === 'string' ? timestamp : new Date().toISOString(),
          fetchImpl,
        });
        sendJson(res, 200, { ok: true, ...outcome });
      } catch (err) {
        sendJson(res, err.statusCode || 500, {
          ok: false,
          error: err.message || 'Không gửi được email cảnh báo SOS.',
        });
      }
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/analyze') {
      try {
        const body = await readJsonBody(req);
        const {
          imageBase64,
          mimeType,
          apiKeyOverride,
          modelOverride,
          customPrompt,
          demoMode,
          fastMode,
          domainMode,
          liveMode,
        } = body;

        if (!imageBase64 || typeof imageBase64 !== 'string') {
          sendJson(res, 400, { ok: false, error: 'Thiếu dữ liệu ảnh (imageBase64).' });
          return;
        }

        const safeMimeType = ALLOWED_MIME_TYPES.has(mimeType) ? mimeType : 'image/jpeg';

        const safeDomainMode = typeof domainMode === 'string' ? domainMode : 'auto';

        if (demoMode === true) {
          sendJson(res, 200, {
            ok: true,
            mode: 'demo',
            model: 'demo-simulator',
            result: buildDemoResult(customPrompt, safeDomainMode),
          });
          return;
        }

        const apiKeys = resolveGeminiApiKeys(apiKeyOverride);
        const groqApiKey = (process.env.GROQ_API_KEY || '').trim();

        if (apiKeys.length === 0 && !groqApiKey) {
          sendJson(res, 400, {
            ok: false,
            code: 'MISSING_API_KEY',
            error:
              'Chưa có GEMINI_API_KEY hoặc GROQ_API_KEY. Hãy nhập key trong mục Cài đặt, thêm vào file .env, hoặc bật Chế độ Demo để thử nghiệm.',
          });
          return;
        }

        const useFastMode = Boolean(fastMode);
        const isLive = Boolean(liveMode);
        const model =
          (typeof modelOverride === 'string' && modelOverride.trim()) ||
          (safeDomainMode === 'study'
            ? useFastMode || isLive
              ? STUDY_FAST_MODEL
              : STUDY_MODEL
            : useFastMode
              ? FAST_MODEL
              : (process.env.GEMINI_MODEL || DEFAULT_MODEL).trim());

        let result;
        let usedModel;
        let usedMode = 'gemini';

        if (apiKeys.length > 0) {
          try {
            ({ data: result, usedModel } = await callGeminiVision({
              apiKey: apiKeys[0],
              apiKeys,
              model,
              imageBase64,
              mimeType: safeMimeType,
              customPrompt,
              fastMode: useFastMode,
              domainMode: safeDomainMode,
              liveMode: isLive,
              fetchImpl,
            }));
          } catch (geminiErr) {
            if (!groqApiKey || !shouldFallbackToGroq(geminiErr)) {
              throw geminiErr;
            }
            usedMode = 'groq';
            ({ data: result, usedModel } = await callGroqVision({
              groqApiKey,
              imageBase64,
              mimeType: safeMimeType,
              customPrompt,
              fastMode: useFastMode,
              domainMode: safeDomainMode,
              liveMode: isLive,
              fetchImpl,
            }));
          }
        } else {
          usedMode = 'groq';
          ({ data: result, usedModel } = await callGroqVision({
            groqApiKey,
            imageBase64,
            mimeType: safeMimeType,
            customPrompt,
            fastMode: useFastMode,
            domainMode: safeDomainMode,
            liveMode: isLive,
            fetchImpl,
          }));
        }

        sendJson(res, 200, {
          ok: true,
          mode: usedMode,
          model: usedModel,
          result,
        });
      } catch (err) {
        sendJson(res, err.statusCode || 500, {
          ok: false,
          error: err.message || 'Lỗi máy chủ khi phân tích ảnh.',
        });
      }
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/health') {
      try {
        const body = await readJsonBody(req);
        const {
          imageBase64,
          mimeType,
          apiKeyOverride,
          modelOverride,
          customPrompt,
          demoMode,
          fastMode,
          liveMode,
        } = body;

        if (!imageBase64 || typeof imageBase64 !== 'string') {
          sendJson(res, 400, { ok: false, error: 'Thiếu dữ liệu ảnh (imageBase64) cho Health Mode.' });
          return;
        }

        const safeMimeType = ALLOWED_MIME_TYPES.has(mimeType) ? mimeType : 'image/jpeg';

        if (demoMode === true) {
          sendJson(res, 200, {
            ok: true,
            mode: 'demo',
            model: 'demo-simulator',
            result: {
              objectName: '[Demo] Vết ban đỏ trên da',
              category: 'Da liễu',
              box_2d: [100, 100, 300, 300],
              severityLevel: 'moderate',
              possibleDiseases: ['Viêm da tiếp xúc (60%)', 'Dị ứng (25%)', 'Nấm da (15%)'],
              mainDiagnosis: 'Viêm da tiếp xúc',
              symptoms: ['Vết ban đỏ', 'Ngứa', 'Nổi mẩn'],
              causes: ['Tiếp xúc với chất kích ứng', 'Dị ứng'],
              suggestedMedications: ['Betamethasone (thoa 2 lần/ngày)', 'Cetirizine 10mg (1 viên/ngày)'],
              homeRemedies: ['Tránh gãi', 'Rửa bằng nước ấm', 'Thoa dưỡm da'],
              emergencyWarning: false,
              emergencyReason: '',
              whenToSeeDoctor: ['Nếu ngứa tăng', 'Nếu không khỏi sau 5 ngày'],
              prevention: ['Tránh chất kích ứng', 'Dùng kem chống nắng'],
              diet: ['Ăn thực phẩm giàu vitamin C', 'Tránh đồ cay nóng'],
              lifestyle: ['Giảm stress', 'Ngủ đủ'],
              relatedTests: ['Xét nghiệm da'],
              shortUse: 'Viêm da tiếp xúc, thoa Betamethasone, uống Cetirizine, tránh gãi',
              uses: ['Giảm viêm da', 'Giảm ngứa', 'Phòng tránh nhiễm trùng'],
              howToUse: 'Thoa Betamethasone mỏng lên vết ban 2 lần mỗi ngày (sáng & tối). Uống Cetirizine 1 viên buổi tối. Tránh gãi, rửa bằng nước ấm. Nếu không khỏi sau 5 ngày, gặp bác sĩ da liễu.',
              proInsights: 'Viêm da tiếp xúc là phản ứng miễn dịch cục bộ do tiếp xúc với chất kích ứng. Corticosteroid tích địa phương giúp giảm viêm nhanh.',
              safetyNotes: '⚠️ Chống chỉ định:\n- Phụ nữ mang thai (tránh Betamethasone)\n- Người dị ứng Cetirizine\n- Vết ban có mủ (cần kháng sinh)\n\n⚠️ Hạn chế dùng Betamethasone >2 tuần liên tục (nguy cơ teo da).'
            },
          });
          return;
        }

        const apiKey =
          (typeof apiKeyOverride === 'string' && apiKeyOverride.trim()) ||
          (process.env.GEMINI_API_KEY || '').trim();
        const groqApiKey = (process.env.GROQ_API_KEY || '').trim();

        if (!apiKey && !groqApiKey) {
          sendJson(res, 400, {
            ok: false,
            code: 'MISSING_API_KEY',
            error: 'Chưa có GEMINI_API_KEY hoặc GROQ_API_KEY. Hãy nhập key hoặc dùng Chế độ Demo.',
          });
          return;
        }

        const useFastMode = Boolean(fastMode);
        const model =
          (typeof modelOverride === 'string' && modelOverride.trim()) ||
          (useFastMode ? FAST_MODEL : (process.env.GEMINI_MODEL || DEFAULT_MODEL).trim());
        const isLive = Boolean(liveMode);
        const customHealthPrompt = getHealthPrompt(isLive, useFastMode, customPrompt);

        let result;
        let usedModel;
        let usedMode = 'gemini';

        if (apiKey) {
          try {
            ({ data: result, usedModel } = await callGeminiVision({
              apiKey,
              model,
              imageBase64,
              mimeType: safeMimeType,
              customPrompt: customHealthPrompt,
              fastMode: useFastMode,
              domainMode: 'health',
              liveMode: isLive,
              fetchImpl,
            }));
          } catch (geminiErr) {
            if (!groqApiKey || !shouldFallbackToGroq(geminiErr)) {
              throw geminiErr;
            }
            usedMode = 'groq';
            ({ data: result, usedModel } = await callGroqVision({
              groqApiKey,
              imageBase64,
              mimeType: safeMimeType,
              customPrompt: customHealthPrompt,
              fastMode: useFastMode,
              domainMode: 'health',
              liveMode: isLive,
              fetchImpl,
            }));
          }
        } else {
          usedMode = 'groq';
          ({ data: result, usedModel } = await callGroqVision({
            groqApiKey,
            imageBase64,
            mimeType: safeMimeType,
            customPrompt: customHealthPrompt,
            fastMode: useFastMode,
            domainMode: 'health',
            liveMode: isLive,
            fetchImpl,
          }));
        }

        sendJson(res, 200, {
          ok: true,
          mode: usedMode,
          model: usedModel,
          result,
        });
      } catch (err) {
        sendJson(res, err.statusCode || 500, {
          ok: false,
          error: err.message || 'Lỗi máy chủ khi phân tích sức khỏe.',
        });
      }
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/3d') {
      try {
        const body = await readJsonBody(req);
        const {
          imageBase64,
          mimeType,
          apiKeyOverride,
          modelOverride,
          customPrompt,
          demoMode,
          fastMode,
          liveMode,
        } = body;

        if (!imageBase64 || typeof imageBase64 !== 'string') {
          sendJson(res, 400, { ok: false, error: 'Thiếu dữ liệu ảnh (imageBase64) cho 3D Mode.' });
          return;
        }

        const safeMimeType = ALLOWED_MIME_TYPES.has(mimeType) ? mimeType : 'image/jpeg';

        if (demoMode === true) {
          sendJson(res, 200, {
            ok: true,
            mode: 'demo',
            model: 'demo-simulator',
            result: {
              objectName: '[Demo] Hộp sữa Vinamilk 1L',
              category: 'Hộp đựng',
              box_2d: [100, 100, 400, 350],
              shape3d: 'box',
              edges: 12,
              vertices: 8,
              estimatedDimensions: {
                length: '~7.5cm',
                width: '~6cm',
                height: '~19cm'
              },
              volume: '~855cm³',
              surfaceArea: '~666cm²',
              meshPoints: 120,
              meshFaces: 180,
              confidence3d: 92,
              materials: 'Giấy bóng',
              color: 'Trắng + Xanh lá',
              textureDensity: 'Nhẵn',
              shortUse: 'Hộp hình chữ nhật, 12 cạnh, chứa sữa tươi 1L, kích thước tiêu chuẩn',
              uses: ['Đựng sữa tươi', 'Dễ vận chuyển', 'Có ngàn hàng riêng'],
              safetyNotes: 'Tránh tác động mạnh, nơi nóng, để thoáng khí, bảo quản 2-8°C'
            },
          });
          return;
        }

        const apiKey =
          (typeof apiKeyOverride === 'string' && apiKeyOverride.trim()) ||
          (process.env.GEMINI_API_KEY || '').trim();
        const groqApiKey = (process.env.GROQ_API_KEY || '').trim();

        if (!apiKey && !groqApiKey) {
          sendJson(res, 400, {
            ok: false,
            code: 'MISSING_API_KEY',
            error: 'Chưa có GEMINI_API_KEY hoặc GROQ_API_KEY. Hãy nhập key hoặc dùng Chế độ Demo.',
          });
          return;
        }

        const useFastMode = Boolean(fastMode);
        const model =
          (typeof modelOverride === 'string' && modelOverride.trim()) ||
          (useFastMode ? FAST_MODEL : (process.env.GEMINI_MODEL || DEFAULT_MODEL).trim());
        const isLive = Boolean(liveMode);
        const custom3DPrompt = get3DPrompt(isLive, useFastMode, customPrompt);

        let result;
        let usedModel;
        let usedMode = 'gemini';

        if (apiKey) {
          try {
            ({ data: result, usedModel } = await callGeminiVision({
              apiKey,
              model,
              imageBase64,
              mimeType: safeMimeType,
              customPrompt: custom3DPrompt,
              fastMode: useFastMode,
              domainMode: '3d',
              liveMode: isLive,
              fetchImpl,
            }));
          } catch (geminiErr) {
            if (!groqApiKey || !shouldFallbackToGroq(geminiErr)) {
              throw geminiErr;
            }
            usedMode = 'groq';
            ({ data: result, usedModel } = await callGroqVision({
              groqApiKey,
              imageBase64,
              mimeType: safeMimeType,
              customPrompt: custom3DPrompt,
              fastMode: useFastMode,
              domainMode: '3d',
              liveMode: isLive,
              fetchImpl,
            }));
          }
        } else {
          usedMode = 'groq';
          ({ data: result, usedModel } = await callGroqVision({
            groqApiKey,
            imageBase64,
            mimeType: safeMimeType,
            customPrompt: custom3DPrompt,
            fastMode: useFastMode,
            domainMode: '3d',
            liveMode: isLive,
            fetchImpl,
          }));
        }

        sendJson(res, 200, {
          ok: true,
          mode: usedMode,
          model: usedModel,
          result,
        });
      } catch (err) {
        sendJson(res, err.statusCode || 500, {
          ok: false,
          error: err.message || 'Lỗi máy chủ khi phân tích 3D.',
        });
      }
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/followup') {
      try {
        const body = await readJsonBody(req);
        const {
          imageBase64,
          mimeType,
          itemContext,
          question,
          apiKeyOverride,
          modelOverride,
          demoMode,
          fastMode,
          domainMode,
          voiceMode,
        } = body;

        if (!question || typeof question !== 'string' || !question.trim()) {
          sendJson(res, 400, { ok: false, error: 'Vui lòng nhập câu hỏi cần giải đáp thêm.' });
          return;
        }

        if (demoMode === true) {
          const isVoice = Boolean(voiceMode);
          sendJson(res, 200, {
            ok: true,
            mode: 'demo',
            model: 'demo-simulator',
            answer: isVoice
              ? `Đang ở chế độ Demo. Với câu hỏi ${question.trim()}, khi bật API thật tôi sẽ nhìn thẳng vào ảnh và trả lời tự nhiên bằng giọng nói cho bạn.`
              : `[Demo] Với câu hỏi "${question.trim()}", khi bật API thật AI sẽ đọc lại ảnh vừa chụp và giải đáp chi tiết theo đúng chuyên ngành của đối tượng.`,
          });
          return;
        }

        const apiKeys = resolveGeminiApiKeys(apiKeyOverride);
        const groqApiKey = (process.env.GROQ_API_KEY || '').trim();

        if (apiKeys.length === 0 && !groqApiKey) {
          sendJson(res, 400, {
            ok: false,
            code: 'MISSING_API_KEY',
            error:
              'Chưa có GEMINI_API_KEY hoặc GROQ_API_KEY. Hãy nhập key trong mục Cài đặt, thêm vào file .env, hoặc bật Chế độ Demo để thử nghiệm.',
          });
          return;
        }

        const useFastMode = Boolean(fastMode);
        const safeDomainMode = typeof domainMode === 'string' ? domainMode : 'auto';
        const model =
          (typeof modelOverride === 'string' && modelOverride.trim()) ||
          (safeDomainMode === 'study'
            ? STUDY_MODEL
            : useFastMode
              ? FAST_MODEL
              : (process.env.GEMINI_MODEL || DEFAULT_MODEL).trim());
        const safeMimeType = ALLOWED_MIME_TYPES.has(mimeType) ? mimeType : 'image/jpeg';
        const cleanImageBase64 = typeof imageBase64 === 'string' ? imageBase64 : '';
        const cleanItemContext = typeof itemContext === 'string' ? itemContext : '';
        const isVoice = Boolean(voiceMode);

        let answer;
        let usedModel;
        let usedMode = 'gemini';

        if (apiKeys.length > 0) {
          try {
            ({ data: answer, usedModel } = await callGeminiFollowUp({
              apiKey: apiKeys[0],
              apiKeys,
              model,
              imageBase64: cleanImageBase64,
              mimeType: safeMimeType,
              itemContext: cleanItemContext,
              question: question.trim(),
              domainMode: safeDomainMode,
              voiceMode: isVoice,
              fetchImpl,
            }));
          } catch (geminiErr) {
            if (!groqApiKey || !shouldFallbackToGroq(geminiErr)) {
              throw geminiErr;
            }
            usedMode = 'groq';
            ({ data: answer, usedModel } = await callGroqFollowUp({
              groqApiKey,
              imageBase64: cleanImageBase64,
              mimeType: safeMimeType,
              itemContext: cleanItemContext,
              question: question.trim(),
              domainMode: safeDomainMode,
              voiceMode: isVoice,
              fetchImpl,
            }));
          }
        } else {
          usedMode = 'groq';
          ({ data: answer, usedModel } = await callGroqFollowUp({
            groqApiKey,
            imageBase64: cleanImageBase64,
            mimeType: safeMimeType,
            itemContext: cleanItemContext,
            question: question.trim(),
            domainMode: safeDomainMode,
            voiceMode: isVoice,
            fetchImpl,
          }));
        }

        sendJson(res, 200, {
          ok: true,
          mode: usedMode,
          model: usedModel,
          answer,
        });
      } catch (err) {
        sendJson(res, err.statusCode || 500, {
          ok: false,
          error: err.message || 'Lỗi máy chủ khi hỏi thêm.',
        });
      }
      return;
    }

    if (req.method === 'POST' && urlPath === '/api/stt') {
      try {
        const body = await readJsonBody(req);
        const { audioBase64, mimeType, language, prompt, demoMode } = body || {};

        if (!audioBase64 || typeof audioBase64 !== 'string' || !audioBase64.trim()) {
          sendJson(res, 400, { ok: false, error: 'Thiếu dữ liệu âm thanh audioBase64.' });
          return;
        }

        if (demoMode === true) {
          sendJson(res, 200, {
            ok: true,
            mode: 'demo',
            model: 'demo-stt',
            text: 'Chế độ demo không chuyển âm thanh thật.',
          });
          return;
        }

        const groqApiKey = (process.env.GROQ_API_KEY || '').trim();
        if (!groqApiKey) {
          sendJson(res, 400, {
            ok: false,
            code: 'MISSING_GROQ_KEY',
            error: 'Server chưa cấu hình GROQ_API_KEY để nhận diện giọng nói trên web.',
          });
          return;
        }

        const { text, usedModel } = await callGroqSpeechToText({
          groqApiKey,
          audioBase64,
          mimeType,
          language: typeof language === 'string' && language.trim() ? language.trim() : 'vi',
          prompt: typeof prompt === 'string' ? prompt : '',
          fetchImpl,
        });

        sendJson(res, 200, {
          ok: true,
          mode: 'groq',
          model: usedModel,
          text,
        });
      } catch (err) {
        sendJson(res, err.statusCode || 500, {
          ok: false,
          error: err.message || 'Lỗi máy chủ khi nhận diện giọng nói.',
        });
      }
      return;
    }

    if (req.method === 'GET') {
      serveStaticFile(req.url || '/', res);
      return;
    }

    sendJson(res, 405, { ok: false, error: 'Method Not Allowed' });
  });
}

if (require.main === module) {
  loadDotEnv(path.join(__dirname, '.env'));
  const port = Number(process.env.PORT) || 3000;
  const server = createAppServer();
  server.listen(port, () => {
    console.log(`AI Object Scanner đang chạy tại http://localhost:${port}`);
  });
}

module.exports = {
  createAppServer,
  loadDotEnv,
  parseApiKeyList,
  resolveGeminiApiKeys,
  dispatchSosEmailAlert,
  buildModelCandidates,
  isTransientModelError,
  runWithModelFallback,
  resetModelCooldowns,
  parseAnalysisJsonSafely,
};
