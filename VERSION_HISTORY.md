# Version History - AI NHAN DIEN PTK

## v1.0.14 (Build 15) - December 7, 2026 🌿📚
**Status**: Released  
**Type**: Major Feature Release

### Nature Mode v2.0 ✨
#### New Features
- **Full Plant Analysis**: Complete botanical information
  - Vietnamese & Latin scientific names
  - Detailed morphological description
  - Habitat & distribution information
  
- **Toxicity Assessment** ⚠️
  - Toxicity percentage (0-100%)
  - Specific toxic compounds identified
  - Severity classification (Safe / Caution / Toxic / Deadly)
  - Color-coded display for quick identification
  
- **Medicinal Uses** 💊
  - List of treatable diseases
  - Active medicinal compounds
  - Preparation methods
  - Dosage recommendations (traditional)
  - Scientific research references
  
- **Culinary Guide** 🍽️
  - Edible parts identification
  - Preparation methods
  - Traditional & modern recipes (2-5 suggestions)
  - Nutritional information
  - Food safety warnings
  
- **Safety Information** 🛡️
  - Contraindications
  - Potential allergies
  - Drug interactions
  - Pregnancy/lactation warnings
  - Side effects documentation

#### UI/UX Improvements
- Beautiful card-based layout
- Color-coded status (🟢 Safe / 🟡 Caution / 🟠 Toxic / 🔴 Deadly)
- Rich text formatting with icons
- Mobile-optimized display
- Quick-scan information hierarchy

### Study Mode v2.0 ✨
#### New Features
- **Automatic Grading** 📊
  - Percentage correct calculation
  - Per-question grading status
  - Overall performance metrics
  - Statistical breakdown
  
- **Detailed Solutions** 📝
  - Step-by-step solution breakdown
  - Formula explanations
  - Mathematical notation rendering
  - Clear work-through process
  
- **Mistake Analysis** 🔍
  - Exact location of errors (sai ở đâu?)
  - Error type classification
  - Common mistake patterns
  - Learning suggestions
  
- **Visualizations** 📈
  - SVG-generated graphs
  - Function plot rendering
  - Geometry diagram illustrations
  - Data visualization charts
  - Scientific notation support
  
- **Knowledge Base** 📚
  - Concept explanations
  - Rule references
  - Formula database
  - Example problems
  - Practice suggestions

#### Supported Subjects
- Mathematics (Algebra, Geometry, Calculus, Statistics)
- Physics (Mechanics, Thermodynamics, Optics, Modern Physics)
- Chemistry (Organic, Inorganic, Physical Chemistry)
- Biology (Botany, Zoology, Genetics, Ecology)
- Literature (Analysis, Grammar, Composition)

#### UI/UX Improvements
- Clean, organized results display
- Color-coded answer status (✅ Correct / ❌ Wrong / ⏳ Unsolved)
- Progress visualization
- Expandable solution details
- Mobile-friendly formatting

### Technical Improvements
- ✅ Optimized prompts for better accuracy
- ✅ Faster response times
- ✅ Better error handling
- ✅ Improved image recognition
- ✅ Enhanced language support (Vietnamese/English)
- ✅ Reduced app size (tree-shaken icons -99.8%)

### Mobile App
- **Platform**: Android (iOS coming soon)
- **Min SDK**: Android 9+
- **Build**: 15
- **Size**: ~30-40 MB
- **Performance**: Optimized for all devices

### Auto-Update System
- Daily update checks
- User notifications for new versions
- Direct download from GitHub releases
- One-tap installation
- Transparent update history

### Bug Fixes
- Fixed typo in natural compound names
- Corrected toxicity percentages
- Improved solution step parsing
- Better SVG rendering
- Fixed language switching

### Known Issues
- None reported

### Dependencies Updated
```json
{
  "flutter": "3.47.4",
  "dart": "3.5.4",
  "google_mlkit_object_detection": "latest",
  "google_mlkit_text_recognition": "latest",
  "flutter_tts": "latest",
  "speech_to_text": "latest"
}
```

### File Changes Summary
- **server.js**: +250 lines (Nature v2.0 & Study v2.0 endpoints)
- **prompts.js**: +224 lines (Optimized AI prompts)
- **nature-study-ui.js**: +327 lines (New UI components)
- **pubspec.yaml**: Updated dependencies
- **app-version.json**: Updated to v1.0.14, Build 15

### Installation
1. Download `app-release.apk` from GitHub releases
2. Transfer to Android phone
3. Open APK file and install
4. Grant permissions when prompted
5. Start using!

### Breaking Changes
None - Full backward compatibility maintained

---

## v1.0.13 (Build 14) - October 2026
**Status**: Stable  
**Type**: Maintenance Release

### Features
- Initial Nature Mode (v1.0)
- Initial Study Mode (v1.0)
- KWS + ASR integration
- Object detection
- Text recognition

### Mobile App
- Android APK first release
- Auto-update system setup
- Basic UI implementation

---

## v1.0.0 - Initial Release
- Concept validation
- Basic nature recognition
- Basic homework grading

---

## Roadmap - Future Versions

### v1.1.0 (Planned)
- [ ] iOS app release
- [ ] Advanced AI models
- [ ] Offline mode
- [ ] User accounts & history
- [ ] Social sharing

### v1.2.0 (Planned)
- [ ] Language packs
- [ ] Custom categories
- [ ] Export to PDF
- [ ] API for third-party apps

### v2.0.0 (Planned)
- [ ] Web version
- [ ] Desktop version
- [ ] Cloud synchronization
- [ ] Advanced analytics

---

**Latest**: v1.0.14 Build 15 (December 7, 2026)
