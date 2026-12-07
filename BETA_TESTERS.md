# Beta Testers Guide - v1.0.14

## Welcome, Beta Tester! 👋

Cảm ơn bạn đã giúp kiểm tra v1.0.14! Hướng dẫn này giúp bạn báo cáo bug hiệu quả.

## Installation

1. Download `app-release.apk` from GitHub release
2. Install on Android phone (allow unknown sources)
3. Grant permissions when asked
4. Start testing!

## What to Test

### 🌿 Nature Mode v2.0

**Test Cases:**
1. ✅ Scan common plants (Lá, hoa, quả)
2. ✅ Check toxicity % (should be 0-100%)
3. ✅ Verify medicinal uses list
4. ✅ Check recipe suggestions
5. ✅ Read safety warnings
6. ✅ Verify color-coded display

**Sample Plants to Test:**
- Lá đu đủ (Papaya) - Should be Safe (0%)
- Lá trà (Tea leaf) - Should be Safe (0%)
- Cây sâm banh (Hemlock) - Should be Deadly (95%+)
- Hoa hồng (Rose) - Should be Safe (0%)

**Test Quality:**
- Take clear photos (good lighting)
- Try blurry photos (should still work)
- Try partial photos (should warn if incomplete)
- Try non-plant objects (should reject)

### 📚 Study Mode v2.0

**Test Cases:**
1. ✅ Scan math homework (arithmetic, algebra, geometry)
2. ✅ Verify grade % accuracy
3. ✅ Check per-question grading
4. ✅ Read solution explanations
5. ✅ Verify mistake locations
6. ✅ Check SVG visualizations

**Sample Problems to Test:**
- Simple math (2+2=?, 10-5=?)
- Equations (x+5=10, solve for x)
- Geometry (area of triangle, etc.)
- Physics problems (force, motion)
- Multiple choice questions

**Test Quality:**
- Handwritten homework
- Typed/printed homework
- With diagrams
- Without diagrams
- Messy handwriting
- Clear handwriting

### 🎨 UI/UX

**Test Cases:**
1. ✅ App starts without crashes
2. ✅ Buttons responsive
3. ✅ Colors display correctly
4. ✅ Text readable
5. ✅ Results display properly
6. ✅ No glitches/freezes

## Bug Report Template

When you find a bug, report it with:

```
Title: [SHORT BUG TITLE]

Type: Critical / High / Medium / Low

Reproduction Steps:
1. ...
2. ...
3. ...

Expected Result:
...

Actual Result:
...

Screenshots:
(Attach image if possible)

Device:
- Phone model: (e.g., Samsung S21)
- Android version: (e.g., Android 12)
- App version: v1.0.14

Additional Notes:
...
```

## Common Issues to Check

| Issue | What to Report |
|-------|----------------|
| App crashes | When, what triggered it, error message |
| Wrong result | Photo, expected vs actual result |
| Slow response | Internet speed, photo quality, timing |
| Unclear display | Screenshot, device type |
| Feature not working | Steps to reproduce |

## Performance Metrics to Note

**Response Time:**
- Nature Mode: Should be 2-5 seconds
- Study Mode: Should be 3-8 seconds
- Longer = potential bug

**Accuracy:**
- Nature Mode: 90%+ for common plants
- Study Mode: 85%+ for clear photos
- Much lower = potential bug

**Stability:**
- No crashes in 10+ scans
- Memory doesn't grow too large
- Battery drain reasonable

## How to Report Bugs

### Via GitHub (Preferred)
1. Go to: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/issues
2. Click "New Issue"
3. Fill in template above
4. Include screenshots
5. Submit!

### Direct Contact
- Email: [contact email]
- WhatsApp: [contact number]
- Telegram: [handle]

## Bonus Testing

### Advanced Tests (Optional)
- Test on different Android versions (8, 9, 10, 11, 12, 13)
- Test on different phone brands (Samsung, Xiaomi, Apple, etc.)
- Test with different internet speeds (WiFi, 4G, 3G)
- Test with VPN enabled/disabled
- Test with low storage space
- Test with low memory
- Test with app permissions revoked

### Edge Cases (Optional)
- Very large images (5+ MB)
- Very small images (< 1 MB)
- Poor lighting photos
- Upside-down photos
- Rotated photos
- Very zoomed-in photos
- Very zoomed-out photos

## Feedback

**What We Want to Know:**
- ✅ Does it work?
- ✅ Is it fast enough?
- ✅ Is it accurate?
- ✅ Is UI clear?
- ✅ Any crashes?
- ✅ What would improve it?

**Feedback Format:**
```
Feature: [Nature/Study Mode]
Rating: [1-5 stars]
Works?: [Yes/No]
Speed: [Fast/Normal/Slow]
Accuracy: [High/Medium/Low]
UI: [Great/Good/Poor]
Bugs: [Yes/No - describe]
Suggestions: [What would improve?]
```

## Timeline

- **Report Period**: Until [DATE]
- **Fix Period**: [DATE] to [DATE]
- **v1.0.15 Release**: [DATE]

## Rewards

For thorough testing:
- ✅ Credit in CONTRIBUTORS.md
- ✅ Early access to new features
- ✅ Direct contact with developer
- ✅ Feature suggestions considered
- 🎁 Special thank you!

## FAQ for Testers

**Q: Can I share the APK?**  
A: Please don't - it's beta. Direct people to GitHub release.

**Q: Will it crash my phone?**  
A: No, it's just a beta app. Safe to test!

**Q: What if I break it?**  
A: Impossible! Just uninstall & try again.

**Q: How many bugs do you expect?**  
A: 0-5 based on our testing. Help us find them!

**Q: Will I get paid?**  
A: This is volunteer testing. We appreciate your help!

---

**Thank You for Testing! 🙏**

Your feedback makes v1.0.14 better for everyone!

Report bugs early & often - that's how quality apps are made.

Happy Testing! 🚀
