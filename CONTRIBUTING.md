# 🤝 Contributing to AI NHAN DIEN PTK

Thank you for your interest in contributing! This document provides guidelines for contributing.

## 📋 Table of Contents
- [Getting Started](#getting-started)
- [Development Setup](#development-setup)
- [Coding Standards](#coding-standards)
- [Testing](#testing)
- [Commit Guidelines](#commit-guidelines)
- [Pull Request Process](#pull-request-process)
- [Reporting Issues](#reporting-issues)

---

## 🚀 Getting Started

1. **Fork the repository**
   ```bash
   # Click "Fork" button on GitHub
   ```

2. **Clone your fork**
   ```bash
   git clone https://github.com/YOUR-USERNAME/AI-NHAN-DIEN-PTK.git
   cd AI-NHAN-DIEN-PTK
   ```

3. **Add upstream remote**
   ```bash
   git remote add upstream https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK.git
   ```

4. **Create a feature branch**
   ```bash
   git checkout -b feature/your-feature-name
   ```

---

## 🔧 Development Setup

### Backend (Node.js)

**Prerequisites:**
- Node.js 20+
- npm or yarn

**Setup:**
```bash
# Install dependencies
npm install

# Create .env file
cp .env.example .env

# Add your API keys
# GEMINI_API_KEY=your-key
# GROQ_API_KEY=your-key

# Start development server
npm start
# or with auto-reload
npm install -g nodemon
nodemon server.js
```

**Run tests:**
```bash
npm test
```

### Frontend (HTML/CSS/JS)

No build step required! Just open `public/index.html` in browser:
```bash
# Simple HTTP server
python -m http.server 3000
# or
npx serve public
```

Access at http://localhost:3000

### Mobile (Flutter)

**Prerequisites:**
- Flutter 3.13+ 
- Android SDK or Xcode (for iOS)

**Setup:**
```bash
cd mobile_app

# Get dependencies
flutter pub get

# Run on emulator/device
flutter run -v

# Build APK
flutter build apk --release
```

---

## 📝 Coding Standards

### JavaScript

**Style:**
- Use `const` by default, `let` if needed, avoid `var`
- Use arrow functions: `() => {}`
- Use template literals: `` `text ${var}` ``
- Use const for objects/arrays: const obj = {}

**Naming:**
- Functions: `camelCase()` → `analyzeImage()`
- Constants: `UPPER_SNAKE_CASE` → `MAX_BODY_BYTES`
- Classes/Constructors: `PascalCase` → `AnalysisResult`
- Private members: `_prefix` → `_privateMethod()`

**Comments:**
```javascript
/**
 * Analyzes image and returns objects detected
 * @param {string} imageBase64 - Base64 encoded image
 * @param {object} options - Analysis options
 * @returns {Promise<AnalysisResult>}
 */
async function analyzeImage(imageBase64, options) {
  // Implementation
}
```

**Error Handling:**
```javascript
try {
  const result = await analyzeImage(img);
  return result;
} catch (error) {
  console.error('Analysis failed:', error.message);
  throw Object.assign(
    new Error('Analysis failed'),
    { statusCode: 500, originalError: error }
  );
}
```

### Dart (Flutter)

**Style:**
- Follow [Flutter Effective Dart](https://dart.dev/guides/language/effective-dart)
- Use `final` by default
- Use `const` for compile-time constants
- Use meaningful variable names

**Example:**
```dart
/// Analyzes plant image and returns plant info
Future<PlantInfo> analyzePlant(File imageFile) async {
  final imageBytes = await imageFile.readAsBytes();
  final base64Image = base64Encode(imageBytes);
  
  try {
    final response = await http.post(
      Uri.parse('$apiUrl/api/analyze'),
      body: jsonEncode({
        'imageBase64': base64Image,
        'domainMode': 'nature',
      }),
    );
    
    return PlantInfo.fromJson(jsonDecode(response.body));
  } catch (e) {
    throw AnalysisException('Failed to analyze plant: $e');
  }
}
```

### HTML/CSS

**Structure:**
```html
<!-- Use semantic HTML -->
<main class="container">
  <section class="result-section">
    <h2>Results</h2>
    <article class="result-card">
      <!-- Content -->
    </article>
  </section>
</main>
```

**CSS Classes:**
- Use BEM naming: `.result-card__title`, `.result-card--highlighted`
- Use CSS variables: `var(--color-primary)`
- Group related styles
- Comment sections

```css
/* Layout */
.container {
  display: grid;
  gap: var(--spacing-md);
}

/* Typography */
.result-card__title {
  font-size: 1.25rem;
  font-weight: bold;
  color: var(--color-text-primary);
}

/* Interactive */
.result-card--highlighted {
  background-color: var(--color-highlight);
  border-left: 4px solid var(--color-accent);
}
```

---

## 🧪 Testing

### Add Tests

Place tests near the code being tested:
```
├── server.js              # Main code
├── server.test.js         # Tests
├── public/
│   ├── app.js            # Frontend code
│   └── app.test.js       # Frontend tests (if added)
```

### Run Tests
```bash
npm test                   # Run all tests
npm test -- --grep "test name"  # Run specific test
npm run test:watch        # Watch mode
```

### Test Example
```javascript
test('POST /api/analyze validates missing imageBase64', async () => {
  const response = await fetch('http://localhost:3000/api/analyze', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ mimeType: 'image/jpeg' }),
  });
  
  assert.equal(response.status, 400);
  const body = await response.json();
  assert.match(body.message, /imageBase64 required/i);
});
```

**Test Requirements:**
- Write tests for new features
- Ensure all tests pass before PR
- Minimum 80% code coverage preferred

---

## 📌 Commit Guidelines

**Format:**
```
<type>(<scope>): <subject>

<body>

<footer>
```

**Types:**
- `feat`: New feature (Nature mode improvement)
- `fix`: Bug fix (Fix camera permission issue)
- `docs`: Documentation (Add FEATURES.md)
- `style`: Code style (Format code, refactor)
- `perf`: Performance improvement (Optimize JSON parsing)
- `test`: Tests (Add test for analysis)
- `chore`: Build/tooling (Update dependencies)

**Examples:**
```bash
# Good
git commit -m "feat(nature): add toxicity percentage display

- Show toxicity % (0-100%)
- Add color-coded warnings
- Display toxic compound name

Fixes #123"

# Good
git commit -m "fix(study): correct gradeStatus normalization

Previously gradeStatus was not validated, now:
- Accept only: correct, wrong, solved, none
- Default invalid values to 'none'

Fixes #456"

# Good
git commit -m "docs: add FEATURES.md with Nature & Study mode details"

# Bad
git commit -m "update stuff"
git commit -m "fix bug"
```

---

## 🔄 Pull Request Process

### Before Creating PR

1. **Update your branch with latest main**
   ```bash
   git fetch upstream
   git rebase upstream/main
   ```

2. **Run tests**
   ```bash
   npm test
   ```

3. **Build & verify (if applicable)**
   ```bash
   # For backend changes
   npm start  # Test locally
   
   # For mobile changes
   flutter test
   ```

4. **Check code quality**
   - Follow coding standards above
   - No console.log() left for debugging
   - No hardcoded values
   - Add comments for complex logic

### Create PR

1. **Push to your fork**
   ```bash
   git push origin feature/your-feature-name
   ```

2. **Create Pull Request on GitHub**
   - Click "Compare & pull request"
   - Use template below:

```markdown
## Description
Brief description of what this PR does

## Type of Change
- [ ] Bug fix (fixes #123)
- [ ] New feature (feature request #123)
- [ ] Breaking change (requires version bump)
- [ ] Documentation update

## Changes Made
- Change 1
- Change 2
- Change 3

## Testing Done
- [ ] Tested locally
- [ ] All tests pass
- [ ] No new warnings
- [ ] Browser compatibility checked (if frontend)

## Screenshots (if applicable)
Add screenshots for UI changes

## Checklist
- [ ] My code follows coding standards
- [ ] I've updated documentation
- [ ] I've added tests for new features
- [ ] No breaking changes
- [ ] I've tested thoroughly
```

### During Review

- Respond to feedback professionally
- Ask for clarification if unclear
- Push updates to same branch (auto-updates PR)
- Keep discussion focused & constructive

### After Approval

- Maintainer will merge
- Branch will be deleted
- Featured on CHANGELOG

---

## 🐛 Reporting Issues

### Before Creating Issue

- Search existing issues first
- Check [CHANGELOG.md](CHANGELOG.md) for known issues
- Verify you're using latest version

### Create Issue

**Title:** Be specific
```
✅ Camera not working on iPhone Safari
❌ bug in app
```

**Description Template:**
```markdown
## Description
Clear description of the problem

## Steps to Reproduce
1. Step 1
2. Step 2
3. Step 3

## Expected Behavior
What should happen

## Actual Behavior
What actually happens

## Environment
- Device: iPhone 12
- Browser: Safari 15
- OS: iOS 15.6
- App Version: 1.0.14

## Logs/Screenshots
Paste error logs or screenshots

## Additional Context
Any other info that might help
```

---

## 📚 Resources

### Documentation
- [README.md](README.md) - Project overview
- [FEATURES.md](FEATURES.md) - Feature documentation
- [DEPLOYMENT.md](DEPLOYMENT.md) - Deployment guide
- [CHANGELOG.md](CHANGELOG.md) - Version history

### External Resources
- [Google Gemini API Docs](https://ai.google.dev)
- [Groq API Docs](https://console.groq.com/docs)
- [Flutter Docs](https://flutter.dev/docs)
- [Node.js Best Practices](https://nodejs.org/en/docs/guides)

---

## 💬 Questions?

- 💬 Ask in GitHub Discussions
- 📧 Email: [contact info if available]
- 🐛 Report issues: Create GitHub Issue

---

## 📜 License

By contributing, you agree your contributions are under the MIT License.

---

## 🙏 Thank You!

Your contributions help make this project better for everyone. We appreciate your time and effort!

**Happy coding! 🎉**
