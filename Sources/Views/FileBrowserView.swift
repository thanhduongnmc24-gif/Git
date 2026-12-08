import SwiftUI
import UIKit

private struct ZipShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ZipShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct FileBrowserView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo

    @State private var branches: [GitHubBranch] = []
    @State private var selectedBranch: String = ""
    @State private var currentPath: String = ""
    @State private var items: [GitHubContentItem] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var showNewFileAlert = false
    @State private var newFileName = ""
    @State private var newFileEditorPath: String?

    @State private var fileToDelete: GitHubContentItem?
    @State private var isDeleting = false
    @State private var statusBanner: String?
    @State private var isDownloadingZip = false
    @State private var zipDownloadProgress: Double = 0
    @State private var downloadedZipShareItem: ZipShareItem?

    private var activeBranch: String {
        selectedBranch.isEmpty ? repo.defaultBranch : selectedBranch
    }

    var body: some View {
        VStack(spacing: 0) {
            // Thanh chọn nhánh + đường dẫn hiện tại
            HStack(spacing: 8) {
                if !currentPath.isEmpty {
                    Button {
                        goUpDirectory()
                    } label: {
                        Label("Lùi", systemImage: "chevron.left")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Text(currentPath.isEmpty ? "/" : "/\(currentPath)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)

                Spacer()

                if !branches.isEmpty {
                    Menu {
                        ForEach(branches) { b in
                            Button {
                                selectedBranch = b.name
                                currentPath = ""
                                Task { await loadContents() }
                            } label: {
                                if b.name == activeBranch {
                                    Label(b.name, systemImage: "checkmark")
                                } else {
                                    Text(b.name)
                                }
                            }
                        }
                    } label: {
                        Label(activeBranch, systemImage: "arrow.triangle.branch")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button {
                    Task { await downloadAllAsZip() }
                } label: {
                    HStack(spacing: 4) {
                        if isDownloadingZip {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.down.doc.fill")
                            Text("ZIP")
                        }
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.blue.opacity(0.12))
                    .foregroundStyle(.blue)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(Color.blue.opacity(0.4), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .disabled(isDownloadingZip)

                Button {
                    newFileName = ""
                    showNewFileAlert = true
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.green.opacity(0.12))
                        .foregroundStyle(.green)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .stroke(Color.green.opacity(0.4), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemBackground))

            if isDownloadingZip {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Đang tải toàn bộ code nhánh \(activeBranch) dạng .zip...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if zipDownloadProgress > 0 {
                        ProgressView(value: zipDownloadProgress)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color.blue.opacity(0.08))
            }

            if let banner = statusBanner {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(banner)
                        .font(.caption)
                    Spacer()
                    Button {
                        statusBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color.green.opacity(0.12))
            }

            List {
                if let error = errorMessage {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                if isLoading && items.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Đang tải thư mục...")
                        Spacer()
                    }
                    .padding(.vertical, 24)
                } else if items.isEmpty {
                    Text("Thư mục trống.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(items) { item in
                        if item.isDirectory {
                            Button {
                                currentPath = item.path
                                Task { await loadContents() }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "folder.fill")
                                        .foregroundStyle(.blue)
                                        .frame(width: 24)
                                    Text(item.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        } else {
                            NavigationLink(
                                destination: FileEditorView(
                                    repo: repo,
                                    branch: activeBranch,
                                    filePath: item.path,
                                    isNewFile: false
                                )
                            ) {
                                HStack(spacing: 12) {
                                    Image(systemName: iconForFile(item.name))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.subheadline)
                                            .lineLimit(1)
                                        if !item.formattedSize.isEmpty {
                                            Text(item.formattedSize)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    fileToDelete = item
                                } label: {
                                    Label("Xóa", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .refreshable {
                await loadContents()
            }
        }
        .task {
            if selectedBranch.isEmpty {
                selectedBranch = repo.defaultBranch
            }
            await loadBranches()
            await loadContents()
        }
        .alert("Tạo file mới", isPresented: $showNewFileAlert) {
            TextField("VD: notes.txt hoặc sub/file.swift", text: $newFileName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Tạo & Mở") {
                let clean = newFileName.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
                guard !clean.isEmpty else { return }
                let fullPath = currentPath.isEmpty ? clean : "\(currentPath)/\(clean)"
                newFileEditorPath = fullPath
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("File sẽ được tạo trong \(currentPath.isEmpty ? "thư mục gốc" : currentPath).")
        }
        .navigationDestination(isPresented: Binding(
            get: { newFileEditorPath != nil },
            set: { if !$0 { newFileEditorPath = nil } }
        )) {
            if let path = newFileEditorPath {
                FileEditorView(
                    repo: repo,
                    branch: activeBranch,
                    filePath: path,
                    isNewFile: true
                )
            }
        }
        .confirmationDialog(
            "Xóa file \(fileToDelete?.name ?? "")?",
            isPresented: Binding(
                get: { fileToDelete != nil },
                set: { if !$0 { fileToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Xóa & Commit ngay", role: .destructive) {
                if let target = fileToDelete {
                    Task { await confirmDelete(target) }
                }
            }
            Button("Hủy", role: .cancel) {
                fileToDelete = nil
            }
        }
        .sheet(item: $downloadedZipShareItem) { item in
            ZipShareSheet(items: [item.url])
        }
    }

    private func downloadAllAsZip() async {
        guard let client = appState.apiClient else { return }
        isDownloadingZip = true
        zipDownloadProgress = 0
        errorMessage = nil
        statusBanner = nil
        defer { isDownloadingZip = false }

        do {
            let localURL = try await client.downloadRepoZipball(
                owner: repo.owner.login,
                repo: repo.name,
                branch: activeBranch
            ) { ratio in
                Task { @MainActor in
                    self.zipDownloadProgress = ratio
                }
            }
            downloadedZipShareItem = ZipShareItem(url: localURL)
        } catch {
            errorMessage = "Lỗi tải file ZIP: \(error.localizedDescription)"
        }
    }

    private func goUpDirectory() {
        var parts = currentPath.split(separator: "/").map(String.init)
        if !parts.isEmpty {
            parts.removeLast()
        }
        currentPath = parts.joined(separator: "/")
        Task { await loadContents() }
    }

    private func loadBranches() async {
        guard let client = appState.apiClient else { return }
        if let fetched = try? await client.fetchBranches(owner: repo.owner.login, repo: repo.name) {
            branches = fetched
        }
    }

    private func loadContents() async {
        guard let client = appState.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            items = try await client.fetchDirectoryContents(
                owner: repo.owner.login,
                repo: repo.name,
                path: currentPath,
                branch: activeBranch
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmDelete(_ item: GitHubContentItem) async {
        guard let client = appState.apiClient else { return }
        isDeleting = true
        errorMessage = nil
        defer {
            isDeleting = false
            fileToDelete = nil
        }

        statusBanner = nil
        do {
            try await client.deleteFile(
                owner: repo.owner.login,
                repo: repo.name,
                path: item.path,
                branch: activeBranch,
                sha: item.sha,
                commitMessage: "Delete \(item.name) via GitLite"
            )
            items.removeAll { $0.path == item.path }
            statusBanner = "Đã xóa \(item.name) và commit thành công."
            await loadContents()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func iconForFile(_ name: String) -> String {
        let lower = name.lowercased()
        if lower.hasSuffix(".swift") || lower.hasSuffix(".py") || lower.hasSuffix(".js") || lower.hasSuffix(".ts") || lower.hasSuffix(".html") || lower.hasSuffix(".css") {
            return "chevron.left.forwardslash.chevron.right"
        } else if lower.hasSuffix(".yml") || lower.hasSuffix(".yaml") || lower.hasSuffix(".json") || lower.hasSuffix(".plist") {
            return "gearshape.fill"
        } else if lower.hasSuffix(".md") || lower.hasSuffix(".txt") {
            return "doc.text.fill"
        } else if lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") {
            return "photo.fill"
        }
        return "doc.fill"
    }
}

struct FileEditorView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo
    let branch: String
    let filePath: String
    let isNewFile: Bool

    @State private var text: String = ""
    @State private var originalText: String = ""
    @State private var currentSHA: String? = nil

    @State private var isLoading = false
    @State private var isSaving = false
    @State private var fontSize: CGFloat = 13
    @State private var errorMessage: String?
    @State private var statusBanner: String?

    @State private var showCommitAlert = false
    @State private var commitMessage = ""

    private var fileName: String {
        (filePath as NSString).lastPathComponent
    }

    private var hasUnsavedChanges: Bool {
        isNewFile ? !text.isEmpty : (text != originalText)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Thanh thông tin file & chỉnh cỡ chữ
            HStack(spacing: 10) {
                Text(filePath)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)

                Spacer()

                Button {
                    fontSize = max(10, fontSize - 1)
                } label: {
                    Text("A-")
                        .font(.caption.bold())
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    fontSize = min(22, fontSize + 1)
                } label: {
                    Text("A+")
                        .font(.caption.bold())
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    UIPasteboard.general.string = text
                    statusBanner = "Đã copy toàn bộ nội dung file."
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemBackground))

            if let banner = statusBanner {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(banner)
                        .font(.caption)
                    Spacer()
                    Button {
                        statusBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color.green.opacity(0.12))
            }

            if let error = errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    if !isNewFile {
                        Button("Thử tải lại") {
                            Task { await loadFile() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isLoading {
                ProgressView("Đang tải \(fileName)...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                TextEditor(text: $text)
                    .font(.system(size: fontSize, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(6)
            }
        }
        .navigationTitle(fileName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    commitMessage = isNewFile ? "Create \(fileName)" : "Update \(fileName)"
                    showCommitAlert = true
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Lưu")
                            .fontWeight(.semibold)
                    }
                }
                .disabled(isSaving || isLoading || errorMessage != nil || (!hasUnsavedChanges && !isNewFile))
            }
        }
        .task {
            if !isNewFile {
                await loadFile()
            }
        }
        .alert("Commit & Lưu thay đổi", isPresented: $showCommitAlert) {
            TextField("Commit message", text: $commitMessage)
            Button("Lưu lên GitHub") {
                Task { await saveFile() }
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Ghi trực tiếp vào nhánh \(branch).")
        }
    }

    private func loadFile() async {
        guard let client = appState.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let result = try await client.fetchFileText(
                owner: repo.owner.login,
                repo: repo.name,
                path: filePath,
                branch: branch
            )
            text = result.text
            originalText = result.text
            currentSHA = result.sha
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveFile() async {
        guard let client = appState.apiClient else { return }
        isSaving = true
        errorMessage = nil
        statusBanner = nil
        defer { isSaving = false }

        let msg = commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Update \(fileName) via GitLite"
            : commitMessage.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let res = try await client.saveFileText(
                owner: repo.owner.login,
                repo: repo.name,
                path: filePath,
                branch: branch,
                text: text,
                sha: currentSHA,
                commitMessage: msg
            )
            currentSHA = res.content?.sha ?? currentSHA
            originalText = text
            let shortCommit = String(res.commit.sha.prefix(7))
            statusBanner = "Đã lưu & commit thành công (\(shortCommit))"
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
