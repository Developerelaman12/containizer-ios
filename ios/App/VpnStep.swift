import SwiftUI

/// Leads to the VPN that the start of a game needs: one touch for every part that is still missing.
struct VpnStep: View {
    @Environment(\.openURL) private var open
    @Environment(\.scenePhase) private var phase
    @State private var installed = false
    /// The player has just been sent to the settings and only has to switch it on.
    @State private var prepared = false

    static let worked = "vpn-worked"

    var body: some View {
        let next = ClashMi.next(installed: installed, worked: prepared || UserDefaults.standard.bool(forKey: Self.worked))
        VStack(alignment: .leading, spacing: 10) {
            Text(advice(next)).font(.text)
            HStack(spacing: 12) {
                switch next {
                case .download:
                    Button(tr("Скачать Clash Mi", "Get Clash Mi")) { open(ClashMi.shop) }.buttonStyle(Pill(tint: .brand))
                case .settings:
                    Button(tr("Настроить", "Set up")) { open(ClashMi.settings) { if $0 { prepared = true } } }.buttonStyle(Pill(tint: .brand))
                case .on:
                    Button(tr("Включить VPN", "Turn on the VPN")) { open(ClashMi.on) }.buttonStyle(Pill(tint: .brand))
                    Button(tr("Настроить", "Set up")) { open(ClashMi.settings) }.buttonStyle(Pill(filled: false, tint: .white))
                }
            }
            .environment(\.night, true)
        }
        .onAppear(perform: look)
        // The player may come back from the App Store.
        .onChange(of: phase) { look() }
    }

    private func look() { installed = UIApplication.shared.canOpenURL(ClashMi.any) }

    private func advice(_ step: ClashMi.Step) -> String {
        switch step {
        case .download: return tr("Он нужен, чтобы iPhone мог обратиться сам к себе. Скачайте бесплатную программу Clash Mi и вернитесь сюда.", "It lets the iPhone talk to itself. Get the free app Clash Mi and come back here.")
        case .settings: return tr("Откроется Clash Mi: сохраните в нём настройку Containizer и вернитесь сюда. Это нужно один раз.", "Clash Mi opens: save the Containizer profile there and come back here. This is needed only once.")
        case .on: return tr("Откроется Clash Mi и включит VPN. В первый раз iPhone спросит разрешение. Потом вернитесь сюда.", "Clash Mi opens and turns on the VPN. The first time the iPhone asks for permission. Then come back here.")
        }
    }
}
