import Foundation
#if SWIFT_PACKAGE
@testable import Rmitting
#else
@testable import RmittingCore
#endif
import XCTest

final class LocalMetadataTests: XCTestCase {
    func testDefaultSidebarLayoutPolicyRestoresNearNativeCompactWidth() {
        let policy = MainWindowLayoutPolicy()

        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 719,
                sidebarCollapsed: true,
                autoCollapsedSidebar: true
            ),
            .keep
        )
        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 720,
                sidebarCollapsed: true,
                autoCollapsedSidebar: true
            ),
            .restore
        )
    }

    func testDefaultSidebarLayoutPolicyCollapsesBelowCompactWidth() {
        let policy = MainWindowLayoutPolicy()

        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 680,
                sidebarCollapsed: false,
                autoCollapsedSidebar: false
            ),
            .collapse
        )
        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 681,
                sidebarCollapsed: false,
                autoCollapsedSidebar: false
            ),
            .keep
        )
    }

    func testSidebarLayoutPolicyCollapsesVisibleSidebarInNarrowWindow() {
        let policy = MainWindowLayoutPolicy(collapseWidth: 820, restoreWidth: 940)

        let action = policy.sidebarAction(
            windowWidth: 720,
            sidebarCollapsed: false,
            autoCollapsedSidebar: false
        )

        XCTAssertEqual(action, .collapse)
    }

    func testSidebarLayoutPolicyRestoresOnlyAutoCollapsedSidebar() {
        let policy = MainWindowLayoutPolicy(collapseWidth: 820, restoreWidth: 940)

        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 980,
                sidebarCollapsed: true,
                autoCollapsedSidebar: true
            ),
            .restore
        )
        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 980,
                sidebarCollapsed: true,
                autoCollapsedSidebar: false
            ),
            .keep
        )
    }

    func testSidebarLayoutPolicyKeepsManualCompactExpansionUntilRestoreWidth() {
        let policy = MainWindowLayoutPolicy(collapseWidth: 820, restoreWidth: 940)

        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 760,
                sidebarCollapsed: false,
                autoCollapsedSidebar: false,
                manuallyExpandedSidebarInCompactWidth: true
            ),
            .keep
        )
        XCTAssertEqual(
            policy.sidebarAction(
                windowWidth: 900,
                sidebarCollapsed: false,
                autoCollapsedSidebar: false,
                manuallyExpandedSidebarInCompactWidth: true
            ),
            .keep
        )
    }

    func testAboutPanelDoesNotFreezeResolvedApplicationIcon() {
        XCTAssertNil(AboutPanel.standardOptions[.applicationIcon])
    }

    func testIconDocumentKeepsAdaptiveGlassLayer() throws {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let iconURL = projectRoot
            .appendingPathComponent("Rmitting.icon", isDirectory: true)
            .appendingPathComponent("icon.json")
        let data = try Data(contentsOf: iconURL)
        let icon = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let groups = try XCTUnwrap(icon["groups"] as? [[String: Any]])
        let firstGroup = try XCTUnwrap(groups.first)
        let layers = try XCTUnwrap(firstGroup["layers"] as? [[String: Any]])
        let firstLayer = try XCTUnwrap(layers.first)
        let imageName = try XCTUnwrap(firstLayer["image-name"] as? String)

        XCTAssertEqual(firstLayer["fill"] as? String, "automatic")
        XCTAssertEqual(firstLayer["glass"] as? Bool, true)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: projectRoot
                    .appendingPathComponent("Rmitting.icon", isDirectory: true)
                    .appendingPathComponent("Assets", isDirectory: true)
                    .appendingPathComponent(imageName)
                    .path
            )
        )
    }

    func testXcodeUnitTestsRunWithoutApplicationHost() {
        XCTAssertNotEqual(Bundle.main.bundleIdentifier, AppIdentity.bundleIdentifier)
        XCTAssertNotEqual(Bundle.main.bundleURL.pathExtension, "app")
    }

    func testEmptyMetadataUsesDefaultValues() {
        let metadata = LocalMetadata.empty

        XCTAssertEqual(metadata.version, 1)
        XCTAssertEqual(metadata.groups, [TodoGroup(id: "inbox", name: "临时汇总")])
        XCTAssertEqual(metadata.sections, [])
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

        let metadata = try JSONDecoder.rmitting.decode(LocalMetadata.self, from: data)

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

        let item = try JSONDecoder.rmitting.decode(DeletedTodoItem.self, from: data)

        XCTAssertEqual(item.id, "deleted-1")
        XCTAssertEqual(item.title, "Deleted task")
        XCTAssertNil(item.externalID)
        XCTAssertNil(item.notes)
        XCTAssertEqual(item.priority, 0)
        XCTAssertNil(item.dueDate)
        XCTAssertNil(item.location)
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

        let loaded = try LocalMetadataStore(fileURL: fileURL).load()

        XCTAssertEqual(loaded.version, 1)
        XCTAssertEqual(loaded.groups, [TodoGroup(id: "inbox", name: "临时汇总"), TodoGroup(id: "work", name: "Work")])
        XCTAssertEqual(loaded.sections, [])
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
        for legacyName in ["Inbox", "收件箱", "Rmitting", ""] {
            var metadata = LocalMetadata(
                version: 1,
                groups: [TodoGroup(id: TodoGroup.inbox.id, name: legacyName)],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: .defaults
            )

            metadata.repair()

            XCTAssertEqual(metadata.groups.first?.name, "临时汇总")
        }
    }

    @MainActor
    func testSidebarReminderListsExposeAppleReminderLists() throws {
        let (directory, _, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.reminderLists = [
            ReminderListOption(identifier: nil, title: "系统默认", isDefault: true),
            ReminderListOption(identifier: "apple", title: "提醒事项", isDefault: false)
        ]

        XCTAssertEqual(
            model.sidebarReminderLists,
            [ReminderListOption(identifier: "apple", title: "提醒事项", isDefault: false)]
        )
    }

    @MainActor
    func testLoadReminderListsUsesExistingAppleListsWithoutResolvingManagedList() throws {
        let reminderStore = TestReminderStore()
        reminderStore.availableLists = [
            ReminderListOption(identifier: "apple", title: "提醒事项", isDefault: false),
            ReminderListOption(identifier: "work", title: "工作", isDefault: false)
        ]
        let (directory, _, model) = try makeModel(metadata: .empty, reminderStore: reminderStore)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.loadReminderLists()

        XCTAssertEqual(reminderStore.resolvedReminderListCallCount, 0)
        XCTAssertNil(model.reminderListIdentifier)
        XCTAssertTrue(model.reminderLists.contains(ReminderListOption(identifier: nil, title: "系统默认", isDefault: true)))
        XCTAssertEqual(Set(model.sidebarReminderLists.map(\.title)), ["提醒事项", "工作"])
    }

    func testRepairDropsInvalidAndDuplicateSections() {
        var metadata = LocalMetadata(
            version: 1,
            groups: [.inbox],
            sections: [
                TodoSection(id: "section-1", scopeID: "group:inbox", name: "第一分区", sortOrder: 0),
                TodoSection(id: "section-1", scopeID: "group:inbox", name: "重复分区", sortOrder: 1),
                TodoSection(id: "", scopeID: "group:inbox", name: "无 ID", sortOrder: 2),
                TodoSection(id: "section-2", scopeID: "", name: "无范围", sortOrder: 3),
                TodoSection(id: "section-3", scopeID: "group:inbox", name: " ", sortOrder: 4)
            ],
            items: [:],
            archivedReminderIDs: [],
            deletedItems: [],
            preferences: .defaults
        )

        metadata.repair()

        XCTAssertEqual(
            metadata.sections,
            [TodoSection(id: "section-1", scopeID: "group:inbox", name: "第一分区", sortOrder: 0)]
        )
    }

    func testCorruptMetadataLoadThrowsAndPreservesFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RmittingTests-\(UUID().uuidString)", isDirectory: true)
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
        let corruptData = Data("{".utf8)
        try corruptData.write(to: fileURL)

        let store = LocalMetadataStore(fileURL: fileURL)

        XCTAssertThrowsError(try store.load())
        XCTAssertEqual(try Data(contentsOf: fileURL), corruptData)
    }

    @MainActor
    func testMergeMigratesArchivedMetadataByExternalIDAndDropsOldID() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RmittingTests-\(UUID().uuidString)", isDirectory: true)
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
            reminderStore: TestReminderStore(),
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
        let persisted = try store.load()
        XCTAssertNil(persisted.items["old-id"])
        XCTAssertNotNil(persisted.items["new-id"])
        XCTAssertFalse(persisted.archivedReminderIDs.contains("old-id"))
        XCTAssertTrue(persisted.archivedReminderIDs.contains("new-id"))
    }

    @MainActor
    func testRefreshKeepsLocalMetadataWhenReminderIsMissingOnce() async throws {
        let workGroup = TodoGroup(id: "work", name: "Work")
        let reminderStore = TestReminderStore()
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
                    "missing-once-id": TodoItemMetadata(
                        groupID: workGroup.id,
                        sortOrder: 3,
                        externalID: "missing-once-external"
                    )
                ],
                archivedReminderIDs: ["missing-once-id"],
                deletedItems: [],
                preferences: AppPreferences(
                    selectedGroupID: workGroup.id,
                    showCompleted: false,
                    isPinned: true,
                    windowFrame: nil
                )
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        reminderStore.reminders = [
            reminderSnapshot(
                id: "existing-id",
                externalID: "existing-external",
                title: "Existing"
            )
        ]

        await model.refresh()

        let persisted = try store.load()
        XCTAssertNotNil(persisted.items["missing-once-id"])
        XCTAssertTrue(persisted.archivedReminderIDs.contains("missing-once-id"))
    }

    @MainActor
    func testMergeCreatesInboxMetadataForImportedSnapshotsAndKeepsMissingItemsOnPersist() throws {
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
        let persisted = try store.load()

        XCTAssertEqual(persisted.items["stale-id"]?.groupID, workGroup.id)
        XCTAssertNotNil(persisted.items["existing-id"])
        XCTAssertEqual(persisted.items["new-id"]?.groupID, TodoGroup.inbox.id)
        XCTAssertTrue(persisted.archivedReminderIDs.contains("stale-id"))
    }

    @MainActor
    func testRepeatedMissingReminderKeepsMetadataForLaterReturn() throws {
        let workGroup = TodoGroup(id: "work", name: "Work")
        let section = TodoSection(id: "section-1", scopeID: "group:work", name: "Later", sortOrder: 0)
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox, workGroup],
                sections: [section],
                items: [
                    "existing-id": TodoItemMetadata(
                        groupID: TodoGroup.inbox.id,
                        sortOrder: 0,
                        externalID: "existing-external"
                    ),
                    "missing-id": TodoItemMetadata(
                        groupID: workGroup.id,
                        sectionID: section.id,
                        sortOrder: 3,
                        externalID: "missing-external"
                    )
                ],
                archivedReminderIDs: ["missing-id"],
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

        let existing = reminderSnapshot(id: "existing-id", externalID: "existing-external", title: "Existing")
        model.merge([existing])
        model.merge([existing])
        model.merge([
            existing,
            reminderSnapshot(
                id: "missing-id",
                externalID: "missing-external",
                title: "Returned",
                isCompleted: true
            )
        ])
        model.setShowCompleted(false)

        let returned = try XCTUnwrap(model.items.first { $0.id == "missing-id" })
        XCTAssertEqual(returned.groupID, workGroup.id)
        XCTAssertEqual(returned.sectionID, section.id)
        XCTAssertEqual(returned.sortOrder, 3)
        XCTAssertTrue(returned.isArchived)

        let persisted = try store.load()
        XCTAssertEqual(persisted.items["missing-id"]?.groupID, workGroup.id)
        XCTAssertEqual(persisted.items["missing-id"]?.sectionID, section.id)
        XCTAssertTrue(persisted.archivedReminderIDs.contains("missing-id"))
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
        let persisted = try store.load()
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
        XCTAssertTrue(try store.load().archivedReminderIDs.contains("task-1"))

        model.setSelectedScope(.archived)
        XCTAssertEqual(model.visibleItems.map(\.id), ["task-1"])

        model.restoreArchived(id: "task-1")

        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "task-1" }).isArchived)
        XCTAssertFalse(try store.load().archivedReminderIDs.contains("task-1"))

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
        XCTAssertEqual(try store.load().archivedReminderIDs, ["work-done"])

        model.setSelectedScope(.archived)
        XCTAssertEqual(model.visibleItems.map(\.id), ["work-done"])
    }

    @MainActor
    func testArchiveCompletedInSelectedGroupCanLimitToOlderCompletionDate() throws {
        let cutoff = Date(timeIntervalSince1970: 1_700_000_000)
        let oldCompletionDate = cutoff.addingTimeInterval(-60 * 60 * 24)
        let recentCompletionDate = cutoff.addingTimeInterval(60 * 60 * 24)
        let (directory, store, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.merge([
            reminderSnapshot(id: "old-done", title: "Old done", isCompleted: true, completionDate: oldCompletionDate),
            reminderSnapshot(id: "recent-done", title: "Recent done", isCompleted: true, completionDate: recentCompletionDate),
            reminderSnapshot(id: "missing-date-done", title: "Missing completion date", isCompleted: true),
            reminderSnapshot(id: "open", title: "Open", completionDate: oldCompletionDate)
        ])

        model.archiveCompletedInSelectedGroup(olderThan: cutoff)

        XCTAssertTrue(try XCTUnwrap(model.items.first { $0.id == "old-done" }).isArchived)
        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "recent-done" }).isArchived)
        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "missing-date-done" }).isArchived)
        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "open" }).isArchived)
        XCTAssertEqual(try store.load().archivedReminderIDs, ["old-done"])
    }

    @MainActor
    func testSectionsPersistAndMoveItemsLocally() throws {
        let (directory, store, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.addSection(named: "新分区")
        let section = try XCTUnwrap(model.currentSections.first)

        model.merge([
            reminderSnapshot(id: "task-1", title: "Task 1"),
            reminderSnapshot(id: "task-2", title: "Task 2")
        ])
        model.moveTodo(id: "task-1", toSection: section.id)

        XCTAssertEqual(try XCTUnwrap(model.items.first { $0.id == "task-1" }).sectionID, section.id)
        XCTAssertNil(try XCTUnwrap(model.items.first { $0.id == "task-2" }).sectionID)

        let persisted = try store.load()
        XCTAssertEqual(persisted.sections, [section])
        XCTAssertEqual(persisted.items["task-1"]?.sectionID, section.id)

        model.deleteSection(id: section.id)

        XCTAssertEqual(model.currentSections, [])
        XCTAssertNil(try XCTUnwrap(model.items.first { $0.id == "task-1" }).sectionID)
        XCTAssertNil(try store.load().items["task-1"]?.sectionID)
    }

    @MainActor
    func testAddTodoInSectionPersistsSectionID() async throws {
        let reminderStore = TestReminderStore()
        let (directory, store, model) = try makeModel(metadata: .empty, reminderStore: reminderStore)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.addSection(named: "新分区")
        let section = try XCTUnwrap(model.currentSections.first)

        let didCreate = await model.addTodo(title: "分区里的待办", sectionID: section.id)

        XCTAssertTrue(didCreate)
        XCTAssertEqual(reminderStore.reminders.map(\.title), ["分区里的待办"])
        let createdID = try XCTUnwrap(reminderStore.reminders.first?.id)
        XCTAssertEqual(try store.load().items[createdID]?.sectionID, section.id)
        XCTAssertEqual(model.items.first?.sectionID, section.id)
    }

    @MainActor
    func testAddTodoPersistsReminderDetails() async throws {
        let reminderStore = TestReminderStore()
        let dueDate = Date(timeIntervalSince1970: 1_800)
        let (directory, _, model) = try makeModel(metadata: .empty, reminderStore: reminderStore)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted

        let didCreate = await model.addTodo(
            title: "带详情的待办",
            sectionID: nil,
            notes: "备注\n标签：hub",
            priority: 1,
            dueDate: dueDate,
            location: "办公室"
        )

        let created = try XCTUnwrap(reminderStore.reminders.first)
        XCTAssertTrue(didCreate)
        XCTAssertEqual(created.notes, "备注\n标签：hub")
        XCTAssertEqual(created.priority, 1)
        XCTAssertEqual(created.dueDate, dueDate)
        XCTAssertEqual(created.location, "办公室")
    }

    @MainActor
    func testAddTodoRollsBackCreatedReminderWhenMetadataCannotBeSaved() async throws {
        let reminderStore = TestReminderStore()
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let store = LocalMetadataStore(fileURL: fileURL)
        try store.save(.empty)
        let model = TodoViewModel(reminderStore: reminderStore, metadataStore: store)
        model.accessState = .granted

        let metadataDirectory = fileURL.deletingLastPathComponent()
        try FileManager.default.removeItem(at: metadataDirectory)
        try Data("not a directory".utf8).write(to: metadataDirectory)

        let didCreate = await model.addTodo(title: "不会留下重复项", sectionID: nil)

        XCTAssertFalse(didCreate)
        XCTAssertEqual(reminderStore.deletedReminderIDs, ["created-1"])
        XCTAssertEqual(reminderStore.reminders, [])
        XCTAssertEqual(model.items, [])
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testRenameSectionUsesUniqueNameInSameScope() throws {
        let first = TodoSection(id: "section-1", scopeID: "group:inbox", name: "今天", sortOrder: 0)
        let second = TodoSection(id: "section-2", scopeID: "group:inbox", name: "明天", sortOrder: 1)
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                sections: [first, second],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: .defaults
            )
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.renameSection(id: second.id, to: first.name)

        XCTAssertEqual(model.currentSections.map(\.name), ["今天", "今天 2"])
        XCTAssertEqual(try store.load().sections.map(\.name), ["今天", "今天 2"])
    }

    @MainActor
    func testRestoreDeletedPreservesReminderListSectionAndCalendar() async throws {
        let reminderStore = TestReminderStore()
        let section = TodoSection(id: "section-work", scopeID: "reminderList:work-list", name: "新分区", sortOrder: 0)
        let deletedItem = DeletedTodoItem(
            id: "deleted-1",
            title: "恢复到分区",
            notes: nil,
            groupID: TodoGroup.inbox.id,
            sectionID: section.id,
            sortOrder: 0,
            wasCompleted: false,
            priority: 0,
            dueDate: nil,
            location: "办公室",
            deletedAt: Date(timeIntervalSince1970: 0),
            reminderListIdentifier: "work-list",
            reminderListTitle: "工作"
        )
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                sections: [section],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.reminderLists = [ReminderListOption(identifier: "work-list", title: "工作", isDefault: true)]

        await model.restoreDeleted(deletedItem)

        let created = try XCTUnwrap(reminderStore.reminders.first)
        let metadata = try store.load()
        XCTAssertEqual(created.title, "恢复到分区")
        XCTAssertEqual(created.reminderListIdentifier, "work-list")
        XCTAssertEqual(created.location, "办公室")
        XCTAssertEqual(metadata.items[created.id]?.sectionID, section.id)
        XCTAssertEqual(metadata.deletedItems, [])
    }

    @MainActor
    func testRestoreDeletedUsesExistingSystemReminderWhenDeleteWasPending() async throws {
        let reminderStore = TestReminderStore()
        let deletedItem = DeletedTodoItem(
            id: "task-1",
            externalID: "external-task-1",
            title: "恢复现有提醒事项",
            notes: "Keep",
            groupID: TodoGroup.inbox.id,
            sortOrder: 3,
            wasCompleted: false,
            priority: 5,
            dueDate: nil,
            deletedAt: Date(timeIntervalSince1970: 0),
            reminderListIdentifier: "personal-list",
            reminderListTitle: "个人"
        )
        reminderStore.reminders = [
            reminderSnapshot(
                id: "task-1",
                externalID: "external-task-1",
                title: "恢复现有提醒事项",
                reminderListIdentifier: "personal-list",
                reminderListTitle: "个人"
            )
        ]
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted

        await model.restoreDeleted(deletedItem)

        XCTAssertEqual(reminderStore.reminders.map(\.id), ["task-1"])
        XCTAssertEqual(model.deletedItems, [])
        XCTAssertEqual(model.items.map(\.id), ["task-1"])
        XCTAssertEqual(try store.load().items["task-1"]?.externalID, "external-task-1")
        XCTAssertEqual(try store.load().deletedItems, [])
    }

    @MainActor
    func testRestoreDeletedRollsBackCreatedReminderWhenMetadataCannotBeSaved() async throws {
        let reminderStore = TestReminderStore()
        let deletedItem = DeletedTodoItem(
            id: "deleted-1",
            title: "恢复失败不重复",
            notes: "Keep",
            groupID: TodoGroup.inbox.id,
            sortOrder: 0,
            wasCompleted: false,
            priority: 0,
            dueDate: nil,
            deletedAt: Date(timeIntervalSince1970: 0)
        )
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let store = LocalMetadataStore(fileURL: fileURL)
        try store.save(
            LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            )
        )
        let model = TodoViewModel(reminderStore: reminderStore, metadataStore: store)
        model.accessState = .granted

        let metadataDirectory = fileURL.deletingLastPathComponent()
        try FileManager.default.removeItem(at: metadataDirectory)
        try Data("not a directory".utf8).write(to: metadataDirectory)

        await model.restoreDeleted(deletedItem)

        XCTAssertEqual(reminderStore.deletedReminderIDs, ["created-1"])
        XCTAssertEqual(reminderStore.reminders, [])
        XCTAssertEqual(model.deletedItems, [deletedItem])
        XCTAssertNil(model.items.first { $0.title == deletedItem.title })
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testDeleteTodoDoesNotDeleteReminderWhenDeletedMetadataCannotBeSaved() async throws {
        let reminderStore = TestReminderStore()
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let store = LocalMetadataStore(fileURL: fileURL)
        try store.save(
            LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [
                    "task-1": TodoItemMetadata(groupID: TodoGroup.inbox.id, sortOrder: 0)
                ],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: .defaults
            )
        )

        reminderStore.reminders = [
            ReminderSnapshot(
                id: "task-1",
                externalID: "external-task-1",
                title: "Keep me",
                notes: "Keep local details",
                isCompleted: false,
                priority: 3,
                dueDate: Date(timeIntervalSince1970: 3_600),
                creationDate: nil,
                lastModifiedDate: nil,
                reminderListIdentifier: "personal-list",
                reminderListTitle: "个人"
            )
        ]
        let model = TodoViewModel(reminderStore: reminderStore, metadataStore: store)
        model.accessState = .granted
        model.merge(reminderStore.reminders)

        let metadataDirectory = fileURL.deletingLastPathComponent()
        try FileManager.default.removeItem(at: metadataDirectory)
        try Data("not a directory".utf8).write(to: metadataDirectory)

        await model.deleteTodo(id: "task-1")

        XCTAssertEqual(reminderStore.deletedReminderIDs, [])
        XCTAssertEqual(reminderStore.reminders.map(\.title), ["Keep me"])
        XCTAssertEqual(reminderStore.reminders.first?.reminderListIdentifier, "personal-list")
        XCTAssertEqual(reminderStore.reminders.first?.notes, "Keep local details")
        XCTAssertEqual(model.deletedItems, [])
        XCTAssertEqual(model.items.map(\.title), ["Keep me"])
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testRefreshDeletesPendingRecentlyDeletedReminderWithoutReimportingIt() async throws {
        let reminderStore = TestReminderStore()
        let deletedItem = DeletedTodoItem(
            id: "task-1",
            externalID: "external-task-1",
            title: "Already deleted locally",
            notes: nil,
            groupID: TodoGroup.inbox.id,
            sortOrder: 0,
            wasCompleted: false,
            priority: 0,
            dueDate: nil,
            deletedAt: Date(timeIntervalSince1970: 0),
            reminderListIdentifier: "personal-list",
            reminderListTitle: "个人"
        )
        reminderStore.reminders = [
            ReminderSnapshot(
                id: "task-1",
                externalID: "external-task-1",
                title: "Already deleted locally",
                notes: nil,
                isCompleted: false,
                priority: 0,
                dueDate: nil,
                creationDate: nil,
                lastModifiedDate: nil,
                reminderListIdentifier: "personal-list",
                reminderListTitle: "个人"
            )
        ]
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        await model.refresh()

        XCTAssertEqual(reminderStore.deletedReminderIDs, ["task-1"])
        XCTAssertEqual(model.items, [])
        XCTAssertEqual(model.deletedItems, [deletedItem])
        XCTAssertEqual(try store.load().deletedItems, [deletedItem])
    }

    @MainActor
    func testRefreshDeletesPendingRecentlyDeletedReminderWhenCalendarItemIdentifierChanges() async throws {
        let reminderStore = TestReminderStore()
        let deletedItem = DeletedTodoItem(
            id: "old-task-id",
            externalID: "external-task-1",
            title: "Already deleted locally",
            notes: nil,
            groupID: TodoGroup.inbox.id,
            sortOrder: 0,
            wasCompleted: false,
            priority: 0,
            dueDate: nil,
            deletedAt: Date(timeIntervalSince1970: 0),
            reminderListIdentifier: "personal-list",
            reminderListTitle: "个人"
        )
        reminderStore.reminders = [
            ReminderSnapshot(
                id: "new-task-id",
                externalID: "external-task-1",
                title: "Already deleted locally",
                notes: nil,
                isCompleted: false,
                priority: 0,
                dueDate: nil,
                creationDate: nil,
                lastModifiedDate: nil,
                reminderListIdentifier: "personal-list",
                reminderListTitle: "个人"
            )
        ]
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        await model.refresh()

        XCTAssertEqual(reminderStore.deletedReminderIDs, ["new-task-id"])
        XCTAssertEqual(model.items, [])
        XCTAssertEqual(model.deletedItems, [deletedItem])
        XCTAssertEqual(try store.load().deletedItems, [deletedItem])
    }

    @MainActor
    func testRefreshDropsFetchedSnapshotsWhenAccessIsRevokedDuringFetch() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.reminders = [
            reminderSnapshot(id: "task-1", title: "Should stay hidden")
        ]
        let (directory, store, model) = try makeModel(metadata: .empty, reminderStore: reminderStore)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        reminderStore.onFetchReminders = {
            model.accessState = .denied
        }

        await model.refresh()

        XCTAssertEqual(model.accessState, .denied)
        XCTAssertEqual(model.items, [])
        XCTAssertEqual(try store.load().items, [:])
    }

    @MainActor
    func testRefreshRestoresPendingRecentlyDeletedReminderWhenSystemDeleteFails() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.deleteError = TestReminderStoreError.deleteFailed
        let deletedItem = DeletedTodoItem(
            id: "old-task-id",
            externalID: "external-task-1",
            title: "Still exists",
            notes: nil,
            groupID: TodoGroup.inbox.id,
            sectionID: nil,
            sortOrder: 7,
            wasCompleted: false,
            priority: 0,
            dueDate: nil,
            deletedAt: Date(timeIntervalSince1970: 0),
            reminderListIdentifier: "personal-list",
            reminderListTitle: "个人"
        )
        reminderStore.reminders = [
            reminderSnapshot(
                id: "new-task-id",
                externalID: "external-task-1",
                title: "Still exists",
                reminderListIdentifier: "personal-list",
                reminderListTitle: "个人"
            )
        ]
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        await model.refresh()

        XCTAssertEqual(reminderStore.deletedReminderIDs, [])
        XCTAssertEqual(model.items.map(\.id), ["new-task-id"])
        XCTAssertEqual(model.deletedItems, [])
        XCTAssertEqual(try store.load().deletedItems, [])
        XCTAssertEqual(try store.load().items["new-task-id"]?.externalID, "external-task-1")
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testDeleteTodoRestoresLocalMetadataWhenReminderDeleteFails() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.reminders = [reminderSnapshot(id: "task-1", title: "Keep me")]
        reminderStore.deleteError = TestReminderStoreError.deleteFailed

        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [
                    "task-1": TodoItemMetadata(groupID: TodoGroup.inbox.id, sortOrder: 0)
                ],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.merge(reminderStore.reminders)

        await model.deleteTodo(id: "task-1")

        let persisted = try store.load()
        XCTAssertEqual(reminderStore.reminders.map(\.id), ["task-1"])
        XCTAssertEqual(model.items.map(\.id), ["task-1"])
        XCTAssertEqual(model.deletedItems, [])
        XCTAssertNotNil(persisted.items["task-1"])
        XCTAssertEqual(persisted.deletedItems, [])
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testDeleteTodoKeepsPendingDeletionWhenSystemDeleteFailsAndRollbackCannotBeSaved() async throws {
        let reminderStore = TestReminderStore()
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let store = LocalMetadataStore(fileURL: fileURL)
        try store.save(
            LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [
                    "task-1": TodoItemMetadata(groupID: TodoGroup.inbox.id, sortOrder: 0, externalID: "external-task-1")
                ],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: .defaults
            )
        )

        reminderStore.reminders = [
            reminderSnapshot(id: "task-1", externalID: "external-task-1", title: "Keep pending")
        ]
        reminderStore.onDeleteAttempt = {
            let metadataDirectory = fileURL.deletingLastPathComponent()
            try? FileManager.default.removeItem(at: metadataDirectory)
            try? Data("not a directory".utf8).write(to: metadataDirectory)
        }
        reminderStore.deleteError = TestReminderStoreError.deleteFailed

        let model = TodoViewModel(reminderStore: reminderStore, metadataStore: store)
        model.accessState = .granted
        model.merge(reminderStore.reminders)

        await model.deleteTodo(id: "task-1")

        XCTAssertEqual(reminderStore.deletedReminderIDs, [])
        XCTAssertEqual(model.items, [])
        XCTAssertEqual(model.deletedItems.map(\.id), ["task-1"])
        XCTAssertEqual(model.deletedItems.first?.externalID, "external-task-1")
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testMoveTodoToReminderListUpdatesSystemListAndRefreshesMetadata() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.reminders = [
            reminderSnapshot(
                id: "task-1",
                title: "Move me",
                reminderListIdentifier: "inbox-list",
                reminderListTitle: "收件箱"
            )
        ]
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                sections: [
                    TodoSection(id: "old-list-section", scopeID: "reminderList:inbox-list", name: "旧列表分区", sortOrder: 0)
                ],
                items: [
                    "task-1": TodoItemMetadata(
                        groupID: TodoGroup.inbox.id,
                        sectionID: "old-list-section",
                        sortOrder: 0
                    )
                ],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.reminderLists = [
            ReminderListOption(identifier: "inbox-list", title: "收件箱", isDefault: true),
            ReminderListOption(identifier: "work-list", title: "工作", isDefault: false)
        ]
        model.merge(reminderStore.reminders)

        let didMove = await model.moveTodo(id: "task-1", toReminderList: "work-list")

        XCTAssertTrue(didMove)
        XCTAssertEqual(reminderStore.reminders.first?.reminderListIdentifier, "work-list")
        XCTAssertEqual(model.items.first?.reminderListIdentifier, "work-list")
        XCTAssertNil(model.items.first?.sectionID)
        XCTAssertNil(try store.load().items["task-1"]?.sectionID)
    }

    @MainActor
    func testMoveTodoToReminderListRollsBackWhenSystemMoveFails() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.reminders = [
            reminderSnapshot(
                id: "task-1",
                title: "Move me",
                reminderListIdentifier: "inbox-list",
                reminderListTitle: "收件箱"
            )
        ]
        reminderStore.moveError = TestReminderStoreError.updateFailed
        let (directory, _, model) = try makeModel(metadata: .empty, reminderStore: reminderStore)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.reminderLists = [
            ReminderListOption(identifier: "inbox-list", title: "收件箱", isDefault: true),
            ReminderListOption(identifier: "work-list", title: "工作", isDefault: false)
        ]
        model.merge(reminderStore.reminders)

        let didMove = await model.moveTodo(id: "task-1", toReminderList: "work-list")

        XCTAssertFalse(didMove)
        XCTAssertEqual(reminderStore.reminders.first?.reminderListIdentifier, "inbox-list")
        XCTAssertEqual(model.items.first?.reminderListIdentifier, "inbox-list")
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testArchiveTodoRollsBackWhenMetadataPersistenceIsBlocked() throws {
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{".utf8).write(to: fileURL)
        let model = TodoViewModel(
            reminderStore: TestReminderStore(),
            metadataStore: LocalMetadataStore(fileURL: fileURL)
        )
        model.merge([reminderSnapshot(id: "task-1", title: "Keep visible")])

        model.archiveTodo(id: "task-1")

        XCTAssertFalse(try XCTUnwrap(model.items.first { $0.id == "task-1" }).isArchived)
        XCTAssertEqual(model.visibleItems.map(\.id), ["task-1"])
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testRecentlyDeletedMutationsRollBackWhenMetadataPersistenceIsBlocked() throws {
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{".utf8).write(to: fileURL)
        let model = TodoViewModel(
            reminderStore: TestReminderStore(),
            metadataStore: LocalMetadataStore(fileURL: fileURL)
        )
        let deletedItem = DeletedTodoItem(
            id: "deleted-1",
            title: "Keep deleted",
            groupID: TodoGroup.inbox.id,
            sortOrder: 0,
            wasCompleted: false,
            deletedAt: Date(timeIntervalSince1970: 0)
        )
        model.deletedItems = [deletedItem]

        model.removeDeletedPermanently(id: deletedItem.id)
        XCTAssertEqual(model.deletedItems, [deletedItem])
        XCTAssertNotNil(model.errorMessage)

        model.errorMessage = nil
        model.emptyRecentlyDeleted()
        XCTAssertEqual(model.deletedItems, [deletedItem])
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testRemoveDeletedPermanentlyKeepsPendingItemWhenSystemDeleteFails() throws {
        let reminderStore = TestReminderStore()
        reminderStore.deleteError = TestReminderStoreError.deleteFailed
        let deletedItem = DeletedTodoItem(
            id: "task-1",
            title: "Still in system",
            groupID: TodoGroup.inbox.id,
            sortOrder: 0,
            wasCompleted: false,
            deletedAt: Date(timeIntervalSince1970: 0)
        )
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.removeDeletedPermanently(id: deletedItem.id)

        XCTAssertEqual(model.deletedItems, [deletedItem])
        XCTAssertEqual(try store.load().deletedItems, [deletedItem])
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testEmptyRecentlyDeletedKeepsPendingItemsWhenSystemDeleteFails() throws {
        let reminderStore = TestReminderStore()
        reminderStore.deleteError = TestReminderStoreError.deleteFailed
        let deletedItem = DeletedTodoItem(
            id: "task-1",
            title: "Still in system",
            groupID: TodoGroup.inbox.id,
            sortOrder: 0,
            wasCompleted: false,
            deletedAt: Date(timeIntervalSince1970: 0)
        )
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [:],
                archivedReminderIDs: [],
                deletedItems: [deletedItem],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.emptyRecentlyDeleted()

        XCTAssertEqual(model.deletedItems, [deletedItem])
        XCTAssertEqual(try store.load().deletedItems, [deletedItem])
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testLocalMetadataMutationsRollBackWhenMetadataPersistenceIsBlocked() throws {
        let (directory, fileURL) = temporaryMetadataFileURL()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{".utf8).write(to: fileURL)
        let model = TodoViewModel(
            reminderStore: TestReminderStore(),
            metadataStore: LocalMetadataStore(fileURL: fileURL)
        )
        let workGroup = TodoGroup(id: "work", name: "工作")
        model.groups = [.inbox, workGroup]
        model.merge([reminderSnapshot(id: "task-1", title: "Keep in inbox")])

        model.moveTodo(id: "task-1", toGroup: workGroup.id)
        XCTAssertEqual(model.items.first?.groupID, TodoGroup.inbox.id)

        model.newGroupName = "新清单"
        model.addGroup()
        XCTAssertEqual(model.groups, [.inbox, workGroup])
        XCTAssertEqual(model.newGroupName, "新清单")

        model.addSection(named: "新分区")
        XCTAssertEqual(model.sections, [])

        model.setShowCompleted(true)
        XCTAssertFalse(model.showCompleted)

        model.setSelectedScope(.all)
        XCTAssertEqual(model.selectedScope, .group(TodoGroup.inbox.id))
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testRenameTodoRestoresTitleWhenReminderUpdateFails() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.reminders = [reminderSnapshot(id: "task-1", title: "Original")]
        reminderStore.updateTitleError = TestReminderStoreError.updateFailed
        let (directory, _, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [
                    "task-1": TodoItemMetadata(groupID: TodoGroup.inbox.id, sortOrder: 0)
                ],
                archivedReminderIDs: [],
                deletedItems: [],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.merge(reminderStore.reminders)

        let didRename = await model.renameTodo(id: "task-1", title: "Changed")

        XCTAssertFalse(didRename)
        XCTAssertEqual(model.items.first?.title, "Original")
        XCTAssertEqual(reminderStore.reminders.first?.title, "Original")
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testUncompletingArchivedTodoRestoresArchiveWhenReminderUpdateFails() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.reminders = [reminderSnapshot(id: "task-1", title: "Done", isCompleted: true)]
        reminderStore.updateCompletionError = TestReminderStoreError.updateFailed
        let (directory, store, model) = try makeModel(
            metadata: LocalMetadata(
                version: 1,
                groups: [.inbox],
                items: [
                    "task-1": TodoItemMetadata(groupID: TodoGroup.inbox.id, sortOrder: 0)
                ],
                archivedReminderIDs: ["task-1"],
                deletedItems: [],
                preferences: .defaults
            ),
            reminderStore: reminderStore
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.merge(reminderStore.reminders)

        await model.setCompleted(id: "task-1", isCompleted: false)

        let item = try XCTUnwrap(model.items.first { $0.id == "task-1" })
        XCTAssertTrue(item.isCompleted)
        XCTAssertTrue(item.isArchived)
        XCTAssertTrue(try store.load().archivedReminderIDs.contains("task-1"))
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testSettingsPreferencesPersistFromViewModel() throws {
        let reminderStore = TestReminderStore()
        let (directory, store, model) = try makeModel(metadata: .empty, reminderStore: reminderStore)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.reminderLists = [ReminderListOption(identifier: "work-list", title: "工作", isDefault: true)]

        model.setDefaultReminderList(identifier: "work-list")
        model.setAllDayNotificationEnabled(false)
        model.setAllDayNotificationTime(hour: 25, minute: -4)
        model.setAllDayRemindersBecomeOverdueNextDay(false)
        model.setBadgeIncludesTodayDue(true)
        model.setManualTimeZoneEnabled(true)
        model.setAssignmentNotificationsMuted(true)
        model.setAddReminderSuggestionsEnabled(false)
        model.setShoppingAutoLanguageEnabled(false)
        model.setShoppingLanguageIdentifier("zh-Hans")
        model.resetShoppingCategoryLearning()

        let preferences = try store.load().preferences
        XCTAssertEqual(preferences.reminderListIdentifier, "work-list")
        XCTAssertFalse(preferences.allDayNotificationEnabled)
        XCTAssertEqual(preferences.allDayNotificationHour, 23)
        XCTAssertEqual(preferences.allDayNotificationMinute, 0)
        XCTAssertFalse(preferences.allDayRemindersBecomeOverdueNextDay)
        XCTAssertTrue(preferences.badgeIncludesTodayDue)
        XCTAssertTrue(preferences.manualTimeZoneEnabled)
        XCTAssertTrue(preferences.assignmentNotificationsMuted)
        XCTAssertFalse(preferences.addReminderSuggestionsEnabled)
        XCTAssertFalse(preferences.shoppingAutoLanguageEnabled)
        XCTAssertEqual(preferences.shoppingLanguageIdentifier, "zh-Hans")
        XCTAssertNotNil(preferences.shoppingCategoryLearningResetAt)
    }

    @MainActor
    func testRefreshAccessStateLoadsRemindersAfterExternalPermissionGrant() async throws {
        let reminderStore = TestReminderStore()
        reminderStore.accessState = .denied
        reminderStore.reminders = [reminderSnapshot(id: "task-1", title: "Allowed")]
        let (directory, _, model) = try makeModel(metadata: .empty, reminderStore: reminderStore)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .denied
        reminderStore.accessState = .granted

        await model.refreshAccessState()

        XCTAssertEqual(model.accessState, .granted)
        XCTAssertEqual(model.items.map(\.title), ["Allowed"])
    }

    @MainActor
    func testReminderStoreUsesDelayedAccessProbeBeforeFullAccessCallback() async {
        var calendarProbeCount = 0
        let store = ReminderStore(
            authorizationStatus: { .notDetermined },
            requestFullAccessToReminders: { completion in
                Task {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    completion(true, nil)
                }
            },
            delayedAccessCheckDelayNanoseconds: 1_000_000,
            canReadReminderCalendarsAfterPrompt: {
                calendarProbeCount += 1
                return true
            }
        )

        let state = await store.requestAccess()

        XCTAssertEqual(state, .granted)
        XCTAssertEqual(calendarProbeCount, 1)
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
        XCTAssertTrue(try store.load().preferences.showCompleted)

        model.setSelectedScope(.all)
        XCTAssertEqual(model.visibleItems.map(\.id), ["open-id", "done-id"])

        model.setShowCompleted(false)
        XCTAssertEqual(model.visibleItems.map(\.id), ["open-id"])

        model.setSelectedScope(.completed)
        XCTAssertEqual(model.visibleItems.map(\.id), ["done-id"])
        XCTAssertFalse(try store.load().preferences.showCompleted)
    }

    @MainActor
    func testSmartScopesFilterTodayPlannedFlaggedAndUrgentItems() throws {
        let (directory, _, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: Date()) ?? Date()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
        model.merge([
            reminderSnapshot(id: "today-id", title: "Today", dueDate: today),
            reminderSnapshot(id: "planned-id", title: "Planned", dueDate: tomorrow),
            reminderSnapshot(id: "flagged-id", title: "Flagged", priority: 1),
            reminderSnapshot(id: "done-today-id", title: "Done Today", isCompleted: true, dueDate: today)
        ])

        XCTAssertEqual(model.todayCount, 1)
        XCTAssertEqual(model.plannedCount, 2)
        XCTAssertEqual(model.flaggedCount, 1)
        XCTAssertEqual(model.urgentCount, 1)

        model.setSelectedScope(.today)
        XCTAssertEqual(model.visibleItems.map(\.id), ["today-id"])
        model.setShowCompleted(true)
        XCTAssertEqual(model.visibleItems.map(\.id), ["today-id", "done-today-id"])

        model.setSelectedScope(.planned)
        XCTAssertEqual(model.visibleItems.map(\.id), ["today-id", "planned-id", "done-today-id"])

        model.setSelectedScope(.flagged)
        XCTAssertEqual(model.visibleItems.map(\.id), ["flagged-id"])

        model.setSelectedScope(.urgent)
        XCTAssertEqual(model.visibleItems.map(\.id), ["today-id"])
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
            临时汇总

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
            .appendingPathComponent("RmittingTests-\(UUID().uuidString)", isDirectory: true)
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
                    externalID: "external-deleted-1",
                    title: "Deleted task",
                    notes: "Keep local details",
                    groupID: "work",
                    sortOrder: 2,
                    wasCompleted: true,
                    priority: 5,
                    dueDate: Date(timeIntervalSince1970: 3600),
                    location: "办公室",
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
        let loaded = try store.load()

        var expected = metadata
        expected.repair()
        XCTAssertEqual(loaded, expected)
    }

    @MainActor
    func testAddTodoCommandDoesNotMoveSelectionWhenCurrentScopeCannotAddTodos() async throws {
        let (directory, _, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.setSelectedScope(.completed)

        await model.addTodoOrFocusComposer()

        XCTAssertEqual(model.selectedScope, .completed)
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testAddTodoCommandDoesNotFocusHiddenComposerWhileSearching() async throws {
        let (directory, _, model) = try makeModel(metadata: .empty)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        model.accessState = .granted
        model.setSelectedScope(.group(TodoGroup.inbox.id))
        model.searchText = "existing"
        let previousToken = model.newTodoFocusToken

        await model.addTodoOrFocusComposer()

        XCTAssertFalse(model.canStartTodoCreationInCurrentContext)
        XCTAssertEqual(model.newTodoFocusToken, previousToken)
        XCTAssertEqual(model.errorMessage, "清除搜索后再添加待办")
    }

    private func temporaryMetadataFileURL() -> (directory: URL, fileURL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RmittingTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory
            .appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("metadata.json")

        return (directory, fileURL)
    }

    @MainActor
    private func makeModel(
        metadata: LocalMetadata,
        reminderStore: (any ReminderStoring)? = nil
    ) throws -> (directory: URL, store: LocalMetadataStore, model: TodoViewModel) {
        let (directory, fileURL) = temporaryMetadataFileURL()
        let store = LocalMetadataStore(fileURL: fileURL)
        try store.save(metadata)

        return (
            directory,
            store,
            TodoViewModel(
                reminderStore: reminderStore ?? TestReminderStore(),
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
        location: String? = nil,
        completionDate: Date? = nil,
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
            location: location,
            completionDate: completionDate,
            creationDate: creationDate,
            lastModifiedDate: lastModifiedDate,
            reminderListIdentifier: reminderListIdentifier,
            reminderListTitle: reminderListTitle
        )
    }

    private enum TestReminderStoreError: Error {
        case deleteFailed
        case updateFailed
    }

    @MainActor
    private final class TestReminderStore: ReminderStoring {
        var accessState: ReminderAccessState = .granted
        var reminders: [ReminderSnapshot] = []
        var deletedReminderIDs: [String] = []
        var deleteError: Error?
        var updateTitleError: Error?
        var updateCompletionError: Error?
        var updateNotesError: Error?
        var updatePriorityError: Error?
        var updateDueDateError: Error?
        var updateDetailsError: Error?
        var moveError: Error?
        var onDeleteAttempt: (() -> Void)?
        var onFetchReminders: (() -> Void)?
        var availableLists: [ReminderListOption]?
        var resolvedReminderListCallCount = 0
        private var calendarIdentifier: String?

        func requestAccess() async -> ReminderAccessState {
            accessState
        }

        func currentAuthorizationState() -> ReminderAccessState {
            accessState
        }

        func setCalendarIdentifier(_ identifier: String?) {
            calendarIdentifier = identifier
        }

        func resolvedReminderList() throws -> ReminderListOption {
            resolvedReminderListCallCount += 1
            return ReminderListOption(identifier: calendarIdentifier, title: AppIdentity.defaultReminderListName, isDefault: true)
        }

        func availableReminderLists() throws -> [ReminderListOption] {
            if let availableLists {
                return availableLists
            }

            return [try resolvedReminderList()]
        }

        func fetchReminders() async throws -> [ReminderSnapshot] {
            onFetchReminders?()
            return reminders
        }

        func createReminder(
            title: String,
            isCompleted: Bool,
            notes: String?,
            priority: Int,
            dueDate: Date?,
            location: String?,
            calendarIdentifier: String?
        ) throws -> ReminderSnapshot {
            let snapshot = ReminderSnapshot(
                id: "created-\(reminders.count + 1)",
                externalID: "external-\(reminders.count + 1)",
                title: title,
                notes: notes,
                isCompleted: isCompleted,
                priority: priority,
                dueDate: dueDate,
                location: location,
                creationDate: nil,
                lastModifiedDate: nil,
                reminderListIdentifier: calendarIdentifier,
                reminderListTitle: AppIdentity.defaultReminderListName
            )
            reminders.append(snapshot)
            return snapshot
        }

        func updateTitle(id: String, title: String) throws {
            if let updateTitleError {
                throw updateTitleError
            }

            updateReminder(id: id) { reminder in
                reminder.title = title
            }
        }

        func updateCompletion(id: String, isCompleted: Bool) throws {
            if let updateCompletionError {
                throw updateCompletionError
            }

            updateReminder(id: id) { reminder in
                reminder.isCompleted = isCompleted
                reminder.completionDate = isCompleted ? Date() : nil
            }
        }

        func updateNotes(id: String, notes: String?) throws {
            if let updateNotesError {
                throw updateNotesError
            }

            updateReminder(id: id) { reminder in
                reminder.notes = notes
            }
        }

        func updatePriority(id: String, priority: Int) throws {
            if let updatePriorityError {
                throw updatePriorityError
            }

            updateReminder(id: id) { reminder in
                reminder.priority = priority
            }
        }

        func updateDueDate(id: String, dueDate: Date?) throws {
            if let updateDueDateError {
                throw updateDueDateError
            }

            updateReminder(id: id) { reminder in
                reminder.dueDate = dueDate
            }
        }

        func updateDetails(id: String, notes: String?, priority: Int, dueDate: Date?, location: String?) throws {
            if let updateDetailsError {
                throw updateDetailsError
            }

            updateReminder(id: id) { reminder in
                reminder.notes = notes
                reminder.priority = priority
                reminder.dueDate = dueDate
                reminder.location = location
            }
        }

        func moveReminder(id: String, toCalendarIdentifier calendarIdentifier: String?) throws -> ReminderSnapshot {
            if let moveError {
                throw moveError
            }

            guard let index = reminders.firstIndex(where: { $0.id == id }) else {
                throw TestReminderStoreError.updateFailed
            }

            reminders[index].reminderListIdentifier = calendarIdentifier
            reminders[index].reminderListTitle = calendarIdentifier.map { "\($0)-title" }
            return reminders[index]
        }

        func deleteReminder(id: String) throws {
            onDeleteAttempt?()

            if let deleteError {
                throw deleteError
            }

            deletedReminderIDs.append(id)
            reminders.removeAll { $0.id == id }
        }

        private func updateReminder(id: String, update: (inout ReminderSnapshot) -> Void) {
            guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }

            update(&reminders[index])
        }
    }
}
