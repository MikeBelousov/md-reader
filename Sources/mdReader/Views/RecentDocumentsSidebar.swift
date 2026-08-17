import AppKit
import SwiftUI

struct RecentDocumentsSidebar: View {
    @EnvironmentObject private var recentDocuments: RecentDocumentsStore
    let currentDocumentURL: URL?
    let openDocument: (URL) -> Void
    let chooseDocuments: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if recentDocuments.documents.isEmpty {
                ContentUnavailableView(
                    "Недавних файлов нет",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Откройте или перетащите Markdown-файл")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    Section("Недавние") {
                        ForEach(recentDocuments.documents, id: \.standardizedFileURL) { url in
                            Button {
                                openDocument(url)
                            } label: {
                                RecentDocumentRow(
                                    url: url,
                                    isCurrent: url.standardizedFileURL == currentDocumentURL?.standardizedFileURL
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Показать в Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([url])
                                }
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }

            Divider()

            Button(action: chooseDocuments) {
                Label("Открыть файл…", systemImage: "folder")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(12)
        }
        .navigationTitle("mdReader")
    }
}

private struct RecentDocumentRow: View {
    let url: URL
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: isCurrent ? "doc.text.fill" : "doc.text")
                .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 2) {
                Text(url.deletingPathExtension().lastPathComponent)
                    .lineLimit(1)
                    .fontWeight(isCurrent ? .semibold : .regular)

                Text(url.deletingLastPathComponent().lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
    }
}
