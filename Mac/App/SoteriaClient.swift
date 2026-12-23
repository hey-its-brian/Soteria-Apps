import Foundation

enum ClientError: LocalizedError, Equatable {
    case wrongPassword
    case tooManyTries
    case notSetUp
    case redirect(String)
    case notSoteria
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .wrongPassword: "Soteria did not accept the password."
        case .tooManyTries: "Too many wrong passwords. Wait five minutes, then try again."
        case .notSetUp: "Soteria has no password yet. Open it in a browser to choose one."
        case .redirect(let to): "That address forwards to \(to). Use that one instead."
        case .notSoteria: "Something answered at that address, but it is not Soteria."
        case .server(let code): "Soteria answered with error \(code)."
        }
    }
}

/// Signs in with the web password and reads the overview. It never changes anything on the server.
actor SoteriaClient {
    let base: URL
    private let password: String
    private let session: URLSession
    private var cookie: String?

    init(base: URL, password: String, configuration: URLSessionConfiguration = .ephemeral) {
        self.base = base
        self.password = password
        configuration.httpShouldSetCookies = false  // the one cookie is handled below
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForRequest = 15
        session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    func overview() async throws -> Overview {
        if cookie == nil { try await signIn() }
        var (status, data) = try await send("api/overview")
        if status == 401 {  // the session ran out, or the password was reset
            try await signIn()
            (status, data) = try await send("api/overview")
        }
        guard status == 200 else { throw status == 404 ? ClientError.notSoteria : .server(status) }
        do { return try Overview.decode(data) } catch { throw ClientError.notSoteria }
    }

    private func signIn() async throws {
        cookie = nil
        // Ask who is there before sending a password.
        struct Session: Decodable { let setup: Bool }
        let (status, data) = try await send("api/session")
        guard status == 200, let s = try? JSONDecoder().decode(Session.self, from: data) else {
            throw status >= 500 ? ClientError.server(status) : .notSoteria
        }
        if s.setup { throw ClientError.notSetUp }
        let (code, _) = try await send("api/login", body: ["password": password])
        switch code {
        case 200: if cookie == nil { throw ClientError.notSoteria }
        case 401: throw ClientError.wrongPassword
        case 429: throw ClientError.tooManyTries
        default: throw ClientError.server(code)
        }
    }

    private func send(_ path: String, body: [String: String]? = nil) async throws -> (Int, Data) {
        var r = URLRequest(url: base.appending(path: path))
        if let cookie { r.setValue(cookie, forHTTPHeaderField: "Cookie") }
        if let body {
            r.httpMethod = "POST"
            r.httpBody = try JSONEncoder().encode(body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.setValue("1", forHTTPHeaderField: "X-Soteria")
        }
        let (data, response) = try await session.data(for: r)
        guard let http = response as? HTTPURLResponse else { throw ClientError.notSoteria }
        if (300..<400).contains(http.statusCode) {
            let to = http.value(forHTTPHeaderField: "Location").flatMap { URL(string: $0, relativeTo: r.url)?.host() }
            throw ClientError.redirect(to ?? "another address")
        }
        if let set = http.value(forHTTPHeaderField: "Set-Cookie"), set.hasPrefix("soteria=") {
            cookie = String(set.prefix { $0 != ";" })
        }
        return (http.statusCode, data)
    }
}

/// Following a redirect could hand the password to another host.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse,
                    newRequest _: URLRequest) async -> URLRequest? { nil }
}

enum Address {
    /// Turns what a person types ("tower", "tower:8484", "https://soteria.lan/#/log") into a base address.
    static func parse(_ text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasScheme = t.contains("://")
        guard !t.isEmpty, var c = URLComponents(string: hasScheme ? t : "http://\(t)"),
              ["http", "https"].contains(c.scheme?.lowercased()), let host = c.host, !host.isEmpty else { return nil }
        if !hasScheme && c.port == nil { c.port = 8484 }
        c.query = nil
        c.fragment = nil
        c.user = nil
        c.password = nil
        while c.path.hasSuffix("/") { c.path.removeLast() }
        return c.url
    }
}

func explain(_ error: Error) -> String {
    guard let e = error as? URLError else { return error.localizedDescription }
    switch e.code {
    case .notConnectedToInternet:
        return "No network, or macOS is blocking Soteria. Check System Settings > Privacy & Security > Local Network."
    case .cannotFindHost, .dnsLookupFailed: return "No server has that name on this network."
    case .cannotConnectToHost: return "The server refused the connection. Is Soteria running?"
    case .timedOut: return "The server did not answer in time."
    default: return e.localizedDescription
    }
}
