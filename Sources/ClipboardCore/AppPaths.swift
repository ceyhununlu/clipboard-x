import Foundation

/// Where ClipboardX keeps its data.
public struct AppPaths: Sendable {
    public static let directoryName = "ClipboardX"

    public let supportDirectory: URL

    public init(supportDirectory: URL) {
        self.supportDirectory = supportDirectory
    }

    /// `~/Library/Application Support/ClipboardX`, or a sibling folder when a
    /// build names its own (the side-by-side dev copy does, so it never shares
    /// a history file with an installed release).
    public static func standard(
        directoryName: String = AppPaths.directoryName,
        fileManager: FileManager = .default
    ) throws -> AppPaths {
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return AppPaths(supportDirectory: base.appendingPathComponent(directoryName, isDirectory: true))
    }

    public var indexURL: URL {
        supportDirectory.appendingPathComponent("history.json")
    }

    public var blobsDirectory: URL {
        supportDirectory.appendingPathComponent("blobs", isDirectory: true)
    }
}
