# 🌿📚 AI NHAN DIEN PTK - Features v1.0.14

## 🌿 Nature Mode (Chế độ Thực vật & Thực phẩm)

### Mô tả
Quét cây cối, hoa, quả, trái cây, hạt, rau củ, nấm, thảo dược, thực phẩm, động vật để nhận diện chi tiết.

### Thông tin chi tiết được hiển thị:

#### 1. **Nhận diện & Phân loại**
- 🌿 Tên cây tiếng Việt + tên khoa học Latin
- 📂 Danh mục cụ thể (VD: "Cây ăn quả & Dược liệu", "Rau lá xanh")
- ✅ Độ chính xác nhận diện (90-100%)

#### 2. **Thông tin Độc tính** ⚠️
- 🧪 Mức độ độc tính %: 0-100% (0 = an toàn, 100 = chết người)
- ☠️ Hoạt chất gây độc (Toxin Name): Abrin, Amatoxin, Alkaloid, v.v.
- 🔴 **Cảnh báo ĐỘ TỐ CHẾT NGƯỜI** nếu độc tính cao

**Ví dụ:**
```
Hạt cam thảo dây (Abrus precatorius)
├─ Mức độ độc: 98%
├─ Hoạt chất: Abrin
└─ ⚠️ CẢNH BÁO: TUYỆT ĐỐI KHÔNG ĂN — Độc tố chết người
```

#### 3. **Hoạt Chất Chính**
- 🧬 Liệt kê hợp chất dinh dưỡng hoặc độc tố
- VD: Papain, Vitamin A, C, E, Flavonoid, Calcium

#### 4. **Công Dụng & Lợi Ích**
- 💡 Liệt kê 2-4 công dụng chính (tiêu hóa, giảm ho, giảm viêm, v.v.)
- 🎯 Tối ưu cho mobile display

#### 5. **Dùng Làm Thuốc** 💊
- 🏥 Danh sách bệnh có thể chữa (nếu medicinal = true)
- 🌿 Bộ phận dùng: Lá, quả, hoa, rễ, hạt
- 💊 Liều lượng an toàn gợi ý

#### 6. **Ẩm Thực & Công Thức** 👨‍🍳
- 🍲 Danh sách 2-5 món ăn gợi ý
- 👨‍🍳 Hướng dẫn chế biến chi tiết:
  - Cách rửa & sơ chế
  - Cách nấu (thời gian, nhiệt độ)
  - Nêm gia vị & lưu ý

#### 7. **Thông Tin Chuyên Sâu** 🔬
- 🔬 Giá trị dinh dưỡng hoặc dược tính
- 🌱 Cách nhận diện thực vật
- 🧪 Hoạt chất & cơ chế tác dụng

#### 8. **Cảnh Báo & Chống Chỉ Định** ⚠️
- 🤰 Chống chỉ định: Phụ nữ mang thai, trẻ nhỏ dưới 2 tuổi
- 🚫 Dị ứng hoặc chứng chế
- 💊 Tương tác thuốc: Warfarin, Aspirin, v.v.
- 🔴 **Cảnh báo độc tố (nếu deadly)**

### Ví dụ hiển thị Nature Mode:

```
🌿 Lá đu đủ (Carica papaya)
━━━━━━━━━━━━━━━━━━━━━━━━━
✅ An toàn | 0% độc tính

📋 Danh mục: Cây ăn quả & Dược liệu
✅ Độ chính xác: 97%

🧬 Hoạt chất chính:
   Papain, Carpain, Flavonoid, Vitamin A, C, E

💡 Công dụng:
   • Hỗ trợ tiêu hóa, giảm đầy hơi
   • Giảm ho, tiêu đờm
   • Giúp vết thương lành nhanh hơn

👨‍🍳 Cách ăn:
   1. Rửa sạch lá bằng nước mát
   2. Nấu canh, luộc hoặc xào lửa nhỏ 5-10 phút
   3. Nêm gia vị: Muối, hành, tỏi

🍽️ Món ăn gợi ý:
   • Canh lá đu đủ + thịt gà
   • Xào lá đu đủ + tỏi, dầu cọ
   • Nước ép lá đu đủ sáng + tối

⚠️ Lưu ý:
   • Phụ nữ mang thai nên kiêng
   • Trẻ dưới 1 tuổi không ăn
```

---

## 📚 Study Mode (Chế độ Học tập & Giải bài)

### Mô tả
Quét bài tập, đề thi, câu hỏi để AI chấm điểm, giải chi tiết, và hiển thị sai lỗi rõ ràng.

### Thông tin được hiển thị:

#### 1. **Điểm Số Tổng Hợp**
- 📊 **Phần trăm chính xác**: VD 75%, 92%
- 📈 **Thống kê**: ✅ 7 đúng / ❌ 3 sai / ⏳ 2 chưa làm
- 🏅 **Nhận xét**: "⭐ Xuất sắc!" (80+%), "👍 Khá tốt!" (60-79%), "📚 Cần cố gắng thêm!" (<60%)

#### 2. **Chi tiết từng câu hỏi**

Với **mỗi câu**, hiển thị:

**A. Thông tin cơ bản:**
- 📋 Nhãn câu: "Câu 1", "Bài 2a", "(3)"
- 📂 Môn học: Toán, Lý, Hóa, Tiếng Anh, v.v.
- ✅ Độ chính xác: 90-100%

**B. Đề bài gốc:**
```
📋 ĐỀ BÀI
━━━━━━━━━
Cân bằng phương trình hóa học:
Fe + HCl → FeCl + H₂
```

**C. So sánh đáp án:**
```
👤 Đáp án của em         ✅ Đáp án đúng
Fe + HCl → FeCl + H₂      Fe + 2HCl → FeCl₂ + H₂
```

**D. Chấm điểm & Giải thích:**
- ✅ **CORRECT** (xanh): "Chính xác. Quy tắc cân bằng phương trình..."
- ❌ **WRONG** (đỏ): "Sai hệ số: Phương trình cân bằng là Fe + 2HCl → FeCl₂ + H₂, không phải Fe + HCl → FeCl + H₂"
- ⏳ **SOLVED** (xám): "Chưa làm"

**E. Giải chi tiết (nếu Toán/Lý/Hóa):**
```
🧮 Công thức:
   • Fe + 2HCl → FeCl₂ + H₂

📝 Giải chi tiết:
   Bước 1: Xác định hóa trị
   → Fe: +2, H: +1, Cl: -1

   Bước 2: Cân bằng Fe
   → 1 Fe trái = 1 Fe phải ✓

   Bước 3: Cân bằng Cl
   → 1 Cl trái cần 2 Cl phải → Hệ số HCl = 2

   Bước 4: Cân bằng H
   → 2 H từ 2HCl = 2 H từ H₂ ✓
```

**F. Kiến thức & Quy tắc:**
```
🔬 Kiến thức & Quy tắc
━━━━━━━━━━━━━━━━━━━━━━
Đây là phản ứng khử-oxi hóa (redox):
- Fe từ 0 → +2 (mất 2e⁻)
- H từ +1 → 0 (nhận 1e⁻)
```

**G. Cảnh báo sai lỗi thường gặp:**
```
⚠️ Lưu ý & Bẫy sai thường gặp
━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Thường sai: Bỏ sót hệ số, nhầm hóa trị Fe
(Nhớ: Fe có thể +2 hoặc +3 tùy phản ứng)
```

#### 3. **Vẽ Đồ Thị** (nếu Toán/Hình học)

Hiển thị SVG:
- 📈 Đồ thị hàm số
- 🔺 Hình học (tam giác, hình tròn, v.v.)
- 📊 Biểu đồ thống kê
- 🌳 Cây xác suất

### Ví dụ hiển thị Study Mode:

```
📚 Học tập & Giải bài
━━━━━━━━━━━━━━━━━━━━

🎯 KẾT QUẢ: 85%
━━━━━━━━━━━━━━━
✅ 5 đúng | ❌ 1 sai | ⏳ 1 chưa làm
👍 Khá tốt!

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

#1 Câu 1
✅ CORRECT

📋 ĐỀ BÀI
Giải phương trình: x² - 5x + 6 = 0

👤 Đáp án của em    ✅ Đáp án đúng
x = 2, x = 3         x = 2, x = 3

💡 Lý do đúng:
Quy tắc: Phương trình bậc 2 ax² + bx + c = 0
Công thức: x = [-b ± √(b² - 4ac)] / 2a

📝 Giải chi tiết:
   Bước 1: Xác định a, b, c
   → a = 1, b = -5, c = 6

   Bước 2: Tính delta
   → Δ = b² - 4ac = 25 - 24 = 1

   Bước 3: Tính nghiệm
   → x₁ = (5 + 1) / 2 = 3
   → x₂ = (5 - 1) / 2 = 2
   
   ✓ Vậy x = 2 hoặc x = 3

📊 Hàm số: y = x² - 5x + 6
   [SVG đồ thị Parabol]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

#2 Câu 2
❌ WRONG

📋 ĐỀ BÀI
Chọn thì đúng: "She ___ here since 2020"
A. is  B. has been  C. was  D. had been

👤 Đáp án của em    ✅ Đáp án đúng
B. has been          B. has been

❌ Sai ở đâu?
Thế là em chọn đúng! Nếu sai, nó sẽ ghi:
"Sai thì: 'since' dùng với Hiện tại hoàn thành 'have been', 
không dùng 'is' (Hiện tại đơn) hoặc 'was' (Quá khứ đơn)"

🔬 Kiến thức:
- Since + Present Perfect: Dùng cho hành động bắt đầu từ quá khứ
- Ví dụ: "I have lived here since 2020" (Tôi sống ở đây từ năm 2020)

⚠️ Bẫy sai:
- Không dùng: is living (Present Continuous)
- Không dùng: has lived (nếu không có "since")
```

---

## 🎨 UI/UX Enhancements

### Color-Coded Status

**Nature Mode:**
- 🟢 **Green**: An toàn ăn được
- 🟡 **Amber**: Cần sơ chế
- 🟠 **Orange**: Độc (cảnh báo)
- 🔴 **Red**: CHẾT NGƯỜI (cảnh báo cao nhất)

**Study Mode:**
- 🟢 **Green**: Đúng
- 🔴 **Red**: Sai
- ⚫ **Gray**: Chưa làm

### Mobile-First Design
- 📱 Hiển thị tối ưu cho điện thoại
- 👆 Dễ cuộn & đọc trên màn hình nhỏ
- 🎯 Card layout cho dễ quản lý thông tin

### Interactive Elements
- 📊 Vẽ đồ thị động (Study Mode)
- 🔊 Đọc kết quả thành tiếng (TTS)
- ❓ Hỏi câu hỏi follow-up

---

## 🔄 Auto-Update Feature

### App Update Notification
- 📱 Kiểm tra phiên bản mới mỗi 24 giờ
- 🔔 Thông báo khi có cập nhật
- ⬇️ Direct link tới APK mới nhất

### Version Info
```json
{
  "versionCode": 15,
  "versionName": "1.0.14",
  "apkUrl": "https://github.com/.../releases/latest/download/app-release.apk",
  "releaseNotes": "🌿 Enhanced Nature Mode, 📚 Improved Study Mode",
  "forceUpdate": false
}
```

---

## 🚀 Cách Sử Dụng

### Nature Mode
1. Chọn **"Thực phẩm & Cây"** từ menu
2. Quét cây/quả/thực phẩm bằng camera
3. Xem chi tiết: Độc tính, công dụng, cách ăn, chế biến

### Study Mode
1. Chọn **"Học tập & Giải bài"** từ menu
2. Quét bài tập/đề thi bằng camera
3. Xem kết quả: Chấm điểm, lời giải chi tiết, sai lỗi

---

## 📋 Yêu Cầu Hệ Thống

- **Backend**: Node.js 20+
- **API**: Google Gemini (chính) + Groq (fallback)
- **Frontend**: HTML5, CSS3, JavaScript (vanilla)
- **Mobile**: Flutter + Dart

---

## 🔄 Release Notes v1.0.14

✅ **Nature Mode v2.0**
- Chi tiết: Tên + Latin, độc tính %, hoạt chất, bệnh chữa, cách ăn, chế biến
- Cảnh báo: Độc tố chết người được hiển thị rõ

✅ **Study Mode v2.0**
- Chấm bài: Correct/Wrong/Solved
- Giải chi tiết: Từng bước, công thức, kiến thức
- Hiển thị: SVG đồ thị, table tóm tắt

✅ **UI/UX**
- Color-coded status (xanh/vàng/đỏ)
- Mobile-optimized layout
- Beautiful card design

✅ **Auto-Update**
- Version check hàng ngày
- Direct APK link trên GitHub
- Release notes chi tiết

---

**Version**: 1.0.14 (versionCode: 15)  
**Released**: December 2026  
**Status**: Stable ✅
