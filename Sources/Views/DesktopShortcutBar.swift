import SwiftUI

struct DesktopShortcutBar: View {
    @ObservedObject var viewModel: BrowserViewModel

    var body: some View {
        VStack(spacing: 0) {
            Divider()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    // Ctrl+A
                    ShortcutKeyButton(
                        keyLabel: "Ctrl+A",
                        subtitle: "Chọn hết",
                        icon: "selection.pin.in.out",
                        tint: Color(red: 0.10, green: 0.45, blue: 0.91),
                        action: { viewModel.triggerSelectAll() }
                    )

                    // Ctrl+C
                    ShortcutKeyButton(
                        keyLabel: "Ctrl+C",
                        subtitle: "Copy",
                        icon: "doc.on.doc",
                        tint: Color(red: 0.08, green: 0.54, blue: 0.36),
                        action: { viewModel.triggerCopy() }
                    )

                    // Copy All (1-tap Ctrl+A + Ctrl+C)
                    ShortcutKeyButton(
                        keyLabel: "Copy All",
                        subtitle: "Chép tất cả",
                        icon: "doc.on.doc.fill",
                        tint: Color(red: 0.56, green: 0.27, blue: 0.85),
                        emphasized: true,
                        action: { viewModel.triggerCopyAll() }
                    )

                    // Ctrl+V
                    ShortcutKeyButton(
                        keyLabel: "Ctrl+V",
                        subtitle: "Paste",
                        icon: "doc.on.clipboard.fill",
                        tint: Color(red: 0.89, green: 0.42, blue: 0.06),
                        action: { viewModel.triggerPaste() }
                    )

                    // Ctrl+X
                    ShortcutKeyButton(
                        keyLabel: "Ctrl+X",
                        subtitle: "Cắt",
                        icon: "scissors",
                        tint: Color(red: 0.82, green: 0.21, blue: 0.24),
                        action: { viewModel.triggerCut() }
                    )

                    // Ctrl+Z
                    ShortcutKeyButton(
                        keyLabel: "Ctrl+Z",
                        subtitle: "Hoàn tác",
                        icon: "arrow.uturn.backward",
                        tint: Color(red: 0.36, green: 0.40, blue: 0.46),
                        action: { viewModel.triggerUndo() }
                    )

                    // Fullscreen / Hide Top Chrome Bars for more coding space
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.isCompactTopBar.toggle()
                        }
                    }) {
                        VStack(spacing: 2) {
                            Image(systemName: viewModel.isCompactTopBar ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 13, weight: .semibold))
                            Text(viewModel.isCompactTopBar ? "Hiện thanh" : "Rộng màn")
                                .font(.system(size: 9, weight: .medium))
                        }
                        .foregroundColor(viewModel.isCompactTopBar ? .white : Color(red: 0.24, green: 0.26, blue: 0.30))
                        .frame(width: 54, height: 42)
                        .background(viewModel.isCompactTopBar ? Color(red: 0.10, green: 0.45, blue: 0.91) : Color(red: 0.93, green: 0.94, blue: 0.96))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    // Clipboard History
                    Button(action: { viewModel.activeSheet = .clipboardHistory }) {
                        VStack(spacing: 2) {
                            Image(systemName: "list.clipboard")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Lịch sử")
                                .font(.system(size: 9, weight: .medium))
                        }
                        .foregroundColor(Color(red: 0.24, green: 0.26, blue: 0.30))
                        .frame(width: 48, height: 42)
                        .background(Color(red: 0.93, green: 0.94, blue: 0.96))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .background(Color(red: 0.97, green: 0.98, blue: 0.99))
        }
    }
}

private struct ShortcutKeyButton: View {
    let keyLabel: String
    let subtitle: String
    let icon: String
    let tint: Color
    var emphasized: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                VStack(alignment: .leading, spacing: 1) {
                    Text(keyLabel)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                    Text(subtitle)
                        .font(.system(size: 9, weight: .medium))
                        .opacity(emphasized ? 0.9 : 0.78)
                }
            }
            .foregroundColor(emphasized ? .white : tint)
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(emphasized ? tint : tint.opacity(0.11))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(emphasized ? tint : tint.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
