import Foundation

enum AppIdentity {
    static let displayName = "Rmitting"
    static let bundleIdentifier = "com.local.Rmitting"
    static let previousDisplayName = "AntaTODO"
    static let metadataDirectoryName = "Rmitting"
    static let previousMetadataDirectoryNames = ["AntaTODO"]
    static let defaultReminderListName = "Rmitting"
    static let previousReminderListNames = ["AntaTODO"]
    static let windowIdentifier = "Rmitting.main"
    static let minimumSystemVersion = "26.0"

    static var metadataDirectoryURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(metadataDirectoryName, isDirectory: true)
    }

    static var metadataFileURL: URL {
        metadataDirectoryURL.appendingPathComponent("metadata.json")
    }

    static var legacyMetadataFileURLs: [URL] {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return previousMetadataDirectoryNames.map { directoryName in
            baseURL
                .appendingPathComponent(directoryName, isDirectory: true)
                .appendingPathComponent("metadata.json")
        }
    }
}
