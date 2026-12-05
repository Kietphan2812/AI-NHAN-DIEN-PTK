const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');

const PUBLIC_DIR = path.join(__dirname, 'public');
const MAX_BODY_BYTES = 8 * 1024 * 1024; // 8 MB
const DEFAULT_MODEL = 'gemini-3.1-flash-lite';
const FAST_MODEL = 'gemini-3.1-flash-lite';
const ALLOWED_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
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

function buildAnalysisPrompt(customPrompt, fastMode = false) {
  const extra =
    typeof customPrompt === 'string' && customPrompt.trim()
      ? `\nCâu hỏi thêm: "${customPrompt.trim()}". Trả lời ngắn trong summary hoặc phần mô tả món liên quan.`
      : '';

  const maxItems = fastMode ? 6 : 8;
  return `Hãy phát hiện tất cả các đồ vật riêng biệt nổi bật trong ảnh (tối đa ${maxItems} món, bỏ qua nền tường/trần). Trả lời hoàn toàn bằng tiếng Việt dưới dạng JSON thuần (không bọc markdown):
{
  "summary": "1 câu tóm tắt ngắn gọn các đồ vật nhìn thấy trong ảnh.",
  "followUpTip": "Gợi ý chụp rõ hơn nếu ảnh mờ/tối, ngược lại để chuỗi rỗng.",
  "items": [
    {
      "objectName": "Tên đồ vật tiếng Việt (kèm tên tiếng Anh ngắn nếu phổ biến)",
      "category": "Loại đồ vật (ví dụ: Thiết bị điện tử, Văn phòng phẩm, Đồ gia dụng...)",
      "confidenceScore": 90,
      "box_2d": [ymin, xmin, ymax, xmax],
      "shortUse": "1 câu thật ngắn mô tả dùng để làm gì.",
      "uses": ["Công dụng 1", "Công dụng 2"],
      "howToUse": "1 câu hướng dẫn sử dụng cơ bản.",
      "safetyNotes": "1 câu lưu ý an toàn/bảo quản (hoặc 'Không có lưu ý đặc biệt')."
    }
  ]
}
Quy tắc bắt buộc:
- "box_2d" phải là mảng 4 số nguyên [ymin, xmin, ymax, xmax] chuẩn hóa từ 0 đến 1000 theo đúng vị trí đồ vật trong ảnh (ymin < ymax, xmin < xmax).
- Nếu không thấy đồ vật rõ ràng, trả về items là [] và giải thích trong summary.${extra}`;
}

function normalizeBox2d(rawBox) {
  if (!Array.isArray(rawBox) || rawBox.length !== 4) return null;
  const nums = rawBox.map((n) => Math.max(0, Math.min(1000, Math.round(Number(n)))));
  if (nums.some((n) => Number.isNaN(n))) return null;
  const [ymin, xmin, ymax, xmax] = nums;
  if (ymax <= ymin || xmax <= xmin) return null;
  return [ymin, xmin, ymax, xmax];
}

function confidenceLabelFromScore(score) {
  if (score >= 80) return 'Cao';
  if (score >= 55) return 'Trung bình';
  return 'Thấp';
}

function normalizeAnalysisPayload(parsed) {
  const rawItems = Array.isArray(parsed.items) ? parsed.items : [];
  const items = rawItems
    .filter((item) => item && typeof item === 'object')
    .slice(0, 8)
    .map((item, idx) => {
      const scoreNum = Number(item.confidenceScore);
      const confidenceScore = Number.isFinite(scoreNum)
        ? Math.max(1, Math.min(99, Math.round(scoreNum)))
        : 85;
      const uses = Array.isArray(item.uses) ? item.uses.filter(Boolean) : [];
      return {
        index: idx + 1,
        objectName: item.objectName || `Đồ vật #${idx + 1}`,
        category: item.category || 'Đồ vật',
        confidenceScore,
        confidence: confidenceLabelFromScore(confidenceScore),
        box_2d: normalizeBox2d(item.box_2d),
        shortUse: item.shortUse || uses[0] || '',
        uses,
        howToUse: item.howToUse || '',
        safetyNotes: item.safetyNotes || '',
      };
    });

  const primary = items[0];
  return {
    objectName: primary ? primary.objectName : parsed.objectName || 'Chưa xác định rõ đồ vật',
    category: primary ? primary.category : parsed.category || 'Khác',
    confidence: primary ? primary.confidence : parsed.confidence || 'Trung bình',
    summary: parsed.summary || (primary ? primary.shortUse : ''),
    uses: primary ? primary.uses : Array.isArray(parsed.uses) ? parsed.uses : [],
    howToUse: primary ? primary.howToUse : parsed.howToUse || '',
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

function buildDemoResult(customPrompt) {
  const extraNote = customPrompt
    ? ` (Ghi chú câu hỏi của bạn: "${customPrompt}" — ở chế độ thật, AI sẽ phân tích trực tiếp theo ảnh và câu hỏi này.)`
    : '';
  return normalizeAnalysisPayload({
    summary:
      'Đây là dữ liệu mẫu minh họa nhận diện nhiều đồ vật đánh số cùng lúc khi chưa bật API thật.' +
      extraNote,
    followUpTip: 'Chụp vật thể nơi đủ sáng để AI khoanh vùng và đánh số chính xác hơn.',
    items: [
      {
        objectName: 'Đồ vật mẫu số 1 (Demo)',
        category: 'Mô phỏng AI',
        confidenceScore: 91,
        box_2d: [160, 140, 620, 560],
        shortUse: 'Minh họa khung nhận diện số #1 và công dụng chính.',
        uses: [
          'Kiểm tra vẽ khung màu và đánh số #1, #2 trên camera',
          'Chạm vào khung trên ảnh hoặc thẻ bên dưới để xem chi tiết',
        ],
        howToUse: 'Mở Cài đặt AI để gắn API key thật nếu chưa cấu hình.',
        safetyNotes: 'Không có lưu ý đặc biệt.',
      },
      {
        objectName: 'Đồ vật mẫu số 2 (Demo)',
        category: 'Mô phỏng AI',
        confidenceScore: 84,
        box_2d: [380, 580, 820, 890],
        shortUse: 'Minh họa nhận diện nhiều món trong cùng 1 khung hình.',
        uses: ['Hiển thị song song nhiều đồ vật', 'Phân biệt nhanh bằng số thứ tự và màu khung'],
        howToUse: 'Chạm vào thẻ #2 để chuyển sang xem công dụng của món thứ 2.',
        safetyNotes: 'Không có lưu ý đặc biệt.',
      },
    ],
  });
}

async function callGeminiVision({
  apiKey,
  model,
  imageBase64,
  mimeType,
  customPrompt,
  fastMode = false,
}) {
  const endpoint = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
    model
  )}:generateContent`;

  const response = await fetch(endpoint, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-goog-api-key': apiKey,
    },
    body: JSON.stringify({
      contents: [
        {
          parts: [
            { text: buildAnalysisPrompt(customPrompt, fastMode) },
            {
              inline_data: {
                mime_type: mimeType,
                data: imageBase64,
              },
            },
          ],
        },
      ],
      generationConfig: {
        temperature: fastMode ? 0.1 : 0.2,
        maxOutputTokens: fastMode ? 750 : 1300,
        responseMimeType: 'application/json',
      },
    }),
  });

  const payload = await response.json().catch(() => null);
  if (!response.ok) {
    const apiMessage = payload?.error?.message || `Gemini API trả về lỗi HTTP ${response.status}`;
    const err = new Error(apiMessage);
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
    });
  }

  try {
    const parsed = JSON.parse(stripMarkdownFences(rawText));
    return normalizeAnalysisPayload(parsed);
  } catch {
    return {
      objectName: 'Kết quả phân tích',
      category: 'Tổng quát',
      confidence: 'Trung bình',
      summary: rawText,
      uses: [],
      howToUse: '',
      safetyNotes: '',
      followUpTip: '',
      items: [],
    };
  }
}

function serveStaticFile(reqPath, res) {
  const pathOnly = (reqPath || '/').split('?')[0] || '/';
  const cleanPath = pathOnly === '/' ? '/index.html' : pathOnly;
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

function createAppServer() {
  return http.createServer(async (req, res) => {
    const urlPath = (req.url || '/').split('?')[0];

    if (req.method === 'GET' && urlPath === '/api/health') {
      sendJson(res, 200, {
        ok: true,
        hasServerApiKey: Boolean(process.env.GEMINI_API_KEY),
        model: process.env.GEMINI_MODEL || DEFAULT_MODEL,
      });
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
        } = body;

        if (!imageBase64 || typeof imageBase64 !== 'string') {
          sendJson(res, 400, { ok: false, error: 'Thiếu dữ liệu ảnh (imageBase64).' });
          return;
        }

        const safeMimeType = ALLOWED_MIME_TYPES.has(mimeType) ? mimeType : 'image/jpeg';

        if (demoMode === true) {
          sendJson(res, 200, {
            ok: true,
            mode: 'demo',
            model: 'demo-simulator',
            result: buildDemoResult(customPrompt),
          });
          return;
        }

        const apiKey =
          (typeof apiKeyOverride === 'string' && apiKeyOverride.trim()) ||
          (process.env.GEMINI_API_KEY || '').trim();

        if (!apiKey) {
          sendJson(res, 400, {
            ok: false,
            code: 'MISSING_API_KEY',
            error:
              'Chưa có GEMINI_API_KEY. Hãy nhập key trong mục Cài đặt, thêm vào file .env, hoặc bật Chế độ Demo để thử nghiệm.',
          });
          return;
        }

        const useFastMode = Boolean(fastMode);
        const model =
          (typeof modelOverride === 'string' && modelOverride.trim()) ||
          (useFastMode ? FAST_MODEL : (process.env.GEMINI_MODEL || DEFAULT_MODEL).trim());

        const result = await callGeminiVision({
          apiKey,
          model,
          imageBase64,
          mimeType: safeMimeType,
          customPrompt,
          fastMode: useFastMode,
        });

        sendJson(res, 200, {
          ok: true,
          mode: 'gemini',
          model,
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

module.exports = { createAppServer, loadDotEnv };
