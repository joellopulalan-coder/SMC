import Foundation

/// Looks on GitHub whether there is a newer version. Off until the user turns it on, and it only
/// tells: downloading and installing stay up to the user. This is the app's only network access.
final class UpdateChecker: ObservableObject {
    static let enabledKey = "updateCheck"
    static let releasePage = URL(string: "https://github.com/joellopulalan-coder/SMC/releases/latest")!
    private static let endpoint = URL(string: "https://api.github.com/repos/joellopulalan-coder/SMC/releases/latest")!
    private static let attemptKey = "updateLastAttempt", latestKey = "updateLatestVersion"
    private static let interval: TimeInterval = 24 * 3600

    enum Status { case idle, checking, upToDate, failed }
    typealias Fetch = (URLRequest, @escaping (Data?, Int?) -> Void) -> Void

    let current: String
    @Published private(set) var status = Status.idle
    /// The newer version, or nil when there is none (or none that we know of).
    @Published private(set) var available: String?

    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: Self.enabledKey)
            if enabled { return check() }
            requestID += 1 // drops the answer of a request that is still under way
            status = .idle
            found(nil)
        }
    }

    private var requestID = 0
    private let defaults: UserDefaults
    private let fetch: Fetch

    init(current: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
         defaults: UserDefaults = .standard, fetch: @escaping Fetch = UpdateChecker.download) {
        self.current = current
        self.defaults = defaults
        self.fetch = fetch
        enabled = defaults.bool(forKey: Self.enabledKey)
        // Remembered from an earlier check; no longer newer once that version is installed.
        if enabled, let known = defaults.string(forKey: Self.latestKey), Self.isNewer(known, than: current) {
            available = known
        }
    }

    /// Called when the dashboard or the menu bar panel comes to the front, so it needs no timer of its own.
    func checkIfDue(now: Date = Date()) {
        guard enabled else { return }
        if let last = defaults.object(forKey: Self.attemptKey) as? Date,
           now >= last, now.timeIntervalSince(last) < Self.interval { return }
        check(now: now)
    }

    /// Also works while the automatic check is off: then the user clicked the button.
    func check(now: Date = Date()) {
        #if !RENDER
        guard status != .checking else { return }
        status = .checking
        requestID += 1
        let id = requestID
        defaults.set(now, forKey: Self.attemptKey) // failed attempts count too, or an offline Mac keeps trying
        var request = URLRequest(url: Self.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SMC-Fan", forHTTPHeaderField: "User-Agent") // the default one names the macOS version
        request.setValue("en", forHTTPHeaderField: "Accept-Language") // and this one the user's languages
        fetch(request) { [weak self] data, code in
            guard let self, id == requestID else { return }
            guard code == 200, let data, let version = Self.version(inRelease: data) else {
                status = .failed
                return
            }
            found(Self.isNewer(version, than: current) ? version : nil)
            status = .upToDate
        }
        #endif
    }

    private func found(_ version: String?) {
        defaults.set(enabled ? version : nil, forKey: Self.latestKey) // off: only for as long as the app runs
        if available != version { available = version }
    }

    /// Without cookies or a cache on disk. Calls back on the main queue.
    private static func download(_ request: URLRequest, then: @escaping (Data?, Int?) -> Void) {
        let session = URLSession(configuration: .ephemeral)
        session.dataTask(with: request) { data, response, _ in
            DispatchQueue.main.async { then(data, (response as? HTTPURLResponse)?.statusCode) }
        }.resume()
        session.finishTasksAndInvalidate()
    }

    /// "1.4.0" from GitHub's answer; nil for anything that isn't a plain version number.
    static func version(inRelease data: Data) -> String? {
        struct Release: Decodable { let tag_name: String }
        guard let tag = try? JSONDecoder().decode(Release.self, from: data).tag_name else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return numbers(version) == nil ? nil : version
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        guard let a = numbers(a), let b = numbers(b) else { return false }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        let values = parts.compactMap { part in
            (1...6).contains(part.count) && part.allSatisfy { ("0"..."9").contains($0) } ? Int(part) : nil
        }
        return values.count == parts.count ? values : nil
    }
}
