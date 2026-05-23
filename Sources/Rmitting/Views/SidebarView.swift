import SwiftUI

struct SidebarView: View {
    @Environment(TodoViewModel.self) private var model
    @State private var isAddingGroup = false
    @State private var renamingGroup: TodoGroup?
    @State private var groupPendingDeletion: TodoGroup?

    var body: some View {
        List(selection: selectedGroupBinding) {
            Section("概览") {
                LabelCountRow(title: "全部", systemImage: "tray.full", count: model.activeCount)
                    .tag(SidebarScope.all)
                LabelCountRow(title: "完成", systemImage: "checkmark.circle", count: model.allCompletedCount)
                    .tag(SidebarScope.completed)
                LabelCountRow(title: "归档", systemImage: "archivebox", count: model.archivedCount)
                    .tag(SidebarScope.archived)
                LabelCountRow(title: "最近删除", systemImage: "trash", count: model.recentlyDeletedCount)
                    .tag(SidebarScope.deleted)
            }

            if model.accessState.allowsReadWrite {
                Section("Apple 提醒事项") {
                    ForEach(model.reminderLists.filter { $0.identifier != nil }) { list in
                        if let identifier = list.identifier {
                            LabelCountRow(
                                title: list.title,
                                systemImage: list.isDefault ? "list.bullet.clipboard" : "list.bullet",
                                count: model.totalCount(inReminderList: identifier)
                            )
                            .tag(SidebarScope.reminderList(identifier))
                        }
                    }
                }
            }

            Section("我的清单") {
                ForEach(model.groups) { group in
                    LabelCountRow(
                        title: group.name,
                        systemImage: "list.bullet",
                        count: model.totalCount(in: group.id)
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
            }
        }
        .listStyle(.sidebar)
        .navigationTitle(AppIdentity.displayName)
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

    private var selectedGroupBinding: Binding<SidebarScope?> {
        Binding(
            get: { model.selectedScope },
            set: { newValue in
                if let newValue {
                    model.setSelectedScope(newValue)
                }
            }
        )
    }
}

private struct LabelCountRow: View {
    let title: String
    let systemImage: String
    let count: Int

    var body: some View {
        HStack {
            Label(title, systemImage: systemImage)

            Spacer()

            Text("\(count)")
                .foregroundStyle(.secondary)
        }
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
