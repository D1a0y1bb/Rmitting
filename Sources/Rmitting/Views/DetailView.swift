import SwiftUI

struct DetailView: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var searchText: String
    @State private var collapsedSectionIDs: Set<String> = []

    var body: some View {
        @Bindable var model = model

        Group {
            if hasNoSearchResults {
                CenteredEmptyState(
                    title: "没有搜索结果",
                    systemImage: "magnifyingglass",
                    subtitle: "未找到“\(searchQuery)”"
                )
            } else if isDeletedScope && filteredDeletedItems.isEmpty {
                CenteredEmptyState(
                    title: "没有最近删除项目",
                    systemImage: "trash",
                    subtitle: "最近删除"
                )
            } else if shouldShowEmptyState {
                CenteredEmptyState(
                    title: emptyTitle,
                    systemImage: emptySystemImage,
                    subtitle: model.currentTitle
                )
            } else {
                List {
                    if isDeletedScope {
                        Section {
                            ForEach(filteredDeletedItems) { item in
                                DeletedTodoRowView(item: item)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(rowInsets)
                            }
                        } header: {
                            Text("\(filteredDeletedItems.count) 项")
                        }
                    } else {
                        if model.canAddTodoInCurrentScope && !model.shouldShowSectionsInCurrentScope && !isSearching {
                            Section {
                                ComposerView(newTitle: $model.newTitle)
                                    .listRowInsets(composerInsets)
                            }
                        }

                        if model.shouldShowSectionsInCurrentScope {
                            ForEach(Array(sectionBuckets.enumerated()), id: \.element.id) { index, bucket in
                                Section {
                                    if !collapsedSectionIDs.contains(bucket.id) {
                                        if !isSearching {
                                            SectionComposerView(sectionID: bucket.section?.id)
                                                .listRowInsets(composerInsets)
                                        }

                                        ForEach(bucket.items) { item in
                                            sectionedRow(item)
                                                .listRowSeparator(.hidden)
                                                .listRowInsets(rowInsets)
                                        }
                                    }
                                } header: {
                                    sectionHeader(for: bucket, index: index)
                                }
                            }
                        } else {
                            Section {
                                if canReorder {
                                    ForEach(filteredItems) { item in
                                        reorderableRow(item)
                                            .listRowSeparator(.hidden)
                                            .listRowInsets(rowInsets)
                                    }
                                    .onMove { source, destination in
                                        model.moveVisibleItems(from: source, to: destination)
                                    }
                                } else {
                                    ForEach(filteredItems) { item in
                                        TodoRowView(item: item)
                                            .listRowSeparator(.hidden)
                                            .listRowInsets(rowInsets)
                                    }
                                }
                            } header: {
                                DetailSectionHeader()
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 12, for: .scrollContent)
            }
        }
        .navigationTitle(model.currentTitle)
    }

    private var rowInsets: EdgeInsets {
        EdgeInsets(top: 5, leading: 18, bottom: 5, trailing: 18)
    }

    private var composerInsets: EdgeInsets {
        EdgeInsets(top: 4, leading: 18, bottom: 8, trailing: 18)
    }

    private var isDeletedScope: Bool {
        if case .deleted = model.selectedScope {
            return true
        }

        return false
    }

    private var searchQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool {
        !searchQuery.isEmpty
    }

    private var hasNoSearchResults: Bool {
        guard isSearching else { return false }

        if isDeletedScope {
            return filteredDeletedItems.isEmpty
        }

        return filteredItems.isEmpty
    }

    private var shouldShowEmptyState: Bool {
        !isDeletedScope &&
            !isSearching &&
            !model.shouldShowSectionsInCurrentScope &&
            filteredItems.isEmpty &&
            !model.canAddTodoInCurrentScope
    }

    private var emptyTitle: String {
        switch model.selectedScope {
        case .completed:
            "没有已完成项目"
        case .archived:
            "没有归档项目"
        default:
            "没有待办"
        }
    }

    private var emptySystemImage: String {
        switch model.selectedScope {
        case .archived:
            "archivebox"
        default:
            "checkmark.circle"
        }
    }

    private var filteredItems: [TodoItem] {
        guard !searchQuery.isEmpty else {
            return model.visibleItems
        }

        return model.visibleItems.filter { item in
            [
                item.title,
                item.notes,
                item.location,
                item.reminderListTitle
            ]
            .compactMap { $0 }
            .contains { $0.localizedCaseInsensitiveContains(searchQuery) }
        }
    }

    private var filteredDeletedItems: [DeletedTodoItem] {
        guard !searchQuery.isEmpty else {
            return model.deletedItems
        }

        return model.deletedItems.filter { item in
            [
                item.title,
                item.notes,
                item.location,
                item.reminderListTitle
            ]
            .compactMap { $0 }
            .contains { $0.localizedCaseInsensitiveContains(searchQuery) }
        }
    }

    private var canReorder: Bool {
        model.selectedScope.isGroup &&
            !isSearching
    }

    private var sectionBuckets: [TodoSectionBucket] {
        guard let scopeID = model.currentSectionScopeID else { return [] }

        let sections = model.currentSections
        let sectionIDs = Set(sections.map(\.id))
        var buckets = sections.map { section in
            TodoSectionBucket(
                id: section.id,
                title: section.name,
                section: section,
                items: filteredItems.filter { $0.sectionID == section.id }
            )
        }

        let otherItems = filteredItems.filter { item in
            guard let sectionID = item.sectionID else { return true }
            return !sectionIDs.contains(sectionID)
        }

        if !otherItems.isEmpty || (!isSearching && !sections.isEmpty) {
            buckets.append(
                TodoSectionBucket(
                    id: TodoSection.otherID(for: scopeID),
                    title: "其他",
                    section: nil,
                    items: otherItems
                )
            )
        }

        if isSearching {
            return buckets.filter { !$0.items.isEmpty }
        }

        return buckets
    }

    @ViewBuilder
    private func sectionHeader(for bucket: TodoSectionBucket, index: Int) -> some View {
        if index == 0 {
            VStack(alignment: .leading, spacing: 12) {
                DetailSectionHeader()
                TodoSectionHeaderView(
                    bucket: bucket,
                    isCollapsed: collapsedSectionIDs.contains(bucket.id),
                    toggle: { toggleSection(bucket.id) }
                )
            }
        } else {
            TodoSectionHeaderView(
                bucket: bucket,
                isCollapsed: collapsedSectionIDs.contains(bucket.id),
                toggle: { toggleSection(bucket.id) }
            )
        }
    }

    private func toggleSection(_ id: String) {
        if collapsedSectionIDs.contains(id) {
            collapsedSectionIDs.remove(id)
        } else {
            collapsedSectionIDs.insert(id)
        }
    }

    @ViewBuilder
    private func sectionedRow(_ item: TodoItem) -> some View {
        if canReorder {
            reorderableRow(item)
        } else {
            TodoRowView(item: item)
        }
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

private struct CenteredEmptyState: View {
    let title: String
    let systemImage: String
    let subtitle: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(subtitle)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct TodoSectionBucket: Identifiable {
    let id: String
    let title: String
    let section: TodoSection?
    let items: [TodoItem]
}

private struct TodoSectionHeaderView: View {
    @Environment(TodoViewModel.self) private var model
    let bucket: TodoSectionBucket
    let isCollapsed: Bool
    let toggle: () -> Void

    @State private var renamingSection: TodoSection?
    @State private var sectionPendingDeletion: TodoSection?

    var body: some View {
        HStack(spacing: 8) {
            Text(bucket.title)
                .font(.headline)

            Spacer()

            Button(action: toggle) {
                Label(isCollapsed ? "展开分区" : "收起分区", systemImage: isCollapsed ? "chevron.right" : "chevron.down")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help(isCollapsed ? "展开分区" : "收起分区")
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .contextMenu {
            if let section = bucket.section {
                Button {
                    renamingSection = section
                } label: {
                    Label("重命名分区", systemImage: "pencil")
                }

                Button(role: .destructive) {
                    sectionPendingDeletion = section
                } label: {
                    Label("删除分区", systemImage: "trash")
                }
            }
        }
        .sheet(item: $renamingSection) { section in
            RenameSectionSheet(section: section) {
                renamingSection = nil
            }
        }
        .confirmationDialog(
            "删除分区？",
            isPresented: Binding(
                get: { sectionPendingDeletion != nil },
                set: { isPresented in
                    if !isPresented {
                        sectionPendingDeletion = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("删除分区", role: .destructive) {
                guard let section = sectionPendingDeletion else { return }
                model.deleteSection(id: section.id)
                sectionPendingDeletion = nil
            }

            Button("取消", role: .cancel) {
                sectionPendingDeletion = nil
            }
        } message: {
            Text("分区里的待办会移到“其他”。")
        }
    }
}

private struct RenameSectionSheet: View {
    @Environment(TodoViewModel.self) private var model
    let section: TodoSection
    let onClose: () -> Void

    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        Form {
            TextField("名称", text: $name)
                .focused($focused)
                .onSubmit(save)

            HStack {
                Spacer()

                Button("取消") {
                    onClose()
                }

                Button("保存") {
                    save()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            name = section.name
            focused = true
        }
    }

    private func save() {
        model.renameSection(id: section.id, to: name)
        onClose()
    }
}

private struct DetailSectionHeader: View {
    @Environment(TodoViewModel.self) private var model

    var body: some View {
        HStack(spacing: 4) {
            Text("\(model.currentCompletedCount) 项完成")
                .foregroundStyle(.secondary)
            if model.currentCompletedCount > 0 {
                Text("·")
                    .foregroundStyle(.secondary)
                Button("清除") {
                    model.archiveCompletedInSelectedGroup()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
            }
        }
        .font(.callout)
        .padding(.bottom, 4)
    }
}
