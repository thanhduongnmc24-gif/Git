import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var token: String = ""
    @Published var user: GitHubUser?
    @Published var repos: [GitHubRepo] = []
    @Published var pinnedRepoFullNames: Set<String> = []
    @Published var isLoadingRepos = false
    @Published var isAuthenticating = false
    @Published var errorMessage: String?
    @Published var pendingSharedURLs: [URL] = []
    @Published var shareReturnTrigger = UUID()

    private let pinnedKey = "gitlite_pinned_repos"

    init() {
        if let savedPinned = UserDefaults.standard.stringArray(forKey: pinnedKey) {
            pinnedRepoFullNames = Set(savedPinned)
        }
        if let savedToken = KeychainHelper.loadToken(), !savedToken.isEmpty {
            self.token = savedToken
            Task {
                await authenticate(with: savedToken, saveToKeychain: false)
            }
        }
    }

    var isSignedIn: Bool {
        user != nil && !token.isEmpty
    }

    var apiClient: GitHubAPIClient? {
        guard !token.isEmpty else { return nil }
        return GitHubAPIClient(token: token)
    }

    func authenticate(with rawToken: String, saveToKeychain: Bool = true) async {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Vui lòng nhập GitHub Personal Access Token."
            return
        }

        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        do {
            let client = GitHubAPIClient(token: trimmed)
            let fetchedUser = try await client.fetchUser()
            self.token = trimmed
            self.user = fetchedUser
            if saveToKeychain {
                _ = KeychainHelper.saveToken(trimmed)
            }
            await refreshRepos()
        } catch {
            self.user = nil
            self.errorMessage = error.localizedDescription
        }
    }

    func refreshRepos() async {
        guard let client = apiClient else { return }
        isLoadingRepos = true
        errorMessage = nil
        defer { isLoadingRepos = false }

        do {
            self.repos = try await client.fetchRepos()
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func togglePin(for repo: GitHubRepo) {
        if pinnedRepoFullNames.contains(repo.fullName) {
            pinnedRepoFullNames.remove(repo.fullName)
        } else {
            pinnedRepoFullNames.insert(repo.fullName)
        }
        UserDefaults.standard.set(Array(pinnedRepoFullNames), forKey: pinnedKey)
    }

    func createRepo(
        name: String,
        description: String,
        isPrivate: Bool,
        autoInit: Bool
    ) async -> GitHubRepo? {
        guard let client = apiClient else { return nil }
        errorMessage = nil
        do {
            let created = try await client.createRepository(
                name: name,
                description: description,
                isPrivate: isPrivate,
                autoInit: autoInit
            )
            repos.insert(created, at: 0)
            return created
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func updateVisibility(for repo: GitHubRepo, toPrivate: Bool) async -> Bool {
        guard let client = apiClient else { return false }
        errorMessage = nil
        do {
            let updated = try await client.updateRepositoryVisibility(
                owner: repo.owner.login,
                repo: repo.name,
                isPrivate: toPrivate
            )
            if let idx = repos.firstIndex(where: { $0.id == repo.id }) {
                repos[idx] = updated
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteRepo(_ repo: GitHubRepo) async -> Bool {
        guard let client = apiClient else { return false }
        errorMessage = nil
        do {
            try await client.deleteRepository(owner: repo.owner.login, repo: repo.name)
            repos.removeAll { $0.id == repo.id }
            if pinnedRepoFullNames.remove(repo.fullName) != nil {
                UserDefaults.standard.set(Array(pinnedRepoFullNames), forKey: pinnedKey)
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }


    func handleIncomingURL(_ url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let inboxDir = fm.temporaryDirectory.appendingPathComponent("GitLiteShare_\(UUID().uuidString)")
        try? fm.createDirectory(at: inboxDir, withIntermediateDirectories: true)
        let destURL = inboxDir.appendingPathComponent(url.lastPathComponent)
        try? fm.removeItem(at: destURL)

        if (try? fm.copyItem(at: url, to: destURL)) != nil {
            pendingSharedURLs.append(destURL)
            shareReturnTrigger = UUID()
        }
    }

    func consumePendingSharedURLs() -> [URL] {
        let items = pendingSharedURLs
        pendingSharedURLs.removeAll()
        return items
    }

    func clearPendingSharedURLs() {
        for url in pendingSharedURLs {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
        pendingSharedURLs.removeAll()
    }

    func signOut() {
        KeychainHelper.deleteToken()
        token = ""
        user = nil
        repos = []
        errorMessage = nil
    }
}
