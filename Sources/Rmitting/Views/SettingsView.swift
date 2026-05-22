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

            Section {
                Toggle(
                    "全天提醒事项：“今天”通知",
                    isOn: Binding(
                        get: { model.allDayNotificationEnabled },
                        set: { model.setAllDayNotificationEnabled($0) }
                    )
                )

                DatePicker(
                    "通知时间",
                    selection: Binding(
                        get: { model.allDayNotificationDate },
                        set: { model.allDayNotificationDate = $0 }
                    ),
                    displayedComponents: [.hourAndMinute]
                )
                .disabled(!model.allDayNotificationEnabled)

                Text("设置有全天提醒事项且未指定时间时，显示通知的时间。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Toggle(
                    "将全天提醒事项显示为逾期",
                    isOn: Binding(
                        get: { model.allDayRemindersBecomeOverdueNextDay },
                        set: { model.setAllDayRemindersBecomeOverdueNextDay($0) }
                    )
                )

                Text("在次日将全天提醒事项显示为逾期。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(
                    "标记数量：包含今天到期",
                    isOn: Binding(
                        get: { model.badgeIncludesTodayDue },
                        set: { model.setBadgeIncludesTodayDue($0) }
                    )
                )

                Text("在标记数量中包含逾期和今天到期项目。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(
                    "手动设定时区",
                    isOn: Binding(
                        get: { model.manualTimeZoneEnabled },
                        set: { model.setManualTimeZoneEnabled($0) }
                    )
                )

                LabeledContent("当前时区", value: TimeZone.autoupdatingCurrent.identifier)
                    .foregroundStyle(model.manualTimeZoneEnabled ? .primary : .secondary)

                Text("启用以设定当前位置以外的时区来显示和创建提醒事项。不会影响现有提醒事项的通知时间。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(
                    "分配提醒事项：静音通知",
                    isOn: Binding(
                        get: { model.assignmentNotificationsMuted },
                        set: { model.setAssignmentNotificationsMuted($0) }
                    )
                )
            }

            Section {
                Toggle(
                    "添加提醒事项：显示建议",
                    isOn: Binding(
                        get: { model.addReminderSuggestionsEnabled },
                        set: { model.setAddReminderSuggestionsEnabled($0) }
                    )
                )
            }

            Section {
                Toggle(
                    "日常采购清单：自动设定额外语言",
                    isOn: Binding(
                        get: { model.shoppingAutoLanguageEnabled },
                        set: { model.setShoppingAutoLanguageEnabled($0) }
                    )
                )

                Picker("语言", selection: shoppingLanguageSelection) {
                    Text("无")
                        .tag("__none__")
                    Text(Locale.autoupdatingCurrent.localizedString(forIdentifier: Locale.autoupdatingCurrent.identifier) ?? Locale.autoupdatingCurrent.identifier)
                        .tag(Locale.autoupdatingCurrent.identifier)
                }
                .disabled(model.shoppingAutoLanguageEnabled)

                Text("可再添加一种可识别的语言来分类日常采购项目。系统可根据键盘、语言与地区设置以及当前位置自动选择语言。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Button("还原类别") {
                    model.resetShoppingCategoryLearning()
                }

                Text("若手动移动了日常采购清单或自动分类列表中的项目，可以为添加的新项目清除已习得的分类方式。与你共享的列表不受影响。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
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

    private var shoppingLanguageSelection: Binding<String> {
        Binding(
            get: { model.shoppingLanguageIdentifier ?? "__none__" },
            set: { value in
                model.setShoppingLanguageIdentifier(value == "__none__" ? nil : value)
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
