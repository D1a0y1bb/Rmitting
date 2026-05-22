import Foundation

struct TodoGroup: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String

    static let inbox = TodoGroup(id: "inbox", name: "收件箱")
}

struct TodoItem: Identifiable, Equatable, Hashable {
    var id: String
    var externalID: String?
    var title: String
    var notes: String?
    var isCompleted: Bool
    var priority: Int
    var dueDate: Date?
    var groupID: String
    var sortOrder: Double
    var isArchived: Bool
    var creationDate: Date?
    var lastModifiedDate: Date?
    var reminderListIdentifier: String? = nil
    var reminderListTitle: String? = nil
}

enum SidebarScope: Hashable {
    case all
    case completed
    case archived
    case deleted
    case group(String)
    case reminderList(String)

    var isGroup: Bool {
        if case .group = self {
            return true
        }

        return false
    }

    var acceptsNewTodos: Bool {
        switch self {
        case .group, .reminderList:
            true
        case .all, .completed, .archived, .deleted:
            false
        }
    }
}

struct ReminderSnapshot: Equatable, Sendable {
    var id: String
    var externalID: String?
    var title: String
    var notes: String?
    var isCompleted: Bool
    var priority: Int
    var dueDate: Date?
    var creationDate: Date?
    var lastModifiedDate: Date?
    var reminderListIdentifier: String? = nil
    var reminderListTitle: String? = nil
}

struct ReminderListOption: Identifiable, Equatable, Hashable, Sendable {
    var identifier: String?
    var title: String
    var isDefault: Bool

    var id: String {
        identifier ?? "__anta_default_reminder_list__"
    }

    static let antaDefault = ReminderListOption(
        identifier: nil,
        title: "AntaTODO（默认）",
        isDefault: true
    )

}

struct TodoItemMetadata: Codable, Equatable {
    var groupID: String
    var sortOrder: Double
    var externalID: String?

    init(groupID: String, sortOrder: Double, externalID: String? = nil) {
        self.groupID = groupID
        self.sortOrder = sortOrder
        self.externalID = externalID
    }
}

struct DeletedTodoItem: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var notes: String?
    var groupID: String
    var sortOrder: Double
    var wasCompleted: Bool
    var priority: Int
    var dueDate: Date?
    var deletedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case notes
        case groupID
        case sortOrder
        case wasCompleted
        case priority
        case dueDate
        case deletedAt
    }

    init(
        id: String,
        title: String,
        notes: String? = nil,
        groupID: String,
        sortOrder: Double,
        wasCompleted: Bool,
        priority: Int = 0,
        dueDate: Date? = nil,
        deletedAt: Date
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.groupID = groupID
        self.sortOrder = sortOrder
        self.wasCompleted = wasCompleted
        self.priority = priority
        self.dueDate = dueDate
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        groupID = try container.decode(String.self, forKey: .groupID)
        sortOrder = try container.decode(Double.self, forKey: .sortOrder)
        wasCompleted = try container.decode(Bool.self, forKey: .wasCompleted)
        priority = try container.decodeIfPresent(Int.self, forKey: .priority) ?? 0
        dueDate = try container.decodeIfPresent(Date.self, forKey: .dueDate)
        deletedAt = try container.decode(Date.self, forKey: .deletedAt)
    }
}

struct WindowFrame: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

struct AppPreferences: Codable, Equatable {
    var selectedGroupID: String
    var showCompleted: Bool
    var isPinned: Bool
    var windowFrame: WindowFrame?
    var reminderListIdentifier: String?

    static let defaults = AppPreferences(
        selectedGroupID: TodoGroup.inbox.id,
        showCompleted: false,
        isPinned: true,
        windowFrame: nil
    )

    init(
        selectedGroupID: String,
        showCompleted: Bool,
        isPinned: Bool,
        windowFrame: WindowFrame?,
        reminderListIdentifier: String? = nil
    ) {
        self.selectedGroupID = selectedGroupID
        self.showCompleted = showCompleted
        self.isPinned = isPinned
        self.windowFrame = windowFrame
        self.reminderListIdentifier = reminderListIdentifier
    }
}

struct LocalMetadata: Codable, Equatable {
    var version: Int
    var groups: [TodoGroup]
    var items: [String: TodoItemMetadata]
    var archivedReminderIDs: Set<String>
    var deletedItems: [DeletedTodoItem]
    var preferences: AppPreferences

    static let empty = LocalMetadata(
        version: 1,
        groups: [.inbox],
        items: [:],
        archivedReminderIDs: [],
        deletedItems: [],
        preferences: .defaults
    )

    enum CodingKeys: String, CodingKey {
        case version
        case groups
        case items
        case archivedReminderIDs
        case deletedItems
        case preferences
    }

    init(
        version: Int,
        groups: [TodoGroup],
        items: [String: TodoItemMetadata],
        archivedReminderIDs: Set<String>,
        deletedItems: [DeletedTodoItem],
        preferences: AppPreferences
    ) {
        self.version = version
        self.groups = groups
        self.items = items
        self.archivedReminderIDs = archivedReminderIDs
        self.deletedItems = deletedItems
        self.preferences = preferences
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        groups = try container.decodeIfPresent([TodoGroup].self, forKey: .groups) ?? [.inbox]
        items = try container.decodeIfPresent([String: TodoItemMetadata].self, forKey: .items) ?? [:]
        archivedReminderIDs = try container.decodeIfPresent(Set<String>.self, forKey: .archivedReminderIDs) ?? []
        deletedItems = try container.decodeIfPresent([DeletedTodoItem].self, forKey: .deletedItems) ?? []
        preferences = try container.decodeIfPresent(AppPreferences.self, forKey: .preferences) ?? .defaults
    }

    mutating func repair() {
        if groups.isEmpty {
            groups = [.inbox]
        }

        if !groups.contains(where: { $0.id == TodoGroup.inbox.id }) {
            groups.insert(.inbox, at: 0)
        }

        if let index = groups.firstIndex(where: { $0.id == TodoGroup.inbox.id }),
           groups[index].name == "Inbox" || groups[index].name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            groups[index].name = TodoGroup.inbox.name
        }

        if !groups.contains(where: { $0.id == preferences.selectedGroupID }) {
            preferences.selectedGroupID = TodoGroup.inbox.id
        }
    }
}

enum ReminderAccessState: Equatable, Sendable {
    case unknown
    case requesting
    case granted
    case denied
    case restricted
    case writeOnly
    case failed(String)

    var allowsReadWrite: Bool {
        self == .granted
    }

    var title: String {
        switch self {
        case .unknown:
            "需要提醒事项权限"
        case .requesting:
            "正在请求权限"
        case .granted:
            "已同步 Apple 提醒事项"
        case .denied:
            "提醒事项权限被拒绝"
        case .restricted:
            "提醒事项权限受限"
        case .writeOnly:
            "需要完整提醒事项权限"
        case .failed:
            "提醒事项同步失败"
        }
    }
}
