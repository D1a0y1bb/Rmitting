import SwiftUI

struct DetailView: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var searchText: String

    var body: some View {
        @Bindable var model = model

        List {
            if case .deleted = model.selectedScope {
                if filteredDeletedItems.isEmpty {
                    DeletedEmptyRow()
                } else {
                    Section {
                        ForEach(filteredDeletedItems) { item in
                            DeletedTodoRowView(item: item)
                        }
                    } header: {
                        Text("\(filteredDeletedItems.count) 项")
                    }
                }
            } else {
                if model.canAddTodoInCurrentScope {
                    Section {
                        ComposerView(newTitle: $model.newTitle)
                    }
                }

                if filteredItems.isEmpty {
                    EmptyTodoRow()
                } else {
                    Section {
                        if canReorder {
                            ForEach(filteredItems) { item in
                                reorderableRow(item)
                            }
                            .onMove { source, destination in
                                model.moveVisibleItems(from: source, to: destination)
                            }
                        } else {
                            ForEach(filteredItems) { item in
                                TodoRowView(item: item)
                            }
                        }
                    } header: {
                        DetailSectionHeader()
                    }
                }
            }
        }
        .listStyle(.inset)
        .navigationTitle(model.currentTitle)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DetailStatusBar()
        }
    }

    private var filteredItems: [TodoItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return model.visibleItems
        }

        return model.visibleItems.filter {
            $0.title.localizedCaseInsensitiveContains(query)
        }
    }

    private var filteredDeletedItems: [DeletedTodoItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return model.deletedItems
        }

        return model.deletedItems.filter {
            $0.title.localizedCaseInsensitiveContains(query)
        }
    }

    private var canReorder: Bool {
        model.selectedScope.isGroup &&
            searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func reorderableRow(_ item: TodoItem) -> some View {
        TodoRowView(item: item)
            .draggable(item.id)
            .dropDestination(for: String.self) { draggedIDs, _ in
                guard let draggedID = draggedIDs.first else { return false }
                model.moveVisibleItem(id: draggedID, before: item.id)
                return true
            }
    }
}

private struct DetailSectionHeader: View {
    @Environment(TodoViewModel.self) private var model

    var body: some View {
        HStack {
            Text("\(model.currentCompletedCount) 项完成")
        }
    }
}

private struct DetailStatusBar: View {
    @Environment(TodoViewModel.self) private var model
    @State private var isConfirmingEmptyRecentlyDeleted = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            fullStatusBar
            compactStatusBar
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
        .confirmationDialog(
            "清空最近删除？",
            isPresented: $isConfirmingEmptyRecentlyDeleted,
            titleVisibility: .visible
        ) {
            Button("清空最近删除", role: .destructive) {
                model.emptyRecentlyDeleted()
            }

            Button("取消", role: .cancel) {}
        } message: {
            Text("这些项目会从最近删除中移除，之后不能在 AntaTODO 中恢复。")
        }
    }

    private var fullStatusBar: some View {
        HStack(spacing: 12) {
            statusText

            Spacer()

            if case .deleted = model.selectedScope {
                emptyRecentlyDeletedButton
            } else {
                showCompletedToggle
                archiveCompletedButton

                if model.canRestoreArchivedInCurrentScope {
                    restoreAllArchivedButton
                }
            }
        }
    }

    private var compactStatusBar: some View {
        HStack(spacing: 10) {
            statusText

            Spacer()

            Menu {
                if case .deleted = model.selectedScope {
                    Button("清空最近删除") {
                        isConfirmingEmptyRecentlyDeleted = true
                    }
                    .disabled(model.deletedItems.isEmpty)
                } else {
                    Button(model.showCompleted ? "隐藏已完成" : "显示已完成") {
                        model.setShowCompleted(!model.showCompleted)
                    }

                    Button("归档完成项") {
                        model.archiveCompletedInSelectedGroup()
                    }
                    .disabled(!model.canArchiveCompletedInCurrentScope)

                    if model.canRestoreArchivedInCurrentScope {
                        Button("恢复全部") {
                            model.restoreAllArchived()
                        }
                    }
                }
            } label: {
                Label("更多", systemImage: "ellipsis.circle")
            }
        }
    }

    private var statusText: some View {
        Text(model.statusText)
            .foregroundStyle(model.errorMessage == nil ? Color.secondary : Color.red)
            .lineLimit(1)
    }

    private var showCompletedToggle: some View {
        Toggle(
            "显示已完成",
            isOn: Binding(
                get: { model.showCompleted },
                set: { model.setShowCompleted($0) }
            )
        )
    }

    private var archiveCompletedButton: some View {
        Button("归档完成项") {
            model.archiveCompletedInSelectedGroup()
        }
        .disabled(!model.canArchiveCompletedInCurrentScope)
    }

    private var restoreAllArchivedButton: some View {
        Button("恢复全部") {
            model.restoreAllArchived()
        }
    }

    private var emptyRecentlyDeletedButton: some View {
        Button("清空最近删除") {
            isConfirmingEmptyRecentlyDeleted = true
        }
        .disabled(model.deletedItems.isEmpty)
    }
}

private struct EmptyTodoRow: View {
    @Environment(TodoViewModel.self) private var model

    var body: some View {
        ContentUnavailableView(
            emptyTitle,
            systemImage: emptySystemImage,
            description: Text(model.currentTitle)
        )
        .frame(maxWidth: .infinity, minHeight: 260)
    }

    private var emptyTitle: String {
        switch model.selectedScope {
        case .completed:
            "没有已完成项目"
        case .archived:
            "没有归档项目"
        case .deleted:
            "没有最近删除项目"
        default:
            "没有待办"
        }
    }

    private var emptySystemImage: String {
        switch model.selectedScope {
        case .archived:
            "archivebox"
        case .deleted:
            "trash"
        default:
            "checkmark.circle"
        }
    }
}

private struct DeletedEmptyRow: View {
    var body: some View {
        ContentUnavailableView(
            "没有最近删除项目",
            systemImage: "trash",
            description: Text("最近删除")
        )
        .frame(maxWidth: .infinity, minHeight: 260)
    }
}
