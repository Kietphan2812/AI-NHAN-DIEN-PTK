# AI NHAN DIEN PTK - User Guide v1.0.14

## Welcome! 👋

**AI NHAN DIEN PTK** là ứng dụng AI giúp:
- 🌿 **Nhận diện chi tiết cây thực vật** (Nature Mode)
- 📚 **Chấm điểm & giải bài tập** (Study Mode)

## Installation

### Android Phone
1. Download `app-release.apk` from GitHub releases
2. Transfer file to your phone (USB, Bluetooth, email, etc.)
3. Open file manager & tap APK file
4. If prompted: "Unknown app source" → Tap "Install anyway"
5. Wait for installation to complete
6. Open the app!

### Permissions
App needs:
- 📷 Camera (to scan plants & homework)
- 🎤 Microphone (voice input optional)
- 💾 Storage (save results)

Tap "Allow" when prompted.

## Features

### 🌿 Nature Mode v2.0

**What it does**: Scan any plant → Get complete information

**Step 1: Open Nature Mode**
- Tap "🌿 Nature Mode" button
- Camera opens

**Step 2: Scan Plant**
- Point at plant (leaf, flower, fruit, seed)
- Tap "📸 Capture" to take photo
- Wait 2-3 seconds for analysis

**Step 3: View Results**
Get detailed information:
- **Tên cây**: Vietnamese & Latin names
- **Tính chất**: Properties & characteristics
- **Độc tính %**: Toxicity percentage (0-100%)
  - 🟢 0% = Completely safe
  - 🟡 1-30% = Caution (some toxins)
  - 🟠 31-70% = Toxic (avoid contact)
  - 🔴 71%+ = Deadly (avoid completely)
- **Hoạt chất**: Active compounds
- **Công dụng**: Medicinal uses
- **Chữa bệnh gì**: Treatable diseases
- **Cách ăn**: Culinary preparation
- **Cảnh báo**: Safety warnings

**Example Result**:
```
Cây Mâm Xôi Đỏ (Rubus idaeus)
━━━━━━━━━━━━━━━━━━━━━━━━━━━
Độc tính: 0% 🟢 Completely Safe
Hoạt chất: Vitamin C, Vitamin A, Antioxidants
Công dụng: Chữa tiêu chảy, hỗ trợ tiêu hóa
Cách ăn: Ăn tươi, làm nước ép, nấu mứt
Cảnh báo: Không có (an toàn tuyệt đối)
```

### 📚 Study Mode v2.0

**What it does**: Scan homework → Get grade & full solution

**Step 1: Open Study Mode**
- Tap "📚 Study Mode" button
- Camera opens

**Step 2: Scan Homework**
- Point at homework sheet
- Include entire problem (text + diagrams)
- Tap "📸 Capture" to photograph
- Wait 3-5 seconds for analysis

**Step 3: View Results**
Get complete grading:
- **Điểm số**: Overall grade (percentage)
- **Chi tiết**: Per-question breakdown
  - ✅ Correct answers
  - ❌ Wrong answers
  - ⏳ Unsolved questions
- **Giải chi tiết**: Full solution with steps
- **Sai ở đâu**: Exactly where mistakes are
- **Lời khuyên**: Learning suggestions

**Example Result**:
```
Toán - Phương trình bậc 2
━━━━━━━━━━━━━━━━━━━━━━━━━━━
Điểm: 85% (5 đúng, 1 sai, 1 chưa làm)

Câu 1: ✅ Correct
Câu 2: ✅ Correct
Câu 3: ❌ Wrong - Sai ở công thức!
Câu 4: ✅ Correct
Câu 5: ✅ Correct
Câu 6: ⏳ No answer

Giải câu 3:
Phương trình: x² + 5x + 6 = 0
Bước 1: Phân tích thành (x+2)(x+3)=0
Bước 2: x = -2 hoặc x = -3
Bạn viết: x = 2, x = -3 ❌
Lỗi: Nhầm dấu ở nghiệm đầu tiên
```

## UI Elements

### Main Screen
```
┌─────────────────────────┐
│   AI NHAN DIEN PTK      │
│        v1.0.14          │
├─────────────────────────┤
│                         │
│  [🌿 Nature Mode]       │
│  Nhận diện cây thực vật  │
│                         │
│  [📚 Study Mode]        │
│  Chấm điểm bài tập      │
│                         │
├─────────────────────────┤
│  Settings | History     │
└─────────────────────────┘
```

### Result Screen
- 📋 Detailed information card
- 🎨 Color-coded status
- 🔄 Scan again button
- 💾 Save result button
- 📤 Share result button
- ⬅️ Back button

## Tips & Tricks

### For Nature Mode
- ✅ **Good lighting**: Scan in daylight or bright room
- ✅ **Clear focus**: Let camera focus before tapping
- ✅ **Full plant**: Include leaves, flowers, or fruits
- ✅ **Close-up**: Get 10-20cm from plant
- ❌ **Don't**: Blurry, dark, or partial photos

### For Study Mode
- ✅ **Full problem**: Include all text & diagrams
- ✅ **Clear handwriting**: Neat, readable writing
- ✅ **Good contrast**: Dark ink on light paper
- ✅ **Straight angle**: Top-down photo
- ❌ **Don't**: Partial problems, blurry text

## Settings

### Theme
- Light (default)
- Dark
- Auto (follows system)

### Language
- Vietnamese (Tiếng Việt)
- English

### Auto-Update
- Daily check at 6 AM
- Notify when update available
- One-tap download & install

### Cache
- Clear image cache
- Clear results history

## History

View all past scans:
- Tap "📜 History" on main screen
- Browse by date
- Filter by Nature/Study mode
- Re-view old results
- Delete old entries

## Auto-Update

### How It Works
1. App checks for updates daily (6 AM)
2. When new version available → Notification
3. Tap notification → Download starts
4. Auto-install when complete
5. Restart app to use new features

### Manual Update
- Settings → "Check for updates"
- Tap "Download" if available

## Troubleshooting

### App Crashes
**Solution**: 
1. Close app
2. Settings → Apps → AI NHAN DIEN PTK
3. Tap "Clear cache"
4. Reopen app

### Camera Not Working
**Solution**:
1. Settings → Apps → Permissions
2. Enable "Camera" for this app
3. Restart app

### Results Not Accurate
**Solution**:
1. Take clearer photos
2. Better lighting
3. Full problem/plant visible
4. Try scanning again

### Download Update Failed
**Solution**:
1. Check internet connection
2. Try again manually: Settings → "Check for updates"
3. If still fails, download APK manually from GitHub

## FAQ

**Q: Does app work offline?**
A: No, it needs internet connection. AI processing happens on backend server.

**Q: Can I save results?**
A: Yes! Tap "💾 Save" button on results. Access in History later.

**Q: How accurate is it?**
A: 95%+ for well-lit, clear photos. Accuracy depends on photo quality.

**Q: What about privacy?**
A: Your photos are processed server-side, not stored. See Privacy Policy.

**Q: Why is result sometimes wrong?**
A: Most common reasons:
- Blurry photo
- Poor lighting
- Not enough of plant/problem visible
- Handwriting too unclear

**Q: How often are updates?**
A: Monthly feature updates, weekly bug fixes.

**Q: Can I use it for X?**
A: Nature Mode: Any plant. Study Mode: Math, Physics, Chemistry, Biology, Literature.

## Contact & Support

**Found a bug?**
- GitHub Issues: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/issues

**Have feedback?**
- GitHub Discussions: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/discussions

**Need help?**
- Read this guide again
- Check FAQ section above
- Open an issue with details

## What's New in v1.0.14

- 🌿 Nature Mode v2.0: Toxicity %, medicinal uses, recipes, warnings
- 📚 Study Mode v2.0: Detailed grading, full solutions, mistake analysis
- 🎨 Beautiful UI with color-coded status
- ⚡ Faster response times
- 🔧 Bug fixes & improvements

## Credits

Made with ❤️ by [Kiet Phan](https://github.com/Kietphan2812)

---

**Happy Scanning! 🚀**

For latest version, check: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases

