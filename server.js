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
      ? `\nCâu hỏi thêm: "${customPrompt.trim()}". Trả lời ngắn trong summary hoặc howToUse.`
      : '';

  if (fastMode) {
    return `Nhận diện nhanh đồ vật chính ở giữa ảnh, trả lời thật ngắn gọn bằng tiếng Việt dưới dạng JSON thuần:
{
  "objectName": "Tên đồ vật tiếng Việt (kèm tên tiếng Anh ngắn)",
  "category": "Loại đồ vật",
  "confidence": "Cao | Trung bình | Thấp",
  "summary": "1 câu mô tả thật ngắn.",
  "uses": ["Công dụng 1", "Công dụng 2"],
  "howToUse": "1 câu hướng dẫn dùng nhanh.",
  "safetyNotes": "1 câu lưu ý ngắn (hoặc 'Không có lưu ý đặc biệt').",
  "followUpTip": ""
}${extra}`;
  }

  return `Bạn là chuyên gia nhận diện đồ vật qua hình ảnh. Hãy quan sát thật kỹ đồ vật chính trong ảnh và trả lời hoàn toàn bằng tiếng Việt dưới dạng JSON thuần hợp lệ (không bọc markdown) với đúng cấu trúc sau:
{
  "objectName": "Tên đồ vật bằng tiếng Việt (kèm tên tiếng Anh trong ngoặc nếu phổ biến)",
  "category": "Phân loại ngắn gọn (ví dụ: Đồ gia dụng, Thiết bị điện tử, Dụng cụ cầm tay, Văn phòng phẩm...)",
  "confidence": "Cao | Trung bình | Thấp",
  "summary": "Mô tả ngắn gọn 1-2 câu về vật thể nhìn thấy trong ảnh.",
  "uses": ["Công dụng 1", "Công dụng 2", "Công dụng 3"],
  "howToUse": "Hướng dẫn cách dùng cơ bản ngắn gọn, dễ hiểu.",
  "safetyNotes": "Lưu ý an toàn hoặc bảo quản (nếu không có rủi ro đặc biệt, ghi ngắn gọn cách bảo quản).",
  "followUpTip": "Gợi ý chụp góc khác/đủ sáng hơn nếu ảnh chưa rõ, hoặc để chuỗi rỗng nếu đã rất rõ."
}
Nếu ảnh không rõ đồ vật nào hoặc quá mờ/tối, vẫn trả về JSON theo cấu trúc trên với confidence là "Thấp" và giải thích rõ trong summary.${extra}`;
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
  return {
    objectName: 'Kết quả mô phỏng (Chế độ Demo)',
    category: 'Mô phỏng luồng quét AI',
    confidence: 'Trung bình',
    summary:
      'Đây là dữ liệu mẫu giúp bạn kiểm tra giao diện camera, chụp ảnh và hiển thị kết quả mà chưa cần API key.' +
      extraNote,
    uses: [
      'Kiểm tra quyền mở camera và chuyển đổi camera trước/sau',
      'Kiểm tra tính năng nén ảnh trước khi gửi về backend',
      'Xem trước bố cục hiển thị tên, công dụng và hướng dẫn sử dụng',
    ],
    howToUse:
      'Để AI nhận diện đồ vật thật từ ảnh của bạn, hãy mở mục Cài đặt và nhập Gemini API Key (hoặc cấu hình GEMINI_API_KEY trong file .env) rồi tắt Chế độ Demo.',
    safetyNotes: 'Không nên lưu API key trực tiếp trong mã nguồn frontend khi đưa web lên mạng công cộng.',
    followUpTip: 'Chụp vật thể ở nơi đủ sáng và đặt đồ vật vào giữa khung hình để đạt độ chính xác cao nhất.',
  };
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
        maxOutputTokens: fastMode ? 320 : 700,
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
    return {
      objectName: parsed.objectName || 'Chưa xác định rõ tên đồ vật',
      category: parsed.category || 'Khác',
      confidence: parsed.confidence || 'Trung bình',
      summary: parsed.summary || '',
      uses: Array.isArray(parsed.uses) ? parsed.uses : [],
      howToUse: parsed.howToUse || '',
      safetyNotes: parsed.safetyNotes || '',
      followUpTip: parsed.followUpTip || '',
    };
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
