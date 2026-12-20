import AppKit
import ApplicationServices
import ClipboardCore
import Testing

@testable import ClipboardPlatform

@Suite("AccessibilityPermission")
@MainActor
struct AccessibilityPermissionTests {
    @Test("The initial state mirrors the system's answer")
    func initialState() {
        let permission = AccessibilityPermission()

        #expect(permission.isTrusted == AXIsProcessTrusted())
    }

    @Test("Refreshing is silent and idempotent")
    func refreshIsIdempotent() {
        let permission = AccessibilityPermission()

        permission.refresh()
        let first = permission.isTrusted
        permission.refresh()

        #expect(permission.isTrusted == first)
    }

    @Test("Monitoring starts once and stops cleanly")
    func monitoringLifecycle() {
        let permission = AccessibilityPermission()
        defer { permission.stopMonitoring() }

        #expect(permission.isMonitoring == false)
        permission.startMonitoring(interval: 0.05)
        #expect(permission.isMonitoring)
        permission.startMonitoring(interval: 0.05)
        #expect(permission.isMonitoring)
        permission.stopMonitoring()
        #expect(permission.isMonitoring == false)
        permission.stopMonitoring()
        #expect(permission.isMonitoring == false)
    }
}

@Suite("FrontmostAppTracker")
@MainActor
struct FrontmostAppTrackerTests {
    @Test("Nothing captured means nothing to reactivate")
    func reactivateWithoutCapture() {
        let tracker = FrontmostAppTracker()

        tracker.clear()

        #expect(tracker.capturedApp == nil)
        #expect(tracker.reactivate() == false)
    }

    @Test("Capturing never records our own process")
    func neverCapturesSelf() {
        let tracker = FrontmostAppTracker()

        tracker.capture()

        if let captured = tracker.capturedApp {
            #expect(captured.processIdentifier != ProcessInfo.processInfo.processIdentifier)
        }
    }

    @Test("Clearing forgets a capture")
    func clearForgets() {
        let tracker = FrontmostAppTracker()

        tracker.capture()
        tracker.clear()

        #expect(tracker.capturedApp == nil)
    }
}

@Suite("Paster")
@MainActor
struct PasterTests {
    private func makePaster() -> (NSPasteboard, SystemPasteboard, Paster) {
        let native = NSPasteboard(
            name: NSPasteboard.Name("com.clipboardx.tests.\(UUID().uuidString)")
        )
        native.clearContents()
        let pasteboard = SystemPasteboard(pasteboard: native)
        let paster = Paster(
            pasteboard: pasteboard,
            permission: AccessibilityPermission(),
            tracker: FrontmostAppTracker()
        )
        return (native, pasteboard, paster)
    }

    @Test("Delivering without auto-paste copies and reports that nothing was pasted")
    func deliverWithoutAutoPaste() {
        let (native, _, paster) = makePaster()
        defer { native.releaseGlobally() }
        var wroteNotifications = 0
        var outcome: PasteOutcome?
        paster.onPasteboardWrite = { wroteNotifications += 1 }

        paster.deliver(.text("delivered"), plainTextOnly: false, autoPaste: false) { outcome = $0 }

        #expect(native.string(forType: .string) == "delivered")
        #expect(wroteNotifications == 1)
        #expect(outcome == .copiedOnly(.autoPasteOff))
        #expect(outcome?.didPaste == false)
    }

    @Test("Plain-text delivery drops the formatting")
    func deliverPlainTextOnly() throws {
        let (native, _, paster) = makePaster()
        defer { native.releaseGlobally() }
        let attributed = NSAttributedString(string: "Styled")
        let rtf = try #require(
            attributed.rtf(
                from: NSRange(location: 0, length: attributed.length), documentAttributes: [:]
            )
        )

        paster.deliver(
            .richText(rtf: rtf, plain: "Styled"), plainTextOnly: true, autoPaste: false,
            completion: nil
        )

        #expect(native.data(forType: .rtf) == nil)
        #expect(native.string(forType: .string) == "Styled")
    }

    @Test("Plain-text delivery of an image falls back to the image itself")
    func deliverImageAsPlainText() {
        let (native, _, paster) = makePaster()
        defer { native.releaseGlobally() }
        let payload = ImagePayload(pngData: Data([0x89, 0x50]), pixelWidth: 1, pixelHeight: 1)

        paster.deliver(.image(payload), plainTextOnly: true, autoPaste: false, completion: nil)

        #expect(native.data(forType: .png) == Data([0x89, 0x50]))
    }

    @Test("Without auto-paste a missing Accessibility grant is never reported")
    func noPermissionReportWithoutAutoPaste() {
        let (native, _, paster) = makePaster()
        defer { native.releaseGlobally() }
        var reports = 0
        paster.onPermissionMissing = { reports += 1 }

        paster.deliver(.text("copy only"), plainTextOnly: false, autoPaste: false, completion: nil)

        #expect(reports == 0)
    }

    // Only meaningful (and only safe) while the test process is untrusted: a
    // trusted process would go on to post a real ⌘V to the frontmost app.
    @Test(
        "Auto-paste without Accessibility copies, reports once, and never blocks on an alert",
        .enabled(if: !AXIsProcessTrusted())
    )
    func autoPasteWithoutPermissionReportsInsteadOfPrompting() {
        let (native, _, paster) = makePaster()
        defer { native.releaseGlobally() }
        var reports = 0
        var outcome: PasteOutcome?
        paster.onPermissionMissing = { reports += 1 }

        paster.deliver(.text("still copied"), plainTextOnly: false, autoPaste: true) { outcome = $0 }

        #expect(native.string(forType: .string) == "still copied")
        #expect(outcome == .copiedOnly(.accessibilityNotGranted))
        #expect(reports == 1)
    }

    // MARK: - Staying in step with the monitor

    @Test("A copy the monitor has not seen yet is recorded before a delivery overwrites it")
    func pendingCopyIsRecordedBeforeDelivery() {
        let (native, pasteboard, paster) = makePaster()
        defer { native.releaseGlobally() }
        var recorded: [ClipboardContent] = []
        let monitor = ClipboardMonitor(source: pasteboard) { recorded.append($0) }
        paster.attach(monitor)

        // The user copies, then picks an older row before the monitor ticks.
        native.clearContents()
        native.setString("fresh copy", forType: .string)
        paster.deliver(.text("older row"), plainTextOnly: false, autoPaste: false, completion: nil)

        #expect(recorded == [.text("fresh copy")])
        #expect(native.string(forType: .string) == "older row")

        // Our own write is not mistaken for a new copy on the next tick.
        monitor.poll()
        #expect(recorded == [.text("fresh copy")])
    }

    @Test("A pending copy is also recorded before an emoji is delivered")
    func pendingCopyIsRecordedBeforeTextDelivery() {
        let (native, pasteboard, paster) = makePaster()
        defer { native.releaseGlobally() }
        var recorded: [ClipboardContent] = []
        let monitor = ClipboardMonitor(source: pasteboard) { recorded.append($0) }
        paster.attach(monitor)

        native.clearContents()
        native.setString("fresh copy", forType: .string)
        paster.deliverText("🎉", autoPaste: false, completion: nil)
        monitor.poll()

        #expect(recorded == [.text("fresh copy")])
        #expect(native.string(forType: .string) == "🎉")
    }

    // MARK: - Paste as plain text

    @Test("Pasting as plain text goes by what is on the pasteboard and strips its formatting")
    func plainPasteUsesThePasteboard() throws {
        let (native, pasteboard, paster) = makePaster()
        defer { native.releaseGlobally() }
        var recorded: [ClipboardContent] = []
        let monitor = ClipboardMonitor(source: pasteboard) { recorded.append($0) }
        paster.attach(monitor)
        let attributed = NSAttributedString(string: "On the clipboard")
        let rtf = try #require(
            attributed.rtf(
                from: NSRange(location: 0, length: attributed.length), documentAttributes: [:]
            )
        )
        native.clearContents()
        native.setData(rtf, forType: .rtf)
        native.setString("On the clipboard", forType: .string)
        var outcome: PasteOutcome?

        let delivered = paster.deliverPasteboardAsPlainText(autoPaste: false) { outcome = $0 }
        monitor.poll()

        #expect(delivered)
        #expect(outcome == .copiedOnly(.autoPasteOff))
        #expect(native.data(forType: .rtf) == nil)
        #expect(native.string(forType: .string) == "On the clipboard")
        // Recorded once, with its formatting, from before the rewrite.
        #expect(recorded == [.richText(rtf: rtf, plain: "On the clipboard")])
    }

    @Test("Pasting a concealed copy as plain text keeps it out of the history")
    func plainPasteKeepsSecretsUnrecorded() {
        let (native, pasteboard, paster) = makePaster()
        defer { native.releaseGlobally() }
        var recorded: [ClipboardContent] = []
        let monitor = ClipboardMonitor(source: pasteboard) { recorded.append($0) }
        paster.attach(monitor)
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        native.clearContents()
        native.setString("hunter2", forType: .string)
        native.setString("", forType: concealed)

        let delivered = paster.deliverPasteboardAsPlainText(autoPaste: false, completion: nil)
        monitor.poll()

        #expect(delivered)
        #expect(native.string(forType: .string) == "hunter2")
        #expect(native.types?.contains(concealed) == true)
        #expect(recorded.isEmpty)
    }

    @Test("Pasting as plain text with an empty pasteboard changes nothing and says so")
    func plainPasteReportsEmptyPasteboard() {
        let (native, _, paster) = makePaster()
        defer { native.releaseGlobally() }
        var completions = 0
        var writes = 0
        paster.onPasteboardWrite = { writes += 1 }

        let delivered = paster.deliverPasteboardAsPlainText(autoPaste: false) { _ in completions += 1 }

        #expect(!delivered)
        #expect(completions == 0)
        #expect(writes == 0)
    }

    @Test("Only a confirmed paste counts as pasted")
    func outcomeDidPaste() {
        #expect(PasteOutcome.pasted.didPaste)
        #expect(!PasteOutcome.postedUnconfirmed.didPaste)
        #expect(!PasteOutcome.copiedOnly(.autoPasteOff).didPaste)
        #expect(!PasteOutcome.copiedOnly(.noTargetApp).didPaste)
    }

    @Test("A missing completion handler is not required")
    func deliverWithoutCompletion() {
        let (native, pasteboard, paster) = makePaster()
        defer { native.releaseGlobally() }

        paster.deliver(.text("quiet"), plainTextOnly: false, autoPaste: false, completion: nil)

        #expect(pasteboard.readContent() == .text("quiet"))
    }
}

/// Stands in for `SMAppService`: a status plus scripted register/unregister.
private final class FakeLoginItemService: LoginItemService {
    var status: LoginItemServiceStatus
    var registerError: Error?
    /// The status a successful `register()` leaves behind.
    var statusAfterRegister: LoginItemServiceStatus = .enabled
    /// The status a failed `register()` leaves behind.
    var statusAfterFailedRegister: LoginItemServiceStatus?
    private(set) var registerCalls = 0
    private(set) var unregisterCalls = 0

    init(status: LoginItemServiceStatus) { self.status = status }

    func register() throws {
        registerCalls += 1
        if let registerError {
            if let statusAfterFailedRegister { status = statusAfterFailedRegister }
            throw registerError
        }
        status = statusAfterRegister
    }

    func unregister() throws {
        unregisterCalls += 1
        status = .notRegistered
    }
}

private struct RegistrationRefused: Error {}

@Suite("LoginItemManager")
@MainActor
struct LoginItemManagerTests {
    /// A manager that believes it runs from an app bundle, with a fake system
    /// service and a throwaway LaunchAgents directory.
    private final class Rig {
        let service: FakeLoginItemService
        let agentDirectory: URL
        var launchctlCalls: [[String]] = []
        private(set) var manager: LoginItemManager!

        @MainActor
        init(status: LoginItemServiceStatus) {
            service = FakeLoginItemService(status: status)
            agentDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent("ClipboardX-LoginItemTests-\(UUID().uuidString)", isDirectory: true)
            manager = LoginItemManager(
                bundleURL: URL(fileURLWithPath: "/Applications/ClipboardX.app"),
                service: service,
                agentDirectory: agentDirectory,
                runLaunchctl: { [unowned self] in self.launchctlCalls.append($0) }
            )
        }

        var agentPlist: URL {
            agentDirectory.appendingPathComponent("\(LoginItemManager.agentLabel).plist")
        }

        var agentExists: Bool { FileManager.default.fileExists(atPath: agentPlist.path) }

        func plantAgent() throws {
            try FileManager.default.createDirectory(at: agentDirectory, withIntermediateDirectories: true)
            try Data("stale".utf8).write(to: agentPlist)
        }

        func cleanUp() { try? FileManager.default.removeItem(at: agentDirectory) }
    }

    @Test("Outside an app bundle the feature reports itself unavailable")
    func unavailableUnderSwiftTest() {
        let manager = LoginItemManager()

        #expect(manager.isAvailable == false)
        #expect(manager.isEnabled == false)
        #expect(manager.statusDescription.isEmpty == false)
    }

    @Test("Enabling outside an app bundle throws an explanatory error")
    func enablingThrows() {
        let manager = LoginItemManager()

        #expect(throws: LoginItemError.unavailable) {
            try manager.setEnabled(true)
        }
        #expect(throws: LoginItemError.unavailable) {
            try manager.setEnabled(false)
        }
    }

    @Test("Every error explains itself to the user")
    func errorDescriptions() {
        #expect(LoginItemError.unavailable.errorDescription?.isEmpty == false)
        #expect(LoginItemError.requiresApproval.errorDescription?.isEmpty == false)
        #expect(LoginItemError.serviceFailed("no").errorDescription?.isEmpty == false)
    }

    @Test("A build the system can register uses the system login item, with no LaunchAgent")
    func enablingRegistersWithTheSystem() throws {
        let rig = Rig(status: .notRegistered)
        defer { rig.cleanUp() }

        try rig.manager.setEnabled(true)

        #expect(rig.service.registerCalls == 1)
        #expect(rig.manager.isEnabled)
        #expect(rig.manager.statusDescription == "Enabled")
        #expect(!rig.agentExists)
        #expect(rig.launchctlCalls.isEmpty)
    }

    @Test("A build the system cannot see falls back to a LaunchAgent that opens the app")
    func enablingFallsBackToLaunchAgent() throws {
        let rig = Rig(status: .notFound)
        defer { rig.cleanUp() }

        try rig.manager.setEnabled(true)

        #expect(rig.service.registerCalls == 0)
        #expect(rig.manager.isEnabled)
        #expect(rig.manager.statusDescription == "Enabled (LaunchAgent)")
        let plist = try #require(
            PropertyListSerialization.propertyList(from: Data(contentsOf: rig.agentPlist), format: nil)
                as? [String: Any]
        )
        #expect(plist["Label"] as? String == LoginItemManager.agentLabel)
        #expect(plist["ProgramArguments"] as? [String] == ["/usr/bin/open", "-a", "/Applications/ClipboardX.app"])
        #expect(plist["RunAtLoad"] as? Bool == true)
        #expect(rig.launchctlCalls == [["load", "-w", rig.agentPlist.path]])
    }

    @Test("A refused registration also falls back to the LaunchAgent")
    func refusedRegistrationFallsBack() throws {
        let rig = Rig(status: .notRegistered)
        defer { rig.cleanUp() }
        rig.service.registerError = RegistrationRefused()

        try rig.manager.setEnabled(true)

        #expect(rig.agentExists)
        #expect(rig.manager.isEnabled)
    }

    @Test("A login item the user switched off in System Settings is not routed around")
    func userDenialIsRespected() {
        let rig = Rig(status: .requiresApproval)
        defer { rig.cleanUp() }

        #expect(throws: LoginItemError.requiresApproval) {
            try rig.manager.setEnabled(true)
        }
        #expect(!rig.agentExists)
        #expect(rig.manager.isEnabled == false)
        #expect(rig.manager.statusDescription.contains("Login Items"))
    }

    @Test("Registration that ends up waiting for approval reports it and installs nothing")
    func registrationPendingApproval() {
        let denied = Rig(status: .notRegistered)
        defer { denied.cleanUp() }
        denied.service.registerError = RegistrationRefused()
        denied.service.statusAfterFailedRegister = .requiresApproval
        #expect(throws: LoginItemError.requiresApproval) { try denied.manager.setEnabled(true) }
        #expect(!denied.agentExists)

        let pending = Rig(status: .notRegistered)
        defer { pending.cleanUp() }
        pending.service.statusAfterRegister = .requiresApproval
        #expect(throws: LoginItemError.requiresApproval) { try pending.manager.setEnabled(true) }
        #expect(!pending.agentExists)
    }

    @Test("A LaunchAgent counts as enabled even when the system service is usable")
    func agentIsVisibleAlongsideAUsableService() throws {
        // Otherwise the toggle reads "off" while the app still opens at login,
        // and switching it off never removes the agent.
        let rig = Rig(status: .notRegistered)
        defer { rig.cleanUp() }
        try rig.plantAgent()

        #expect(rig.manager.isEnabled)
        #expect(rig.manager.statusDescription == "Enabled (LaunchAgent)")

        try rig.manager.setEnabled(false)

        #expect(!rig.agentExists)
        #expect(rig.manager.isEnabled == false)
        #expect(rig.manager.statusDescription == "Off")
        #expect(rig.launchctlCalls == [["unload", "-w", rig.agentPlist.path]])
    }

    @Test("Disabling unregisters from the system and removes any LaunchAgent")
    func disablingClearsBothPaths() throws {
        let rig = Rig(status: .enabled)
        defer { rig.cleanUp() }
        try rig.plantAgent()

        try rig.manager.setEnabled(false)

        #expect(rig.service.unregisterCalls == 1)
        #expect(!rig.agentExists)
        #expect(rig.manager.isEnabled == false)
    }

    @Test("A LaunchAgent left next to an active system login item is removed at launch")
    func redundantAgentIsRemoved() throws {
        let rig = Rig(status: .enabled)
        defer { rig.cleanUp() }
        try rig.plantAgent()

        rig.manager.removeRedundantAgent()

        #expect(!rig.agentExists)
        #expect(rig.manager.isEnabled)
        #expect(rig.service.unregisterCalls == 0)
    }

    @Test("A LaunchAgent that is the only login mechanism is left alone at launch")
    func soleAgentIsKept() throws {
        for status in [LoginItemServiceStatus.notFound, .notRegistered, .requiresApproval] {
            let rig = Rig(status: status)
            defer { rig.cleanUp() }
            try rig.plantAgent()

            rig.manager.removeRedundantAgent()

            #expect(rig.agentExists, "status: \(status)")
            #expect(rig.launchctlCalls.isEmpty)
        }
    }

    @Test("Enabling when the system item is already on drops a leftover LaunchAgent")
    func enablingRemovesDuplicateAgent() throws {
        let rig = Rig(status: .enabled)
        defer { rig.cleanUp() }
        try rig.plantAgent()

        try rig.manager.setEnabled(true)

        #expect(rig.service.registerCalls == 0)
        #expect(!rig.agentExists)
        #expect(rig.manager.statusDescription == "Enabled")
    }
}
