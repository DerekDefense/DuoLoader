import AppKit
import DuoLoaderCore
import Observation
import ServiceManagement
import SwiftUI
import UserNotifications

/// Keeps DuoLoader going while its window is closed, and passes on what macOS says.
@Observable final class Keeper: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let library = Library(key: Updater.releaseKey)
    let updater = Updater.forThisApp
    var selection: UUID?
    var isAdding = false
    /// A file someone opened or dropped, for the add sheet.
    var toAdd: URL?
    /// The app and device whose data is being asked about.
    var reviewing: Place?
    var choosingFile: UUID?
    @ObservationIgnored var openMainWindow: () -> Void = {}
    @ObservationIgnored private var busy: NSObjectProtocol?
    @ObservationIgnored private var panelIsOpen = false
    @ObservationIgnored private var appearance: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Opened by macOS at login, it stays in the menu bar.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.eventID == kAEOpenApplication, event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            DispatchQueue.main.async { NSApp.windows.filter(Self.isMain).forEach { $0.close() } }
        }
        appearance = NSApp.observe(\.effectiveAppearance, options: .initial) { _, _ in MainActor.assumeIsolated { Shade.chosen.wear() } }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "update", actions: [UNNotificationAction(identifier: "update", title: "Update")], intentIdentifiers: []),
            UNNotificationCategory(identifier: "look", actions: [], intentIdentifiers: []),
            UNNotificationCategory(identifier: "own", actions: [UNNotificationAction(identifier: "update", title: "Update"), UNNotificationAction(identifier: "skip", title: "Skip This Version")], intentIdentifiers: []),
        ])
        library.notify = { [weak self] in self?.tell($0) }
        updater.notify = { [weak self] in self?.tell($0) }
        updater.isBusy = { [weak self] in self?.library.activity.isEmpty == false }
        updater.reopen = { [weak self] in UserDefaults.standard.set(self?.opensAtLogin == true, forKey: "openedAtLogin"); Updater.openAgain($0) }
        // To macOS the new app can be another one, which has to be put on the list again.
        if updater.cameFrom != nil, UserDefaults.standard.bool(forKey: "openedAtLogin"), !opensAtLogin { opensAtLogin = true }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated { if let window, Self.isMain(window) { NSApp.setActivationPolicy(.accessory) } }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.library.wake() } }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.library.wake() } }
        Task {
            await library.start()
            while true {
                library.isWatched = panelIsOpen || NSApp.windows.contains { Self.isMain($0) && $0.isVisible && $0.occlusionState.contains(.visible) }
                await library.tick()
                await updater.tick()
                stayAwake(library.apps.contains { $0.copies.contains { $0.want != nil } })
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    static func isMain(_ window: NSWindow) -> Bool { window.identifier?.rawValue.hasPrefix("main") == true }
    func panel(isOpen: Bool) { panelIsOpen = isOpen }

    /// macOS slows down apps without a window. That's fine, except while something is waiting.
    private func stayAwake(_ wanted: Bool) {
        if wanted, busy == nil { busy = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Putting apps on devices") }
        if !wanted, let activity = busy { ProcessInfo.processInfo.endActivity(activity); busy = nil }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { if !hasVisibleWindows { show() }; return true }

    func show(_ app: UUID? = nil, adding: Bool = false) {
        if let app { selection = app }
        NSApp.setActivationPolicy(.regular)
        openMainWindow()
        NSApp.activate()
        if adding { isAdding = true }
    }

    func add(_ url: URL) { toAdd = url; show(adding: true) }

    /// What a button on an app or a device does.
    func act(_ act: Act, _ app: UUID, _ place: Place?) {
        switch act {
        case .update: library.update(app)
        case .install, .putBack: if let place { library.install(place) }
        case .renew: if let place { library.renew(place) }
        case .tryAgain: if let place { library.tryAgain(place) }
        case .review: show(app); reviewing = place
        case .replace: if let place { library.replaceAnyway(place) }
        case .stopUsing: if let place { library.leaveAsIs(place) }
        case .leaveOut: if let place { library.leaveOutCapabilities(place) }
        case .pickFile: show(app); choosingFile = app
        case .skip: library.skip(app)
        case .trusted: library.trustDone(app)
        case .openXcode:
            if let xcode = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.dt.Xcode") { NSWorkspace.shared.openApplication(at: xcode, configuration: .init()) }
        case .link(_, let address): if let url = URL(string: address) { NSWorkspace.shared.open(url) }
        }
    }

    // MARK: Notifications

    /// Whether macOS lets DuoLoader notify. nil until someone was asked.
    private(set) var mayNotify: Bool?

    func askToNotify() { Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]); await lookIfItMayNotify() } }
    func lookIfItMayNotify() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        mayNotify = status == .notDetermined ? nil : status != .denied
    }

    private func tell(_ notice: Notice) {
        let id: UUID, line: Line
        switch notice {
        case .newBuild(let app):
            guard let found = library.app(app) else { return }
            (id, line) = (app, library.line(for: found))
        case .needsPerson(let place), .expiring(let place):
            guard let found = library.app(place.app), let copy = library.copy(place) else { return }
            (id, line) = (place.app, library.line(for: copy, of: found))
        }
        guard let app = library.app(id) else { return }
        // Someone looking at the window can see it there.
        if NSApp.isActive, NSApp.windows.contains(where: { Self.isMain($0) && $0.isKeyWindow }) { return }
        let content = UNMutableNotificationContent()
        content.title = app.name; content.body = line.text + (line.detail.map { ". " + $0 } ?? "")
        content.categoryIdentifier = line.actions.contains(.update) ? "update" : "look"
        content.userInfo = ["app": id.uuidString]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id.uuidString, content: content, trigger: nil))
    }

    /// A newer DuoLoader, told once.
    private func tell(_ version: Updater.Version) {
        if NSApp.isActive, NSApp.windows.contains(where: { Self.isMain($0) && $0.isKeyWindow }) { return }
        let content = UNMutableNotificationContent()
        content.title = updater.words.title; content.body = version.summary.isEmpty ? updater.words.detail ?? "" : String(Notes.read(version.summary).characters)
        content.categoryIdentifier = "own"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "own", content: content, trigger: nil))
    }

    func updateMyself() {
        updater.update()
        Task { await updater.finish(); if updater.problem != nil { show() } }
    }

    /// What someone asked to be checked: apps, or nil for all of them and DuoLoader itself. For a second at least, because GitHub often
    /// answers faster than anyone could see that something happened.
    private(set) var checks: Set<UUID?> = []
    func isChecking(_ app: UUID?) -> Bool { checks.contains(nil) || checks.contains(app) }
    func check(_ app: UUID? = nil) {
        guard checks.insert(app).inserted else { return }
        Task {
            async let second: Void? = try? await Task.sleep(for: .seconds(1))
            await library.check(app)
            if app == nil { await updater.look() }
            _ = await second
            checks.remove(app)
        }
    }

    /// The menu's Check for Updates: looks now, and answers in a sheet of the window.
    func checkForUpdates() {
        show()
        Task {
            await updater.look()
            let words = updater.words, offer = updater.stage == .resting && updater.problem == nil ? updater.offer : nil, alert = NSAlert()
            alert.messageText = words.title
            alert.informativeText = [words.detail, offer.map { String(Notes.read($0.summary).characters) }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            for title in offer == nil ? ["OK"] : ["Update", "Later", "Skip This Version"] { alert.addButton(withTitle: title) }
            guard let window = NSApp.windows.first(where: { Self.isMain($0) && $0.isVisible }) else { return }
            let answer = await alert.beginSheetModal(for: window)
            guard offer != nil else { return }
            if answer == .alertFirstButtonReturn { updater.update() }
            if answer == .alertThirdButtonReturn { updater.skip() }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let app = (response.notification.request.content.userInfo["app"] as? String).flatMap(UUID.init), action = response.actionIdentifier, isOwn = response.notification.request.identifier == "own"
        await MainActor.run {
            if isOwn { action == "update" ? updateMyself() : action == "skip" ? updater.skip() : show() }
            guard let app else { return }
            action == "update" ? library.update(app) : show(app)
        }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list] }

    // MARK: Opening at login

    var opensAtLogin: Bool {
        get { access(keyPath: \.opensAtLogin); return SMAppService.mainApp.status == .enabled }
        set { withMutation(keyPath: \.opensAtLogin) { try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } }
    }
}
