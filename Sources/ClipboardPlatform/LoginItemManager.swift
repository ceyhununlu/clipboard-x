import Foundation
import ServiceManagement

public enum LoginItemError: Error, Equatable, LocalizedError {
    case unavailable
    /// macOS holds the login item until the user allows it in System Settings.
    case requiresApproval
    case serviceFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Launch at login needs ClipboardX to be running from ClipboardX.app."
        case .requiresApproval:
            return "macOS is waiting for you to allow ClipboardX in System Settings › General › Login Items."
        case .serviceFailed(let reason):
            return "Could not change the login item: \(reason)"
        }
    }
}

/// What the system's login-item service says about this app.
public enum LoginItemServiceStatus: Equatable, Sendable {
    case enabled
    case notRegistered
    /// Registered, but switched off by the user in System Settings.
    case requiresApproval
    /// The service cannot see this build at all (typical for ad-hoc signing).
    case notFound
}

/// The slice of `SMAppService` the manager relies on, so its decisions can be
/// tested without touching the real login items.
public protocol LoginItemService {
    var status: LoginItemServiceStatus { get }
    func register() throws
    func unregister() throws
}

/// `LoginItemService` backed by `SMAppService.mainApp`.
public struct SystemLoginItemService: LoginItemService {
    public init() {}

    public var status: LoginItemServiceStatus {
        switch SMAppService.mainApp.status {
        case .enabled: return .enabled
        case .notRegistered: return .notRegistered
        case .requiresApproval: return .requiresApproval
        case .notFound: return .notFound
        @unknown default: return .notFound
        }
    }

    public func register() throws { try SMAppService.mainApp.register() }
    public func unregister() throws { try SMAppService.mainApp.unregister() }
}

/// Registers the app to open at login.
///
/// Prefers `SMAppService.mainApp` (the modern, user-visible Login Items path).
/// Builds that service cannot see — ad-hoc signed ones report `.notFound` or
/// refuse registration — fall back to a LaunchAgent in `~/Library/LaunchAgents`.
/// The Settings UI does not need to know which path is active.
///
/// Two rules keep the paths from fighting each other:
/// - Either path counts as enabled, so a fallback agent is always visible to,
///   and removable from, the Settings toggle.
/// - A login item the user switched off in System Settings is never routed
///   around with a LaunchAgent; that case is reported as `.requiresApproval`.
@MainActor
public final class LoginItemManager {
    public static let agentLabel = "com.ceyhununlu.clipboardx.login"

    private let fileManager: FileManager
    private let bundleURL: URL
    private let service: LoginItemService
    private let agentDirectory: URL
    private let runLaunchctl: ([String]) -> Void

    /// - Parameters:
    ///   - bundleURL: The running bundle; login items need a real `.app`.
    ///   - agentDirectory: Where the fallback LaunchAgent plist lives.
    ///   - runLaunchctl: Runs `/bin/launchctl` with the given arguments.
    public init(
        fileManager: FileManager = .default,
        bundleURL: URL = Bundle.main.bundleURL,
        service: LoginItemService = SystemLoginItemService(),
        agentDirectory: URL? = nil,
        runLaunchctl: (([String]) -> Void)? = nil
    ) {
        self.fileManager = fileManager
        self.bundleURL = bundleURL
        self.service = service
        self.agentDirectory = agentDirectory
            ?? fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        self.runLaunchctl = runLaunchctl ?? Self.launchctl
    }

    public var isAvailable: Bool {
        bundleURL.pathExtension == "app"
    }

    public var isEnabled: Bool {
        guard isAvailable else { return false }
        return service.status == .enabled || isAgentInstalled
    }

    public var statusDescription: String {
        guard isAvailable else {
            return "Unavailable while running outside ClipboardX.app"
        }
        switch service.status {
        case .enabled:
            return "Enabled"
        case .requiresApproval where !isAgentInstalled:
            return "Waiting for your approval in System Settings › General › Login Items"
        case .requiresApproval, .notRegistered, .notFound:
            return isAgentInstalled ? "Enabled (LaunchAgent)" : "Off"
        }
    }

    public func setEnabled(_ enabled: Bool) throws {
        guard isAvailable else { throw LoginItemError.unavailable }
        if enabled {
            try enable()
        } else {
            disable()
        }
    }

    /// Drops the fallback LaunchAgent when the system login item is active as
    /// well. Both together would open the app twice at login — and the second
    /// open of a running app brings up its Settings window. Safe to call at
    /// every launch; does nothing in any other state.
    public func removeRedundantAgent() {
        guard isAvailable, service.status == .enabled else { return }
        removeAgent()
    }

    // MARK: - Enabling and disabling

    private func enable() throws {
        switch service.status {
        case .enabled:
            // Already on through the system; a leftover agent would only launch
            // the app a second time.
            removeAgent()
        case .requiresApproval:
            throw LoginItemError.requiresApproval
        case .notFound:
            try installAgent()
        case .notRegistered:
            do {
                try service.register()
            } catch {
                if service.status == .requiresApproval {
                    throw LoginItemError.requiresApproval
                }
                // Registration refused, as it is for ad-hoc signed builds.
                try installAgent()
                return
            }
            removeAgent()
            if service.status == .requiresApproval {
                throw LoginItemError.requiresApproval
            }
        }
    }

    private func disable() {
        switch service.status {
        case .enabled, .requiresApproval:
            try? service.unregister()
        case .notRegistered, .notFound:
            break
        }
        removeAgent()
    }

    // MARK: - LaunchAgent fallback

    private var agentPlistURL: URL {
        agentDirectory.appendingPathComponent("\(Self.agentLabel).plist")
    }

    private var isAgentInstalled: Bool {
        fileManager.fileExists(atPath: agentPlistURL.path)
    }

    private func installAgent() throws {
        let plist: [String: Any] = [
            "Label": Self.agentLabel,
            "ProgramArguments": ["/usr/bin/open", "-a", bundleURL.path],
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua",
        ]
        do {
            try fileManager.createDirectory(at: agentDirectory, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(
                fromPropertyList: plist, format: .xml, options: 0
            )
            try data.write(to: agentPlistURL, options: .atomic)
        } catch {
            throw LoginItemError.serviceFailed(error.localizedDescription)
        }
        // Best-effort: the plist alone is enough for the next login. Loading
        // with -w also clears a "disabled" override left by an earlier unload.
        runLaunchctl(["load", "-w", agentPlistURL.path])
    }

    private func removeAgent() {
        guard isAgentInstalled else { return }
        runLaunchctl(["unload", "-w", agentPlistURL.path])
        try? fileManager.removeItem(at: agentPlistURL)
    }

    private static func launchctl(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            // launchctl is advisory here; the plist on disk is what matters.
        }
    }
}
