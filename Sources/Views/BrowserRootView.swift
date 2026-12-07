import SwiftUI

struct BrowserRootView: View {
    @ObservedObject var viewModel: BrowserViewModel

    var body: some View {
        let currentTab = viewModel.activeTab

        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                if !viewModel.isCompactTopBar {
                    // 1. Desktop Chrome Tab Strip
                    ChromeTabBar(viewModel: viewModel)

                    // 2. Chrome Address / Omnibox Bar
                    ChromeAddressBar(viewModel: viewModel, tab: currentTab)
                }

                // 3. Optional Ctrl+F Find Bar
                if viewModel.showFindBar {
                    FindInPageBar(viewModel: viewModel)
                }

                // 4. Web Content Area or New Tab Page (observes active tab state directly)
                TabContentView(tab: currentTab, viewModel: viewModel)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                // 5. Desktop PC Keyboard Shortcut Bar (Ctrl+A, Ctrl+C, Copy All, Ctrl+V, Ctrl+X, Ctrl+Z)
                if viewModel.showShortcutBar {
                    DesktopShortcutBar(viewModel: viewModel)
                }
            }

            // Floating expand button when shortcut bar is hidden
            if !viewModel.showShortcutBar {
                HStack {
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            viewModel.showShortcutBar = true
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "keyboard")
                            Text("Ctrl+A/C/V")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(red: 0.10, green: 0.45, blue: 0.91))
                        .clipShape(Capsule())
                        .shadow(color: Color.black.opacity(0.2), radius: 6, y: 3)
                    }
                    .padding(.trailing, 14)
                    .padding(.bottom, 16)
                }
            }

            // Toast Feedback Banner
            if let toast = viewModel.toast {
                HStack(spacing: 8) {
                    Image(systemName: toast.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(toast.isError ? .orange : .green)
                    Text(toast.text)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(red: 0.13, green: 0.14, blue: 0.17).opacity(0.94))
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(0.22), radius: 10, y: 4)
                .padding(.horizontal, 16)
                .padding(.bottom, viewModel.showShortcutBar ? 64 : 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $viewModel.activeSheet) { sheet in
            switch sheet {
            case .menu:
                ChromeMenuSheet(viewModel: viewModel, tab: viewModel.activeTab)
            case .tabSwitcher:
                TabSwitcherSheet(viewModel: viewModel)
            case .bookmarks:
                BookmarksSheet(viewModel: viewModel)
            case .history:
                HistorySheet(viewModel: viewModel)
            case .clipboardHistory:
                ClipboardHistorySheet(viewModel: viewModel)
            }
        }
        .alert(item: $viewModel.jsAlert) { request in
            switch request.kind {
            case .alert(let message, let completion):
                return Alert(
                    title: Text("Thông báo từ trang web"),
                    message: Text(message),
                    dismissButton: .default(Text("OK"), action: completion)
                )
            case .confirm(let message, let completion):
                return Alert(
                    title: Text("Xác nhận"),
                    message: Text(message),
                    primaryButton: .default(Text("Đồng ý"), action: { completion(true) }),
                    secondaryButton: .cancel(Text("Hủy"), action: { completion(false) })
                )
            case .prompt(let message, let defaultText, let completion):
                return Alert(
                    title: Text("Trang web yêu cầu nhập"),
                    message: Text(message),
                    primaryButton: .default(Text("OK"), action: { completion(defaultText) }),
                    secondaryButton: .cancel(Text("Hủy"), action: { completion(nil) })
                )
            }
        }
        // Hidden hardware keyboard shortcuts (for Bluetooth/iPad keyboards)
        .background(
            Group {
                Button("") { viewModel.triggerSelectAll() }.keyboardShortcut("a", modifiers: .command)
                Button("") { viewModel.triggerCopy() }.keyboardShortcut("c", modifiers: .command)
                Button("") { viewModel.triggerPaste() }.keyboardShortcut("v", modifiers: .command)
                Button("") { viewModel.openNewTab() }.keyboardShortcut("t", modifiers: .command)
                Button("") { viewModel.closeTab(viewModel.activeTab) }.keyboardShortcut("w", modifiers: .command)
                Button("") { viewModel.activeTab.reloadOrStop() }.keyboardShortcut("r", modifiers: .command)
                Button("") { viewModel.showFindBar.toggle() }.keyboardShortcut("f", modifiers: .command)
            }
            .opacity(0)
            .allowsHitTesting(false)
        )
    }
}

private struct TabContentView: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var viewModel: BrowserViewModel

    var body: some View {
        ZStack {
            if tab.isNewTabPage {
                NewTabPageView(viewModel: viewModel, isIncognito: tab.isIncognito)
            } else {
                WebViewContainer(webView: tab.webView)
                    .id(tab.id)
            }
        }
    }
}
