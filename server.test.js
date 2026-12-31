const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const {
  createAppServer,
  parseApiKeyList,
  resolveGeminiApiKeys,
  runWithModelFallback,
  resetModelCooldowns,
  parseAnalysisJsonSafely,
} = require('./server');

async function withServer(run, serverOptions) {
  const server = createAppServer(serverOptions);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = server.address();
  const baseUrl = `http://127.0.0.1:${address.port}`;
  try {
    await run(baseUrl, address.port);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

test('GET /api/health returns service status and default model', async () => {
  await withServer(async (baseUrl) => {
    const res = await fetch(`${baseUrl}/api/health`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.ok, true);
    assert.equal(typeof body.hasServerApiKey, 'boolean');
    assert.ok(body.model);
  });
});

test('GET /api/app-version returns latest mobile release metadata', async () => {
  await withServer(async (baseUrl) => {
    const res = await fetch(`${baseUrl}/api/app-version`);
    assert.equal(res.status, 200);
    const body = await res.json();
    const expectedVersion = JSON.parse(
      fs.readFileSync(path.join(__dirname, 'app-version.json'), 'utf8'),
    );
    assert.equal(body.ok, true);
    assert.equal(typeof body.versionCode, 'number');
    assert.ok(body.versionCode >= 13);
    assert.equal(body.versionCode, expectedVersion.versionCode);
    assert.equal(body.versionName, expectedVersion.versionName);
    assert.match(body.apkUrl, /^https?:\/\//);

    const dlRes = await fetch(`${baseUrl}/download-apk`, { redirect: 'manual' });
    assert.equal(dlRes.status, 302);
    assert.equal(dlRes.headers.get('location'), body.apkUrl);
  });
});

test('GET / serves index.html and static assets including root with query params', async () => {
  await withServer(async (baseUrl) => {
    const htmlRes = await fetch(`${baseUrl}/`);
    assert.equal(htmlRes.status, 200);
    const html = await htmlRes.text();
    assert.match(html, /AI Omni Scanner/);

    const queryRes = await fetch(`${baseUrl}/?fbclid=test123`);
    assert.equal(queryRes.status, 200);
    assert.match(await queryRes.text(), /AI Omni Scanner/);

    const jsRes = await fetch(`${baseUrl}/app.js`);
    assert.equal(jsRes.status, 200);
  });
});

test('GET path traversal outside public directory is blocked', async () => {
  await withServer(async (_baseUrl, port) => {
    const statusCode = await new Promise((resolve, reject) => {
      const req = http.get({ host: '127.0.0.1', port, path: '/../server.js' }, (res) => {
        res.resume();
        resolve(res.statusCode);
      });
      req.on('error', reject);
    });
    assert.equal(statusCode, 403);
  });
});

test('POST /api/analyze validates missing imageBase64 and missing API key', async () => {
  const prevKey = process.env.GEMINI_API_KEY;
  const prevGroqKey = process.env.GROQ_API_KEY;
  delete process.env.GEMINI_API_KEY;
  delete process.env.GROQ_API_KEY;

  try {
    await withServer(async (baseUrl) => {
      const missingImg = await fetch(`${baseUrl}/api/analyze`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({}),
      });
      assert.equal(missingImg.status, 400);

      const missingKey = await fetch(`${baseUrl}/api/analyze`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ imageBase64: 'AAAA', mimeType: 'image/jpeg' }),
      });
      assert.equal(missingKey.status, 400);
      const keyBody = await missingKey.json();
      assert.equal(keyBody.code, 'MISSING_API_KEY');
    });
  } finally {
    if (prevKey !== undefined) {
      process.env.GEMINI_API_KEY = prevKey;
    }
    if (prevGroqKey !== undefined) {
      process.env.GROQ_API_KEY = prevGroqKey;
    }
  }
});

test('POST /api/analyze supports demoMode simulation', async () => {
  await withServer(async (baseUrl) => {
    const res = await fetch(`${baseUrl}/api/analyze`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        imageBase64: 'AAAA',
        mimeType: 'image/jpeg',
        customPrompt: 'Nút này dùng làm gì?',
        demoMode: true,
        fastMode: true,
      }),
    });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.ok, true);
    assert.equal(body.mode, 'demo');
    assert.ok(body.result.objectName);
    assert.ok(Array.isArray(body.result.uses));
    assert.ok(body.result.uses.length > 0);
    assert.ok(Array.isArray(body.result.items));
    assert.equal(body.result.items.length, 2);
    assert.equal(body.result.items[0].index, 1);
    assert.equal(body.result.items[1].index, 2);
    assert.equal(body.result.items[0].box_2d.length, 4);
    assert.ok(body.result.detectedDomain);
    assert.ok(body.result.proInsights);
  });
});

test('POST /api/followup validates question and supports demoMode', async () => {
  await withServer(async (baseUrl) => {
    const emptyRes = await fetch(`${baseUrl}/api/followup`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ question: '   ' }),
    });
    assert.equal(emptyRes.status, 400);

    const demoRes = await fetch(`${baseUrl}/api/followup`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        question: 'Giải chi tiết giúp tôi',
        itemContext: 'Bài tập toán',
        demoMode: true,
      }),
    });
    assert.equal(demoRes.status, 200);
    const demoBody = await demoRes.json();
    assert.equal(demoBody.ok, true);
    assert.equal(demoBody.mode, 'demo');
    assert.match(demoBody.answer, /Giải chi tiết giúp tôi/);

    const voiceRes = await fetch(`${baseUrl}/api/followup`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        question: 'Trong ảnh số 1 là cái gì?',
        itemContext: '#1 Bàn phím',
        demoMode: true,
        voiceMode: true,
      }),
    });
    assert.equal(voiceRes.status, 200);
    const voiceBody = await voiceRes.json();
    assert.equal(voiceBody.ok, true);
    assert.match(voiceBody.answer, /Trong ảnh số 1 là cái gì\?/);
  });
});

test('runWithModelFallback switches model on transient high-demand errors', async () => {
  resetModelCooldowns();
  const tried = [];
  const { data, usedModel } = await runWithModelFallback({
    primaryModel: 'gemini-3.1-flash-lite',
    run: async (model) => {
      tried.push(model);
      if (model === 'gemini-3.1-flash-lite') {
        const err = new Error(
          'This model is currently experiencing high demand. Spikes in demand are usually temporary. Please try again later.'
        );
        err.upstreamStatus = 503;
        throw err;
      }
      return { ok: true };
    },
  });

  assert.deepEqual(data, { ok: true });
  assert.equal(tried.length, 2);
  assert.equal(tried[0], 'gemini-3.1-flash-lite');
  assert.equal(usedModel, tried[1]);
});

test('runWithModelFallback does not retry on 401 auth failure', async () => {
  resetModelCooldowns();
  const tried = [];
  await assert.rejects(
    () =>
      runWithModelFallback({
        primaryModel: 'gemini-3.1-flash-lite',
        run: async (model) => {
          tried.push(model);
          const err = new Error('API key not valid');
          err.upstreamStatus = 401;
          err.statusCode = 401;
          throw err;
        },
      }),
    /API key not valid/
  );
  assert.deepEqual(tried, ['gemini-3.1-flash-lite']);
});

test('runWithModelFallback cools down 429 quota-exhausted models and skips them on next calls', async () => {
  const cooldownMap = new Map();
  let fakeNow = 1_000_000;
  const firstTried = [];

  const first = await runWithModelFallback({
    primaryModel: 'gemini-3.1-flash-lite',
    cooldownMap,
    nowFn: () => fakeNow,
    run: async (model) => {
      firstTried.push(model);
      if (model === 'gemini-3.1-flash-lite') {
        const err = new Error('Quota exceeded');
        err.upstreamStatus = 429;
        throw err;
      }
      return { hit: model };
    },
  });

  assert.deepEqual(firstTried, ['gemini-3.1-flash-lite', 'gemini-3.5-flash-lite']);
  assert.equal(first.usedModel, 'gemini-3.5-flash-lite');

  // 10 seconds later: 3.1-flash-lite is skipped immediately
  fakeNow += 10_000;
  const secondTried = [];
  const second = await runWithModelFallback({
    primaryModel: 'gemini-3.1-flash-lite',
    cooldownMap,
    nowFn: () => fakeNow,
    run: async (model) => {
      secondTried.push(model);
      return { hit: model };
    },
  });

  assert.deepEqual(secondTried, ['gemini-3.5-flash-lite']);
  assert.equal(second.usedModel, 'gemini-3.5-flash-lite');

  // After 11 minutes (> 10 min quota cooldown): primary model is tried again
  fakeNow += 11 * 60 * 1000;
  const thirdTried = [];
  const third = await runWithModelFallback({
    primaryModel: 'gemini-3.1-flash-lite',
    cooldownMap,
    nowFn: () => fakeNow,
    run: async (model) => {
      thirdTried.push(model);
      return { hit: model };
    },
  });

  assert.deepEqual(thirdTried, ['gemini-3.1-flash-lite']);
  assert.equal(third.usedModel, 'gemini-3.1-flash-lite');
});

test('parseAnalysisJsonSafely salvages truncated JSON without exposing raw braces', () => {
  const truncated =
    '{"detectedDomain":"Kỹ thuật","summary":"Bàn làm việc có chuột máy tính.","items":[{"objectName":"Chuột","category":"Điện tử","confidenceScore":92,"box_2d":[10,20,30,40],"shortUse":"Điều khiển con trỏ","uses":["Di chuyển"]},{"objectName":"Bàn phím","shortUse":"Bị cắt giữa ch';
  const recovered = parseAnalysisJsonSafely(truncated);
  assert.equal(recovered.detectedDomain, 'Kỹ thuật');
  assert.equal(recovered.items.length, 1);
  assert.equal(recovered.items[0].objectName, 'Chuột');

  const withPoly = parseAnalysisJsonSafely(
    '{"detectedDomain":"Đời sống","summary":"Cốc nước","items":[{"objectName":"Cốc","category":"Gia dụng","confidenceScore":94,"polygon":[[100,200],[100,400],[350,420],[350,180]],"shortUse":"Đựng nước"}]}'
  );
  assert.equal(withPoly.items[0].polygon.length, 4);
  assert.deepEqual(withPoly.items[0].box_2d, [100, 180, 350, 420]);

  const wrappedArray = parseAnalysisJsonSafely(
    '[{"detectedDomain":"Điện tử","items":[{"objectName":"Laptop","confidenceScore":95,"box_2d":[10,20,300,400],"shortUse":"Làm việc"}]}]'
  );
  assert.equal(wrappedArray.items.length, 1);
  assert.equal(wrappedArray.items[0].objectName, 'Laptop');

  const completelyBroken = '{"detectedDomain":"Đời sống","sum';
  const safeFallback = parseAnalysisJsonSafely(completelyBroken);
  assert.equal(safeFallback.summary.startsWith('{'), false);

  const studyPayload = parseAnalysisJsonSafely(
    JSON.stringify({
      detectedDomain: 'Học tập — Toán & Hóa',
      summary: 'Đã chấm 3 câu.',
      items: [
        {
          objectName: 'Câu 1: x = 2',
          category: 'Toán học',
          confidenceScore: 96,
          box_2d: [100, 100, 200, 500],
          questionLabel: 'Câu 1',
          studentAnswer: 'x = 2',
          correctAnswer: 'x = 2',
          gradeStatus: 'correct',
          shortUse: 'Chính xác.',
        },
        {
          objectName: 'Câu 2: Cân bằng Fe + HCl',
          category: 'Hóa học',
          confidenceScore: 94,
          box_2d: [250, 100, 380, 600],
          questionLabel: 'Câu 2',
          studentAnswer: 'Fe + HCl -> FeCl + H2',
          correctAnswer: 'Fe + 2HCl -> FeCl2 + H2',
          gradeStatus: 'wrong',
          shortUse: 'Sai hệ số và hóa trị sắt.',
        },
        {
          objectName: 'Câu 3',
          category: 'Toán',
          confidenceScore: 90,
          box_2d: [420, 100, 550, 700],
          gradeStatus: 'INVALID_VAL',
          shortUse: 'Test fallback status',
        },
      ],
    })
  );
  assert.equal(studyPayload.items[0].gradeStatus, 'correct');
  assert.equal(studyPayload.items[0].questionLabel, 'Câu 1');
  assert.equal(studyPayload.items[1].gradeStatus, 'wrong');
  assert.equal(studyPayload.items[1].correctAnswer, 'Fe + 2HCl -> FeCl2 + H2');
  assert.equal(studyPayload.items[2].gradeStatus, 'none');

  const manyItems = Array.from({ length: 15 }, (_, idx) => ({
    objectName: `Vật thể ${idx + 1}`,
    category: 'Gia dụng',
    confidenceScore: 90,
    box_2d: [10 + idx * 5, 20, 80 + idx * 5, 120],
    shortUse: 'Mô tả ngắn',
  }));
  const roomPayload = parseAnalysisJsonSafely(
    JSON.stringify({
      detectedDomain: 'Đời sống',
      summary: 'Đầy đủ 15 đồ vật.',
      items: manyItems,
    })
  );
  assert.equal(roomPayload.items.length, 15);
  assert.equal(roomPayload.items[14].index, 15);
});

test('POST /api/analyze supports domainMode=study in demoMode with graded items', async () => {
  await withServer(async (baseUrl) => {
    const res = await fetch(`${baseUrl}/api/analyze`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        imageBase64: 'AAAA',
        mimeType: 'image/jpeg',
        domainMode: 'study',
        demoMode: true,
      }),
    });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.ok, true);
    assert.equal(body.result.items.length, 2);
    assert.equal(body.result.items[0].gradeStatus, 'correct');
    assert.equal(body.result.items[1].gradeStatus, 'wrong');
    assert.ok(body.result.items[1].correctAnswer);
  });
});

test('POST /api/analyze and /api/followup fall back automatically to Groq when Gemini is overloaded', async () => {
  resetModelCooldowns();
  const prevGemini = process.env.GEMINI_API_KEY;
  const prevGroq = process.env.GROQ_API_KEY;
  process.env.GEMINI_API_KEY = 'fake-gemini-key';
  process.env.GROQ_API_KEY = 'fake-groq-key';

  let sawGroqCall = 0;
  const mockFetch = async (url) => {
    const target = String(url);
    if (target.includes('generativelanguage.googleapis.com')) {
      return new Response(JSON.stringify({ error: { message: 'Model overloaded' } }), {
        status: 503,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    if (target.includes('api.groq.com')) {
      sawGroqCall += 1;
      const content =
        sawGroqCall === 1
          ? JSON.stringify({
              detectedDomain: 'Đồ vật',
              summary: 'Quạt bàn đang chạy.',
              items: [
                {
                  objectName: 'Quạt bàn',
                  category: 'Gia dụng',
                  confidenceScore: 95,
                  box_2d: [100, 150, 700, 800],
                  shortUse: 'Làm mát không khí.',
                  uses: ['Thổi gió mát'],
                },
              ],
            })
          : 'Cái số 1 là quạt bàn dùng để làm mát không khí bạn nhé.';
      return new Response(
        JSON.stringify({ choices: [{ message: { content } }] }),
        { status: 200, headers: { 'Content-Type': 'application/json' } }
      );
    }
    throw new Error(`Unexpected URL in mockFetch: ${target}`);
  };

  try {
    await withServer(
      async (baseUrl) => {
        const analyzeRes = await fetch(`${baseUrl}/api/analyze`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ imageBase64: 'AAAA', mimeType: 'image/jpeg', liveMode: true }),
        });
        assert.equal(analyzeRes.status, 200);
        const analyzeBody = await analyzeRes.json();
        assert.equal(analyzeBody.ok, true);
        assert.equal(analyzeBody.mode, 'groq');
        assert.equal(analyzeBody.result.items[0].objectName, 'Quạt bàn');

        const followRes = await fetch(`${baseUrl}/api/followup`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            imageBase64: 'AAAA',
            question: 'Số 1 là cái gì?',
            itemContext: '#1 Quạt bàn',
            voiceMode: true,
          }),
        });
        assert.equal(followRes.status, 200);
        const followBody = await followRes.json();
        assert.equal(followBody.ok, true);
        assert.equal(followBody.mode, 'groq');
        assert.match(followBody.answer, /quạt bàn/);
      },
      { fetchImpl: mockFetch }
    );
    assert.equal(sawGroqCall, 2);
  } finally {
    if (prevGemini !== undefined) process.env.GEMINI_API_KEY = prevGemini;
    else delete process.env.GEMINI_API_KEY;
    if (prevGroq !== undefined) process.env.GROQ_API_KEY = prevGroq;
    else delete process.env.GROQ_API_KEY;
    resetModelCooldowns();
  }
});

test('POST /api/stt transcribes audio via Groq Whisper and validates inputs', async () => {
  const prevGroq = process.env.GROQ_API_KEY;
  process.env.GROQ_API_KEY = 'fake-groq-stt-key';

  let receivedUrl = '';
  let receivedMethod = '';
  const mockFetch = async (url, init) => {
    receivedUrl = String(url);
    receivedMethod = init?.method || '';
    return new Response(JSON.stringify({ text: '  Quét Live ngay cho tôi  ' }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
  };

  try {
    await withServer(
      async (baseUrl) => {
        const badRes = await fetch(`${baseUrl}/api/stt`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ mimeType: 'audio/mp4' }),
        });
        assert.equal(badRes.status, 400);

        const sttRes = await fetch(`${baseUrl}/api/stt`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            audioBase64: Buffer.from('fake-audio-bytes').toString('base64'),
            mimeType: 'audio/mp4',
            language: 'vi',
          }),
        });
        assert.equal(sttRes.status, 200);
        const sttBody = await sttRes.json();
        assert.equal(sttBody.ok, true);
        assert.equal(sttBody.mode, 'groq');
        assert.equal(sttBody.model, 'whisper-large-v3-turbo');
        assert.equal(sttBody.text, 'Quét Live ngay cho tôi');
        assert.equal(receivedMethod, 'POST');
        assert.match(receivedUrl, /api\.groq\.com\/openai\/v1\/audio\/transcriptions/);
      },
      { fetchImpl: mockFetch }
    );
  } finally {
    if (prevGroq !== undefined) process.env.GROQ_API_KEY = prevGroq;
    else delete process.env.GROQ_API_KEY;
  }
});

test('PWA manifest, service worker, and iOS/Android icons are served with proper MIME types', async () => {
  await withServer(async (baseUrl) => {
    const manifestRes = await fetch(`${baseUrl}/manifest.webmanifest`);
    assert.equal(manifestRes.status, 200);
    assert.match(manifestRes.headers.get('content-type') || '', /application\/manifest\+json/);
    const manifest = await manifestRes.json();
    assert.equal(manifest.display, 'standalone');
    assert.ok(Array.isArray(manifest.icons) && manifest.icons.length >= 3);

    const swRes = await fetch(`${baseUrl}/sw.js`);
    assert.equal(swRes.status, 200);
    assert.match(swRes.headers.get('content-type') || '', /javascript/);

    for (const iconPath of ['/icon-192.png', '/icon-512.png', '/apple-touch-icon.png']) {
      const iconRes = await fetch(`${baseUrl}${iconPath}`);
      assert.equal(iconRes.status, 200, `Expected 200 for ${iconPath}`);
      assert.equal(iconRes.headers.get('content-type'), 'image/png');
      const buf = Buffer.from(await iconRes.arrayBuffer());
      assert.ok(buf.length > 200, `Icon ${iconPath} should not be empty`);
    }
  });
});

test('StudyVisual evaluates math expressions safely and renders SVG graphs, charts, geometry, and probability trees', () => {
  const StudyVisual = require('./public/study-visual.js');

  assert.equal(StudyVisual.evalMathExpr('2x^2 - 5x + 6', 3), 9);
  assert.ok(Math.abs(StudyVisual.evalMathExpr('y = sin(pi/2) + sqrt(9)', 0) - 4) < 1e-9);
  assert.ok(Number.isNaN(StudyVisual.evalMathExpr('alert(1)', 0)));

  const funcSvg = StudyVisual.renderStudyVisualSvg({
    type: 'function_plot',
    title: 'Parabol',
    xRange: [-2, 6],
    yRange: [-2, 6],
    functions: [{ expr: 'x^2 - 4*x + 3', label: 'y = x^2 - 4x + 3' }],
    points: [{ x: 2, y: -1, label: 'I(2,-1)' }],
    shadedArea: { funcIndex: 0, fromX: 1, toX: 3 },
  });
  assert.match(funcSvg, /<svg/);
  assert.match(funcSvg, /<path d="M/);
  assert.match(funcSvg, /I\(2,-1\)/);

  const normalSvg = StudyVisual.renderStudyVisualSvg({
    type: 'statistics_chart',
    chartType: 'normal',
    title: 'Phan bo chuan',
    mean: 10,
    stdDev: 2,
    highlightFrom: 8,
    highlightTo: 12,
  });
  assert.match(normalSvg, /<polyline/);

  const geomSvg = StudyVisual.renderStudyVisualSvg({
    type: 'geometry',
    title: 'Tam giac vuong',
    xRange: [-1, 5],
    yRange: [-1, 5],
    polygons: [{ points: [[0, 0], [4, 0], [0, 3]] }],
    segments: [{ from: [0, 0], to: [1.44, 1.92], dashed: true, label: 'h' }],
    rightAngles: [{ vertex: [0, 0], armA: [4, 0], armB: [0, 3] }],
    points: [{ x: 0, y: 0, label: 'A' }],
  });
  assert.match(geomSvg, /<polygon/);
  assert.match(geomSvg, /stroke-dasharray="5 4"/);

  const treeSvg = StudyVisual.renderStudyVisualSvg({
    type: 'probability_tree',
    title: 'Cay xac suat',
    rootLabel: 'Ω',
    branches: [
      { label: 'A', prob: '0.6', children: [{ label: 'B', prob: '0.5', outcome: '0.30' }] },
      { label: 'Ā', prob: '0.4', outcome: '0.40' },
    ],
  });
  assert.match(treeSvg, /0\.30/);
});

test('POST /api/analyze study demoMode returns studyVisual, formulas, and solutionSteps', async () => {
  await withServer(async (baseUrl) => {
    const res = await fetch(`${baseUrl}/api/analyze`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        imageBase64: 'AAAA',
        mimeType: 'image/jpeg',
        domainMode: 'study',
        demoMode: true,
      }),
    });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.ok, true);
    const q2 = body.result.items[1];
    assert.ok(Array.isArray(q2.formulas) && q2.formulas.length >= 2);
    assert.ok(Array.isArray(q2.solutionSteps) && q2.solutionSteps.length >= 2);
    assert.equal(q2.studyVisual.type, 'function_plot');
    assert.equal(q2.studyVisual.functions[0].expr, 'x^2 - 5*x + 6');

    const natureRes = await fetch(`${baseUrl}/api/analyze`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        imageBase64: 'AAAA',
        mimeType: 'image/jpeg',
        domainMode: 'nature',
        demoMode: true,
      }),
    });
    assert.equal(natureRes.status, 200);
    const natureBody = await natureRes.json();
    assert.equal(natureBody.result.items[0].edibilityStatus, 'deadly');
    assert.equal(natureBody.result.items[0].toxicityPercent, 95);
    assert.equal(natureBody.result.items[1].edibilityStatus, 'safe');
    assert.ok(natureBody.result.items[1].suggestedDishes.length >= 2);
  });
});

test('POST /api/analyze supports domainMode=nature in live Gemini and Groq paths without reference errors', async () => {
  resetModelCooldowns();
  const prevGemini = process.env.GEMINI_API_KEY;
  const prevGroq = process.env.GROQ_API_KEY;
  process.env.GEMINI_API_KEY = 'fake-gemini-key';
  process.env.GROQ_API_KEY = 'fake-groq-key';

  const mockFetch = async () =>
    new Response(
      JSON.stringify({
        candidates: [
          {
            content: {
              parts: [
                {
                  text: JSON.stringify({
                    detectedDomain: 'Thực vật & Thực phẩm',
                    summary: 'Quả cam thảo dây có độc tố cực mạnh.',
                    items: [
                      {
                        objectName: 'Hạt cam thảo dây (Abrus precatorius)',
                        category: 'Thực vật độc',
                        confidenceScore: 97,
                        box_2d: [100, 100, 850, 900],
                        edibilityStatus: 'deadly',
                        toxicityPercent: 98,
                        toxinName: 'Abrin',
                        medicinal: false,
                        treatsDiseases: [],
                        partsUsed: 'Hạt (cực độc)',
                        activeCompounds: 'Abrin',
                        suggestedDishes: [],
                        shortUse: 'Độc tố chết người Abrin, tuyệt đối không ăn.',
                        uses: ['Không được nhai hoặc nuốt hạt'],
                      },
                    ],
                  }),
                },
              ],
            },
          },
        ],
      }),
      { status: 200, headers: { 'Content-Type': 'application/json' } }
    );

  try {
    await withServer(
      async (baseUrl) => {
        const res = await fetch(`${baseUrl}/api/analyze`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            imageBase64: 'AAAA',
            mimeType: 'image/jpeg',
            domainMode: 'nature',
            demoMode: false,
          }),
        });
        assert.equal(res.status, 200);
        const body = await res.json();
        assert.equal(body.ok, true);
        assert.equal(body.result.items[0].edibilityStatus, 'deadly');
        assert.equal(body.result.items[0].toxicityPercent, 98);
        assert.equal(body.result.items[0].medicinal, false);
        assert.equal(body.result.items[0].partsUsed, 'Hạt (cực độc)');

        const studyDemoRes = await fetch(`${baseUrl}/api/analyze`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            imageBase64: 'AAAA',
            mimeType: 'image/jpeg',
            domainMode: 'study',
            demoMode: true,
          }),
        });
        assert.equal(studyDemoRes.status, 200);
        const studyDemo = await studyDemoRes.json();
        assert.match(studyDemo.result.items[1].wrongReason, /bỏ sót nghiệm x = 3/i);
      },
      { fetchImpl: mockFetch }
    );
  } finally {
    if (prevGemini !== undefined) process.env.GEMINI_API_KEY = prevGemini;
    else delete process.env.GEMINI_API_KEY;
    if (prevGroq !== undefined) process.env.GROQ_API_KEY = prevGroq;
    else delete process.env.GROQ_API_KEY;
    resetModelCooldowns();
  }
});

test('Multi-key Gemini pool rotates keys, fails over on 429, and recovers from 400 search tool rejection', async () => {
  resetModelCooldowns();
  const prevKey1 = process.env.GEMINI_API_KEY;
  const prevKey2 = process.env.GEMINI_API_KEY_2;
  process.env.GEMINI_API_KEY = 'key-one-alpha';
  process.env.GEMINI_API_KEY_2 = 'key-two-beta';

  try {
    assert.deepEqual(parseApiKeyList('k1, k2\nk3; k1'), ['k1', 'k2', 'k3']);
    assert.deepEqual(resolveGeminiApiKeys(''), ['key-one-alpha', 'key-two-beta']);
    assert.deepEqual(resolveGeminiApiKeys('override-a, override-b'), ['override-a', 'override-b']);

    const seenCalls = [];
    const mockFetch = async (_url, init) => {
      const headers = init?.headers || {};
      const usedKey = headers['x-goog-api-key'];
      const payloadBody = JSON.parse(init?.body || '{}');
      const hasSearchTool = Array.isArray(payloadBody.tools) && payloadBody.tools.length > 0;
      seenCalls.push({ usedKey, hasSearchTool });

      // Simulate key-one-alpha hitting 429 quota limit, and model rejecting googleSearchRetrieval with 400
      if (usedKey === 'key-one-alpha') {
        return new Response(JSON.stringify({ error: { message: 'Resource exhausted (429)' } }), {
          status: 429,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      if (hasSearchTool) {
        return new Response(
          JSON.stringify({ error: { message: 'googleSearchRetrieval is not supported with JSON output' } }),
          { status: 400, headers: { 'Content-Type': 'application/json' } }
        );
      }

      return new Response(
        JSON.stringify({
          candidates: [
            {
              content: {
                parts: [
                  {
                    text: JSON.stringify({
                      detectedDomain: 'Đồ vật',
                      summary: 'Ảnh sắc nét được xử lý qua key thứ 2.',
                      items: [
                        {
                          objectName: 'Sách bài tập',
                          category: 'Giáo dục',
                          confidenceScore: 96,
                          box_2d: [100, 100, 800, 900],
                          shortUse: 'Sách học tập rõ nét',
                          uses: ['Học tập'],
                        },
                      ],
                    }),
                  },
                ],
              },
            },
          ],
        }),
        { status: 200, headers: { 'Content-Type': 'application/json' } }
      );
    };

    await withServer(
      async (baseUrl) => {
        const healthRes = await fetch(`${baseUrl}/api/health`);
        const health = await healthRes.json();
        assert.equal(health.geminiKeyCount, 2);

        const res = await fetch(`${baseUrl}/api/analyze`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            imageBase64: 'AAAA',
            mimeType: 'image/jpeg',
            domainMode: 'objects',
            liveMode: false,
          }),
        });
        assert.equal(res.status, 200);
        const body = await res.json();
        assert.equal(body.ok, true);
        assert.equal(body.mode, 'gemini');
        assert.equal(body.result.items[0].objectName, 'Sách bài tập');
        assert.ok(seenCalls.some((c) => c.usedKey === 'key-one-alpha'));
        assert.ok(seenCalls.some((c) => c.usedKey === 'key-two-beta' && !c.hasSearchTool));
      },
      { fetchImpl: mockFetch }
    );
  } finally {
    if (prevKey1 !== undefined) process.env.GEMINI_API_KEY = prevKey1;
    else delete process.env.GEMINI_API_KEY;
    if (prevKey2 !== undefined) process.env.GEMINI_API_KEY_2 = prevKey2;
    else delete process.env.GEMINI_API_KEY_2;
    resetModelCooldowns();
  }
});

test('POST /api/sos-alert dispatches SOS email with GPS coordinates via Resend API', async () => {
  const prevResend = process.env.RESEND_API_KEY;
  process.env.RESEND_API_KEY = 're_test_key_123';
  let capturedEmailPayload = null;

  const mockFetch = async (url, init) => {
    if (String(url) === 'https://api.resend.com/emails') {
      capturedEmailPayload = JSON.parse(init.body);
      return new Response(JSON.stringify({ id: 'email_123' }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    throw new Error(`Unexpected URL: ${url}`);
  };

  try {
    await withServer(
      async (baseUrl) => {
        const badRes = await fetch(`${baseUrl}/api/sos-alert`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ senderName: 'Kiệt', emails: [] }),
        });
        assert.equal(badRes.status, 200);
        const badBody = await badRes.json();
        assert.equal(badBody.emailSent, false);

        const res = await fetch(`${baseUrl}/api/sos-alert`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            senderName: 'Kiệt',
            emails: ['nguoithan@gmail.com'],
            phones: ['0901234567'],
            message: 'Lạc trong rừng cần cứu hộ!',
            lat: 11.940419,
            lng: 108.458313,
            accuracy: 8.5,
          }),
        });
        assert.equal(res.status, 200);
        const body = await res.json();
        assert.equal(body.ok, true);
        assert.equal(body.provider, 'resend');
        assert.deepEqual(capturedEmailPayload.to, ['nguoithan@gmail.com']);
        assert.ok(capturedEmailPayload.subject.includes('KHẨN CẤP SOS'));
        assert.ok(capturedEmailPayload.text.includes('maps.google.com/?q=11.940419,108.458313'));
      },
      { fetchImpl: mockFetch }
    );
  } finally {
    if (prevResend !== undefined) process.env.RESEND_API_KEY = prevResend;
    else delete process.env.RESEND_API_KEY;
  }
});

test('POST & GET /api/sos-beacons preserves locked origin Point X while updating Point Y', async () => {
  const os = require('node:os');
  const fs = require('node:fs');
  const tmpFile = path.join(os.tmpdir(), `sos-beacons-test-${Date.now()}.json`);
  const srv = createAppServer({ beaconsFilePath: tmpFile });
  await new Promise((resolve) => srv.listen(0, '127.0.0.1', resolve));
  const { port } = srv.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    // 1. Victim A presses SOS at Point X
    const res1 = await fetch(`${baseUrl}/api/sos-beacons`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sosCode: 'SOS-123456',
        senderName: 'AIPHONE50',
        message: 'Kẹt ở điểm X!',
        originLat: 13.05154,
        originLng: 109.26345,
        originAccuracy: 6.5,
      }),
    });
    assert.equal(res1.status, 200);
    const b1 = (await res1.json()).beacon;
    assert.equal(b1.sosCode, 'SOS-123456');
    assert.equal(b1.originLat, 13.05154);
    assert.equal(b1.originLng, 109.26345);

    // 2. Victim A moves to Point Y and updates same sosCode -> origin X MUST stay locked!
    const res2 = await fetch(`${baseUrl}/api/sos-beacons`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sosCode: 'SOS-123456',
        senderName: 'AIPHONE50',
        originLat: 13.09999,
        originLng: 109.29999,
        currentLat: 13.05999,
        currentLng: 109.26999,
      }),
    });
    assert.equal(res2.status, 200);
    const b2 = (await res2.json()).beacon;
    assert.equal(b2.originLat, 13.05154);
    assert.equal(b2.originLng, 109.26345);
    assert.equal(b2.currentLat, 13.05999);
    assert.equal(b2.currentLng, 109.26999);

    // 3. Rescuer fetches list
    const listRes = await fetch(`${baseUrl}/api/sos-beacons?status=active`);
    assert.equal(listRes.status, 200);
    const listBody = await listRes.json();
    assert.equal(listBody.beacons.length, 1);
    assert.equal(listBody.beacons[0].sosCode, 'SOS-123456');

    // 4. Resolve beacon
    const relRes = await fetch(`${baseUrl}/api/sos-beacons/resolve`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ sosCode: 'SOS-123456' }),
    });
    assert.equal(relRes.status, 200);
    assert.equal((await relRes.json()).beacon.status, 'resolved');
  } finally {
    await new Promise((resolve) => srv.close(resolve));
    try { fs.unlinkSync(tmpFile); } catch {}
  }
});
