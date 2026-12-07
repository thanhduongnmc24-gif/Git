import SwiftUI

struct FindInPageBar: View {
    @ObservedObject var viewModel: BrowserViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundColor(.secondary)

            TextField("Tìm trong trang (Ctrl+F)...", text: $viewModel.findQuery)
                .font(.system(size: 14))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .focused($isFocused)
                .submitLabel(.search)
                .onSubmit {
                    viewModel.performFind(backward: false)
                }

            Button(action: { viewModel.performFind(backward: true) }) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 28, height: 28)
            }

            Button(action: { viewModel.performFind(backward: false) }) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 28, height: 28)
            }

            Button(action: {
                viewModel.showFindBar = false
                viewModel.findQuery = ""
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(red: 0.96, green: 0.97, blue: 0.99))
        .overlay(Divider(), alignment: .bottom)
        .onAppear {
            isFocused = true
        }
    }
}
