import Foundation

/// The parts of Soteria's `GET /api/overview` that this app shows. Times are Unix seconds.
struct Overview: Decodable, Equatable {
    struct Run: Decodable, Equatable {
        let id: Int
        let status: String
        let started: Double?
        let finished: Double?
        let message: String
    }

    struct System: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let enabled: Bool
        let state: State
        let missing: [String]
        let nextRun: Double?
        let lastGood: Double?
        let last: Run?
        let active: Run?
        let step: String
    }

    struct Disk: Decodable, Equatable {
        let path: String
        let problem: String?
        let total: Double
        let free: Double
        let mounted: Bool
    }

    enum State: String, Decodable {
        case ok, notice, failed, overdue, running, queued, setup, waiting, off
        case unknown

        /// A newer server may add states. Show those as unknown and keep working.
        init(from decoder: Decoder) throws {
            self = State(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
        }

        var label: String {
            switch self {
            case .ok: "OK"
            case .notice: "NOTICE"
            case .failed: "FAILED"
            case .overdue: "OVERDUE"
            case .running: "BACKING UP"
            case .queued: "IN LINE"
            case .setup: "NEEDS SETUP"
            case .waiting: "NO BACKUP YET"
            case .off: "OFF"
            case .unknown: "UNKNOWN"
            }
        }

        var level: Level {
            switch self {
            case .ok: .ok
            case .notice, .setup, .waiting, .unknown: .warn
            case .failed, .overdue: .bad
            case .running, .queued: .live
            case .off: .off
            }
        }
    }

    let tz: String
    let systems: [System]
    let disk: Disk
    let used: Double
    let accent: Int

    var enabled: [System] { systems.filter(\.enabled) }
    var busy: Bool { systems.contains { $0.active != nil } }
    var nextUp: System? {
        enabled.filter { $0.nextRun != nil && $0.missing.isEmpty }.min { $0.nextRun! < $1.nextRun! }
    }

    static func decode(_ data: Data) throws -> Overview {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return try d.decode(Overview.self, from: data)
    }
}

enum Level { case ok, live, warn, bad, off }

/// The one-line answer. Checks in the same order as the server's dashboard, so the two agree.
struct Verdict: Equatable {
    let title: String
    let detail: String
    let level: Level

    init(_ title: String, _ detail: String, _ level: Level) {
        (self.title, self.detail, self.level) = (title, detail, level)
    }

    init(_ o: Overview) {
        func names(_ s: Overview.State) -> [String] { o.systems.filter { $0.state == s }.map(\.name) }
        let failed = names(.failed), overdue = names(.overdue), setup = names(.setup), waiting = names(.waiting)
        let on = o.enabled.count
        if let problem = o.disk.problem {
            self.init("DISK PROBLEM", problem, .bad)
        } else if !failed.isEmpty {
            self.init("\(failed.count) FAILED", failed.joined(separator: ", "), .bad)
        } else if !overdue.isEmpty {
            self.init("\(overdue.count) OVERDUE", overdue.joined(separator: ", "), .bad)
        } else if !o.disk.mounted {
            self.init("DISK NOT MAPPED", "\(o.disk.path) is not mapped to the server. Backups there are lost when the container is updated.", .bad)
        } else if on == 0 {
            self.init("NOTHING IS ON", "Open Soteria and pick the first system to set up", .warn)
        } else if !setup.isEmpty {
            self.init("\(setup.count) TO SET UP", setup.joined(separator: ", "), .warn)
        } else if !waiting.isEmpty {
            self.init("\(waiting.count) WITHOUT BACKUP", waiting.joined(separator: ", "), .warn)
        } else {
            self.init("ALL CLEAR", "\(on) \(on == 1 ? "system" : "systems") backed up on schedule", .ok)
        }
    }
}
