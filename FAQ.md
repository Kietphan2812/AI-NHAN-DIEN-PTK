# Frequently Asked Questions (FAQ)

## Installation & Setup

**Q: Tệp APK là gì?**  
A: APK (Android Package) là file để cài đặt ứng dụng trên điện thoại Android. Giống như .exe trên Windows.

**Q: Tôi không tìm thấy "Unknown sources" để cài đặt**  
A: 
1. Mở Settings (Cài đặt)
2. Tìm Security (Bảo mật)
3. Bật "Unknown sources" / "Install from unknown sources"
4. Sau đó tap APK file

**Q: Tôi có thể cài trên iPhone không?**  
A: Hiện tại chỉ có Android. iOS sẽ ra trong phiên bản tương lai (v1.1.0).

**Q: Dung lượng ứng dụng bao nhiêu?**  
A: ~30-40 MB. Cần ít nhất 50 MB trống để cài đặt.

**Q: Ứng dụng có yêu cầu internet không?**  
A: Có. App cần kết nối internet để xử lý ảnh trên server backend.

---

## Features & Usage

**Q: Nature Mode có thể nhận diện tất cả các loài cây không?**  
A: Hầu hết các loài cây phổ biến (95%+). Những loài rất hiếm hoặc cây được lai tạo có thể không được nhận diện chính xác.

**Q: Độ chính xác của toxicity percentage là bao nhiêu?**  
A: 90-95% để phát hiện độc tính. Nhưng luôn hỏi chuyên gia nếu định ăn/dùng cây lạ.

**Q: Study Mode có thể chấm những loại bài tập gì?**  
A: 
- Toán (cộng, trừ, nhân, chia, phương trình, hình học, v.v.)
- Vật lý (lực, động năng, cơ học, v.v.)
- Hóa học (phương trình hóa học, tính toán, v.v.)
- Sinh (phân tích, bài tập)
- Văn (phân tích, chính tả)

**Q: Study Mode có chấm điểm chính xác không?**  
A: 85-95% cho bài tập rõ ràng. Độ chính xác phụ thuộc:
- Chữ viết rõ ràng
- Ánh sáng tốt
- Góc chụp đúng
- Toàn bộ bài tập nhìn thấy

**Q: Có thể lưu kết quả không?**  
A: Có! Nhấn "💾 Save" trên kết quả → Lưu vào History

**Q: Có thể chia sẻ kết quả không?**  
A: Có! Nhấn "📤 Share" → Chia sẻ hình ảnh kết quả lên social media

---

## Technical Issues

**Q: Ứng dụng bị crash khi mở**  
A: 
1. Đóng hoàn toàn ứng dụng
2. Vào Settings → Apps → AI NHAN DIEN PTK
3. Nhấn "Clear Cache" (xóa bộ nhớ đệm)
4. Mở lại ứng dụng

**Q: Camera không hoạt động**  
A:
1. Vào Settings → Apps & notifications → Permissions
2. Tìm "AI NHAN DIEN PTK"
3. Cho phép quyền "Camera"
4. Restart ứng dụng

**Q: Nhận thông báo "Không có quyền truy cập máy ảnh"**  
A: Cấp quyền camera:
1. Settings → Apps → AI NHAN DIEN PTK → Permissions
2. Bật "Camera" ✓

**Q: Internet chậm, kết quả lâu**  
A: 
- Kiểm tra WiFi/Data signal
- Chuyển sang WiFi nếu dùng Data
- Thử lại nếu tín hiệu yếu

**Q: Báo lỗi "No internet connection"**  
A:
1. Bật WiFi hoặc Data
2. Kiểm tra kết nối internet hoạt động
3. Thử lại ứng dụng

**Q: Kết quả không chính xác**  
A: Lý do phổ biến:
- Chụp không rõ (mờ, thiếu ánh sáng)
- Không nhìn thấy toàn bộ cây/bài tập
- Chữ viết không rõ (Study Mode)
- Chụp lệch góc (Study Mode)

**Cách sửa:**
- Chụp trong ánh sáng tốt
- Giữ điện thoại yên khi chụp
- Đủ gần để nhìn rõ
- Chụp từ trên xuống (Study Mode)

---

## Updates & Downloads

**Q: Làm thế nào để cập nhật ứng dụng?**  
A: Tự động! 
1. Ứng dụng kiểm tra cập nhật mỗi ngày (6 AM)
2. Nếu có phiên bản mới → Thông báo
3. Nhấn "Download" → Cài đặt tự động
4. Restart ứng dụng

**Q: Có thể tắt auto-update không?**  
A: Có! Vào Settings → Auto-Update → Tắt

**Q: Phiên bản hiện tại là gì?**  
A: v1.0.14 Build 15 (December 7, 2026)

**Q: Có thể cập nhật theo cách khác không?**  
A: Có! 
1. Vào GitHub: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/releases
2. Download APK mới
3. Cài đặt (sẽ ghi đè phiên bản cũ)

---

## Privacy & Security

**Q: Dữ liệu của tôi được lưu giữ ở đâu?**  
A: 
- Ảnh được xử lý trên server backend
- KHÔNG lưu trữ ảnh của bạn
- Kết quả được lưu cục bộ trên điện thoại (nếu bạn chọn "Save")

**Q: Có ai thấy ảnh của tôi không?**  
A: Không (theo chính sách bảo mật). Ảnh chỉ dùng để xử lý, không lưu.

**Q: Ứng dụng có thu thập thông tin cá nhân không?**  
A: Không. App chỉ cần quyền camera. Không yêu cầu tên, email, v.v.

**Q: Có an toàn không?**  
A: Có! Code mở trên GitHub có thể kiểm tra.

---

## For Developers

**Q: Làm cách nào để tham gia phát triển?**  
A: Xem: CONTRIBUTING.md

**Q: Tôi có thể sử dụng code này không?**  
A: Có! Xem LICENSE file

**Q: Có thể tích hợp API vào ứng dụng khác không?**  
A: Có! Xem: DEVELOPER_GUIDE.md

**Q: Làm thế nào để report bug?**  
A: GitHub Issues: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/issues

---

## Troubleshooting Guide

| Vấn đề | Giải pháp |
|--------|----------|
| App crash | Clear cache → Restart |
| Camera lỗi | Cho phép quyền camera |
| Kết nối mạng | Kiểm tra WiFi/Data |
| Kết quả lâu | Internet chậm, chụp lại |
| Không chính xác | Chụp rõ hơn, ánh sáng tốt |
| Update không hoạt động | Manual download từ GitHub |
| Dung lượng lớn | Xóa history → Clear cache |

---

## Contact & Support

**Có câu hỏi khác?**
- 📖 Đọc: USER_GUIDE.md, DEVELOPER_GUIDE.md
- 🐛 Report bug: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/issues
- 💬 Thảo luận: https://github.com/Kietphan2812/AI-NHAN-DIEN-PTK/discussions
- 🌐 Website: https://github.com/Kietphan2812

---

**Last Updated**: December 7, 2026  
**Version**: v1.0.14
