# ChromeDesk — Trình duyệt Chrome Máy Tính cho iOS

Ứng dụng iOS (SwiftUI + WebKit) giả lập trình duyệt **Google Chrome trên máy tính** kèm thanh phím tắt PC (`Ctrl+A`, `Ctrl+C`, `Copy All`, `Ctrl+V`, `Ctrl+X`, `Ctrl+Z`) hoạt động trực tiếp trên cả trang web thường và các ô nhập liệu / trình soạn thảo (`input`, `textarea`, `contenteditable`).

## Tính năng chính
- **Chế độ Desktop Chrome mặc định**: Sử dụng User-Agent Chrome máy tính + `preferredContentMode = .desktop`, hỗ trợ chuyển nhanh giữa **Máy tính (Desktop)** và **Di động (Mobile)** ngay trên thanh địa chỉ.
- **Giao diện kiểu Chrome PC**: Thanh tab ngang ở trên cùng (mở nhiều tab, tab ẩn danh, đóng nhanh từng tab), thanh Omnibox (tìm Google hoặc nhập URL), thanh tiến trình tải trang, thu phóng `50% – 200%`, tìm trong trang (`Ctrl+F`), Dấu trang & Lịch sử.
- **Thanh phím tắt PC ở cạnh dưới**:
  - **Ctrl+A**: Chọn toàn bộ văn bản trong ô nhập đang chọn, hoặc chọn toàn trang web.
  - **Ctrl+C**: Sao chép phần đang bôi đen vào Clipboard iOS.
  - **Copy All**: 1 chạm tự động chọn hết + sao chép toàn bộ nội dung ô nhập hoặc toàn trang.
  - **Ctrl+V**: Dán trực tiếp từ Clipboard vào ô nhập liệu / trình soạn thảo (hỗ trợ cả React/Vue/ChatGPT/Gemini/Google Docs).
  - **Ctrl+X / Ctrl+Z**: Cắt và Hoàn tác nhanh.
  - **Lịch sử Clipboard**: Lưu 30 lần copy gần nhất để dán lại nhanh bất kỳ lúc nào.

## Build IPA tự động với GitHub Actions
1. Tạo repository mới trên GitHub và đẩy toàn bộ thư mục này lên nhánh `main`.
2. GitHub Actions (`.github/workflows/build-ipa.yml`) sẽ tự chạy `xcodegen generate`, biên dịch trên `macos-15`, đóng gói `ChromeDesk.ipa` (unsigned) và đăng lên mục **Releases** + **Artifacts**.
3. Tải `ChromeDesk.ipa` về ký cài đặt (ESign / TrollStore / AltStore / SideStore).
