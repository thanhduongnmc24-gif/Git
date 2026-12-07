# GitLite (iOS)

Ứng dụng SwiftUI siêu nhẹ (~3–5 MB) thay thế a-Shell cho nhu cầu **chọn file / bung file `.zip` → Commit & Push thẳng lên GitHub** chỉ trong 1 commit duy nhất thông qua **GitHub Git Data API**.

## Tính năng chính
- **Lưu Token an toàn** trong iOS Keychain, có sẵn màn hình hướng dẫn lấy Token ngay khi đăng nhập.
- **Quản lý danh sách Repo:** Tìm kiếm nhanh, ghim (Pin) repo hay dùng lên đầu, vuốt trái để xóa dự án có xác nhận tên repo.
- **Chọn file `.zip` hoặc nhiều file lẻ:** Tự động bung ZIP bằng `ZIPFoundation`, lọc bỏ file rác (`__MACOSX`, `.DS_Store`, `.git`), tùy chọn bỏ thư mục gốc bọc ngoài và xem trước danh sách file trước khi đẩy.
- **Push 1 Commit duy nhất:** Dùng GitHub Git Data API (Blob → Tree → Commit → Update Ref), không tạo nhiều commit rác và không tốn dung lượng lưu thư mục `.git` trên iPhone.
- **Duyệt & Sửa file trực tiếp (Files):** Xem cây thư mục, sửa code bằng font monospace, tạo file mới và xóa file ngay trên iPhone.
- **Theo dõi GitHub Actions & Copy Log lỗi:** Xem live từng bước build (tự cập nhật 5 giây/lần), trích gọn và copy log lỗi ngay trong app.
- **Tải trực tiếp file `.ipa` từ Releases & Thông báo:** Tự động canh và bắn thông báo iOS khi có bản Release mới, tải trực tiếp (cả repo Private lẫn Public) để mở thẳng bằng ESign.

## Hướng dẫn lấy GitHub Token (PAT) chi tiết

### Cách 1: Classic Token (`ghp_...`) — Khuyên dùng
1. Truy cập https://github.com/settings/tokens
2. Bấm **Generate new token** → chọn **Generate new token (classic)**.
3. Đặt tên ở ô **Note** (ví dụ `GitLite iPhone`) và chọn **Expiration** (*No expiration* hoặc *90 days*).
4. Tích chọn các quyền:
   - `repo` *(bắt buộc — đọc/ghi code, tải Release cả repo Private)*
   - `workflow` *(để push/sửa file trong `.github/workflows/`)*
   - `delete_repo` *(tùy chọn — nếu muốn xóa dự án trực tiếp trong app)*
5. Kéo xuống cuối bấm **Generate token**, copy chuỗi `ghp_...` và dán vào **GitLite**.

### Cách 2: Fine-grained Token (`github_pat_...`)
1. Truy cập https://github.com/settings/personal-access-tokens → bấm **Generate new token**.
2. Đặt tên, chọn thời hạn và ở mục **Repository access** chọn **All repositories** (hoặc chọn từng repo).
3. Trong **Repository permissions**, bật:
   - **Contents:** `Read and write`
   - **Actions:** `Read-only`
   - **Workflows:** `Read and write` *(nếu push file workflow)*
   - **Administration:** `Read and write` *(nếu muốn xóa repo trong app)*
4. Bấm **Generate token**, copy chuỗi `github_pat_...` và dán vào **GitLite**.
