import EventKit
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class TodoViewModel {
    private let reminderStore: any ReminderStoring
    private let metadataStore: LocalMetadataStore
    private var itemMetadata: [String: TodoItemMetadata]
    private var archivedReminderIDs: Set<String>
    private var didStart = false
    private var metadataPersistenceBlocked = false
    private var reminderIDsMissingFromLastMerge: Set<String> = []
    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private var needsRefresh = false
    @ObservationIgnored private var eventStoreObserver: NSObjectProtocol?

    var accessState: ReminderAccessState = .unknown
    var groups: [TodoGroup]
    var sections: [TodoSection]
    var selectedGroupID: String
    var selectedScope: SidebarScope
    var showCompleted: Bool
    var isPinned: Bool
    var savedWindowFrame: WindowFrame?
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
    var reminderLists: [ReminderListOption] = [.rmittingDefault]
    var items: [TodoItem] = []
    var deletedItems: [DeletedTodoItem]
    var searchText = ""
    var newTitle = ""
    var newGroupName = ""
    var renameGroupName = ""
    var newTodoFocusSectionID: String?
    var newTodoFocusToken = UUID()
    var isLoading = false
    var errorMessage: String?

    init(reminderStore: any ReminderStoring, metadataStore: LocalMetadataStore) {
        self.reminderStore = reminderStore
        self.metadataStore = metadataStore

        let metadata: LocalMetadata
        let metadataLoadError: Error?
        do {
            metadata = try metadataStore.load()
            metadataLoadError = nil
        } catch {
            metadata = .empty
            metadataLoadError = error
            metadataPersistenceBlocked = true
        }

        self.groups = metadata.groups
        self.sections = metadata.sections
        self.selectedGroupID = metadata.preferences.selectedGroupID
        self.selectedScope = .group(metadata.preferences.selectedGroupID)
        self.showCompleted = metadata.preferences.showCompleted
        self.isPinned = metadata.preferences.isPinned
        self.savedWindowFrame = metadata.preferences.windowFrame
        self.allDayNotificationEnabled = metadata.preferences.allDayNotificationEnabled
        self.allDayNotificationHour = metadata.preferences.allDayNotificationHour
        self.allDayNotificationMinute = metadata.preferences.allDayNotificationMinute
        self.allDayRemindersBecomeOverdueNextDay = metadata.preferences.allDayRemindersBecomeOverdueNextDay
        self.badgeIncludesTodayDue = metadata.preferences.badgeIncludesTodayDue
        self.manualTimeZoneEnabled = metadata.preferences.manualTimeZoneEnabled
        self.assignmentNotificationsMuted = metadata.preferences.assignmentNotificationsMuted
        self.addReminderSuggestionsEnabled = metadata.preferences.addReminderSuggestionsEnabled
        self.shoppingAutoLanguageEnabled = metadata.preferences.shoppingAutoLanguageEnabled
        self.shoppingLanguageIdentifier = metadata.preferences.shoppingLanguageIdentifier
        self.shoppingCategoryLearningResetAt = metadata.preferences.shoppingCategoryLearningResetAt
        self.itemMetadata = metadata.items
        self.archivedReminderIDs = metadata.archivedReminderIDs
        self.deletedItems = metadata.deletedItems
        self.reminderListIdentifier = metadata.preferences.reminderListIdentifier
        self.reminderStore.setCalendarIdentifier(metadata.preferences.reminderListIdentifier)
        self.errorMessage = metadataLoadError?.localizedDescription
    }

    var visibleItems: [TodoItem] {
        items(for: selectedScope)
    }

    var activeCount: Int {
        items.filter { !$0.isCompleted && !$0.isArchived }.count
    }

    var todayCount: Int {
        items.filter { isTodayItem($0) && !$0.isCompleted }.count
    }

    var plannedCount: Int {
        items.filter { isPlannedItem($0) && !$0.isCompleted }.count
    }

    var flaggedCount: Int {
        items.filter { isFlaggedItem($0) && !$0.isCompleted }.count
    }

    var urgentCount: Int {
        items.filter { isUrgentItem($0) }.count
    }

    var completedCount: Int {
        items.filter { $0.isCompleted && !$0.isArchived && $0.groupID == selectedGroupID }.count
    }

    var allCompletedCount: Int {
        items.filter { $0.isCompleted && !$0.isArchived }.count
    }

    var selectedGroupActiveCount: Int {
        items.filter { !$0.isCompleted && !$0.isArchived && $0.groupID == selectedGroupID }.count
    }

    var archivedCount: Int {
        items.filter { $0.isArchived }.count
    }

    var recentlyDeletedCount: Int {
        deletedItems.count
    }

    func activeCount(in groupID: String) -> Int {
        items.filter { !$0.isCompleted && !$0.isArchived && $0.groupID == groupID }.count
    }

    func totalCount(in groupID: String) -> Int {
        items.filter { !$0.isArchived && $0.groupID == groupID }.count
    }

    func activeCount(inReminderList identifier: String) -> Int {
        items.filter {
            !$0.isCompleted && !$0.isArchived && $0.reminderListIdentifier == identifier
        }.count
    }

    func totalCount(inReminderList identifier: String) -> Int {
        items.filter {
            !$0.isArchived && $0.reminderListIdentifier == identifier
        }.count
    }

    var selectedGroupName: String {
        groups.first(where: { $0.id == selectedGroupID })?.name ?? TodoGroup.inbox.name
    }

    var currentTitle: String {
        switch selectedScope {
        case .today:
            "今天"
        case .planned:
            "计划"
        case .all:
            "全部"
        case .flagged:
            "旗标"
        case .urgent:
            "紧急"
        case .completed:
            "完成"
        case .archived:
            "归档"
        case .deleted:
            "最近删除"
        case .group:
            selectedGroupName
        case let .reminderList(id):
            reminderLists.first(where: { $0.identifier == id })?.title ?? "提醒事项"
        }
    }

    var sidebarReminderLists: [ReminderListOption] {
        []
    }

    var currentShareText: String {
        let rows: [String]

        switch selectedScope {
        case .deleted:
            rows = deletedItems.map { item in
                "- [\(item.wasCompleted ? "x" : " ")] \(item.title)"
            }
        default:
            rows = visibleItems.map { item in
                "- [\(item.isCompleted ? "x" : " ")] \(item.title)"
            }
        }

        let body = rows.isEmpty ? ["没有项目"] : rows
        return ([currentTitle, ""] + body).joined(separator: "\n")
    }

    var currentCompletedCount: Int {
        switch selectedScope {
        case .today:
            items.filter { isTodayItem($0) && $0.isCompleted }.count
        case .planned:
            items.filter { isPlannedItem($0) && $0.isCompleted }.count
        case .all:
            allCompletedCount
        case .flagged:
            items.filter { isFlaggedItem($0) && $0.isCompleted }.count
        case .urgent:
            items.filter { isUrgentItem($0) && $0.isCompleted }.count
        case .completed:
            allCompletedCount
        case .archived:
            items.filter { $0.isCompleted && $0.isArchived }.count
        case .deleted:
            deletedItems.filter { $0.wasCompleted }.count
        case let .group(id):
            items.filter { $0.isCompleted && !$0.isArchived && $0.groupID == id }.count
        case let .reminderList(id):
            items.filter { $0.isCompleted && !$0.isArchived && $0.reminderListIdentifier == id }.count
        }
    }

    var canAddTodoInCurrentScope: Bool {
        selectedScope.acceptsNewTodos
    }

    var isSearchActive: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canStartTodoCreationInCurrentContext: Bool {
        accessState.allowsReadWrite && canAddTodoInCurrentScope && !isSearchActive
    }

    var canAddSectionInCurrentScope: Bool {
        currentSectionScopeID != nil
    }

    var currentSectionScopeID: String? {
        sectionScopeID(for: selectedScope)
    }

    var currentSections: [TodoSection] {
        guard let scopeID = currentSectionScopeID else { return [] }
        return sections(in: scopeID)
    }

    var shouldShowSectionsInCurrentScope: Bool {
        currentSectionScopeID != nil && !currentSections.isEmpty
    }

    var canArchiveCompletedInCurrentScope: Bool {
        items.contains { item in
            switch selectedScope {
            case .today:
                isTodayItem(item) && item.isCompleted
            case .planned:
                isPlannedItem(item) && item.isCompleted
            case .all, .completed:
                item.isCompleted && !item.isArchived
            case .flagged:
                isFlaggedItem(item) && item.isCompleted
            case .urgent:
                isUrgentItem(item) && item.isCompleted
            case .archived:
                false
            case .deleted:
                false
            case let .group(id):
                item.groupID == id && item.isCompleted && !item.isArchived
            case let .reminderList(id):
                item.reminderListIdentifier == id && item.isCompleted && !item.isArchived
            }
        }
    }

    var canRestoreArchivedInCurrentScope: Bool {
        if case .archived = selectedScope {
            return archivedCount > 0
        }

        return false
    }

    var selectedReminderListTitle: String {
        reminderLists.first(where: { $0.isDefault })?.title ?? AppIdentity.defaultReminderListName
    }

    var reminderListsSummary: String {
        "\(reminderLists.compactMap(\.identifier).count) 个系统列表"
    }

    var allDayNotificationDate: Date {
        get {
            var components = DateComponents()
            components.calendar = Calendar.autoupdatingCurrent
            components.timeZone = .autoupdatingCurrent
            components.year = 2001
            components.month = 1
            components.day = 1
            components.hour = allDayNotificationHour
            components.minute = allDayNotificationMinute
            return components.date ?? Date(timeIntervalSinceReferenceDate: 0)
        }
        set {
            let components = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: newValue)
            setAllDayNotificationTime(
                hour: components.hour ?? allDayNotificationHour,
                minute: components.minute ?? allDayNotificationMinute
            )
        }
    }

    func start() async {
        guard !didStart else { return }
        didStart = true
        observeEventStoreChanges()

        accessState = reminderStore.currentAuthorizationState()
        if accessState.allowsReadWrite {
            loadReminderLists()
            await refresh()
        }
    }

    func requestAccessAndRefresh() async {
        errorMessage = nil
        accessState = .requesting
        let state = await reminderStore.requestAccess()
        accessState = state

        if state.allowsReadWrite {
            loadReminderLists()
            await refresh()
        }
    }

    func refreshAccessState() async {
        errorMessage = nil
        let previousState = accessState
        let state = reminderStore.currentAuthorizationState()
        accessState = state

        if state.allowsReadWrite {
            loadReminderLists()
            await refresh()
        } else if previousState.allowsReadWrite {
            items = []
        }
    }

    func refresh() async {
        guard accessState.allowsReadWrite else { return }

        if isRefreshing {
            needsRefresh = true
            return
        }

        isRefreshing = true
        isLoading = true
        errorMessage = nil
        defer {
            isLoading = false
            isRefreshing = false
        }

        repeat {
            needsRefresh = false

            do {
                let snapshots = try await reminderStore.fetchReminders()
                guard accessState.allowsReadWrite else {
                    items = []
                    return
                }

                let activeSnapshots = removePendingDeletedReminders(from: snapshots)
                merge(activeSnapshots)
                persistMetadata()
            } catch {
                errorMessage = error.localizedDescription
            }
        } while needsRefresh && accessState.allowsReadWrite
    }

    func addTodo() async {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if await addTodo(title: title, sectionID: nil) {
            newTitle = ""
        }
    }

    @discardableResult
    func addTodo(
        title rawTitle: String,
        sectionID: String?,
        notes: String? = nil,
        priority: Int = 0,
        dueDate: Date? = nil,
        location: String? = nil
    ) async -> Bool {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, accessState.allowsReadWrite, canAddTodoInCurrentScope else { return false }

        let resolvedSectionID: String?
        if let sectionID {
            guard let scopeID = currentSectionScopeID,
                  sections.contains(where: { $0.id == sectionID && $0.scopeID == scopeID }) else { return false }

            resolvedSectionID = sectionID
        } else {
            resolvedSectionID = nil
        }

        errorMessage = nil
        let previousItems = items
        let previousItemMetadata = itemMetadata
        let previousArchivedReminderIDs = archivedReminderIDs
        var createdReminderID: String?

        do {
            let reminderListIdentifier = destinationReminderListIdentifierForNewTodo()
            let metadataGroupID = groupIDForNewTodoMetadata()
            let snapshot = try reminderStore.createReminder(
                title: title,
                isCompleted: false,
                notes: notes,
                priority: min(max(priority, 0), 9),
                dueDate: dueDate,
                location: location,
                calendarIdentifier: reminderListIdentifier
            )
            createdReminderID = snapshot.id

            itemMetadata[snapshot.id] = TodoItemMetadata(
                groupID: metadataGroupID,
                sectionID: resolvedSectionID,
                sortOrder: nextSortOrder(in: metadataGroupID),
                externalID: snapshot.externalID
            )
            archivedReminderIDs.remove(snapshot.id)
            try saveMetadata(makeMetadata())
            await refresh()
            return true
        } catch {
            if let createdReminderID {
                try? reminderStore.deleteReminder(id: createdReminderID)
            }

            items = previousItems
            itemMetadata = previousItemMetadata
            archivedReminderIDs = previousArchivedReminderIDs
            errorMessage = error.localizedDescription
            return false
        }
    }

    func addTodoOrFocusComposer() async {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard accessState.allowsReadWrite else { return }
        guard canAddTodoInCurrentScope else {
            errorMessage = "请先选择可添加待办的清单"
            return
        }
        guard !isSearchActive else {
            errorMessage = "清除搜索后再添加待办"
            return
        }

        if title.isEmpty {
            focusComposerForNewTodo()
        } else {
            await addTodo()
        }
    }

    func focusComposerForNewTodo(sectionID: String? = nil) {
        guard canAddTodoInCurrentScope else {
            errorMessage = "请先选择可添加待办的清单"
            return
        }
        guard !isSearchActive else {
            errorMessage = "清除搜索后再添加待办"
            return
        }

        newTodoFocusSectionID = sectionID
        newTodoFocusToken = UUID()
    }

    func renameTodo(id: String, title: String) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, accessState.allowsReadWrite else { return }

        let previousItems = items
        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].title = trimmed
        }

        do {
            try reminderStore.updateTitle(id: id, title: trimmed)
            await refresh()
        } catch {
            items = previousItems
            errorMessage = error.localizedDescription
        }
    }

    func setCompleted(id: String, isCompleted: Bool) async {
        guard accessState.allowsReadWrite else { return }

        let previousItems = items
        let previousArchivedReminderIDs = archivedReminderIDs
        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].isCompleted = isCompleted
        }

        if !isCompleted {
            archivedReminderIDs.remove(id)
        }

        do {
            if !isCompleted {
                try saveMetadata(makeMetadata())
            }
            try reminderStore.updateCompletion(id: id, isCompleted: isCompleted)
            await refresh()
        } catch {
            items = previousItems
            archivedReminderIDs = previousArchivedReminderIDs
            try? saveMetadata(makeMetadata(archivedReminderIDs: previousArchivedReminderIDs))
            errorMessage = error.localizedDescription
        }
    }

    func updateNotes(id: String, notes: String?) async {
        guard accessState.allowsReadWrite else { return }

        let normalizedNotes = normalizedNotes(notes)
        let previousItems = items

        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].notes = normalizedNotes
        }

        do {
            try reminderStore.updateNotes(id: id, notes: normalizedNotes)
            await refresh()
        } catch {
            items = previousItems
            errorMessage = error.localizedDescription
        }
    }

    func updatePriority(id: String, priority: Int) async {
        guard accessState.allowsReadWrite else { return }

        let previousItems = items
        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].priority = priority
        }

        do {
            try reminderStore.updatePriority(id: id, priority: priority)
            await refresh()
        } catch {
            items = previousItems
            errorMessage = error.localizedDescription
        }
    }

    func updateDueDate(id: String, dueDate: Date?) async {
        guard accessState.allowsReadWrite else { return }

        let previousItems = items
        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].dueDate = dueDate
        }

        do {
            try reminderStore.updateDueDate(id: id, dueDate: dueDate)
            await refresh()
        } catch {
            items = previousItems
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func updateDetails(id: String, notes: String?, priority: Int, dueDate: Date?, location: String?) async -> Bool {
        guard accessState.allowsReadWrite else { return false }

        let normalizedNotes = normalizedNotes(notes)
        let normalizedLocation = normalizedLocation(location)
        let normalizedPriority = min(max(priority, 0), 9)
        let previousItems = items

        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].notes = normalizedNotes
            items[index].priority = normalizedPriority
            items[index].dueDate = dueDate
            items[index].location = normalizedLocation
        }

        do {
            try reminderStore.updateDetails(
                id: id,
                notes: normalizedNotes,
                priority: normalizedPriority,
                dueDate: dueDate,
                location: normalizedLocation
            )
            await refresh()
            return true
        } catch {
            items = previousItems
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteTodo(id: String) async {
        guard accessState.allowsReadWrite else { return }

        let itemForDeletion = items.first { $0.id == id }
        guard let itemForDeletion else { return }

        let previousItems = items
        let previousItemMetadata = itemMetadata
        let previousArchivedReminderIDs = archivedReminderIDs
        let previousDeletedItems = deletedItems
        var nextDeletedItems = deletedItems
        nextDeletedItems.insert(
            DeletedTodoItem(
                id: itemForDeletion.id,
                externalID: itemForDeletion.externalID,
                title: itemForDeletion.title,
                notes: itemForDeletion.notes,
                groupID: itemForDeletion.groupID,
                sectionID: itemForDeletion.sectionID,
                sortOrder: itemForDeletion.sortOrder,
                wasCompleted: itemForDeletion.isCompleted,
                priority: itemForDeletion.priority,
                dueDate: itemForDeletion.dueDate,
                location: itemForDeletion.location,
                deletedAt: Date(),
                reminderListIdentifier: itemForDeletion.reminderListIdentifier,
                reminderListTitle: itemForDeletion.reminderListTitle
            ),
            at: 0
        )

        var nextItemMetadata = itemMetadata
        nextItemMetadata[id] = nil
        var nextArchivedReminderIDs = archivedReminderIDs
        nextArchivedReminderIDs.remove(id)

        do {
            try saveMetadata(
                makeMetadata(
                    itemMetadata: nextItemMetadata,
                    archivedReminderIDs: nextArchivedReminderIDs,
                    deletedItems: nextDeletedItems
                )
            )

            itemMetadata = nextItemMetadata
            archivedReminderIDs = nextArchivedReminderIDs
            deletedItems = nextDeletedItems
            items.removeAll { $0.id == id }

            do {
                try reminderStore.deleteReminder(id: id)
                await refresh()
            } catch {
                let deleteError = error
                items = previousItems
                itemMetadata = previousItemMetadata
                archivedReminderIDs = previousArchivedReminderIDs
                deletedItems = previousDeletedItems
                do {
                    try saveMetadata(makeMetadata())
                } catch {
                    itemMetadata = nextItemMetadata
                    archivedReminderIDs = nextArchivedReminderIDs
                    deletedItems = nextDeletedItems
                    items = previousItems.filter { $0.id != id }
                    errorMessage = error.localizedDescription
                    return
                }
                errorMessage = deleteError.localizedDescription
            }
        } catch {
            items = previousItems
            itemMetadata = previousItemMetadata
            archivedReminderIDs = previousArchivedReminderIDs
            deletedItems = previousDeletedItems
            errorMessage = error.localizedDescription
        }
    }

    func moveTodo(id: String, toGroup groupID: String) {
        guard groups.contains(where: { $0.id == groupID }) else { return }

        let previousState = captureMetadataMutationState()
        itemMetadata[id] = TodoItemMetadata(
            groupID: groupID,
            sectionID: nil,
            sortOrder: nextSortOrder(in: groupID),
            externalID: itemMetadata[id]?.externalID
        )
        applyMetadataToCurrentItems()
        persistMetadata(revertingTo: previousState)
    }

    @discardableResult
    func moveTodo(id: String, toReminderList identifier: String?) async -> Bool {
        guard accessState.allowsReadWrite,
              let destination = reminderLists.first(where: { $0.identifier == identifier }),
              destination.identifier != nil,
              let item = items.first(where: { $0.id == id }) else { return false }

        let previousItems = items
        let previousItemMetadata = itemMetadata
        let previousArchivedReminderIDs = archivedReminderIDs
        let previousDeletedItems = deletedItems
        let previousReminderListIdentifier = item.reminderListIdentifier
        var movedReminderID: String?

        do {
            let movedSnapshot = try reminderStore.moveReminder(id: id, toCalendarIdentifier: identifier)
            movedReminderID = movedSnapshot.id

            applyMovedReminderSnapshot(
                movedSnapshot,
                originalID: id,
                previousItem: item,
                destination: destination
            )

            try saveMetadata(makeMetadata())
            await refresh()
            return true
        } catch {
            items = previousItems
            itemMetadata = previousItemMetadata
            archivedReminderIDs = previousArchivedReminderIDs
            deletedItems = previousDeletedItems
            if let movedReminderID {
                _ = try? reminderStore.moveReminder(
                    id: movedReminderID,
                    toCalendarIdentifier: previousReminderListIdentifier
                )
            }
            errorMessage = error.localizedDescription
            return false
        }
    }

    func archiveTodo(id: String) {
        guard items.contains(where: { $0.id == id }) else { return }

        let previousItems = items
        let previousArchivedReminderIDs = archivedReminderIDs
        archivedReminderIDs.insert(id)
        applyMetadataToCurrentItems()

        do {
            try saveMetadata(makeMetadata())
        } catch {
            items = previousItems
            archivedReminderIDs = previousArchivedReminderIDs
            errorMessage = error.localizedDescription
        }
    }

    func moveVisibleItems(from source: IndexSet, to destination: Int) {
        guard case let .group(groupID) = selectedScope else { return }

        let previousState = captureMetadataMutationState()
        var ordered = items(for: .group(groupID))
        ordered.move(fromOffsets: source, toOffset: destination)

        for (index, item) in ordered.enumerated() {
            itemMetadata[item.id] = TodoItemMetadata(
                groupID: item.groupID,
                sectionID: item.sectionID,
                sortOrder: Double(index),
                externalID: itemMetadata[item.id]?.externalID
            )
        }

        applyMetadataToCurrentItems()
        persistMetadata(revertingTo: previousState)
    }

    func moveVisibleItem(id: String, before targetID: String) {
        guard case let .group(groupID) = selectedScope,
              id != targetID else { return }

        let previousState = captureMetadataMutationState()
        var ordered = items(for: .group(groupID))
        guard let sourceIndex = ordered.firstIndex(where: { $0.id == id }) else { return }

        let movingItem = ordered.remove(at: sourceIndex)
        let destinationIndex = ordered.firstIndex(where: { $0.id == targetID }) ?? ordered.endIndex
        let currentSectionIDs = Set(currentSections.map(\.id))
        let rawTargetSectionID = ordered.indices.contains(destinationIndex) ? ordered[destinationIndex].sectionID : nil
        let targetSectionID = rawTargetSectionID.flatMap { currentSectionIDs.contains($0) ? $0 : nil }
        ordered.insert(movingItem, at: destinationIndex)

        for (index, item) in ordered.enumerated() {
            let sectionID = item.id == id && !currentSectionIDs.isEmpty
                ? targetSectionID
                : item.sectionID
            itemMetadata[item.id] = TodoItemMetadata(
                groupID: item.groupID,
                sectionID: sectionID,
                sortOrder: Double(index),
                externalID: itemMetadata[item.id]?.externalID
            )
        }

        applyMetadataToCurrentItems()
        persistMetadata(revertingTo: previousState)
    }

    func restoreDeleted(_ item: DeletedTodoItem) async {
        guard accessState.allowsReadWrite else { return }

        let groupID = groups.contains(where: { $0.id == item.groupID }) ? item.groupID : TodoGroup.inbox.id
        let reminderListIdentifier = restorableReminderListIdentifier(item.reminderListIdentifier)
        let preferredSectionScopeID = reminderListIdentifier.map(sectionScopeID(forReminderListID:))
        let sectionID = preferredSectionScopeID.flatMap { validSectionID(item.sectionID, in: $0) }
            ?? validSectionID(item.sectionID, in: sectionScopeID(forGroupID: groupID))
        let previousItems = items
        let previousItemMetadata = itemMetadata
        let previousArchivedReminderIDs = archivedReminderIDs
        let previousDeletedItems = deletedItems
        var createdReminderID: String?

        do {
            let snapshots = try await reminderStore.fetchReminders()
            if let existingSnapshot = snapshots.first(where: { pendingDeletedItem(item, matches: $0) }) {
                restorePendingDeletedItem(item, from: existingSnapshot)
                try saveMetadata(makeMetadata())
                await refresh()
                return
            }

            let snapshot = try reminderStore.createReminder(
                title: item.title,
                isCompleted: item.wasCompleted,
                notes: item.notes,
                priority: item.priority,
                dueDate: item.dueDate,
                location: item.location,
                calendarIdentifier: reminderListIdentifier
            )
            createdReminderID = snapshot.id
            itemMetadata[snapshot.id] = TodoItemMetadata(
                groupID: groupID,
                sectionID: sectionID,
                sortOrder: nextSortOrder(in: groupID),
                externalID: snapshot.externalID
            )
            archivedReminderIDs.remove(snapshot.id)
            deletedItems.removeAll { $0.id == item.id }
            try saveMetadata(makeMetadata())
            await refresh()
        } catch {
            if let createdReminderID {
                try? reminderStore.deleteReminder(id: createdReminderID)
            }

            items = previousItems
            itemMetadata = previousItemMetadata
            archivedReminderIDs = previousArchivedReminderIDs
            deletedItems = previousDeletedItems
            errorMessage = error.localizedDescription
        }
    }

    func removeDeletedPermanently(id: String) {
        guard let item = deletedItems.first(where: { $0.id == id }) else { return }

        let previousDeletedItems = deletedItems

        do {
            try deleteSystemReminderIfStillPresent(for: item)
            deletedItems.removeAll { $0.id == id }
            try saveMetadata(makeMetadata())
        } catch {
            deletedItems = previousDeletedItems
            errorMessage = error.localizedDescription
        }
    }

    func emptyRecentlyDeleted() {
        let previousDeletedItems = deletedItems
        var remainingDeletedItems: [DeletedTodoItem] = []
        var firstDeleteError: Error?

        for item in previousDeletedItems {
            do {
                try deleteSystemReminderIfStillPresent(for: item)
            } catch {
                remainingDeletedItems.append(item)
                if firstDeleteError == nil {
                    firstDeleteError = error
                }
            }
        }

        deletedItems = remainingDeletedItems

        do {
            try saveMetadata(makeMetadata())
        } catch {
            deletedItems = previousDeletedItems
            errorMessage = error.localizedDescription
            return
        }

        if let firstDeleteError {
            errorMessage = firstDeleteError.localizedDescription
        }
    }

    func addGroup() {
        let name = newGroupName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        let previousState = captureMetadataMutationState()
        let id = slug(for: name)
        if !groups.contains(where: { $0.id == id }) {
            groups.append(TodoGroup(id: id, name: name))
        }

        selectedGroupID = id
        selectedScope = .group(id)
        newGroupName = ""
        guard persistMetadata(revertingTo: previousState) else { return }
        applyMetadataToCurrentItems()
    }

    func renameGroup(id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = groups.firstIndex(where: { $0.id == id }) else { return }

        let previousState = captureMetadataMutationState()
        groups[index].name = trimmed
        renameGroupName = ""
        persistMetadata(revertingTo: previousState)
    }

    func addSection(named name: String) {
        guard let scopeID = currentSectionScopeID else { return }

        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let sectionName = uniqueSectionName(trimmed, in: scopeID)

        let previousState = captureMetadataMutationState()
        sections.append(
            TodoSection(
                id: UUID().uuidString,
                scopeID: scopeID,
                name: sectionName,
                sortOrder: nextSectionSortOrder(in: scopeID)
            )
        )
        persistMetadata(revertingTo: previousState)
    }

    func renameSection(id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = sections.firstIndex(where: { $0.id == id }) else { return }

        let previousState = captureMetadataMutationState()
        sections[index].name = uniqueSectionName(
            trimmed,
            in: sections[index].scopeID,
            excluding: id
        )
        persistMetadata(revertingTo: previousState)
    }

    func deleteSection(id: String) {
        guard sections.contains(where: { $0.id == id }) else { return }

        let previousState = captureMetadataMutationState()
        sections.removeAll { $0.id == id }
        for (itemID, metadata) in itemMetadata where metadata.sectionID == id {
            itemMetadata[itemID] = TodoItemMetadata(
                groupID: metadata.groupID,
                sectionID: nil,
                sortOrder: metadata.sortOrder,
                externalID: metadata.externalID
            )
        }
        applyMetadataToCurrentItems()
        persistMetadata(revertingTo: previousState)
    }

    func moveTodo(id: String, toSection sectionID: String?) {
        guard let item = items.first(where: { $0.id == id }),
              let metadata = itemMetadata[id] else { return }

        let resolvedSectionID: String?
        if let sectionID {
            guard let scopeID = currentSectionScopeID,
                  sections.contains(where: { $0.id == sectionID && $0.scopeID == scopeID }) else { return }
            resolvedSectionID = sectionID
        } else {
            resolvedSectionID = nil
        }

        let previousState = captureMetadataMutationState()
        itemMetadata[id] = TodoItemMetadata(
            groupID: metadata.groupID,
            sectionID: resolvedSectionID,
            sortOrder: metadata.sortOrder,
            externalID: metadata.externalID
        )
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].sectionID = resolvedSectionID
        }
        applyMetadataToCurrentItems()
        persistMetadata(revertingTo: previousState)
    }

    func deleteSelectedGroup() {
        guard case let .group(groupToDelete) = selectedScope,
              groupToDelete != TodoGroup.inbox.id else { return }

        let previousState = captureMetadataMutationState()
        groups.removeAll { $0.id == groupToDelete }
        selectedGroupID = TodoGroup.inbox.id
        selectedScope = .group(TodoGroup.inbox.id)

        for (id, metadata) in itemMetadata where metadata.groupID == groupToDelete {
            itemMetadata[id] = TodoItemMetadata(
                groupID: TodoGroup.inbox.id,
                sectionID: nil,
                sortOrder: nextSortOrder(in: TodoGroup.inbox.id),
                externalID: metadata.externalID
            )
        }

        sections.removeAll { $0.scopeID == sectionScopeID(forGroupID: groupToDelete) }
        guard persistMetadata(revertingTo: previousState) else { return }
        applyMetadataToCurrentItems()
    }

    func setSelectedGroup(_ id: String) {
        guard groups.contains(where: { $0.id == id }) else { return }
        let previousState = captureMetadataMutationState()
        selectedGroupID = id
        selectedScope = .group(id)
        persistMetadata(revertingTo: previousState)
    }

    func setSelectedScope(_ scope: SidebarScope) {
        let previousState = captureMetadataMutationState()
        selectedScope = scope

        if case let .group(id) = scope,
           groups.contains(where: { $0.id == id }) {
            selectedGroupID = id
        }

        persistMetadata(revertingTo: previousState)
    }

    func setShowCompleted(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        showCompleted = value
        persistMetadata(revertingTo: previousState)
    }

    func setPinned(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        isPinned = value
        persistMetadata(revertingTo: previousState)
    }

    func setDefaultReminderList(identifier: String?) {
        guard reminderLists.contains(where: { $0.identifier == identifier }) else { return }

        let previousState = captureMetadataMutationState()
        reminderListIdentifier = identifier
        reminderStore.setCalendarIdentifier(identifier)
        loadReminderLists()
        persistMetadata(revertingTo: previousState)
    }

    func setAllDayNotificationEnabled(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        allDayNotificationEnabled = value
        persistMetadata(revertingTo: previousState)
    }

    func setAllDayNotificationTime(hour: Int, minute: Int) {
        let previousState = captureMetadataMutationState()
        allDayNotificationHour = min(max(hour, 0), 23)
        allDayNotificationMinute = min(max(minute, 0), 59)
        persistMetadata(revertingTo: previousState)
    }

    func setAllDayRemindersBecomeOverdueNextDay(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        allDayRemindersBecomeOverdueNextDay = value
        persistMetadata(revertingTo: previousState)
    }

    func setBadgeIncludesTodayDue(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        badgeIncludesTodayDue = value
        persistMetadata(revertingTo: previousState)
    }

    func setManualTimeZoneEnabled(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        manualTimeZoneEnabled = value
        persistMetadata(revertingTo: previousState)
    }

    func setAssignmentNotificationsMuted(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        assignmentNotificationsMuted = value
        persistMetadata(revertingTo: previousState)
    }

    func setAddReminderSuggestionsEnabled(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        addReminderSuggestionsEnabled = value
        persistMetadata(revertingTo: previousState)
    }

    func setShoppingAutoLanguageEnabled(_ value: Bool) {
        let previousState = captureMetadataMutationState()
        shoppingAutoLanguageEnabled = value
        persistMetadata(revertingTo: previousState)
    }

    func setShoppingLanguageIdentifier(_ identifier: String?) {
        let previousState = captureMetadataMutationState()
        shoppingLanguageIdentifier = identifier
        persistMetadata(revertingTo: previousState)
    }

    func resetShoppingCategoryLearning() {
        let previousState = captureMetadataMutationState()
        shoppingCategoryLearningResetAt = Date()
        persistMetadata(revertingTo: previousState)
    }

    func updateWindowFrame(_ frame: WindowFrame) {
        let previousState = captureMetadataMutationState()
        savedWindowFrame = frame
        persistMetadata(revertingTo: previousState)
    }

    func loadReminderLists() {
        guard accessState.allowsReadWrite else {
            reminderLists = [.rmittingDefault]
            return
        }

        do {
            let defaultList = try resolvedManagedReminderList()
            var lists = try reminderStore.availableReminderLists()
            if !lists.contains(where: { $0.identifier == defaultList.identifier }) {
                lists.append(defaultList)
            }
            reminderLists = lists.map { list in
                ReminderListOption(
                    identifier: list.identifier,
                    title: list.title,
                    isDefault: list.identifier == defaultList.identifier
                )
            }
            .sorted { lhs, rhs in
                if lhs.isDefault != rhs.isDefault {
                    return lhs.isDefault
                }

                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }

            if reminderListIdentifier != defaultList.identifier {
                let previousState = captureMetadataMutationState()
                reminderListIdentifier = defaultList.identifier
                reminderStore.setCalendarIdentifier(defaultList.identifier)
                persistMetadata(revertingTo: previousState)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func archiveCompletedInSelectedGroup(olderThan cutoff: Date? = nil) {
        let previousItems = items
        let previousArchivedReminderIDs = archivedReminderIDs
        let ids = items.compactMap { item -> String? in
            guard completedItemIsArchiveCandidate(item, olderThan: cutoff) else {
                return nil
            }

            let matchesScope: Bool
            switch selectedScope {
            case .today:
                matchesScope = isTodayItem(item)
            case .planned:
                matchesScope = isPlannedItem(item)
            case .all, .completed:
                matchesScope = true
            case .flagged:
                matchesScope = isFlaggedItem(item)
            case .urgent:
                matchesScope = isUrgentItem(item)
            case .archived, .deleted:
                matchesScope = false
            case let .group(id):
                matchesScope = item.groupID == id
            case let .reminderList(id):
                matchesScope = item.reminderListIdentifier == id
            }

            return matchesScope ? item.id : nil
        }

        for id in ids {
            archivedReminderIDs.insert(id)
        }

        applyMetadataToCurrentItems()

        do {
            try saveMetadata(makeMetadata())
        } catch {
            items = previousItems
            archivedReminderIDs = previousArchivedReminderIDs
            errorMessage = error.localizedDescription
        }
    }

    func archiveCompletedOlderThanOneMonthInSelectedGroup() {
        guard let cutoff = Calendar.autoupdatingCurrent.date(byAdding: .month, value: -1, to: Date()) else {
            return
        }

        archiveCompletedInSelectedGroup(olderThan: cutoff)
    }

    private func completedItemIsArchiveCandidate(_ item: TodoItem, olderThan cutoff: Date?) -> Bool {
        guard item.isCompleted, !item.isArchived else {
            return false
        }

        guard let cutoff else {
            return true
        }

        guard let completionDate = item.completionDate else {
            return false
        }

        return completionDate < cutoff
    }

    func restoreArchived(id: String) {
        let previousItems = items
        let previousArchivedReminderIDs = archivedReminderIDs
        archivedReminderIDs.remove(id)
        applyMetadataToCurrentItems()

        do {
            try saveMetadata(makeMetadata())
        } catch {
            items = previousItems
            archivedReminderIDs = previousArchivedReminderIDs
            errorMessage = error.localizedDescription
        }
    }

    func restoreAllArchived() {
        guard case .archived = selectedScope else { return }

        let previousItems = items
        let previousArchivedReminderIDs = archivedReminderIDs
        archivedReminderIDs.removeAll()
        applyMetadataToCurrentItems()

        do {
            try saveMetadata(makeMetadata())
        } catch {
            items = previousItems
            archivedReminderIDs = previousArchivedReminderIDs
            errorMessage = error.localizedDescription
        }
    }

    private func observeEventStoreChanges() {
        guard eventStoreObserver == nil else { return }

        eventStoreObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }

            Task { @MainActor in
                await self.reloadAfterEventStoreChange()
            }
        }
    }

    private func reloadAfterEventStoreChange() async {
        guard accessState != .requesting else { return }
        await refreshAccessState()
    }

    private func items(for scope: SidebarScope) -> [TodoItem] {
        items
            .filter { item in
                switch scope {
                case .today:
                    isTodayItem(item) && (showCompleted || !item.isCompleted)
                case .planned:
                    isPlannedItem(item) && (showCompleted || !item.isCompleted)
                case .all:
                    !item.isArchived && (showCompleted || !item.isCompleted)
                case .flagged:
                    isFlaggedItem(item) && (showCompleted || !item.isCompleted)
                case .urgent:
                    isUrgentItem(item) && (showCompleted || !item.isCompleted)
                case .completed:
                    item.isCompleted && !item.isArchived
                case .archived:
                    item.isArchived
                case .deleted:
                    false
                case let .group(id):
                    item.groupID == id &&
                        !item.isArchived &&
                        (showCompleted || !item.isCompleted)
                case let .reminderList(id):
                    item.reminderListIdentifier == id &&
                        !item.isArchived &&
                        (showCompleted || !item.isCompleted)
                }
            }
            .sorted(by: itemSort)
    }

    private func removePendingDeletedReminders(from snapshots: [ReminderSnapshot]) -> [ReminderSnapshot] {
        guard !deletedItems.isEmpty else { return snapshots }

        return snapshots.filter { snapshot in
            guard let deletedItem = deletedItems.first(where: { pendingDeletedItem($0, matches: snapshot) }) else {
                return true
            }

            do {
                try reminderStore.deleteReminder(id: snapshot.id)
                return false
            } catch {
                restorePendingDeletedItem(deletedItem, from: snapshot)
                errorMessage = error.localizedDescription
                return true
            }
        }
    }

    private func deleteSystemReminderIfStillPresent(for item: DeletedTodoItem) throws {
        do {
            try reminderStore.deleteReminder(id: item.id)
        } catch ReminderStoreError.reminderNotFound {
            return
        }
    }

    private func pendingDeletedItem(_ item: DeletedTodoItem, matches snapshot: ReminderSnapshot) -> Bool {
        if item.id == snapshot.id {
            return true
        }

        guard let itemExternalID = item.externalID,
              let snapshotExternalID = snapshot.externalID else {
            return false
        }

        return itemExternalID == snapshotExternalID
    }

    private func restorePendingDeletedItem(_ item: DeletedTodoItem, from snapshot: ReminderSnapshot) {
        let groupID = groups.contains(where: { $0.id == item.groupID }) ? item.groupID : TodoGroup.inbox.id
        let sectionID = snapshot.reminderListIdentifier.flatMap { reminderListID in
            validSectionID(item.sectionID, in: sectionScopeID(forReminderListID: reminderListID))
        } ?? validSectionID(item.sectionID, in: sectionScopeID(forGroupID: groupID))

        itemMetadata[item.id] = nil
        archivedReminderIDs.remove(item.id)
        deletedItems.removeAll { pendingDeletedItem($0, matches: snapshot) }
        itemMetadata[snapshot.id] = TodoItemMetadata(
            groupID: groupID,
            sectionID: sectionID,
            sortOrder: item.sortOrder,
            externalID: snapshot.externalID ?? item.externalID
        )
    }

    func merge(_ snapshots: [ReminderSnapshot]) {
        var metadataByExternalID: [String: (id: String, metadata: TodoItemMetadata)] = [:]
        for (id, metadata) in itemMetadata {
            guard let externalID = metadata.externalID,
                  metadataByExternalID[externalID] == nil else { continue }

            metadataByExternalID[externalID] = (id, metadata)
        }

        let archivedExternalIDs = Set(
            archivedReminderIDs.compactMap { id -> String? in
                itemMetadata[id]?.externalID
            }
        )
        let snapshotIDs = Set(snapshots.map(\.id))
        var migratedOldIDs: Set<String> = []

        for snapshot in snapshots where itemMetadata[snapshot.id] == nil {
            if let externalID = snapshot.externalID,
               let existingMetadata = metadataByExternalID[externalID] {
                itemMetadata[snapshot.id] = TodoItemMetadata(
                    groupID: existingMetadata.metadata.groupID,
                    sectionID: existingMetadata.metadata.sectionID,
                    sortOrder: existingMetadata.metadata.sortOrder,
                    externalID: externalID
                )
                migratedOldIDs.insert(existingMetadata.id)
            } else {
                itemMetadata[snapshot.id] = TodoItemMetadata(
                    groupID: TodoGroup.inbox.id,
                    sectionID: nil,
                    sortOrder: nextSortOrder(in: TodoGroup.inbox.id),
                    externalID: snapshot.externalID
                )
            }
        }

        for id in migratedOldIDs where !snapshotIDs.contains(id) {
            itemMetadata[id] = nil
            archivedReminderIDs.remove(id)
        }

        let missingIDs = Set(itemMetadata.keys).subtracting(snapshotIDs)
        reminderIDsMissingFromLastMerge = missingIDs

        for snapshot in snapshots {
            itemMetadata[snapshot.id]?.externalID = snapshot.externalID

            if let externalID = snapshot.externalID,
               archivedExternalIDs.contains(externalID),
               snapshot.isCompleted {
                archivedReminderIDs.insert(snapshot.id)
            }
        }

        for snapshot in snapshots where !snapshot.isCompleted {
            archivedReminderIDs.remove(snapshot.id)
        }

        items = snapshots.map { snapshot in
            let metadata = itemMetadata[snapshot.id] ?? TodoItemMetadata(
                groupID: TodoGroup.inbox.id,
                sortOrder: 0,
                externalID: snapshot.externalID
            )

            return TodoItem(
                id: snapshot.id,
                externalID: snapshot.externalID,
                title: snapshot.title,
                notes: snapshot.notes,
                isCompleted: snapshot.isCompleted,
                priority: snapshot.priority,
                dueDate: snapshot.dueDate,
                location: snapshot.location,
                completionDate: snapshot.completionDate,
                groupID: metadata.groupID,
                sectionID: metadata.sectionID,
                sortOrder: metadata.sortOrder,
                isArchived: archivedReminderIDs.contains(snapshot.id),
                creationDate: snapshot.creationDate,
                lastModifiedDate: snapshot.lastModifiedDate,
                reminderListIdentifier: snapshot.reminderListIdentifier,
                reminderListTitle: snapshot.reminderListTitle
            )
        }
        .sorted(by: itemSort)
    }

    private func applyMetadataToCurrentItems() {
        for index in items.indices {
            let id = items[index].id
            if let metadata = itemMetadata[id] {
                items[index].groupID = metadata.groupID
                items[index].sectionID = metadata.sectionID
                items[index].sortOrder = metadata.sortOrder
            }
            items[index].isArchived = archivedReminderIDs.contains(id)
        }

        items.sort(by: itemSort)
    }

    private func applyMovedReminderSnapshot(
        _ snapshot: ReminderSnapshot,
        originalID: String,
        previousItem: TodoItem,
        destination: ReminderListOption
    ) {
        let previousMetadata = itemMetadata[originalID] ?? TodoItemMetadata(
            groupID: previousItem.groupID,
            sectionID: previousItem.sectionID,
            sortOrder: previousItem.sortOrder,
            externalID: previousItem.externalID
        )
        let movedMetadata = TodoItemMetadata(
            groupID: previousMetadata.groupID,
            sectionID: validSectionIDAfterMovingReminderList(
                previousMetadata.sectionID,
                groupID: previousMetadata.groupID,
                destinationIdentifier: destination.identifier
            ),
            sortOrder: previousMetadata.sortOrder,
            externalID: snapshot.externalID
        )

        if snapshot.id != originalID {
            itemMetadata[originalID] = nil
            if archivedReminderIDs.remove(originalID) != nil {
                archivedReminderIDs.insert(snapshot.id)
            }
        }
        itemMetadata[snapshot.id] = movedMetadata

        let movedItem = todoItem(
            from: snapshot,
            metadata: movedMetadata,
            isArchived: archivedReminderIDs.contains(snapshot.id),
            fallbackReminderListIdentifier: destination.identifier,
            fallbackReminderListTitle: destination.title
        )

        if let index = items.firstIndex(where: { $0.id == originalID }) {
            items[index] = movedItem
        } else {
            items.append(movedItem)
        }
        items.sort(by: itemSort)
    }

    private func todoItem(
        from snapshot: ReminderSnapshot,
        metadata: TodoItemMetadata,
        isArchived: Bool,
        fallbackReminderListIdentifier: String?,
        fallbackReminderListTitle: String?
    ) -> TodoItem {
        TodoItem(
            id: snapshot.id,
            externalID: snapshot.externalID,
            title: snapshot.title,
            notes: snapshot.notes,
            isCompleted: snapshot.isCompleted,
            priority: snapshot.priority,
            dueDate: snapshot.dueDate,
            location: snapshot.location,
            completionDate: snapshot.completionDate,
            groupID: metadata.groupID,
            sectionID: metadata.sectionID,
            sortOrder: metadata.sortOrder,
            isArchived: isArchived,
            creationDate: snapshot.creationDate,
            lastModifiedDate: snapshot.lastModifiedDate,
            reminderListIdentifier: snapshot.reminderListIdentifier ?? fallbackReminderListIdentifier,
            reminderListTitle: snapshot.reminderListTitle ?? fallbackReminderListTitle
        )
    }

    private func validSectionIDAfterMovingReminderList(
        _ sectionID: String?,
        groupID: String,
        destinationIdentifier: String?
    ) -> String? {
        guard let sectionID else { return nil }

        var allowedScopeIDs = [sectionScopeID(forGroupID: groupID)]
        if let destinationIdentifier {
            allowedScopeIDs.append(sectionScopeID(forReminderListID: destinationIdentifier))
        }

        return sections.contains { section in
            section.id == sectionID && allowedScopeIDs.contains(section.scopeID)
        } ? sectionID : nil
    }

    private func nextSortOrder(in groupID: String) -> Double {
        let currentMax = itemMetadata.values
            .filter { $0.groupID == groupID }
            .map(\.sortOrder)
            .max() ?? -1

        return currentMax + 1
    }

    private func nextSectionSortOrder(in scopeID: String) -> Double {
        let currentMax = sections
            .filter { $0.scopeID == scopeID }
            .map(\.sortOrder)
            .max() ?? -1

        return currentMax + 1
    }

    private struct MetadataMutationState {
        var groups: [TodoGroup]
        var sections: [TodoSection]
        var selectedGroupID: String
        var selectedScope: SidebarScope
        var showCompleted: Bool
        var isPinned: Bool
        var savedWindowFrame: WindowFrame?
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
        var reminderLists: [ReminderListOption]
        var items: [TodoItem]
        var deletedItems: [DeletedTodoItem]
        var newTitle: String
        var newGroupName: String
        var renameGroupName: String
        var newTodoFocusSectionID: String?
        var newTodoFocusToken: UUID
        var itemMetadata: [String: TodoItemMetadata]
        var archivedReminderIDs: Set<String>
    }

    private func captureMetadataMutationState() -> MetadataMutationState {
        MetadataMutationState(
            groups: groups,
            sections: sections,
            selectedGroupID: selectedGroupID,
            selectedScope: selectedScope,
            showCompleted: showCompleted,
            isPinned: isPinned,
            savedWindowFrame: savedWindowFrame,
            reminderListIdentifier: reminderListIdentifier,
            allDayNotificationEnabled: allDayNotificationEnabled,
            allDayNotificationHour: allDayNotificationHour,
            allDayNotificationMinute: allDayNotificationMinute,
            allDayRemindersBecomeOverdueNextDay: allDayRemindersBecomeOverdueNextDay,
            badgeIncludesTodayDue: badgeIncludesTodayDue,
            manualTimeZoneEnabled: manualTimeZoneEnabled,
            assignmentNotificationsMuted: assignmentNotificationsMuted,
            addReminderSuggestionsEnabled: addReminderSuggestionsEnabled,
            shoppingAutoLanguageEnabled: shoppingAutoLanguageEnabled,
            shoppingLanguageIdentifier: shoppingLanguageIdentifier,
            shoppingCategoryLearningResetAt: shoppingCategoryLearningResetAt,
            reminderLists: reminderLists,
            items: items,
            deletedItems: deletedItems,
            newTitle: newTitle,
            newGroupName: newGroupName,
            renameGroupName: renameGroupName,
            newTodoFocusSectionID: newTodoFocusSectionID,
            newTodoFocusToken: newTodoFocusToken,
            itemMetadata: itemMetadata,
            archivedReminderIDs: archivedReminderIDs
        )
    }

    private func restoreMetadataMutationState(_ state: MetadataMutationState) {
        groups = state.groups
        sections = state.sections
        selectedGroupID = state.selectedGroupID
        selectedScope = state.selectedScope
        showCompleted = state.showCompleted
        isPinned = state.isPinned
        savedWindowFrame = state.savedWindowFrame
        reminderListIdentifier = state.reminderListIdentifier
        allDayNotificationEnabled = state.allDayNotificationEnabled
        allDayNotificationHour = state.allDayNotificationHour
        allDayNotificationMinute = state.allDayNotificationMinute
        allDayRemindersBecomeOverdueNextDay = state.allDayRemindersBecomeOverdueNextDay
        badgeIncludesTodayDue = state.badgeIncludesTodayDue
        manualTimeZoneEnabled = state.manualTimeZoneEnabled
        assignmentNotificationsMuted = state.assignmentNotificationsMuted
        addReminderSuggestionsEnabled = state.addReminderSuggestionsEnabled
        shoppingAutoLanguageEnabled = state.shoppingAutoLanguageEnabled
        shoppingLanguageIdentifier = state.shoppingLanguageIdentifier
        shoppingCategoryLearningResetAt = state.shoppingCategoryLearningResetAt
        reminderLists = state.reminderLists
        items = state.items
        deletedItems = state.deletedItems
        newTitle = state.newTitle
        newGroupName = state.newGroupName
        renameGroupName = state.renameGroupName
        newTodoFocusSectionID = state.newTodoFocusSectionID
        newTodoFocusToken = state.newTodoFocusToken
        itemMetadata = state.itemMetadata
        archivedReminderIDs = state.archivedReminderIDs
        reminderStore.setCalendarIdentifier(state.reminderListIdentifier)
    }

    @discardableResult
    private func persistMetadata(revertingTo state: MetadataMutationState) -> Bool {
        do {
            try saveMetadata(makeMetadata())
            return true
        } catch {
            restoreMetadataMutationState(state)
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func persistMetadata() {
        do {
            try saveMetadata(makeMetadata())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func makeMetadata(
        itemMetadata: [String: TodoItemMetadata]? = nil,
        archivedReminderIDs: Set<String>? = nil,
        deletedItems: [DeletedTodoItem]? = nil
    ) -> LocalMetadata {
        LocalMetadata(
            version: 1,
            groups: groups,
            sections: sections,
            items: itemMetadata ?? self.itemMetadata,
            archivedReminderIDs: archivedReminderIDs ?? self.archivedReminderIDs,
            deletedItems: deletedItems ?? self.deletedItems,
            preferences: AppPreferences(
                selectedGroupID: selectedGroupID,
                showCompleted: showCompleted,
                isPinned: isPinned,
                windowFrame: savedWindowFrame,
                reminderListIdentifier: reminderListIdentifier,
                allDayNotificationEnabled: allDayNotificationEnabled,
                allDayNotificationHour: allDayNotificationHour,
                allDayNotificationMinute: allDayNotificationMinute,
                allDayRemindersBecomeOverdueNextDay: allDayRemindersBecomeOverdueNextDay,
                badgeIncludesTodayDue: badgeIncludesTodayDue,
                manualTimeZoneEnabled: manualTimeZoneEnabled,
                assignmentNotificationsMuted: assignmentNotificationsMuted,
                addReminderSuggestionsEnabled: addReminderSuggestionsEnabled,
                shoppingAutoLanguageEnabled: shoppingAutoLanguageEnabled,
                shoppingLanguageIdentifier: shoppingLanguageIdentifier,
                shoppingCategoryLearningResetAt: shoppingCategoryLearningResetAt
            )
        )
    }

    private func saveMetadata(_ metadata: LocalMetadata) throws {
        guard !metadataPersistenceBlocked else {
            throw LocalMetadataStoreError.persistenceBlockedAfterLoadFailure
        }

        var metadata = metadata
        metadata.repair()
        try metadataStore.save(metadata)
    }

    private func itemSort(_ lhs: TodoItem, _ rhs: TodoItem) -> Bool {
        if lhs.isCompleted != rhs.isCompleted {
            return !lhs.isCompleted
        }

        if lhs.sortOrder != rhs.sortOrder {
            return lhs.sortOrder < rhs.sortOrder
        }

        return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }

    private func isTodayItem(_ item: TodoItem) -> Bool {
        guard !item.isArchived,
              let dueDate = item.dueDate else {
            return false
        }

        return Calendar.autoupdatingCurrent.isDateInToday(dueDate)
    }

    private func isPlannedItem(_ item: TodoItem) -> Bool {
        !item.isArchived && item.dueDate != nil
    }

    private func isFlaggedItem(_ item: TodoItem) -> Bool {
        !item.isArchived && item.priority > 0
    }

    private func isUrgentItem(_ item: TodoItem) -> Bool {
        guard !item.isArchived,
              !item.isCompleted,
              let dueDate = item.dueDate else {
            return false
        }

        let endOfToday = Calendar.autoupdatingCurrent.startOfDay(for: Date()).addingTimeInterval(86_400)
        return dueDate < endOfToday
    }

    private func sections(in scopeID: String) -> [TodoSection] {
        sections
            .filter { $0.scopeID == scopeID }
            .sorted { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder {
                    return lhs.sortOrder < rhs.sortOrder
                }

                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    private func uniqueSectionName(_ name: String, in scopeID: String, excluding excludedID: String? = nil) -> String {
        let existingNames = Set(
            sections
                .filter { $0.scopeID == scopeID && $0.id != excludedID }
                .map(\.name)
        )

        guard existingNames.contains(name) else { return name }

        var index = 2
        while existingNames.contains("\(name) \(index)") {
            index += 1
        }

        return "\(name) \(index)"
    }

    private func sectionScopeID(for scope: SidebarScope) -> String? {
        switch scope {
        case let .group(id):
            return groups.contains(where: { $0.id == id }) ? sectionScopeID(forGroupID: id) : nil
        case let .reminderList(id):
            return "reminderList:\(id)"
        case .today, .planned, .all, .flagged, .urgent, .completed, .archived, .deleted:
            return nil
        }
    }

    private func sectionScopeID(forGroupID groupID: String) -> String {
        "group:\(groupID)"
    }

    private func sectionScopeID(forReminderListID reminderListID: String) -> String {
        "reminderList:\(reminderListID)"
    }

    private func validSectionID(_ sectionID: String?, in scopeID: String) -> String? {
        guard let sectionID,
              sections.contains(where: { $0.id == sectionID && $0.scopeID == scopeID }) else {
            return nil
        }

        return sectionID
    }

    private func restorableReminderListIdentifier(_ identifier: String?) -> String? {
        guard let identifier,
              reminderLists.contains(where: { $0.identifier == identifier }) else {
            return nil
        }

        return identifier
    }

    private func normalizedNotes(_ notes: String?) -> String? {
        let trimmed = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == true ? nil : trimmed
    }

    private func normalizedLocation(_ location: String?) -> String? {
        let trimmed = location?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == true ? nil : trimmed
    }

    private func destinationReminderListIdentifierForNewTodo() -> String? {
        if case let .reminderList(id) = selectedScope {
            return id
        }

        return reminderListIdentifier
    }

    private func groupIDForNewTodoMetadata() -> String {
        if case let .group(id) = selectedScope,
           groups.contains(where: { $0.id == id }) {
            return id
        }

        return TodoGroup.inbox.id
    }

    private func resolvedManagedReminderList() throws -> ReminderListOption {
        do {
            return try reminderStore.resolvedReminderList()
        } catch ReminderStoreError.reminderListNotFound {
            reminderListIdentifier = nil
            reminderStore.setCalendarIdentifier(nil)
            return try reminderStore.resolvedReminderList()
        }
    }

    private func slug(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let allowed = trimmed.unicodeScalars.map { scalar in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : "-"
        }
        let slug = String(allowed)
            .split(separator: "-")
            .joined(separator: "-")

        return slug.isEmpty ? UUID().uuidString : slug
    }
}
