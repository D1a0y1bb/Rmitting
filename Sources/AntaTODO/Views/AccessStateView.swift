import SwiftUI

struct AccessStateView: View {
    @Environment(TodoViewModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label(model.accessState.title, systemImage: "checklist.checked")
        } description: {
            Text(accessDetail)
        } actions: {
            Button("授权提醒事项") {
                Task { await model.requestAccessAndRefresh() }
            }
            .disabled(model.accessState == .requesting)

            if shouldOfferSystemSettings {
                Button("打开系统设置") {
                    SystemSettings.openRemindersPrivacy()
                }
            }
        }
    }

    private var accessDetail: String {
        if case let .failed(message) = model.accessState {
            return message
        }

        return "用于同步待办、备注、优先级和截止时间"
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
