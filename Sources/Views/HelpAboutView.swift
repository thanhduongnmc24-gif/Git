import SwiftUI

enum AppVersionInfo {
    static var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    static var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    static var displayString: String {
        "v\(shortVersion) (Build \(buildNumber))"
    }
}

struct HelpAboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                // Giới thiệu app & tác giả
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                            .background(
                                LinearGradient(
                                    colors: [.blue, .indigo],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 18))

                        Text("GitLite")
                            .font(.title2.bold())

                        Text("Phiên bản \(AppVersionInfo.displayString)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.blue.opacity(0.14))
                            .foregroundStyle(.blue)
                            .clipShape(Capsule())

                        Text("Tác giả: Nguyễn Thanh Dương")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text("Ứng dụng GitHub siêu nhẹ cho iPhone, giúp đẩy file/gói ZIP thành 1 commit duy nhất, sửa code trực tiếp, theo dõi tiến độ build, copy log lỗi và tải file .ipa từ Releases mà không cần dòng lệnh phức tạp.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                // Hướng dẫn sử dụng app
                Section("Hướng dẫn sử dụng GitLite") {
                    UsageItemRow(
                        icon: "plus.circle.fill",
                        color: .blue,
                        title: "Quản lý Repository",
                        detail: "Bấm dấu + góc phải để tạo repo mới (mặc định tạo sẵn README.md). Vuốt phải để ghim repo lên đầu; vuốt trái để đổi Public/Private hoặc xóa dự án (cần nhập tên xác nhận)."
                    )
                    UsageItemRow(
                        icon: "arrow.up.circle.fill",
                        color: .indigo,
                        title: "Tab Push & Chia sẻ từ iOS",
                        detail: "Chọn file .zip hoặc nhiều file lẻ để gom vào 1 commit duy nhất. Bạn cũng có thể bấm Chia sẻ → GitLite từ ứng dụng Tệp/Safari; app sẽ tự đưa về danh sách repo để chọn đúng dự án tránh push nhầm. Bấm Commit & Push xong app tự chuyển sang tab Actions."
                    )
                    UsageItemRow(
                        icon: "folder.fill",
                        color: .teal,
                        title: "Khi nào bật 'Bỏ thư mục gốc bọc ngoài ZIP'?",
                        detail: "BẬT khi file ZIP bị bọc 1 thư mục vỏ thừa bên ngoài (VD: tải Download ZIP từ GitHub như Repo-main/Sources/...). TẮT khi file ZIP nén thẳng cấu trúc repo bên trong (VD: Sources/... nằm ngay ở gốc ZIP)."
                    )
                    UsageItemRow(
                        icon: "doc.text.fill",
                        color: .orange,
                        title: "Tab Files (Xem, Sửa & Tải toàn bộ ZIP)",
                        detail: "Chạm thư mục để duyệt, chạm file để xem/sửa code font monospace và lưu commit trực tiếp. Bấm nút ZIP trên thanh công cụ để tải toàn bộ mã nguồn nhánh hiện tại về máy."
                    )
                    UsageItemRow(
                        icon: "play.circle.fill",
                        color: .purple,
                        title: "Tab Actions (Tiến độ & Copy Log lỗi)",
                        detail: "Chạm vào từng lượt build để xem live từng bước (tự làm mới 5 giây/lần). Nếu build lỗi, bấm 'Xem & Copy Log lỗi' để trích gọn phần error: ngay trong app."
                    )
                    UsageItemRow(
                        icon: "bell.badge.fill",
                        color: .green,
                        title: "Tab Releases & Thông báo chạy ngầm",
                        detail: "Sau khi Push, app tự canh ngầm tối đa 15 phút và bắn thông báo iOS ngay khi bản .ipa xuất hiện trong Releases. Bấm Tải để lưu vào Tệp hoặc mở thẳng bằng ESign/LCSign."
                    )
                }

                // Hướng dẫn lấy Token GitHub
                TokenGuideSections()
            }
            .navigationTitle("Trợ giúp & Giới thiệu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

struct TokenGuideSections: View {
    var body: some View {
        Section {
            GuideStepRow(number: 1, text: "Bấm nút bên dưới để mở trang Tokens (classic) trên GitHub (đăng nhập nếu được hỏi).")
            GuideStepRow(number: 2, text: "Bấm Generate new token → chọn Generate new token (classic).")
            GuideStepRow(number: 3, text: "Đặt tên ở ô Note (VD: GitLite iPhone) và chọn Expiration (nên chọn No expiration hoặc 90 days).")
            GuideStepRow(number: 4, text: "Tích chọn các quyền cần thiết:")

            VStack(alignment: .leading, spacing: 6) {
                PermissionBadgeRow(name: "repo", detail: "Bắt buộc — đọc/ghi code, xem & tải Release cả repo Private")
                PermissionBadgeRow(name: "workflow", detail: "Cần thiết — để sửa/push file .github/workflows/*.yml")
                PermissionBadgeRow(name: "delete_repo", detail: "Tùy chọn — nếu muốn xóa dự án trực tiếp trong app")
            }
            .padding(.vertical, 4)

            GuideStepRow(number: 5, text: "Kéo xuống cuối bấm Generate token, copy chuỗi bắt đầu bằng ghp_... rồi dán vào GitLite.")

            if let url = URL(string: "https://github.com/settings/tokens") {
                Link(destination: url) {
                    Label("Mở trang tạo Classic Token trên GitHub", systemImage: "safari.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
        } header: {
            Text("Cách lấy Token 1: Classic Token (Khuyên dùng)")
        }

        Section {
            GuideStepRow(number: 1, text: "Mở trang Fine-grained tokens trên GitHub → bấm Generate new token.")
            GuideStepRow(number: 2, text: "Đặt tên Token, chọn thời hạn và ở mục Repository access chọn All repositories (hoặc chọn từng repo).")
            GuideStepRow(number: 3, text: "Mở mục Repository permissions và cấp các quyền sau:")

            VStack(alignment: .leading, spacing: 6) {
                PermissionBadgeRow(name: "Contents", detail: "Read and write (bắt buộc — push, sửa, xóa file)")
                PermissionBadgeRow(name: "Actions", detail: "Read-only (xem tiến độ build & copy log lỗi)")
                PermissionBadgeRow(name: "Workflows", detail: "Read and write (nếu push file workflow build IPA)")
                PermissionBadgeRow(name: "Administration", detail: "Read and write (tùy chọn — đổi Public/Private & xóa repo)")
            }
            .padding(.vertical, 4)

            GuideStepRow(number: 4, text: "Bấm Generate token, copy chuỗi bắt đầu bằng github_pat_... rồi dán vào GitLite.")

            if let url = URL(string: "https://github.com/settings/personal-access-tokens") {
                Link(destination: url) {
                    Label("Mở trang tạo Fine-grained Token trên GitHub", systemImage: "safari.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
        } header: {
            Text("Cách lấy Token 2: Fine-grained Token")
        }

        Section("Lưu ý bảo mật Token") {
            Label("GitHub chỉ hiện chuỗi Token đúng 1 lần lúc mới tạo. Token được GitLite lưu an toàn trong iOS Keychain trên máy.", systemImage: "lock.shield.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Label("Khi cần bật thêm quyền (VD: delete_repo hoặc workflow), chỉ cần vào lại link trên tích thêm và bấm Update/Save — không cần đăng xuất app.", systemImage: "checkmark.shield.fill")
                .font(.footnote)
                .foregroundStyle(.green)
        }
    }
}

private struct UsageItemRow: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 28)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

private struct GuideStepRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.bold())
                .frame(width: 22, height: 22)
                .background(Color.blue.opacity(0.15))
                .foregroundStyle(.blue)
                .clipShape(Circle())

            Text(text)
                .font(.subheadline)
        }
        .padding(.vertical, 2)
    }
}

private struct PermissionBadgeRow: View {
    let name: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.system(.caption, design: .monospaced).bold())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color(.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
