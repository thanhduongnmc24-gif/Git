import Foundation

struct GitHubUser: Codable {
    let login: String
    let name: String?
    let avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case login
        case name
        case avatarUrl = "avatar_url"
    }
}

struct GitHubOwner: Codable, Hashable {
    let login: String
}

struct GitHubRepo: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let fullName: String
    let owner: GitHubOwner
    let isPrivate: Bool
    let defaultBranch: String
    let pushedAt: String?
    let htmlUrl: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case fullName = "full_name"
        case owner
        case isPrivate = "private"
        case defaultBranch = "default_branch"
        case pushedAt = "pushed_at"
        case htmlUrl = "html_url"
    }
}

struct GitHubBranch: Codable, Identifiable, Hashable {
    let name: String
    var id: String { name }
}

struct GitRefResponse: Codable {
    struct RefObject: Codable {
        let sha: String
    }
    let object: RefObject
}

struct GitCommitResponse: Codable {
    struct TreeRef: Codable {
        let sha: String
    }
    let sha: String
    let tree: TreeRef
}

struct GitBlobResponse: Codable {
    let sha: String
}

struct GitTreeResponse: Codable {
    let sha: String
}

struct GitNewCommitResponse: Codable {
    let sha: String
    let htmlUrl: String?

    enum CodingKeys: String, CodingKey {
        case sha
        case htmlUrl = "html_url"
    }
}

struct GitHubCommitListItem: Codable, Identifiable {
    struct CommitDetail: Codable {
        struct CommitAuthor: Codable {
            let name: String?
            let date: String?
        }
        struct TreeInfo: Codable {
            let sha: String
        }
        let message: String
        let author: CommitAuthor?
        let committer: CommitAuthor?
        let tree: TreeInfo
    }

    struct AuthorAccount: Codable {
        let login: String
    }

    let sha: String
    let commit: CommitDetail
    let author: AuthorAccount?
    let htmlUrl: String?

    var id: String { sha }

    enum CodingKeys: String, CodingKey {
        case sha
        case commit
        case author
        case htmlUrl = "html_url"
    }

    var shortSHA: String {
        String(sha.prefix(7))
    }

    var titleLine: String {
        commit.message
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? commit.message
    }

    var authorDisplayName: String {
        author?.login ?? commit.author?.name ?? "Unknown"
    }

    var dateString: String? {
        commit.committer?.date ?? commit.author?.date
    }
}

struct WorkflowRunsResponse: Codable {
    let workflowRuns: [WorkflowRun]

    enum CodingKeys: String, CodingKey {
        case workflowRuns = "workflow_runs"
    }
}

struct WorkflowRun: Codable, Identifiable {
    let id: Int
    let name: String?
    let displayTitle: String?
    let runNumber: Int?
    let headSha: String?
    let status: String?
    let conclusion: String?
    let headBranch: String?
    let createdAt: String?
    let runStartedAt: String?
    let htmlUrl: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case displayTitle = "display_title"
        case runNumber = "run_number"
        case headSha = "head_sha"
        case status
        case conclusion
        case headBranch = "head_branch"
        case createdAt = "created_at"
        case runStartedAt = "run_started_at"
        case htmlUrl = "html_url"
    }

    var isCancellable: Bool {
        status != "completed"
    }
}

struct GitHubRelease: Codable, Identifiable {
    let id: Int
    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool?
    let prerelease: Bool?
    let createdAt: String?
    let publishedAt: String?
    let htmlUrl: String
    let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case id
        case tagName = "tag_name"
        case name
        case body
        case draft
        case prerelease
        case createdAt = "created_at"
        case publishedAt = "published_at"
        case htmlUrl = "html_url"
        case assets
    }

    var sortDateString: String {
        publishedAt ?? createdAt ?? ""
    }
}

struct GitHubReleaseAsset: Codable, Identifiable {
    let id: Int
    let name: String
    let size: Int64
    let url: String
    let browserDownloadUrl: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case size
        case url
        case browserDownloadUrl = "browser_download_url"
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

struct GitHubContentItem: Codable, Identifiable, Hashable {
    let name: String
    let path: String
    let sha: String
    let size: Int?
    let type: String
    let content: String?
    let encoding: String?

    var id: String { path }
    var isDirectory: Bool { type == "dir" }

    var formattedSize: String {
        guard let size = size else { return "" }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

struct GitHubContentUpdateResponse: Codable {
    struct ContentRef: Codable {
        let sha: String
        let path: String
    }
    struct CommitRef: Codable {
        let sha: String
    }
    let content: ContentRef?
    let commit: CommitRef
}

struct StagedFile: Identifiable, Hashable {
    let id = UUID()
    var relativePath: String
    let data: Data

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }
}

struct WorkflowJobsResponse: Codable {
    let jobs: [WorkflowJob]
}

struct WorkflowJob: Codable, Identifiable {
    let id: Int
    let name: String
    let status: String?
    let conclusion: String?
    let htmlUrl: String?
    let steps: [WorkflowStep]?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case status
        case conclusion
        case htmlUrl = "html_url"
        case steps
    }
}

struct WorkflowStep: Codable, Identifiable {
    let name: String
    let status: String?
    let conclusion: String?
    let number: Int

    var id: Int { number }
}
