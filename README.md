# GitLite (iOS)

Ứng dụng SwiftUI siêu nhẹ (~3–5 MB) thay thế a-Shell cho nhu cầu **chọn file / bung file `.zip` → Commit & Push thẳng lên GitHub** chỉ trong 1 commit duy nhất thông qua **GitHub Git Data API**.

## Tính năng chính
- **Lưu Token an toàn** trong iOS Keychain (dùng Fine-grained PAT hoặc Classic PAT).
- **Quản lý danh sách Repo:** Tìm kiếm nhanh, ghim (Pin) repo hay dùng lên đầu.
- **Chọn file `.zip` hoặc nhiều file lẻ:** Tự động bung ZIP bằng `ZIPFoundation`, lọc bỏ file rác (`__MACOSX`, `.DS_Store`, `.git`), tùy chọn bỏ thư mục gốc bọc ngoài và xem trước danh sách file trước khi đẩy.
- **Push 1 Commit duy nhất:** Dùng GitHub Git Data API (Blob → Tree → Commit → Update Ref), không tạo nhiều commit rác và không tốn dung lượng lưu thư mục `.git` trên iPhone.
- **Theo dõi GitHub Actions:** Xem nhanh trạng thái build `.ipa` ngay trong app và mở link tải Artifact trên Safari.

## Cách build file `.ipa` cài qua ESign
1. Tạo một repository mới trên GitHub (ví dụ `GitLite`), tick chọn **Add a README file**.
2. Giải nén bộ mã nguồn này và đẩy toàn bộ lên nhánh `main` của repository.
3. Vào tab **Actions** trên GitHub → đợi workflow **Build GitLite IPA** chạy xong (~1–2 phút).
4. Tải artifact **GitLite-IPA** → giải nén lấy `GitLite.ipa` → ký và cài bằng ESign.

## Cách tạo GitHub Token (PAT)
1. Vào GitHub → **Settings → Developer settings → Personal access tokens → Fine-grained tokens** (hoặc Classic token chọn quyền `repo` + `workflow`).
2. Cấp quyền **Contents: Read and write** và **Actions: Read-only**.
3. Copy token dán vào màn hình đăng nhập của **GitLite**.
