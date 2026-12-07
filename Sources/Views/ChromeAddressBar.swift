import SwiftUI

struct ChromeAddressBar: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var tab: BrowserTab
    @FocusState private var addressFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                // Navigation Buttons (Back / Forward / Reload / Home)
                HStack(spacing: 2) {
                    navButton(icon: "chevron.left", disabled: !tab.canGoBack) {
                        tab.goBack()
                    }
                    navButton(icon: "chevron.right", disabled: !tab.canGoForward) {
                        tab.goForward()
                    }
                    navButton(icon: tab.isLoading ? "xmark" : "arrow.clockwise", disabled: tab.isNewTabPage) {
                        tab.reloadOrStop()
                    }
                }

                // Chrome Omnibox
                HStack(spacing: 6) {
                    Image(systemName: tab.isIncognito ? "eyeglasses" : (tab.isSecure ? "lock.fill" : "magnifyingglass"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(tab.isSecure ? Color(red: 0.11, green: 0.56, blue: 0.28) : .secondary)

                    TextField("Tìm trên Google hoặc nhập URL", text: $viewModel.addressText)
                        .font(.system(size: 14))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(.webSearch)
                        .submitLabel(.go)
                        .focused($addressFocused)
                        .onChange(of: addressFocused) { focused in
                            viewModel.isEditingAddress = focused
                        }
                        .onSubmit {
                            addressFocused = false
                            viewModel.submitAddress()
                        }

                    if addressFocused && !viewModel.addressText.isEmpty {
                        Button(action: { viewModel.addressText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    } else if !tab.isNewTabPage {
                        Button(action: { viewModel.toggleBookmarkCurrentPage() }) {
                            Image(systemName: viewModel.isCurrentPageBookmarked ? "star.fill" : "star")
                                .font(.system(size: 13))
                                .foregroundColor(viewModel.isCurrentPageBookmarked ? .orange : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(Color(red: 0.94, green: 0.95, blue: 0.97))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(addressFocused ? Color(red: 0.10, green: 0.45, blue: 0.91) : Color.black.opacity(0.06), lineWidth: addressFocused ? 1.5 : 1)
                )

                // Desktop/Mobile badge toggle
                Button(action: {
                    tab.toggleDesktopMode()
                    viewModel.showToast(
                        tab.isDesktopMode ? "Chế độ Chrome Máy tính (Desktop)" : "Chế độ Di động (Mobile)",
                        icon: tab.isDesktopMode ? "desktopcomputer" : "iphone"
                    )
                }) {
                    Image(systemName: tab.isDesktopMode ? "desktopcomputer" : "iphone")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(tab.isDesktopMode ? Color(red: 0.10, green: 0.45, blue: 0.91) : .secondary)
                        .frame(width: 30, height: 30)
                        .background(tab.isDesktopMode ? Color(red: 0.10, green: 0.45, blue: 0.91).opacity(0.12) : Color.clear)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                // Chrome 3-dots menu
                Button(action: { viewModel.activeSheet = .menu }) {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(red: 0.24, green: 0.26, blue: 0.30))
                        .frame(width: 28, height: 30)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.white)

            // Thin Chrome-style loading progress bar
            if tab.isLoading {
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color(red: 0.10, green: 0.45, blue: 0.91))
                        .frame(width: geo.size.width * max(0.05, tab.estimatedProgress), height: 2.5)
                        .animation(.easeOut(duration: 0.15), value: tab.estimatedProgress)
                }
                .frame(height: 2.5)
                .background(Color(red: 0.10, green: 0.45, blue: 0.91).opacity(0.15))
            } else {
                Divider()
            }
        }
    }

    private func navButton(icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(disabled ? Color.gray.opacity(0.35) : Color(red: 0.24, green: 0.26, blue: 0.30))
                .frame(width: 28, height: 30)
        }
        .disabled(disabled)
        .buttonStyle(.plain)
    }
}
