import SwiftUI

/// What opens under the menu bar icon.
struct MenuPanel: View {
    @EnvironmentObject private var monitor: Monitor
    @State private var showSettings = false

    var body: some View {
        let (accent, accent2) = Deck.accents(monitor.overview?.accent ?? 0)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                (Text("SOTERIA").foregroundStyle(Deck.text) + Text("//").foregroundStyle(accent)).font(Deck.disp(18))
                Spacer()
                if monitor.configured {
                    BarButton(symbol: "arrow.clockwise", help: "Check now", accent: accent, action: monitor.refresh)
                        .opacity(monitor.refreshing ? 0.4 : 1)
                    BarButton(symbol: showSettings ? "xmark" : "gearshape", help: showSettings ? "Close settings" : "Settings", accent: accent) {
                        showSettings.toggle()
                    }
                }
            }
            HStack(spacing: 6) {
                Rectangle().fill(accent).frame(width: 110, height: 2)
                Rectangle().fill(accent2).frame(width: 34, height: 2)
                Rectangle().fill(accent.opacity(0.45)).frame(height: 1)
            }
            if showSettings || !monitor.configured {
                SettingsForm(accent: accent) { showSettings = false }
            } else {
                StatusPanel(overview: monitor.overview, verdict: monitor.verdict, problem: monitor.problem, lastContact: monitor.lastContact,
                            alertsBlocked: monitor.alertsBlocked)
            }
            HStack {
                if monitor.configured {
                    Button("OPEN SOTERIA", action: monitor.openSoteria).buttonStyle(DeckButton(accent: accent, primary: !showSettings))
                }
                Spacer()
                Button("QUIT") { NSApp.terminate(nil) }.buttonStyle(DeckButton(accent: accent))
            }
        }
        .padding(16)
        .frame(width: 350)
        .background(Deck.bg)
        .environment(\.colorScheme, .dark)
        .onAppear { monitor.panel(open: true) }
        .onDisappear { monitor.panel(open: false) }
    }
}

private struct BarButton: View {
    let symbol: String
    let help: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 18, height: 18) }
            .buttonStyle(.plain)
            .foregroundStyle(accent)
            .help(help)
            .accessibilityLabel(help)
    }
}

struct StatusPanel: View {
    let overview: Overview?
    let verdict: Verdict?
    let problem: String?
    let lastContact: Date?
    var alertsBlocked = false
    var now = Date.now

    var body: some View {
        let (accent, accent2) = Deck.accents(overview?.accent ?? 0)
        VStack(alignment: .leading, spacing: 12) {
            headline(accent2)
            if let o = overview {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(o.enabled) { SystemRow(system: $0, now: now) }
                    let off = o.systems.count - o.enabled.count
                    if off > 0 { Text("\(off) turned off").foregroundStyle(Deck.dim) }
                }
                .opacity(problem == nil ? 1 : 0.5)
                Rectangle().fill(Deck.line).frame(height: 1)
                VStack(spacing: 5) {
                    if let next = o.nextUp, let at = next.nextRun {
                        KeyValue("Next", "\(next.name) \(Words.when(at, tz: o.tz, now: now))")
                    }
                    KeyValue("Used by backups", Words.size(o.used))
                    if o.disk.total > 0 {
                        KeyValue("Disk free", "\(Words.size(o.disk.free)) of \(Words.size(o.disk.total))")
                        Meter(value: 1 - o.disk.free / o.disk.total, color: o.disk.problem == nil ? accent : Deck.danger)
                    }
                }
            }
            if alertsBlocked {
                Text("Alerts are blocked. Allow Soteria in System Settings > Notifications.").foregroundStyle(Deck.yellow)
            }
        }
        .font(Deck.mono(13))
        .foregroundStyle(Deck.text)
    }

    private func headline(_ accent2: Color) -> some View {
        let v = verdict
            ?? problem.map { Verdict("NOT CONNECTED", $0, .off) }
            ?? Verdict("CONNECTING", "Asking the server", .off)
        return VStack(alignment: .leading, spacing: 5) {
            Text(v.title).font(Deck.disp(21)).foregroundStyle(v.level == .off ? Deck.label : v.level.color)
            Text(v.detail).foregroundStyle(Deck.label).fixedSize(horizontal: false, vertical: true)
            if problem != nil, let lastContact {
                Text("Last answer \(Words.ago(lastContact.timeIntervalSince1970, now: now))").foregroundStyle(Deck.dim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Cut(corner: 14).fill(LinearGradient(colors: [accent2.opacity(0.17), .clear], startPoint: .top, endPoint: .bottom)))
        .background(Deck.panel, in: Cut(corner: 14))
        .overlay(Cut(corner: 14).strokeBorder(v.level == .bad ? Deck.danger : Deck.line, lineWidth: 1.5))
        .overlay(alignment: .topLeading) { Rectangle().fill(accent2).frame(width: 40, height: 3).offset(x: 24) }
    }
}

private struct SystemRow: View {
    let system: Overview.System
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Cut(corner: 3).fill(system.state.level.color).frame(width: 9, height: 9)
                Text(system.name).font(Deck.disp(12))
                Spacer()
                Text(system.state == .ok ? Words.ago(system.lastGood, now: now) : system.state.label)
                    .foregroundStyle(system.state == .ok ? Deck.label : system.state.level.color)
            }
            if let note {
                Text(note).font(Deck.mono(12)).foregroundStyle(Deck.label).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true).padding(.leading, 17)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(system.state.label)
    }

    private var note: String? {
        switch system.state {
        case .failed, .notice: system.last?.message
        case .overdue: "Last good backup \(Words.ago(system.lastGood, now: now))"
        case .running: system.step.isEmpty ? nil : system.step
        case .setup: "Fill in first: \(system.missing.joined(separator: ", "))"
        default: nil
        }
    }
}

private struct KeyValue: View {
    let key: String, value: String
    init(_ key: String, _ value: String) { (self.key, self.value) = (key, value) }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key).foregroundStyle(Deck.label)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
    }
}

private struct Meter: View {
    let value: Double
    let color: Color
    var body: some View {
        Rectangle().fill(Color.black).frame(height: 7)
            .overlay { GeometryReader { g in Rectangle().fill(color).frame(width: g.size.width * min(max(value, 0), 1)) } }
            .border(Deck.line)
            .accessibilityHidden(true)
    }
}
