import Foundation
import ZIPFoundation

enum ZipExtractorError: LocalizedError {
    case emptyArchive
    case readFailed

    var errorDescription: String? {
        switch self {
        case .emptyArchive:
            return "File ZIP không chứa file hợp lệ nào."
        case .readFailed:
            return "Không thể đọc dữ liệu từ file đã chọn."
        }
    }
}

enum ZipExtractor {
    private static let ignoredPathSegments: Set<String> = [
        "__MACOSX", ".git", ".DS_Store", "Thumbs.db"
    ]

    static func extractFiles(from zipURL: URL, stripSingleRootFolder: Bool) throws -> [StagedFile] {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("GitLite_\(UUID().uuidString)")
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        try fm.unzipItem(at: zipURL, to: tempDir)

        var rawEntries: [(path: String, url: URL)] = []
        guard let enumerator = fm.enumerator(
            at: tempDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsPackageDescendants]
        ) else {
            throw ZipExtractorError.emptyArchive
        }

        let basePath = tempDir.standardizedFileURL.path
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isDirectoryKey])
            if values.isDirectory == true { continue }

            let fullPath = fileURL.standardizedFileURL.path
            var relPath = fullPath.replacingOccurrences(of: basePath, with: "")
            if relPath.hasPrefix("/") {
                relPath.removeFirst()
            }

            let components = relPath.split(separator: "/").map(String.init)
            if components.contains(where: { ignoredPathSegments.contains($0) }) {
                continue
            }
            if let last = components.last, last.hasPrefix("._") {
                continue
            }

            rawEntries.append((relPath, fileURL))
        }

        guard !rawEntries.isEmpty else {
            throw ZipExtractorError.emptyArchive
        }

        // Tùy chọn bỏ thư mục bọc ngoài duy nhất nếu mọi file đều nằm trong 1 folder gốc
        var commonPrefixToStrip: String? = nil
        if stripSingleRootFolder {
            let firstComponents = Set(rawEntries.compactMap { entry -> String? in
                let parts = entry.path.split(separator: "/")
                return parts.count > 1 ? String(parts[0]) : nil
            })
            let allHaveSubpath = rawEntries.allSatisfy { $0.path.contains("/") }
            if allHaveSubpath && firstComponents.count == 1, let root = firstComponents.first {
                commonPrefixToStrip = root + "/"
            }
        }

        var staged: [StagedFile] = []
        for entry in rawEntries {
            var finalPath = entry.path
            if let prefix = commonPrefixToStrip, finalPath.hasPrefix(prefix) {
                finalPath.removeFirst(prefix.count)
            }
            guard let data = try? Data(contentsOf: entry.url) else {
                throw ZipExtractorError.readFailed
            }
            staged.append(StagedFile(relativePath: finalPath, data: data))
        }

        return staged.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }
}
