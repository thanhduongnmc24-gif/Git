import Foundation

enum GitHubAPIError: LocalizedError {
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case emptyRepository
    case emptyFiles
    case binaryOrUnsupportedFile

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Đường dẫn API không hợp lệ."
        case .httpError(let code, let message):
            if code == 401 {
                return "Token không hợp lệ hoặc đã hết hạn (401)."
            } else if code == 403 {
                if !message.isEmpty {
                    return "Lỗi quyền truy cập (403): \(message)"
                }
                return "Token thiếu quyền truy cập (403). Hãy kiểm tra quyền của Token."
            } else if code == 409 {
                if !message.isEmpty {
                    return "Xung đột trạng thái (409): \(message)"
                }
                return "Xung đột phiên bản (409). File đã bị thay đổi trên GitHub, hãy tải lại."
            }
            return "Lỗi GitHub (\(code)): \(message)"
        case .emptyRepository:
            return "Repo chưa có commit nào trên nhánh này. Hãy tạo file README trên GitHub trước rồi push."
        case .emptyFiles:
            return "Chưa có file nào được chọn để đẩy lên."
        case .binaryOrUnsupportedFile:
            return "File này là định dạng nhị phân (ảnh, âm thanh, ipa...) hoặc quá lớn (> 1 MB), không thể mở bằng trình sửa văn bản."
        }
    }
}

private struct GitHubErrorPayload: Codable {
    let message: String?
}

private final class AssetDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    private let destinationURL: URL
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private var finished = false

    init(
        destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void,
        continuation: CheckedContinuation<URL, Error>
    ) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
        self.continuation = continuation
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        var redirected = request
        if request.url?.host != "api.github.com" {
            redirected.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        completionHandler(redirected)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesExpectedToWrite > 0 {
            let ratio = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            onProgress(min(max(ratio, 0), 1))
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard !finished else { return }
        finished = true
        defer { session.finishTasksAndInvalidate() }

        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            continuation?.resume(throwing: GitHubAPIError.httpError(
                statusCode: http.statusCode,
                message: "Không tải được file (mã \(http.statusCode))."
            ))
            continuation = nil
            return
        }

        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: location, to: destinationURL)
            continuation?.resume(returning: destinationURL)
        } catch {
            continuation?.resume(throwing: error)
        }
        continuation = nil
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard !finished else { return }
        finished = true
        defer { session.finishTasksAndInvalidate() }

        if let error = error {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume(throwing: GitHubAPIError.httpError(statusCode: 0, message: "Tải file bị gián đoạn."))
        }
        continuation = nil
    }
}


private final class RedirectStrippingDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        var redirected = request
        if request.url?.host != "api.github.com" {
            redirected.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        completionHandler(redirected)
    }
}

final class GitHubAPIClient {
    private let token: String
    private let baseURL = "https://api.github.com"
    private let session: URLSession

    init(token: String) {
        self.token = token
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 300
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        self.session = URLSession(configuration: config)
    }

    private func encodeRepoPath(_ path: String) -> String {
        path.split(separator: "/")
            .map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")
    }

    private func makeRequest(
        path: String,
        method: String = "GET",
        body: [String: Any]? = nil
    ) throws -> URLRequest {
        guard let url = URL(string: baseURL + path) else {
            throw GitHubAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("GitLite-iOS", forHTTPHeaderField: "User-Agent")

        if let body = body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    private func perform<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.httpError(statusCode: 0, message: "Phản hồi không hợp lệ.")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = (try? JSONDecoder().decode(GitHubErrorPayload.self, from: data).message)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw GitHubAPIError.httpError(statusCode: http.statusCode, message: msg)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func fetchUser() async throws -> GitHubUser {
        let req = try makeRequest(path: "/user")
        return try await perform(req, as: GitHubUser.self)
    }

    func fetchRepos() async throws -> [GitHubRepo] {
        let req = try makeRequest(path: "/user/repos?sort=pushed&direction=desc&per_page=100&affiliation=owner,collaborator")
        return try await perform(req, as: [GitHubRepo].self)
    }

    func createRepository(
        name: String,
        description: String,
        isPrivate: Bool,
        autoInit: Bool
    ) async throws -> GitHubRepo {
        var body: [String: Any] = [
            "name": name,
            "private": isPrivate,
            "auto_init": autoInit
        ]
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDesc.isEmpty {
            body["description"] = trimmedDesc
        }
        let req = try makeRequest(path: "/user/repos", method: "POST", body: body)
        return try await perform(req, as: GitHubRepo.self)
    }

    func updateRepositoryVisibility(
        owner: String,
        repo: String,
        isPrivate: Bool
    ) async throws -> GitHubRepo {
        let body: [String: Any] = [
            "private": isPrivate
        ]
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)", method: "PATCH", body: body)
        return try await perform(req, as: GitHubRepo.self)
    }

    func deleteRepository(owner: String, repo: String) async throws {
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)", method: "DELETE")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.httpError(statusCode: 0, message: "Phản hồi không hợp lệ.")
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 403 {
                throw GitHubAPIError.httpError(
                    statusCode: 403,
                    message: "Token thiếu quyền xóa repo. Hãy bật Administration: Read and write (Fine-grained PAT) hoặc scope delete_repo (Classic PAT)."
                )
            }
            let msg = (try? JSONDecoder().decode(GitHubErrorPayload.self, from: data).message)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw GitHubAPIError.httpError(statusCode: http.statusCode, message: msg)
        }
    }

    func fetchBranches(owner: String, repo: String) async throws -> [GitHubBranch] {
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)/branches?per_page=100")
        return try await perform(req, as: [GitHubBranch].self)
    }

    // MARK: - Commits & Rollback API

    func fetchCommits(
        owner: String,
        repo: String,
        branch: String,
        page: Int = 1,
        perPage: Int = 30
    ) async throws -> [GitHubCommitListItem] {
        let encodedBranch = branch.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? branch
        let req = try makeRequest(
            path: "/repos/\(owner)/\(repo)/commits?sha=\(encodedBranch)&per_page=\(perPage)&page=\(page)"
        )
        return try await perform(req, as: [GitHubCommitListItem].self)
    }

    /// Khôi phục an toàn: tạo một commit mới trên đầu nhánh với toàn bộ cây thư mục giống hệt bản commit cũ
    func restoreToCommit(
        owner: String,
        repo: String,
        branch: String,
        targetCommit: GitHubCommitListItem
    ) async throws -> String {
        let encodedBranch = branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? branch
        let refReq = try makeRequest(path: "/repos/\(owner)/\(repo)/git/ref/heads/\(encodedBranch)")
        let refRes = try await perform(refReq, as: GitRefResponse.self)
        let latestCommitSHA = refRes.object.sha

        let shortTitle = String(targetCommit.titleLine.prefix(60))
        let newCommitBody: [String: Any] = [
            "message": "Khôi phục về \(targetCommit.shortSHA): \(shortTitle)",
            "tree": targetCommit.commit.tree.sha,
            "parents": [latestCommitSHA]
        ]
        let newCommitReq = try makeRequest(
            path: "/repos/\(owner)/\(repo)/git/commits",
            method: "POST",
            body: newCommitBody
        )
        let newCommitRes = try await perform(newCommitReq, as: GitNewCommitResponse.self)

        let patchBody: [String: Any] = [
            "sha": newCommitRes.sha,
            "force": false
        ]
        let patchReq = try makeRequest(
            path: "/repos/\(owner)/\(repo)/git/refs/heads/\(encodedBranch)",
            method: "PATCH",
            body: patchBody
        )
        _ = try await perform(patchReq, as: GitRefResponse.self)
        return newCommitRes.sha
    }

    /// Reset cứng: đưa nhánh lùi thẳng về SHA commit cũ (xóa bỏ các commit mới hơn trên nhánh)
    func hardResetToCommit(
        owner: String,
        repo: String,
        branch: String,
        targetSHA: String
    ) async throws {
        let encodedBranch = branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? branch
        let patchBody: [String: Any] = [
            "sha": targetSHA,
            "force": true
        ]
        let patchReq = try makeRequest(
            path: "/repos/\(owner)/\(repo)/git/refs/heads/\(encodedBranch)",
            method: "PATCH",
            body: patchBody
        )
        _ = try await perform(patchReq, as: GitRefResponse.self)
    }

    // MARK: - GitHub Actions API

    func fetchWorkflowRuns(owner: String, repo: String) async throws -> [WorkflowRun] {
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)/actions/runs?per_page=25")
        let res = try await perform(req, as: WorkflowRunsResponse.self)
        return res.workflowRuns
    }

    func cancelWorkflowRun(owner: String, repo: String, runId: Int) async throws {
        let req = try makeRequest(
            path: "/repos/\(owner)/\(repo)/actions/runs/\(runId)/cancel",
            method: "POST"
        )
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.httpError(statusCode: 0, message: "Phản hồi không hợp lệ.")
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 403 {
                throw GitHubAPIError.httpError(
                    statusCode: 403,
                    message: "Token thiếu quyền hủy Action. Hãy bật Actions: Read and write (Fine-grained PAT) hoặc scope repo/workflow (Classic PAT)."
                )
            }
            if http.statusCode == 409 {
                throw GitHubAPIError.httpError(
                    statusCode: 409,
                    message: "Lượt chạy Action này đã kết thúc hoặc đang được hủy."
                )
            }
            let msg = (try? JSONDecoder().decode(GitHubErrorPayload.self, from: data).message)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw GitHubAPIError.httpError(statusCode: http.statusCode, message: msg)
        }
    }

    func fetchWorkflowJobs(owner: String, repo: String, runId: Int) async throws -> [WorkflowJob] {
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)/actions/runs/\(runId)/jobs?per_page=50")
        let res = try await perform(req, as: WorkflowJobsResponse.self)
        return res.jobs
    }

    func fetchJobLogs(owner: String, repo: String, jobId: Int) async throws -> String {
        guard let url = URL(string: baseURL + "/repos/\(owner)/\(repo)/actions/jobs/\(jobId)/logs") else {
            throw GitHubAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("GitLite-iOS", forHTTPHeaderField: "User-Agent")

        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        let delegate = RedirectStrippingDelegate()
        let logSession = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { logSession.finishTasksAndInvalidate() }

        let (data, response) = try await logSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.httpError(statusCode: 0, message: "Phản hồi log không hợp lệ.")
        }
        guard (200...299).contains(http.statusCode) else {
            throw GitHubAPIError.httpError(
                statusCode: http.statusCode,
                message: "Không thể tải log (mã \(http.statusCode)). Hãy đảm bảo job đã chạy xong và Token có quyền Actions: Read."
            )
        }
        return String(data: data, encoding: .utf8)
            ?? String(decoding: data, as: UTF8.self)
    }

    func fetchReleases(owner: String, repo: String) async throws -> [GitHubRelease] {
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)/releases?per_page=20")
        return try await perform(req, as: [GitHubRelease].self)
    }

    // MARK: - File Browser & Editor API

    func fetchDirectoryContents(
        owner: String,
        repo: String,
        path: String,
        branch: String
    ) async throws -> [GitHubContentItem] {
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let encodedRef = branch.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? branch
        let endpoint = cleanPath.isEmpty
            ? "/repos/\(owner)/\(repo)/contents?ref=\(encodedRef)"
            : "/repos/\(owner)/\(repo)/contents/\(encodeRepoPath(cleanPath))?ref=\(encodedRef)"

        let req = try makeRequest(path: endpoint)
        let items = try await perform(req, as: [GitHubContentItem].self)
        return items.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    func fetchFileText(
        owner: String,
        repo: String,
        path: String,
        branch: String
    ) async throws -> (text: String, sha: String) {
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let encodedRef = branch.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? branch
        let endpoint = "/repos/\(owner)/\(repo)/contents/\(encodeRepoPath(cleanPath))?ref=\(encodedRef)"

        let req = try makeRequest(path: endpoint)
        let item = try await perform(req, as: GitHubContentItem.self)

        guard let base64 = item.content,
              let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let text = String(data: data, encoding: .utf8) else {
            throw GitHubAPIError.binaryOrUnsupportedFile
        }
        return (text, item.sha)
    }

    func saveFileText(
        owner: String,
        repo: String,
        path: String,
        branch: String,
        text: String,
        sha: String?,
        commitMessage: String
    ) async throws -> GitHubContentUpdateResponse {
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let endpoint = "/repos/\(owner)/\(repo)/contents/\(encodeRepoPath(cleanPath))"
        let encodedContent = Data(text.utf8).base64EncodedString()

        var body: [String: Any] = [
            "message": commitMessage,
            "content": encodedContent,
            "branch": branch
        ]
        if let sha = sha, !sha.isEmpty {
            body["sha"] = sha
        }

        let req = try makeRequest(path: endpoint, method: "PUT", body: body)
        return try await perform(req, as: GitHubContentUpdateResponse.self)
    }

    func deleteFile(
        owner: String,
        repo: String,
        path: String,
        branch: String,
        sha: String,
        commitMessage: String
    ) async throws {
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let endpoint = "/repos/\(owner)/\(repo)/contents/\(encodeRepoPath(cleanPath))"
        let body: [String: Any] = [
            "message": commitMessage,
            "sha": sha,
            "branch": branch
        ]
        let req = try makeRequest(path: endpoint, method: "DELETE", body: body)
        _ = try await perform(req, as: GitHubContentUpdateResponse.self)
    }

    /// Tải toàn bộ mã nguồn của nhánh hiện tại dưới dạng file .zip (hỗ trợ cả Repo Private & Public)
    func downloadRepoZipball(
        owner: String,
        repo: String,
        branch: String,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let encodedBranch = branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? branch
        guard let url = URL(string: baseURL + "/repos/\(owner)/\(repo)/zipball/\(encodedBranch)") else {
            throw GitHubAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("GitLite-iOS", forHTTPHeaderField: "User-Agent")

        let downloadDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitLiteDownloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloadDir, withIntermediateDirectories: true)
        let safeBranch = branch.replacingOccurrences(of: "/", with: "-")
        let destURL = downloadDir.appendingPathComponent("\(repo)-\(safeBranch).zip")

        return try await withCheckedThrowingContinuation { continuation in
            let delegate = AssetDownloadDelegate(
                destinationURL: destURL,
                onProgress: progress,
                continuation: continuation
            )
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForResource = 300
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.urlCache = nil
            let downloadSession = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
            let task = downloadSession.downloadTask(with: request)
            task.resume()
        }
    }

    /// Tải trực tiếp file đính kèm trong Release (hỗ trợ cả Repo Private & Public)
    func downloadReleaseAsset(
        asset: GitHubReleaseAsset,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard let url = URL(string: asset.url) else {
            throw GitHubAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("GitLite-iOS", forHTTPHeaderField: "User-Agent")

        let downloadDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitLiteDownloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloadDir, withIntermediateDirectories: true)
        let destURL = downloadDir.appendingPathComponent(asset.name)

        return try await withCheckedThrowingContinuation { continuation in
            let delegate = AssetDownloadDelegate(
                destinationURL: destURL,
                onProgress: progress,
                continuation: continuation
            )
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForResource = 300
            let downloadSession = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
            let task = downloadSession.downloadTask(with: request)
            task.resume()
        }
    }

    /// Đẩy toàn bộ danh sách file vào 1 commit duy nhất bằng GitHub Git Data API
    func pushFilesAsSingleCommit(
        owner: String,
        repo: String,
        branch: String,
        files: [StagedFile],
        commitMessage: String,
        progress: @escaping @Sendable (String, Double) -> Void
    ) async throws -> String {
        guard !files.isEmpty else { throw GitHubAPIError.emptyFiles }

        let encodedBranch = branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? branch

        // 1. Lấy SHA commit mới nhất của nhánh
        progress("Đang lấy thông tin nhánh \(branch)...", 0.05)
        let refReq = try makeRequest(path: "/repos/\(owner)/\(repo)/git/ref/heads/\(encodedBranch)")
        let refRes: GitRefResponse
        do {
            refRes = try await perform(refReq, as: GitRefResponse.self)
        } catch GitHubAPIError.httpError(let code, _) where code == 404 || code == 409 {
            throw GitHubAPIError.emptyRepository
        }
        let latestCommitSHA = refRes.object.sha

        // 2. Lấy SHA của base_tree từ commit hiện tại
        let commitReq = try makeRequest(path: "/repos/\(owner)/\(repo)/git/commits/\(latestCommitSHA)")
        let commitRes = try await perform(commitReq, as: GitCommitResponse.self)
        let baseTreeSHA = commitRes.tree.sha

        // 3. Tạo Blob cho từng file
        var treeItems: [[String: Any]] = []
        treeItems.reserveCapacity(files.count)

        for (index, file) in files.enumerated() {
            let ratio = 0.10 + (0.70 * Double(index + 1) / Double(files.count))
            progress("Đang tải file \(index + 1)/\(files.count): \(file.relativePath)", ratio)

            let blobBody: [String: Any] = [
                "content": file.data.base64EncodedString(),
                "encoding": "base64"
            ]
            let blobReq = try makeRequest(
                path: "/repos/\(owner)/\(repo)/git/blobs",
                method: "POST",
                body: blobBody
            )
            let blobRes = try await perform(blobReq, as: GitBlobResponse.self)

            let cleanPath = file.relativePath
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            treeItems.append([
                "path": cleanPath,
                "mode": "100644",
                "type": "blob",
                "sha": blobRes.sha
            ])
        }

        // 4. Tạo Tree mới kế thừa base_tree
        progress("Đang tạo Git Tree...", 0.86)
        let treeBody: [String: Any] = [
            "base_tree": baseTreeSHA,
            "tree": treeItems
        ]
        let treeReq = try makeRequest(
            path: "/repos/\(owner)/\(repo)/git/trees",
            method: "POST",
            body: treeBody
        )
        let treeRes = try await perform(treeReq, as: GitTreeResponse.self)

        // 5. Tạo Commit mới
        progress("Đang tạo Commit...", 0.93)
        let newCommitBody: [String: Any] = [
            "message": commitMessage,
            "tree": treeRes.sha,
            "parents": [latestCommitSHA]
        ]
        let newCommitReq = try makeRequest(
            path: "/repos/\(owner)/\(repo)/git/commits",
            method: "POST",
            body: newCommitBody
        )
        let newCommitRes = try await perform(newCommitReq, as: GitNewCommitResponse.self)

        // 6. Cập nhật nhánh trỏ sang Commit mới
        progress("Đang cập nhật nhánh \(branch)...", 0.98)
        let patchBody: [String: Any] = [
            "sha": newCommitRes.sha,
            "force": false
        ]
        let patchReq = try makeRequest(
            path: "/repos/\(owner)/\(repo)/git/refs/heads/\(encodedBranch)",
            method: "PATCH",
            body: patchBody
        )
        _ = try await perform(patchReq, as: GitRefResponse.self)

        progress("Hoàn tất!", 1.0)
        return newCommitRes.sha
    }
}
