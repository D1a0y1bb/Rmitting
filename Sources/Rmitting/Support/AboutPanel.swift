import AppKit
import Foundation

enum AboutPanel {
    @MainActor
    static func show() {
        NSApp.orderFrontStandardAboutPanel(options: standardOptions)
    }

    static var standardOptions: [NSApplication.AboutPanelOptionKey: Any] {
        [
            .applicationName: AppIdentity.displayName,
            .applicationVersion: AppVersion.shortVersion,
            .version: AppVersion.buildVersion
        ]
    }
}

enum AppVersion {
    static var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    static var buildVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
