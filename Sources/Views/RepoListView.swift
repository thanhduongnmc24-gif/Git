import SwiftUI

struct RepoListView: View {
    @EnvironmentObject var appState: AppState
    @State private var searchText = ""
    @State private var showSignOutConfirm = false

    @State private var repoToDelete: GitHubRepo?
    @State private var deleteConfirmInput = ""
    @State private var isDeletingRepo = false
    @State private var toastMessage: String?
    @State private var toastIsError = false

    private var filteredRepos: [GitHubRepo] {
        let base = searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? appState.repos
            : appState.repos.filter {
                $0.name.localizedCaseInsensitiveContains(searchText) ||
                $0.fullName.localizedCaseInsensitiveContains(searchText)
            }

        return base.sorted { a, b in
            let aPinned = appState.pinnedRepoFullNames.contains(a.fullName)
            let bPinned = appState.pinnedRepoFullNames.contains(b.fullName)
            if aPinned != bPinned { return aPinned }
            return (a.pushedAt ?? "") > (b.pushedAt ?? "")
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if !appState.pendingSharedURLs.isEmpty {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.title3)
                                .foregroundStyle(.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Đã nhận \(appState.pendingSharedURLs.count) file từ Chia sẻ")
                                    .font(.subheadline.weight(.semibold))
                                Text(appState.pendingSharedURLs.map { $0.lastPathComponent }.joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                Text("Chạm vào dự án bên dưới để nạp sẵn và Push ngay.")
                                    .font(.caption2)
                                    .foregroundStyle(.blue)
                            }
                            Spacer()
                            Button("Hủy") {
                                appState.clearPendingSharedURLs()
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                        }
                        .padding(.vertical, 4)
                    }
                }

                if let error = appState.errorMessage {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    if appState.isLoadingRepos && appState.repos.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Đang tải danh sách repo...")
                            Spacer()
                        }
                        .padding(.vertical, 24)
                    } else if filteredRepos.isEmpty {
                        Text("Không tìm thấy repository nào.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filteredRepos) { repo in
                            NavigationLink(destination: RepoWorkspaceView(repo: repo)) {
                                RepoRow(
                                    repo: repo,
                                    isPinned: appState.pinnedRepoFullNames.contains(repo.fullName)
                                )
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    appState.togglePin(for: repo)
                                } label: {
                                    Label(
                                        appState.pinnedRepoFullNames.contains(repo.fullName) ? "Bỏ ghim" : "Ghim",
                                        systemImage: appState.pinnedRepoFullNames.contains(repo.fullName) ? "pin.slash" : "pin"
                                    )
                                }
                                .tint(.orange)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    deleteConfirmInput = ""
                                    repoToDelete = repo
                                } label: {
                                    Label("Xóa", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    if let user = appState.user {
                        Text("Tài khoản: @\(user.login) (\(appState.repos.count) repo)")
                    }
                } footer: {
                    Text("Vuốt sang phải để ghim, vuốt sang trái để xóa dự án.")
                }
            }
            .navigationTitle("GitLite")
            .searchable(text: $searchText, prompt: "Tìm repository...")
            .refreshable {
                await appState.refreshRepos()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        showSignOutConfirm = true
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
            .confirmationDialog("Đăng xuất khỏi GitLite?", isPresented: $showSignOutConfirm) {
                Button("Đăng xuất & Xóa Token", role: .destructive) {
                    appState.signOut()
                }
                Button("Hủy", role: .cancel) {}
            }
            .alert(
                "Xóa dự án",
                isPresented: Binding(
                    get: { repoToDelete != nil },
                    set: { if !$0 { repoToDelete = nil; deleteConfirmInput = "" } }
                )
            ) {
                TextField("Nhập \"\(repoToDelete?.name ?? "")\"", text: $deleteConfirmInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Xóa vĩnh viễn", role: .destructive) {
                    guard let target = repoToDelete else { return }
                    let typed = deleteConfirmInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    repoToDelete = nil
                    deleteConfirmInput = ""
                    guard typed == target.name else {
                        showToast("Sai tên xác nhận (cần nhập đúng \"\(target.name)\").", isError: true)
                        return
                    }
                    Task {
                        isDeletingRepo = true
                        let ok = await appState.deleteRepo(target)
                        isDeletingRepo = false
                        if ok {
                            showToast("Đã xóa thành công dự án \"\(target.name)\"!", isError: false)
                        } else {
                            showToast(appState.errorMessage ?? "Không thể xóa dự án.", isError: true)
                        }
                    }
                }
                Button("Hủy", role: .cancel) {
                    repoToDelete = nil
                    deleteConfirmInput = ""
                }
            } message: {
                Text("Nhập chính xác dòng chữ \"\(repoToDelete?.name ?? "")\" để xóa vĩnh viễn dự án này khỏi GitHub.")
            }
            .overlay {
                if isDeletingRepo {
                    ZStack {
                        Color.black.opacity(0.25).ignoresSafeArea()
                        ProgressView("Đang xóa dự án...")
                            .padding(20)
                            .background(.regularMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if let msg = toastMessage {
                    HStack(spacing: 10) {
                        Image(systemName: toastIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(.white)
                        Text(msg)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Button {
                            withAnimation { toastMessage = nil }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.bold())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(toastIsError ? Color.red.opacity(0.92) : Color.green.opacity(0.92))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    private func showToast(_ message: String, isError: Bool) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            toastIsError = isError
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            await MainActor.run {
                if toastMessage == message {
                    withAnimation { toastMessage = nil }
                }
            }
        }
    }
}

private struct RepoRow: View {
    let repo: GitHubRepo
    let isPinned: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text(repo.name)
                    .font(.headline)
                Spacer()
                Text(repo.isPrivate ? "Private" : "Public")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(repo.isPrivate ? Color.orange.opacity(0.15) : Color.green.opacity(0.15))
                    .foregroundStyle(repo.isPrivate ? .orange : .green)
                    .clipShape(Capsule())
            }

            HStack(spacing: 12) {
                Label(repo.defaultBranch, systemImage: "arrow.triangle.branch")
                if let pushed = repo.pushedAt {
                    Text(formatISO(pushed))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func formatISO(_ iso: String) -> String {
        let parser = ISO8601DateFormatter()
        guard let date = parser.date(from: iso) else { return "" }
        let rel = RelativeDateTimeFormatter()
        rel.locale = Locale(identifier: "vi_VN")
        rel.unitsStyle = .short
        return rel.localizedString(for: date, relativeTo: Date())
    }
}
