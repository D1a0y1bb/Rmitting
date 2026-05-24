import Foundation

struct TodoGroup: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String

    static let inbox = TodoGroup(id: "inbox", name: "临时汇总")
}

struct TodoItem: Identifiable, Equatable, Hashable {
    var id: String
    var externalID: String?
    var title: String
    var notes: String?
    var isCompleted: Bool
    var priority: Int
    var dueDate: Date?
    var location: String? = nil
    var completionDate: Date? = nil
    var groupID: String
    var sectionID: String?
    var sortOrder: Double
    var isArchived: Bool
    var creationDate: Date?
    var lastModifiedDate: Date?
    var reminderListIdentifier: String? = nil
    var reminderListTitle: String? = nil
}

enum SidebarScope: Hashable {
    case today
    case planned
    case all
    case flagged
    case urgent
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
        case .today, .planned, .all, .flagged, .urgent, .completed, .archived, .deleted:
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
    var location: String? = nil
    var completionDate: Date? = nil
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
        identifier ?? "__rmitting_default_reminder_list__"
    }

    static let rmittingDefault = ReminderListOption(
        identifier: nil,
        title: "系统默认",
        isDefault: true
    )

}

struct TodoSection: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var scopeID: String
    var name: String
    var sortOrder: Double

    static func otherID(for scopeID: String) -> String {
        "\(scopeID)::other"
    }
}

struct TodoItemMetadata: Codable, Equatable {
    var groupID: String
    var sectionID: String?
    var sortOrder: Double
    var externalID: String?

    init(groupID: String, sectionID: String? = nil, sortOrder: Double, externalID: String? = nil) {
        self.groupID = groupID
        self.sectionID = sectionID
        self.sortOrder = sortOrder
        self.externalID = externalID
    }
}

struct DeletedTodoItem: Identifiable, Codable, Equatable {
    var id: String
    var externalID: String?
    var title: String
    var notes: String?
    var groupID: String
    var sectionID: String?
    var sortOrder: Double
    var wasCompleted: Bool
    var priority: Int
    var dueDate: Date?
    var location: String?
    var deletedAt: Date
    var reminderListIdentifier: String?
    var reminderListTitle: String?

    enum CodingKeys: String, CodingKey {
        case id
        case externalID
        case title
        case notes
        case groupID
        case sectionID
        case sortOrder
        case wasCompleted
        case priority
        case dueDate
        case location
        case deletedAt
        case reminderListIdentifier
        case reminderListTitle
    }

    init(
        id: String,
        externalID: String? = nil,
        title: String,
        notes: String? = nil,
        groupID: String,
        sectionID: String? = nil,
        sortOrder: Double,
        wasCompleted: Bool,
        priority: Int = 0,
        dueDate: Date? = nil,
        location: String? = nil,
        deletedAt: Date,
        reminderListIdentifier: String? = nil,
        reminderListTitle: String? = nil
    ) {
        self.id = id
        self.externalID = externalID
        self.title = title
        self.notes = notes
        self.groupID = groupID
        self.sectionID = sectionID
        self.sortOrder = sortOrder
        self.wasCompleted = wasCompleted
        self.priority = priority
        self.dueDate = dueDate
        self.location = location
        self.deletedAt = deletedAt
        self.reminderListIdentifier = reminderListIdentifier
        self.reminderListTitle = reminderListTitle
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        externalID = try container.decodeIfPresent(String.self, forKey: .externalID)
        title = try container.decode(String.self, forKey: .title)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        groupID = try container.decode(String.self, forKey: .groupID)
        sectionID = try container.decodeIfPresent(String.self, forKey: .sectionID)
        sortOrder = try container.decode(Double.self, forKey: .sortOrder)
        wasCompleted = try container.decode(Bool.self, forKey: .wasCompleted)
        priority = try container.decodeIfPresent(Int.self, forKey: .priority) ?? 0
        dueDate = try container.decodeIfPresent(Date.self, forKey: .dueDate)
        location = try container.decodeIfPresent(String.self, forKey: .location)
        deletedAt = try container.decode(Date.self, forKey: .deletedAt)
        reminderListIdentifier = try container.decodeIfPresent(String.self, forKey: .reminderListIdentifier)
        reminderListTitle = try container.decodeIfPresent(String.self, forKey: .reminderListTitle)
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
    var allDayNotificationEnabled: Bool
    var allDayNotificationHour: Int
    var allDayNotificationMinute: Int
    var allDayRemindersBecomeOverdueNextDay: Bool
    var badgeIncludesTodayDue: Bool
    var manualTimeZoneEnabled: Bool
    var assignmentNotificationsMuted: Bool
    var addReminderSuggestionsEnabled: Bool
    var shoppingAutoLanguageEnabled: Bool
    var shoppingLanguageIdentifier: String?
    var shoppingCategoryLearningResetAt: Date?

    static let defaults = AppPreferences(
        selectedGroupID: TodoGroup.inbox.id,
        showCompleted: false,
        isPinned: true,
        windowFrame: nil,
        reminderListIdentifier: nil,
        allDayNotificationEnabled: true,
        allDayNotificationHour: 9,
        allDayNotificationMinute: 0,
        allDayRemindersBecomeOverdueNextDay: true,
        badgeIncludesTodayDue: false,
        manualTimeZoneEnabled: false,
        assignmentNotificationsMuted: false,
        addReminderSuggestionsEnabled: true,
        shoppingAutoLanguageEnabled: true,
        shoppingLanguageIdentifier: nil,
        shoppingCategoryLearningResetAt: nil
    )

    init(
        selectedGroupID: String,
        showCompleted: Bool,
        isPinned: Bool,
        windowFrame: WindowFrame?,
        reminderListIdentifier: String? = nil,
        allDayNotificationEnabled: Bool = true,
        allDayNotificationHour: Int = 9,
        allDayNotificationMinute: Int = 0,
        allDayRemindersBecomeOverdueNextDay: Bool = true,
        badgeIncludesTodayDue: Bool = false,
        manualTimeZoneEnabled: Bool = false,
        assignmentNotificationsMuted: Bool = false,
        addReminderSuggestionsEnabled: Bool = true,
        shoppingAutoLanguageEnabled: Bool = true,
        shoppingLanguageIdentifier: String? = nil,
        shoppingCategoryLearningResetAt: Date? = nil
    ) {
        self.selectedGroupID = selectedGroupID
        self.showCompleted = showCompleted
        self.isPinned = isPinned
        self.windowFrame = windowFrame
        self.reminderListIdentifier = reminderListIdentifier
        self.allDayNotificationEnabled = allDayNotificationEnabled
        self.allDayNotificationHour = allDayNotificationHour
        self.allDayNotificationMinute = allDayNotificationMinute
        self.allDayRemindersBecomeOverdueNextDay = allDayRemindersBecomeOverdueNextDay
        self.badgeIncludesTodayDue = badgeIncludesTodayDue
        self.manualTimeZoneEnabled = manualTimeZoneEnabled
        self.assignmentNotificationsMuted = assignmentNotificationsMuted
        self.addReminderSuggestionsEnabled = addReminderSuggestionsEnabled
        self.shoppingAutoLanguageEnabled = shoppingAutoLanguageEnabled
        self.shoppingLanguageIdentifier = shoppingLanguageIdentifier
        self.shoppingCategoryLearningResetAt = shoppingCategoryLearningResetAt
    }

    enum CodingKeys: String, CodingKey {
        case selectedGroupID
        case showCompleted
        case isPinned
        case windowFrame
        case reminderListIdentifier
        case allDayNotificationEnabled
        case allDayNotificationHour
        case allDayNotificationMinute
        case allDayRemindersBecomeOverdueNextDay
        case badgeIncludesTodayDue
        case manualTimeZoneEnabled
        case assignmentNotificationsMuted
        case addReminderSuggestionsEnabled
        case shoppingAutoLanguageEnabled
        case shoppingLanguageIdentifier
        case shoppingCategoryLearningResetAt
    }

    init(from decoder: Decoder) throws {
        let defaults = Self.defaults
        let container = try decoder.container(keyedBy: CodingKeys.self)

        selectedGroupID = try container.decodeIfPresent(String.self, forKey: .selectedGroupID) ?? defaults.selectedGroupID
        showCompleted = try container.decodeIfPresent(Bool.self, forKey: .showCompleted) ?? defaults.showCompleted
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? defaults.isPinned
        windowFrame = try container.decodeIfPresent(WindowFrame.self, forKey: .windowFrame)
        reminderListIdentifier = try container.decodeIfPresent(String.self, forKey: .reminderListIdentifier)
        allDayNotificationEnabled = try container.decodeIfPresent(Bool.self, forKey: .allDayNotificationEnabled) ?? defaults.allDayNotificationEnabled
        allDayNotificationHour = try container.decodeIfPresent(Int.self, forKey: .allDayNotificationHour) ?? defaults.allDayNotificationHour
        allDayNotificationMinute = try container.decodeIfPresent(Int.self, forKey: .allDayNotificationMinute) ?? defaults.allDayNotificationMinute
        allDayRemindersBecomeOverdueNextDay = try container.decodeIfPresent(Bool.self, forKey: .allDayRemindersBecomeOverdueNextDay) ?? defaults.allDayRemindersBecomeOverdueNextDay
        badgeIncludesTodayDue = try container.decodeIfPresent(Bool.self, forKey: .badgeIncludesTodayDue) ?? defaults.badgeIncludesTodayDue
        manualTimeZoneEnabled = try container.decodeIfPresent(Bool.self, forKey: .manualTimeZoneEnabled) ?? defaults.manualTimeZoneEnabled
        assignmentNotificationsMuted = try container.decodeIfPresent(Bool.self, forKey: .assignmentNotificationsMuted) ?? defaults.assignmentNotificationsMuted
        addReminderSuggestionsEnabled = try container.decodeIfPresent(Bool.self, forKey: .addReminderSuggestionsEnabled) ?? defaults.addReminderSuggestionsEnabled
        shoppingAutoLanguageEnabled = try container.decodeIfPresent(Bool.self, forKey: .shoppingAutoLanguageEnabled) ?? defaults.shoppingAutoLanguageEnabled
        shoppingLanguageIdentifier = try container.decodeIfPresent(String.self, forKey: .shoppingLanguageIdentifier)
        shoppingCategoryLearningResetAt = try container.decodeIfPresent(Date.self, forKey: .shoppingCategoryLearningResetAt)
    }
}

struct LocalMetadata: Codable, Equatable {
    var version: Int
    var groups: [TodoGroup]
    var sections: [TodoSection]
    var items: [String: TodoItemMetadata]
    var archivedReminderIDs: Set<String>
    var deletedItems: [DeletedTodoItem]
    var preferences: AppPreferences

    static let empty = LocalMetadata(
        version: 1,
        groups: [.inbox],
        sections: [],
        items: [:],
        archivedReminderIDs: [],
        deletedItems: [],
        preferences: .defaults
    )

    enum CodingKeys: String, CodingKey {
        case version
        case groups
        case sections
        case items
        case archivedReminderIDs
        case deletedItems
        case preferences
    }

    init(
        version: Int,
        groups: [TodoGroup],
        sections: [TodoSection] = [],
        items: [String: TodoItemMetadata],
        archivedReminderIDs: Set<String>,
        deletedItems: [DeletedTodoItem],
        preferences: AppPreferences
    ) {
        self.version = version
        self.groups = groups
        self.sections = sections
        self.items = items
        self.archivedReminderIDs = archivedReminderIDs
        self.deletedItems = deletedItems
        self.preferences = preferences
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        groups = try container.decodeIfPresent([TodoGroup].self, forKey: .groups) ?? [.inbox]
        sections = try container.decodeIfPresent([TodoSection].self, forKey: .sections) ?? []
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

        if let index = groups.firstIndex(where: { $0.id == TodoGroup.inbox.id }) {
            let inboxName = groups[index].name.trimmingCharacters(in: .whitespacesAndNewlines)
            if ["Inbox", "收件箱", "Rmitting"].contains(inboxName) || inboxName.isEmpty {
                groups[index].name = TodoGroup.inbox.name
            }
        }

        if !groups.contains(where: { $0.id == preferences.selectedGroupID }) {
            preferences.selectedGroupID = TodoGroup.inbox.id
        }

        var seenSectionIDs: Set<String> = []
        sections = sections
            .filter {
                !$0.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    !$0.scopeID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    seenSectionIDs.insert($0.id).inserted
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
