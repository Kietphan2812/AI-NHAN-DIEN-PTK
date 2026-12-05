# AI Object Scanner - Web quét & phân tích đồ vật bằng Camera

Ứng dụng web demo cho phép mở camera (điện thoại hoặc máy tính) hoặc tải ảnh lên để AI nhận diện **đồ vật đó tên gì**, **dùng làm gì**, **cách sử dụng** và **lưu ý an toàn**.

## Yêu cầu
- Node.js 20+ (không cần cài thêm thư viện ngoài)
- API Key của Google Gemini (lấy tại [Google AI Studio](https://aistudio.google.com/apikey)) — hoặc có thể bật **Chế độ Demo** trực tiếp trên giao diện để trải nghiệm luồng camera/ảnh trước khi gắn key.

## Cách chạy trên máy

1. Tạo file `.env` từ `.env.example` và điền `GEMINI_API_KEY` của bạn (hoặc bỏ trống để nhập trực tiếp trong mục Cài đặt trên web):
   ```powershell
   Copy-Item .env.example .env
   ```
2. Khởi động server:
   ```powershell
   node server.js
   ```
3. Mở trình duyệt tại: `http://localhost:3000`

## Lưu ý khi dùng camera trên điện thoại
- Trình duyệt trên điện thoại chỉ cấp quyền camera qua `https://` hoặc `http://localhost`.
- Khi đưa lên mạng thật, hãy deploy lên nền tảng có HTTPS sẵn (như Vercel, Render, Railway, Cloudflare Tunnel, v.v.).
