import EventKit
import Foundation

@MainActor
protocol ReminderStoring: AnyObject {
    func requestAccess() async -> ReminderAccessState
    func currentAuthorizationState() -> ReminderAccessState
    func setCalendarIdentifier(_ identifier: String?)
    func resolvedReminderList() throws -> ReminderListOption
    func availableReminderLists() throws -> [ReminderListOption]
    func fetchReminders() async throws -> [ReminderSnapshot]
    func createReminder(
        title: String,
        isCompleted: Bool,
        notes: String?,
        priority: Int,
        dueDate: Date?,
        location: String?,
        calendarIdentifier: String?
    ) throws -> ReminderSnapshot
    func updateTitle(id: String, title: String) throws
    func updateCompletion(id: String, isCompleted: Bool) throws
    func updateNotes(id: String, notes: String?) throws
    func updatePriority(id: String, priority: Int) throws
    func updateDueDate(id: String, dueDate: Date?) throws
    func updateDetails(id: String, notes: String?, priority: Int, dueDate: Date?, location: String?) throws
    func moveReminder(id: String, toCalendarIdentifier calendarIdentifier: String?) throws -> ReminderSnapshot
    func deleteReminder(id: String) throws
}

@MainActor
final class ReminderStore {
    private let eventStore: EKEventStore
    private let authorizationStatusProvider: () -> EKAuthorizationStatus
    private let requestFullAccessToReminders: (@escaping @Sendable (Bool, Error?) -> Void) -> Void
    private let delayedAccessCheckDelayNanoseconds: UInt64
    private let canReadReminderCalendarsAfterPromptOverride: (() -> Bool)?
    private let defaultCalendarName = AppIdentity.defaultReminderListName
    private var configuredCalendarIdentifier: String?
    private var cachedCalendarIdentifier: String?

    init(
        calendarIdentifier: String? = nil,
        eventStore: EKEventStore = EKEventStore(),
        authorizationStatus: @escaping () -> EKAuthorizationStatus = {
            EKEventStore.authorizationStatus(for: .reminder)
        },
        requestFullAccessToReminders: ((@escaping @Sendable (Bool, Error?) -> Void) -> Void)? = nil,
        delayedAccessCheckDelayNanoseconds: UInt64 = 2_000_000_000,
        canReadReminderCalendarsAfterPrompt: (() -> Bool)? = nil
    ) {
        self.eventStore = eventStore
        self.authorizationStatusProvider = authorizationStatus
        self.requestFullAccessToReminders = requestFullAccessToReminders ?? { completion in
            eventStore.requestFullAccessToReminders(completion: completion)
        }
        self.delayedAccessCheckDelayNanoseconds = delayedAccessCheckDelayNanoseconds
        self.canReadReminderCalendarsAfterPromptOverride = canReadReminderCalendarsAfterPrompt

        let normalizedIdentifier = Self.normalizedCalendarIdentifier(calendarIdentifier)
        self.configuredCalendarIdentifier = normalizedIdentifier
        self.cachedCalendarIdentifier = normalizedIdentifier
    }

    func requestAccess() async -> ReminderAccessState {
        switch authorizationState() {
        case .notDetermined:
            return await requestFullAccess()
        case .fullAccess:
            return .granted
        case .writeOnly:
            let requestedState = await requestFullAccess()
            return requestedState == .denied ? currentAuthorizationState() : requestedState
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .failed("系统返回了未知的提醒事项授权状态")
        }
    }

    func currentAuthorizationState() -> ReminderAccessState {
        Self.reminderAccessState(from: authorizationState())
    }

    private func authorizationState() -> EKAuthorizationStatus {
        authorizationStatusProvider()
    }

    nonisolated private static func reminderAccessState(from authorizationStatus: EKAuthorizationStatus) -> ReminderAccessState {
        switch authorizationStatus {
        case .notDetermined:
            return .unknown
        case .fullAccess:
            return .granted
        case .writeOnly:
            return .writeOnly
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .failed("系统返回了未知的提醒事项授权状态")
        }
    }

    func setCalendarIdentifier(_ identifier: String?) {
        let normalizedIdentifier = Self.normalizedCalendarIdentifier(identifier)
        guard configuredCalendarIdentifier != normalizedIdentifier else { return }

        configuredCalendarIdentifier = normalizedIdentifier
        cachedCalendarIdentifier = normalizedIdentifier
    }

    func resolvedReminderList() throws -> ReminderListOption {
        eventStore.refreshSourcesIfNecessary()
        let calendar = try ensureReminderCalendar()
        return ReminderListOption(
            identifier: calendar.calendarIdentifier,
            title: calendar.title,
            isDefault: true
        )
    }

    func availableReminderLists() throws -> [ReminderListOption] {
        eventStore.refreshSourcesIfNecessary()
        let defaultCalendar = try ensureReminderCalendar()
        let calendars = writableReminderCalendars()

        return calendars
            .map { calendar in
                ReminderListOption(
                    identifier: calendar.calendarIdentifier,
                    title: calendar.title,
                    isDefault: calendar.calendarIdentifier == defaultCalendar.calendarIdentifier
                )
            }
            .sorted { lhs, rhs in
                if lhs.isDefault != rhs.isDefault {
                    return lhs.isDefault
                }

                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
    }

    func fetchReminders() async throws -> [ReminderSnapshot] {
        eventStore.refreshSourcesIfNecessary()
        let calendars = writableReminderCalendars()
        guard !calendars.isEmpty else {
            throw ReminderStoreError.noReminderSource
        }

        let predicate = eventStore.predicateForReminders(in: calendars)

        return try await withCheckedThrowingContinuation { continuation in
            _ = eventStore.fetchReminders(matching: predicate) { reminders in
                guard let reminders else {
                    continuation.resume(throwing: ReminderStoreError.remindersFetchFailed)
                    return
                }

                let snapshots = reminders.map(Self.makeSnapshot)
                continuation.resume(returning: snapshots)
            }
        }
    }

    func createReminder(
        title: String,
        isCompleted: Bool = false,
        notes: String? = nil,
        priority: Int = 0,
        dueDate: Date? = nil,
        location: String? = nil,
        calendarIdentifier: String? = nil
    ) throws -> ReminderSnapshot {
        let calendar = try destinationCalendar(withIdentifier: calendarIdentifier)
        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = title
        reminder.isCompleted = isCompleted
        reminder.notes = normalizedNotes(notes)
        reminder.priority = try Self.eventKitPriority(from: priority)
        reminder.dueDateComponents = Self.dueDateComponents(from: dueDate)
        reminder.location = normalizedLocation(location)
        reminder.calendar = calendar
        try eventStore.save(reminder, commit: true)
        return Self.makeSnapshot(from: reminder)
    }

    func updateTitle(id: String, title: String) throws {
        let reminder = try reminderInAccessibleCalendar(with: id)
        reminder.title = title
        try eventStore.save(reminder, commit: true)
    }

    func updateCompletion(id: String, isCompleted: Bool) throws {
        let reminder = try reminderInAccessibleCalendar(with: id)
        reminder.isCompleted = isCompleted
        try eventStore.save(reminder, commit: true)
    }

    func updateDetails(id: String, notes: String?, priority: Int, dueDate: Date?, location: String?) throws {
        let reminder = try reminderInAccessibleCalendar(with: id)
        reminder.notes = normalizedNotes(notes)
        reminder.priority = try Self.eventKitPriority(from: priority)
        reminder.dueDateComponents = Self.dueDateComponents(from: dueDate)
        reminder.location = normalizedLocation(location)
        try eventStore.save(reminder, commit: true)
    }

    func moveReminder(id: String, toCalendarIdentifier calendarIdentifier: String?) throws -> ReminderSnapshot {
        let reminder = try reminderInAccessibleCalendar(with: id)
        reminder.calendar = try destinationCalendar(withIdentifier: calendarIdentifier)
        try eventStore.save(reminder, commit: true)
        return Self.makeSnapshot(from: reminder)
    }

    func updateNotes(id: String, notes: String?) throws {
        let reminder = try reminderInAccessibleCalendar(with: id)
        reminder.notes = normalizedNotes(notes)
        try eventStore.save(reminder, commit: true)
    }

    func updatePriority(id: String, priority: Int) throws {
        let reminder = try reminderInAccessibleCalendar(with: id)
        reminder.priority = try Self.eventKitPriority(from: priority)
        try eventStore.save(reminder, commit: true)
    }

    func updateDueDate(id: String, dueDate: Date?) throws {
        let reminder = try reminderInAccessibleCalendar(with: id)
        reminder.dueDateComponents = Self.dueDateComponents(from: dueDate)
        try eventStore.save(reminder, commit: true)
    }

    func deleteReminder(id: String) throws {
        let reminder = try reminderInAccessibleCalendar(with: id)
        try eventStore.remove(reminder, commit: true)
    }

    private func requestFullAccess() async -> ReminderAccessState {
        await withCheckedContinuation { continuation in
            let resumeBox = ReminderAccessResumeBox(continuation)

            requestFullAccessToReminders { granted, error in
                if let error {
                    resumeBox.resume(.failed(error.localizedDescription))
                } else {
                    resumeBox.resume(granted ? .granted : .denied)
                }
            }

            Task { @MainActor [weak self] in
                guard let delay = self?.delayedAccessCheckDelayNanoseconds else { return }
                try? await Task.sleep(nanoseconds: delay)
                guard let self else { return }

                let currentState = currentAuthorizationState()
                if currentState != .unknown {
                    resumeBox.resume(currentState)
                    return
                }

                if canReadReminderCalendarsAfterPrompt() {
                    resumeBox.resume(.granted)
                    return
                }
            }
        }
    }

    private func canReadReminderCalendarsAfterPrompt() -> Bool {
        if let canReadReminderCalendarsAfterPromptOverride {
            return canReadReminderCalendarsAfterPromptOverride()
        }

        eventStore.refreshSourcesIfNecessary()
        return !writableReminderCalendars().isEmpty
    }

    private func ensureReminderCalendar() throws -> EKCalendar {
        if let configuredCalendarIdentifier {
            guard let calendar = reminderCalendar(withIdentifier: configuredCalendarIdentifier) else {
                throw ReminderStoreError.reminderListNotFound
            }

            cachedCalendarIdentifier = calendar.calendarIdentifier
            return calendar
        }

        if let cachedCalendarIdentifier,
           let calendar = reminderCalendar(withIdentifier: cachedCalendarIdentifier) {
            return calendar
        }

        if let existingCalendar = existingManagedCalendar() {
            cachedCalendarIdentifier = existingCalendar.calendarIdentifier
            return existingCalendar
        }

        let candidateSources = reminderSources()
        var lastError: Error?

        for source in candidateSources {
            let calendar = EKCalendar(for: .reminder, eventStore: eventStore)
            calendar.title = defaultCalendarName
            calendar.source = source

            do {
                try eventStore.saveCalendar(calendar, commit: true)
                cachedCalendarIdentifier = calendar.calendarIdentifier
                return calendar
            } catch {
                lastError = error
            }
        }

        if let lastError {
            throw lastError
        }

        throw ReminderStoreError.noReminderSource
    }

    private func reminderCalendar(withIdentifier identifier: String) -> EKCalendar? {
        guard let calendar = eventStore.calendar(withIdentifier: identifier),
              isWritableReminderCalendar(calendar) else {
            return nil
        }

        return eventStore.calendars(for: .reminder).first {
            $0.calendarIdentifier == calendar.calendarIdentifier
        }
    }

    private func writableReminderCalendars() -> [EKCalendar] {
        eventStore
            .calendars(for: .reminder)
            .filter(isWritableReminderCalendar)
            .sorted { lhs, rhs in
                lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
    }

    private func existingManagedCalendar() -> EKCalendar? {
        return eventStore
            .calendars(for: .reminder)
            .first { calendar in
                calendar.title == defaultCalendarName && isWritableReminderCalendar(calendar)
            }
    }

    private func destinationCalendar(withIdentifier identifier: String?) throws -> EKCalendar {
        guard let identifier = Self.normalizedCalendarIdentifier(identifier) else {
            return try ensureReminderCalendar()
        }

        guard let calendar = reminderCalendar(withIdentifier: identifier) else {
            throw ReminderStoreError.reminderListNotFound
        }

        return calendar
    }

    private func isWritableReminderCalendar(_ calendar: EKCalendar) -> Bool {
        guard calendar.allowsContentModifications else { return false }

        switch calendar.type {
        case .calDAV, .local, .exchange, .subscription:
            return true
        default:
            return false
        }
    }

    private func reminderSources() -> [EKSource] {
        var sources: [EKSource] = []

        if let defaultSource = eventStore.defaultCalendarForNewReminders()?.source {
            sources.append(defaultSource)
        }

        for source in eventStore.sources where !sources.contains(where: { $0.sourceIdentifier == source.sourceIdentifier }) {
            sources.append(source)
        }

        return sources
    }

    private func reminder(with id: String) throws -> EKReminder {
        guard let reminder = eventStore.calendarItem(withIdentifier: id) as? EKReminder else {
            throw ReminderStoreError.reminderNotFound
        }

        return reminder
    }

    private func reminderInAccessibleCalendar(with id: String) throws -> EKReminder {
        let reminder = try reminder(with: id)

        guard isWritableReminderCalendar(reminder.calendar),
              eventStore.calendars(for: .reminder).contains(where: {
                  $0.calendarIdentifier == reminder.calendar.calendarIdentifier
              }) else {
            throw ReminderStoreError.reminderNotInCurrentList
        }

        return reminder
    }

    private func normalizedNotes(_ notes: String?) -> String? {
        let trimmed = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == true ? nil : trimmed
    }

    private func normalizedLocation(_ location: String?) -> String? {
        let trimmed = location?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == true ? nil : trimmed
    }

    nonisolated private static func normalizedCalendarIdentifier(_ identifier: String?) -> String? {
        let trimmed = identifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == true ? nil : trimmed
    }

    nonisolated private static func eventKitPriority(from priority: Int) throws -> Int {
        guard (0...9).contains(priority) else {
            throw ReminderStoreError.invalidPriority
        }

        return priority
    }

    nonisolated private static func dueDateComponents(from dueDate: Date?) -> DateComponents? {
        guard let dueDate else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        var components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: dueDate
        )
        components.calendar = calendar
        components.timeZone = .autoupdatingCurrent
        return components
    }

    nonisolated private static func date(from components: DateComponents?) -> Date? {
        guard var components else { return nil }

        if components.calendar == nil {
            components.calendar = Calendar(identifier: .gregorian)
        }

        return components.date
    }

    nonisolated private static func makeSnapshot(from reminder: EKReminder) -> ReminderSnapshot {
        ReminderSnapshot(
            id: reminder.calendarItemIdentifier,
            externalID: reminder.calendarItemExternalIdentifier,
            title: reminder.title ?? "",
            notes: reminder.notes,
            isCompleted: reminder.isCompleted,
            priority: Int(reminder.priority),
            dueDate: date(from: reminder.dueDateComponents),
            location: reminder.location,
            completionDate: reminder.completionDate,
            creationDate: reminder.creationDate,
            lastModifiedDate: reminder.lastModifiedDate,
            reminderListIdentifier: reminder.calendar.calendarIdentifier,
            reminderListTitle: reminder.calendar.title
        )
    }
}

private final class ReminderAccessResumeBox: @unchecked Sendable {
    private let lock = NSLock()
    private var didResume = false
    private let continuation: CheckedContinuation<ReminderAccessState, Never>

    init(_ continuation: CheckedContinuation<ReminderAccessState, Never>) {
        self.continuation = continuation
    }

    func resume(_ state: ReminderAccessState) {
        lock.lock()
        defer { lock.unlock() }

        guard !didResume else { return }
        didResume = true
        continuation.resume(returning: state)
    }
}

extension ReminderStore: ReminderStoring {}

enum ReminderStoreError: LocalizedError {
    case noReminderSource
    case reminderListNotFound
    case reminderNotFound
    case reminderNotInCurrentList
    case remindersFetchFailed
    case invalidPriority

    var errorDescription: String? {
        switch self {
        case .noReminderSource:
            "没有找到可用的提醒事项账户"
        case .reminderListNotFound:
            "配置的提醒事项列表不存在，可能已在系统提醒事项里删除"
        case .reminderNotFound:
            "提醒事项不存在，可能已在系统提醒事项里删除"
        case .reminderNotInCurrentList:
            "这个提醒事项不在可访问的系统列表里，请刷新后再操作"
        case .remindersFetchFailed:
            "系统提醒事项返回了空结果，请稍后刷新"
        case .invalidPriority:
            "提醒事项优先级只能是 0 到 9"
        }
    }
}
