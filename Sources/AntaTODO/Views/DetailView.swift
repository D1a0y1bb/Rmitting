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
