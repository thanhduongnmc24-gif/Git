import SwiftUI

struct LoginView: View {
    @EnvironmentObject var appState: AppState
    @State private var tokenInput = ""
    @State private var showToken = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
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
                    Text("GitHub Personal Access Token (PAT)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)

                    HStack {
                        if showToken {
                            TextField("github_pat_... hoặc ghp_...", text: $tokenInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.body, design: .monospaced))
                        } else {
                            SecureField("github_pat_... hoặc ghp_...", text: $tokenInput)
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

                    Text("Cần quyền Contents (Read & write) và Actions (Read-only). Token được lưu bảo mật trong iOS Keychain.")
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
                .padding(.horizontal)

                Spacer()
            }
            .navigationBarHidden(true)
        }
    }
}
