import SwiftUI

struct DetailView: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var searchText: String
    @State private var collapsedSectionIDs: Set<String> = []
    @State private var selectedTodoID: String?
    @State private var activeComposerTarget: ComposerTarget?
    @State private var focusResetToken = UUID()

    var body: some View {
        @Bindable var model = model

        ZStack {
            Color(nsColor: .textBackgroundColor)
                .ignoresSafeArea()

            GeometryReader { geometry in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                clearSelection()
                            }

                        VStack(alignment: .leading, spacing: 14) {
                            DetailTopHeader(
                                title: model.currentTitle,
                                count: displayCount,
                                tint: titleTint
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                clearSelection()
                            }

                            if !isDeletedScope {
                                DetailSectionHeader(tint: titleTint)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        clearSelection()
                                    }
                            }

                            detailContent(emptyStateHeight: emptyStateHeight(in: geometry.size.height))
                        }
                        .padding(.horizontal, DetailLayout.contentHorizontalPadding)
                        .padding(.top, DetailLayout.headerTopPadding)
                        .padding(.bottom, 32)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
                }
                .ignoresSafeArea(.container, edges: .top)
            }
        }
        .onChange(of: model.selectedScope) { _, _ in
            clearSelection()
            hideComposer()
        }
        .onChange(of: model.newTodoFocusToken) { _, _ in
            clearSelection()
            showComposerForFocusRequest()
        }
        .onChange(of: searchText) { _, _ in
            clearSelection()
            hideComposer()
        }
    }

    @ViewBuilder
    private func detailContent(emptyStateHeight: CGFloat) -> some View {
        @Bindable var model = model

        if hasNoSearchResults {
            CenteredEmptyState(title: "没有提醒事项")
            .frame(minHeight: emptyStateHeight)
        } else if isDeletedScope && filteredDeletedItems.isEmpty {
            CenteredEmptyState(title: "没有提醒事项")
            .frame(minHeight: emptyStateHeight)
        } else if shouldShowEmptyState {
            CenteredEmptyState(title: "没有提醒事项")
            .frame(minHeight: emptyStateHeight)
        } else if isDeletedScope {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(filteredDeletedItems) { item in
                    DeletedTodoRowView(item: item)
                }
            }
        } else if model.shouldShowSectionsInCurrentScope {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(sectionBuckets.enumerated()), id: \.element.id) { index, bucket in
                    sectionBlock(for: bucket, index: index)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if activeComposerTarget == .root && model.canAddTodoInCurrentScope && !isSearching {
                    ComposerView(
                        newTitle: $model.newTitle,
                        focusResetToken: focusResetToken,
                        onFocus: clearSelection,
                        onSave: hideComposer
                    )
                }

                ForEach(filteredItems) { item in
                    if canReorder {
                        reorderableRow(item)
                    } else {
                        TodoRowView(
                            item: item,
                            isSelected: selectedTodoID == item.id,
                            focusResetToken: focusResetToken,
                            onSelect: { selectedTodoID = item.id }
                        )
                    }
                }
            }
        }
    }

    private func emptyStateHeight(in availableHeight: CGFloat) -> CGFloat {
        max(260, availableHeight - (isDeletedScope ? 242 : 310))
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
            filteredItems.isEmpty &&
            activeComposerTarget == nil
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

    private var displayCount: Int {
        isDeletedScope ? filteredDeletedItems.count : filteredItems.count
    }

    private var titleTint: Color {
        ScopeAppearance.tint(for: model.selectedScope, title: model.currentTitle)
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
    private func sectionBlock(for bucket: TodoSectionBucket, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TodoSectionHeaderView(
                bucket: bucket,
                isCollapsed: collapsedSectionIDs.contains(bucket.id),
                toggle: { toggleSection(bucket.id) }
            )

            if !collapsedSectionIDs.contains(bucket.id) {
                if activeComposerTarget == .section(bucket.section?.id) && !isSearching {
                    SectionComposerView(
                        sectionID: bucket.section?.id,
                        focusResetToken: focusResetToken,
                        onFocus: clearSelection,
                        onSave: hideComposer
                    )
                }

                ForEach(bucket.items) { item in
                    sectionedRow(item)
                }
            }
        }
        .padding(.top, index == 0 ? 0 : 4)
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
            TodoRowView(
                item: item,
                isSelected: selectedTodoID == item.id,
                focusResetToken: focusResetToken,
                onSelect: { selectedTodoID = item.id }
            )
        }
    }

    private func reorderableRow(_ item: TodoItem) -> some View {
        TodoRowView(
            item: item,
            isSelected: selectedTodoID == item.id,
            focusResetToken: focusResetToken,
            onSelect: { selectedTodoID = item.id }
        )
            .draggable(item.id)
            .dropDestination(for: String.self) { draggedIDs, _ in
                guard let draggedID = draggedIDs.first else { return false }
                model.moveVisibleItem(id: draggedID, before: item.id)
                return true
            }
    }

    private func clearSelection() {
        selectedTodoID = nil
        focusResetToken = UUID()
    }

    private func showComposerForFocusRequest() {
        guard model.canAddTodoInCurrentScope, !isSearching else { return }

        if model.shouldShowSectionsInCurrentScope {
            activeComposerTarget = .section(model.newTodoFocusSectionID)
        } else {
            activeComposerTarget = .root
        }
    }

    private func hideComposer() {
        activeComposerTarget = nil
        model.newTitle = ""
    }
}

private enum ComposerTarget: Equatable {
    case root
    case section(String?)
}

private struct DetailTopHeader: View {
    let title: String
    let count: Int
    let tint: Color

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 16) {
            Text(title)
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 16)

            Text("\(count)")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

private enum DetailLayout {
    static let contentHorizontalPadding: CGFloat = 20
    static let headerTopPadding: CGFloat = 64
}

private struct CenteredEmptyState: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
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
    let tint: Color
    @State private var isShowingClearOptions = false

    var body: some View {
        HStack(spacing: 4) {
            Text("\(model.currentCompletedCount) 项完成")
                .foregroundStyle(.secondary)

            if model.currentCompletedCount > 0 {
                Text("·")
                    .foregroundStyle(.secondary)

                Button("清除") {
                    isShowingClearOptions = true
                }
                .buttonStyle(.plain)
                .foregroundStyle(tint)
                .popover(isPresented: $isShowingClearOptions, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        clearOption("超过 1 个月") {
                            model.archiveCompletedOlderThanOneMonthInSelectedGroup()
                        }

                        clearOption("所有完成项目") {
                            model.archiveCompletedInSelectedGroup()
                        }
                    }
                    .padding(.vertical, 6)
                    .frame(width: 160)
                }
            }

            Spacer()

            Button(model.showCompleted ? "隐藏" : "显示") {
                model.setShowCompleted(!model.showCompleted)
            }
            .buttonStyle(.plain)
            .foregroundStyle(tint)
        }
        .font(.system(size: 14, weight: .regular))
        .padding(.bottom, 2)
    }

    private func clearOption(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            isShowingClearOptions = false
            action()
        } label: {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }
}
