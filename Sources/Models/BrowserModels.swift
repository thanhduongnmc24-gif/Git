import Foundation

struct BookmarkItem: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var url: String
    var createdAt: Date

    init(id: UUID = UUID(), title: String, url: String, createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.url = url
        self.createdAt = createdAt
    }
}

struct HistoryItem: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var url: String
    var visitedAt: Date

    init(id: UUID = UUID(), title: String, url: String, visitedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.url = url
        self.visitedAt = visitedAt
    }
}

struct ClipboardEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var text: String
    var sourceTitle: String
    var copiedAt: Date

    init(id: UUID = UUID(), text: String, sourceTitle: String, copiedAt: Date = Date()) {
        self.id = id
        self.text = text
        self.sourceTitle = sourceTitle
        self.copiedAt = copiedAt
    }
}

struct SpeedDialItem: Identifiable {
    let id = UUID()
    let title: String
    let url: String
    let icon: String
    let colorHex: UInt

    static let defaults: [SpeedDialItem] = [
        SpeedDialItem(title: "Google", url: "https://www.google.com", icon: "magnifyingglass", colorHex: 0x4285F4),
        SpeedDialItem(title: "YouTube", url: "https://www.youtube.com", icon: "play.rectangle.fill", colorHex: 0xFF0000),
        SpeedDialItem(title: "Gemini", url: "https://gemini.google.com", icon: "sparkles", colorHex: 0x8E75B2),
        SpeedDialItem(title: "ChatGPT", url: "https://chatgpt.com", icon: "bubble.left.and.bubble.right.fill", colorHex: 0x10A37F),
        SpeedDialItem(title: "GitHub", url: "https://github.com", icon: "chevron.left.forwardslash.chevron.right", colorHex: 0x24292F),
        SpeedDialItem(title: "Facebook", url: "https://www.facebook.com", icon: "person.2.fill", colorHex: 0x1877F2),
        SpeedDialItem(title: "Gmail", url: "https://mail.google.com", icon: "envelope.fill", colorHex: 0xEA4335),
        SpeedDialItem(title: "Docs", url: "https://docs.google.com", icon: "doc.text.fill", colorHex: 0x2684FC)
    ]
}

struct ToastMessage: Equatable {
    let id = UUID()
    let text: String
    let icon: String
    let isError: Bool

    init(text: String, icon: String = "checkmark.circle.fill", isError: Bool = false) {
        self.text = text
        self.icon = icon
        self.isError = isError
    }
}

enum JSAlertKind {
    case alert(message: String, completion: () -> Void)
    case confirm(message: String, completion: (Bool) -> Void)
    case prompt(message: String, defaultText: String, completion: (String?) -> Void)
}

struct JSAlertRequest: Identifiable {
    let id = UUID()
    let kind: JSAlertKind
}

enum BrowserSheet: Identifiable {
    case menu
    case tabSwitcher
    case bookmarks
    case history
    case clipboardHistory

    var id: Int {
        switch self {
        case .menu: return 1
        case .tabSwitcher: return 2
        case .bookmarks: return 3
        case .history: return 4
        case .clipboardHistory: return 5
        }
    }
}
