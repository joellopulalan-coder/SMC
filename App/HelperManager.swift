import AppKit
import ServiceManagement

/// Manages the root daemon (a LaunchDaemon) that drives the fans, and "open at login".
final class HelperManager: ObservableObject {
    enum State { case notInstalled, outdated, stopped, running }

    static let helperPath = "/Library/PrivilegedHelperTools/smcfand"
    static let plistPath = "/Library/LaunchDaemons/local.smcfan.plist"
    static let lockPath = "/var/run/smcfan.lock"

    #if RENDER
    static var shown = State.running // what Scripts/render.sh draws
    #endif
    @Published private(set) var state: State = .notInstalled
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var lastError: String? // of installing or removing the service
    @Published private(set) var loginError: String?

    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 1 // lets macOS coalesce wake-ups
    }

    var statusText: String {
        switch state {
        case .notInstalled: tr("Background service not installed")
        case .outdated: tr("Update available for the background service")
        case .stopped: tr("Background service stopped")
        case .running: tr("Background service running")
        }
    }

    func refresh() {
        // Assigning a published value redraws every view that uses it, even when it stays the same.
        let newState = Self.currentState()
        if state != newState { state = newState }
        let atLogin = SMAppService.mainApp.status == .enabled
        if launchAtLogin != atLogin { launchAtLogin = atLogin }
    }

    private static func currentState() -> State {
        #if RENDER
        return shown
        #else
        let fm = FileManager.default
        guard fm.fileExists(atPath: plistPath), fm.fileExists(atPath: helperPath) else { return .notInstalled }
        if let bundled = Bundle.main.path(forResource: "smcfand", ofType: nil),
           !fm.contentsEqual(atPath: bundled, andPath: helperPath) {
            return .outdated
        }
        return daemonHoldsLock() ? .running : .stopped
        #endif
    }

    /// The daemon holds an exclusive flock for as long as it runs.
    private static func daemonHoldsLock() -> Bool {
        let fd = open(lockPath, O_RDONLY)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        if flock(fd, LOCK_SH | LOCK_NB) == 0 {
            flock(fd, LOCK_UN)
            return false
        }
        return true
    }

    func install() -> Bool {
        guard let script = Bundle.main.path(forResource: "install", ofType: "sh"),
              let daemon = Bundle.main.path(forResource: "smcfand", ofType: nil) else {
            lastError = tr("Installation files are missing from the app.")
            return false
        }
        guard runPrivileged([script, daemon, NSUserName()]) else { return false }
        // The service needs a moment to start. Without waiting, the app would say it has stopped.
        for _ in 0..<20 where state == .stopped {
            usleep(100_000)
            refresh()
        }
        return true
    }

    func uninstall() {
        guard let script = Bundle.main.path(forResource: "uninstall", ofType: "sh") else { return }
        _ = runPrivileged([script])
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = tr("Couldn't change open at login: %@", error.localizedDescription)
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Runs a script as root through the standard macOS password prompt.
    private func runPrivileged(_ args: [String]) -> Bool {
        let shell = (["/bin/sh"] + args).map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            .joined(separator: " ")
        let escaped = shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let source = "do shell script \"\(escaped)\" with administrator privileges"

        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        defer { refresh() }
        if let error {
            // -128: the user cancelled the password prompt
            if (error[NSAppleScript.errorNumber] as? Int) != -128 {
                lastError = error[NSAppleScript.errorMessage] as? String ?? tr("Unknown error")
            }
            return false
        }
        lastError = nil
        return true
    }
}
