import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum ActiveDocumentPicker: Identifiable {
    case zip
    case files

    var id: Int {
        switch self {
        case .zip: return 1
        case .files: return 2
        }
    }
}

private struct ShareFileItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct DocumentPickerSheet: UIViewControllerRepresentable {
    let contentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            let fm = FileManager.default
            let stagingDir = fm.temporaryDirectory.appendingPathComponent("GitLitePick_\(UUID().uuidString)")
            try? fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

            var copiedURLs: [URL] = []
            for url in urls {
                let dest = stagingDir.appendingPathComponent(url.lastPathComponent)
                try? fm.removeItem(at: dest)
                if (try? fm.copyItem(at: url, to: dest)) != nil {
                    copiedURLs.append(dest)
                }
            }
            onPick(copiedURLs)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}

struct RepoWorkspaceView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var releaseMonitor: ReleaseMonitorService
    let repo: GitHubRepo

    @State private var selectedTab = 0
    @State private var showVisibilityDialog = false
    @State private var isUpdatingVisibility = false
    @State private var visibilityToast: String?
    @State private var visibilityToastIsError = false

    private var currentRepo: GitHubRepo {
        appState.repos.first(where: { $0.id == repo.id }) ?? repo
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                WorkspaceTabButton(title: "Push", icon: "arrow.up.circle.fill", isSelected: selectedTab == 0) {
                    selectedTab = 0
                }
                WorkspaceTabButton(title: "Files", icon: "folder.fill", isSelected: selectedTab == 1) {
                    selectedTab = 1
                }
                WorkspaceTabButton(title: "Commits", icon: "clock.arrow.circlepath", isSelected: selectedTab == 2) {
                    selectedTab = 2
                }
                WorkspaceTabButton(title: "Releases", icon: "shippingbox.fill", isSelected: selectedTab == 3) {
                    selectedTab = 3
                }
                WorkspaceTabButton(title: "Actions", icon: "play.circle.fill", isSelected: selectedTab == 4) {
                    selectedTab = 4
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemBackground))

            switch selectedTab {
            case 0:
                PushView(
                    repo: repo,
                    onOpenReleases: { selectedTab = 3 },
                    onOpenActions: { selectedTab = 4 }
                )
            case 1:
                FileBrowserView(repo: repo)
            case 2:
                CommitsView(
                    repo: repo,
                    onOpenActions: { selectedTab = 4 }
                )
            case 3:
                ReleasesView(repo: repo)
            default:
                ActionsView(repo: repo)
            }
        }
        .navigationTitle(currentRepo.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showVisibilityDialog = true
                } label: {
                    if isUpdatingVisibility {
                        ProgressView()
                    } else {
                        Label(
                            currentRepo.isPrivate ? "Private" : "Public",
                            systemImage: currentRepo.isPrivate ? "lock.fill" : "globe"
                        )
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(currentRepo.isPrivate ? .orange : .green)
                    }
                }
                .disabled(isUpdatingVisibility)
            }
        }
        .confirmationDialog(
            "Đổi quyền riêng tư cho \(currentRepo.name)?",
            isPresented: $showVisibilityDialog,
            titleVisibility: .visible
        ) {
            let nextPrivate = !currentRepo.isPrivate
            Button(nextPrivate ? "Chuyển sang Private (Riêng tư)" : "Chuyển sang Public (Công khai)") {
                Task {
                    isUpdatingVisibility = true
                    let ok = await appState.updateVisibility(for: currentRepo, toPrivate: nextPrivate)
                    isUpdatingVisibility = false
                    if ok {
                        showVisibilityToast("Đã chuyển \(currentRepo.name) sang \(nextPrivate ? "Private" : "Public")!", isError: false)
                    } else {
                        showVisibilityToast(appState.errorMessage ?? "Không thể đổi quyền riêng tư.", isError: true)
                    }
                }
            }
            Button("Hủy", role: .cancel) {}
        }
        .overlay(alignment: .top) {
            if let msg = visibilityToast {
                HStack(spacing: 8) {
                    Image(systemName: visibilityToastIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(.white)
                    Text(msg)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(visibilityToastIsError ? Color.red.opacity(0.92) : Color.green.opacity(0.92))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if let alertMsg = releaseMonitor.latestAlertMessage {
                HStack(spacing: 10) {
                    Image(systemName: "bell.badge.fill")
                        .foregroundStyle(.white)
                    Text(alertMsg)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Button("Mở") {
                        selectedTab = 3
                        withAnimation { releaseMonitor.latestAlertMessage = nil }
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white)
                    .foregroundStyle(.blue)
                    .clipShape(Capsule())

                    Button {
                        withAnimation { releaseMonitor.latestAlertMessage = nil }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.bold())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.blue.opacity(0.95))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private func showVisibilityToast(_ message: String, isError: Bool) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            visibilityToastIsError = isError
            visibilityToast = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await MainActor.run {
                if visibilityToast == message {
                    withAnimation { visibilityToast = nil }
                }
            }
        }
    }
}

struct PushView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var releaseMonitor: ReleaseMonitorService
    let repo: GitHubRepo
    let onOpenReleases: () -> Void
    let onOpenActions: () -> Void

    @State private var branches: [GitHubBranch] = []
    @State private var selectedBranch: String = ""
    @State private var stagedFiles: [StagedFile] = []
    @State private var targetPrefix: String = ""
    @State private var stripZipRootFolder: Bool = false
    @State private var commitMessage: String = ""
    @FocusState private var isTextFieldFocused: Bool

    @State private var activePicker: ActiveDocumentPicker?
    @State private var isImporting = false
    @State private var editingFileIndex: Int?
    @State private var editingPathText: String = ""

    @State private var isPushing = false
    @State private var progressText = ""
    @State private var progressValue: Double = 0
    @State private var errorMessage: String?
    @State private var lastCommitSHA: String?

    var body: some View {
        Form {
            Section("Nhánh & Thư mục đích") {
                if branches.isEmpty {
                    HStack {
                        Text("Nhánh")
                        Spacer()
                        Text(selectedBranch.isEmpty ? repo.defaultBranch : selectedBranch)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Nhánh", selection: $selectedBranch) {
                        ForEach(branches) { branch in
                            Text(branch.name).tag(branch.name)
                        }
                    }
                }

                TextField("Thư mục đích (để trống = thư mục gốc)", text: $targetPrefix)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .focused($isTextFieldFocused)
                    .submitLabel(.done)
                    .onSubmit { isTextFieldFocused = false }

                Toggle("Bỏ thư mục gốc bọc ngoài file ZIP", isOn: $stripZipRootFolder)
            }

            Section {
                Button {
                    activePicker = .zip
                } label: {
                    HStack {
                        Image(systemName: "doc.zipper")
                            .font(.title3)
                        Text("Chọn file .zip (tự giải nén)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                    }
                    .padding(.vertical, 9)
                    .padding(.horizontal, 12)
                    .background(Color.blue.opacity(0.1))
                    .foregroundStyle(.blue)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.blue.opacity(0.4), lineWidth: 1.2)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                .disabled(isImporting || isPushing)

                Button {
                    activePicker = .files
                } label: {
                    HStack {
                        Image(systemName: "doc.badge.plus")
                            .font(.title3)
                        Text("Chọn file lẻ (nhiều file)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                    }
                    .padding(.vertical, 9)
                    .padding(.horizontal, 12)
                    .background(Color.indigo.opacity(0.1))
                    .foregroundStyle(.indigo)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.indigo.opacity(0.4), lineWidth: 1.2)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                .disabled(isImporting || isPushing)

                if isImporting {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Đang đọc & giải nén file...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Chọn file để đẩy lên")
            }

            if !stagedFiles.isEmpty {
                Section {
                    ForEach(Array(stagedFiles.enumerated()), id: \.element.id) { index, file in
                        Button {
                            editingFileIndex = index
                            editingPathText = file.relativePath
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(effectivePath(for: file.relativePath))
                                        .font(.system(.footnote, design: .monospaced))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    Text(file.formattedSize)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "pencil")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        stagedFiles.remove(atOffsets: offsets)
                    }

                    Button(role: .destructive) {
                        stagedFiles.removeAll()
                    } label: {
                        Label("Xóa tất cả danh sách", systemImage: "trash")
                    }
                } header: {
                    Text("Sẵn sàng push (\(stagedFiles.count) file)")
                } footer: {
                    Text("Chạm vào từng file để sửa đường dẫn đích, vuốt sang trái để bỏ bớt.")
                }
            }

            Section("Commit & Push") {
                TextField("Commit message (mặc định: Update files via GitLite)", text: $commitMessage)
                    .focused($isTextFieldFocused)
                    .submitLabel(.done)
                    .onSubmit { isTextFieldFocused = false }

                if isPushing {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: progressValue)
                        Text(progressText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Button {
                    isTextFieldFocused = false
                    Task { await performPush() }
                } label: {
                    HStack(spacing: 8) {
                        Spacer()
                        if isPushing {
                            ProgressView()
                                .tint(.white)
                            Text("Đang đẩy lên GitHub...")
                                .font(.headline)
                        } else {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title3)
                            Text("Commit & Push (\(stagedFiles.count) file)")
                                .font(.headline)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 11)
                    .background((isPushing || isImporting || stagedFiles.isEmpty) ? Color.gray.opacity(0.45) : Color.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                .disabled(isPushing || isImporting || stagedFiles.isEmpty)
            }

            if let error = errorMessage {
                Section {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if let sha = lastCommitSHA {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Push thành công! Commit: \(String(sha.prefix(7)))", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.subheadline.weight(.semibold))

                        HStack(spacing: 16) {
                            Button("Xem Actions →") {
                                onOpenActions()
                            }
                            Button("Mở Releases →") {
                                onOpenReleases()
                            }
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
        .modifier(CompactListModifier())
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Xong") {
                    isTextFieldFocused = false
                }
                .fontWeight(.semibold)
            }
        }
        .task {
            selectedBranch = repo.defaultBranch
            importPendingSharedIfAny()
            await loadBranches()
        }

        .sheet(item: $activePicker) { picker in
            switch picker {
            case .zip:
                DocumentPickerSheet(
                    contentTypes: [.zip, .archive],
                    allowsMultipleSelection: false,
                    onPick: { urls in
                        activePicker = nil
                        handlePickedZip(urls)
                    },
                    onCancel: {
                        activePicker = nil
                    }
                )
                .ignoresSafeArea()
            case .files:
                DocumentPickerSheet(
                    contentTypes: [.item],
                    allowsMultipleSelection: true,
                    onPick: { urls in
                        activePicker = nil
                        handlePickedFiles(urls)
                    },
                    onCancel: {
                        activePicker = nil
                    }
                )
                .ignoresSafeArea()
            }
        }
        .alert("Sửa đường dẫn trên Repo", isPresented: Binding(
            get: { editingFileIndex != nil },
            set: { if !$0 { editingFileIndex = nil } }
        )) {
            TextField("VD: Sources/App.swift", text: $editingPathText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Lưu") {
                if let idx = editingFileIndex, stagedFiles.indices.contains(idx) {
                    let clean = editingPathText.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
                    if !clean.isEmpty {
                        stagedFiles[idx].relativePath = clean
                    }
                }
                editingFileIndex = nil
            }
            Button("Hủy", role: .cancel) {
                editingFileIndex = nil
            }
        }
    }

    private func effectivePath(for relativePath: String) -> String {
        let prefix = targetPrefix.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let cleanRel = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return prefix.isEmpty ? cleanRel : "\(prefix)/\(cleanRel)"
    }


    private func importPendingSharedIfAny() {
        let shared = appState.consumePendingSharedURLs()
        guard !shared.isEmpty else { return }

        let zipURLs = shared.filter { $0.pathExtension.lowercased() == "zip" }
        let otherURLs = shared.filter { $0.pathExtension.lowercased() != "zip" }

        for zipURL in zipURLs {
            handlePickedZip([zipURL])
        }
        if !otherURLs.isEmpty {
            handlePickedFiles(otherURLs)
        }
    }

    private func loadBranches() async {
        guard let client = appState.apiClient else { return }
        if let fetched = try? await client.fetchBranches(owner: repo.owner.login, repo: repo.name) {
            branches = fetched
            if !fetched.contains(where: { $0.name == selectedBranch }), let first = fetched.first {
                selectedBranch = first.name
            }
        }
    }

    private func handlePickedZip(_ urls: [URL]) {
        guard let zipURL = urls.first else { return }
        errorMessage = nil
        lastCommitSHA = nil
        isImporting = true
        let stripRoot = stripZipRootFolder

        Task.detached(priority: .userInitiated) {
            defer {
                try? FileManager.default.removeItem(at: zipURL.deletingLastPathComponent())
            }
            do {
                let extracted = try ZipExtractor.extractFiles(
                    from: zipURL,
                    stripSingleRootFolder: stripRoot
                )
                await MainActor.run {
                    self.mergeStagedFiles(extracted)
                    self.isImporting = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Lỗi giải nén ZIP: \(error.localizedDescription)"
                    self.isImporting = false
                }
            }
        }
    }

    private func handlePickedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        errorMessage = nil
        lastCommitSHA = nil
        isImporting = true

        Task.detached(priority: .userInitiated) {
            defer {
                if let parent = urls.first?.deletingLastPathComponent() {
                    try? FileManager.default.removeItem(at: parent)
                }
            }
            var newFiles: [StagedFile] = []
            for url in urls {
                if let data = try? Data(contentsOf: url) {
                    newFiles.append(StagedFile(relativePath: url.lastPathComponent, data: data))
                }
            }
            let resultFiles = newFiles
            await MainActor.run {
                self.mergeStagedFiles(resultFiles)
                self.isImporting = false
            }
        }
    }

    private func mergeStagedFiles(_ incoming: [StagedFile]) {
        var map = Dictionary(uniqueKeysWithValues: stagedFiles.map { ($0.relativePath, $0) })
        for file in incoming {
            map[file.relativePath] = file
        }
        stagedFiles = map.values.sorted {
            $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
        }
    }

    private func performPush() async {
        guard let client = appState.apiClient else { return }
        isPushing = true
        errorMessage = nil
        lastCommitSHA = nil
        progressValue = 0.02
        progressText = "Đang chuẩn bị..."
        defer { isPushing = false }

        let finalMessage = commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Update files via GitLite"
            : commitMessage.trimmingCharacters(in: .whitespacesAndNewlines)

        let preparedFiles = stagedFiles.map { file in
            StagedFile(relativePath: effectivePath(for: file.relativePath), data: file.data)
        }

        do {
            let sha = try await client.pushFilesAsSingleCommit(
                owner: repo.owner.login,
                repo: repo.name,
                branch: selectedBranch.isEmpty ? repo.defaultBranch : selectedBranch,
                files: preparedFiles,
                commitMessage: finalMessage
            ) { status, value in
                Task { @MainActor in
                    self.progressText = status
                    self.progressValue = value
                }
            }
            lastCommitSHA = sha
            stagedFiles.removeAll()
            commitMessage = ""
            releaseMonitor.startWatching(repo: repo, client: client)
            onOpenActions()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ReleasesView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var releaseMonitor: ReleaseMonitorService
    let repo: GitHubRepo

    @State private var releases: [GitHubRelease] = []
    @State private var onlyWithAssets = true
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var downloadingAssetId: Int?
    @State private var downloadProgress: Double = 0
    @State private var shareFileItem: ShareFileItem?

    private var displayedReleases: [GitHubRelease] {
        let sorted = releases.sorted { $0.sortDateString > $1.sortDateString }
        if onlyWithAssets {
            return sorted.filter { !$0.assets.isEmpty }
        }
        return sorted
    }

    var body: some View {
        List {
            // Thanh nút gọn nằm ngang: Làm mới & Báo Release mới + lọc bản có file
            Section {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Button {
                            Task { await loadReleases() }
                        } label: {
                            HStack(spacing: 5) {
                                if isLoading {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text("Làm mới")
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
                        .disabled(isLoading)

                        Button {
                            if releaseMonitor.isWatching(repo) {
                                releaseMonitor.stopWatching(repo: repo)
                            } else if let client = appState.apiClient {
                                releaseMonitor.startWatching(repo: repo, client: client)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: releaseMonitor.isWatching(repo) ? "bell.badge.fill" : "bell")
                                Text(releaseMonitor.isWatching(repo) ? "Đang canh (15p)" : "Báo Release mới")
                                    .lineLimit(1)
                            }
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(releaseMonitor.isWatching(repo) ? Color.orange.opacity(0.15) : Color(.tertiarySystemFill))
                            .foregroundStyle(releaseMonitor.isWatching(repo) ? .orange : .primary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(releaseMonitor.isWatching(repo) ? Color.orange.opacity(0.45) : Color.secondary.opacity(0.3), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                    }

                    Toggle("Chỉ hiện bản có file đính kèm (.ipa, .zip...)", isOn: $onlyWithAssets)
                        .font(.caption)
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
            }

            if let error = errorMessage {
                Section {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            if isLoading && releases.isEmpty {
                HStack {
                    Spacer()
                    ProgressView("Đang tải Releases...")
                        .font(.footnote)
                    Spacer()
                }
                .padding(.vertical, 16)
            } else if displayedReleases.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(releases.isEmpty ? "Chưa có Release nào." : "Không có bản nào chứa file đính kèm.")
                        .font(.subheadline.weight(.semibold))
                    Text(releases.isEmpty
                         ? "Khi workflow build xong và xuất bản Release, file .ipa sẽ hiện tại đây để tải thẳng về máy."
                         : "Tắt công tắc lọc bên trên để xem cả các bản Release trống/nháp.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                Section("Danh sách phát hành (\(displayedReleases.count))") {
                    ForEach(displayedReleases) { release in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(release.name?.isEmpty == false ? (release.name ?? release.tagName) : release.tagName)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if release.draft == true {
                                    Text("Draft")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.18))
                                        .foregroundStyle(.orange)
                                        .clipShape(Capsule())
                                }

                                Spacer()

                                if let dateStr = release.publishedAt ?? release.createdAt {
                                    Text(formatClockAndRelative(dateStr))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            // Hiển thị ghi chú / mô tả commit hoặc workflow sinh ra bản Release này
                            if let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                                Text(notes.replacingOccurrences(of: "\n", with: " • "))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }

                            if release.assets.isEmpty {
                                Text("Không có file đính kèm.")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            } else {
                                ForEach(release.assets) { asset in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 8) {
                                            Image(systemName: asset.name.lowercased().hasSuffix(".ipa") ? "app.badge.fill" : "doc.fill")
                                                .font(.subheadline)
                                                .foregroundStyle(asset.name.lowercased().hasSuffix(".ipa") ? .blue : .secondary)

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(asset.name)
                                                    .font(.footnote.weight(.semibold))
                                                    .lineLimit(1)
                                                Text(asset.formattedSize)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }

                                            Spacer(minLength: 6)

                                            Button {
                                                Task { await download(asset: asset) }
                                            } label: {
                                                HStack(spacing: 4) {
                                                    if downloadingAssetId == asset.id {
                                                        ProgressView()
                                                            .controlSize(.mini)
                                                            .tint(.white)
                                                    } else {
                                                        Image(systemName: "arrow.down.circle.fill")
                                                        Text("Tải")
                                                    }
                                                }
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(Color.blue)
                                                .foregroundStyle(.white)
                                                .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(downloadingAssetId != nil)
                                        }

                                        if downloadingAssetId == asset.id {
                                            ProgressView(value: downloadProgress)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 2)
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    }
                }
            }
        }
        .modifier(CompactListModifier())
        .refreshable {
            await loadReleases()
        }
        .task {
            await loadReleases()
        }
        .sheet(item: $shareFileItem) { item in
            ShareSheet(items: [item.url])
        }
    }

    private func loadReleases() async {
        guard let client = appState.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            releases = try await client.fetchReleases(owner: repo.owner.login, repo: repo.name)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func download(asset: GitHubReleaseAsset) async {
        guard let client = appState.apiClient else { return }
        downloadingAssetId = asset.id
        downloadProgress = 0
        errorMessage = nil
        defer { downloadingAssetId = nil }

        do {
            let localURL = try await client.downloadReleaseAsset(asset: asset) { ratio in
                Task { @MainActor in
                    self.downloadProgress = ratio
                }
            }
            shareFileItem = ShareFileItem(url: localURL)
        } catch {
            errorMessage = "Lỗi tải \(asset.name): \(error.localizedDescription)"
        }
    }
}

struct ActionsView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo

    @State private var runs: [WorkflowRun] = []
    @State private var selectedWorkflowName: String = "Tất cả"
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var cancellingRunId: Int?
    @State private var runPendingCancel: WorkflowRun?
    @State private var cancelNotice: String?

    private var workflowNames: [String] {
        var unique: [String] = []
        for run in runs {
            let wf = run.name ?? "Workflow"
            if !unique.contains(wf) {
                unique.append(wf)
            }
        }
        return ["Tất cả"] + unique
    }

    private var filteredRuns: [WorkflowRun] {
        if selectedWorkflowName == "Tất cả" {
            return runs
        }
        return runs.filter { ($0.name ?? "Workflow") == selectedWorkflowName }
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Button {
                        Task { await loadRuns() }
                    } label: {
                        HStack(spacing: 6) {
                            if isLoading {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                            Text(isLoading ? "Đang cập nhật..." : "Làm mới tiến độ build")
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
                    .disabled(isLoading)

                    if workflowNames.count > 2 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(workflowNames, id: \.self) { wfName in
                                    let active = selectedWorkflowName == wfName
                                    Button {
                                        selectedWorkflowName = wfName
                                    } label: {
                                        Text(wfName)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(active ? Color.blue : Color(.tertiarySystemFill))
                                            .foregroundStyle(active ? .white : .primary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
            }

            if let notice = cancelNotice {
                Section {
                    Label(notice, systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }

            if let error = errorMessage {
                Section {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if isLoading && runs.isEmpty {
                HStack {
                    Spacer()
                    ProgressView("Đang tải GitHub Actions...")
                    Spacer()
                }
                .padding(.vertical, 20)
            } else if filteredRuns.isEmpty {
                Text("Chưa có lượt chạy GitHub Actions nào.")
                    .foregroundStyle(.secondary)
            } else {
                Section("Lịch sử chạy (\(filteredRuns.count))") {
                    ForEach(filteredRuns) { run in
                        VStack(alignment: .leading, spacing: 6) {
                            NavigationLink(destination: ActionRunDetailView(repo: repo, run: run)) {
                                HStack(alignment: .top, spacing: 10) {
                                    statusIcon(status: run.status, conclusion: run.conclusion)
                                        .font(.title3)
                                        .padding(.top, 2)

                                    VStack(alignment: .leading, spacing: 4) {
                                        // Tên Workflow + số lần chạy (#334)
                                        HStack(spacing: 6) {
                                            Text(run.name ?? "Workflow")
                                                .font(.caption2.weight(.bold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.indigo.opacity(0.14))
                                                .foregroundStyle(.indigo)
                                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                                .lineLimit(1)

                                            if let num = run.runNumber {
                                                Text("#\(num)")
                                                    .font(.caption2.monospaced().weight(.semibold))
                                                    .foregroundStyle(.secondary)
                                            }

                                            Spacer()

                                            if let started = run.runStartedAt ?? run.createdAt {
                                                Text(formatClockAndRelative(started))
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }

                                        // Tiêu đề commit
                                        Text(run.displayTitle ?? run.name ?? "Workflow")
                                            .font(.footnote.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)

                                        // Nhánh + Commit SHA + Trạng thái
                                        HStack(spacing: 6) {
                                            if let branch = run.headBranch {
                                                Text(branch)
                                            }
                                            if let sha = run.headSha {
                                                Text("•")
                                                Text(String(sha.prefix(7)))
                                                    .font(.system(.caption2, design: .monospaced))
                                            }
                                            Text("•")
                                            Text(statusLabel(status: run.status, conclusion: run.conclusion))
                                        }
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            if run.isCancellable {
                                HStack {
                                    Spacer()
                                    Button {
                                        runPendingCancel = run
                                    } label: {
                                        HStack(spacing: 4) {
                                            if cancellingRunId == run.id {
                                                ProgressView()
                                                    .controlSize(.mini)
                                            } else {
                                                Image(systemName: "stop.circle.fill")
                                            }
                                            Text(cancellingRunId == run.id ? "Đang hủy..." : "Hủy lượt chạy")
                                        }
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.red.opacity(0.12))
                                        .foregroundStyle(.red)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(Color.red.opacity(0.4), lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(cancellingRunId != nil)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    }
                }
            }
        }
        .modifier(CompactListModifier())
        .refreshable {
            await loadRuns()
        }
        .task {
            await loadRuns()
        }
        .alert("Hủy lượt chạy Action?", isPresented: Binding(
            get: { runPendingCancel != nil },
            set: { if !$0 { runPendingCancel = nil } }
        )) {
            Button("Hủy ngay", role: .destructive) {
                if let target = runPendingCancel {
                    runPendingCancel = nil
                    Task { await cancelRun(target) }
                }
            }
            Button("Đóng", role: .cancel) {
                runPendingCancel = nil
            }
        } message: {
            if let target = runPendingCancel {
                Text("Dừng lượt chạy \"\(target.name ?? "Workflow")\"\(target.runNumber.map { " #\($0)" } ?? "") đang chạy trên nhánh \(target.headBranch ?? repo.defaultBranch)?")
            }
        }
    }

    private func loadRuns() async {
        guard let client = appState.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            runs = try await client.fetchWorkflowRuns(owner: repo.owner.login, repo: repo.name)
            if !workflowNames.contains(selectedWorkflowName) {
                selectedWorkflowName = "Tất cả"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func cancelRun(_ run: WorkflowRun) async {
        guard let client = appState.apiClient else { return }
        cancellingRunId = run.id
        errorMessage = nil
        cancelNotice = nil
        defer { cancellingRunId = nil }

        do {
            try await client.cancelWorkflowRun(owner: repo.owner.login, repo: repo.name, runId: run.id)
            cancelNotice = "Đã gửi lệnh hủy \(run.name ?? "Workflow")\(run.runNumber.map { " #\($0)" } ?? ""). GitHub sẽ dừng sau vài giây."
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await loadRuns()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ActionRunDetailView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo
    let run: WorkflowRun

    @State private var jobs: [WorkflowJob] = []
    @State private var isLoading = false
    @State private var isCancelling = false
    @State private var showCancelAlert = false
    @State private var cancelNotice: String?
    @State private var errorMessage: String?
    @State private var autoRefresh = true
    @State private var selectedLogJob: WorkflowJob?

    private var isStillRunning: Bool {
        if jobs.isEmpty {
            return run.status != "completed"
        }
        return jobs.contains { $0.status != "completed" }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    statusIcon(status: run.status, conclusion: run.conclusion)
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(run.displayTitle ?? run.name ?? "Workflow")
                            .font(.subheadline.weight(.semibold))
                        Text("\(run.name ?? "Workflow")\(run.runNumber.map { " #\($0)" } ?? "") • \(run.headBranch ?? repo.defaultBranch)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.indigo)
                        if let started = run.runStartedAt ?? run.createdAt {
                            Text("Bắt đầu: \(formatClockAndRelative(started))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if isStillRunning {
                    Button {
                        showCancelAlert = true
                    } label: {
                        HStack(spacing: 6) {
                            Spacer()
                            if isCancelling {
                                ProgressView().controlSize(.mini)
                                Text("Đang gửi lệnh hủy...")
                            } else {
                                Image(systemName: "stop.circle.fill")
                                Text("Hủy lượt chạy Action này")
                            }
                            Spacer()
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.vertical, 8)
                        .background(Color.red.opacity(0.12))
                        .foregroundStyle(.red)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.red.opacity(0.45), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .disabled(isCancelling)
                }

                if let notice = cancelNotice {
                    Label(notice, systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }

                Toggle("Tự cập nhật mỗi 5 giây khi đang build", isOn: $autoRefresh)

                if let url = URL(string: run.htmlUrl) {
                    Link(destination: url) {
                        Label("Mở trên Safari", systemImage: "safari")
                    }
                }
            }

            if let error = errorMessage {
                Section {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if isLoading && jobs.isEmpty {
                HStack {
                    Spacer()
                    ProgressView("Đang tải chi tiết các bước build...")
                    Spacer()
                }
                .padding(.vertical, 20)
            } else {
                ForEach(jobs) { job in
                    Section {
                        if let steps = job.steps, !steps.isEmpty {
                            ForEach(steps) { step in
                                HStack(spacing: 10) {
                                    statusIcon(status: step.status, conclusion: step.conclusion)
                                        .font(.subheadline)
                                    Text("\(step.number). \(step.name)")
                                        .font(.footnote)
                                        .foregroundStyle(step.conclusion == "failure" ? .red : .primary)
                                    Spacer()
                                }
                            }
                        }

                        Button {
                            selectedLogJob = job
                        } label: {
                            Label(
                                job.conclusion == "failure" ? "Xem & Copy Log lỗi" : "Xem & Copy Log build",
                                systemImage: "doc.text.magnifyingglass"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(job.conclusion == "failure" ? .red : .blue)
                        }
                    } header: {
                        HStack {
                            Text(job.name)
                            Spacer()
                            Text(statusLabel(status: job.status, conclusion: job.conclusion))
                        }
                    }
                }
            }
        }
        .navigationTitle("Tiến độ Build")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await loadJobs() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
        }
        .refreshable {
            await loadJobs()
        }
        .task {
            await loadJobs()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if autoRefresh && isStillRunning {
                    await loadJobs()
                }
            }
        }
        .alert("Hủy lượt chạy Action?", isPresented: $showCancelAlert) {
            Button("Hủy ngay", role: .destructive) {
                Task { await cancelCurrentRun() }
            }
            Button("Đóng", role: .cancel) {}
        } message: {
            Text("Dừng lượt chạy \"\(run.name ?? "Workflow")\"\(run.runNumber.map { " #\($0)" } ?? "") đang chạy?")
        }
        .sheet(item: $selectedLogJob) { job in
            NavigationStack {
                JobLogViewerView(repo: repo, job: job)
            }
        }
    }

    private func loadJobs() async {
        guard let client = appState.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            jobs = try await client.fetchWorkflowJobs(owner: repo.owner.login, repo: repo.name, runId: run.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func cancelCurrentRun() async {
        guard let client = appState.apiClient else { return }
        isCancelling = true
        errorMessage = nil
        cancelNotice = nil
        defer { isCancelling = false }

        do {
            try await client.cancelWorkflowRun(owner: repo.owner.login, repo: repo.name, runId: run.id)
            cancelNotice = "Đã gửi lệnh hủy lượt chạy Action. Đang chờ GitHub dừng..."
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await loadJobs()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct JobLogViewerView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    let repo: GitHubRepo
    let job: WorkflowJob

    @State private var fullLog = ""
    @State private var showErrorsOnly = true
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var copyToast: String?

    private var displayedLog: String {
        guard !fullLog.isEmpty else { return "" }
        if !showErrorsOnly {
            return fullLog
        }
        let lines = fullLog.components(separatedBy: .newlines)
        let errorIndices = lines.indices.filter { idx in
            let lower = lines[idx].lowercased()
            return lower.contains("error:") || lower.contains("##[error]") || lower.contains("** build failed **")
        }
        if errorIndices.isEmpty {
            return lines.suffix(120).joined(separator: "\n")
        }
        var picked = IndexSet()
        for idx in errorIndices {
            let start = max(0, idx - 3)
            let end = min(lines.count - 1, idx + 8)
            picked.insert(integersIn: start...end)
        }
        return picked.map { lines[$0] }.joined(separator: "\n")
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Hiển thị", selection: $showErrorsOnly) {
                Text("Tóm tắt lỗi").tag(true)
                Text("Toàn bộ log").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            if let toast = copyToast {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(toast).font(.caption)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color.green.opacity(0.12))
            }

            if isLoading {
                ProgressView("Đang tải log build...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = errorMessage {
                VStack(spacing: 12) {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    Button("Thử tải lại") {
                        Task { await loadLog() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView([.vertical, .horizontal]) {
                    Text(displayedLog.isEmpty ? "Chưa có dữ liệu log." : displayedLog)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color(.systemBackground))
            }

            HStack(spacing: 12) {
                Button {
                    UIPasteboard.general.string = displayedLog
                    copyToast = showErrorsOnly ? "Đã copy phần log lỗi!" : "Đã copy toàn bộ log!"
                } label: {
                    Label(showErrorsOnly ? "Copy phần lỗi" : "Copy toàn bộ", systemImage: "doc.on.doc.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(fullLog.isEmpty)

                if showErrorsOnly {
                    Button {
                        UIPasteboard.general.string = fullLog
                        copyToast = "Đã copy toàn bộ log!"
                    } label: {
                        Text("Copy hết")
                    }
                    .buttonStyle(.bordered)
                    .disabled(fullLog.isEmpty)
                }
            }
            .padding()
            .background(Color(.secondarySystemBackground))
        }
        .navigationTitle(job.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Đóng") { dismiss() }
            }
        }
        .task {
            await loadLog()
        }
    }

    private func loadLog() async {
        guard let client = appState.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            fullLog = try await client.fetchJobLogs(owner: repo.owner.login, repo: repo.name, jobId: job.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

@ViewBuilder
private func statusIcon(status: String?, conclusion: String?) -> some View {
    switch (status, conclusion) {
    case ("completed", "success"):
        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
    case ("completed", "failure"):
        Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
    case ("completed", "cancelled"), ("completed", "skipped"):
        Image(systemName: "slash.circle.fill").foregroundStyle(.gray)
    default:
        Image(systemName: "clock.arrow.circlepath").foregroundStyle(.orange)
    }
}

private func statusLabel(status: String?, conclusion: String?) -> String {
    if status == "completed" {
        return conclusion ?? "completed"
    }
    return status ?? "queued"
}

private struct WorkspaceTabButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .padding(.horizontal, 2)
            .background(isSelected ? Color.blue : Color(.systemBackground))
            .foregroundStyle(isSelected ? .white : .primary)
            .overlay(
                RoundedRectangle(cornerRadius: 11)
                    .stroke(isSelected ? Color.blue : Color.secondary.opacity(0.35), lineWidth: isSelected ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 11))
            .shadow(color: isSelected ? Color.blue.opacity(0.28) : .clear, radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }
}

struct CompactListModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .listSectionSpacing(10)
                .environment(\.defaultMinListRowHeight, 34)
        } else {
            content
                .environment(\.defaultMinListRowHeight, 34)
        }
    }
}

func formatClockAndRelative(_ iso: String) -> String {
    let parser = ISO8601DateFormatter()
    guard let date = parser.date(from: iso) else { return "" }

    let clock = DateFormatter()
    clock.dateFormat = "HH:mm dd/MM"
    let clockStr = clock.string(from: date)

    let rel = RelativeDateTimeFormatter()
    rel.locale = Locale(identifier: "vi_VN")
    rel.unitsStyle = .abbreviated
    let relStr = rel.localizedString(for: date, relativeTo: Date())
    return "\(clockStr) • \(relStr)"
}
