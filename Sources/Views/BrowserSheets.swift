import SwiftUI
import UIKit

struct ChromeMenuSheet: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var tab: BrowserTab
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section("Tab & Cửa sổ") {
                    Button {
                        dismiss()
                        viewModel.openNewTab(isIncognito: false)
                    } label: {
                        Label("Tab mới", systemImage: "plus.square")
                    }

                    Button {
                        dismiss()
                        viewModel.openNewTab(isIncognito: true)
                    } label: {
                        Label("Tab ẩn danh mới", systemImage: "eyeglasses")
                    }

                    Button {
                        dismiss()
                        tab.goHome()
                    } label: {
                        Label("Về trang chủ ChromeDesk", systemImage: "house")
                    }
                }

                Section("Hiển thị Máy tính (Chrome Desktop)") {
                    Toggle(isOn: Binding(
                        get: { tab.isDesktopMode },
                        set: { _ in
                            tab.toggleDesktopMode()
                        }
                    )) {
                        Label("Trang web cho máy tính", systemImage: "desktopcomputer")
                    }

                    if tab.isDesktopMode {
                        Picker("Khổ màn hình máy tính", selection: Binding(
                            get: { tab.desktopViewportWidth },
                            set: { newWidth in
                                tab.setDesktopViewportWidth(newWidth)
                            }
                        )) {
                            Text("1024px (Laptop nhỏ)").tag(1024)
                            Text("1280px (Chuẩn PC)").tag(1280)
                            Text("1440px (Màn rộng)").tag(1440)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { tab.lockAutoZoomOnFocus },
                        set: { newVal in
                            tab.setLockAutoZoom(newVal)
                        }
                    )) {
                        Label("Khóa tự phóng to khi bấm chữ", systemImage: "lock.rectangle")
                    }

                    HStack {
                        Label("Thu phóng", systemImage: "textformat.size")
                        Spacer()
                        Button {
                            tab.setZoom(tab.zoomLevel - 0.1)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.plain)

                        Text("\(Int(round(tab.zoomLevel * 100)))%")
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .frame(width: 50)

                        Button {
                            tab.setZoom(tab.zoomLevel + 0.1)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.plain)

                        if abs(tab.zoomLevel - 1.0) > 0.01 {
                            Button("100%") {
                                tab.setZoom(1.0)
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                        }
                    }

                    Toggle(isOn: $viewModel.showShortcutBar) {
                        Label("Thanh phím tắt Ctrl+A/C/V", systemImage: "keyboard")
                    }
                }

                Section("Công cụ trang") {
                    Button {
                        dismiss()
                        viewModel.showFindBar = true
                    } label: {
                        Label("Tìm trong trang (Ctrl+F)", systemImage: "magnifyingglass")
                    }

                    Button {
                        dismiss()
                        viewModel.copyCurrentURL()
                    } label: {
                        Label("Sao chép liên kết hiện tại", systemImage: "link")
                    }
                    .disabled(tab.urlString.isEmpty)

                    Button {
                        dismiss()
                        viewModel.triggerCopyAll()
                    } label: {
                        Label("Copy All toàn trang (Ctrl+A + C)", systemImage: "doc.on.doc.fill")
                    }
                    .disabled(tab.isNewTabPage)

                    if let url = URL(string: tab.urlString), !tab.urlString.isEmpty {
                        Button {
                            dismiss()
                            UIApplication.shared.open(url)
                        } label: {
                            Label("Mở bằng Safari", systemImage: "safari")
                        }
                    }
                }

                Section("Dữ liệu trình duyệt") {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            viewModel.activeSheet = .bookmarks
                        }
                    } label: {
                        Label("Dấu trang (\(viewModel.bookmarks.count))", systemImage: "star")
                    }

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            viewModel.activeSheet = .history
                        }
                    } label: {
                        Label("Lịch sử duyệt web", systemImage: "clock")
                    }

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            viewModel.activeSheet = .clipboardHistory
                        }
                    } label: {
                        Label("Lịch sử Clipboard (\(viewModel.clipboardHistory.count))", systemImage: "list.clipboard")
                    }

                    Button(role: .destructive) {
                        dismiss()
                        viewModel.clearWebsiteData()
                    } label: {
                        Label("Xóa Cookie & Bộ nhớ đệm", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("ChromeDesk")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

struct TabSwitcherSheet: View {
    @ObservedObject var viewModel: BrowserViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                ForEach(viewModel.tabs) { tab in
                    TabSwitcherRow(
                        tab: tab,
                        isActive: tab.id == viewModel.activeTabID,
                        onSelect: {
                            viewModel.selectTab(tab)
                            dismiss()
                        },
                        onClose: {
                            viewModel.closeTab(tab)
                        }
                    )
                }
            }
            .navigationTitle("Tất cả Tab (\(viewModel.tabs.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(role: .destructive) {
                        viewModel.closeAllTabs()
                        dismiss()
                    } label: {
                        Text("Đóng hết")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            viewModel.openNewTab()
                            dismiss()
                        } label: {
                            Image(systemName: "plus")
                        }
                        Button("Xong") { dismiss() }
                    }
                }
            }
        }
    }
}

private struct TabSwitcherRow: View {
    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: tab.isIncognito ? "eyeglasses" : (tab.isDesktopMode ? "desktopcomputer" : "iphone"))
                .foregroundColor(isActive ? Color(red: 0.10, green: 0.45, blue: 0.91) : .secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(tab.title)
                    .font(.system(size: 14, weight: isActive ? .bold : .medium))
                    .lineLimit(1)
                Text(tab.urlString.isEmpty ? "Trang tab mới" : tab.urlString)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()

            if isActive {
                Text("Đang mở")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(red: 0.10, green: 0.45, blue: 0.91).opacity(0.14))
                    .foregroundColor(Color(red: 0.10, green: 0.45, blue: 0.91))
                    .clipShape(Capsule())
            }

            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
    }
}

struct BookmarksSheet: View {
    @ObservedObject var viewModel: BrowserViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            Group {
                if viewModel.bookmarks.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "star")
                            .font(.system(size: 36))
                            .foregroundColor(.secondary)
                        Text("Chưa có dấu trang nào")
                            .font(.headline)
                        Text("Bấm biểu tượng ngôi sao trên thanh địa chỉ để lưu trang.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    List {
                        ForEach(viewModel.bookmarks) { item in
                            Button {
                                viewModel.openURLInActiveTab(item.url)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Text(item.url)
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .onDelete { offsets in
                            offsets.forEach { idx in
                                viewModel.deleteBookmark(viewModel.bookmarks[idx])
                            }
                        }
                    }
                }
            }
            .navigationTitle("Dấu trang")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

struct HistorySheet: View {
    @ObservedObject var viewModel: BrowserViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            Group {
                if viewModel.history.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "clock")
                            .font(.system(size: 36))
                            .foregroundColor(.secondary)
                        Text("Lịch sử trống")
                            .font(.headline)
                    }
                } else {
                    List {
                        ForEach(viewModel.history) { item in
                            Button {
                                viewModel.openURLInActiveTab(item.url)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Text(item.url)
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Lịch sử")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if !viewModel.history.isEmpty {
                        Button("Xóa hết", role: .destructive) {
                            viewModel.clearHistory()
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

struct ClipboardHistorySheet: View {
    @ObservedObject var viewModel: BrowserViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            Group {
                if viewModel.clipboardHistory.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "list.clipboard")
                            .font(.system(size: 36))
                            .foregroundColor(.secondary)
                        Text("Chưa có mục Clipboard nào")
                            .font(.headline)
                        Text("Các đoạn văn bản bạn sao chép bằng Ctrl+C hoặc Copy All sẽ lưu tại đây để dán lại nhanh.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    List {
                        ForEach(viewModel.clipboardHistory) { entry in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(entry.text)
                                    .font(.system(size: 13))
                                    .lineLimit(4)
                                    .foregroundColor(.primary)

                                HStack {
                                    Text("\(entry.sourceTitle) • \(entry.text.count) ký tự")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Spacer()

                                    Button("Copy") {
                                        UIPasteboard.general.string = entry.text
                                        viewModel.showToast("Đã nạp lại vào Clipboard", icon: "doc.on.doc")
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .buttonStyle(.bordered)

                                    Button("Dán ngay") {
                                        UIPasteboard.general.string = entry.text
                                        dismiss()
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                            viewModel.triggerPaste(customText: entry.text)
                                        }
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .buttonStyle(.borderedProminent)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Lịch sử Clipboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if !viewModel.clipboardHistory.isEmpty {
                        Button("Xóa hết", role: .destructive) {
                            viewModel.clearClipboardHistory()
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
