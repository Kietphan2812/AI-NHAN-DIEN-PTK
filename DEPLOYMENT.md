# 🚀 Hướng Dẫn Deploy AI NHAN DIEN PTK

## 📋 Tùy Chọn Deploy

### 1️⃣ Deploy trên Vercel (Recommended ⭐)
Vercel là best choice vì:
- ✅ Free tier (5GB bandwidth/tháng)
- ✅ Auto HTTPS
- ✅ Serverless functions (Node.js)
- ✅ Auto-deploy từ GitHub
- ✅ Environment variables UI
- ✅ Fast CDN worldwide

**Các bước:**

1. **Cài Vercel CLI**
```bash
npm install -g vercel
```

2. **Login vào Vercel**
```bash
vercel login
```

3. **Deploy từ project root**
```bash
vercel --env GEMINI_API_KEY=your-key GROQ_API_KEY=your-key
```

4. **Verify deployment**
- Vercel sẽ cho URL: `https://ai-scanner.vercel.app`
- Test tại URL đó

5. **Setup auto-deploy**
- Link GitHub repo với Vercel tại dashboard
- Mỗi lần push → auto deploy

---

### 2️⃣ Deploy trên Render.com
Render cũng tốt, có free tier:

1. **Tạo account tại** https://render.com

2. **Create New** → **Web Service**

3. **Connect GitHub repo**
- Authorize Render access GitHub
- Select repo `AI-NHAN-DIEN-PTK`

4. **Configure:**
- **Name**: `ai-scanner`
- **Environment**: Node
- **Build Command**: `npm install`
- **Start Command**: `node server.js`
- **Region**: Singapore (gần VN nhất)

5. **Add Environment Variables**
- Dashboard → Settings → Environment
- Thêm:
  ```
  GEMINI_API_KEY=your-key
  GROQ_API_KEY=your-key
  ```

6. **Deploy**
- Click "Create Web Service"
- Chờ 5-10 phút build xong
- Render sẽ cho URL: `https://ai-scanner.onrender.com`

**Lưu ý:** Free tier trên Render sẽ sleep sau 15 phút inactivity. Nếu muốn always-on, upgrade lên Paid plan ($7/month).

---

### 3️⃣ Deploy trên Railway
Railway có free $5/month credit:

1. **Sign up tại** https://railway.app

2. **New Project** → **Deploy from GitHub**

3. **Select repo** `AI-NHAN-DIEN-PTK`

4. **Configure:**
   - Railway auto-detects Node.js
   - Set environment variables:
     ```
     GEMINI_API_KEY=your-key
     GROQ_API_KEY=your-key
     ```

5. **Deploy**
   - Click Deploy
   - Railway sẽ build & run server
   - URL: `https://your-project.up.railway.app`

---

### 4️⃣ Deploy trên Heroku (Cũ, không recommend)
⚠️ **Lưu ý**: Heroku free tier ended Nov 2022. Giờ chỉ có Paid plans ($5+/month).

---

### 5️⃣ Deploy trên Docker + Cloud Run (GCP)
Cho those muốn advanced setup:

1. **Create Dockerfile** (nếu chưa có):
```dockerfile
FROM node:20-alpine
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
EXPOSE 3000
CMD ["node", "server.js"]
```

2. **Build Docker image**
```bash
docker build -t ai-scanner .
```

3. **Push to Google Cloud Run**
```bash
gcloud run deploy ai-scanner \
  --source . \
  --platform managed \
  --region asia-southeast1 \
  --allow-unauthenticated
```

4. **Set environment variables**
```bash
gcloud run update ai-scanner \
  --set-env-vars GEMINI_API_KEY=xxx,GROQ_API_KEY=xxx
```

---

## 🔐 API Key Management

### Best Practices

**🚫 KHÔNG làm:**
- ❌ Commit `.env` file với keys
- ❌ Hardcode API keys trong code
- ❌ Share keys trên GitHub
- ❌ Use same key cho dev & prod

**✅ Làm:**
- ✅ Use `.env` file (add to `.gitignore`)
- ✅ Set environment variables trên platform deploy
- ✅ Rotate keys định kỳ
- ✅ Use separate keys cho dev/test/prod
- ✅ Restrict API key usage tại Google Cloud

### Restrict API Keys (Google)

1. **Go to** [Google Cloud Console](https://console.cloud.google.com)
2. **APIs & Services** → **Credentials**
3. **Click on your Gemini API key**
4. **Restrict key usage:**
   - **API restrictions**: Select "Generative Language API"
   - **Application restrictions**: 
     - Select "HTTP referrers (web sites)"
     - Add: `*.vercel.app`, `*.render.com`, `localhost:3000`
   - **Click Save**

### Get Free API Keys

**Google Gemini:**
1. Go to https://aistudio.google.com
2. Click "Get API key"
3. Create new project (if needed)
4. Copy key

**Groq (Optional):**
1. Go to https://console.groq.com
2. Sign up
3. Create API key
4. Copy key

---

## 📱 Mobile App Deployment

### APK Build & Release

**Prerequisites:**
- Flutter installed: https://flutter.dev/docs/get-started/install
- Android SDK or Android Studio
- Keystore for signing APK

**Build APK:**
```bash
cd mobile_app
flutter build apk --release
```

APK location: `mobile_app/build/app/outputs/flutter-app/release/app-release.apk`

**Release to GitHub:**
1. Go to GitHub Repo
2. **Releases** → **Create a new release**
3. **Tag version**: `v1.0.14`
4. **Title**: "Release v1.0.14"
5. **Upload**: Drag & drop `app-release.apk`
6. **Publish release**

**Auto-update in app:**
- App checks `app-version.json` daily
- If `versionCode` > current → Show update notification
- User taps → Downloads latest APK from GitHub

---

## ✅ Post-Deployment Checklist

After deploying to production:

- [ ] **Test camera functionality** (mobile browser)
  - Open app on mobile
  - Click "Bật Camera"
  - Grant camera permission
  - Capture image

- [ ] **Test API endpoints**
  ```bash
  curl https://your-domain.com/api/health
  # Should return: {"ok":true,"hasServerApiKey":true,"model":"gemini-..."}
  
  curl https://your-domain.com/api/app-version
  # Should return version info
  ```

- [ ] **Test image analysis**
  - Use demo mode: Send image to `/api/analyze` with `demoMode: true`
  - Check response format

- [ ] **Test PWA installation**
  - Open on mobile browser
  - Should see "Install" prompt
  - Tap → App installs to home screen

- [ ] **Monitor performance**
  - Check response time: Should be < 5 seconds
  - Check error rates: Should be near 0%
  - Check API quota usage

- [ ] **Setup error logging**
  - Use Sentry, LogRocket, or similar
  - Monitor for 403/401 auth errors
  - Monitor for timeouts

- [ ] **Test auto-update (mobile app)**
  - Update `app-version.json` versionCode
  - Open mobile app
  - Should see update notification

---

## 🐛 Troubleshooting

### "Camera not working on mobile"
**Solution:** Ensure HTTPS is used or accessing from localhost
```
✅ Works: https://your-domain.com
✅ Works: http://localhost:3000
❌ Fails: http://192.168.x.x:3000 (if not localhost)
```

### "API key returns 403 Unauthorized"
**Solution:** Check API key & usage restrictions
```bash
# Test with curl
curl -H "Authorization: Bearer YOUR_KEY" \
  "https://generativelanguage.googleapis.com/v1/models/gemini-pro:generateContent"
```

### "502 Bad Gateway"
**Solution:** 
1. Check if Node process is running
2. Check error logs
3. Restart server on deployment platform

### "CORS error"
**Solution:** Add CORS headers to server.js
```javascript
res.setHeader('Access-Control-Allow-Origin', '*');
res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
```

### "Slow response time"
**Solution:**
1. Check image size (should be < 8MB)
2. Enable fast mode: `fastMode: true`
3. Use lower resolution: `MAX_IMAGE_DIM = 640`
4. Scale up server resources if on paid tier

---

## 📊 Monitoring & Logging

### Essential Logs to Track
```javascript
// Add to server.js
console.log(`[${new Date().toISOString()}] POST /api/analyze - Mode: ${mode}, Domain: ${domainMode}, Size: ${imgSize}B`);
console.log(`[SUCCESS] Response time: ${Date.now() - startTime}ms`);
console.log(`[ERROR] API Error: ${error.message}, Status: ${error.status}`);
```

### Metrics to Monitor
- **Response Time**: Target < 3 seconds
- **Error Rate**: Target < 1%
- **API Quota**: Track remaining quota
- **Model Fallback**: Count how often fallback triggered
- **Cache Hit Rate**: For repeated images

### Logging Services (Optional)
- **Sentry**: https://sentry.io (error tracking)
- **LogRocket**: https://logrocket.com (session replay)
- **Datadog**: https://datadog.com (comprehensive monitoring)

---

## 💰 Cost Estimation

### Free Tier (Monthly)
- **Vercel**: $0 (5GB bandwidth, 100GB function invocations)
- **Render.com**: $0 (auto-sleeps after 15min inactivity)
- **Railway**: $0 ($5/month free credit)
- **Google Gemini**: 60 requests/min free tier
- **Groq**: Free tier (but limited)
- **Total**: ~$0

### Paid Tier (Monthly)
- **Vercel Pro**: $20/month
- **Render**: $7/month minimum
- **Railway**: $5-15/month per month
- **Google Cloud**: Variable (usually $0.0075 per request)
- **Groq**: Free for most use cases
- **Total**: $30-50/month

---

## 🔄 CI/CD Pipeline

GitHub Actions workflow already configured in `.github/workflows/`:
- `build-apk.yml`: Auto-build APK on push
- `release-apk.yml`: Auto-release APK on tag

To trigger:
```bash
git tag v1.0.15
git push origin v1.0.15
# GitHub Actions auto-builds & releases APK
```

---

## 📚 Additional Resources

- [Vercel Deployment Guide](https://vercel.com/docs)
- [Render Deployment Guide](https://render.com/docs)
- [Google Cloud Run Guide](https://cloud.google.com/run/docs)
- [Flutter Release Guide](https://flutter.dev/docs/deployment/android)
- [GitHub Actions Guide](https://docs.github.com/en/actions)

---

**Recommended Setup**: Vercel (Backend) + GitHub Releases (Mobile APK)  
**Estimated Setup Time**: 15-30 minutes  
**Cost**: Free-tier recommended for hobby projects
