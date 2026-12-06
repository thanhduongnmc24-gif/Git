import AVFoundation
import Foundation
import UIKit
import UserNotifications

/// Giữ app sống ngầm tối đa 15 phút bằng luồng âm thanh tĩnh (0 dB, mixWithOthers không làm ngắt nhạc/video khác)
private final class SilentBackgroundKeeper {
    private var player: AVAudioPlayer?

    func start() {
        if player?.isPlaying == true { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let wavData = Self.makeSilentWavData(durationSeconds: 1, sampleRate: 8000)
            let audioPlayer = try AVAudioPlayer(data: wavData)
            audioPlayer.numberOfLoops = -1
            audioPlayer.volume = 0.0
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            self.player = audioPlayer
        } catch {
            // Fallback: tiếp tục dựa vào beginBackgroundTask nếu không mở được audio session
        }
    }

    func stop() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func makeSilentWavData(durationSeconds: Int, sampleRate: UInt32) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate: UInt32 = sampleRate * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign: UInt16 = numChannels * (bitsPerSample / 8)
        let dataSize: UInt32 = byteRate * UInt32(durationSeconds)
        let chunkSize: UInt32 = 36 + dataSize

        var data = Data()
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        var cs = chunkSize.littleEndian
        data.append(Data(bytes: &cs, count: 4))
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"

        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        var subchunk1Size: UInt32 = UInt32(16).littleEndian
        data.append(Data(bytes: &subchunk1Size, count: 4))
        var audioFormat: UInt16 = UInt16(1).littleEndian // PCM
        data.append(Data(bytes: &audioFormat, count: 2))
        var ch = numChannels.littleEndian
        data.append(Data(bytes: &ch, count: 2))
        var sr = sampleRate.littleEndian
        data.append(Data(bytes: &sr, count: 4))
        var br = byteRate.littleEndian
        data.append(Data(bytes: &br, count: 4))
        var ba = blockAlign.littleEndian
        data.append(Data(bytes: &ba, count: 2))
        var bps = bitsPerSample.littleEndian
        data.append(Data(bytes: &bps, count: 2))

        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        var ds = dataSize.littleEndian
        data.append(Data(bytes: &ds, count: 4))
        data.append(Data(count: Int(dataSize))) // toàn bộ byte 0 = im lặng tuyệt đối
        return data
    }
}

@MainActor
final class ReleaseMonitorService: NSObject, ObservableObject {
    @Published var watchedRepoFullNames: Set<String> = []
    @Published var latestAlertMessage: String?

    private var pollingTasks: [String: Task<Void, Never>] = [:]
    private var baselineReleaseIds: [String: Int] = [:]
    private var watchedReposMap: [String: GitHubRepo] = [:]
    private var bgTaskId: UIBackgroundTaskIdentifier = .invalid
    private let bgKeeper = SilentBackgroundKeeper()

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
        bgKeeper.start()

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

            // Canh ngầm mỗi 10 giây trong tối đa 15 phút (90 lần) rồi tự tắt để tiết kiệm pin
            for _ in 0..<90 {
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
            bgKeeper.stop()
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
