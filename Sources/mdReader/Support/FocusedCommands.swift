import SwiftUI

struct DocumentCommandActions {
    let toggleEditing: () -> Void
    let showFind: () -> Void
}

private struct DocumentCommandActionsKey: FocusedValueKey {
    typealias Value = DocumentCommandActions
}

extension FocusedValues {
    var documentCommandActions: DocumentCommandActions? {
        get { self[DocumentCommandActionsKey.self] }
        set { self[DocumentCommandActionsKey.self] = newValue }
    }
}

struct MDReaderCommands: Commands {
    @FocusedValue(\.documentCommandActions) private var actions

    var body: some Commands {
        CommandMenu("Документ") {
            Button("Переключить режим редактирования") {
                actions?.toggleEditing()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Divider()

            Button("Найти…") {
                actions?.showFind()
            }
            .keyboardShortcut("f")
            .disabled(actions == nil)
        }
    }
}
