import Foundation

// Tests App/UpdateChecker.swift without the network. Run through Scripts/test.sh.
@main
struct UpdateTests {
    static var failures = 0

    static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        if !ok { failures += 1; print("Tests/UpdateTests.swift:\(line): failed: \(what)") }
    }

    static func main() {
        versions()
        checker()
        lateAnswer()
        print(failures == 0 ? "updates: all checks passed" : "updates: \(failures) checks failed")
        exit(failures == 0 ? 0 : 1)
    }

    static func versions() {
        let newer = UpdateChecker.isNewer
        check(newer("1.4.0", "1.3.0"), "newer minor")
        check(newer("1.10.0", "1.9.0"), "10 is more than 9")
        check(newer("2.0", "1.9.9"), "different length")
        check(!newer("1.4.0", "1.4.0"), "same")
        check(!newer("1.4", "1.4.0"), "same with a missing part")
        check(!newer("1.3.9", "1.4.0"), "older")
        check(!newer("latest", "1.4.0") && !newer("1.5.0", "?"), "not a version")

        func tag(_ t: String) -> String? { UpdateChecker.version(inRelease: Data("{\"tag_name\": \"\(t)\"}".utf8)) }
        check(tag("v1.4.0") == "1.4.0", "tag with v")
        check(tag("1.4.0") == "1.4.0", "tag without v")
        for bad in ["v1.4.0-beta", "", "v", "1..2", "1.2.3.4.5", "-1.0", "1.٤", "9999999999999999999.0", "../../x"] {
            check(tag(bad) == nil, "refuses \(bad)")
        }
        check(UpdateChecker.version(inRelease: Data("<html>".utf8)) == nil, "not JSON")
    }

    static func checker() {
        let suite = CommandLine.arguments[1] // a settings file in the temporary folder of test.sh
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var requests: [URLRequest] = []
        var answer: (Data?, Int?) = (Data("{\"tag_name\": \"v1.4.0\"}".utf8), 200)
        func make(_ current: String) -> UpdateChecker {
            UpdateChecker(current: current, defaults: defaults) { request, then in
                requests.append(request)
                then(answer.0, answer.1)
            }
        }
        let start = Date()

        let updates = make("1.3.0")
        check(!updates.enabled, "off by default")
        updates.checkIfDue(now: start)
        check(requests.isEmpty, "no requests while off")

        updates.enabled = true
        check(requests.count == 1 && updates.available == "1.4.0", "turning it on checks right away")
        check(requests[0].url?.host == "api.github.com" && requests[0].httpBody == nil, "only asks GitHub")
        updates.checkIfDue(now: start + 23 * 3600)
        check(requests.count == 1, "at most once a day")
        check(make("1.3.0").available == "1.4.0", "remembered after a restart")
        check(make("1.4.0").available == nil, "gone after updating")

        answer = (nil, nil)
        updates.checkIfDue(now: start + 25 * 3600)
        check(requests.count == 2 && updates.status == .failed, "checks again a day later")
        check(updates.available == "1.4.0", "a failed check keeps what we knew")
        updates.checkIfDue(now: start + 26 * 3600)
        check(requests.count == 2, "a failed check doesn't retry right away")
        updates.checkIfDue(now: start - 48 * 3600)
        check(requests.count == 3, "a clock set back doesn't block checking")

        answer = (Data("{\"message\": \"rate limit\"}".utf8), 403)
        updates.check()
        check(updates.status == .failed, "refused by GitHub")

        updates.enabled = false
        check(updates.available == nil && make("1.3.0").available == nil, "off forgets the result")
        check(updates.status == .idle, "off doesn't claim you have the newest version")
        updates.checkIfDue(now: start + 99 * 3600)
        check(requests.count == 4, "off again: no requests")
        answer = (Data("{\"tag_name\": \"v1.3.0\"}".utf8), 200)
        updates.check()
        check(requests.count == 5 && updates.available == nil && updates.status == .upToDate, "the button works while off")
        answer = (Data("{\"tag_name\": \"v1.4.0\"}".utf8), 200)
        updates.check()
        check(updates.available == "1.4.0" && defaults.string(forKey: "updateLatestVersion") == nil, "off keeps nothing")
    }

    static func lateAnswer() {
        let suite = CommandLine.arguments[1] + "-late"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let release = Data("{\"tag_name\": \"v1.5.0\"}".utf8)
        var waiting: [(Data?, Int?) -> Void] = []
        let updates = UpdateChecker(current: "1.4.0", defaults: defaults) { waiting.append($1) }

        updates.enabled = true
        check(updates.status == .checking, "waiting for the answer")
        updates.enabled = false
        waiting[0](release, 200)
        check(updates.available == nil && updates.status == .idle, "an answer after turning it off is dropped")

        updates.enabled = true
        updates.enabled = false
        updates.enabled = true
        waiting[1](nil, nil)
        check(updates.status == .checking, "an older answer doesn't end the new request")
        waiting[2](release, 200)
        check(waiting.count == 3 && updates.available == "1.5.0", "the newest request counts")
    }
}
