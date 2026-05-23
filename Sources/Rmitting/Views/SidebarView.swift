import SwiftUI

struct SidebarView: View {
    @Environment(TodoViewModel.self) private var model
    @State private var isAddingGroup = false
    @State private var renamingGroup: TodoGroup?
    @State private var groupPendingDeletion: TodoGroup?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: cardColumns, spacing: 8) {
                    ForEach(summaryCards) { card in
                        SidebarSummaryCardView(
                            card: card,
                            isSelected: model.selectedScope == card.scope
                        ) {
                            model.setSelectedScope(card.scope)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    SidebarSectionTitle("我的列表")

                    if model.accessState.allowsReadWrite {
                        ForEach(model.reminderLists.filter { $0.identifier != nil }) { list in
                            if let identifier = list.identifier {
                                SidebarListRow(
                                    title: list.title,
                                    systemImage: list.isDefault ? "list.bullet.clipboard" : "list.bullet",
                                    count: model.totalCount(inReminderList: identifier),
                                    color: .blue,
                                    isSelected: model.selectedScope == .reminderList(identifier)
                                ) {
                                    model.setSelectedScope(.reminderList(identifier))
                                }
                            }
                        }
                    }

                    ForEach(model.groups) { group in
                        SidebarListRow(
                            title: group.name,
                            systemImage: "list.bullet",
                            count: model.totalCount(in: group.id),
                            color: .blue,
                            isSelected: model.selectedScope == .group(group.id)
                        ) {
                            model.setSelectedGroup(group.id)
                        }
                        .contextMenu {
                            Button {
                                model.renameGroupName = group.name
                                renamingGroup = group
                            } label: {
                                Label("重命名清单", systemImage: "pencil")
                            }

                            Button(role: .destructive) {
                                groupPendingDeletion = group
                            } label: {
                                Label("删除清单", systemImage: "trash")
                            }
                            .disabled(group.id == TodoGroup.inbox.id)
                        }
                    }

                    SidebarListRow(
                        title: "最近删除",
                        systemImage: "trash",
                        count: model.recentlyDeletedCount,
                        color: .gray,
                        isSelected: model.selectedScope == .deleted
                    ) {
                        model.setSelectedScope(.deleted)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 18)
        }
        .scrollContentBackground(.hidden)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isAddingGroup = true
                } label: {
                    Label("新建清单", systemImage: "note.text.badge.plus")
                }
                .help("新建清单")
                .disabled(!model.accessState.allowsReadWrite)
                .popover(isPresented: $isAddingGroup) {
                    AddGroupPopover(isPresented: $isAddingGroup)
                }
            }
        }
        .sheet(item: $renamingGroup) { group in
            RenameGroupSheet(group: group) {
                renamingGroup = nil
            }
        }
        .confirmationDialog(
            "删除清单？",
            isPresented: Binding(
                get: { groupPendingDeletion != nil },
                set: { isPresented in
                    if !isPresented {
                        groupPendingDeletion = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("删除清单", role: .destructive) {
                guard let group = groupPendingDeletion else { return }
                model.setSelectedGroup(group.id)
                model.deleteSelectedGroup()
                groupPendingDeletion = nil
            }

            Button("取消", role: .cancel) {
                groupPendingDeletion = nil
            }
        } message: {
            Text("清单里的待办会移到收件箱。此操作不能撤销。")
        }
    }

    private var cardColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]
    }

    private var summaryCards: [SidebarSummaryCard] {
        [
            SidebarSummaryCard(title: "今天", systemImage: "calendar", count: model.todayCount, color: .blue, scope: .today),
            SidebarSummaryCard(title: "计划", systemImage: "calendar.badge.clock", count: model.plannedCount, color: .red, scope: .planned),
            SidebarSummaryCard(title: "全部", systemImage: "tray.full", count: model.activeCount, color: .gray, scope: .all),
            SidebarSummaryCard(title: "旗标", systemImage: "flag.fill", count: model.flaggedCount, color: .orange, scope: .flagged),
            SidebarSummaryCard(title: "紧急", systemImage: "alarm.fill", count: model.urgentCount, color: .pink, scope: .urgent),
            SidebarSummaryCard(title: "完成", systemImage: "checkmark", count: model.allCompletedCount, color: .secondary, scope: .completed),
            SidebarSummaryCard(title: "归档", systemImage: "archivebox.fill", count: model.archivedCount, color: .teal, scope: .archived)
        ]
    }
}

private struct SidebarSummaryCard: Identifiable {
    let title: String
    let systemImage: String
    let count: Int
    let color: Color
    let scope: SidebarScope

    var id: SidebarScope { scope }
}

private struct SidebarSummaryCardView: View {
    let card: SidebarSummaryCard
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Image(systemName: card.systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 25, height: 25)
                        .background(iconBackground, in: RoundedRectangle(cornerRadius: 6))

                    Spacer(minLength: 4)

                    Text("\(card.count)")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                }

                Text(card.title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 76, alignment: .leading)
            .frame(maxWidth: .infinity)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.white.opacity(0.55) : Color.clear, lineWidth: 1.5)
            }
            .shadow(color: shadowColor, radius: isSelected ? 4 : 0, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(card.title)，\(card.count) 个项目")
    }

    private var cardBackground: LinearGradient {
        LinearGradient(
            colors: [
                card.color.opacity(isSelected ? 0.98 : 0.78),
                card.color.opacity(isSelected ? 0.82 : 0.62)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var iconBackground: Color {
        .white.opacity(isSelected ? 0.24 : 0.18)
    }

    private var shadowColor: Color {
        card.color.opacity(0.28)
    }
}

private struct SidebarSectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 4)
    }
}

private struct SidebarListRow: View {
    let title: String
    let systemImage: String
    let count: Int
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 25, height: 25)
                    .background(color, in: Circle())

                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text("\(count)")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? Color.primary.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)，\(count) 个项目")
    }
}

struct AddGroupPopover: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var isPresented: Bool
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model

        Form {
            TextField("名称", text: $model.newGroupName)
                .focused($focused)
                .onSubmit(addGroup)

            HStack {
                Spacer()

                Button("取消") {
                    model.newGroupName = ""
                    isPresented = false
                }

                Button("添加") {
                    addGroup()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.newGroupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 260)
        .onAppear {
            focused = true
        }
        .onDisappear {
            if !isPresented {
                model.newGroupName = ""
            }
        }
    }

    private func addGroup() {
        model.addGroup()
        isPresented = false
    }
}

private struct RenameGroupSheet: View {
    @Environment(TodoViewModel.self) private var model
    let group: TodoGroup
    let onClose: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model

        Form {
            TextField("名称", text: $model.renameGroupName)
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
                .disabled(model.renameGroupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            model.renameGroupName = group.name
            focused = true
        }
    }

    private func save() {
        model.renameGroup(id: group.id, to: model.renameGroupName)
        onClose()
    }
}
