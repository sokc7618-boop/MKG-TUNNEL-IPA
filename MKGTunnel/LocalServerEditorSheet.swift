import SwiftUI

struct LocalServerEditorSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    let existing: TunnelServer?

    @State private var name = ""
    @State private var host = ""
    @State private var portText = "443"
    @State private var country = "Cambodia"
    @State private var flag = "🇰🇭"
    @State private var proto: TunnelProtocol = .vless
    @State private var network = "ws"
    @State private var tls = true
    @State private var uuidOrPassword = ""
    @State private var sni = ""
    @State private var path = ""

    var body: some View {
        AppNavigationStack {
            Form {
                Section("Server Info") {
                    TextField("Name", text: $name)
                    TextField("Host / IP", text: $host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port", text: $portText)
                        .keyboardType(.numberPad)
                    TextField("Country", text: $country)
                    TextField("Flag emoji", text: $flag)
                }

                Section("Protocol & Transport") {
                    Picker("Protocol", selection: $proto) {
                        ForEach(TunnelProtocol.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    TextField("Network (ws, tcp, grpc, udp)", text: $network)
                        .textInputAutocapitalization(.never)
                    Toggle("TLS / Reality", isOn: $tls)
                    TextField("UUID / Password", text: $uuidOrPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("SNI (optional)", text: $sni)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Path (optional)", text: $path)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(existing == nil ? "Add Server" : "Edit Server")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let srv = TunnelServer(
                            id: existing?.id ?? UUID(),
                            name: name.trimmingCharacters(in: .whitespaces).isEmpty ? host : name,
                            host: host.trimmingCharacters(in: .whitespaces),
                            port: Int(portText) ?? 443,
                            country: country.isEmpty ? "Global" : country,
                            flag: flag.isEmpty ? "🌐" : flag,
                            proto: proto,
                            network: network.isEmpty ? "ws" : network,
                            tls: tls,
                            uuidOrPassword: uuidOrPassword,
                            sni: sni,
                            path: path,
                            isCustom: true
                        )
                        state.addOrUpdateServer(srv)
                        dismiss()
                    }
                    .disabled(host.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let existing {
                    name = existing.name
                    host = existing.host
                    portText = String(existing.port)
                    country = existing.country
                    flag = existing.flag
                    proto = existing.proto
                    network = existing.network
                    tls = existing.tls
                    uuidOrPassword = existing.uuidOrPassword
                    sni = existing.sni
                    path = existing.path
                }
            }
        }
        .tint(MKGTheme.orange)
    }
}
