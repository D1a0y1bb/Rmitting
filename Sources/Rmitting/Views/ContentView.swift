import SwiftUI

private let sidebarVisibilityAnimation = Animation.smooth(duration: 0.28, extraBounce: 0)

struct ContentView: View {
    @Environment(TodoViewModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isConfirmingEmptyRecentlyDeleted = false
    @State private var isAddingSection = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var autoCollapsedSidebar = false
    @State private var applyingSidebarPolicy = false
    @State private var manuallyExpandedSidebarInCompactWidth = false
    @State private var windowWidth: CGFloat = 0

    private let layoutPolicy = MainWindowLayoutPolicy()

    var body: some View {
        @Bindable var model = model

        NavigationSplitView(columnVisibility: $columnVisibility) {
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
            .toolbar {
                mainToolbarItems
            }
            .searchable(text: $model.searchText, placement: .toolbar, prompt: "搜索")
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle(AppIdentity.displayName)
        .toolbar(removing: .title)
        .background(Color(nsColor: .textBackgroundColor).ignoresSafeArea())
        .background(WindowWidthObserver { width, isLiveResize in
            updateWindowWidth(width, isLiveResize: isLiveResize)
        })
        .background(ToolbarCustomizationDisabler().frame(width: 0, height: 0))
        .onAppear {
            applySidebarPolicy(windowWidth: windowWidth)
        }
        .onChange(of: columnVisibility) { _, visibility in
            handleSidebarVisibilityChange(visibility)
        }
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

    @ToolbarContentBuilder
    private var mainToolbarItems: some ToolbarContent {
        ToolbarSpacer(.flexible)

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

                if case .deleted = model.selectedScope {
                    Button {
                        isConfirmingEmptyRecentlyDeleted = true
                    } label: {
                        Label("清空最近删除", systemImage: "trash")
                    }
                    .help("清空最近删除")
                    .disabled(model.deletedItems.isEmpty)
                } else if model.canRestoreArchivedInCurrentScope {
                    Button {
                        model.restoreAllArchived()
                    } label: {
                        Label("恢复全部", systemImage: "arrow.uturn.backward")
                    }
                    .help("恢复全部")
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

    private var sidebarCollapsed: Bool {
        columnVisibility == .detailOnly
    }

    private func applySidebarPolicy(windowWidth: CGFloat) {
        switch layoutPolicy.sidebarAction(
            windowWidth: windowWidth,
            sidebarCollapsed: sidebarCollapsed,
            autoCollapsedSidebar: autoCollapsedSidebar,
            manuallyExpandedSidebarInCompactWidth: manuallyExpandedSidebarInCompactWidth
        ) {
        case .keep:
            break
        case .collapse:
            applySidebarVisibilityPolicy {
                autoCollapsedSidebar = true
                applyingSidebarPolicy = true
                manuallyExpandedSidebarInCompactWidth = false
                columnVisibility = .detailOnly
            }
        case .restore:
            applySidebarVisibilityPolicy {
                autoCollapsedSidebar = false
                applyingSidebarPolicy = true
                manuallyExpandedSidebarInCompactWidth = false
                columnVisibility = .all
            }
        }
    }

    private func applySidebarVisibilityPolicy(_ update: () -> Void) {
        if reduceMotion {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                update()
            }
        } else {
            withAnimation(sidebarVisibilityAnimation) {
                update()
            }
        }
    }

    private func applySidebarVisibilityWithoutAnimation(_ update: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            update()
        }
    }

    private func updateWindowWidth(_ width: CGFloat, isLiveResize _: Bool) {
        guard width > 0 else {
            return
        }

        if abs(width - windowWidth) >= 1 {
            windowWidth = width
        }

        if width >= layoutPolicy.restoreWidth {
            manuallyExpandedSidebarInCompactWidth = false
        }

        applySidebarPolicy(windowWidth: width)
    }

    private func handleSidebarVisibilityChange(_ visibility: NavigationSplitViewVisibility) {
        if applyingSidebarPolicy {
            applyingSidebarPolicy = false
            return
        }

        switch visibility {
        case .detailOnly:
            autoCollapsedSidebar = false
            manuallyExpandedSidebarInCompactWidth = false
        case .all, .doubleColumn:
            applySidebarVisibilityWithoutAnimation {
                autoCollapsedSidebar = false
                manuallyExpandedSidebarInCompactWidth = windowWidth < layoutPolicy.restoreWidth
            }
        default:
            break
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
