import Cocoa
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "HH:mm"
        return f
    }()
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(
            ofSize: NSFont.systemFontSize, weight: .regular)

        UserDefaults.standard.register(defaults: [Self.showLabelKey: true])
        enableLoginItemOnFirstLaunch()
        labelItem.target = self
        labelItem.state = showLabel ? .on : .off

        let menu = NSMenu()
        menu.addItem(labelItem)
        if #available(macOS 13.0, *) {
            loginItem.target = self
            menu.addItem(loginItem)
            menu.addItem(.separator())
            menu.delegate = self
        }
        menu.addItem(NSMenuItem(title: "Quit UTCie", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        update()
        scheduleNextTick()
    }

    // Fire right at the start of each minute so the display never lags.
    private func scheduleNextTick() {
        let now = Date()
        let next = Calendar(identifier: .gregorian).nextDate(
            after: now, matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(60)
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            self?.update()
            self?.scheduleNextTick()
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func update() {
        let time = formatter.string(from: Date())
        statusItem.button?.title = showLabel ? "\(time) UTC" : time
    }

    private static let showLabelKey = "showUTCLabel"

    private var showLabel: Bool {
        get { UserDefaults.standard.bool(forKey: Self.showLabelKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.showLabelKey) }
    }

    private lazy var labelItem = NSMenuItem(
        title: "Show “UTC” Label", action: #selector(toggleLabel), keyEquivalent: "")

    @objc private func toggleLabel() {
        showLabel.toggle()
        labelItem.state = showLabel ? .on : .off
        update()
    }

    // Launch at Login is on by default: register once on the very first run, then never
    // override the user's choice again (they may turn it off in the menu or System Settings).
    private func enableLoginItemOnFirstLaunch() {
        let key = "didSetDefaultLoginItem"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        if #available(macOS 13.0, *), SMAppService.mainApp.status != .enabled {
            try? SMAppService.mainApp.register()
        }
    }

    private lazy var loginItem = NSMenuItem(
        title: "Launch at Login", action: #selector(toggleLoginItem), keyEquivalent: "")

    @objc private func toggleLoginItem() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
    }
}

extension AppDelegate: NSMenuDelegate {
    // Reflect the real state each time the menu opens (the user can also change it in System Settings).
    func menuNeedsUpdate(_ menu: NSMenu) {
        if #available(macOS 13.0, *) {
            loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
