import SwiftUI

struct AccessStateView: View {
    @Environment(TodoViewModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label(accessTitle, systemImage: "checklist.checked")
        } description: {
            Text(accessDetail)
        } actions: {
            if shouldOfferRequestButton {
                Button(requestButtonTitle) {
                    Task { await model.requestAccessAndRefresh() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.accessState == .requesting)
            }

            if shouldOfferRefreshButton {
                Button("重新检测权限") {
                    Task { await model.refreshAccessState() }
                }
                .disabled(model.accessState == .requesting)
            }

            if shouldOfferSystemSettings {
                Button("打开系统设置") {
                    SystemSettings.openRemindersPrivacy()
                }
            }
        }
        .frame(maxWidth: 520)
    }

    private var accessTitle: String {
        switch model.accessState {
        case .unknown:
            "允许访问 Apple 提醒事项"
        default:
            model.accessState.title
        }
    }

    private var accessDetail: String {
        if case let .failed(message) = model.accessState {
            return message
        }

        switch model.accessState {
        case .unknown:
            return "授权后会读取所有现有提醒事项列表。\(AppIdentity.displayName) 新建的项目默认写入 \(AppIdentity.defaultReminderListName) 列表。"
        case .requesting:
            return "请在系统弹窗中允许完整访问。"
        case .denied:
            return "macOS 已拒绝访问，需要在系统设置里重新允许。"
        case .restricted:
            return "当前系统策略限制了提醒事项访问。"
        case .writeOnly:
            return "当前只有写入权限，读取已有提醒事项需要完整访问。"
        case .granted:
            return "已允许访问。"
        case .failed:
            return "提醒事项同步失败。"
        }
    }

    private var shouldOfferRequestButton: Bool {
        switch model.accessState {
        case .unknown, .requesting, .writeOnly, .failed:
            true
        case .granted, .denied, .restricted:
            false
        }
    }

    private var requestButtonTitle: String {
        model.accessState == .requesting ? "正在请求" : "允许访问"
    }

    private var shouldOfferRefreshButton: Bool {
        switch model.accessState {
        case .denied, .restricted, .writeOnly, .failed:
            true
        case .unknown, .requesting, .granted:
            false
        }
    }

    private var shouldOfferSystemSettings: Bool {
        switch model.accessState {
        case .denied, .restricted, .writeOnly:
            true
        default:
            false
        }
    }
}
