import SwiftUI

struct ContentView: View {
    @Environment(TodoViewModel.self) private var model
    @State private var isConfirmingEmptyRecentlyDeleted = false
    @State private var searchText = ""

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
                .disabled(!model.accessState.allowsReadWrite)
        } detail: {
            Group {
                if model.accessState.allowsReadWrite {
                    DetailView(searchText: $searchText)
                } else {
                    AccessStateView()
                }
            }
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "搜索")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.accessState.allowsReadWrite {
                    ShareLink(
                        item: model.currentShareText,
                        subject: Text(model.currentTitle),
                        message: Text("来自 AntaTODO")
                    ) {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                    .help("分享当前清单")

                    Button {
                        Task { await model.addTodoOrFocusComposer() }
                    } label: {
                        Label("添加待办", systemImage: "plus")
                    }
                    .help("添加待办")
                    .disabled(!model.accessState.allowsReadWrite)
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
