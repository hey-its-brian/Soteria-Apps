import Foundation

/// Times and sizes, worded like the server's page and in the server's time zone.
enum Words {
    static func span(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        switch s {
        case ..<60: return "\(s) s"
        case ..<3600: return "\(s / 60) min"
        case ..<86400: return "\(s / 3600) h \(s % 3600 / 60) min"
        default: return "\(s / 86400) d \(s % 86400 / 3600) h"
        }
    }

    static func ago(_ ts: Double?, now: Date = .now) -> String {
        ts.map { span(now.timeIntervalSince1970 - $0) + " ago" } ?? "never"
    }

    static func when(_ ts: Double, tz: String, now: Date = .now) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: tz) ?? .current
        let date = Date(timeIntervalSince1970: ts)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = cal
        f.timeZone = cal.timeZone
        f.dateFormat = "HH:mm"
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day
        switch days {
        case -1: return "yesterday \(f.string(from: date))"
        case 0: return "today \(f.string(from: date))"
        case 1: return "tomorrow \(f.string(from: date))"
        default:
            f.dateFormat = "EEE, MMM d, HH:mm"
            return f.string(from: date)
        }
    }

    static func size(_ bytes: Double) -> String {
        var n = bytes, unit = 0
        while n >= 1024, unit < 4 { n /= 1024; unit += 1 }
        return String(format: n < 10 && unit > 0 ? "%.1f %@" : "%.0f %@", n, ["B", "KB", "MB", "GB", "TB"][unit])
    }
}
