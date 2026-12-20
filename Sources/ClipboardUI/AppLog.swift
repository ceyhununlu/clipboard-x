import ClipboardCore
import Foundation
import os

/// Unified-log channels (`make logs`).
///
/// The system redacts interpolated strings to `<private>` unless they are
/// marked `privacy: .public`. Mark what is needed to debug — versions,
/// shortcut names, error descriptions — and never clipboard contents: no log
/// line may include what the user copied.
enum AppLog {
    static let subsystem = Bundle.main.bundleIdentifier ?? "com.ceyhununlu.clipboardx"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let clipboard = Logger(subsystem: subsystem, category: "clipboard")
    static let hotkeys = Logger(subsystem: subsystem, category: "hotkeys")
    static let panel = Logger(subsystem: subsystem, category: "panel")
    static let permissions = Logger(subsystem: subsystem, category: "permissions")
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    /// False under `swift run`, where there is no surrounding .app bundle.
    static var isBundled: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    /// Sparkle needs a feed to check. The dev copy ships without one so it is
    /// never replaced by a release build.
    static var hasUpdateFeed: Bool {
        Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") is String
    }

    /// The Application Support folder name. Only the dev copy overrides it.
    static var storageDirectoryName: String {
        let custom = Bundle.main.object(forInfoDictionaryKey: "ClipboardXStorageDirectory") as? String
        return custom.flatMap { $0.isEmpty ? nil : $0 } ?? AppPaths.directoryName
    }
}
