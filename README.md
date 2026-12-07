# AI Object Scanner - Web quét & phân tích đồ vật bằng Camera

Ứng dụng web + mobile demo cho phép mở camera (điện thoại hoặc máy tính) hoặc tải ảnh lên để AI nhận diện **đồ vật đó tên gì**, **dùng làm gì**, **cách sử dụng**, **lưu ý an toàn**.

**🌿 NEW v1.0.14**: Enhanced Nature Mode (cây thực vật chi tiết) + Improved Study Mode (chấm bài chi tiết)

## ✨ Tính Năng Chính

### 🌿 Nature Mode (Thực phẩm & Cây)
- **Chi tiết cây/quả**: Tên + tên khoa học, danh mục
- **Độc tính**: % độc tính (0-100%), hoạt chất gây độc
- **Công dụng**: Làm thuốc chữa bệnh gì, bộ phận dùng
- **Ẩm thực**: Công thức nấu ăn, món ăn gợi ý
- **Cảnh báo**: 🔴 CẢNH BÁO ĐỘC TỐ CHẾT NGƯỜI (nếu có)
- 👉 **[Xem chi tiết](FEATURES.md#-nature-mode)**

### 📚 Study Mode (Học tập & Giải bài)
- **Chấm bài**: Correct/Wrong/Solved - Hiển thị % chính xác
- **Giải chi tiết**: Từng bước, công thức, kiến thức cốt lõi
- **Sai lỗi**: Ghi rõ "Sai ở đâu" hoặc "Tại sao đúng"
- **Vẽ đồ thị**: SVG plot hàm số, hình học, biểu đồ, cây xác suất
- **Hiển thị**: Trực tiếp lên màn hình điện thoại
- 👉 **[Xem chi tiết](FEATURES.md#-study-mode)**

### 🎯 Chế độ Khác
- **Objects Mode**: Nhận diện đồ vật gia dụng, kỹ thuật
- **Tech Mode**: Phân tích linh kiện điện tử, lỗi màn hình
- **Health Mode**: Dược liệu, thực phẩm chức năng, mỹ phẩm
- **Text Mode**: OCR, dịch ngoại ngữ, biển báo, nhãn mác

### 🔄 Công Nghệ & Tính Năng
- 📷 Camera real-time (Live mode)
- 🤖 AI Gemini (chính) + Groq (fallback auto khi quá tải)
- 🎤 Voice input (Groq Whisper STT)
- 🗣️ Voice output (Text-to-Speech)
- 📱 PWA (offline support, install trên home screen)
- 🔄 Auto-update (thông báo phiên bản mới)
- ⚡ Fast mode (phân tích nhanh)
- 🌙 Dark mode

## Yêu Cầu

- **Backend**: Node.js 20+
- **API Keys**:
  - Google Gemini: Lấy tại [Google AI Studio](https://aistudio.google.com/apikey)
  - Groq (tùy chọn): Lấy tại [Groq Console](https://console.groq.com)
- **Frontend**: Browser hỗ trợ ES6+ (Chrome, Firefox, Safari 14+)
- **Mobile**: Flutter/Android hoặc iOS

## Cách Chạy trên Máy Tính

### 1. Clone repo & cài đặt
```bash
git clone https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK.git
cd AI-NHAN-DIEN-PTK
```

### 2. Tạo file `.env` và điền API key
```bash
cp .env.example .env
```

**`.env` example:**
```
GEMINI_API_KEY=your-gemini-api-key-here
GROQ_API_KEY=your-groq-api-key-here (tùy chọn)
```

### 3. Khởi động server
```bash
node server.js
```

### 4. Mở trình duyệt
Truy cập: **http://localhost:3000**

## Lưu Ý Khi Dùng Camera trên Điện Thoại

- ✅ **Localhost + HTTPS**: Trình duyệt chỉ cấp quyền camera qua `https://` hoặc `http://localhost`
- 🚀 **Deploy lên mạng**: Sử dụng nền tảng có HTTPS sẵn:
  - [Vercel](https://vercel.com) - Recommend (free tier)
  - [Render](https://render.com)
  - [Railway](https://railway.app)
  - [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/) (miễn phí)
  - [Replit](https://replit.com)

**Ví dụ deploy Vercel:**
```bash
npm install -g vercel
vercel --env GEMINI_API_KEY=xxx GROQ_API_KEY=xxx
```

## 📁 Cấu Trúc Dự Án

```
├── server.js                    # Backend Node.js chính
├── prompts.js                   # 🆕 Prompts tối ưu cho Nature & Study mode
├── server.test.js              # Unit tests (20+ test cases)
├── app-version.json            # Version info & auto-update config
├── package.json                # Dependencies
│
├── public/                      # Frontend
│   ├── index.html              # HTML chính
│   ├── app.js                  # JavaScript chính (5000+ lines)
│   ├── styles.css              # CSS styling
│   ├── realtime-vision.js      # Live mode logic
│   ├── study-visual.js         # SVG plotting (đồ thị)
│   ├── nature-study-ui.js      # 🆕 Nature & Study mode rendering
│   ├── sw.js                   # Service worker (PWA)
│   ├── manifest.webmanifest    # PWA manifest
│   └── *.png                   # Icons
│
├── mobile_app/                  # Flutter mobile app
│   ├── lib/                    # Dart source code
│   ├── android/                # Android config
│   ├── pubspec.yaml            # Flutter dependencies
│   └── assets/kws/             # KWS (Keyword Spotting) models
│
└── .github/workflows/          # CI/CD pipelines
    ├── build-apk.yml          # Build APK automatically
    └── release-apk.yml        # Release APK to GitHub
```

## 🔧 Development

### Chạy tests
```bash
npm test
```

### Xây dựng APK (cần Flutter installed)
```bash
cd mobile_app
flutter build apk --release
```

## 📊 API Response Example

### Nature Mode Response
```json
{
  "ok": true,
  "mode": "gemini",
  "result": {
    "detectedDomain": "Thực vật & Thực phẩm",
    "summary": "Lá đu đủ có nhiều vitamin, giúp tiêu hóa, an toàn ăn",
    "items": [
      {
        "objectName": "Lá đu đủ (Carica papaya)",
        "category": "Cây ăn quả & Dược liệu",
        "confidenceScore": 97,
        "box_2d": [100, 150, 400, 600],
        "edibilityStatus": "safe",
        "toxicityPercent": 0,
        "toxinName": "",
        "medicinal": true,
        "treatsDiseases": ["Hỗ trợ tiêu hóa", "Giảm viêm"],
        "partsUsed": "Lá tươi, lá khô",
        "activeCompounds": "Papain, Vitamin A, C, Flavonoid",
        "suggestedDishes": ["Canh lá đu đủ + thịt gà", "Xào lá đu đủ + tỏi"],
        "shortUse": "An toàn ăn, giàu vitamin, hỗ trợ tiêu hóa",
        "uses": ["Hỗ trợ tiêu hóa", "Giúp vết thương lành nhanh"],
        "howToUse": "Rửa sạch, nấu canh hoặc xào lửa nhỏ 5-10 phút",
        "proInsights": "Chứa enzyme Papain giúp tiêu hóa protein...",
        "safetyNotes": "Phụ nữ mang thai nên kiêng"
      }
    ]
  }
}
```

### Study Mode Response
```json
{
  "ok": true,
  "mode": "gemini",
  "result": {
    "detectedDomain": "Học tập — Toán & Hóa",
    "summary": "Chấm 3 câu: 2 đúng, 1 sai",
    "items": [
      {
        "questionLabel": "Câu 1",
        "studentAnswer": "x = 2, x = 3",
        "correctAnswer": "x = 2, x = 3",
        "gradeStatus": "correct",
        "wrongReason": "Chính xác. Giải phương trình bậc 2 bằng công thức hoặc phân tích...",
        "box_2d": [100, 50, 200, 500],
        "objectName": "Câu 1: Phương trình x² - 5x + 6 = 0",
        "category": "Toán học",
        "confidenceScore": 96,
        "shortUse": "Phương trình bậc 2, nghiệm x = 2 hoặc 3",
        "formulas": ["x = [-b ± √(b² - 4ac)] / 2a"],
        "solutionSteps": [
          { "title": "Bước 1: Xác định a, b, c", "detail": "a = 1, b = -5, c = 6" },
          { "title": "Bước 2: Tính delta", "detail": "Δ = 25 - 24 = 1" }
        ],
        "howToUse": "Giải chi tiết từng bước...",
        "proInsights": "Phương trình bậc 2 có 2 nghiệm phân biệt...",
        "safetyNotes": "Thường sai: Bỏ sót nghiệm, nhầm dấu..."
      }
    ]
  }
}
```

## 🚀 Version History

### v1.0.14 (Current) ✨
- 🌿 Enhanced Nature Mode: Chi tiết cây thực vật, độc tính %, công dụng
- 📚 Improved Study Mode: Chấm bài chi tiết, giải chi tiết, sai lỗi
- 🎨 New UI: nature-study-ui.js với design đẹp, color-coded status
- 📱 Auto-update: Version check & notification
- 🔄 Optimized Prompts: prompts.js module cho dễ maintain

### v1.0.13
- Sửa nhận diện giọng gọi PTK và Kiệt (KWS + ASR)

### v1.0.0 - v1.0.12
- Phát triển ban đầu với multi-domain recognition

## 🤝 Contributing

Pull requests welcome! Hãy fork repo và tạo PR.

## 📄 License

MIT - Free to use

## 👨‍💻 Author

**Kiệt Phan** - https://github.com/Kietphan2812

---

**Last Updated**: December 2026  
**Version**: 1.0.14 (Build 15)  
**Status**: Stable ✅

👉 **[Xem chi tiết tính năng](FEATURES.md)**  
👉 **[Tải APK mới nhất](https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases/latest)**

