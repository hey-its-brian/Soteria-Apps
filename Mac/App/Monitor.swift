import AppKit
import ServiceManagement
import UserNotifications

/// Polls the server and holds everything the menu bar shows.
@MainActor
final class Monitor: NSObject, ObservableObject {
    @Published private(set) var overview: Overview?
    @Published private(set) var problem: String?
    @Published private(set) var lastContact: Date?
    @Published private(set) var refreshing = false
    @Published private(set) var alertsBlocked = false
    @Published private(set) var base: URL?

    private let settings: Settings
    private var client: SoteriaClient?
    private var loop: Task<Void, Never>?
    private var panelOpen = false
    /// Set when the server refuses the sign-in. Trying again by itself would only trip Soteria's
    /// lockout, which also locks out the browser on this Mac.
    private var gaveUp = false

    init(settings: Settings = Settings()) {
        self.settings = settings
        super.init()
    }

    var configured: Bool { client != nil }
    var address: String { settings.address }
    var alerts: Bool { settings.alerts }

    /// Nil until the first answer, or while the server cannot be reached.
    var verdict: Verdict? { problem == nil ? overview.map(Verdict.init) : nil }

    var glyph: Glyph {
        guard let overview, let verdict else { return .offline }
        switch verdict.level {
        case .bad: return .bad
        case _ where overview.busy: return .busy
        case .warn: return .warn
        default: return .ok
        }
    }

    // MARK: Starting and polling

    func start() {
        UNUserNotificationCenter.current().delegate = self
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        var (address, password) = (settings.address, Keychain.read())
        #if DEBUG
        // For trying the app against a test copy of Soteria.
        let env = ProcessInfo.processInfo.environment
        if let url = env["SOTERIA_URL"] { (address, password) = (url, env["SOTERIA_PASSWORD"]) }
        #endif
        if let url = Address.parse(address), let password { connect(url, password) }
        checkAlertPermission()
    }

    @objc private func woke() { restart(after: 5) }  // the network needs a moment

    func panel(open: Bool) {
        panelOpen = open
        if open {
            checkAlertPermission()
            restart()
        }
    }

    func refresh() {
        gaveUp = false
        restart()
    }

    func connect(_ url: URL, _ password: String) {
        base = url
        client = SoteriaClient(base: url, password: password)
        (overview, problem, lastContact) = (nil, nil, nil)
        refresh()
    }

    private func restart(after delay: Double = 0) {
        loop?.cancel()
        loop = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            while !Task.isCancelled, let wait = await self?.poll() {
                try? await Task.sleep(for: .seconds(wait))
            }
        }
    }

    /// Returns how long to wait before the next look, or nil to stop.
    private func poll() async -> Double? {
        guard let client, !gaveUp else { return nil }
        refreshing = true
        defer { if !Task.isCancelled { refreshing = false } }
        do {
            let o = try await client.overview()
            guard !Task.isCancelled else { return nil }
            (overview, problem, lastContact) = (o, nil, .now)
            announce(o)
        } catch {
            guard !Task.isCancelled else { return nil }
            problem = explain(error)
            if let e = error as? ClientError, [.wrongPassword, .tooManyTries].contains(e) {
                gaveUp = true
                return nil
            }
            // Also what macOS answers until someone allows local network access, so notice that soon.
            if (error as? URLError)?.code == .notConnectedToInternet { return 10 }
        }
        return panelOpen ? 5 : overview?.busy == true ? 15 : 60
    }

    // MARK: Settings

    /// Returns what is wrong with the input, or nil. An empty password keeps the saved one.
    func save(address: String, password: String, alerts: Bool) -> String? {
        guard let url = Address.parse(address) else { return "Type the address of your Soteria server, such as tower:8484." }
        guard let secret = password.isEmpty ? Keychain.read() : password else { return "Type your Soteria password." }
        let moved = url.absoluteString != settings.address
        if moved, password.isEmpty, configured { return "Type the password for the new address." }
        if !password.isEmpty, let error = Keychain.save(password) { return "The password could not be saved: \(error)" }
        settings.address = url.absoluteString
        settings.alerts = alerts
        if moved { settings.memory = nil }  // another server has its own history
        if alerts { askForAlerts() }
        connect(url, secret)
        return nil
    }

    var opensAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setOpensAtLogin(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func openSoteria() {
        if let base { NSWorkspace.shared.open(base) }
    }

    // MARK: Alerts

    private func announce(_ o: Overview) {
        let (memory, alerts) = AlertMemory.update(settings.memory, with: o)
        if memory != settings.memory { settings.memory = memory }
        guard settings.alerts else { return }
        for a in alerts {
            let content = UNMutableNotificationContent()
            content.title = a.title
            content.body = a.body
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    private func askForAlerts() {
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            checkAlertPermission()
        }
    }

    private func checkAlertPermission() {
        Task {
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            alertsBlocked = settings.alerts && status == .denied
        }
    }
}

extension Monitor: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive _: UNNotificationResponse) async {
        await openSoteria()
    }
}
