import SwiftUI

struct ServersView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        NavigationStack {
            List {
                ForEach(state.servers) { server in
                    Button {
                        state.select(server)
                    } label: {
                        HStack(spacing: 13) {
                            Text(server.flag)
                                .font(.system(size: 22))
                                .frame(width: 42, height: 42)
                                .background(MKGTheme.raised, in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(server.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(MKGTheme.text)
                                Text("\(server.country) · \(server.protocolName)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MKGTheme.muted)
                            }
                            Spacer()
                            if let latency = server.latency {
                                Text("\(latency) ms")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(MKGTheme.green)
                            }
                            if state.selectedServer.id == server.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(MKGTheme.orange)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(MKGTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MKGTheme.background)
            .navigationTitle("Servers")
            .toolbarBackground(MKGTheme.background, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .disabled(state.connected)
        }
        .tint(MKGTheme.orange)
    }
}
