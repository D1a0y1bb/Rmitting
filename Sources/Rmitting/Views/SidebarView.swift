import SwiftUI

struct SidebarView: View {
    @Environment(TodoViewModel.self) private var model
    @State private var isAddingGroup = false
    @State private var renamingGroup: TodoGroup?
    @State private var groupPendingDeletion: TodoGroup?

    var body: some View {
        List(selection: selectedScope) {
            Section("概览") {
                ForEach(summaryRows) { row in
                    SidebarNativeRow(
                        title: row.title,
                        systemImage: row.systemImage,
                        count: row.count,
                        tint: row.tint
                    )
                    .tag(row.scope)
                }
            }

            Section("我的列表") {
                if model.accessState.allowsReadWrite {
                    ForEach(model.reminderLists.filter { $0.identifier != nil }) { list in
                        if let identifier = list.identifier {
                            SidebarNativeRow(
                                title: list.title,
                                systemImage: list.isDefault ? "list.bullet.clipboard" : "list.bullet",
                                count: model.totalCount(inReminderList: identifier),
                                tint: ScopeAppearance.tint(for: .reminderList(identifier), title: list.title)
                            )
                            .tag(SidebarScope.reminderList(identifier))
                        }
                    }
                }

                ForEach(model.groups) { group in
                    SidebarNativeRow(
                        title: group.name,
                        systemImage: "list.bullet",
                        count: model.totalCount(in: group.id),
                        tint: ScopeAppearance.tint(for: .group(group.id), title: group.name)
                    )
                    .tag(SidebarScope.group(group.id))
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

                SidebarNativeRow(
                    title: "最近删除",
                    systemImage: "trash",
                    count: model.recentlyDeletedCount,
                    tint: ScopeAppearance.tint(for: .deleted)
                )
                .tag(SidebarScope.deleted)
            }
        }
        .listStyle(.sidebar)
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

    private var selectedScope: Binding<SidebarScope?> {
        Binding(
            get: { Optional(model.selectedScope) },
            set: { scope in
                if let scope {
                    model.setSelectedScope(scope)
                }
            }
        )
    }

    private var summaryRows: [SidebarSummaryRow] {
        [
            SidebarSummaryRow(title: "今天", systemImage: "calendar", count: model.todayCount, tint: ScopeAppearance.tint(for: .today), scope: .today),
            SidebarSummaryRow(title: "计划", systemImage: "calendar.badge.clock", count: model.plannedCount, tint: ScopeAppearance.tint(for: .planned), scope: .planned),
            SidebarSummaryRow(title: "全部", systemImage: "tray.full", count: model.activeCount, tint: ScopeAppearance.tint(for: .all), scope: .all),
            SidebarSummaryRow(title: "旗标", systemImage: "flag.fill", count: model.flaggedCount, tint: ScopeAppearance.tint(for: .flagged), scope: .flagged),
            SidebarSummaryRow(title: "紧急", systemImage: "alarm.fill", count: model.urgentCount, tint: ScopeAppearance.tint(for: .urgent), scope: .urgent),
            SidebarSummaryRow(title: "完成", systemImage: "checkmark.circle", count: model.allCompletedCount, tint: ScopeAppearance.tint(for: .completed), scope: .completed),
            SidebarSummaryRow(title: "归档", systemImage: "archivebox", count: model.archivedCount, tint: ScopeAppearance.tint(for: .archived), scope: .archived)
        ]
    }
}

private struct SidebarSummaryRow: Identifiable {
    let title: String
    let systemImage: String
    let count: Int
    let tint: Color
    let scope: SidebarScope

    var id: SidebarScope { scope }
}

private struct SidebarNativeRow: View {
    let title: String
    let systemImage: String
    let count: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
                .frame(width: 18, alignment: .center)

            Text(title)
                .font(.callout.weight(.medium))
                .lineLimit(1)

            Spacer(minLength: 8)

            Text("\(count)")
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 1)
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
