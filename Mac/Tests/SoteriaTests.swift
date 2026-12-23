import AppKit
import SwiftUI
import XCTest

/// `overview.json` is a real answer from Soteria: two good backups, one failed, the rest off.
private func fixture(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> Overview {
    let url = Bundle(for: OverviewTests.self).url(forResource: "overview", withExtension: "json")!
    var o = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    change(&o)
    return try Overview.decode(JSONSerialization.data(withJSONObject: o))
}

private func edit(_ o: inout [String: Any], _ id: String, _ values: [String: Any]) {
    o["systems"] = (o["systems"] as! [[String: Any]]).map { $0["id"] as? String == id ? $0.merging(values) { $1 } : $0 }
}

private func aRun(_ id: Int, _ status: String) -> [String: Any] {
    ["id": id, "status": status, "started": 1.0, "finished": 2.0, "message": "why"]
}

final class OverviewTests: XCTestCase {
    func testReadsARealAnswer() throws {
        let o = try fixture()
        XCTAssertEqual(o.systems.count, 10)
        XCTAssertEqual(o.enabled.map(\.id), ["pihole", "unraid-appdata", "unraid-config"])
        XCTAssertNotNil(o.enabled[1].lastGood)
        XCTAssertNotNil(o.nextUp)
        XCTAssertEqual(Verdict(o), Verdict("1 FAILED", "PI-HOLE", .bad))
    }

    func testVerdicts() throws {
        func verdict(_ states: [String: String], disk: [String: Any] = [:]) throws -> Verdict {
            Verdict(try fixture { o in
                edit(&o, "pihole", ["state": "ok"])
                for (id, s) in states { edit(&o, id, ["state": s]) }
                o["disk"] = (o["disk"] as! [String: Any]).merging(disk) { $1 }
            })
        }
        XCTAssertEqual(try verdict([:]).title, "ALL CLEAR")
        XCTAssertEqual(try verdict(["pihole": "notice"]).level, .ok)
        XCTAssertEqual(try verdict(["pihole": "running"]).title, "ALL CLEAR")
        XCTAssertEqual(try verdict(["pihole": "waiting"]).title, "1 WITHOUT BACKUP")
        XCTAssertEqual(try verdict(["pihole": "waiting", "unraid-config": "setup"]).title, "1 TO SET UP")
        XCTAssertEqual(try verdict(["pihole": "overdue", "unraid-config": "failed"]).title, "1 FAILED")
        XCTAssertEqual(try verdict(["pihole": "overdue"]).title, "1 OVERDUE")
        XCTAssertEqual(try verdict([:], disk: ["mounted": false]).level, .bad)
        XCTAssertEqual(try verdict(["pihole": "failed"], disk: ["problem": "full"]), Verdict("DISK PROBLEM", "full", .bad))
        XCTAssertEqual(try verdict(["pihole": "something new"]).title, "ALL CLEAR")
    }

    func testNothingTurnedOn() throws {
        let o = try fixture { o in
            for id in ["pihole", "unraid-appdata", "unraid-config"] { edit(&o, id, ["enabled": false, "state": "off"]) }
        }
        XCTAssertEqual(Verdict(o).title, "NOTHING IS ON")
    }

    func testWords() {
        let noon = Date(timeIntervalSince1970: 1_798_045_200)  // 2026-12-23 12:00 in New York
        let ts = noon.timeIntervalSince1970
        XCTAssertEqual(Words.when(ts + 14 * 3600, tz: "America/New_York", now: noon), "tomorrow 02:00")
        XCTAssertEqual(Words.when(ts - 13 * 3600, tz: "America/New_York", now: noon), "yesterday 23:00")
        XCTAssertEqual(Words.when(ts + 4 * 86400, tz: "America/New_York", now: noon), "Sun, Dec 27, 12:00")
        XCTAssertEqual(Words.ago(ts - 3700, now: noon), "1 h 1 min ago")
        XCTAssertEqual(Words.ago(nil), "never")
        XCTAssertEqual(Words.size(9_000_000), "8.6 MB")
        XCTAssertEqual(Words.size(693), "693 B")
    }

    func testAddresses() {
        XCTAssertEqual(Address.parse("tower")?.absoluteString, "http://tower:8484")
        XCTAssertEqual(Address.parse(" tower:9000 ")?.absoluteString, "http://tower:9000")
        XCTAssertEqual(Address.parse("http://192.0.2.7:8484/#/log")?.absoluteString, "http://192.0.2.7:8484")
        XCTAssertEqual(Address.parse("https://soteria.example/")?.absoluteString, "https://soteria.example")
        for bad in ["", "   ", "ftp://tower", "http://"] { XCTAssertNil(Address.parse(bad), bad) }
    }
}

final class AlertTests: XCTestCase {
    private func see(_ memory: AlertMemory?, _ system: [String: Any]) throws -> (memory: AlertMemory, alerts: [Alert]) {
        AlertMemory.update(memory, with: try fixture { edit(&$0, "pihole", system) })
    }

    func testAFailureIsAnnouncedOnce() throws {
        var (memory, alerts) = try see(nil, ["state": "failed", "last": aRun(5, "failed")])
        XCTAssertEqual(alerts, [], "old problems are not announced on the first look")
        (memory, alerts) = try see(memory, ["state": "failed", "last": aRun(5, "failed")])
        XCTAssertEqual(alerts, [])
        (memory, alerts) = try see(memory, ["state": "failed", "last": aRun(6, "failed")])
        XCTAssertEqual(alerts, [Alert(title: "PI-HOLE backup failed", body: "why")])
        (memory, alerts) = try see(memory, ["state": "ok", "last": aRun(7, "ok")])
        XCTAssertEqual(alerts, [])
        XCTAssertEqual(try see(memory, ["state": "off", "enabled": false, "last": aRun(8, "failed")]).alerts, [])
    }

    func testTheVeryFirstBackupFailing() throws {
        let memory = try see(nil, ["state": "waiting", "last": NSNull()]).memory
        XCTAssertEqual(try see(memory, ["state": "failed", "last": aRun(1, "failed")]).alerts.count, 1)
    }

    func testOverdueIsAnnouncedOnceAlsoWhileRetrying() throws {
        var (memory, alerts) = try see(nil, ["state": "ok", "last": aRun(5, "ok")])
        (memory, alerts) = try see(memory, ["state": "overdue", "last": aRun(5, "ok")])
        XCTAssertEqual(alerts.map(\.title), ["PI-HOLE is overdue"])
        (memory, alerts) = try see(memory, ["state": "running", "last": aRun(5, "ok"), "active": aRun(6, "running")])
        (memory, alerts) = try see(memory, ["state": "overdue", "last": aRun(5, "ok")])
        XCTAssertEqual(alerts, [])
        (memory, alerts) = try see(memory, ["state": "ok", "last": aRun(7, "ok")])
        XCTAssertEqual(try see(memory, ["state": "overdue", "last": aRun(7, "ok")]).alerts.count, 1)
    }

    func testDiskProblem() throws {
        func look(_ m: AlertMemory?, _ problem: Any) throws -> (memory: AlertMemory, alerts: [Alert]) {
            AlertMemory.update(m, with: try fixture { o in
                o["disk"] = (o["disk"] as! [String: Any]).merging(["problem": problem]) { $1 }
            })
        }
        var (memory, alerts) = try look(nil, NSNull())
        (memory, alerts) = try look(memory, "full")
        XCTAssertEqual(alerts, [Alert(title: "Backup disk problem", body: "full")])
        XCTAssertEqual(try look(memory, "full").alerts, [])
    }
}

/// Answers requests in place of a server.
private final class Stub: URLProtocol {
    static var handle: (URLRequest) -> (Int, [String: String], String) = { _ in (500, [:], "") }
    static var seen: [String] = []
    static var configuration: URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.protocolClasses = [Stub.self]
        return c
    }

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        Stub.seen.append(request.url!.path)
        let (status, headers, body) = Stub.handle(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class ClientTests: XCTestCase {
    private var overview = ""

    override func setUpWithError() throws {
        Stub.seen = []
        overview = try String(contentsOf: Bundle(for: Self.self).url(forResource: "overview", withExtension: "json")!, encoding: .utf8)
    }

    private func client() -> SoteriaClient {
        SoteriaClient(base: URL(string: "http://soteria.test")!, password: "pw", configuration: Stub.configuration)
    }

    private func expect(_ expected: ClientError, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await client().overview()
            XCTFail("no error", file: file, line: line)
        } catch { XCTAssertEqual(error as? ClientError, expected, file: file, line: line) }
    }

    func testSignsInOnceAndAgainWhenTheSessionEnds() async throws {
        var valid = 1
        Stub.handle = { [overview] r in
            switch r.url!.path {
            case "/api/session": return (200, [:], #"{"setup": false}"#)
            case "/api/login":
                XCTAssertEqual(r.value(forHTTPHeaderField: "X-Soteria"), "1")
                return (200, ["Set-Cookie": "soteria=t\(valid); HttpOnly; Path=/"], "{}")
            default: return r.value(forHTTPHeaderField: "Cookie") == "soteria=t\(valid)" ? (200, [:], overview) : (401, [:], "{}")
            }
        }
        let c = client()
        _ = try await c.overview()
        _ = try await c.overview()
        XCTAssertEqual(Stub.seen, ["/api/session", "/api/login", "/api/overview", "/api/overview"])
        valid = 2
        _ = try await c.overview()
        XCTAssertEqual(Stub.seen.suffix(4), ["/api/overview", "/api/session", "/api/login", "/api/overview"])
    }

    func testRefusals() async {
        for (code, error) in [(401, ClientError.wrongPassword), (429, .tooManyTries), (500, .server(500))] {
            Stub.handle = { $0.url!.path == "/api/login" ? (code, [:], "{}") : (200, [:], #"{"setup": false}"#) }
            await expect(error)
        }
        Stub.handle = { _ in (200, [:], #"{"setup": true}"#) }
        await expect(.notSetUp)
    }

    func testThePasswordOnlyGoesToSoteria() async {
        Stub.handle = { _ in (200, [:], "<html>Some other page</html>") }
        await expect(.notSoteria)
        Stub.handle = { _ in (301, ["Location": "https://elsewhere.test/"], "") }
        await expect(.redirect("elsewhere.test"))
        XCTAssertFalse(Stub.seen.contains("/api/login"))
    }

    /// Runs against a real server: TEST_RUNNER_SOTERIA_URL=... TEST_RUNNER_SOTERIA_PASSWORD=... xcodebuild test
    func testLiveServer() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let url = env["SOTERIA_URL"].flatMap(Address.parse), let password = env["SOTERIA_PASSWORD"] else {
            throw XCTSkip("SOTERIA_URL is not set")
        }
        let o = try await SoteriaClient(base: url, password: password).overview()
        XCTAssertFalse(o.systems.isEmpty)
        do {
            _ = try await SoteriaClient(base: url, password: "not the password").overview()
            XCTFail("a wrong password was accepted")
        } catch { XCTAssertEqual(error as? ClientError, .wrongPassword) }
    }
}

/// Draws the panel and icons to PNG files, for the README and for looking at changes:
/// TEST_RUNNER_PICTURES=/some/folder xcodebuild test
final class Pictures: XCTestCase {
    @MainActor
    func testDraw() throws {
        guard let folder = ProcessInfo.processInfo.environment["PICTURES"] else { throw XCTSkip("PICTURES is not set") }
        let out = URL(fileURLWithPath: folder)
        let fonts = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../App/Fonts")
        for f in ["Orbitron.ttf", "ShareTechMono-Regular.ttf"] {
            CTFontManagerRegisterFontsForURL(fonts.appending(path: f) as CFURL, .process, nil)
        }
        let bad = try fixture()
        let now = Date(timeIntervalSince1970: (bad.enabled[1].lastGood ?? 0) + 15000)
        let good = try fixture { edit(&$0, "pihole", ["state": "ok", "last_good": now.timeIntervalSince1970 - 16000]) }
        let mixed = try fixture {
            edit(&$0, "pihole", ["state": "overdue"])
            edit(&$0, "unraid-appdata", ["state": "running", "step": "copying plex", "active": aRun(9, "running")])
            edit(&$0, "unraid-config", ["state": "notice", "last": aRun(8, "notice")])
        }
        func panel(_ o: Overview?, _ problem: String? = nil) -> some View {
            StatusPanel(overview: o, verdict: problem == nil ? o.map(Verdict.init) : nil, problem: problem,
                        lastContact: now.addingTimeInterval(-500), alertsBlocked: problem != nil, now: now)
                .padding(16).frame(width: 350).background(Deck.bg).environment(\.colorScheme, .dark)
        }
        try save(HStack(alignment: .top, spacing: 12) {
            panel(good); panel(bad); panel(mixed); panel(good, "The server refused the connection. Is Soteria running?")
        }.padding(12).background(.gray), to: out.appending(path: "panels.png"))
        let row = HStack(spacing: 12) { ForEach(Glyph.allCases, id: \.self) { Image(nsImage: $0.image) } }.padding(6)
        try save(VStack(spacing: 0) {
            row.foregroundStyle(.black).background(Color(white: 0.92))
            row.foregroundStyle(.white).background(Color(white: 0.15))
        }, to: out.appending(path: "icons.png"), scale: 6)
    }

    @MainActor
    private func save(_ view: some View, to url: URL, scale: CGFloat = 2) throws {
        let r = ImageRenderer(content: view)
        r.scale = scale
        let rep = NSBitmapImageRep(cgImage: try XCTUnwrap(r.cgImage))
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
    }
}
