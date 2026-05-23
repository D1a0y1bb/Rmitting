import AppKit
import SwiftUI

@main
struct RmittingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = TodoViewModel(
        reminderStore: ReminderStore(),
        metadataStore: LocalMetadataStore()
    )

    var body: some Scene {
        WindowGroup(AppIdentity.displayName, id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 720, idealWidth: 980, minHeight: 520, idealHeight: 640)
                .task {
                    await model.start()
                }
        }
        .defaultLaunchBehavior(.presented)
        .defaultSize(width: 980, height: 640)
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("关于 \(AppIdentity.displayName)") {
                    AboutPanel.show()
                }
            }

            CommandGroup(replacing: .newItem) {
                Button("新增待办") {
                    Task { await model.addTodoOrFocusComposer() }
                }
                .keyboardShortcut("n", modifiers: [.command])
                .disabled(!model.canStartTodoCreationInCurrentContext)
            }

            CommandMenu("待办") {
                Button("刷新") {
                    Task { await model.refresh() }
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(!model.accessState.allowsReadWrite || model.isLoading)

                Divider()

                Button(model.isPinned ? "取消置顶" : "置顶窗口") {
                    model.setPinned(!model.isPinned)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button(model.showCompleted ? "隐藏已完成" : "显示已完成") {
                    model.setShowCompleted(!model.showCompleted)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(!model.accessState.allowsReadWrite)

                Divider()

                Button("归档完成项") {
                    model.archiveCompletedInSelectedGroup()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(!model.accessState.allowsReadWrite || !model.canArchiveCompletedInCurrentScope)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let mainWindow = sender.windows.first(where: { $0.identifier?.rawValue == AppIdentity.windowIdentifier }) {
            mainWindow.makeKeyAndOrderFront(nil)
            sender.activate(ignoringOtherApps: true)
            return false
        }

        return true
    }
}
