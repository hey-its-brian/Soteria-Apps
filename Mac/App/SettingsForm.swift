import SwiftUI

struct SettingsForm: View {
    @EnvironmentObject private var monitor: Monitor
    let accent: Color
    let done: () -> Void

    @State private var address = ""
    @State private var password = ""
    @State private var alerts = true
    @State private var atLogin = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(monitor.configured ? "// SETTINGS" : "// CONNECT TO YOUR SERVER").font(Deck.disp(13)).foregroundStyle(accent)
            field("Server address") { TextField("tower:8484", text: $address) }
            field("Soteria password") { SecureField(monitor.configured ? "Leave empty to keep it" : "", text: $password) }
            Toggle("Alert me when a backup fails", isOn: $alerts)
            Toggle("Open at login", isOn: $atLogin)
                .onChange(of: atLogin) { _, on in
                    guard on != monitor.opensAtLogin else { return }
                    error = monitor.setOpensAtLogin(on)
                    atLogin = monitor.opensAtLogin
                }
            if let error { Text(error).foregroundStyle(Deck.danger).fixedSize(horizontal: false, vertical: true) }
            Button("SAVE AND CONNECT", action: save).buttonStyle(DeckButton(accent: accent, primary: true)).keyboardShortcut(.defaultAction)
        }
        .font(Deck.mono(13))
        .foregroundStyle(Deck.text)
        .tint(accent)
        .onAppear { (address, alerts, atLogin) = (monitor.address, monitor.alerts, monitor.opensAtLogin) }
    }

    private func field(_ label: String, @ViewBuilder input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).foregroundStyle(Deck.label)
            input()
                .textFieldStyle(.plain)
                .accessibilityLabel(label)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Color.black)
                .border(Deck.line)
        }
    }

    private func save() {
        error = monitor.save(address: address, password: password, alerts: alerts)
        if error == nil {
            password = ""
            done()
        }
    }
}
