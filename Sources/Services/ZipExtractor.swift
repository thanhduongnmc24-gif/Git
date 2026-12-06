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

    /// Detects if every file path shares a single common top-level directory (e.g. "ChromeDesk/").
    static func detectSingleRootFolder(in paths: [String]) -> String? {
        guard !paths.isEmpty else { return nil }
        var firstSegments = Set<String>()
        for rawPath in paths {
            let clean = rawPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let parts = clean.split(separator: "/").map(String.init)
            guard parts.count > 1 else {
                // At least one file is already at root level
                return nil
            }
            firstSegments.insert(parts[0])
            if firstSegments.count > 1 {
                return nil
            }
        }
        return firstSegments.first
    }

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

        // Resolve symlinks (/var vs /private/var on iOS) so prefix stripping always matches
        let resolvedBase = tempDir.resolvingSymlinksInPath().standardizedFileURL.path
        let basePrefix = resolvedBase.hasSuffix("/") ? resolvedBase : resolvedBase + "/"

        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isDirectoryKey])
            if values.isDirectory == true { continue }

            let fullPath = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
            var relPath: String
            if fullPath.hasPrefix(basePrefix) {
                relPath = String(fullPath.dropFirst(basePrefix.count))
            } else {
                let fallbackBase = tempDir.standardizedFileURL.path
                let fallbackPrefix = fallbackBase.hasSuffix("/") ? fallbackBase : fallbackBase + "/"
                relPath = fullPath.hasPrefix(fallbackPrefix)
                    ? String(fullPath.dropFirst(fallbackPrefix.count))
                    : fileURL.lastPathComponent
            }

            let components = relPath.split(separator: "/").map(String.init)
            if components.isEmpty || components.contains(where: { ignoredPathSegments.contains($0) }) {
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

        var commonPrefixToStrip: String? = nil
        if stripSingleRootFolder,
           let root = detectSingleRootFolder(in: rawEntries.map { $0.path }) {
            commonPrefixToStrip = root + "/"
        }

        var staged: [StagedFile] = []
        for entry in rawEntries {
            var finalPath = entry.path
            if let prefix = commonPrefixToStrip, finalPath.hasPrefix(prefix) {
                finalPath = String(finalPath.dropFirst(prefix.count))
            }
            guard let data = try? Data(contentsOf: entry.url) else {
                throw ZipExtractorError.readFailed
            }
            staged.append(StagedFile(relativePath: finalPath, data: data))
        }

        return staged.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }
}
