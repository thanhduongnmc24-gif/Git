import SwiftUI
import UIKit

struct LoginView: View {
    @EnvironmentObject var appState: AppState
    @State private var tokenInput = ""
    @State private var showToken = false
    @State private var showHelp = false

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

                    Text("Phiên bản \(AppVersionInfo.displayString) • Nguyễn Thanh Dương")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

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
                            Label("Dán Token", systemImage: "doc.on.clipboard")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.blue.opacity(0.12))
                                .foregroundStyle(.blue)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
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
                    .padding(14)
                    .background(Color(.secondarySystemBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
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
                                    .font(.headline)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(appState.isAuthenticating || tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        showHelp = true
                    } label: {
                        Label("Help & Hướng dẫn lấy Token GitHub", systemImage: "questionmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(.secondarySystemBackground))
                            .foregroundStyle(.blue)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.blue.opacity(0.35), lineWidth: 1.2)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showHelp) {
                HelpAboutView()
            }
        }
    }
}
