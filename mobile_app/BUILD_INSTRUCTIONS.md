# 🚀 Mobile App Build Instructions - v1.0.14

## 📋 Build APK Mới cho v1.0.14

### ✅ What's Updated in Backend
- ✅ Nature Mode v2.0: Chi tiết cây thực vật (độc tính %, công dụng, ẩm thực, cảnh báo)
- ✅ Study Mode v2.0: Chấm bài chi tiết (% chính xác, giải chi tiết, sai lỗi)
- ✅ Beautiful UI: Color-coded display (🟢 Green / 🟡 Amber / 🟠 Orange / 🔴 Red)
- ✅ Auto-update: App sẽ hiển thị "Update Available" khi có phiên bản mới

**⚠️ Note**: App Dart code KHÔNG cần thay đổi! Backend API mới sẽ auto-work với app cũ.

### 🔧 Build Process

#### Prerequisites
- ✅ Flutter 3.13+ installed
- ✅ Android SDK or Android Studio
- ✅ Keystore for signing (if first time)

#### Step 1: Get Latest Code
```bash
cd mobile_app
flutter pub get
```

#### Step 2: Build APK (Release Mode)
```bash
flutter build apk --release
```

This creates: `build/app/outputs/flutter-app/release/app-release.apk`

**Build time**: 5-15 minutes (depending on machine)

#### Step 3: Create Keystore (If First Time Only)
```bash
keytool -genkey -v -keystore ai-scanner-key.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias ai-scanner-key
```

Then use in build.gradle:
```gradle
signingConfigs {
  release {
    keyStore file("ai-scanner-key.jks")
    keyStorePassword "your-password"
    keyAlias "ai-scanner-key"
    keyPassword "your-password"
  }
}
```

#### Step 4: Verify APK Size
```bash
ls -lh build/app/outputs/flutter-app/release/app-release.apk
# Should be ~20-50 MB depending on dependencies
```

---

## 📱 Release to GitHub

### Step 1: Create GitHub Release
1. Go to: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases
2. Click "Create a new release"
3. **Tag version**: `v1.0.14-android` or `v1.0.14`
4. **Title**: "Release v1.0.14 - Enhanced Nature & Study Modes"
5. **Description**: 
```
🌿 Enhanced Nature Mode v2.0
- Full plant analysis with toxicity %, medicinal uses, dishes, warnings
- Color-coded status (Green/Amber/Orange/Red)

📚 Enhanced Study Mode v2.0
- Complete grading system with % correct
- Full solutions with step-by-step breakdown
- Clear mistake explanations

🎨 Beautiful UI
- Mobile-optimized design
- Responsive card layout
- Smooth animations

Supported: Android 9+, iOS coming soon
```

6. **Upload**: Drag & drop `app-release.apk`
7. **Publish**

### Step 2: Verify Release Link
APK will be downloadable at:
```
https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases/download/v1.0.14/app-release.apk
```

**Update in app-version.json:**
```json
{
  "versionCode": 15,
  "versionName": "1.0.14",
  "apkUrl": "https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases/download/v1.0.14/app-release.apk"
}
```

---

## 🔄 Auto-Update Flow

### How It Works:
1. **User opens app** → App checks `app-version.json` from GitHub
2. **New version available** → 🔔 "Update Available!" notification
3. **User taps download** → Direct link to APK
4. **Install** → One-tap install
5. **Restart app** → New features available

### Configuration (Already Done ✅)
- Backend URL: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases
- Check interval: Daily (24 hours)
- Force update: false (optional update)

---

## 📝 Versioning

| Version | versionCode | Description |
|---------|-------------|-------------|
| 1.0.14 | 15 | ✅ Current - Enhanced Nature & Study Modes |
| 1.0.13 | 14 | Previous - KWS & ASR improvements |

---

## ✅ Testing Before Release

### Manual Testing Checklist:
- [ ] Camera opens & requests permission
- [ ] Can capture image from camera
- [ ] Can upload image from gallery
- [ ] Nature mode shows detailed plant info
- [ ] Study mode shows grading & solutions
- [ ] Color coding works (Green/Amber/Orange/Red)
- [ ] No crashes or errors
- [ ] Response time acceptable (< 5 seconds)

### Device Testing:
- [ ] Test on Android 9 device
- [ ] Test on Android 10 device
- [ ] Test on Android 12+ device
- [ ] Test on different screen sizes (phone/tablet)

---

## 🐛 Troubleshooting

### Build Fails
```bash
# Clean build
flutter clean
flutter pub get
flutter build apk --release
```

### APK Too Large
- Remove unused assets from `pubspec.yaml`
- Use `--split-per-abi` for smaller APK per architecture

### App Crashes on Android 11+
- Check `targetSdkVersion` in build.gradle (should be 33+)
- Verify camera & storage permissions in AndroidManifest.xml

---

## 🚀 Final Checklist

Before releasing:
- [ ] All tests pass: `flutter test`
- [ ] No warnings: `flutter analyze`
- [ ] APK size reasonable: 20-50 MB
- [ ] Keystore secure & backed up
- [ ] GitHub release created with APK
- [ ] app-version.json updated with correct apkUrl
- [ ] Release notes added
- [ ] Users notified (optional)

---

## 📞 Support

If build fails:
1. Check Flutter version: `flutter --version` (should be 3.13+)
2. Check Android SDK: `flutter doctor`
3. Update Flutter: `flutter upgrade`
4. See official guide: https://flutter.dev/docs/deployment/android

---

## 🎯 Release Checklist

```
✅ Code ready on GitHub main
✅ Backend updated to v1.0.14
✅ app-version.json updated
✅ Build APK locally
✅ Test APK on device
✅ Create GitHub release
✅ Upload APK to release
✅ Users get auto-update notification
✅ Done! 🎉
```

---

**Next Step**: Build APK now! (Takes 10-15 minutes)

```bash
cd mobile_app
flutter build apk --release
# Then upload to GitHub Releases
```

---

**Version**: 1.0.14  
**Status**: Ready to Build ✅
