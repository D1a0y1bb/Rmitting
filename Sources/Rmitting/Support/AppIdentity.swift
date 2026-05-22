import Foundation

enum AppIdentity {
    static let displayName = "Rmitting"
    static let bundleIdentifier = "com.local.Rmitting"
    static let metadataDirectoryName = "Rmitting"
    static let defaultReminderListName = "Rmitting"
    static let windowIdentifier = "Rmitting.main"
    static let minimumSystemVersion = "26.0"

    static var metadataDirectoryURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(metadataDirectoryName, isDirectory: true)
    }

    static var metadataFileURL: URL {
        metadataDirectoryURL.appendingPathComponent("metadata.json")
    }
}
