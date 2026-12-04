import SwiftUI
import UniformTypeIdentifiers

struct RepoWorkspaceView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo

    @State private var selectedTab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("Chế độ", selection: $selectedTab) {
                Text("Commit & Push").tag(0)
                Text("GitHub Actions").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            if selectedTab == 0 {
                PushView(repo: repo, onOpenActions: { selectedTab = 1 })
            } else {
                ActionsView(repo: repo)
            }
        }
        .navigationTitle(repo.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PushView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo
    let onOpenActions: () -> Void

    @State private var branches: [GitHubBranch] = []
    @State private var selectedBranch: String = ""
    @State private var stagedFiles: [StagedFile] = []
    @State private var targetPrefix: String = ""
    @State private var stripZipRootFolder: Bool = false
    @State private var commitMessage: String = ""

    @State private var showZipImporter = false
    @State private var showFileImporter = false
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

                Toggle("Bỏ thư mục gốc bọc ngoài file ZIP", isOn: $stripZipRootFolder)
            }

            Section {
                Button {
                    showZipImporter = true
                } label: {
                    Label("Chọn file .zip (tự giải nén)", systemImage: "doc.zipper")
                }

                Button {
                    showFileImporter = true
                } label: {
                    Label("Chọn file lẻ (nhiều file)", systemImage: "doc.badge.plus")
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
                    Task { await performPush() }
                } label: {
                    HStack {
                        Spacer()
                        if isPushing {
                            ProgressView()
                                .padding(.trailing, 6)
                            Text("Đang đẩy lên GitHub...")
                        } else {
                            Image(systemName: "arrow.up.circle.fill")
                            Text("Commit & Push (\(stagedFiles.count) file)")
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(isPushing || stagedFiles.isEmpty)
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

                        Button("Xem tiến độ GitHub Actions →") {
                            onOpenActions()
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
        .task {
            selectedBranch = repo.defaultBranch
            await loadBranches()
        }
        .fileImporter(
            isPresented: $showZipImporter,
            allowedContentTypes: [.zip],
            allowsMultipleSelection: false
        ) { result in
            handleZipImport(result)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            handleSingleFilesImport(result)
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

    private func loadBranches() async {
        guard let client = appState.apiClient else { return }
        if let fetched = try? await client.fetchBranches(owner: repo.owner.login, repo: repo.name) {
            branches = fetched
            if !fetched.contains(where: { $0.name == selectedBranch }), let first = fetched.first {
                selectedBranch = first.name
            }
        }
    }

    private func handleZipImport(_ result: Result<[URL], Error>) {
        errorMessage = nil
        lastCommitSHA = nil
        switch result {
        case .success(let urls):
            guard let zipURL = urls.first else { return }
            let didStart = zipURL.startAccessingSecurityScopedResource()
            defer { if didStart { zipURL.stopAccessingSecurityScopedResource() } }

            do {
                let extracted = try ZipExtractor.extractFiles(
                    from: zipURL,
                    stripSingleRootFolder: stripZipRootFolder
                )
                mergeStagedFiles(extracted)
            } catch {
                errorMessage = "Lỗi giải nén ZIP: \(error.localizedDescription)"
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func handleSingleFilesImport(_ result: Result<[URL], Error>) {
        errorMessage = nil
        lastCommitSHA = nil
        switch result {
        case .success(let urls):
            var newFiles: [StagedFile] = []
            for url in urls {
                let didStart = url.startAccessingSecurityScopedResource()
                defer { if didStart { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    newFiles.append(StagedFile(relativePath: url.lastPathComponent, data: data))
                }
            }
            mergeStagedFiles(newFiles)
        case .failure(let error):
            errorMessage = error.localizedDescription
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
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ActionsView: View {
    @EnvironmentObject var appState: AppState
    let repo: GitHubRepo

    @State private var runs: [WorkflowRun] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            if let error = errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if isLoading && runs.isEmpty {
                HStack {
                    Spacer()
                    ProgressView("Đang tải GitHub Actions...")
                    Spacer()
                }
                .padding(.vertical, 24)
            } else if runs.isEmpty {
                Text("Chưa có lượt chạy GitHub Actions nào.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(runs) { run in
                    if let url = URL(string: run.htmlUrl) {
                        Link(destination: url) {
                            HStack(spacing: 12) {
                                statusIcon(for: run)
                                    .font(.title3)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(run.displayTitle ?? run.name ?? "Workflow")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)

                                    HStack(spacing: 8) {
                                        if let branch = run.headBranch {
                                            Text(branch)
                                        }
                                        Text("•")
                                        Text(statusLabel(for: run))
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }

                                Spacer()
                                Image(systemName: "safari")
                                    .foregroundStyle(.blue)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
        .refreshable {
            await loadRuns()
        }
        .task {
            await loadRuns()
        }
    }

    private func loadRuns() async {
        guard let client = appState.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            runs = try await client.fetchWorkflowRuns(owner: repo.owner.login, repo: repo.name)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @ViewBuilder
    private func statusIcon(for run: WorkflowRun) -> some View {
        switch (run.status, run.conclusion) {
        case ("completed", "success"):
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case ("completed", "failure"):
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case ("completed", "cancelled"):
            Image(systemName: "slash.circle.fill").foregroundStyle(.gray)
        default:
            Image(systemName: "clock.arrow.circlepath").foregroundStyle(.orange)
        }
    }

    private func statusLabel(for run: WorkflowRun) -> String {
        if run.status == "completed" {
            return run.conclusion ?? "completed"
        }
        return run.status ?? "queued"
    }
}
