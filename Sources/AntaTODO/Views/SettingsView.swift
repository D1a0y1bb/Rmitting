import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(TodoViewModel.self) private var model

    var body: some View {
        Form {
            Section("通用") {
                Toggle(
                    "窗口置顶",
                    isOn: Binding(
                        get: { model.isPinned },
                        set: { model.setPinned($0) }
                    )
                )

                Toggle(
                    "显示已完成",
                    isOn: Binding(
                        get: { model.showCompleted },
                        set: { model.setShowCompleted($0) }
                    )
                )
            }

            Section("数据") {
                LabeledContent("数据位置") {
                    Text(metadataPath)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }

                Button("在 Finder 中显示") {
                    SystemSettings.showMetadataFile()
                }
            }

            Section("提醒事项") {
                LabeledContent("权限状态", value: model.accessState.title)

                if model.accessState.allowsReadWrite {
                    LabeledContent("读取范围", value: model.reminderListsSummary)
                    LabeledContent("新建写入", value: model.selectedReminderListTitle)

                    Text("读取所有 Apple 提醒事项列表；\(AppIdentity.displayName) 内部分组、排序和归档状态只保存在本机。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("刷新列表") {
                        model.loadReminderLists()
                    }
                }

                if !model.accessState.allowsReadWrite {
                    Button("请求权限") {
                        Task { await model.requestAccessAndRefresh() }
                    }
                    .disabled(model.accessState == .requesting)

                    Button("打开系统设置") {
                        SystemSettings.openRemindersPrivacy()
                    }
                }
            }

            Section("窗口") {
                Button("重置窗口位置") {
                    resetMainWindowPosition()
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 420)
        .scenePadding()
    }

    private var metadataPath: String {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(AppIdentity.metadataDirectoryName, isDirectory: true)
            .appendingPathComponent("metadata.json")
            .path
    }

    private func resetMainWindowPosition() {
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue == AppIdentity.windowIdentifier }) else {
            return
        }

        window.setFrame(NSRect(x: 0, y: 0, width: 980, height: 640), display: false)
        window.center()
        window.makeKeyAndOrderFront(nil)

        let frame = window.frame
        model.updateWindowFrame(
            WindowFrame(
                x: frame.origin.x,
                y: frame.origin.y,
                width: frame.size.width,
                height: frame.size.height
            )
        )
    }
}
