import SwiftUI

struct ContentView: View {
    @Environment(TodoViewModel.self) private var model
    @State private var isAddingGroup = false
    @State private var searchText = ""

    var body: some View {
        NavigationSplitView {
            SidebarView(isAddingGroup: $isAddingGroup)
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
