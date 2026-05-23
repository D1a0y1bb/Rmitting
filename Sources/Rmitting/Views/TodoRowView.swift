import SwiftUI

struct TodoRowView: View {
    @Environment(TodoViewModel.self) private var model
    let item: TodoItem

    @State private var draftTitle = ""
    @State private var detailsItem: TodoItem?
    @State private var isConfirmingDeletion = false
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CompletionButton(isCompleted: item.isCompleted, title: item.title) {
                Task { await model.setCompleted(id: item.id, isCompleted: !item.isCompleted) }
            }
            .padding(.top, 3)

            VStack(alignment: .leading, spacing: 3) {
                TextField("待办标题", text: $draftTitle, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.body.weight(.medium))
                    .focused($isEditing)
                    .lineLimit(1...4)
                    .strikethrough(item.isCompleted)
                    .foregroundStyle(item.isCompleted ? .secondary : .primary)
                    .onSubmit {
                        commitTitle()
                    }
                    .onChange(of: isEditing) { _, editing in
                        if !editing {
                            commitTitle()
                        }
                    }

                TodoMetadataLine(item: item)
            }

            Spacer(minLength: 8)

            Button {
                detailsItem = item
            } label: {
                Label("详情", systemImage: "info.circle")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .help("详情")
        }
        .padding(.vertical, 5)
        .listRowSeparator(.hidden)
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
        .sheet(item: $detailsItem) { detailsItem in
            TodoDetailsSheet(item: detailsItem)
        }
        .onAppear {
            draftTitle = item.title
        }
        .onChange(of: item.title) { _, newValue in
            if !isEditing {
                draftTitle = newValue
            }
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

    private var isInOtherSection: Bool {
        guard let sectionID = item.sectionID else { return true }
        return !model.currentSections.contains(where: { $0.id == sectionID })
    }

    private var systemReminderListMenuItems: [SystemReminderListMenuItem] {
        model.reminderLists.compactMap(SystemReminderListMenuItem.init)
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
                    .stroke(isCompleted ? Color.secondary : Color.secondary.opacity(0.42), lineWidth: 1.5)
                    .frame(width: 20, height: 20)

                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(isCompleted ? "已完成" : "未完成"))
        .accessibilityHint(Text(isCompleted ? "标记为未完成" : "标记为完成"))
    }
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

private struct TodoMetadataLine: View {
    let item: TodoItem

    var body: some View {
        if !metadataText.isEmpty {
            Text(metadataText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var metadataText: String {
        var parts: [String] = []

        if let dueDate = item.dueDate {
            parts.append(dueDate.formatted(date: .abbreviated, time: .shortened))
        }

        if let location = item.location?.trimmingCharacters(in: .whitespacesAndNewlines),
           !location.isEmpty {
            parts.append(location)
        }

        if item.priority > 0 {
            parts.append(priorityLabel)
        }

        if item.notes?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            parts.append("有备注")
        }

        if let reminderListTitle = item.reminderListTitle,
           !reminderListTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(reminderListTitle)
        }

        return parts.joined(separator: " · ")
    }

    private var priorityLabel: String {
        switch item.priority {
        case 1:
            "高优先级"
        case 5:
            "中优先级"
        case 9:
            "低优先级"
        default:
            "优先级 \(item.priority)"
        }
    }
}

private struct TodoDetailsSheet: View {
    @Environment(TodoViewModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let item: TodoItem

    @State private var notes = ""
    @State private var priority = 0
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @State private var location = ""
    @State private var saveErrorMessage: String?
    @State private var isSaving = false

    var body: some View {
        Form {
            Section {
                LabeledContent("标题") {
                    Text(item.title)
                        .lineLimit(1...3)
                        .multilineTextAlignment(.trailing)
                }
            }

            Section("提醒事项") {
                Picker("优先级", selection: $priority) {
                    ForEach(0...9, id: \.self) { value in
                        Text(priorityTitle(for: value))
                            .tag(value)
                    }
                }

                Toggle("截止时间", isOn: $hasDueDate)

                if hasDueDate {
                    DatePicker(
                        "日期",
                        selection: $dueDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                }

                TextField("位置", text: $location)
            }

            Section("备注") {
                TextEditor(text: $notes)
                    .frame(minHeight: 110)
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
        .padding(18)
        .frame(width: 460)
        .onAppear(perform: loadValues)
    }

    private func loadValues() {
        notes = item.notes ?? ""
        priority = min(max(item.priority, 0), 9)

        if let itemDueDate = item.dueDate {
            hasDueDate = true
            dueDate = itemDueDate
        } else {
            hasDueDate = false
            dueDate = Date()
        }

        location = item.location ?? ""
    }

    private func save() {
        guard !isSaving else { return }

        let selectedDueDate = hasDueDate ? dueDate : nil
        isSaving = true
        saveErrorMessage = nil
        model.errorMessage = nil

        Task {
            let didSave = await model.updateDetails(
                id: item.id,
                notes: notes,
                priority: priority,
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

    private func priorityTitle(for value: Int) -> String {
        switch value {
        case 0:
            "无"
        case 1:
            "1 高"
        case 5:
            "5 中"
        case 9:
            "9 低"
        default:
            "\(value)"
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
