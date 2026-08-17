import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DocumentRootView: View {
    @Binding var document: MarkdownDocument
    let fileURL: URL?
    let isEditable: Bool

    @EnvironmentObject private var recentDocuments: RecentDocumentsStore
    @Environment(\.openDocument) private var openDocument

    @SceneStorage("document.isEditing") private var isEditing = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var isFindPresented = false
    @State private var searchRequest = SearchRequest()
    @State private var isDropTargeted = false

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            RecentDocumentsSidebar(
                currentDocumentURL: fileURL,
                openDocument: open,
                chooseDocuments: chooseDocuments
            )
                .navigationSplitViewColumnWidth(min: 190, ideal: 235, max: 310)
        } detail: {
            documentContent
                .safeAreaInset(edge: .top, spacing: 0) {
                    if isFindPresented {
                        FindBar(
                            query: searchQueryBinding,
                            previous: { performSearch(.backward) },
                            next: { performSearch(.forward) },
                            close: closeFind
                        )
                    }
                }
        }
        .frame(minWidth: 720, minHeight: 500)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: toggleSidebarVisibility) {
                    Label("Недавние файлы", systemImage: "sidebar.left")
                }
                .help("Показать или скрыть недавние файлы")
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: showFind) {
                    Label("Найти", systemImage: "magnifyingglass")
                }
                .help("Найти в документе (⌘F)")

                Button(action: toggleEditing) {
                    Label(
                        isEditing ? "Закончить редактирование" : "Редактировать",
                        systemImage: isEditing ? "checkmark" : "pencil"
                    )
                }
                .help(isEditing ? "Показать только результат" : "Открыть исходный Markdown справа")
                .disabled(!isEditable)
            }
        }
        .focusedSceneValue(
            \.documentCommandActions,
            DocumentCommandActions(toggleEditing: toggleEditing, showFind: showFind)
        )
        .dropDestination(for: URL.self, action: handleDrop, isTargeted: { isDropTargeted = $0 })
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(.tint, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .background(.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            recentDocuments.register(fileURL)
        }
        .onChange(of: fileURL) { _, newURL in
            recentDocuments.register(newURL)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            recentDocuments.refresh()
        }
    }

    @ViewBuilder
    private var documentContent: some View {
        if isEditing {
            HSplitView {
                pane(title: "Просмотр", systemImage: "doc.richtext") {
                    MarkdownPreviewView(
                        markdown: document.text,
                        documentURL: fileURL,
                        searchRequest: searchRequest
                    )
                }
                .frame(minWidth: 300)

                pane(title: "Исходный Markdown", systemImage: "text.alignleft") {
                    MarkdownSourceEditor(text: $document.text, searchRequest: searchRequest)
                }
                .frame(minWidth: 300)
            }
        } else {
            MarkdownPreviewView(
                markdown: document.text,
                documentURL: fileURL,
                searchRequest: searchRequest
            )
        }
    }

    private func pane<Content: View>(
        title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(.bar)

            Divider()
            content()
        }
    }

    private var searchQueryBinding: Binding<String> {
        Binding(
            get: { searchRequest.query },
            set: { newValue in
                searchRequest.query = newValue
                searchRequest.direction = .forward
                searchRequest.sequence += 1
            }
        )
    }

    private func toggleEditing() {
        guard isEditable else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            isEditing.toggle()
        }
    }

    private func toggleSidebarVisibility() {
        withAnimation(.easeInOut(duration: 0.16)) {
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        }
    }

    private func showFind() {
        isFindPresented = true
    }

    private func closeFind() {
        isFindPresented = false
        searchRequest.query = ""
        searchRequest.sequence += 1
    }

    private func performSearch(_ direction: SearchRequest.Direction) {
        searchRequest.direction = direction
        searchRequest.sequence += 1
    }

    private func handleDrop(_ urls: [URL], location: CGPoint) -> Bool {
        let markdownExtensions = Set(["md", "markdown", "mdown", "mkd", "mkdn"])
        let markdownURLs = urls.filter {
            $0.isFileURL && markdownExtensions.contains($0.pathExtension.lowercased())
        }
        guard !markdownURLs.isEmpty else { return false }
        open(markdownURLs)
        return true
    }

    private func open(_ url: URL) {
        open([url])
    }

    private func open(_ urls: [URL]) {
        Task { @MainActor in
            for url in urls {
                do {
                    try await openDocument(at: url)
                } catch {
                    NSAlert(error: error).runModal()
                }
            }
        }
    }

    private func chooseDocuments() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.markdownDocument]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true

        guard panel.runModal() == .OK else { return }
        open(panel.urls)
    }
}
