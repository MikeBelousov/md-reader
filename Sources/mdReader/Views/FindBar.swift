import SwiftUI

struct FindBar: View {
    @Binding var query: String
    let previous: () -> Void
    let next: () -> Void
    let close: () -> Void

    @FocusState private var isSearchFieldFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Найти в документе", text: $query)
                .textFieldStyle(.plain)
                .focused($isSearchFieldFocused)
                .onSubmit(next)

            Button(action: previous) {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.plain)
            .disabled(query.isEmpty)
            .help("Предыдущее совпадение")

            Button(action: next) {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.plain)
            .disabled(query.isEmpty)
            .help("Следующее совпадение")

            Button(action: close) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .help("Закрыть поиск")
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .onAppear { isSearchFieldFocused = true }
    }
}
