import Foundation
@testable import AntaTODO
import XCTest

final class LocalMetadataTests: XCTestCase {
    func testEmptyMetadataUsesDefaultValues() {
        let metadata = LocalMetadata.empty

        XCTAssertEqual(metadata.version, 1)
        XCTAssertEqual(metadata.groups, [.inbox])
        XCTAssertEqual(metadata.items, [:])
        XCTAssertEqual(metadata.archivedReminderIDs, [])
        XCTAssertEqual(metadata.deletedItems, [])
        XCTAssertEqual(metadata.preferences, .defaults)
    }

    func testLegacyJSONWithoutDeletedItemsDecodes() throws {
        let data = Data(
            """
            {
              "version": 1,
              "groups": [
                {
                  "id": "work",
                  "name": "Work"
                }
              ],
              "items": {
                "reminder-1": {
                  "groupID": "work",
                  "sortOrder": 12
                }
              },
              "archivedReminderIDs": [
                "archived-1"
              ],
              "preferences": {
                "selectedGroupID": "work",
                "showCompleted": true,
                "isPinned": false
              }
            }
            """.utf8
        )

        let metadata = try JSONDecoder.antaTODO.decode(LocalMetadata.self, from: data)

        XCTAssertEqual(metadata.version, 1)
        XCTAssertEqual(metadata.groups, [TodoGroup(id: "work", name: "Work")])
        XCTAssertEqual(metadata.items["reminder-1"], TodoItemMetadata(groupID: "work", sortOrder: 12))
        XCTAssertEqual(metadata.archivedReminderIDs, ["archived-1"])
        XCTAssertEqual(metadata.deletedItems, [])
        XCTAssertEqual(
            metadata.preferences,
            AppPreferences(
                selectedGroupID: "work",
                showCompleted: true,
                isPinned: false,
                windowFrame: nil
            )
        )
    }

    func testLegacyDeletedItemWithoutDetailsDecodes() throws {
        let data = Data(
            """
            {
              "id": "deleted-1",
              "title": "Deleted task",
              "groupID": "work",
              "sortOrder": 2,
              "wasCompleted": true,
              "deletedAt": "2026-05-21T04:00:00Z"
            }
            """.utf8
        )

        let item = try JSONDecoder.antaTODO.decode(DeletedTodoItem.self, from: data)

        XCTAssertEqual(item.id, "deleted-1")
        XCTAssertEqual(item.title, "Deleted task")
        XCTAssertNil(item.notes)
        XCTAssertEqual(item.priority, 0)
        XCTAssertNil(item.dueDate)
    }

    func testLegacyJSONWithoutTopLevelFieldsLoadsWithDefaults() throws {
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(
            """
            {
              "groups": [
                {
                  "id": "inbox",
                  "name": "Inbox"
                },
                {
                  "id": "work",
                  "name": "Work"
                }
              ],
              "items": {
                "legacy-1": {
                  "groupID": "work",
                  "sortOrder": 4
                }
              }
            }
            """.utf8
        )
        .write(to: fileURL)

        let loaded = LocalMetadataStore(fileURL: fileURL).load()

        XCTAssertEqual(loaded.version, 1)
        XCTAssertEqual(loaded.groups, [.inbox, TodoGroup(id: "work", name: "Work")])
        XCTAssertEqual(loaded.items["legacy-1"], TodoItemMetadata(groupID: "work", sortOrder: 4))
        XCTAssertNil(loaded.items["legacy-1"]?.externalID)
        XCTAssertEqual(loaded.archivedReminderIDs, [])
        XCTAssertEqual(loaded.deletedItems, [])
        XCTAssertEqual(loaded.preferences, .defaults)
    }

    func testRepairAddsInboxAndResetsMissingSelectedGroup() {
        var metadata = LocalMetadata(
            version: 1,
            groups: [TodoGroup(id: "work", name: "Work")],
            items: [:],
            archivedReminderIDs: [],
            deletedItems: [],
            preferences: AppPreferences(
                selectedGroupID: "missing",
                showCompleted: false,
                isPinned: true,
                windowFrame: nil
            )
        )

        metadata.repair()

        XCTAssertEqual(metadata.groups.first, .inbox)
        XCTAssertTrue(metadata.groups.contains(TodoGroup(id: "work", name: "Work")))
        XCTAssertEqual(metadata.preferences.selectedGroupID, TodoGroup.inbox.id)
    }

    func testRepairEmptyGroupsRestoresInboxAndSelectedGroup() {
        var metadata = LocalMetadata(
            version: 1,
            groups: [],
            items: [:],
            archivedReminderIDs: [],
            deletedItems: [],
            preferences: AppPreferences(
                selectedGroupID: "missing",
                showCompleted: true,
                isPinned: false,
                windowFrame: nil
            )
        )

        metadata.repair()

        XCTAssertEqual(metadata.groups, [.inbox])
        XCTAssertEqual(metadata.preferences.selectedGroupID, TodoGroup.inbox.id)
    }

    func testRepairLocalizesLegacyInboxName() {
        var metadata = LocalMetadata(
            version: 1,
            groups: [TodoGroup(id: TodoGroup.inbox.id, name: "Inbox")],
            items: [:],
            archivedReminderIDs: [],
            deletedItems: [],
            preferences: .defaults
        )

        metadata.repair()

        XCTAssertEqual(metadata.groups.first?.name, "收件箱")
    }

    func testCorruptMetadataFallsBackToEmptyMetadata() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AntaTODOTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory
            .appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("metadata.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{".utf8).write(to: fileURL)

        let loaded = LocalMetadataStore(fileURL: fileURL).load()

        XCTAssertEqual(loaded, .empty)
    }

    @MainActor
    func testMergeMigratesArchivedMetadataByExternalIDAndDropsOldID() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AntaTODOTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory
            .appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("metadata.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let metadata = LocalMetadata(
            version: 1,
            groups: [.inbox],
            items: [
                "old-id": TodoItemMetadata(
                    groupID: TodoGroup.inbox.id,
                    sortOrder: 7,
                    externalID: "external-id"
                )
            ],
            archivedReminderIDs: ["old-id"],
            deletedItems: [],
            preferences: .defaults
        )
        let store = LocalMetadataStore(fileURL: fileURL)
        try store.save(metadata)

        let model = TodoViewModel(
            reminderStore: ReminderStore(),
            metadataStore: store
        )
        model.merge([
            ReminderSnapshot(
                id: "new-id",
                externalID: "external-id",
                title: "Migrated",
                notes: nil,
                isCompleted: true,
                priority: 0,
                dueDate: nil,
                creationDate: nil,
                lastModifiedDate: nil
            )
        ])

        XCTAssertEqual(model.items.first?.id, "new-id")
        XCTAssertEqual(model.items.first?.groupID, TodoGroup.inbox.id)
        XCTAssertEqual(model.items.first?.sortOrder, 7)
        XCTAssertEqual(model.items.first?.isArchived, true)

        model.setShowCompleted(true)
        let persisted = store.load()
        XCTAssertNil(persisted.items["old-id"])
        XCTAssertNotNil(persisted.items["new-id"])
        XCTAssertFalse(persisted.archivedReminderIDs.contains("old-id"))
        XCTAssertTrue(persisted.archivedReminderIDs.contains("new-id"))
    }

    @MainActor
    func testMergeCreatesInboxMetadataForImportedSnapshotsAndPrunesMissingItemsOnPersist() throws {
        let workGroup = TodoGroup(id: "work", name: "Work")
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox, workGroup],
                items: [
                    "existing-id": TodoItemMetadata(
                        groupID: TodoGroup.inbox.id,
                        sortOrder: 0,
                        externalID: "existing-external"
                    ),
                    "stale-id": TodoItemMetadata(
                        groupID: workGroup.id,
                        sortOrder: 3,
                        externalID: "stale-external"
                    )
                ],
                archivedReminderIDs: ["stale-id"],
                deletedItems: [],
                preferences: AppPreferences(
                    selectedGroupID: workGroup.id,
                    showCompleted: false,
                    isPinned: true,
                    windowFrame: nil
                )
            )
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.merge([
            reminderSnapshot(
                id: "existing-id",
                externalID: "existing-external",
                title: "Existing"
            ),
            reminderSnapshot(
                id: "new-id",
                externalID: "new-external",
                title: "New"
            )
        ])

        XCTAssertEqual(Set(model.items.map(\.id)), ["existing-id", "new-id"])

        let newItem = try XCTUnwrap(model.items.first { $0.id == "new-id" })
        XCTAssertEqual(newItem.groupID, TodoGroup.inbox.id)
        XCTAssertFalse(newItem.isArchived)

        model.setShowCompleted(true)
        let persisted = store.load()

        XCTAssertNil(persisted.items["stale-id"])
        XCTAssertNotNil(persisted.items["existing-id"])
        XCTAssertEqual(persisted.items["new-id"]?.groupID, TodoGroup.inbox.id)
        XCTAssertFalse(persisted.archivedReminderIDs.contains("stale-id"))
    }

    @MainActor
    func testReminderListScopeFiltersSystemReminderLists() throws {
        let (directory, _, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.reminderLists = [
            ReminderListOption(identifier: "work-list", title: "工作", isDefault: false),
            ReminderListOption(identifier: "home-list", title: "个人", isDefault: false)
        ]
        model.merge([
            reminderSnapshot(
                id: "work-task",
                title: "Work",
                reminderListIdentifier: "work-list",
                reminderListTitle: "工作"
            ),
            reminderSnapshot(
                id: "home-task",
                title: "Home",
                reminderListIdentifier: "home-list",
                reminderListTitle: "个人"
            )
        ])

        model.setSelectedScope(.reminderList("work-list"))

        XCTAssertEqual(model.currentTitle, "工作")
        XCTAssertEqual(model.visibleItems.map(\.id), ["work-task"])
        XCTAssertEqual(model.totalCount(inReminderList: "work-list"), 1)
    }

    @MainActor
    func testMergeDoesNotCarryArchivedStateWhenMigratedReminderIsIncomplete() throws {
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [
                    "old-id": TodoItemMetadata(
                        groupID: TodoGroup.inbox.id,
                        sortOrder: 2,
                        externalID: "external-id"
                    )
                ],
                archivedReminderIDs: ["old-id"],
                deletedItems: [],
                preferences: .defaults
            )
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.merge([
            reminderSnapshot(
                id: "new-id",
                externalID: "external-id",
                title: "Reopened",
                isCompleted: false
            )
        ])

        let item = try XCTUnwrap(model.items.first)
        XCTAssertEqual(item.id, "new-id")
        XCTAssertFalse(item.isArchived)

        model.setShowCompleted(true)
        let persisted = store.load()
        XCTAssertNil(persisted.items["old-id"])
        XCTAssertNotNil(persisted.items["new-id"])
        XCTAssertFalse(persisted.archivedReminderIDs.contains("old-id"))
        XCTAssertFalse(persisted.archivedReminderIDs.contains("new-id"))
    }

    @MainActor
    func testArchiveTodoAndRestoreArchivedUpdateVisibleItemsAndMetadata() throws {
        let (directory, store, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.merge([
            reminderSnapshot(id: "task-1", title: "Task 1"),
            reminderSnapshot(id: "task-2", title: "Task 2")
        ])

        XCTAssertEqual(model.visibleItems.map(\.id), ["task-1", "task-2"])

        model.archiveTodo(id: "task-1")

        XCTAssertTrue(try XCTUnwrap(model.items.first { $0.id == "task-1" }).isArchived)
        XCTAssertEqual(model.visibleItems.map(\.id), ["task-2"])
        XCTAssertTrue(store.load().archivedReminderIDs.contains("task-1"))

        model.setSelectedScope(.archived)
        XCTAssertEqual(model.visibleItems.map(\.id), ["task-1"])

        model.restoreArchived(id: "task-1")

        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "task-1" }).isArchived)
        XCTAssertFalse(store.load().archivedReminderIDs.contains("task-1"))

        model.setSelectedScope(.group(TodoGroup.inbox.id))
        XCTAssertEqual(model.visibleItems.map(\.id), ["task-1", "task-2"])
    }

    @MainActor
    func testArchiveCompletedInSelectedGroupOnlyArchivesMatchingCompletedItems() throws {
        let workGroup = TodoGroup(id: "work", name: "Work")
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox, workGroup],
                items: [
                    "inbox-done": TodoItemMetadata(groupID: TodoGroup.inbox.id, sortOrder: 0),
                    "work-done": TodoItemMetadata(groupID: workGroup.id, sortOrder: 0),
                    "work-open": TodoItemMetadata(groupID: workGroup.id, sortOrder: 1)
                ],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: AppPreferences(
                    selectedGroupID: workGroup.id,
                    showCompleted: true,
                    isPinned: true,
                    windowFrame: nil
                )
            )
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.merge([
            reminderSnapshot(id: "inbox-done", title: "Inbox done", isCompleted: true),
            reminderSnapshot(id: "work-done", title: "Work done", isCompleted: true),
            reminderSnapshot(id: "work-open", title: "Work open")
        ])
        model.archiveCompletedInSelectedGroup()

        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "inbox-done" }).isArchived)
        XCTAssertTrue(try XCTUnwrap(model.items.first { $0.id == "work-done" }).isArchived)
        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "work-open" }).isArchived)
        XCTAssertEqual(store.load().archivedReminderIDs, ["work-done"])

        model.setSelectedScope(.archived)
        XCTAssertEqual(model.visibleItems.map(\.id), ["work-done"])
    }

    @MainActor
    func testShowCompletedFiltersGroupAndAllScopesButCompletedScopeIgnoresFilter() throws {
        let (directory, store, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.merge([
            reminderSnapshot(id: "open-id", title: "Open"),
            reminderSnapshot(id: "done-id", title: "Done", isCompleted: true)
        ])

        XCTAssertEqual(model.visibleItems.map(\.id), ["open-id"])

        model.setShowCompleted(true)
        XCTAssertEqual(model.visibleItems.map(\.id), ["open-id", "done-id"])
        XCTAssertTrue(store.load().preferences.showCompleted)

        model.setSelectedScope(.all)
        XCTAssertEqual(model.visibleItems.map(\.id), ["open-id", "done-id"])

        model.setShowCompleted(false)
        XCTAssertEqual(model.visibleItems.map(\.id), ["open-id"])

        model.setSelectedScope(.completed)
        XCTAssertEqual(model.visibleItems.map(\.id), ["done-id"])
        XCTAssertFalse(store.load().preferences.showCompleted)
    }

    @MainActor
    func testCurrentShareTextUsesSelectedScopeItems() throws {
        let (directory, _, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.merge([
            reminderSnapshot(id: "open-id", title: "Open"),
            reminderSnapshot(id: "done-id", title: "Done", isCompleted: true)
        ])
        model.setShowCompleted(true)

        XCTAssertEqual(
            model.currentShareText,
            """
            收件箱

            - [ ] Open
            - [x] Done
            """
        )

        model.setSelectedScope(.completed)

        XCTAssertEqual(
            model.currentShareText,
            """
            完成

            - [x] Done
            """
        )
    }

    func testStoreSavesAndLoadsMetadata() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AntaTODOTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory
            .appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("metadata.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let store = LocalMetadataStore(fileURL: fileURL)
        let metadata = LocalMetadata(
            version: 1,
            groups: [TodoGroup(id: "work", name: "Work")],
            items: [
                "reminder-1": TodoItemMetadata(groupID: "work", sortOrder: 1)
            ],
            archivedReminderIDs: ["archived-1"],
            deletedItems: [
                DeletedTodoItem(
                    id: "deleted-1",
                    title: "Deleted task",
                    notes: "Keep local details",
                    groupID: "work",
                    sortOrder: 2,
                    wasCompleted: true,
                    priority: 5,
                    dueDate: Date(timeIntervalSince1970: 3600),
                    deletedAt: Date(timeIntervalSince1970: 0)
                )
            ],
            preferences: AppPreferences(
                selectedGroupID: "work",
                showCompleted: true,
                isPinned: false,
                windowFrame: WindowFrame(x: 10, y: 20, width: 800, height: 600),
                reminderListIdentifier: "calendar-1"
            )
        )

        try store.save(metadata)
        let loaded = store.load()

        var expected = metadata
        expected.repair()
        XCTAssertEqual(loaded, expected)
    }

    private func temporaryMetadataFileURL() -> (directory: URL, fileURL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AntaTODOTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory
            .appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("metadata.json")

        return (directory, fileURL)
    }

    @MainActor
    private func makeModel(
        metadata: LocalMetadata
    ) throws -> (directory: URL, store: LocalMetadataStore, model: TodoViewModel) {
        let (directory, fileURL) = temporaryMetadataFileURL()
        let store = LocalMetadataStore(fileURL: fileURL)
        try store.save(metadata)

        return (
            directory,
            store,
            TodoViewModel(
                reminderStore: ReminderStore(),
                metadataStore: store
            )
        )
    }

    private func reminderSnapshot(
        id: String,
        externalID: String? = nil,
        title: String? = nil,
        isCompleted: Bool = false,
        priority: Int = 0,
        dueDate: Date? = nil,
        creationDate: Date? = nil,
        lastModifiedDate: Date? = nil,
        reminderListIdentifier: String? = nil,
        reminderListTitle: String? = nil
    ) -> ReminderSnapshot {
        ReminderSnapshot(
            id: id,
            externalID: externalID,
            title: title ?? id,
            notes: nil,
            isCompleted: isCompleted,
            priority: priority,
            dueDate: dueDate,
            creationDate: creationDate,
            lastModifiedDate: lastModifiedDate,
            reminderListIdentifier: reminderListIdentifier,
            reminderListTitle: reminderListTitle
        )
    }
}
