import SwiftUI

struct TodoRowView: View {
    @Environment(TodoViewModel.self) private var model
    let item: TodoItem
    let isSelected: Bool
    let focusResetToken: UUID
    let onSelect: () -> Void

    @State private var draftTitle = ""
    @State private var detailsItem: TodoItem?
    @State private var isConfirmingDeletion = false
    @State private var isHovering = false
    @State private var isEditingTitle = false
    @FocusState private var isTitleFocused: Bool

    init(
        item: TodoItem,
        isSelected: Bool = false,
        focusResetToken: UUID = UUID(),
        onSelect: @escaping () -> Void = {}
    ) {
        self.item = item
        self.isSelected = isSelected
        self.focusResetToken = focusResetToken
        self.onSelect = onSelect
    }

    var body: some View {
        HStack(alignment: .center, spacing: ReminderRowMetrics.textSpacing) {
            CompletionButton(isCompleted: item.isCompleted, title: item.title) {
                Task { await model.setCompleted(id: item.id, isCompleted: !item.isCompleted) }
            }

            VStack(alignment: .leading, spacing: 2) {
                if isEditingTitle {
                    TextField("待办标题", text: $draftTitle, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.body)
                        .focused($isTitleFocused)
                        .lineLimit(1...3)
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                        .onSubmit {
                            stopEditingTitle(commit: true)
                        }
                } else {
                    Button {
                        startEditing()
                    } label: {
                        Text(item.title)
                            .font(.body)
                            .lineLimit(1...3)
                            .foregroundStyle(item.isCompleted ? .secondary : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minHeight: ReminderRowMetrics.controlSize, alignment: .center)

            Spacer(minLength: 12)

            Button {
                onSelect()
                detailsItem = item
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: ReminderRowMetrics.infoIconSize, weight: .regular))
                    .frame(
                        width: ReminderRowMetrics.infoHitSize,
                        height: ReminderRowMetrics.infoHitSize,
                        alignment: .center
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.blue)
            .opacity(shouldShowDetailsButton ? 1 : 0)
            .allowsHitTesting(shouldShowDetailsButton)
            .help("详情")
            .popover(item: $detailsItem, attachmentAnchor: .point(.trailing), arrowEdge: .trailing) { detailsItem in
                TodoDetailsPopover(item: detailsItem)
            }
            .padding(.trailing, ReminderRowMetrics.infoTrailingInset)
        }
        .padding(.vertical, ReminderRowMetrics.rowVerticalPadding)
        .frame(minHeight: ReminderRowMetrics.rowMinHeight, alignment: .center)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                if showsSelectionBackground {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.primary.opacity(ReminderRowMetrics.selectionLeadingOpacity),
                                    Color.primary.opacity(ReminderRowMetrics.selectionTrailingOpacity)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .padding(.horizontal, -ReminderRowMetrics.selectionHorizontalBleed)
                }

                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onSelect()
                        if isEditingTitle {
                            stopEditingTitle(commit: true)
                        }
                    }
            }
        }
        .listRowSeparator(.hidden)
        .onHover { hovering in
            isHovering = hovering
        }
        .onChange(of: isTitleFocused) { _, focused in
            if focused {
                onSelect()
            }

            if !focused, isEditingTitle {
                stopEditingTitle(commit: true)
            }
        }
        .contextMenu {
            Button {
                detailsItem = item
            } label: {
                Label("详情", systemImage: "info.circle")
            }

            if item.isArchived {
                Button {
                    model.restoreArchived(id: item.id)
                } label: {
                    Label("恢复", systemImage: "arrow.uturn.backward")
                }
            } else if item.isCompleted {
                Button {
                    model.archiveTodo(id: item.id)
                } label: {
                    Label("归档", systemImage: "archivebox")
                }
            }

            if model.shouldShowSectionsInCurrentScope {
                Menu("移动到分区") {
                    Button {
                        model.moveTodo(id: item.id, toSection: nil)
                    } label: {
                        Label("其他", systemImage: isInOtherSection ? "checkmark" : "tray")
                    }
                    .disabled(isInOtherSection)

                    ForEach(model.currentSections) { section in
                        Button {
                            model.moveTodo(id: item.id, toSection: section.id)
                        } label: {
                            Label(section.name, systemImage: item.sectionID == section.id ? "checkmark" : "list.bullet")
                        }
                        .disabled(item.sectionID == section.id)
                    }
                }
            }

            Menu("移动到本机清单") {
                ForEach(model.groups) { group in
                    Button {
                        model.moveTodo(id: item.id, toGroup: group.id)
                    } label: {
                        Label(group.name, systemImage: group.id == item.groupID ? "checkmark" : "list.bullet")
                    }
                    .disabled(group.id == item.groupID)
                }
            }

            if !systemReminderListMenuItems.isEmpty {
                Menu("移动到 Apple 提醒事项") {
                    ForEach(systemReminderListMenuItems) { reminderList in
                        Button {
                            Task {
                                await model.moveTodo(id: item.id, toReminderList: reminderList.id)
                            }
                        } label: {
                            Label(
                                reminderList.title,
                                systemImage: reminderList.id == item.reminderListIdentifier ? "checkmark" : "list.bullet"
                            )
                        }
                        .disabled(reminderList.id == item.reminderListIdentifier)
                    }
                }
            }

            Button(role: .destructive) {
                isConfirmingDeletion = true
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
        .confirmationDialog(
            "删除待办？",
            isPresented: $isConfirmingDeletion,
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                Task { await model.deleteTodo(id: item.id) }
            }

            Button("取消", role: .cancel) {}
        } message: {
            Text("会从 Apple 提醒事项删除，并保留在最近删除中。")
        }
        .onAppear {
            draftTitle = item.title
        }
        .onChange(of: item.title) { _, newValue in
            if !isEditingTitle {
                draftTitle = newValue
            }
        }
        .onChange(of: focusResetToken) { _, _ in
            stopEditingTitle(commit: true)
        }
    }

    private func commitTitle() {
        let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            draftTitle = item.title
            return
        }

        guard trimmed != item.title else { return }
        Task {
            await model.renameTodo(id: item.id, title: trimmed)
        }
    }

    private func startEditing() {
        draftTitle = item.title
        onSelect()
        isEditingTitle = true
        DispatchQueue.main.async {
            isTitleFocused = true
        }
    }

    private func stopEditingTitle(commit: Bool) {
        if commit {
            commitTitle()
        } else {
            draftTitle = item.title
        }

        isTitleFocused = false
        isEditingTitle = false
    }

    private var isInOtherSection: Bool {
        guard let sectionID = item.sectionID else { return true }
        return !model.currentSections.contains(where: { $0.id == sectionID })
    }

    private var systemReminderListMenuItems: [SystemReminderListMenuItem] {
        model.reminderLists.compactMap(SystemReminderListMenuItem.init)
    }

    private var shouldShowDetailsButton: Bool {
        isSelected || isHovering || detailsItem != nil
    }

    private var showsSelectionBackground: Bool {
        isSelected
    }
}

private struct CompletionButton: View {
    let isCompleted: Bool
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(isCompleted ? .blue : uncheckedStroke, lineWidth: 1.8)

                if isCompleted {
                    Circle()
                        .fill(.blue)
                        .padding(1.8)
                }
            }
            .frame(width: ReminderRowMetrics.controlSize, height: ReminderRowMetrics.controlSize)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(isCompleted ? "已完成" : "未完成"))
        .accessibilityHint(Text(isCompleted ? "标记为未完成" : "标记为完成"))
    }

    private var uncheckedStroke: Color {
        Color.secondary.opacity(0.38)
    }
}

private enum ReminderRowMetrics {
    static let controlSize: CGFloat = 17
    static let infoIconSize: CGFloat = 17
    static let infoHitSize: CGFloat = 24
    static let infoTrailingInset: CGFloat = 4
    static let textSpacing: CGFloat = 10
    static let rowVerticalPadding: CGFloat = 2
    static let rowMinHeight: CGFloat = 27
    static let selectionHorizontalBleed: CGFloat = 20
    static let selectionLeadingOpacity: Double = 0.14
    static let selectionTrailingOpacity: Double = 0.08
}

struct DeletedTodoRowView: View {
    @Environment(TodoViewModel.self) private var model
    let item: DeletedTodoItem
    @State private var isConfirmingPermanentDeletion = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: item.wasCompleted ? "checkmark.circle" : "circle")
                .foregroundStyle(.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .lineLimit(1...3)

                Text("\(originalGroupName) · \(item.deletedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                Task { await model.restoreDeleted(item) }
            } label: {
                Label("恢复", systemImage: "arrow.uturn.backward")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("恢复")

            Button(role: .destructive) {
                isConfirmingPermanentDeletion = true
            } label: {
                Label("永久删除", systemImage: "trash")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("永久删除")
        }
        .contextMenu {
            Button {
                Task { await model.restoreDeleted(item) }
            } label: {
                Label("恢复", systemImage: "arrow.uturn.backward")
            }

            Button(role: .destructive) {
                isConfirmingPermanentDeletion = true
            } label: {
                Label("永久删除", systemImage: "trash")
            }
        }
        .confirmationDialog(
            "永久删除待办？",
            isPresented: $isConfirmingPermanentDeletion,
            titleVisibility: .visible
        ) {
            Button("永久删除", role: .destructive) {
                model.removeDeletedPermanently(id: item.id)
            }

            Button("取消", role: .cancel) {}
        } message: {
            Text("此项目会从最近删除中移除，之后不能在 \(AppIdentity.displayName) 中恢复。")
        }
    }

    private var originalGroupName: String {
        model.groups.first(where: { $0.id == item.groupID })?.name ?? "原清单已删除"
    }
}

private struct TodoDetailsPopover: View {
    @Environment(TodoViewModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let item: TodoItem

    @State private var title = ""
    @State private var notes = ""
    @State private var priority = 0
    @State private var isFlagged = false
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @State private var location = ""
    @State private var saveErrorMessage: String?
    @State private var isSaving = false

    var body: some View {
        Form {
            Section {
                TextField("标题", text: $title, axis: .vertical)
                    .font(.headline)
                    .lineLimit(1...3)

                TextField("备注", text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            Section("日期与时间") {
                Toggle("日期", isOn: $hasDueDate)

                if hasDueDate {
                    DatePicker(
                        "时间",
                        selection: $dueDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                }
            }

            Section("组织") {
                LabeledContent("列表", value: currentListTitle)

                Toggle("旗标", isOn: $isFlagged)

                Picker("优先级", selection: $priority) {
                    Text("无").tag(0)
                    Text("高").tag(1)
                    Text("中").tag(5)
                    Text("低").tag(9)
                }
                .disabled(!isFlagged)
            }

            Section("地点与人物") {
                TextField("位置", text: $location)
            }

            if let saveErrorMessage {
                Section {
                    Label(saveErrorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
            }

            HStack {
                Spacer()

                Button("取消") {
                    dismiss()
                }
                .disabled(isSaving)

                Button("保存") {
                    save()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isSaving)
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .frame(width: 330)
        .onAppear(perform: loadValues)
        .onChange(of: isFlagged) { _, newValue in
            priority = newValue ? max(priority, 1) : 0
        }
    }

    private func loadValues() {
        title = item.title
        notes = item.notes ?? ""
        priority = min(max(item.priority, 0), 9)
        isFlagged = priority > 0

        if let itemDueDate = item.dueDate {
            hasDueDate = true
            dueDate = itemDueDate
        } else {
            hasDueDate = false
            dueDate = Date()
        }

        location = item.location ?? ""
    }

    private var currentListTitle: String {
        if let title = item.reminderListTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !title.isEmpty {
            return title
        }

        return model.groups.first(where: { $0.id == item.groupID })?.name ?? TodoGroup.inbox.name
    }

    private func save() {
        guard !isSaving else { return }

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            saveErrorMessage = "标题不能为空"
            return
        }

        let selectedDueDate = hasDueDate ? dueDate : nil
        let selectedPriority = isFlagged ? max(priority, 1) : 0
        isSaving = true
        saveErrorMessage = nil
        model.errorMessage = nil

        Task {
            if trimmedTitle != item.title {
                let didRename = await model.renameTodo(id: item.id, title: trimmedTitle)
                guard didRename else {
                    isSaving = false
                    saveErrorMessage = model.errorMessage ?? "保存失败"
                    return
                }
            }

            let didSave = await model.updateDetails(
                id: item.id,
                notes: notes,
                priority: selectedPriority,
                dueDate: selectedDueDate,
                location: location
            )

            isSaving = false

            guard didSave else {
                saveErrorMessage = model.errorMessage ?? "保存失败"
                return
            }

            dismiss()
        }
    }
}

private struct SystemReminderListMenuItem: Identifiable {
    let id: String
    let title: String

    init?(_ option: ReminderListOption) {
        guard let identifier = option.identifier else { return nil }

        id = identifier
        title = option.title
    }
}
