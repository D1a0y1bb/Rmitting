import SwiftUI

enum ScopeAppearance {
    static func tint(for scope: SidebarScope, title: String? = nil) -> Color {
        switch scope {
        case .today:
            .blue
        case .planned:
            .red
        case .all:
            .secondary
        case .flagged:
            .orange
        case .urgent:
            .pink
        case .completed:
            .secondary
        case .archived:
            .teal
        case .deleted:
            .secondary
        case let .group(id):
            listTint(identifier: id, title: title)
        case let .reminderList(id):
            listTint(identifier: id, title: title)
        }
    }

    static func listTint(identifier: String, title: String?) -> Color {
        let key = "\(identifier)|\(title ?? "")"
        let index = stableIndex(for: key, count: customListTints.count)
        return customListTints[index]
    }

    private static let customListTints: [Color] = [
        .blue,
        .indigo,
        .purple,
        .cyan,
        .mint,
        .green
    ]

    private static func stableIndex(for value: String, count: Int) -> Int {
        guard count > 0 else { return 0 }

        let hash = value.unicodeScalars.reduce(UInt32(2_166_136_261)) { partial, scalar in
            (partial ^ scalar.value) &* 16_777_619
        }

        return Int(hash % UInt32(count))
    }
}
