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
        NSWorkspace.shared.activateFileViewerSelecting([AppIdentity.metadataFileURL])
    }

    static func openRemindersApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            NSWorkspace.shared.openApplication(
                at: url,
                configuration: NSWorkspace.OpenConfiguration(),
                completionHandler: nil
            )
        }
    }

    static func copyMetadataPathToPasteboard() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(AppIdentity.metadataFileURL.path, forType: .string)
    }
}
