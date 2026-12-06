import SwiftUI
import UIKit

struct LoginView: View {
    @EnvironmentObject var appState: AppState
    @State private var tokenInput = ""
    @State private var showToken = false
    @State private var showGuide = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Spacer()

                VStack(spacing: 10) {
                    Image(systemName: "arrow.up.doc.on.clipboard")
                        .font(.system(size: 56))
                        .foregroundStyle(.blue)

                    Text("GitLite")
                        .font(.largeTitle.bold())

                    Text("Đẩy file & gói ZIP lên GitHub siêu nhẹ, gom gọn 1 commit duy nhất.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("GitHub Personal Access Token (PAT)")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            if let pasted = UIPasteboard.general.string {
                                tokenInput = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        } label: {
                            Label("Dán", systemImage: "doc.on.clipboard")
                                .font(.caption.weight(.semibold))
                        }
                    }

                    HStack {
                        if showToken {
                            TextField("ghp_... hoặc github_pat_...", text: $tokenInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.body, design: .monospaced))
                        } else {
                            SecureField("ghp_... hoặc github_pat_...", text: $tokenInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.body, design: .monospaced))
                        }

                        Button {
                            showToken.toggle()
                        } label: {
                            Image(systemName: showToken ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(12)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    Text("Token được lưu bảo mật trong iOS Keychain trên máy, chỉ kết nối trực tiếp tới api.github.com.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)

                if let error = appState.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                VStack(spacing: 12) {
                    Button {
                        Task {
                            await appState.authenticate(with: tokenInput)
                        }
                    } label: {
                        HStack {
                            if appState.isAuthenticating {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Đăng nhập GitHub")
                                    .fontWeight(.semibold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(appState.isAuthenticating || tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        showGuide = true
                    } label: {
                        Label("Hướng dẫn lấy Token GitHub chi tiết", systemImage: "questionmark.circle.fill")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(.secondarySystemBackground))
                            .foregroundStyle(.blue)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showGuide) {
                TokenGuideSheet()
            }
        }
    }
}

private struct TokenGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Để GitLite có thể đẩy file, xem tiến độ build, tải file IPA trong Releases và xóa dự án, bạn cần tạo một Personal Access Token (PAT) từ tài khoản GitHub của mình.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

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

                    GuideStepRow(number: 5, text: "Kéo xuống cuối bấm Generate token, copy chuỗi bắt đầu bằng ghp_... rồi quay lại GitLite bấm Dán.")

                    if let url = URL(string: "https://github.com/settings/tokens") {
                        Link(destination: url) {
                            Label("Mở trang tạo Classic Token trên GitHub", systemImage: "safari.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                } header: {
                    Text("Cách 1: Classic Token (Khuyên dùng — Nhanh & Đủ quyền)")
                }

                Section {
                    GuideStepRow(number: 1, text: "Mở trang Fine-grained tokens trên GitHub → bấm Generate new token.")
                    GuideStepRow(number: 2, text: "Đặt tên Token, chọn thời hạn và ở mục Repository access chọn All repositories (hoặc chọn từng repo muốn dùng).")
                    GuideStepRow(number: 3, text: "Mở mục Repository permissions và cấp các quyền sau:")

                    VStack(alignment: .leading, spacing: 6) {
                        PermissionBadgeRow(name: "Contents", detail: "Read and write (bắt buộc — push, sửa, xóa file)")
                        PermissionBadgeRow(name: "Actions", detail: "Read-only (xem tiến độ build & copy log lỗi)")
                        PermissionBadgeRow(name: "Workflows", detail: "Read and write (nếu push file workflow build IPA)")
                        PermissionBadgeRow(name: "Administration", detail: "Read and write (tùy chọn — nếu muốn xóa repo)")
                    }
                    .padding(.vertical, 4)

                    GuideStepRow(number: 4, text: "Bấm Generate token, copy chuỗi bắt đầu bằng github_pat_... rồi quay lại GitLite dán vào.")

                    if let url = URL(string: "https://github.com/settings/personal-access-tokens") {
                        Link(destination: url) {
                            Label("Mở trang tạo Fine-grained Token trên GitHub", systemImage: "safari.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                } header: {
                    Text("Cách 2: Fine-grained Token (Phân quyền chi tiết)")
                }

                Section("Lưu ý quan trọng") {
                    Label("GitHub chỉ hiện chuỗi Token đúng 1 lần lúc mới tạo. Nếu quên copy, bạn có thể tạo lại token mới.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    Label("Nếu sau này muốn bật thêm quyền (ví dụ delete_repo), chỉ cần vào lại link trên tích thêm và bấm Update/Save — không cần đăng xuất GitLite.", systemImage: "checkmark.shield.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                }
            }
            .navigationTitle("Cách lấy Token GitHub")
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
