import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(TodoViewModel.self) private var model

    var body: some View {
        Form {
            Section {
                Picker("默认列表", selection: defaultReminderListSelection) {
                    ForEach(model.reminderLists) { list in
                        Text(list.title)
                            .tag(list.id)
                    }
                }
                .disabled(!model.accessState.allowsReadWrite)

                Text("在特定列表之外创建的提醒事项将放置到此列表中。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("权限") {
                LabeledContent("提醒事项", value: model.accessState.title)

                HStack {
                    Button("重新检测权限") {
                        Task { await model.refreshAccessState() }
                    }

                    Button("打开系统设置") {
                        SystemSettings.openRemindersPrivacy()
                    }
                }
            }

            Section("Rmitting") {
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

                Button("归档当前视图已完成项") {
                    model.archiveCompletedInSelectedGroup()
                }
                .disabled(!model.accessState.allowsReadWrite || !model.canArchiveCompletedInCurrentScope)

                Button("重置窗口位置") {
                    resetMainWindowPosition()
                }
            }

            Section("数据") {
                LabeledContent("位置") {
                    Text(AppIdentity.metadataFileURL.path)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }

                Button("在 Finder 中显示") {
                    SystemSettings.showMetadataFile()
                }

                Button("复制路径") {
                    SystemSettings.copyMetadataPathToPasteboard()
                }
            }

            Section("关于") {
                Button("关于 \(AppIdentity.displayName)") {
                    AboutPanel.show()
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 640, height: 760)
        .scenePadding()
    }

    private var defaultReminderListSelection: Binding<String> {
        Binding(
            get: { model.reminderListIdentifier ?? ReminderListOption.rmittingDefault.id },
            set: { id in
                let identifier = id == ReminderListOption.rmittingDefault.id ? nil : id
                model.setDefaultReminderList(identifier: identifier)
            }
        )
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
