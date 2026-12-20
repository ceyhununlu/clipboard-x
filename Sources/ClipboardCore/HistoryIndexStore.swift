import Foundation

/// Why a history file that was on disk could not be used.
public enum HistoryLoadIssue: Equatable, Sendable {
    /// The file could not be decoded.
    case unreadable
    /// The file was written by a newer version of the app.
    case newerVersion
}

/// Load/save of the ordered item index.
public protocol HistoryIndexStoring: AnyObject {
    func load() throws -> [ClipboardItem]
    func save(_ items: [ClipboardItem]) throws
    /// Set when the last `load()` found a file it had to set aside, so the
    /// history started empty although one existed. `nil` after a normal load.
    var lastLoadIssue: HistoryLoadIssue? { get }
}

extension HistoryIndexStoring {
    public var lastLoadIssue: HistoryLoadIssue? { nil }
}

struct HistoryIndex: Codable {
    static let currentSchemaVersion = 1
    var schemaVersion: Int
    var items: [ClipboardItem]
}

public final class FileHistoryIndexStore: HistoryIndexStoring {
    private let url: URL
    private let payloadDirectory: URL?
    private let fileManager: FileManager

    public private(set) var lastLoadIssue: HistoryLoadIssue?

    /// - Parameter payloadDirectory: The folder holding the blobs this index
    ///   names. When the index has to be set aside, that folder is set aside
    ///   with it: an index kept for recovery is worthless once the store's
    ///   garbage collection has deleted the payloads it points at.
    public init(url: URL, payloadDirectory: URL? = nil, fileManager: FileManager = .default) throws {
        self.url = url
        self.payloadDirectory = payloadDirectory
        self.fileManager = fileManager
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }

    /// Where a file that failed to decode gets moved so the user can recover it.
    public var quarantineURL: URL {
        url.appendingPathExtension("corrupt")
    }

    /// Where the payload folder goes when the index is set aside, or `nil`
    /// when this store was not told about one.
    public var payloadQuarantineURL: URL? {
        guard let payloadDirectory else { return nil }
        return payloadDirectory.deletingLastPathComponent().appendingPathComponent(
            payloadDirectory.lastPathComponent + ".corrupt", isDirectory: true
        )
    }

    /// Only the version, so a file from a newer build is recognised even when
    /// the rest of it no longer decodes with this build's model.
    private struct VersionProbe: Decodable {
        let schemaVersion: Int
    }

    public func load() throws -> [ClipboardItem] {
        lastLoadIssue = nil
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let probe = try? decoder.decode(VersionProbe.self, from: data),
           probe.schemaVersion > HistoryIndex.currentSchemaVersion {
            // Written by a newer build: keep it, start empty rather than
            // silently dropping fields we do not understand.
            try quarantine()
            lastLoadIssue = .newerVersion
            return []
        }
        guard let index = try? decoder.decode(HistoryIndex.self, from: data) else {
            try quarantine()
            lastLoadIssue = .unreadable
            return []
        }
        return index.items
    }

    public func save(_ items: [ClipboardItem]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(
            HistoryIndex(schemaVersion: HistoryIndex.currentSchemaVersion, items: items)
        )
        try data.write(to: url, options: .atomic)
    }

    /// Moves the index, and the payloads it names, out of the way. Both
    /// replace what an earlier quarantine left behind: one generation is kept.
    private func quarantine() throws {
        // Payloads first. If the index move then fails, the next launch finds
        // the same broken index beside an empty payload folder, skips this
        // step and finishes the job, instead of losing either half.
        if let payloadDirectory, let payloadQuarantineURL, hasContents(payloadDirectory) {
            try replaceItem(at: payloadQuarantineURL, with: payloadDirectory)
        }
        try replaceItem(at: quarantineURL, with: url)
    }

    private func hasContents(_ directory: URL) -> Bool {
        !((try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []).isEmpty
    }

    private func replaceItem(at destination: URL, with source: URL) throws {
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: source, to: destination)
    }
}

public final class InMemoryHistoryIndexStore: HistoryIndexStoring {
    public private(set) var saved: [ClipboardItem]
    public private(set) var saveCount = 0
    public var loadError: Error?
    public var saveError: Error?

    public init(initial: [ClipboardItem] = []) {
        self.saved = initial
    }

    public func load() throws -> [ClipboardItem] {
        if let loadError { throw loadError }
        return saved
    }

    public func save(_ items: [ClipboardItem]) throws {
        if let saveError { throw saveError }
        saved = items
        saveCount += 1
    }
}
