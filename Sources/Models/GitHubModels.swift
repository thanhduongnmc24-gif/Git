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
    let status: String?
    let conclusion: String?
    let headBranch: String?
    let createdAt: String?
    let htmlUrl: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case displayTitle = "display_title"
        case status
        case conclusion
        case headBranch = "head_branch"
        case createdAt = "created_at"
        case htmlUrl = "html_url"
    }
}

struct StagedFile: Identifiable, Hashable {
    let id = UUID()
    var relativePath: String
    let data: Data

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }
}
