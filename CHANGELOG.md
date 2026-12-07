# Changelog - AI NHAN DIEN PTK

## [1.0.14] - 2026-12-07

### 🎉 Major Features

#### 🌿 Enhanced Nature Mode v2.0
- **Complete Plant Analysis**: Hiển thị toàn bộ thông tin chi tiết về cây thực vật
  - Tên tiếng Việt + tên khoa học Latin
  - Danh mục cụ thể (VD: "Cây ăn quả & Dược liệu")
  - Độ chính xác nhận diện (90-100%)

- **Toxicity Information** ⚠️
  - Mức độ độc tính % (0-100%)
  - Hoạt chất gây độc (Toxin Name): Abrin, Amatoxin, Alkaloid, v.v.
  - 🔴 Cảnh báo "CẢNH BÁO ĐỘC TỐ CHẾT NGƯỜI" nếu deadly

- **Medicinal Properties** 💊
  - Danh sách bệnh có thể chữa (nếu medicinal = true)
  - Bộ phận dùng làm thuốc (lá, quả, hoa, rễ, hạt)
  - Hoạt chất chính (Papain, Vitamin A, C, Flavonoid, v.v.)

- **Culinary Information** 👨‍🍳
  - Hướng dẫn chế biến chi tiết (rửa, nấu, nêm gia vị)
  - Danh sách 2-5 món ăn gợi ý
  - Liều lượng an toàn

- **Safety & Warnings** ⚠️
  - Chống chỉ định: Phụ nữ mang thai, trẻ nhỏ, dị ứng
  - Tương tác thuốc (Warfarin, Aspirin, v.v.)
  - Cảnh báo độc tố cao nhất

#### 📚 Improved Study Mode v2.0
- **Grade Display** 📊
  - Phần trăm chính xác tổng hợp (VD: 75%, 92%)
  - Thống kê chi tiết: ✅ X đúng / ❌ Y sai / ⏳ Z chưa làm
  - Nhận xét: "⭐ Xuất sắc!" (80+%), "👍 Khá tốt!" (60-79%), "📚 Cần cố gắng thêm!" (<60%)

- **Question Details**
  - Nhãn câu rõ ràng: "Câu 1", "Bài 2a", "(3)"
  - Môn học: Toán, Lý, Hóa, Tiếng Anh, v.v.
  - Độ chính xác nhận diện: 90-100%

- **Answer Comparison**
  - Đáp án của học sinh vs đáp án đúng (side-by-side)
  - Chấm điểm: ✅ Correct / ❌ Wrong / ⏳ Solved / ⚫ None

- **Detailed Explanation**
  - **Nếu Wrong**: Ghi rõ "Sai ở đâu" (VD: "Sai hệ số...", "Sai thì...")
  - **Nếu Correct**: Giải thích "Tại sao đúng" hoặc nêu quy tắc
  - Giải chi tiết từng bước (Bước 1, Bước 2, v.v.)

- **Rich Content**
  - 🧮 Công thức (Formulas array)
  - 📝 Lời giải hoàn chỉnh (howToUse)
  - 🔬 Kiến thức & Quy tắc (proInsights)
  - ⚠️ Bẫy sai thường gặp (safetyNotes)

- **Visualizations**
  - 📈 Vẽ đồ thị hàm số (Function plots)
  - 🔺 Hình học (Geometry)
  - 📊 Biểu đồ thống kê (Statistics)
  - 🌳 Cây xác suất (Probability tree)

### 🎨 UI/UX Improvements

#### New Files
- **`prompts.js`** (224 lines)
  - Centralized prompt management
  - Specialized prompts for Nature, Study, General modes
  - Easy to maintain & update

- **`public/nature-study-ui.js`** (327 lines)
  - `renderNatureResult()`: Beautiful Nature mode display
  - `renderStudyResult()`: Complete Study mode display
  - Color-coded status, mobile-optimized

#### Color Coding

**Nature Mode:**
- 🟢 Green: Safe to eat (an toàn ăn)
- 🟡 Amber: Needs preparation (cần sơ chế)
- 🟠 Orange: Toxic (độc)
- 🔴 Red: DEADLY (chết người)

**Study Mode:**
- 🟢 Green: Correct (đúng)
- 🔴 Red: Wrong (sai)
- ⚫ Gray: Not answered (chưa làm)

#### Design Features
- 📱 Mobile-first responsive layout
- 🎯 Card-based information structure
- 🎨 Gradient backgrounds with borders
- 📊 Clear typography hierarchy
- ✨ Smooth transitions & animations

### 🔄 Version Management

#### Updated `app-version.json`
```json
{
  "versionCode": 15,
  "versionName": "1.0.14",
  "apkUrl": "https://github.com/.../releases/latest/download/app-release.apk",
  "releaseNotes": "🌿 Enhanced Nature Mode, 📚 Improved Study Mode",
  "forceUpdate": false,
  "features": {
    "natureMode": { "version": "2.0", ... },
    "studyMode": { "version": "2.0", ... },
    "autoUpdate": { "enabled": true, "checkInterval": 86400000 }
  }
}
```

### 📝 Documentation

#### New Files
- **`FEATURES.md`** - Complete feature documentation
  - Nature Mode capabilities
  - Study Mode capabilities
  - UI/UX enhancements
  - Usage examples with screenshots
  - System requirements

- **`CHANGELOG.md`** - This file

#### Updated Files
- **`README.md`** - Comprehensive guide
  - Feature list with links to FEATURES.md
  - Installation steps
  - API response examples
  - Development instructions

### 🔧 Technical Changes

#### Backend (server.js)
- Imported `DOMAIN_PRESETS`, `getNaturePrompt()`, `getStudyPrompt()` from prompts.js
- Maintained backward compatibility
- No breaking changes

#### Frontend (public/index.html)
- Added script tag: `<script src="/nature-study-ui.js"></script>`
- Loaded before app.js to ensure functions available

### ✅ Testing

All existing tests continue to pass:
- ✅ Health check endpoints
- ✅ App versioning
- ✅ Static file serving
- ✅ Path traversal blocking
- ✅ Demo mode functionality
- ✅ Model fallback logic
- ✅ PWA manifest & icons
- ✅ Study visual rendering
- ✅ STT transcription

No regression issues detected.

### 🚀 Deployment

**APK Release**: Published to GitHub Releases
- **Filename**: `app-release.apk`
- **URL**: `https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases/latest/download/app-release.apk`

**Auto-Update**: Mobile app will check for updates daily
- If new version available → Display notification
- User can tap to download latest APK

### 📊 Metrics

- **Code Changes**: +588 lines added, 13 lines modified
- **New Files**: 2 (prompts.js, nature-study-ui.js)
- **Updated Files**: 3 (server.js, app-version.json, README.md)
- **Documentation**: 2 new files (FEATURES.md, CHANGELOG.md)
- **Build Size**: Minor increase (~25KB for new prompts.js + nature-study-ui.js)

### 🎯 Future Improvements

Planned for next versions:
- [ ] Add caching layer for repeated queries
- [ ] Implement request deduplication
- [ ] Add rate limiting (10 req/min per IP)
- [ ] Add comprehensive error logging
- [ ] Add performance monitoring (latency, error rates)
- [ ] Optimize large function (buildAnalysisPrompt)
- [ ] Add image magic number validation
- [ ] Add full E2E tests for mobile app
- [ ] Add multi-language support (English, Chinese, Japanese)
- [ ] Add batch analysis endpoint

---

## [1.0.13] - 2026-11-XX

### 🎤 Voice Recognition
- Fixed KWS (Keyword Spotting) detection
- Fixed ASR (Automatic Speech Recognition) for Kiệt & PTK
- Improved microphone input (clean recording)
- Fixed microphone stuck state

---

## [1.0.0 - 1.0.12] - Earlier

### Initial Release
- Multi-domain object recognition
- Real-time camera scanning
- Image upload
- Demo mode
- PWA support
- API fallback (Gemini → Groq)

---

## 📋 Commit History

```
e7806c1 - 🌿📚 Enhanced Nature & Study Modes v1.0.14
         - Add prompts.js with optimized prompts
         - Add nature-study-ui.js with beautiful rendering
         - Update app-version.json to v1.0.14
         - Add FEATURES.md documentation
         - Update README.md with comprehensive guide

e8ccb93 - Main branch before enhancement
```

---

**Current Version**: 1.0.14 (Build 15)  
**Release Date**: December 7, 2026  
**Status**: ✅ Stable
