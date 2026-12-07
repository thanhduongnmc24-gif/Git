import SwiftUI

struct ChromeTabBar: View {
    @ObservedObject var viewModel: BrowserViewModel

    var body: some View {
        HStack(spacing: 4) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(viewModel.tabs) { tab in
                            ChromeTabChip(
                                tab: tab,
                                isActive: tab.id == viewModel.activeTabID,
                                onSelect: { viewModel.selectTab(tab) },
                                onClose: { viewModel.closeTab(tab) }
                            )
                            .id(tab.id)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
                .onChange(of: viewModel.activeTabID) { newID in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }

            Button(action: { viewModel.openNewTab() }) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(red: 0.28, green: 0.30, blue: 0.33))
                    .frame(width: 28, height: 28)
                    .background(Color.black.opacity(0.06))
                    .clipShape(Circle())
            }
            .padding(.trailing, 4)

            Button(action: { viewModel.activeSheet = .tabSwitcher }) {
                Text("\(viewModel.tabs.count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.20, green: 0.22, blue: 0.25))
                    .frame(width: 24, height: 24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color(red: 0.35, green: 0.38, blue: 0.42), lineWidth: 1.5)
                    )
            }
            .padding(.trailing, 8)
        }
        .frame(height: 38)
        .background(Color(red: 0.87, green: 0.90, blue: 0.94))
    }
}

private struct ChromeTabChip: View {
    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            if tab.isLoading {
                ProgressView()
                    .scaleEffect(0.65)
                    .frame(width: 14, height: 14)
            } else {
                Image(systemName: tab.isIncognito ? "eyeglasses" : (tab.isNewTabPage ? "globe" : "desktopcomputer"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(tab.isIncognito ? .purple : (isActive ? Color(red: 0.10, green: 0.45, blue: 0.91) : .secondary))
            }

            Text(tab.title)
                .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                .foregroundColor(isActive ? Color(red: 0.12, green: 0.13, blue: 0.15) : Color(red: 0.32, green: 0.35, blue: 0.39))
                .lineLimit(1)
                .frame(maxWidth: 115, alignment: .leading)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isActive ? Color.white : Color.white.opacity(0.45))
                .shadow(color: isActive ? Color.black.opacity(0.08) : .clear, radius: 2, y: 1)
        )
        .onTapGesture(perform: onSelect)
    }
}
