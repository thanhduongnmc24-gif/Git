import SwiftUI

struct NewTabPageView: View {
    @ObservedObject var viewModel: BrowserViewModel
    let isIncognito: Bool
    @State private var searchQuery: String = ""

    private let columns = [
        GridItem(.adaptive(minimum: 74, maximum: 92), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header / ChromeDesk Brand
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(isIncognito ? Color(red: 0.20, green: 0.21, blue: 0.24) : Color(red: 0.10, green: 0.45, blue: 0.91).opacity(0.12))
                            .frame(width: 68, height: 68)

                        Image(systemName: isIncognito ? "eyeglasses" : "desktopcomputer")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(isIncognito ? .white : Color(red: 0.10, green: 0.45, blue: 0.91))
                    }

                    Text(isIncognito ? "Tab Ẩn Danh" : "ChromeDesk")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(isIncognito ? .white : Color(red: 0.13, green: 0.15, blue: 0.18))

                    Text(isIncognito ? "Lịch sử và cookie sẽ tự xóa khi đóng tab." : "Trình duyệt chế độ Chrome Máy tính • Hỗ trợ Ctrl+A / C / V")
                        .font(.system(size: 13))
                        .foregroundColor(isIncognito ? Color.white.opacity(0.7) : .secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(.top, 26)

                // Search Box
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Tìm kiếm Google hoặc nhập địa chỉ web...", text: $searchQuery)
                        .font(.system(size: 15))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .submitLabel(.go)
                        .onSubmit {
                            let q = searchQuery
                            searchQuery = ""
                            viewModel.submitAddress(q)
                        }

                    if !searchQuery.isEmpty {
                        Button(action: { searchQuery = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 46)
                .background(isIncognito ? Color(red: 0.24, green: 0.25, blue: 0.28) : Color.white)
                .foregroundColor(isIncognito ? .white : .primary)
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(0.08), radius: 8, y: 3)
                .padding(.horizontal, 20)

                // Speed Dial Grid
                if !isIncognito {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Truy cập nhanh")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 22)

                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(SpeedDialItem.defaults) { item in
                                Button(action: { viewModel.openURLInActiveTab(item.url) }) {
                                    VStack(spacing: 8) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .fill(Color(hex: item.colorHex).opacity(0.14))
                                                .frame(width: 54, height: 54)
                                            Image(systemName: item.icon)
                                                .font(.system(size: 22, weight: .semibold))
                                                .foregroundColor(Color(hex: item.colorHex))
                                        }
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(Color(red: 0.18, green: 0.20, blue: 0.24))
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // Saved Bookmarks Quick Row
                    if !viewModel.bookmarks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Dấu trang đã lưu")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("Xem tất cả") {
                                    viewModel.activeSheet = .bookmarks
                                }
                                .font(.system(size: 12, weight: .medium))
                            }
                            .padding(.horizontal, 22)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(viewModel.bookmarks.prefix(8)) { bm in
                                        Button(action: { viewModel.openURLInActiveTab(bm.url) }) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "star.fill")
                                                    .font(.system(size: 11))
                                                    .foregroundColor(.orange)
                                                Text(bm.title)
                                                    .font(.system(size: 12, weight: .medium))
                                                    .lineLimit(1)
                                                    .frame(maxWidth: 120, alignment: .leading)
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(Color.white)
                                            .clipShape(Capsule())
                                            .shadow(color: Color.black.opacity(0.05), radius: 3, y: 1)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        }
                    }
                }

                Spacer(minLength: 30)
            }
        }
        .background(isIncognito ? Color(red: 0.13, green: 0.14, blue: 0.16) : Color(red: 0.96, green: 0.97, blue: 0.98))
    }
}

private extension Color {
    init(hex: UInt) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}
