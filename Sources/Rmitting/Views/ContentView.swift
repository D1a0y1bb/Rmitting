import SwiftUI

struct ContentView: View {
    @Environment(TodoViewModel.self) private var model
    @State private var isConfirmingEmptyRecentlyDeleted = false
    @State private var isAddingSection = false

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
                .disabled(!model.accessState.allowsReadWrite)
        } detail: {
            Group {
                if model.accessState.allowsReadWrite {
                    DetailView(searchText: $model.searchText)
                } else {
                    AccessStateView()
                }
            }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "搜索")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.accessState.allowsReadWrite {
                    ShareLink(
                        item: model.currentShareText,
                        subject: Text(model.currentTitle),
                        message: Text("来自 \(AppIdentity.displayName)")
                    ) {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                    .help("分享当前清单")

                    Button {
                        isAddingSection = true
                    } label: {
                        Label("新建分区", systemImage: "text.badge.plus")
                    }
                    .help("新建分区")
                    .disabled(!model.canAddSectionInCurrentScope)
                    .popover(isPresented: $isAddingSection) {
                        AddSectionPopover(isPresented: $isAddingSection)
                    }

                    Button {
                        Task { await model.addTodoOrFocusComposer() }
                    } label: {
                        Label("添加待办", systemImage: "plus")
                    }
                    .help("添加待办")
                    .disabled(!model.canStartTodoCreationInCurrentContext)
                }

                Button {
                    Task { await model.refresh() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .help("刷新")
                .disabled(!model.accessState.allowsReadWrite || model.isLoading)

                if model.accessState.allowsReadWrite {
                    if case .deleted = model.selectedScope {
                        Button {
                            isConfirmingEmptyRecentlyDeleted = true
                        } label: {
                            Label("清空最近删除", systemImage: "trash")
                        }
                        .help("清空最近删除")
                        .disabled(model.deletedItems.isEmpty)
                    } else {
                        Toggle(
                            isOn: Binding(
                                get: { model.showCompleted },
                                set: { model.setShowCompleted($0) }
                            )
                        ) {
                            Label("显示已完成", systemImage: model.showCompleted ? "checkmark.square.fill" : "checkmark.square")
                        }
                        .toggleStyle(.button)
                        .help(model.showCompleted ? "隐藏已完成" : "显示已完成")

                        Button {
                            model.archiveCompletedInSelectedGroup()
                        } label: {
                            Label("归档完成项", systemImage: "archivebox")
                        }
                        .help("归档完成项")
                        .disabled(!model.canArchiveCompletedInCurrentScope)

                        if model.canRestoreArchivedInCurrentScope {
                            Button {
                                model.restoreAllArchived()
                            } label: {
                                Label("恢复全部", systemImage: "arrow.uturn.backward")
                            }
                            .help("恢复全部")
                        }
                    }
                }

                Toggle(
                    isOn: Binding(
                        get: { model.isPinned },
                        set: { model.setPinned($0) }
                    )
                ) {
                    Label("置顶", systemImage: model.isPinned ? "pin.fill" : "pin")
                }
                .toggleStyle(.button)
                .help("置顶")
            }
        }
        .navigationTitle(AppIdentity.displayName)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .background(ToolbarCustomizationDisabler().frame(width: 0, height: 0))
        .safeAreaInset(edge: .top) {
            if let errorMessage = model.errorMessage {
                ErrorBanner(message: errorMessage) {
                    model.errorMessage = nil
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 4)
            }
        }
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
            Text("这些项目会从最近删除中移除，之后不能在 \(AppIdentity.displayName) 中恢复。")
        }
        .background {
            WindowHost(
                isPinned: model.isPinned,
                savedFrame: model.savedWindowFrame,
                onFrameChange: { frame in
                    model.updateWindowFrame(frame)
                }
            )
        }
    }
}

private struct ErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)

            Text(message)
                .font(.callout)
                .lineLimit(3)
                .textSelection(.enabled)

            Spacer(minLength: 12)

            Button(action: onDismiss) {
                Label("关闭错误提示", systemImage: "xmark")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("关闭错误提示")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(.quaternary)
        }
    }
}

private struct AddSectionPopover: View {
    @Environment(TodoViewModel.self) private var model
    @Binding var isPresented: Bool
    @State private var name = "新分区"
    @FocusState private var focused: Bool

    var body: some View {
        Form {
            TextField("名称", text: $name)
                .focused($focused)
                .onSubmit(addSection)

            HStack {
                Spacer()

                Button("取消") {
                    isPresented = false
                }

                Button("添加") {
                    addSection()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 260)
        .onAppear {
            name = "新分区"
            focused = true
        }
    }

    private func addSection() {
        model.addSection(named: name)
        isPresented = false
    }
}
