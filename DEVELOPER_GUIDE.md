# Developer Guide - AI NHAN DIEN PTK v1.0.14

## Project Overview

**AI NHAN DIEN PTK** là ứng dụng full-stack:
- **Backend**: Node.js (server.js) - AI processing
- **Frontend**: HTML/JS - Web interface  
- **Mobile**: Flutter - Android app
- **Models**: Google ML Kit - Image processing

## Architecture

```
┌─────────────────────────────────────────────────┐
│          Android App (Flutter)                   │
│         mobile_app/ (this folder)                │
├─────────────────────────────────────────────────┤
│          Web Browser (HTML/JS)                   │
│         public/ index.html, css, js              │
├─────────────────────────────────────────────────┤
│          Backend Server (Node.js)                │
│         server.js (Express.js)                   │
├─────────────────────────────────────────────────┤
│          AI Processing                          │
│    Google ML Kit + LLM API (Gemini)             │
├─────────────────────────────────────────────────┤
│          External Services                       │
│    - Database: Optional (Future)                 │
│    - Auth: Optional (Future)                     │
│    - Storage: GitHub releases (APK)              │
└─────────────────────────────────────────────────┘
```

## Project Structure

```
d:\AI NHAN DIEN PTK\
├── server.js                  # Main backend
├── prompts.js                 # AI prompt templates
├── package.json               # Node.js dependencies
├── .env.example               # Environment variables template
├── .env                       # (Gitignored) Your actual secrets
│
├── public/                    # Web frontend
│   ├── index.html             # Main page
│   ├── nature-study-ui.js     # UI rendering
│   ├── css/
│   └── js/
│
├── mobile_app/                # Flutter Android app
│   ├── lib/
│   │   └── main.dart          # Entry point
│   ├── pubspec.yaml           # Flutter dependencies
│   ├── android/               # Android configuration
│   └── build/
│       └── app/outputs/
│           └── flutter-app/release/
│               └── app-release.apk
│
├── docs/                      # Documentation
│   ├── FEATURES.md
│   ├── DEPLOYMENT.md
│   ├── BUILD_INSTRUCTIONS.md
│   └── ...
│
├── .github/
│   └── workflows/
│       ├── build-apk.yml      # GitHub Actions APK build
│       └── release-apk.yml    # Release workflow
│
└── app-version.json           # Version & auto-update config
```

## Setup Development Environment

### Prerequisites
```bash
# Node.js & npm
node --version  # v18+
npm --version   # v8+

# Flutter (for mobile dev)
flutter --version  # 3.47+

# Git
git --version  # Latest

# Optional: Android Studio (for APK build)
# Optional: VS Code
```

### Clone & Install

```bash
# Clone repo
git clone https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK.git
cd "d:\AI NHAN DIEN PTK"

# Backend setup
npm install

# Create .env file
cp .env.example .env
# Edit .env and add your API keys:
#   GOOGLE_API_KEY=...
#   GEMINI_API_KEY=...
#   PORT=3000

# Mobile setup (optional)
cd mobile_app
flutter pub get
```

## Backend Development

### Starting the Server

```bash
# Development (with auto-reload)
npm run dev
# Or: nodemon server.js

# Production
npm start
# Or: node server.js
```

Server runs on `http://localhost:3000`

### API Endpoints

#### Nature Mode
```http
POST /api/nature
Content-Type: multipart/form-data

Request:
- image (file): Plant photo

Response:
{
  "mode": "nature",
  "plant_name_vi": "Cây...",
  "plant_name_en": "...",
  "plant_name_latin": "...",
  "toxicity_percent": 25,
  "toxicity_level": "caution",
  "compounds": ["Papain", "..."],
  "medicinal_uses": ["Hỗ trợ tiêu hóa", "..."],
  "culinary": {
    "edible_parts": ["Lá", "..."],
    "recipes": ["Súp lá..."],
    "preparation": "..."
  },
  "warnings": ["Để xa trẻ em", "..."],
  "confidence": 0.95
}
```

#### Study Mode
```http
POST /api/study
Content-Type: multipart/form-data

Request:
- image (file): Homework photo

Response:
{
  "mode": "study",
  "grade_percent": 85,
  "total_questions": 6,
  "correct": 5,
  "wrong": 1,
  "unsolved": 0,
  "per_question": [
    {
      "question": 1,
      "status": "correct",
      "marks": 1
    },
    {
      "question": 2,
      "status": "correct",
      "marks": 1
    },
    {
      "question": 3,
      "status": "wrong",
      "marks": 0,
      "error": "Wrong formula",
      "correct_answer": "..."
    },
    ...
  ],
  "full_solution": "Step 1: ... Step 2: ...",
  "confidence": 0.92
}
```

### Modifying Prompts

Prompts in `prompts.js`:

```javascript
const NATURE_PROMPT = `
You are a botanist...
Analyze the plant image and provide:
1. Plant names (Vietnamese, English, Latin)
2. Toxicity percentage (0-100%)
3. Medicinal compounds
...
`;

const STUDY_PROMPT = `
You are a teacher...
Grade this homework and provide:
1. Per-question grading
2. Full solution with steps
...
`;
```

### Environment Variables

```bash
# .env file
GOOGLE_API_KEY=your_google_key
GEMINI_API_KEY=your_gemini_key
PORT=3000

# Optional
DATABASE_URL=
AUTH_SECRET=
LOG_LEVEL=info
```

## Frontend Development

### HTML/JS Structure

**index.html**: Main page
- Two buttons: Nature Mode / Study Mode
- Result display area
- Settings panel

**nature-study-ui.js**: UI rendering
- Functions to render results
- Color-coded display
- Responsive layout

### Adding UI Features

```javascript
// nature-study-ui.js

function renderNatureResult(data) {
  // Render plant information
  // Color-coded toxicity display
  // Medicinal uses cards
  // Recipe cards
  // Warning banners
}

function renderStudyResult(data) {
  // Render grade percentage
  // Per-question breakdown
  // Solution steps
  // Visualizations
}
```

## Mobile Development (Flutter)

### Project Structure

```
mobile_app/
├── lib/
│   ├── main.dart              # App entry & main UI
│   ├── screens/
│   │   ├── nature_screen.dart
│   │   └── study_screen.dart
│   ├── services/
│   │   └── api_service.dart   # Backend API calls
│   ├── models/
│   │   └── result_model.dart
│   └── widgets/
│       └── result_card.dart
│
├── pubspec.yaml               # Dependencies
│   └── camera
│   └── http
│   └── google_mlkit_object_detection
│   └── google_mlkit_text_recognition
│   └── flutter_tts
│   └── speech_to_text
│   └── package_info_plus      # Version check
│   └── url_launcher           # Open URLs
│
└── android/
    ├── app/
    │   └── build.gradle       # Build configuration
    └── gradle.properties      # Gradle settings
```

### Building APK

```bash
cd mobile_app

# Clean build
flutter clean

# Get dependencies
flutter pub get

# Build APK (release)
flutter build apk --release --no-obfuscate

# Output: build/app/outputs/flutter-app/release/app-release.apk
```

### Auto-Update System

**How it works:**
1. App checks `app-version.json` daily
2. Compares local version with remote version
3. If new version → Show notification
4. User downloads & installs from GitHub

**Implementation:**
```dart
// lib/services/update_service.dart
Future<bool> checkForUpdates() async {
  final response = await http.get(Uri.parse(
    'https://raw.githubusercontent.com/Kietphan2812/AI-NHAN-DIEN-PTK/main/app-version.json'
  ));
  
  final remoteVersion = jsonDecode(response.body);
  final localVersion = await PackageInfo.fromPlatform();
  
  if (remoteVersion['versionCode'] > int.parse(localVersion.buildNumber)) {
    // Show update notification
    return true;
  }
  return false;
}
```

**Configuration:**
```json
{
  "versionCode": 15,
  "versionName": "1.0.14",
  "apkUrl": "https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases/download/v1.0.14/app-release.apk",
  "releaseNotes": "..."
}
```

## GitHub Workflows

### APK Build Workflow (.github/workflows/build-apk.yml)

Automatically builds APK on every push:
1. Set up Flutter
2. Run `flutter build apk --release`
3. Upload APK as artifact

### Release Workflow (.github/workflows/release-apk.yml)

Creates release on tag:
1. Triggered by: `git tag v1.0.14`
2. Builds APK
3. Creates GitHub release
4. Uploads APK to release

## Testing

### Manual Testing

```bash
# Backend
curl -X POST http://localhost:3000/api/nature \
  -F "image=@plant.jpg"

# Mobile
flutter run

# Web
Open http://localhost:3000 in browser
```

### Unit Tests

```bash
# Backend
npm test

# Mobile
cd mobile_app
flutter test
```

## Deployment

### Backend Deployment
```bash
# Deploy to Heroku (example)
heroku login
heroku create app-name
git push heroku main
```

### Mobile Deployment
```bash
# Create release
git tag v1.0.14
git push origin v1.0.14

# GitHub Actions builds & creates release automatically
# Check: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases
```

## Common Tasks

### Add New Feature
1. Create feature branch: `git checkout -b feature/my-feature`
2. Modify backend/frontend/mobile
3. Test thoroughly
4. Create PR
5. After review: Merge to main
6. Create release tag
7. Update app-version.json
8. Release notes on GitHub

### Update Prompts
1. Edit `prompts.js`
2. Test with sample image
3. Commit & push
4. No app rebuild needed (uses latest prompts)

### Fix Bug
1. Create bugfix branch: `git checkout -b fix/bug-name`
2. Fix code
3. Test fix
4. Create PR
5. After review: Merge to main

### Create Release
```bash
# Assuming changes already committed
git tag v1.0.15
git push origin v1.0.15

# GitHub Actions triggers build
# Check releases page for APK

# Update app-version.json with new URL
```

## Useful Links

- 📚 Documentation: See docs/ folder
- 🐛 Issues: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/issues
- 💬 Discussions: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/discussions
- 📦 Releases: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases

## Debugging

### Backend Debug
```bash
# Enable detailed logs
LOG_LEVEL=debug npm start

# VSCode debugger
npm run dev:debug
```

### Mobile Debug
```bash
# Flutter debug build
flutter run

# With verbose output
flutter run -v

# VSCode debugger attached
```

### Web Debug
- Open DevTools: F12
- Console, Network, Storage tabs

## Code Style

- **JavaScript**: ESLint (see .eslintrc)
- **Dart**: Dart formatter (flutter format)
- **Commits**: Conventional commits (feat:, fix:, docs:)

## Contributing

See CONTRIBUTING.md for guidelines

---

**Version**: v1.0.14
**Last Updated**: December 7, 2026
