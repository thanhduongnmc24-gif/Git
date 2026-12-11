import SwiftUI

struct CommitsView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo
    let onOpenActions: () -> Void

    @State private var branches: [GitHubBranch] = []
    @State private var selectedBranch: String = ""
    @State private var commits: [GitHubCommitListItem] = []
    @State private var currentPage: Int = 1
    @State private var hasMore: Bool = false

    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var restoringCommitSHA: String?
    @State private var targetCommitForDialog: GitHubCommitListItem?
    @State private var showRollbackDialog = false

    @State private var statusBanner: String?
    @State private var errorMessage: String?

    private let pageSize = 30

    private var activeBranch: String {
        selectedBranch.isEmpty ? repo.defaultBranch : selectedBranch
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        if branches.count > 1 {
                            Menu {
                                ForEach(branches) { branch in
                                    Button {
                                        if selectedBranch != branch.name {
                                            selectedBranch = branch.name
                                            Task { await loadCommits(reset: true) }
                                        }
                                    } label: {
                                        if branch.name == activeBranch {
                                            Label(branch.name, systemImage: "checkmark")
                                        } else {
                                            Text(branch.name)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.triangle.branch")
                                    Text(activeBranch)
                                        .lineLimit(1)
                                    Image(systemName: "chevron.down")
                                        .font(.caption2)
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color(.tertiarySystemFill))
                                .foregroundStyle(.primary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                        } else {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.triangle.branch")
                                Text(activeBranch)
                                    .lineLimit(1)
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color(.tertiarySystemFill))
                            .foregroundStyle(.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        }

                        Button {
                            Task { await loadCommits(reset: true) }
                        } label: {
                            HStack(spacing: 5) {
                                if isLoading {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text(isLoading ? "Đang tải..." : "Làm mới")
                            }
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.blue.opacity(0.1))
                            .foregroundStyle(.blue)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(Color.blue.opacity(0.35), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoading || restoringCommitSHA != nil)
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
            }

            if let banner = statusBanner {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(banner, systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)

                        Button("Xem tiến độ Actions →") {
                            onOpenActions()
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .padding(.vertical, 2)
                }
            }

            if let error = errorMessage {
                Section {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            if isLoading && commits.isEmpty {
                HStack {
                    Spacer()
                    ProgressView("Đang tải lịch sử Commit...")
                        .font(.footnote)
                    Spacer()
                }
                .padding(.vertical, 16)
            } else if commits.isEmpty {
                Text("Chưa có commit nào trên nhánh \(activeBranch).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Section("Lịch sử Commit (\(commits.count))") {
                    ForEach(Array(commits.enumerated()), id: \.element.id) { index, item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .center, spacing: 6) {
                                Text(item.shortSHA)
                                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(index == 0 ? Color.green.opacity(0.16) : Color.blue.opacity(0.12))
                                    .foregroundStyle(index == 0 ? .green : .blue)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))

                                if index == 0 {
                                    Text("Hiện tại")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.16))
                                        .foregroundStyle(.green)
                                        .clipShape(Capsule())
                                }

                                Spacer()

                                if let dateStr = item.dateString {
                                    Text(formatClockAndRelative(dateStr))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Text(item.titleLine)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            HStack(spacing: 8) {
                                Label(item.authorDisplayName, systemImage: "person.circle")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Spacer()

                                if index > 0 {
                                    Button {
                                        targetCommitForDialog = item
                                        showRollbackDialog = true
                                    } label: {
                                        HStack(spacing: 4) {
                                            if restoringCommitSHA == item.sha {
                                                ProgressView()
                                                    .controlSize(.mini)
                                            } else {
                                                Image(systemName: "arrow.uturn.backward.circle.fill")
                                            }
                                            Text(restoringCommitSHA == item.sha ? "Đang xử lý..." : "Quay về bản này")
                                        }
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.orange.opacity(0.14))
                                        .foregroundStyle(.orange)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(Color.orange.opacity(0.45), lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(restoringCommitSHA != nil)
                                }
                            }
                        }
                        .padding(.vertical, 3)
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    }

                    if hasMore {
                        Button {
                            Task { await loadCommits(reset: false) }
                        } label: {
                            HStack {
                                Spacer()
                                if isLoadingMore {
                                    ProgressView().controlSize(.mini)
                                    Text("Đang tải thêm...")
                                } else {
                                    Image(systemName: "chevron.down.circle")
                                    Text("Tải thêm commit cũ hơn")
                                }
                                Spacer()
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.blue)
                            .padding(.vertical, 4)
                        }
                        .disabled(isLoadingMore)
                    }
                }
            }
        }
        .modifier(CompactListModifier())
        .refreshable {
            await loadCommits(reset: true)
        }
        .task {
            selectedBranch = repo.defaultBranch
            await loadBranches()
            await loadCommits(reset: true)
        }
        .confirmationDialog(
            rollbackDialogTitle,
            isPresented: $showRollbackDialog,
            titleVisibility: .visible
        ) {
            if let target = targetCommitForDialog {
                Button("Khôi phục an toàn (Tạo commit mới, giữ lịch sử)") {
                    Task { await performSafeRestore(to: target) }
                }
                Button("Reset cứng về bản này (Xóa các commit mới hơn)", role: .destructive) {
                    Task { await performHardReset(to: target) }
                }
            }
            Button("Hủy", role: .cancel) {
                targetCommitForDialog = nil
            }
        } message: {
            if let target = targetCommitForDialog {
                Text("Commit \(target.shortSHA): \"\(target.titleLine)\"\n• Khôi phục an toàn: đưa toàn bộ code về đúng bản này bằng 1 commit mới (không mất lịch sử).\n• Reset cứng: đưa nhánh lùi thẳng về bản này và xóa các commit sau đó.")
            }
        }
    }

    private var rollbackDialogTitle: String {
        if let target = targetCommitForDialog {
            return "Quay về commit \(target.shortSHA)?"
        }
        return "Quay về commit cũ?"
    }

    private func loadBranches() async {
        guard let client = appState.apiClient else { return }
        if let fetched = try? await client.fetchBranches(owner: repo.owner.login, repo: repo.name) {
            branches = fetched
            if !fetched.contains(where: { $0.name == activeBranch }), let first = fetched.first {
                selectedBranch = first.name
            }
        }
    }

    private func loadCommits(reset: Bool) async {
        guard let client = appState.apiClient else { return }
        if reset {
            isLoading = true
            currentPage = 1
            errorMessage = nil
        } else {
            isLoadingMore = true
            currentPage += 1
        }
        defer {
            isLoading = false
            isLoadingMore = false
        }

        do {
            let fetched = try await client.fetchCommits(
                owner: repo.owner.login,
                repo: repo.name,
                branch: activeBranch,
                page: currentPage,
                perPage: pageSize
            )
            if reset {
                commits = fetched
            } else {
                let existing = Set(commits.map { $0.sha })
                commits.append(contentsOf: fetched.filter { !existing.contains($0.sha) })
            }
            hasMore = fetched.count >= pageSize
        } catch {
            errorMessage = error.localizedDescription
            if !reset {
                currentPage = max(1, currentPage - 1)
            }
        }
    }

    private func performSafeRestore(to target: GitHubCommitListItem) async {
        guard let client = appState.apiClient else { return }
        restoringCommitSHA = target.sha
        errorMessage = nil
        statusBanner = nil
        defer { restoringCommitSHA = nil }

        do {
            let newSHA = try await client.restoreToCommit(
                owner: repo.owner.login,
                repo: repo.name,
                branch: activeBranch,
                targetCommit: target
            )
            statusBanner = "Đã khôi phục nhánh \(activeBranch) về giống bản \(target.shortSHA) (commit mới \(String(newSHA.prefix(7))))."
            await loadCommits(reset: true)
        } catch {
            errorMessage = "Không thể khôi phục: \(error.localizedDescription)"
        }
    }

    private func performHardReset(to target: GitHubCommitListItem) async {
        guard let client = appState.apiClient else { return }
        restoringCommitSHA = target.sha
        errorMessage = nil
        statusBanner = nil
        defer { restoringCommitSHA = nil }

        do {
            try await client.hardResetToCommit(
                owner: repo.owner.login,
                repo: repo.name,
                branch: activeBranch,
                targetSHA: target.sha
            )
            statusBanner = "Đã reset cứng nhánh \(activeBranch) về commit \(target.shortSHA)."
            await loadCommits(reset: true)
        } catch {
            errorMessage = "Không thể reset cứng: \(error.localizedDescription)"
        }
    }
}
