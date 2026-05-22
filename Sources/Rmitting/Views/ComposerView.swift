import SwiftUI

struct ComposerView: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var newTitle: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle")
                .foregroundStyle(.secondary)

            TextField("添加待办", text: $newTitle)
                .textFieldStyle(.plain)
                .focused($focused)
                .disabled(!model.canAddTodoInCurrentScope)
                .onSubmit {
                    Task { await model.addTodo() }
                }
        }
        .onChange(of: model.newTodoFocusToken) { _, _ in
            focused = model.newTodoFocusSectionID == nil
        }
    }
}

struct SectionComposerView: View {
    @Environment(TodoViewModel.self) private var model
    let sectionID: String?

    @State private var title = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle")
                .foregroundStyle(.secondary)

            TextField("添加待办", text: $title)
                .textFieldStyle(.plain)
                .focused($focused)
                .disabled(!model.canAddTodoInCurrentScope)
                .onSubmit {
                    Task { await save() }
                }
        }
        .onChange(of: model.newTodoFocusToken) { _, _ in
            focused = model.newTodoFocusSectionID == sectionID
        }
    }

    private func save() async {
        if await model.addTodo(title: title, sectionID: sectionID) {
            title = ""
        }
    }
}
