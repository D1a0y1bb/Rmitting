import AppKit
import Foundation

enum SystemSettings {
    static func openRemindersPrivacy() {
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders",
            "x-apple.systempreferences:com.apple.preference.security?Privacy"
        ]

        for value in urls {
            guard let url = URL(string: value),
                  NSWorkspace.shared.open(url) else { continue }

            return
        }

        if let url = URL(string: "x-apple.systempreferences:") {
            NSWorkspace.shared.open(url)
        }
    }

    static func showMetadataFile() {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(AppIdentity.metadataDirectoryName, isDirectory: true)
            .appendingPathComponent("metadata.json")
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
