import Foundation
import SwiftUI
import UIKit
import WebKit
import Combine

final class BrowserViewModel: ObservableObject {
    @Published var tabs: [BrowserTab] = []
    @Published var activeTabID: UUID
    @Published var addressText: String = ""
    @Published var isEditingAddress: Bool = false

    @Published var showShortcutBar: Bool = true
    @Published var isCompactTopBar: Bool = false
    @Published var showFindBar: Bool = false
    @Published var findQuery: String = ""

    @Published var bookmarks: [BookmarkItem] = []
    @Published var history: [HistoryItem] = []
    @Published var clipboardHistory: [ClipboardEntry] = []

    @Published var activeSheet: BrowserSheet?
    @Published var toast: ToastMessage?
    @Published var jsAlert: JSAlertRequest?
    @Published var jsPromptText: String = ""

    private var toastWorkItem: DispatchWorkItem?
    private var activeTabCancellable: AnyCancellable?

    private let bookmarksKey = "chromedesk_bookmarks_v1"
    private let historyKey = "chromedesk_history_v1"
    private let clipboardKey = "chromedesk_clipboard_v1"

    var activeTab: BrowserTab {
        if let found = tabs.first(where: { $0.id == activeTabID }) {
            return found
        }
        return tabs[0]
    }

    var isCurrentPageBookmarked: Bool {
        let currentURL = activeTab.urlString
        guard !currentURL.isEmpty else { return false }
        return bookmarks.contains { $0.url == currentURL }
    }

    init() {
        let firstTab = BrowserTab(url: nil, isIncognito: false, isDesktopMode: true)
        self.tabs = [firstTab]
        self.activeTabID = firstTab.id

        loadPersistedData()
        wireTabCallbacks(firstTab)
        bindActiveTab(firstTab)
    }

    // MARK: - Tab Management

    private func wireTabCallbacks(_ tab: BrowserTab) {
        tab.onOpenNewTab = { [weak self] request, incognito in
            self?.openNewTab(request: request, isIncognito: incognito)
        }
        tab.onHistoryRecord = { [weak self] title, url in
            self?.recordHistory(title: title, url: url)
        }
        tab.onJSAlert = { [weak self] alertRequest in
            guard let self = self else { return }
            if case .prompt(_, let defaultText, _) = alertRequest.kind {
                self.jsPromptText = defaultText
            }
            self.jsAlert = alertRequest
        }
    }

    private func bindActiveTab(_ tab: BrowserTab) {
        activeTabCancellable?.cancel()
        if !isEditingAddress {
            addressText = tab.urlString
        }
        activeTabCancellable = tab.$urlString
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newURL in
                guard let self = self, !self.isEditingAddress else { return }
                self.addressText = newURL
            }
    }

    @discardableResult
    func openNewTab(url: URL? = nil, isIncognito: Bool = false) -> BrowserTab {
        let newTab = BrowserTab(url: url, isIncognito: isIncognito, isDesktopMode: true)
        wireTabCallbacks(newTab)
        tabs.append(newTab)
        selectTab(newTab)
        return newTab
    }

    @discardableResult
    func openNewTab(request: URLRequest, isIncognito: Bool = false) -> BrowserTab {
        let newTab = BrowserTab(url: nil, isIncognito: isIncognito, isDesktopMode: true)
        wireTabCallbacks(newTab)
        tabs.append(newTab)
        selectTab(newTab)
        newTab.load(request: request)
        return newTab
    }

    func selectTab(_ tab: BrowserTab) {
        activeTabID = tab.id
        isEditingAddress = false
        bindActiveTab(tab)
    }

    func closeTab(_ tab: BrowserTab) {
        guard let idx = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tabs.remove(at: idx)

        if tabs.isEmpty {
            let fresh = BrowserTab(url: nil, isIncognito: false, isDesktopMode: true)
            wireTabCallbacks(fresh)
            tabs.append(fresh)
            selectTab(fresh)
        } else if activeTabID == tab.id {
            let nextIdx = min(idx, tabs.count - 1)
            selectTab(tabs[nextIdx])
        }
    }

    func closeAllTabs() {
        tabs.removeAll()
        let fresh = BrowserTab(url: nil, isIncognito: false, isDesktopMode: true)
        wireTabCallbacks(fresh)
        tabs.append(fresh)
        selectTab(fresh)
    }

    // MARK: - Navigation

    func submitAddress(_ rawInput: String? = nil) {
        let text = (rawInput ?? addressText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isEditingAddress = false
        activeTab.load(input: text)
    }

    func openURLInActiveTab(_ urlString: String) {
        isEditingAddress = false
        activeTab.load(input: urlString)
    }

    // MARK: - Desktop Shortcuts: Ctrl+A, Ctrl+C, Copy All, Ctrl+V, Ctrl+X, Ctrl+Z

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.impactOccurred()
    }

    func triggerSelectAll() {
        haptic(.light)
        guard !activeTab.isNewTabPage else {
            showToast("Hãy mở một trang web trước", icon: "exclamationmark.circle", isError: true)
            return
        }
        activeTab.performSelectAll { [weak self] scope, length in
            DispatchQueue.main.async {
                switch scope {
                case "input", "editor":
                    self?.showToast("Ctrl+A: Đã chọn \(length) ký tự trong ô nhập", icon: "selection.pin.in.out")
                case "page":
                    self?.showToast("Ctrl+A: Đã chọn toàn trang (\(length) ký tự)", icon: "doc.on.doc")
                default:
                    self?.showToast("Không thể chọn văn bản trên trang này", icon: "exclamationmark.triangle", isError: true)
                }
            }
        }
    }

    func triggerCopy() {
        haptic(.medium)
        guard !activeTab.isNewTabPage else {
            showToast("Không có nội dung để sao chép", icon: "exclamationmark.circle", isError: true)
            return
        }
        activeTab.performCopySelection { [weak self] copied in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if copied.isEmpty {
                    self.showToast("Chưa chọn chữ nào — bấm Ctrl+A hoặc bôi đen trước", icon: "info.circle", isError: true)
                } else {
                    UIPasteboard.general.string = copied
                    self.addClipboardEntry(text: copied, sourceTitle: self.activeTab.title)
                    self.showToast("Ctrl+C: Đã sao chép \(copied.count) ký tự", icon: "doc.on.clipboard.fill")
                }
            }
        }
    }

    func triggerCopyAll() {
        haptic(.medium)
        guard !activeTab.isNewTabPage else {
            showToast("Hãy mở một trang web để Copy All", icon: "exclamationmark.circle", isError: true)
            return
        }
        activeTab.performCopyAll { [weak self] scope, text in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    self.showToast("Trang không có văn bản để sao chép", icon: "exclamationmark.circle", isError: true)
                } else {
                    UIPasteboard.general.string = text
                    self.addClipboardEntry(text: text, sourceTitle: self.activeTab.title)
                    let label = (scope == "input" || scope == "editor") ? "toàn bộ ô nhập" : "toàn trang"
                    self.showToast("Copy All: Đã chép \(label) (\(text.count) ký tự)", icon: "checkmark.circle.fill")
                }
            }
        }
    }

    func triggerPaste(customText: String? = nil) {
        haptic(.light)
        let textToPaste = customText ?? UIPasteboard.general.string ?? ""
        guard !textToPaste.isEmpty else {
            showToast("Bộ nhớ tạm đang trống", icon: "clipboard", isError: true)
            return
        }

        if isEditingAddress {
            addressText += textToPaste
            showToast("Ctrl+V: Đã dán vào thanh địa chỉ", icon: "doc.on.clipboard")
            return
        }

        guard !activeTab.isNewTabPage else {
            addressText = textToPaste
            isEditingAddress = true
            showToast("Đã dán vào thanh tìm kiếm", icon: "doc.on.clipboard")
            return
        }

        activeTab.performPaste(text: textToPaste) { [weak self] ok, reason in
            DispatchQueue.main.async {
                if ok {
                    self?.showToast("Ctrl+V: Đã dán \(textToPaste.count) ký tự", icon: "doc.on.clipboard.fill")
                } else if reason == "no_target" || reason == "not_editable" {
                    self?.showToast("Hãy chạm vào ô nhập liệu trên trang trước khi bấm Ctrl+V", icon: "hand.tap", isError: true)
                } else {
                    self?.showToast("Không thể dán vào vùng này", icon: "exclamationmark.triangle", isError: true)
                }
            }
        }
    }

    func triggerCut() {
        haptic(.medium)
        guard !activeTab.isNewTabPage else { return }
        activeTab.performCut { [weak self] ok, cutText in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if ok && !cutText.isEmpty {
                    UIPasteboard.general.string = cutText
                    self.addClipboardEntry(text: cutText, sourceTitle: self.activeTab.title)
                    self.showToast("Ctrl+X: Đã cắt \(cutText.count) ký tự", icon: "scissors")
                } else {
                    self.showToast("Hãy chọn chữ trong ô nhập để cắt", icon: "scissors", isError: true)
                }
            }
        }
    }

    func triggerUndo() {
        haptic(.light)
        guard !activeTab.isNewTabPage else { return }
        activeTab.performUndo { [weak self] ok in
            DispatchQueue.main.async {
                if ok {
                    self?.showToast("Ctrl+Z: Đã hoàn tác", icon: "arrow.uturn.backward")
                } else {
                    self?.showToast("Không có thao tác để hoàn tác", icon: "arrow.uturn.backward", isError: true)
                }
            }
        }
    }

    func copyCurrentURL() {
        let url = activeTab.urlString
        guard !url.isEmpty else { return }
        UIPasteboard.general.string = url
        addClipboardEntry(text: url, sourceTitle: "URL: \(activeTab.title)")
        showToast("Đã sao chép liên kết", icon: "link")
    }

    // MARK: - Find in Page

    func performFind(backward: Bool = false) {
        let q = findQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        activeTab.findInPage(query: q, backward: backward) { [weak self] found in
            if !found {
                DispatchQueue.main.async {
                    self?.showToast("Không tìm thấy \"\(q)\"", icon: "magnifyingglass", isError: true)
                }
            }
        }
    }

    // MARK: - Bookmarks, History & Clipboard Persistence

    func toggleBookmarkCurrentPage() {
        let url = activeTab.urlString
        guard !url.isEmpty else { return }
        if let idx = bookmarks.firstIndex(where: { $0.url == url }) {
            bookmarks.remove(at: idx)
            showToast("Đã xóa khỏi dấu trang", icon: "star.slash")
        } else {
            let item = BookmarkItem(title: activeTab.title, url: url)
            bookmarks.insert(item, at: 0)
            showToast("Đã lưu dấu trang", icon: "star.fill")
        }
        saveBookmarks()
    }

    func deleteBookmark(_ item: BookmarkItem) {
        bookmarks.removeAll { $0.id == item.id }
        saveBookmarks()
    }

    func recordHistory(title: String, url: String) {
        guard !url.isEmpty else { return }
        if let first = history.first, first.url == url { return }
        let item = HistoryItem(title: title, url: url)
        history.insert(item, at: 0)
        if history.count > 200 {
            history = Array(history.prefix(200))
        }
        saveHistory()
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
        showToast("Đã xóa lịch sử duyệt web", icon: "trash")
    }

    func addClipboardEntry(text: String, sourceTitle: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        clipboardHistory.removeAll { $0.text == text }
        clipboardHistory.insert(ClipboardEntry(text: text, sourceTitle: sourceTitle), at: 0)
        if clipboardHistory.count > 30 {
            clipboardHistory = Array(clipboardHistory.prefix(30))
        }
        saveClipboard()
    }

    func clearClipboardHistory() {
        clipboardHistory.removeAll()
        saveClipboard()
    }

    func clearWebsiteData() {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) { [weak self] in
            DispatchQueue.main.async {
                self?.showToast("Đã xóa cookie & bộ nhớ đệm", icon: "sparkles")
            }
        }
    }

    private func loadPersistedData() {
        if let data = UserDefaults.standard.data(forKey: bookmarksKey),
           let decoded = try? JSONDecoder().decode([BookmarkItem].self, from: data) {
            bookmarks = decoded
        }
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([HistoryItem].self, from: data) {
            history = decoded
        }
        if let data = UserDefaults.standard.data(forKey: clipboardKey),
           let decoded = try? JSONDecoder().decode([ClipboardEntry].self, from: data) {
            clipboardHistory = decoded
        }
    }

    private func saveBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: bookmarksKey)
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private func saveClipboard() {
        if let data = try? JSONEncoder().encode(clipboardHistory) {
            UserDefaults.standard.set(data, forKey: clipboardKey)
        }
    }

    // MARK: - Toast

    func showToast(_ text: String, icon: String = "checkmark.circle.fill", isError: Bool = false) {
        toastWorkItem?.cancel()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            toast = ToastMessage(text: text, icon: icon, isError: isError)
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.2)) {
                self?.toast = nil
            }
        }
        toastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }
}
