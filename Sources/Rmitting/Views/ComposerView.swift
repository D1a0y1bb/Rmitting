import SwiftUI

struct ComposerView: View {
    @Binding var newTitle: String
    let onFocus: () -> Void
    let onSave: () -> Void

    init(newTitle: Binding<String>, onFocus: @escaping () -> Void = {}, onSave: @escaping () -> Void = {}) {
        _newTitle = newTitle
        self.onFocus = onFocus
        self.onSave = onSave
    }

    var body: some View {
        ReminderComposerInput(title: $newTitle, sectionID: nil, onFocus: onFocus, onSave: onSave)
    }
}

struct SectionComposerView: View {
    let sectionID: String?
    let onFocus: () -> Void
    let onSave: () -> Void

    @State private var title = ""

    init(sectionID: String?, onFocus: @escaping () -> Void = {}, onSave: @escaping () -> Void = {}) {
        self.sectionID = sectionID
        self.onFocus = onFocus
        self.onSave = onSave
    }

    var body: some View {
        ReminderComposerInput(title: $title, sectionID: sectionID, onFocus: onFocus, onSave: onSave)
    }
}

private struct ReminderComposerInput: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var title: String
    let sectionID: String?
    let onFocus: () -> Void
    let onSave: () -> Void

    @FocusState private var isTitleFocused: Bool

    var body: some View {
        HStack(alignment: .center, spacing: ComposerMetrics.textSpacing) {
            Circle()
                .stroke(.tertiary, lineWidth: 1.4)
                .frame(width: ComposerMetrics.controlSize, height: ComposerMetrics.controlSize)

            TextField("新建提醒事项", text: $title, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body.weight(.medium))
                .lineLimit(1...4)
                .focused($isTitleFocused)
                .disabled(!model.canAddTodoInCurrentScope)
                .onSubmit {
                    Task { await save() }
                }
                .frame(minHeight: ComposerMetrics.controlSize, alignment: .center)
        }
        .frame(minHeight: ComposerMetrics.rowMinHeight, alignment: .center)
        .listRowSeparator(.hidden)
        .contentShape(Rectangle())
        .onTapGesture {
            onFocus()
            isTitleFocused = true
        }
        .onChange(of: model.newTodoFocusToken) { _, _ in
            guard model.newTodoFocusSectionID == sectionID else { return }
            onFocus()
            isTitleFocused = true
        }
    }

    private func save() async {
        let didSave = await model.addTodo(title: title, sectionID: sectionID)

        if didSave {
            title = ""
            onSave()
        }
    }
}

private enum ComposerMetrics {
    static let controlSize: CGFloat = 17
    static let textSpacing: CGFloat = 10
    static let rowMinHeight: CGFloat = 27
}
