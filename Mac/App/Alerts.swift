import Foundation

struct Alert: Equatable {
    let title: String
    let body: String
}

/// What has already been seen, so each problem is announced once, also across restarts of the app.
struct AlertMemory: Codable, Equatable {
    var lastRun: [String: Int] = [:]
    var overdue: Set<String> = []
    var diskProblem = false

    /// Compares with what was seen before. With no memory yet, old problems are noted and not announced.
    static func update(_ old: AlertMemory?, with o: Overview) -> (memory: AlertMemory, alerts: [Alert]) {
        var new = AlertMemory()
        var alerts: [Alert] = []
        if let problem = o.disk.problem {
            new.diskProblem = true
            if old?.diskProblem == false { alerts.append(Alert(title: "Backup disk problem", body: problem)) }
        }
        for s in o.systems {
            new.lastRun[s.id] = s.last?.id
            // A backup that is being retried hides OVERDUE for a moment. That is not a recovery.
            if s.state == .overdue || (s.active != nil && old?.overdue.contains(s.id) == true) { new.overdue.insert(s.id) }
            guard let old, s.enabled else { continue }
            if let run = s.last, run.status == "failed", run.id != old.lastRun[s.id] {
                alerts.append(Alert(title: "\(s.name) backup failed", body: run.message))
            } else if s.state == .overdue, !old.overdue.contains(s.id) {
                alerts.append(Alert(title: "\(s.name) is overdue", body: "There is no recent good backup."))
            }
        }
        return (new, alerts)
    }
}
