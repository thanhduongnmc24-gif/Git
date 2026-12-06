import Foundation
import UIKit
import UserNotifications

@MainActor
final class ReleaseMonitorService: NSObject, ObservableObject {
    @Published var watchedRepoFullNames: Set<String> = []
    @Published var latestAlertMessage: String?

    private var pollingTasks: [String: Task<Void, Never>] = [:]
    private var baselineReleaseIds: [String: Int] = [:]
    private var watchedReposMap: [String: GitHubRepo] = [:]
    private var bgTaskId: UIBackgroundTaskIdentifier = .invalid

    private let seenKeyPrefix = "gitlite_last_release_id_"

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func isWatching(_ repo: GitHubRepo) -> Bool {
        watchedRepoFullNames.contains(repo.fullName)
    }

    func startWatching(repo: GitHubRepo, client: GitHubAPIClient) {
        requestPermissionIfNeeded()
        let key = repo.fullName
        watchedReposMap[key] = repo
        watchedRepoFullNames.insert(key)

        pollingTasks[key]?.cancel()
        beginBackgroundGraceIfNeeded()

        pollingTasks[key] = Task { [weak self] in
            guard let self else { return }

            // Lấy ID release hiện tại làm mốc so sánh để chỉ báo khi có bản MỚI hơn
            if self.baselineReleaseIds[key] == nil {
                if let current = try? await client.fetchReleases(owner: repo.owner.login, repo: repo.name).first {
                    self.baselineReleaseIds[key] = current.id
                    UserDefaults.standard.set(current.id, forKey: self.seenKeyPrefix + key)
                } else {
                    let saved = UserDefaults.standard.integer(forKey: self.seenKeyPrefix + key)
                    self.baselineReleaseIds[key] = saved
                }
            }

            // Canh liên tục mỗi 10 giây trong tối đa 10 phút (60 lần)
            for _ in 0..<60 {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                if Task.isCancelled { return }

                let found = await self.checkOnce(repo: repo, client: client)
                if found {
                    self.stopWatching(repo: repo)
                    return
                }
            }

            self.stopWatching(repo: repo)
        }
    }

    func stopWatching(repo: GitHubRepo) {
        let key = repo.fullName
        pollingTasks[key]?.cancel()
        pollingTasks[key] = nil
        watchedRepoFullNames.remove(key)
        watchedReposMap[key] = nil
        baselineReleaseIds[key] = nil
        if watchedRepoFullNames.isEmpty {
            endBackgroundGrace()
        }
    }

    func checkAllWatchedOnForeground(client: GitHubAPIClient?) {
        guard let client, !watchedReposMap.isEmpty else { return }
        let reposToCheck = Array(watchedReposMap.values)
        Task {
            for repo in reposToCheck {
                let found = await checkOnce(repo: repo, client: client)
                if found {
                    stopWatching(repo: repo)
                }
            }
        }
    }

    private func checkOnce(repo: GitHubRepo, client: GitHubAPIClient) async -> Bool {
        let key = repo.fullName
        guard let releases = try? await client.fetchReleases(owner: repo.owner.login, repo: repo.name),
              let latest = releases.first else {
            return false
        }

        let baseline = baselineReleaseIds[key] ?? UserDefaults.standard.integer(forKey: seenKeyPrefix + key)
        // Chỉ thông báo khi là release mới hơn mốc VÀ đã có file đính kèm (ví dụ .ipa)
        if latest.id != baseline && !latest.assets.isEmpty {
            UserDefaults.standard.set(latest.id, forKey: seenKeyPrefix + key)
            baselineReleaseIds[key] = latest.id

            let assetSummary = latest.assets.first.map { "\($0.name) (\($0.formattedSize))" } ?? "File mới"
            let title = "Có bản Release mới: \(repo.name)"
            let body = "\(latest.tagName) — \(assetSummary) đã sẵn sàng tải về!"

            sendLocalNotification(title: title, body: body)
            latestAlertMessage = "\(repo.name) (\(latest.tagName)): \(assetSummary) đã có sẵn trong tab Releases!"
            return true
        }
        return false
    }

    private func sendLocalNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "gitlite_release_\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func beginBackgroundGraceIfNeeded() {
        guard bgTaskId == .invalid else { return }
        bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "GitLiteReleaseWatch") { [weak self] in
            Task { @MainActor in
                self?.endBackgroundGrace()
            }
        }
    }

    private func endBackgroundGrace() {
        if bgTaskId != .invalid {
            UIApplication.shared.endBackgroundTask(bgTaskId)
            bgTaskId = .invalid
        }
    }
}

extension ReleaseMonitorService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
